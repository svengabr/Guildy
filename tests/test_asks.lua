local T = ...
local ns = T.pureNs()
local Asks = ns.Asks

T.describe("Server requests and throttle reports", function()
  T.it("blames the request just before the throttle message", function()
    local log = Asks.New()
    Asks.Note(log, "QueryGuildEventLog", 100)
    Asks.Note(log, "QueryGuildEventLog", 104)
    Asks.Note(log, "GuildRoster", 109.6)
    local text, fault = Asks.Blame(log, 110, "Ihr macht das zu schnell.")
    T.eq(text,
      'Guildy: the server said "Ihr macht das zu schnell." 0.4 s after GuildRoster (also in the last 10 s: QueryGuildEventLog x2)')
    T.eq(fault, true)
  end)

  T.it("says nothing when Guildy asked nothing in the 2 seconds before", function()
    local log = Asks.New()
    Asks.Note(log, "GuildRoster", 100)
    T.eq(Asks.Blame(log, 102.5, "x"), nil)
    T.eq(Asks.Blame(Asks.New(), 10, "x"), nil)
  end)

  T.it("reports a fault at most once a minute", function()
    local log = Asks.New()
    Asks.Note(log, "GuildRoster", 99)
    Asks.Note(log, "GuildRoster", 100)
    T.eq(select(2, Asks.Blame(log, 100.5, "x")), true)
    Asks.Note(log, "GuildRoster", 130)
    T.eq(select(2, Asks.Blame(log, 130.5, "x")), false)
    Asks.Note(log, "OpenCalendar", 160)
    Asks.Note(log, "OpenCalendar", 161)
    local text, fault = Asks.Blame(log, 161.2, "x")
    T.truthy(fault and text:find("after OpenCalendar", 1, true), "a minute later again")
  end)

  -- reported 2026-12-05: "too fast" loading into Arathi Basin, 1.6 s after Guildy's only event log
  -- request, with one roster in the 10 s before: within Guildy's gaps, so not Guildy's doing
  T.it("is no fault when Guildy asked for each thing once", function()
    local log = Asks.New()
    Asks.Note(log, "GuildRoster", 95)
    Asks.Note(log, "QueryGuildEventLog", 100)
    local text, fault = Asks.Blame(log, 101.6, "x")
    T.eq(text, 'Guildy: the server said "x" 1.6 s after QueryGuildEventLog (also in the last 10 s: GuildRoster)')
    T.eq(fault, false)
    T.eq(log.reported, -math.huge)
  end)

  T.it("keeps only the last 20 requests", function()
    local log = Asks.New()
    for n = 1, 50 do Asks.Note(log, "GuildRoster", n) end
    T.eq(#log.list, 20)
  end)

  T.it("names the request alone when nothing else came before", function()
    local log = Asks.New()
    Asks.Note(log, "NotifyInspect", 50)
    local text, fault = Asks.Blame(log, 51, "Zu schnell")
    T.eq(text, 'Guildy: the server said "Zu schnell" 1.0 s after NotifyInspect')
    T.eq(fault, false)
  end)
end)
