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
end)
