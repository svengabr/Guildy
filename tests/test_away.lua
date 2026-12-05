-- What happened while the player was away (Core/Away.lua): counted from the guild event log, the news and
-- the bank's logs since the last logout, said once after a login (Game/Away.lua) and marked in the feed.
local T = ...
local ns = T.pureNs()
local Away, News, Bank = ns.Away, ns.News, ns.Bank

local NOW = 1700000000
local SINCE = NOW - 2 * 86400

T.describe("Away.Summary", function()
  T.it("counts what happened since the last logout, nothing older", function()
    local log = {
      { kind = "join", at = NOW - 3600 }, { kind = "join", at = NOW - 7200 }, { kind = "quit", at = NOW - 100 },
      { kind = "remove", at = NOW - 50 }, { kind = "promote", at = NOW - 10 }, { kind = "demote", at = NOW - 10 },
      { kind = "invite", at = NOW - 10 }, { kind = "join", at = SINCE - 1 }, { kind = "motd", at = NOW },
    }
    local news = { { k = "loot", at = NOW - 10 }, { k = "loot", at = SINCE - 10 }, { k = "legacy", at = NOW },
      { k = "level", at = NOW } }
    local rows = {
      { log = Bank.MONEY, e = { k = "deposit", c = 50000, ts = NOW - 10 } },
      { log = Bank.MONEY, e = { k = "repair", c = 2000, ts = NOW - 10 } },
      { log = Bank.MONEY, e = { k = "withdraw", c = 10000, ts = SINCE - 10 } },
      { log = "1", e = { k = "deposit", n = 20, ts = NOW - 10 } },
      { log = "1", e = { k = "withdraw", n = 5, ts = NOW - 10 } },
      { log = "1", e = { k = "move", n = 3, ts = NOW - 10 } },
      { log = "1", e = { k = "gap", ts = NOW } },
    }
    local s = Away.Summary(SINCE, log, news, rows)
    T.eq({ s.joined, s.left, s.invited, s.promoted, s.demoted }, { 2, 2, 1, 1, 1 })
    T.eq({ s.loot, s.legacy, s.levels }, { 1, 1, 1 })
    T.eq({ s.goldIn, s.goldOut, s.itemsIn, s.itemsOut }, { 50000, 2000, 20, 5 })
    T.eq(s.any, true)
  end)

  T.it("says nothing happened when nothing did", function()
    local s = Away.Summary(SINCE, { { kind = "join", at = SINCE - 5 } }, {}, {})
    T.eq(s.any, false)
    T.eq(Away.Parts(s, {}, tostring), {})
  end)

  T.it("names only what happened, in a fixed order", function()
    local L = setmetatable({}, { __index = function(_, key) return key .. ":%s" end })
    L.AWAY_GOLD = "gold %s %s"
    L.AWAY_ITEMS = "items %d %d"
    local s = Away.Summary(SINCE, { { kind = "promote", at = NOW }, { kind = "join", at = NOW } }, {},
      { { log = Bank.MONEY, e = { k = "deposit", c = 7, ts = NOW } } })
    T.eq(Away.Parts(s, L, function(c) return c .. "c" end), { "AWAY_JOINED:1", "AWAY_PROMOTED:1", "gold 7c 0c" })
  end)

  T.it("is due once per logout, after ten minutes away or more", function()
    T.eq(Away.Due(NOW - 3600, NOW, nil), true)
    T.eq(Away.Due(NOW - 3600, NOW, NOW - 3600), false, "already said (a /reload)")
    T.eq(Away.Due(NOW - 60, NOW, nil), false, "a quick relog")
    T.eq(Away.Due(nil, NOW, nil), false, "never logged out with Guildy")
  end)
end)

T.describe("The feed's line for the last visit", function()
  local function Day(at) return math.floor(at / 86400) end
  local function Kinds(rows)
    local list = {}
    for n, row in ipairs(rows) do list[n] = row.row end
    return list
  end
  local log = { { kind = "join", text = "new", at = NOW - 60 }, { kind = "quit", text = "old", at = SINCE - 60 } }

  T.it("stands after what is new since the last visit", function()
    local rows = News.Feed({}, log, "all", Day, SINCE)
    T.eq(Kinds(rows), { "day", "log", "since", "day", "log" })
    T.eq(rows[3].at, SINCE)
  end)

  T.it("is left out when nothing is new, everything is, or no visit is known", function()
    T.eq(Kinds(News.Feed({}, { log[2] }, "all", Day, SINCE)), { "day", "log" })
    T.eq(Kinds(News.Feed({}, { log[1] }, "all", Day, SINCE)), { "day", "log" })
    T.eq(Kinds(News.Feed({}, log, "all", Day)), { "day", "log", "day", "log" })
  end)
end)

T.describe("Away lists", function()
  T.it("names who came, went and changed rank, newest first", function()
    local log = {
      { kind = "join", p1 = "Ylva", at = NOW - 300 }, { kind = "join", p1 = "Orla", at = NOW - 100 },
      { kind = "quit", p1 = "Calla", at = NOW - 200 }, { kind = "remove", p1 = "Alva", p2 = "Dana", at = NOW - 50 },
      { kind = "promote", p1 = "Alva", p2 = "Imke", rank = "Veteran", at = NOW - 10 },
      { kind = "demote", p1 = "Alva", p2 = "Jorin", rank = "Rekrut", at = NOW - 20 },
    }
    local s = Away.Summary(SINCE, log, {}, {})
    T.eq(s.list.joined, { { name = "Orla", at = NOW - 100 }, { name = "Ylva", at = NOW - 300 } })
    T.eq(s.list.left, { { name = "Dana", by = "Alva", at = NOW - 50, kind = "remove" },
      { name = "Calla", at = NOW - 200, kind = "quit" } })
    T.eq(s.list.ranks, { { name = "Imke", by = "Alva", rank = "Veteran", up = true, at = NOW - 10 },
      { name = "Jorin", by = "Alva", rank = "Rekrut", up = false, at = NOW - 20 } })
  end)

  T.it("keeps the news and the item the bank moved most, and the repairs", function()
    local news = { { k = "loot", p = "Silas", i = 1, q = 4, z = "Kern", at = NOW - 5 },
      { k = "loot", p = "Tara", i = 2, q = 4, z = "Kern", at = NOW - 9 },
      { k = "loot", p = "Finn", i = 3, q = 4, z = "Scholo", at = NOW - 1 },
      { k = "level", p = "Alva", i = 60, at = NOW }, { k = "legacy", p = "Pell", i = 9, at = NOW } }
    local rows = {
      { log = Bank.MONEY, e = { k = "repair", c = 4000, ts = NOW } },
      { log = "1", e = { k = "deposit", id = 7, nm = "Trank", n = 8, ts = NOW } },
      { log = "1", e = { k = "withdraw", id = 7, nm = "Trank", n = 2, ts = NOW } },
      { log = "1", e = { k = "withdraw", id = 8, nm = "Erz", n = 5, ts = NOW } },
    }
    local s = Away.Summary(SINCE, {}, news, rows)
    T.eq(#s.list.loot, 3)
    T.eq(s.list.loot[1].name, "Finn")
    T.eq({ Away.TopZone(s) }, { "Kern", 2 })
    T.eq(s.list.levels[1], { name = "Alva", i = 60, at = NOW })
    T.eq(s.repairs, 4000)
    T.eq(s.topItem, { key = "id:7", nm = "Trank", net = 6 })
  end)

  T.it("reads the mode: window by default, the old switch as off", function()
    T.eq(Away.Mode({}), "window")
    T.eq(Away.Mode({ awayMode = "chat" }), "chat")
    T.eq(Away.Mode({ awayMode = "nonsense" }), "window")
    T.eq(Away.Mode({ awaySummary = false }), "off")
    T.eq(Away.Mode(nil), "window")
  end)
end)

T.describe("When the summary comes after a login", function()
  local G = { FIRST = 30, QUIET = 15, LATEST = 120 }
  T.it("waits for the sharing to settle: half a minute at least, quiet for a while, two minutes at most", function()
    local w = dofile(T.testsDir .. "/wow.lua")(T, {})
    local Settled = w.ns.GameAway.Settled
    T.eq(Settled(20, 100), false, "too early")
    T.eq(Settled(G.FIRST, G.QUIET), true)
    T.eq(Settled(60, 3), false, "news still arriving")
    T.eq(Settled(G.LATEST, 0), true, "never longer than two minutes")
  end)
end)
