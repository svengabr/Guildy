local T = ...
local ns = T.pureNs()
local Search = ns.Search

local entries = {
  { memberName = "Zed", skillLine = 171, spellID = 1, recipeName = "Elixir of Lion's Strength", online = false },
  { memberName = "Amy", skillLine = 171, spellID = 1, recipeName = "Elixir of Lion's Strength", online = true },
  { memberName = "Bob", skillLine = 171, spellID = 2, recipeName = "Minor Healing Potion" },
  { memberName = "Cat", skillLine = 171, spellID = 3, recipeName = "Strong Troll's Blood Elixir" },
}

local function names(list)
  local out = {}
  for i, e in ipairs(list) do out[i] = e.memberName or e.name end
  return out
end

T.describe("Search.CanSort", function()
  T.it("knows the fields the members list sorts by", function()
    T.eq(Search.CanSort("level"), true)
    T.eq(Search.CanSort("ilvl"), true)
    T.eq(Search.CanSort("nonsense"), false)
    T.eq(Search.CanSort(nil), false)
    T.eq(Search.CanSort(3), false)
  end)
end)

T.describe("Search.FormatToPattern", function()
  T.it("matches client system messages", function()
    T.eq(("Xii Lightspark ist der Gilde beigetreten."):match(Search.FormatToPattern("%s ist der Gilde beigetreten.")), "Xii Lightspark")
    local a, b, c = ("Ran Fred hat Syd zu Haifutter (2) befördert."):match(Search.FormatToPattern("%1$s hat %2$s zu %3$s (%d) befördert."))
    T.eq({ a, b, c }, { "Ran Fred", "Syd", "Haifutter" })
    T.eq(("x"):match(Search.FormatToPattern("%s joined.")), nil)
  end)
end)

T.describe("Search.Recipes", function()
  T.it("puts prefix matches and online members first", function()
    T.eq(names(Search.Recipes(entries, "elixir")), { "Amy", "Zed", "Cat" })
  end)
  T.it("treats pattern characters as text", function()
    T.eq(names(Search.Recipes(entries, "[Elixir")), {})
    T.eq(names(Search.Recipes(entries, "%")), {})
    T.eq(names(Search.Recipes(entries, "lion's")), { "Amy", "Zed" })
  end)
  T.it("accepts links", function()
    T.eq(names(Search.Recipes(entries, "|cffffffff|Hitem:3391::::|h[Elixir of Lion's Strength]|h|r")), { "Amy", "Zed" })
  end)
  T.it("returns nothing for an empty query", function()
    T.eq(Search.Recipes(entries, "  "), {})
  end)
end)

T.describe("Search.GroupRecipes", function()
  T.it("lists each recipe once with its crafters in the given order", function()
    local groups = Search.GroupRecipes(Search.Recipes(entries, "elixir"))
    T.eq(#groups, 2)
    T.eq(groups[1].recipeName, "Elixir of Lion's Strength")
    T.eq(groups[1].spellID, 1)
    T.eq(groups[1].skillLine, 171)
    T.eq(names(groups[1].entries), { "Amy", "Zed" })
    T.eq(groups[1].online, 1)
    T.eq(names(groups[2].entries), { "Cat" })
    T.eq(groups[2].online, 0)
  end)
  T.it("gives nothing for nothing", function()
    T.eq(Search.GroupRecipes({}), {})
  end)
end)

local members = {
  { name = "Ran Fred", level = 16, classFile = "DRUID", zone = "Stormwind", online = true, rankIndex = 1 },
  { name = "Makira Farron", level = 16, classFile = "PALADIN", zone = "Ironforge", online = false, daysOffline = 1, rankIndex = 1 },
  { name = "Eziiria Ash", level = 25, classFile = "PALADIN", zone = "Wetlands", online = false, daysOffline = 40, rankIndex = 3, note = "Herb/Alch" },
}
local profs = { ["Eziiria Ash"] = { [182] = true } }
local function profsOf(m) return profs[m.name] end

T.describe("Search.Members", function()
  T.it("filters by class, bracket, profession and online", function()
    T.eq(names(Search.Members(members, { classFile = "PALADIN" })), { "Makira Farron", "Eziiria Ash" })
    T.eq(names(Search.Members(members, { rankIndex = 1 })), { "Ran Fred", "Makira Farron" })
    T.eq(names(Search.Members(members, { bracket = 3 })), { "Eziiria Ash" })
    T.eq(names(Search.Members(members, { skillLine = 182 }, nil, profsOf)), { "Eziiria Ash" })
    T.eq(names(Search.Members(members, { onlineOnly = true })), { "Ran Fred" })
    T.eq(names(Search.Members(members, { activeDays = 30 })), { "Ran Fred", "Makira Farron" })
  end)
  T.it("leaves out the hidden ranks and classes", function()
    T.eq(names(Search.Members(members, { notRank = { [1] = true } })), { "Eziiria Ash" })
    T.eq(names(Search.Members(members, { notClass = { PALADIN = true } })), { "Ran Fred" })
    T.eq(names(Search.Members(members, { notRank = {}, notClass = {} })), names(members))
  end)
  T.it("searches name, zone and note", function()
    T.eq(names(Search.Members(members, nil, "iron")), { "Makira Farron" })
    T.eq(names(Search.Members(members, nil, "alch")), { "Eziiria Ash" })
  end)
  T.it("sorts by last online with online first", function()
    local list = { members[3], members[2], members[1] }
    T.eq(names(Search.SortMembers(list, "lastOnline")), { "Ran Fred", "Makira Farron", "Eziiria Ash" })
    T.eq(names(Search.SortMembers(list, "level", true)), { "Eziiria Ash", "Makira Farron", "Ran Fred" })
  end)
end)

T.describe("Search.Neighbours", function()
  local on = { a = true, c = true, d = true, f = true }
  local function online(k) return on[k] == true end
  local order = { "a", "b", "c", "d", "e", "f" }

  T.it("skips offline members and wraps around", function()
    T.eq({ Search.Neighbours(order, "c", online) }, { "a", "d", 2, 4 })
    T.eq({ Search.Neighbours(order, "a", online) }, { "f", "c", 1, 4 })
    T.eq({ Search.Neighbours(order, "f", online) }, { "d", "a", 4, 4 })
  end)

  T.it("offers nothing for an offline member or one outside the order", function()
    T.eq({ Search.Neighbours(order, "b", online) }, {})
    on.x = true
    T.eq({ Search.Neighbours(order, "x", online) }, {})
    on.x = nil
  end)

  T.it("has no neighbours when only this member is online", function()
    T.eq({ Search.Neighbours({ "a", "b" }, "a", online) }, { nil, nil, 1, 1 })
  end)
end)
