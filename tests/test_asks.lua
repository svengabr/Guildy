local T = ...
local ns = T.pureNs()
local Asks = ns.Asks

T.describe("Server requests and throttle reports", function()
  T.it("blames the request just before the throttle message", function()
    local log = Asks.New()
    Asks.Note(log, "QueryGuildEventLog", 100)
    Asks.Note(log, "QueryGuildEventLog", 104)
    Asks.Note(log, "GuildRoster", 109.6)
    T.eq(Asks.Blame(log, 110, "Ihr macht das zu schnell."),
      'Guildy: the server said "Ihr macht das zu schnell." 0.4 s after GuildRoster (also in the last 10 s: QueryGuildEventLog x2)')
  end)

  T.it("says nothing when Guildy asked nothing in the 2 seconds before", function()
    local log = Asks.New()
    Asks.Note(log, "GuildRoster", 100)
    T.eq(Asks.Blame(log, 102.5, "x"), nil)
    T.eq(Asks.Blame(Asks.New(), 10, "x"), nil)
  end)

  T.it("reports at most once a minute", function()
    local log = Asks.New()
    Asks.Note(log, "GuildRoster", 100)
    T.truthy(Asks.Blame(log, 100.5, "x"), "first report")
    Asks.Note(log, "GuildRoster", 130)
    T.eq(Asks.Blame(log, 130.5, "x"), nil)
    Asks.Note(log, "OpenCalendar", 161)
    T.truthy(Asks.Blame(log, 161.2, "x"):find("after OpenCalendar", 1, true), "a minute later again")
  end)

  T.it("keeps only the last 20 requests", function()
    local log = Asks.New()
    for n = 1, 50 do Asks.Note(log, "GuildRoster", n) end
    T.eq(#log.list, 20)
  end)

  T.it("names the request alone when nothing else came before", function()
    local log = Asks.New()
    Asks.Note(log, "NotifyInspect", 50)
    T.eq(Asks.Blame(log, 51, "Zu schnell"), 'Guildy: the server said "Zu schnell" 1.0 s after NotifyInspect')
  end)
end)
