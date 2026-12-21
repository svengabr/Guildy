-- A guild member reaches level 60 in the stubbed client (tests/wow.lua): Guildy finds it in the roster
-- and shows the banner to this player. Nothing goes to guild chat.
local T = ...

local function World()
  local w = { sent = {}, guild = "Murloc Mafia" }
  w.roster = {
    { "Ran-Fred", "Offizier", 1, 60, "Druide", "Sturmwind", "", "", true, 0, "DRUID", nil, nil, false, nil, nil, "Player-1-01" },
    { "Makira-Farron", "Offizier", 1, 59, "Paladin", "Eisenschmiede", "", "", true, 0, "PALADIN", nil, nil, false, nil, nil, "Player-1-02" },
    { "Au-Tsch", "Haifutter", 2, 59, "Schurke", "Dämmerwald", "", "", true, 0, "ROGUE", nil, nil, false, nil, nil, "Player-1-03" },
  }
  w.tickers = {}
  local world = dofile(T.testsDir .. "/wow.lua")(T, { roster = w.roster, setup = function(env)
    env.C_Timer.NewTicker = function(seconds, fn)
      w.tickers[#w.tickers + 1] = { seconds = seconds, fn = fn }
      return { Cancel = function() end }
    end
    env.C_ChatInfo.SendChatMessage = function(text, kind) w.sent[#w.sent + 1] = { text, kind } end
    env.GetGuildInfo = function() return w.guild, "Haifutter", 1 end
  end })
  w.env, w.ns, w.errors, w.Fire, w.RunTimers = world.env, world.ns, world.errors, world.Fire, world.RunTimers
  w.Fire("ADDON_LOADED", "Guildy")
  w.Fire("PLAYER_LOGIN")
  w.Fire("GUILD_ROSTER_UPDATE")
  w.RunTimers()
  -- row i of the roster is level 60 now and the game says the roster changed; rounds = how often the
  -- timers run (1: only the roster scan)
  function w.Reach(rows, rounds)
    for _, i in ipairs(rows) do w.roster[i][4] = 60 end
    w.Fire("GUILD_ROSTER_UPDATE")
    w.RunTimers(rounds)
  end
  function w.Banner() return rawget(w.env, "GuildyDing") end
  return w
end

T.describe("Level 60", function()
  T.it("shows nothing after the first roster", function()
    local w = World()
    T.truthy(not (w.Banner() and w.Banner():IsShown()), "no banner for who is 60 already")
    T.eq(w.errors, {})
  end)

  T.it("shows the banner once and says nothing in guild chat", function()
    local w = World()
    w.Reach({ 2 })
    T.truthy(w.Banner():IsShown(), "banner shown")
    T.truthy(w.Banner().Name:GetText():find("Makira Farron", 1, true), "banner names the member")
    local banner = w.Banner()
    banner:GetScript("OnUpdate")(banner, 60)
    w.Fire("GUILD_ROSTER_UPDATE") -- the next roster: nothing again
    w.RunTimers()
    T.truthy(not banner:IsShown(), "no second banner")
    T.eq(w.sent, {})
    T.eq(w.errors, {})
  end)

  T.it("says nothing in guild chat even with the old option of 1.9.4 still saved", function()
    local w = World()
    w.ns.Settings().ding60Post = true
    w.Reach({ 2 })
    w.roster[1][4] = 59 -- the player's own level 60 neither
    w.Fire("GUILD_ROSTER_UPDATE")
    w.RunTimers()
    w.Fire("PLAYER_LEVEL_UP", 60)
    w.RunTimers()
    T.eq(w.sent, {})
    T.eq(w.errors, {})
  end)

  T.it("plays the sound on the effects channel, and not with the sound option off", function()
    local w = World()
    local played = {}
    w.env.PlaySound = function(sound, channel) played[#played + 1] = { sound, channel } end
    w.Reach({ 2 })
    T.eq(#played, 1)
    T.eq(played[1][2], "SFX")
    local banner = w.Banner()
    banner:GetScript("OnUpdate")(banner, 60)
    w.ns.Settings().dingSound = false
    w.Reach({ 3 })
    T.truthy(w.Banner():IsShown(), "the banner shows without its sound")
    T.eq(#played, 1)
    T.eq(w.errors, {})
  end)

  T.it("shows nothing with the banner option off", function()
    local w = World()
    w.ns.Settings().ding60 = false
    w.Reach({ 2 })
    T.truthy(not (w.Banner() and w.Banner():IsShown()), "no banner")
  end)

  T.it("shows two at once one after the other", function()
    local w = World()
    w.Reach({ 2, 3 })
    local banner = w.Banner()
    local first = banner.Name:GetText()
    banner:GetScript("OnUpdate")(banner, 1)
    T.eq(banner.Name:GetText(), first) -- still the first
    banner:GetScript("OnUpdate")(banner, 60)
    T.truthy(banner:IsShown(), "the second is shown")
    T.truthy(banner.Name:GetText() ~= first, "and it is another name")
    banner:GetScript("OnUpdate")(banner, 60)
    T.truthy(not banner:IsShown(), "hidden after the last")
    T.eq(w.errors, {})
  end)

  T.it("shows nobody of a guild the player has just changed to", function()
    local w = World()
    w.guild = "Other Guild"
    w.Reach({ 2 })
    T.truthy(not (w.Banner() and w.Banner():IsShown()), "no banner")
    w.Reach({ 3 }) -- from now on that guild is known
    T.truthy(w.Banner():IsShown(), "banner shown")
  end)

  T.it("shows the own level 60 at once, and not again when the roster shows it", function()
    local w = World()
    w.roster[1][4] = 59 -- Ran Fred, the player
    w.Fire("GUILD_ROSTER_UPDATE")
    w.RunTimers()
    w.Fire("PLAYER_LEVEL_UP", 59)
    w.RunTimers()
    T.truthy(not (w.Banner() and w.Banner():IsShown()), "no banner at 59")
    w.Fire("PLAYER_LEVEL_UP", 60)
    w.RunTimers()
    local banner = w.Banner()
    T.truthy(banner:IsShown(), "banner shown")
    T.truthy(banner.Name:GetText():find("Ran Fred", 1, true), "own name")
    banner:GetScript("OnUpdate")(banner, 60)
    w.Reach({ 1 })
    T.truthy(not banner:IsShown(), "no second banner")
    T.eq(w.errors, {})
  end)

  T.it("shows no second banner when the roster falls back a level for a moment", function()
    local w = World()
    w.Reach({ 2 })
    local banner = w.Banner()
    banner:GetScript("OnUpdate")(banner, 60)
    w.roster[2][4] = 59
    w.Fire("GUILD_ROSTER_UPDATE")
    w.RunTimers()
    w.Reach({ 2 })
    T.truthy(not banner:IsShown(), "no second banner")
  end)

  T.it("asks for the roster every 30 seconds, not for the event log, and not with the banner off", function()
    local w = World()
    local ticker
    for _, t in ipairs(w.tickers) do if t.seconds == 30 then ticker = t end end
    T.truthy(ticker, "a ticker of 30 seconds")
    local asked, logs = 0, 0
    w.env.C_GuildInfo.GuildRoster = function() asked = asked + 1 end
    w.env.QueryGuildEventLog = function() logs = logs + 1 end
    w.env.GetTime = function() return 1030 end -- the ticker's first round, 30 s after the login's request
    ticker.fn()
    T.eq({ asked, logs }, { 1, 0 })
    w.ns.Settings().ding60 = false
    ticker.fn()
    T.eq(asked, 1)
    T.eq(w.errors, {})
  end)

  -- the next session: the roster as the game sends it after a login, compared with the levels kept
  local function NextSession(w)
    w.ns.GameDing.ForgetSession()
    w.Fire("GUILD_ROSTER_UPDATE")
    w.RunTimers()
  end
  local function LevelNews(w)
    local found = {}
    for _, e in pairs(w.ns.GuildData().news or {}) do
      if e.k == "level" then found[#found + 1] = w.ns.Names.Key(e.p) end
    end
    table.sort(found)
    return found
  end

  T.it("writes the news of a level 60 reached while the player was offline, without a banner", function()
    local w = World()
    T.eq(w.ns.GuildData().levels[w.ns.Names.Key("Makira-Farron")], 59) -- kept for the next login
    w.roster[2][4] = 60 -- Makira reached 60 while the player was offline, nobody with Guildy saw it
    w.env.GetServerTime = function() return 1765000000 end
    NextSession(w)
    T.eq(LevelNews(w), { w.ns.Names.Key("Makira-Farron") })
    T.truthy(not (w.Banner() and w.Banner():IsShown()), "no banner for what happened before the login")
    -- a witness who saw it happen knows the earlier time, and that one wins
    local entry
    for _, e in pairs(w.ns.GuildData().news) do if e.k == "level" then entry = e end end
    T.eq(entry.at, 1765000000)
    w.ns.News.Apply(w.ns.News.Book(w.ns.GuildData()),
      { { k = "level", p = "Makira-Farron", at = 1764990000, i = 60, w = { "Au-Tsch" } } }, 1765000000)
    local times = {}
    for _, e in pairs(w.ns.GuildData().news) do if e.k == "level" then times[#times + 1] = e.at end end
    T.eq(times, { 1764990000 })
    -- and the next login does not write it again
    NextSession(w)
    T.eq(LevelNews(w), { w.ns.Names.Key("Makira-Farron") })
    T.eq(w.errors, {})
  end)

  T.it("counts a level 60 after several levels while offline, not one from level 1 or of a newcomer", function()
    local w = World()
    local levels, key = w.ns.GuildData().levels, w.ns.Names.Key
    T.eq(levels[key("Au-Tsch")], 59)
    levels[key("Au-Tsch")] = 55 -- several levels missed while offline count
    levels[key("Makira-Farron")] = 1 -- the level the roster gives for one the game did not send: no
    w.roster[2][4], w.roster[3][4] = 60, 60
    w.roster[4] = { "Neu-Ling", "Haifutter", 2, 60, "Krieger", "Sturmwind", "", "", true, 0, "WARRIOR",
      nil, nil, false, nil, nil, "Player-1-04" } -- joined at 60: not seen before, no news
    NextSession(w)
    T.eq(LevelNews(w), { w.ns.Names.Key("Au-Tsch") })
    T.eq(w.errors, {})
  end)

  T.it("keeps the highest level seen: a roster that falls back for a moment does not lower it", function()
    local w = World()
    local key = w.ns.Names.Key("Makira-Farron")
    w.roster[2][4] = 1
    w.Fire("GUILD_ROSTER_UPDATE")
    w.RunTimers()
    T.eq(w.ns.GuildData().levels[key], 59)
    -- who left the guild is dropped
    table.remove(w.roster, 3)
    w.Fire("GUILD_ROSTER_UPDATE")
    w.RunTimers()
    T.eq(w.ns.GuildData().levels[w.ns.Names.Key("Au-Tsch")], nil)
    T.eq(w.errors, {})
  end)

  T.it("shows the banner for the own character on /guildy ding", function()
    local w = World()
    w.env.SlashCmdList.GUILDY("ding")
    w.RunTimers()
    T.truthy(w.Banner():IsShown(), "banner shown")
    T.truthy(w.Banner().Name:GetText():find("Ran Fred", 1, true), "own name")
    T.eq(w.sent, {})
    T.eq(w.errors, {})
  end)

  T.it("has the banner option on the general page, and no chat option", function()
    local w = World()
    w.env.CommunitiesFrame:Show() -- J opens the guild window, Guildy follows
    w.RunTimers()
    w.ns.UI.ShowOptions("general")
    local panel = w.ns.UI.Options().Panels.general
    T.truthy(panel.Ding, "check box")
    T.eq(rawget(panel, "DingPost"), nil)
    T.eq(panel.Ding:GetChecked(), true)
    w.ns.Settings().ding60 = false
    panel:Refresh()
    T.eq(panel.Ding:GetChecked(), false)
    -- the sound has its own box on the same line
    T.eq(panel.DingSound:GetChecked(), true)
    panel.DingSound:SetChecked(false)
    panel.DingSound:GetScript("OnClick")(panel.DingSound)
    T.eq(w.ns.Settings().dingSound, false)
    w.ns.Settings().ding60Post = false -- left over from 1.9.4
    panel.ResetAll:GetScript("OnClick")(panel.ResetAll)
    T.eq({ w.ns.Settings().ding60, w.ns.Settings().ding60Post, w.ns.Settings().dingSound }, {})
    T.eq(w.errors, {})
  end)
end)
