-- The guild standard of the Hall of Fame between Guildy users in the stubbed client (tests/wow.lua): an officer
-- publishes it with one FAME message, a standard is taken from officers only, it fills what a member has not
-- changed, a summary that knows an older one is offered it once, and the tab asks members with own changes.
-- Roster: Ran Fred (the player) and Makira Farron are rank 1 "Offizier", Au Tsch rank 2 "Haifutter".
local T = ...

local clock = 1000
local now = 1700000000
local sent = {}
local officerOrders = { [1] = true, [2] = true } -- rank order (rank index + 1) whose flags allow officer chat

local function Setup(env)
  env.GetTime = function() return clock end
  env.GetServerTime = function() return now end
  env.C_ChatInfo.SendAddonMessage = function(_, text) sent[#sent + 1] = text end
  env.C_GuildInfo.GuildControlGetRankFlags = function(order) return { true, true, officerOrders[order] == true } end
end
local world = dofile(T.testsDir .. "/wow.lua")(T, { setup = Setup })
local env, ns, errors = world.env, world.ns, world.errors
local Fire, RunTimers = world.Fire, world.RunTimers
local P = ns.Protocol

local function SendAll()
  for _ = 1, 200 do
    if ns.Sync.Waiting() == 0 then return end
    clock = clock + 20
    ns.Sync.Pump()
  end
end

-- The messages of a kind sent since the last call
local function Messages(kind)
  SendAll()
  local assembler, found = P.NewAssembler(), {}
  for _, part in ipairs(sent) do
    local payload = P.AddPart(assembler, "x", part, 0)
    local envelope = payload and P.Decode(payload)
    if envelope and envelope.t == kind then found[#found + 1] = envelope.d end
  end
  sent = {}
  return found
end

local msg = 0
local function Receive(kind, data, sender, version)
  msg = msg + 1
  for _, part in ipairs(P.Chunk("f" .. msg, P.Encode(kind, data, version))) do
    Fire("CHAT_MSG_ADDON", "GUILDY", part, "GUILD", sender)
  end
end

local function Standard(by, ts, tiles)
  return { ts = ts, by = by, p = { general = { t = tiles, c = { "GOLD", "SLAYER" } } } }
end

local function View()
  env.CommunitiesFrame:Show()
  ns.UI.SelectTab("fame")
  return ns.UI.TabView("fame")
end

local function Labels(list)
  local out = {}
  for i, preset in ipairs(list) do out[i] = preset[1] end
  return out
end

T.describe("Hall of Fame guild standard between Guildy users", function()
  Fire("ADDON_LOADED", "Guildy")
  Fire("PLAYER_LOGIN")
  Fire("GUILD_ROSTER_UPDATE")
  RunTimers()
  Messages("FAME")
  local L = ns.L

  T.it("offers officers to set it in the Customize menu", function()
    local view = View()
    local list = view.PresetList()
    T.eq(Labels(list), { L.FAME_PRESET_PAGE, L.FAME_STANDARD_SHIPPED, L.FAME_PRESET_GUILD, L.FAME_STANDARD_SET })
    T.eq(list[1].title, true)
    T.eq(list[2].checked, true, "the page shows what Guildy ships")
    officerOrders[2] = nil -- (Ran Fred's rank no longer is an officer rank)
    T.eq(Labels(view.PresetList()), { L.FAME_PRESET_PAGE, L.FAME_STANDARD_SHIPPED })
    officerOrders[2] = true
    T.eq(errors, {})
  end)

  T.it("publishes what the officer sees with one FAME message", function()
    ns.Settings().fameTiles = { general = { 98, 107 } }
    now = now + 10
    -- from the menu, after asking
    local set = View().PresetList()[4]
    T.eq(set[1], L.FAME_STANDARD_SET)
    set[3]()
    local dialog = env.GuildyConfirm
    T.eq(dialog:IsShown(), true)
    T.eq(dialog.Text:GetText(), L.FAME_STANDARD_SET_CONFIRM)
    T.eq(ns.GuildData().fameStandard, nil, "not before OK")
    dialog.Ok:GetScript("OnClick")(dialog.Ok)
    local rec = ns.GuildData().fameStandard
    T.eq(rec.by, "Ran Fred")
    T.eq(rec.ts, now)
    T.eq(rec.p.general.t, { 98, 107 })
    T.eq(rec.p.economy.t, ns.Stats.PAGES[2].headline, "pages never changed publish as Guildy ships them")
    T.truthy(#rec.p.general.l > 0, "with the boxes")
    local messages = Messages("FAME")
    T.eq(#messages, 1)
    T.eq(messages[1].h.p.general.t, { 98, 107 })
    local view = View()
    local list = view.PresetList()
    T.eq(#list, 7)
    T.eq(Labels(list), { L.FAME_PRESET_PAGE, L.FAME_STANDARD_RESTORE, L.FAME_STANDARD_SHIPPED, L.FAME_PRESET_GUILD,
      L.FAME_STANDARD_SET, L.FAME_STANDARD_REMOVE, list[7][1] })
    T.eq(list[2].checked, false, "own tiles on the page")
    T.eq(list[7].info, true)
    T.truthy(list[7][1]:find("Ran Fred", 1, true), "names who set it")
    T.eq(view.StandardHint:IsShown(), false, "the publisher is not asked")
    ns.Settings().fameTiles = nil
    T.eq(errors, {})
  end)

  T.it("takes a standard from officers only", function()
    now = now + 10
    Receive("FAME", { h = Standard("Au Tsch", now, { 60 }) }, "Au-Tsch")
    T.eq(ns.GuildData().fameStandard.by, "Ran Fred", "not an officer")
    Receive("FAME", { h = Standard("Makira Farron", now, { 60, 339 }) }, "Au-Tsch") -- relayed
    T.eq(ns.GuildData().fameStandard.by, "Makira Farron")
    Receive("FAME", { h = Standard("Ran Fred", now - 5, { 98 }) }, "Makira-Farron")
    T.eq(ns.GuildData().fameStandard.by, "Makira Farron", "older")
    T.eq(errors, {})
  end)

  T.it("fills what the member did not change", function()
    T.eq(ns.UI.Fame.Chosen("fameTiles", "general"), { 60, 339 })
    T.eq(ns.UI.Fame.Chosen("fameCards", "general"), { "GOLD", "SLAYER" })
    T.eq(ns.UI.Fame.Chosen("fameLayout", "general"), nil, "no boxes in it: the shipped layout")
    T.eq(ns.UI.Fame.Chosen("fameTiles", "pvp"), nil)
    T.eq(ns.UI.FamePicker.List("general", "tiles"), { 60, 339 })
    ns.Settings().fameTiles = { general = { 107 } }
    T.eq(ns.UI.Fame.Chosen("fameTiles", "general"), { 107 }, "own wins")
    T.eq(ns.UI.Fame.Chosen("fameCards", "general"), { "GOLD", "SLAYER" }, "part by part")
    T.eq(errors, {})
  end)

  T.it("asks a member with own changes to adopt a newer standard", function()
    local guild = ns.GuildData()
    guild.fameSeen = nil
    local view = View()
    T.eq(view.StandardHint:IsShown(), true)
    T.eq(view.Fresh:IsShown(), false)
    T.eq(view.StandardHint.Text:GetText(), L.FAME_STANDARD_NEW:format("Makira Farron"))
    view.StandardHint.Close:GetScript("OnClick")(view.StandardHint.Close)
    T.eq(view.StandardHint:IsShown(), false, "dismissed")
    T.eq(ns.Settings().fameTiles, { general = { 107 } }, "the own stays")
    now = now + 10
    Receive("FAME", { h = Standard("Makira Farron", now, { 60, 339, 98 }) }, "Makira-Farron")
    ns.UI.FlushRefresh()
    T.eq(view.StandardHint:IsShown(), true, "a newer one asks again")
    view.StandardHint.Adopt:GetScript("OnClick")(view.StandardHint.Adopt)
    T.eq(ns.Settings().fameTiles, nil)
    T.eq(view.StandardHint:IsShown(), false)
    T.eq(ns.UI.Fame.Chosen("fameTiles", "general"), { 60, 339, 98 })
    T.eq(errors, {})
  end)

  T.it("brings back what Guildy ships as the member's own", function()
    ns.UI.FamePicker.Shipped("general")
    T.eq(ns.Settings().fameTiles.general, ns.Stats.PAGES[1].headline)
    ns.UI.FamePicker.Restore("general")
    T.eq(ns.UI.Fame.Chosen("fameTiles", "general"), { 60, 339, 98 }, "restore: the guild standard")
    T.eq(errors, {})
  end)

  T.it("offers the standard to a summary that knows an older one, once", function()
    Messages("FAME")
    local mine = ns.FameStandard.Digest(ns.GuildData())
    Receive("SUM", { d = {}, h = mine - 100 }, "Au-Tsch")
    RunTimers()
    local messages = Messages("FAME")
    T.eq(#messages, 1)
    T.eq(messages[1].h.ts, mine)
    Receive("SUM", { d = {}, h = mine - 100 }, "Au-Tsch")
    RunTimers()
    T.eq(#Messages("FAME"), 0, "the same pair again")
    Receive("SUM", { d = {}, h = mine }, "Makira-Farron")
    Receive("SUM", { d = {} }, "Makira-Farron") -- a Guildy before it
    RunTimers()
    T.eq(#Messages("FAME"), 0)
    T.eq(errors, {})
  end)

  T.it("sends its time in the summary", function()
    Messages("SUM")
    ns.Sync.SendSummary()
    RunTimers()
    local summaries = Messages("SUM")
    T.truthy(#summaries >= 1, "summary sent")
    T.eq(summaries[1].h, ns.FameStandard.Digest(ns.GuildData()))
    T.eq(errors, {})
  end)

  T.it("removes it with a record that keeps older copies out", function()
    now = now + 10
    local remove = View().PresetList()[6]
    T.eq(remove[1], L.FAME_STANDARD_REMOVE)
    remove[3]()
    T.eq(env.GuildyConfirm.Text:GetText(), L.FAME_STANDARD_REMOVE_CONFIRM)
    env.GuildyConfirm.Ok:GetScript("OnClick")(env.GuildyConfirm.Ok)
    T.eq(ns.FameStandard.Active(ns.GuildData().fameStandard), false)
    T.eq(ns.UI.Fame.Chosen("fameTiles", "general"), nil)
    T.eq(#Messages("FAME"), 1)
    Receive("FAME", { h = Standard("Makira Farron", now - 5, { 60 }) }, "Makira-Farron")
    T.eq(ns.FameStandard.Active(ns.GuildData().fameStandard), false)
    T.eq(Labels(View().PresetList()), { L.FAME_PRESET_PAGE, L.FAME_STANDARD_SHIPPED, L.FAME_PRESET_GUILD, L.FAME_STANDARD_SET })
    T.eq(errors, {})
  end)
end)
