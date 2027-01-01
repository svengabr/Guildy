-- Mains and nicknames set by officers in the stubbed client (tests/wow.lua): the menu and its box, one OFC
-- message per change, what others send, the offer to a summary that knows less, and where nicknames show.
-- Ran Fred is the player (rank 1, officer), Bob Stone an officer too, Makira Farron and Au Tsch are members.
local T = ...

local function World(playerRank)
  local w, clock, sent, msg = nil, 1000, {}, 0
  local function Row(name, rank, guid) return { name, "R" .. rank, rank, 60, "Druide", "Sturmwind", "", "", true, 0, "DRUID", nil, nil,
    false, nil, nil, "Player-1-0" .. guid } end
  w = dofile(T.testsDir .. "/wow.lua")(T, {
    roster = { Row("Ran-Fred", playerRank or 1, 1), Row("Makira-Farron", 2, 2), Row("Au-Tsch", 2, 3), Row("Bob-Stone", 1, 4) },
    setup = function(env)
      env.GuildyDB = { settings = { language = "enUS" } }
      env.GetTime = function() return clock end
      env.GetServerTime = function() return 1700000000 end
      env.C_ChatInfo.SendAddonMessage = function(_, text) sent[#sent + 1] = text end
      env.C_GuildInfo.GuildControlGetRankFlags = function(order) return { true, true, order <= 2 } end
    end })
  local P = w.ns.Protocol
  function w.Messages(kind)
    for _ = 1, 200 do
      if w.ns.Sync.Waiting() == 0 then break end
      clock = clock + 20
      w.ns.Sync.Pump()
    end
    local assembler, found = P.NewAssembler(), {}
    for _, part in ipairs(sent) do
      local payload = P.AddPart(assembler, "x", part, 0)
      local envelope = payload and P.Decode(payload)
      if envelope and envelope.t == kind then found[#found + 1] = envelope.d end
    end
    sent = {}
    return found
  end
  function w.Receive(kind, data, sender)
    msg = msg + 1
    for _, part in ipairs(P.Chunk("o" .. msg, P.Encode(kind, data, "9.9.9"))) do
      w.Fire("CHAT_MSG_ADDON", "GUILDY", part, "GUILD", sender)
    end
    w.RunTimers()
  end
  function w.Enter(text)
    local edit = w.env.GuildyMyMainBox.Edit
    edit:SetText(text)
    edit:GetScript("OnEnterPressed")(edit)
    w.RunTimers()
  end
  w.Fire("ADDON_LOADED", "Guildy")
  w.Fire("PLAYER_LOGIN")
  w.Fire("GUILD_ROSTER_UPDATE")
  w.RunTimers()
  w.env.CommunitiesFrame:Show()
  w.Messages("OFC")
  return w
end

T.describe("Mains and nicknames set by officers", function()
  T.it("are set from the menu and sent at once", function()
    local w = World()
    local ns = w.ns
    local L, alt = ns.L, ns.Roster.Find("Makira Farron")
    local entries = ns.UI.GuildMainEntries(alt)
    T.eq({ entries[1].text, entries[2].text, entries[3].text }, { L.GUILD_MAIN_EDIT, L.GUILD_MAIN_NONE, L.GUILD_NICK_EDIT })
    entries[1].onClick()
    w.Enter("Nobody Here")
    T.truthy(w.env.GuildyMyMainBox:IsShown(), "an unknown name keeps it open")
    w.Enter("Au Tsch")
    T.eq(ns.GameActivity.MainOf(alt.key), "au tsch")
    T.eq(next(ns.Family.Manual(ns.DB())), nil, "nothing by hand")
    local messages = w.Messages("OFC")
    T.eq(#messages, 1)
    T.eq(messages[1].e, { { n = "Makira Farron", m = { v = "Au Tsch", by = "Ran Fred", ts = 1700000000 } } })
    -- the nickname, given on the alt, is kept on the main and shows on both
    ns.UI.GuildMainEntries(alt)[3].onClick()
    T.eq(w.env.GuildyMyMainBox.Edit:GetText(), "")
    w.Enter("  Sven ")
    T.eq(ns.GuildData().officerBook["au tsch"].k.v, "Sven")
    T.eq({ ns.GameOfficerBook.Nick(alt.key), ns.GameOfficerBook.Nick("au tsch") }, { "Sven", "Sven" })
    T.eq(#w.Messages("OFC"), 1)
    ns.UI.EditGuildNick(alt)
    T.eq(w.env.GuildyMyMainBox.Edit:GetText(), "Sven")
    w.Enter("Sven")
    T.eq(#w.Messages("OFC"), 0, "the same again sends nothing")
    -- and back to automatic
    entries = ns.UI.GuildMainEntries(alt)
    T.eq(entries[2].text, L.GUILD_MAIN_AUTO)
    entries[2].onClick()
    T.eq(ns.GameActivity.MainOf(alt.key), nil)
    T.eq(ns.UI.GuildMainEntries(alt)[2].text, L.GUILD_MAIN_NONE)
    T.eq(w.errors, {})
  end)

  T.it("are for officers only", function()
    local w = World(2)
    local m = w.ns.Roster.Find("Makira Farron")
    T.eq(w.ns.UI.GuildMainEntries(m), {})
    T.eq(w.ns.GameOfficerBook.SetMain(m, false), false)
    T.eq(w.ns.GameOfficerBook.SetNick(m, "Sven"), false)
    T.eq(#w.Messages("OFC"), 0)
  end)

  T.it("come from others, and the own setting counts first", function()
    local w = World(2)
    local ns = w.ns
    local function Main(v, by, ts) return { e = { { n = "Makira Farron", m = { v = v, by = by, ts = ts } } } } end
    w.Receive("OFC", Main("Ran Fred", "Au Tsch", 1699999990), "Au-Tsch")
    T.eq(ns.GameActivity.MainOf("makira farron"), nil, "no officer")
    w.Receive("OFC", Main("Ran Fred", "Gone Away", 1699999991), "Bob-Stone")
    T.eq(ns.GameActivity.MainOf("makira farron"), "ran fred", "an officer passes on what one set who left")
    w.Receive("OFC", Main("Au Tsch", "Bob Stone", 1699999992), "Makira-Farron")
    T.eq(ns.GameActivity.MainOf("makira farron"), "au tsch")
    w.Receive("OFC", { e = "x" }, "Bob-Stone")
    w.Receive("OFC", {}, "Bob-Stone")
    ns.UI.SetMyMain(ns.Roster.Find("Makira Farron"), "bob stone")
    T.eq(ns.GameActivity.MainOf("makira farron"), "bob stone")
    T.eq(ns.GameOfficerBook.MainInfo("makira farron"), nil)
    ns.UI.SetMyMain(ns.Roster.Find("Makira Farron"), nil)
    T.eq(ns.GameActivity.MainOf("makira farron"), "au tsch")
    T.eq(w.errors, {})
  end)

  T.it("wait for the roster", function()
    local w = World(2)
    local ns = w.ns
    local members = ns.Roster.Members
    ns.Roster.Members = function() return {} end
    w.Receive("OFC", { e = { { n = "Au Tsch", k = { v = "Tschu", by = "Bob Stone", ts = 1699999990 } } } }, "Bob-Stone")
    T.eq(ns.GameOfficerBook.RawNick("au tsch"), nil)
    ns.Roster.Members = members
    ns.Fire("ROSTER")
    T.eq(ns.GameOfficerBook.Nick("au tsch"), "Tschu")
  end)

  T.it("are offered to who knows less, and named in the summary", function()
    local w = World()
    local ns = w.ns
    ns.GameOfficerBook.SetNick(ns.Roster.Find("Au Tsch"), "Tschu")
    w.Messages("OFC")
    w.Receive("SUM", { d = {} }, "Bob-Stone") -- an older Guildy names no o
    T.eq(#w.Messages("OFC"), 0)
    w.Receive("SUM", { d = {}, o = { n = 0, m = 0, s = 0 } }, "Bob-Stone")
    T.eq(#w.Messages("OFC"), 1)
    w.Receive("SUM", { d = {}, o = ns.OfficerBook.Digest(ns.GuildData().officerBook) }, "Makira-Farron")
    T.eq(#w.Messages("OFC"), 0)
    ns.Sync.SendSummary()
    T.eq(w.Messages("SUM")[1].o, ns.OfficerBook.Digest(ns.GuildData().officerBook))
  end)

  T.it("are offered by an officer even when another member was first", function()
    local function Offer(rank)
      local w = World(rank)
      w.Receive("OFC", { e = { { n = "Au Tsch", k = { v = "Tschu", by = "Gone Away", ts = 1699999990 } } } }, "Bob-Stone")
      w.Messages("OFC")
      -- the other member's offer arrives while this client waits with its own
      local P, after = w.ns.Protocol, w.env.C_Timer.After
      local waiting = {}
      w.env.C_Timer.After = function(_, run) waiting[#waiting + 1] = run end
      local function Hear(id, kind, data, sender)
        for _, part in ipairs(P.Chunk(id, P.Encode(kind, data, "9.9.9"))) do
          w.Fire("CHAT_MSG_ADDON", "GUILDY", part, "GUILD", sender)
        end
      end
      Hear("s1", "SUM", { d = {}, o = { n = 0, m = 0, s = 0 } }, "Makira-Farron")
      Hear("s2", "OFC", { e = {} }, "Au-Tsch")
      w.env.C_Timer.After = after
      for _, run in ipairs(waiting) do run() end
      return #w.Messages("OFC")
    end
    T.eq(Offer(1), 1)
    T.eq(Offer(2), 0, "a member's own is no better than the other's")
  end)

  T.it("respect what the officer set by hand for themselves", function()
    local w = World()
    local ns = w.ns
    local a, b = ns.Roster.Find("Makira Farron"), ns.Roster.Find("Au Tsch")
    ns.GameOfficerBook.SetMain(b, ns.Roster.Find("Bob Stone"))
    T.truthy(ns.GameOfficerBook.MainInfo(b.key))
    ns.GameOfficerBook.SetNick(b, "Sven")
    ns.UI.SetMyMain(a, b.key)
    T.eq(ns.GameOfficerBook.MainInfo(b.key), nil, "a main by hand is no alt here")
    ns.GameOfficerBook.SetMain(b, nil)
    ns.GameOfficerBook.SetNick(b, "Sven")
    T.eq(ns.GameOfficerBook.RawNick(a.key), "Sven")
    ns.GameOfficerBook.SetNick(a, "")
    T.eq({ ns.GameOfficerBook.RawNick(a.key), ns.GameOfficerBook.RawNick(b.key) }, {})
    T.eq(w.errors, {})
  end)

  T.it("reach the chat lines when other data comes in the same second", function()
    local w = World()
    local ns = w.ns
    w.Fire("CHAT_MSG_GUILD", "hello", "Makira-Farron")
    ns.UI.SelectTab("chat")
    w.RunTimers()
    local view, drawn = ns.UI.TabView("chat"), 0
    local render = view.RenderChat
    view.RenderChat = function(...) drawn = drawn + 1 return render(...) end
    ns.Sync.receiving = true
    ns.Fire("FAMILY")
    ns.Fire("PROFS")
    ns.Sync.receiving = false
    ns.UI.FlushRefresh()
    T.truthy(drawn > 0, "the lines too")
  end)

  T.it("show in chat, list, search and facts, not in pictures and not when switched off", function()
    local w = World()
    local ns = w.ns
    local alt, main = ns.Roster.Find("Makira Farron"), ns.Roster.Find("Au Tsch")
    ns.GameOfficerBook.SetMain(alt, main)
    ns.GameOfficerBook.SetNick(main, "Sven")
    w.Fire("CHAT_MSG_GUILD", "hello", "Makira-Farron")
    ns.UI.SelectTab("chat")
    local pane = ns.UI.TabView("chat").Pane
    local function Shown()
      local lines = {}
      pane.Messages.AddMessage = function(_, text) lines[#lines + 1] = text end
      ns.UI.TabView("chat"):RenderChat()
      return table.concat(lines, "\n"):find("(Sven)]|h: hello", 1, true) ~= nil
    end
    T.eq(Shown(), true)
    ns.UI.SelectTab("members")
    local view = ns.UI.TabView("members")
    view:ToggleColumn("nick")
    view:Refresh()
    T.eq(view.Headers.nick:IsShown(), true)
    T.eq(alt.nick, "Sven")
    T.eq(#ns.Search.Members(ns.Roster.Members(), {}, "sven"), 2)
    local nick, mainBy = ns.UI.OfficerFacts(alt)
    T.truthy(nick:find("Sven", 1, true) and nick:find("Ran Fred", 1, true), nick)
    T.truthy(mainBy:find("Ran Fred", 1, true), mainBy)
    ns.UI.MemberTooltip(w.env.UIParent, alt)
    ns.UI.ShowMember(alt)
    w.RunTimers()
    ns.Settings().nicknames = false
    T.eq(Shown(), false)
    T.eq(ns.GameOfficerBook.RawNick(alt.key), "Sven", "the box still knows it")
    ns.Settings().nicknames = nil
    ns.Anon.on = true
    T.eq({ ns.GameOfficerBook.Nick(alt.key), ns.UI.OfficerFacts(alt) }, {})
    ns.Anon.on = false
    T.eq(w.errors, {})
  end)
end)
