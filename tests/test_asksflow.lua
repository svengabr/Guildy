-- Throttle messages of the server in the stubbed client (tests/wow.lua): reported to the error handler
-- (BugGrabber) when Guildy had asked for the same thing twice just before, else only remembered or not at all.
local T = ...

local clock = 1000
local reports = {}
local function Setup(env)
  env.GetTime = function() return clock end
  env.ERR_GENERIC_THROTTLE = "Ihr macht das zu schnell."
  env.geterrorhandler = function() return function(text) reports[#reports + 1] = text end end
end
local world = dofile(T.testsDir .. "/wow.lua")(T, { setup = Setup })
local ns, errors, Fire, RunTimers = world.ns, world.errors, world.Fire, world.RunTimers

T.describe("Throttle messages", function()
  Fire("ADDON_LOADED", "Guildy")
  Fire("PLAYER_LOGIN")
  Fire("GUILD_ROSTER_UPDATE")
  RunTimers()

  T.it("reports a throttle message when Guildy asked for the same thing twice just before", function()
    clock = clock + 100
    reports = {}
    ns.Ask("QueryGuildBankLog", function() end, 1)
    clock = clock + 0.3
    ns.Ask("QueryGuildBankLog", function() end, 2)
    clock = clock + 0.5
    Fire("UI_ERROR_MESSAGE", 3, "Ihr macht das zu schnell.")
    T.eq(#reports, 1)
    T.truthy(reports[1]:find("Ihr macht das zu schnell.", 1, true) and reports[1]:find("QueryGuildBankLog", 1, true),
      tostring(reports[1]))
  end)

  -- reported 2026-12-05 (Arathi Basin loading screen): the server's message after a single roster request
  -- may be anyone's; it is only remembered for /guildy sync
  T.it("only remembers a throttle message after a single request", function()
    clock = clock + 100
    reports = {}
    ns.lastThrottle = nil
    ns.Roster.Request(true)
    clock = clock + 0.5
    Fire("UI_ERROR_MESSAGE", 3, "Ihr macht das zu schnell.")
    T.eq(reports, {})
    T.truthy(ns.lastThrottle and ns.lastThrottle:find("GuildRoster", 1, true), tostring(ns.lastThrottle))
  end)

  T.it("says nothing for other errors or when Guildy asked nothing just before", function()
    clock = clock + 100
    reports = {}
    ns.Roster.Request(true)
    Fire("UI_ERROR_MESSAGE", 50, "Ihr seid zu weit entfernt.")
    clock = clock + 5
    Fire("UI_ERROR_MESSAGE", 3, "Ihr macht das zu schnell.")
    T.eq(reports, {})
    T.eq(errors, {})
  end)

  -- reported 2026-12-07: many "too fast" while /guildy sync was on, and the debug showed none of them
  T.it("shows each throttle message live while the sync debug is on, and lists them with /guildy throttle", function()
    clock = clock + 100
    local printed = {}
    local print = ns.Print
    ns.Print = function(text) printed[#printed + 1] = text end
    ns.Sync.ToggleDebug()
    printed = {}
    Fire("UI_ERROR_MESSAGE", 3, "Ihr macht das zu schnell.") -- Guildy asked nothing
    T.eq(#printed, 1)
    T.truthy(printed[1]:find("too fast", 1, true) and printed[1]:find("asked nothing", 1, true), tostring(printed[1]))
    ns.Roster.Request(true)
    clock = clock + 0.4
    Fire("UI_ERROR_MESSAGE", 3, "Ihr macht das zu schnell.")
    T.truthy(printed[2] and printed[2]:find("after GuildRoster", 1, true), tostring(printed[2]))
    ns.Sync.ToggleDebug()
    -- off: nothing live, still kept
    printed = {}
    clock = clock + 100
    Fire("UI_ERROR_MESSAGE", 3, "Ihr macht das zu schnell.")
    T.eq(printed, {})
    world.env.SlashCmdList.GUILDY("throttle")
    T.truthy(printed[1] and printed[1]:find("since login", 1, true), tostring(printed[1]))
    local all = table.concat(printed, "\n")
    T.truthy(all:find("after GuildRoster", 1, true) and select(2, all:gsub("asked nothing", "")) >= 2, all)
    ns.Print = print
    T.eq(errors, {})
  end)

  -- reported 2026-12-04: "too fast" 0.7 s after QueryGuildEventLog, with GuildRoster x2 in the 10 s
  -- before (forced requests from several parts went out at once)
  T.it("lets one roster and one event log out per gap, however many parts ask, and none is lost", function()
    clock = clock + 100
    local rosters, logs = 0, 0
    local roster, log = world.env.C_GuildInfo.GuildRoster, world.env.QueryGuildEventLog
    world.env.C_GuildInfo.GuildRoster = function() rosters = rosters + 1 end
    world.env.QueryGuildEventLog = function() logs = logs + 1 end
    ns.Roster.Request(true, true) -- the ding poll
    clock = clock + 3
    ns.Roster.Request(true) -- a guild change
    ns.Roster.RequestSoon() -- a chat line
    ns.Roster.RequestEventLog() -- the Info tab shown
    ns.Roster.RequestEventLog() -- the Overview tab shown
    T.eq({ rosters, logs }, { 1, 1 })
    RunTimers() -- the gaps are over: what was asked for meanwhile goes out once each
    T.eq({ rosters, logs }, { 2, 2 })
    clock = clock + 40
    ns.Roster.RequestEventLog()
    T.eq(logs, 3)
    world.env.C_GuildInfo.GuildRoster, world.env.QueryGuildEventLog = roster, log
    T.eq(errors, {})
  end)
end)
