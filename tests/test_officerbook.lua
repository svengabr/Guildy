-- Mains and nicknames set by officers, the rules (Core/OfficerBook.lua)
local T = ...
local ns = T.pureNs()
local OB = ns.OfficerBook

local NOW = 1800000000
local OFFICERS = { ["bob stone"] = true, ["ada north"] = true }
local function IsOfficer(name) return OFFICERS[ns.Names.Key(name)] == true end
local function M(key, name, level, note) return { key = key, name = name, level = level, note = note } end
local ROSTER = { M("ran fred", "Ran Fred", 60), M("fred wild", "Fred Wild", 30), M("xii light", "Xii Light", 20),
  M("solo man", "Solo Man", 60) }
local IN = { ["ran fred"] = true, ["fred wild"] = true, ["xii light"] = true, ["solo man"] = true }

T.describe("OfficerBook", function()
  T.it("keeps a nickname short, on one line and without markup", function()
    T.eq(OB.CleanNick("  Sven  "), "Sven")
    T.eq(OB.CleanNick("|cffff0000Sv\nen|r"), "cffff0000Sv enr")
    T.eq(OB.CleanNick(string.rep("ü", 25)), string.rep("ü", 20))
    T.eq(OB.CleanNick("   "), "")
    T.eq(OB.CleanNick(nil), "")
  end)

  T.it("sets a main, no alt, and takes it back", function()
    local book = {}
    T.eq(#OB.SetMain(book, "Fred Wild", "Ran Fred", "Bob Stone", NOW), 1)
    T.eq(OB.Mains(book, {}, IN), { ["fred wild"] = "ran fred" })
    OB.SetMain(book, "Fred Wild", false, "Bob Stone", NOW + 1)
    T.eq(OB.Mains(book, {}, IN), { ["fred wild"] = false })
    OB.SetMain(book, "Fred Wild", "", "Bob Stone", NOW + 2)
    T.eq(OB.Mains(book, {}, IN), {})
    T.eq(OB.SetMain(book, "Fred Wild", "Fred Wild", "Bob Stone", NOW), nil, "never its own main")
  end)

  T.it("swaps main and alt without a circle, also over a chain", function()
    local book = {}
    OB.SetMain(book, "Fred Wild", "Ran Fred", "Bob Stone", NOW)
    T.eq(#OB.SetMain(book, "Ran Fred", "Fred Wild", "Bob Stone", NOW), 2)
    T.eq(OB.Mains(book, {}, IN), { ["ran fred"] = "fred wild" })
    OB.SetMain(book, "Fred Wild", "Xii Light", "Bob Stone", NOW)
    T.eq(OB.Mains(book, {}, IN), { ["ran fred"] = "xii light", ["fred wild"] = "xii light" })
    OB.SetMain(book, "Xii Light", "Ran Fred", "Bob Stone", NOW)
    T.eq(OB.Mains(book, {}, IN), { ["xii light"] = "ran fred", ["fred wild"] = "ran fred" },
      "the one named as the main is on top")
  end)

  T.it("ends a circle two officers made at the same time", function()
    local function F(v) return { v = v, by = "Bob Stone", ts = NOW } end
    local book = { ["ran fred"] = { n = "Ran Fred", m = F("Fred Wild") }, ["fred wild"] = { n = "Fred Wild", m = F("Ran Fred") },
      ["solo man"] = { n = "Solo Man", m = F("Ran Fred") } }
    T.eq(OB.Mains(book, {}, IN), { ["ran fred"] = "fred wild", ["solo man"] = "fred wild" })
  end)

  T.it("counts after what the player set by hand, and not for a main who left", function()
    local book = {}
    OB.SetMain(book, "Fred Wild", "Ran Fred", "Bob Stone", NOW)
    OB.SetMain(book, "Xii Light", "Gone Away", "Bob Stone", NOW)
    T.eq(OB.Mains(book, {}, IN), { ["fred wild"] = "ran fred" })
    T.eq(OB.Mains(book, { ["fred wild"] = "solo man" }, IN), { ["fred wild"] = "solo man" })
    T.eq(OB.Mains(book, { ["fred wild"] = false }, IN), { ["fred wild"] = false })
    T.eq(OB.Mains(book, { ["xii light"] = "fred wild" }, IN), { ["xii light"] = "fred wild" }, "a main by hand is no alt")
    local manual = { a = "b" }
    T.eq(OB.Mains({}, manual, IN), manual)
    T.eq(OB.Mains(nil, nil, IN), {})
  end)

  T.it("does not tear the other characters of a shared list apart", function()
    local book = {}
    OB.SetMain(book, "Fred Wild", "Ran Fred", "Bob Stone", NOW)
    local families = { ["fred wild"] = { ts = 1, chars = { "Fred Wild", "Ran Fred", "Xii Light" } } }
    local mains = ns.Family.Mains(ROSTER, families, {}, OB.Mains(book, {}, IN))
    T.eq(mains, { ["fred wild"] = "ran fred", ["ran fred"] = "ran fred", ["xii light"] = "ran fred" })
  end)

  T.it("shows a nickname on all characters of the player", function()
    local book = {}
    local mains = { ["ran fred"] = "ran fred", ["fred wild"] = "ran fred" }
    OB.SetNick(book, "Ran Fred", "Sven", { "Fred Wild" }, "Bob Stone", NOW)
    T.eq(OB.Nicks(book, ROSTER, mains), { ["ran fred"] = "Sven", ["fred wild"] = "Sven" })
    -- another main later: the nickname stays with the player
    T.eq(OB.Nicks(book, ROSTER, { ["ran fred"] = "fred wild", ["fred wild"] = "fred wild", ["xii light"] = "fred wild" }),
      { ["ran fred"] = "Sven", ["fred wild"] = "Sven", ["xii light"] = "Sven" })
    -- a new one on the new main takes the place of the old
    T.eq(#OB.SetNick(book, "Fred Wild", "Svenni", { "Ran Fred" }, "Ada North", NOW), 2)
    T.eq(OB.Nicks(book, ROSTER, mains), { ["ran fred"] = "Svenni", ["fred wild"] = "Svenni" })
    OB.SetNick(book, "Fred Wild", "", {}, "Ada North", NOW)
    T.eq(OB.Nicks(book, ROSTER, mains), {})
  end)
end)

T.describe("OfficerBook between Guildy users", function()
  local function Item(v, by, ts, field) return { n = "Fred Wild", [field or "m"] = { v = v, by = by, ts = ts } } end

  T.it("takes values of officers, from anyone", function()
    local book = {}
    T.eq(OB.Apply(book, { Item("Ran Fred", "Bob Stone", NOW) }, "Some One", NOW, IsOfficer), true)
    T.eq(book["fred wild"], { n = "Fred Wild", m = { v = "Ran Fred", by = "Bob Stone", ts = NOW } })
    T.eq(OB.Apply(book, { Item("Ran Fred", "Bob Stone", NOW) }, "Some One", NOW, IsOfficer), false, "nothing new")
    T.eq(OB.Apply(book, { Item("Solo Man", "Some One", NOW + 5) }, "Some One", NOW, IsOfficer), false)
  end)

  T.it("takes what an officer set who left, when an officer passes it on", function()
    local book = {}
    T.eq(OB.Apply(book, { Item("Sven", "Gone Away", NOW, "k") }, "Some One", NOW, IsOfficer), false)
    T.eq(OB.Apply(book, { Item("Sven", "Gone Away", NOW, "k") }, "Ada North", NOW, IsOfficer), true)
  end)

  T.it("keeps the newest per field, and what was taken back stays so", function()
    local mine, theirs = {}, {}
    OB.SetMain(mine, "Fred Wild", "Ran Fred", "Bob Stone", NOW)
    OB.SetNick(theirs, "Fred Wild", "Sven", {}, "Ada North", NOW + 1)
    local old = OB.Wire(mine)[1]
    OB.Apply(mine, OB.Wire(theirs)[1], "Ada North", NOW, IsOfficer)
    T.eq({ mine["fred wild"].m.v, mine["fred wild"].k.v }, { "Ran Fred", "Sven" })
    OB.SetMain(mine, "Fred Wild", "", "Bob Stone", NOW) -- in the same second
    T.eq(mine["fred wild"].m.ts, NOW + 1)
    T.eq(OB.Apply(mine, old, "Bob Stone", NOW, IsOfficer), false)
    T.eq(mine["fred wild"].m.v, "")
  end)

  T.it("ends on the same value everywhere when two officers set one at the same time", function()
    local a, b = Item("Ran Fred", "Bob Stone", NOW), Item("Solo Man", "Ada North", NOW)
    local one, two = {}, {}
    OB.Apply(one, { a, b }, "Bob Stone", NOW, IsOfficer)
    OB.Apply(two, { b, a }, "Bob Stone", NOW, IsOfficer)
    T.eq(one, two)
    T.eq(one["fred wild"].m.v, "Ran Fred")
  end)

  T.it("drops what is malformed", function()
    local book = {}
    for _, item in ipairs({ 5, {}, { n = 7, m = { v = "Ran Fred", by = "Bob Stone", ts = NOW } }, { n = "Fred Wild", m = 3 },
      Item(true, "Bob Stone", NOW), Item(nil, "Bob Stone", NOW), Item("Ran Fred", nil, NOW), Item("Ran Fred", "Bob Stone", "x"),
      Item("Ran Fred", "Bob Stone", NOW + 7200), Item("Ran Fred", "Bob Stone", 0 / 0), Item("Fred Wild", "Bob Stone", NOW),
      Item("|Hx|hRan", "Bob Stone", NOW), Item(false, "Bob Stone", NOW, "k"), Item(string.rep("a", 99), "Bob Stone", NOW) }) do
      T.eq(OB.Apply(book, { item }, "Bob Stone", NOW, IsOfficer), false)
    end
    T.eq(OB.Apply(book, nil, "Bob Stone", NOW, IsOfficer), false)
    T.eq(book, {})
  end)

  T.it("tells two officers in the same second apart, and both sides offer", function()
    local one, two = {}, {}
    OB.Apply(one, { Item("Ran Fred", "Bob Stone", NOW) }, "x", NOW, IsOfficer)
    OB.Apply(two, { Item("Solo Man", "Ada North", NOW) }, "x", NOW, IsOfficer)
    T.eq({ OB.Ahead(OB.Digest(one), OB.Digest(two)), OB.Ahead(OB.Digest(two), OB.Digest(one)) }, { true, true })
    OB.Apply(two, OB.Wire(one)[1], "x", NOW, IsOfficer)
    T.eq(OB.Digest(one), OB.Digest(two))
  end)

  T.it("throws away what a damaged file left", function()
    local good = { v = false, by = "Bob Stone", ts = NOW }
    local guild = { officerBook = { a = 5, b = { n = "B Bb", m = 5, k = {} }, c = { n = "C Cc", m = good, k = good }, d = {} } }
    T.eq(OB.Book(guild), { b = { n = "B Bb" }, c = { n = "C Cc", m = good } })
    T.eq(OB.Book({ officerBook = 7 }), {})
  end)

  T.it("goes out 40 entries a message and offers only what the other side lacks", function()
    local book = {}
    for i = 1, 41 do OB.SetNick(book, "Aa" .. string.char(97 + i % 26, 97 + math.floor(i / 26)) .. " Bee", "N" .. i, {}, "Bob Stone", NOW + i) end
    local wire = OB.Wire(book)
    T.eq({ #wire, #wire[1], #wire[2] }, { 2, 40, 1 })
    local digest = OB.Digest(book)
    T.eq({ digest.n, digest.m }, { 41, NOW + 41 })
    T.eq(OB.Ahead(digest, OB.Digest({})), true)
    T.eq(OB.Ahead(OB.Digest({}), digest), false)
    T.eq(OB.Ahead(digest, digest), false)
  end)
end)
