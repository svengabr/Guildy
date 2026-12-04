-- Throttle messages of the server in the stubbed client (tests/wow.lua): reported to the error handler
-- (BugGrabber) when Guildy had just asked the server for something, else not.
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

  T.it("reports a throttle message right after Guildy asked for the roster", function()
    clock = clock + 100
    reports = {}
    ns.Roster.Request(true)
    clock = clock + 0.5
    Fire("UI_ERROR_MESSAGE", 3, "Ihr macht das zu schnell.")
    T.eq(#reports, 1)
    T.truthy(reports[1]:find("Ihr macht das zu schnell.", 1, true) and reports[1]:find("GuildRoster", 1, true),
      tostring(reports[1]))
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
