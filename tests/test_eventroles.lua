-- The roles members choose for guild events (Core/EventRoles.lua)
local T = ...
local ns = T.pureNs()
local R = ns.EventRoles

local NOW = 1800000000
local KEY = "Kern@29424960"
local function Anyone() return true end
local function Nobody() return false end

T.describe("Event roles", function()
  T.it("takes a member's own choice and finds it again", function()
    local guild = {}
    T.eq(R.Apply(guild, { k = KEY, n = "Au Tsch", r = "heal", ts = NOW, by = "Au Tsch" }, NOW, Nobody), true)
    T.eq(R.Get(guild, KEY, "Au Tsch"), "heal")
    T.eq(R.Get(guild, KEY, "au tsch"), "heal", "by name key")
    T.eq(R.Get(guild, KEY, "Ran Fred"), nil)
    T.eq(R.Get(guild, "Other@1", "Au Tsch"), nil)
  end)

  T.it("takes someone else's choice only where allowed", function()
    local guild = {}
    local entry = { k = KEY, n = "Au Tsch", r = "tank", ts = NOW, by = "Makira Farron" }
    T.eq(R.Apply(guild, entry, NOW, Nobody), false)
    T.eq(R.Get(guild, KEY, "Au Tsch"), nil)
    T.eq(R.Apply(guild, entry, NOW, Anyone), true)
    T.eq(R.Get(guild, KEY, "Au Tsch"), "tank")
  end)

  T.it("keeps the newest choice, and auto takes one back", function()
    local guild = {}
    R.Apply(guild, { k = KEY, n = "Au Tsch", r = "heal", ts = NOW, by = "Au Tsch" }, NOW, Nobody)
    T.eq(R.Apply(guild, { k = KEY, n = "Au Tsch", r = "tank", ts = NOW - 5, by = "Au Tsch" }, NOW, Nobody), false)
    T.eq(R.Get(guild, KEY, "Au Tsch"), "heal")
    T.eq(R.Apply(guild, { k = KEY, n = "Au Tsch", r = "auto", ts = NOW + 5, by = "Au Tsch" }, NOW, Nobody), true)
    T.eq(R.Get(guild, KEY, "Au Tsch"), nil)
    T.eq(R.Record(guild, KEY, "Au Tsch").r, "auto")
  end)

  T.it("refuses what is malformed", function()
    local guild = {}
    T.eq(R.Apply(guild, nil, NOW, Anyone), false)
    T.eq(R.Apply(guild, { k = "no stamp", n = "A", r = "tank", ts = NOW, by = "A" }, NOW, Anyone), false)
    T.eq(R.Apply(guild, { k = KEY, n = "A", r = "bard", ts = NOW, by = "A" }, NOW, Anyone), false)
    T.eq(R.Apply(guild, { k = KEY, n = "A", r = "tank", ts = NOW + 7200, by = "A" }, NOW, Anyone), false)
    T.eq(R.Apply(guild, { k = KEY, n = "", r = "tank", ts = NOW, by = "A" }, NOW, Anyone), false)
    T.eq(guild.eventRoles, nil)
  end)

  T.it("takes choices only for events not long over and not far ahead", function()
    local guild, now = {}, 29424960
    local function Try(stamp, name)
      return R.Apply(guild, { k = "E@" .. stamp, n = name, r = "tank", ts = NOW, by = name }, NOW, Nobody, now)
    end
    T.eq(Try(now - R.KEEP - 1, "A"), false)
    T.eq(Try(now + R.AHEAD + 1, "B"), false)
    T.eq(Try(now + 60, "C"), true)
    local long = ("Ж"):rep(31) .. "@" .. now
    T.eq(R.Apply(guild, { k = long, n = "D", r = "dps", ts = NOW, by = "D" }, NOW, Nobody, now), true, "31 Cyrillic letters")
  end)

  T.it("drops the choices of events long over", function()
    local guild = {}
    local old, soon = "Alt@1000", "Bald@" .. (1000 + 5 * 1440)
    R.Apply(guild, { k = old, n = "A", r = "tank", ts = NOW, by = "A" }, NOW, Nobody)
    R.Apply(guild, { k = soon, n = "A", r = "dps", ts = NOW, by = "A" }, NOW, Nobody)
    R.Prune(guild, 1000 + 4 * 1440)
    T.eq(R.Get(guild, old, "A"), nil)
    T.eq(R.Get(guild, soon, "A"), "dps")
  end)

  T.it("puts every choice on the wire and tells who is ahead", function()
    local guild, other = {}, {}
    for i = 1, R.MAX_WIRE + 3 do
      R.Apply(guild, { k = KEY, n = "Member " .. i, r = "dps", ts = NOW + i, by = "Member " .. i }, NOW + 100, Nobody)
    end
    local lists = R.Wire(guild)
    T.eq(#lists, 2)
    T.eq(#lists[1], R.MAX_WIRE)
    T.eq(lists[1][1].n, "Member " .. (R.MAX_WIRE + 3), "newest first")
    local mine = R.Digest(guild)
    T.eq(mine.n, R.MAX_WIRE + 3)
    T.eq(R.Ahead(mine, R.Digest(other)), true)
    T.eq(R.Ahead(R.Digest(other), mine), false)
    for _, list in ipairs(lists) do
      for _, entry in ipairs(list) do R.Apply(other, entry, NOW + 100, Nobody) end
    end
    T.eq(R.Ahead(mine, R.Digest(other)), false)
    T.eq(R.Ahead(mine, nil), false)
  end)
end)
