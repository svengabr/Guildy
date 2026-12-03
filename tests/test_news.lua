local T = ...
local ns = T.pureNs()
local News = ns.News

local NOW = 1800000000 -- a multiple of 600: NOW - 1 is the last second of a loot bucket
local DAY = 86400

local function Count(book)
  local n = 0
  for _ in pairs(book) do n = n + 1 end
  return n
end

local function Only(book)
  local _, entry = next(book)
  return entry
end

local function Loot(fields)
  local entry = { k = "loot", p = "Alva Abendrot", at = NOW, i = 19019, q = 4, z = "Geschmolzener Kern",
    w = { "Pell Quellgrund" } }
  for key, value in pairs(fields or {}) do entry[key] = value end
  return entry
end

T.describe("News store", function()
  T.it("keeps one loot entry for a drop seen by two users across a bucket boundary", function()
    local book = {}
    T.truthy(News.Add(book, Loot({ at = NOW - 1, q = 5 }), NOW), "first add")
    local _, changed = News.Add(book, Loot({ at = NOW + 2, q = 5, w = { "Ylva Sturmwind" } }), NOW + 2)
    T.eq(changed, true)
    T.eq(Count(book), 1)
    local entry = Only(book)
    T.eq(entry.at, NOW - 1)
    T.eq(entry.w, { "Pell Quellgrund", "Ylva Sturmwind" })
    local _, again = News.Add(book, Loot({ at = NOW + 3, q = 5, w = { "ylva sturmwind" } }), NOW + 3)
    T.eq(again, false)
    T.eq(Count(book), 1)
  end)

  T.it("keeps two drops of the same item eleven minutes apart", function()
    local book = {}
    News.Add(book, Loot({ at = NOW }), NOW + 700)
    News.Add(book, Loot({ at = NOW + 660 }), NOW + 700)
    T.eq(Count(book), 2)
  end)

  T.it("keeps legacy once per member and day, level once per member", function()
    local book = {}
    News.Add(book, { k = "legacy", p = "Alva Abendrot", at = NOW + 10, i = 61504 }, NOW + 100)
    News.Add(book, { k = "legacy", p = "Alva Abendrot", at = NOW + 50, i = 61504, w = { "Pell Quellgrund" } }, NOW + 100)
    T.eq(Count(book), 1)
    News.Add(book, { k = "level", p = "Alva Abendrot", at = NOW - 7 * DAY, i = 60 }, NOW)
    News.Add(book, { k = "level", p = "Alva Abendrot", at = NOW, i = 60 }, NOW)
    T.eq(Count(book), 2)
  end)

  T.it("drops what it cannot trust", function()
    local bad = {
      Loot({ k = "toy" }), Loot({ at = NOW + 3601 }), Loot({ at = NOW - 31 * DAY }), Loot({ p = "Alva |cffAbendrot" }),
      Loot({ p = string.rep("a", 65) }), Loot({ q = 3 }), Loot({ i = 0 }), Loot({ i = 1.5 }), Loot({ z = "Kern|r" }),
      { k = "level", p = "Alva Abendrot", at = NOW, i = 300 }, Loot({ p = 42 }), Loot({ at = "x" }), "nope",
    }
    for n, entry in ipairs(bad) do
      local book = {}
      T.eq(News.Add(book, entry, NOW), nil, "bad entry " .. n)
      T.eq(Count(book), 0, "bad entry " .. n)
    end
    local book = {}
    T.truthy(News.Add(book, Loot({ q = 2, m = true }), NOW), "a green mount stays")
    local many = {}
    for n = 1, 10 do many[n] = "Zeuge Nummer" .. string.char(64 + n) end
    local entry = News.Add({}, Loot({ w = many }), NOW)
    T.eq(#entry.w, 5)
    T.eq(entry.w[1], many[1])
  end)

  T.it("looks at 2000 entries of a list and keeps 400", function()
    local list = {}
    for n = 1, 5000 do list[n] = Loot({ i = n, at = NOW - n }) end
    local book = {}
    T.eq(News.Apply(book, list, NOW), true)
    T.eq(Count(book), 400)
    T.eq(News.Apply(book, "nope", NOW), false)
  end)

  T.it("prunes to 30 days and 400 entries, oldest first", function()
    local book = {}
    for n = 1, 410 do News.Add(book, Loot({ i = n, at = NOW - n * 60 }), NOW) end
    T.eq(Count(book), 400)
    local oldest = math.huge
    for _, entry in pairs(book) do oldest = math.min(oldest, entry.at) end
    T.eq(oldest, NOW - 400 * 60)
    local old = {}
    News.Add(old, Loot({ at = NOW - 29 * DAY }), NOW)
    News.Prune(old, NOW + 2 * DAY)
    T.eq(Count(old), 0)
  end)

  T.it("changes the digest when a witness is merged; Ahead and Differs as the blacklist", function()
    local book = {}
    News.Add(book, Loot(), NOW)
    local before = News.Digest(book)
    News.Add(book, Loot({ w = { "Ylva Sturmwind" } }), NOW)
    local after = News.Digest(book)
    T.eq(after.n, 1)
    T.eq(after.m, NOW)
    T.eq(News.Differs(before, after), true)
    T.eq(News.Differs(after, { n = after.n, m = after.m, s = after.s }), false)
    T.eq(News.Differs(after, nil), true)
    T.eq(News.Ahead({ n = 2, m = 5, s = 1 }, { n = 1, m = 5, s = 9 }), true)
    T.eq(News.Ahead({ n = 1, m = 4, s = 0 }, { n = 9, m = 5, s = 0 }), false)
    T.eq(News.Digest(nil), { n = 0, m = 0, s = 0 })
  end)

  T.it("wires 20 entries a message and takes them back", function()
    local book = {}
    for n = 1, 45 do News.Add(book, Loot({ i = n, at = NOW - n }), NOW) end
    local wire = News.Wire(book)
    T.eq(#wire, 3)
    T.eq({ #wire[1], #wire[2], #wire[3] }, { 20, 20, 5 })
    local copy = {}
    for _, list in ipairs(wire) do News.Apply(copy, list, NOW) end
    T.eq(News.Digest(copy), News.Digest(book))
  end)

  T.it("counts distinct witnesses", function()
    local book = {}
    News.Add(book, Loot({ w = { "Pell Quellgrund" } }), NOW)
    News.Add(book, Loot({ i = 2, w = { "pell quellgrund", "Ylva Sturmwind" } }), NOW)
    T.eq(News.SharedBy(book), 2)
  end)

  T.it("lists entries newest first", function()
    local book = {}
    News.Add(book, Loot({ i = 1, at = NOW - 100 }), NOW)
    News.Add(book, Loot({ i = 2, at = NOW }), NOW)
    local list = News.Sorted(book)
    T.eq({ list[1].i, list[2].i }, { 2, 1 })
  end)
end)
