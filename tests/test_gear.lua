local T = ...
local ns = T.pureNs()
local G = ns.Gear

local NOW = 1800000000
local DAY = 86400

local function info(map)
  return function(link) local v = map[link] if v then return v[1], v[2] end end
end

local function rec(items, ts, src)
  return { ts = ts or NOW, src = src or "seen", race = 4, sex = 3, items = items }
end

T.describe("Gear", function()
  T.it("reads the fields of an item link", function()
    T.eq({ G.ParseLink("|cff0070dd|Hitem:12345:1887:0:0:0:0:-17:0:60|h[X]|h|r") }, { 12345, 1887, -17, 0 })
    T.eq({ G.ParseLink("item:7") }, { 7, 0, 0, 0 })
    T.eq({ G.ParseLink("item:7484:0:0:0:0:0:-17:2752512:46") }, { 7484, 0, -17, 2752512 })
    T.eq(G.ParseLink(nil), nil)
    T.eq(G.ParseLink("spell:12"), nil)
    T.eq(G.ItemString({ id = 7, e = 1887, s = -17 }), "item:7:1887:0:0:0:0:-17")
  end)

  T.it("keeps the unique ID a random suffix needs and builds the full item string with it", function()
    -- Classic random suffixes: a negative suffix ID, the suffix factor in the unique ID
    T.eq(G.ItemString({ id = 7484, e = 0, s = -17, u = 2752512 }), "item:7484:0:0:0:0:0:-17:2752512")
    local links = { [5] = "item:7484:0:0:0:0:0:-17:2752512:46", [1] = "item:10:0:0:0:0:0:0:99887766:46" }
    local map = { [links[5]] = { 2, 39 }, [links[1]] = { 2, 30 } }
    local items = G.FromLinks(links, nil, info(map))
    T.eq(items[5], { id = 7484, e = 0, s = -17, u = 2752512, l = 39, q = 2 })
    T.eq(items[1], { id = 10, e = 0, s = 0, l = 30, q = 2 }) -- no suffix: the unique ID is of no use
  end)

  -- WoW Forever runs the modern engine: a random suffix ("des Tigers") is a bonus ID in the link
  -- (item:id:enchant:gem1..4:suffix:unique:linkLevel:spec:modifiersMask:context:numBonusIDs:bonusID...),
  -- not a suffix ID. Without it the game gives the base item: no stats, the bare name.
  local TIGER_LINK = "|cff1eff00|Hitem:7484::::::::46::::2:6655:1700:::::|h[Waldläufertunika des Tigers]|h|r"
  T.it("reads the bonus IDs of a modern item link and rebuilds the item string with them", function()
    T.eq({ G.ParseLink(TIGER_LINK) }, { 7484, 0, 0, 0, { 6655, 1700 } })
    T.eq(select(5, G.ParseLink("item:7484:0:0:0:0:0:-17:2752512:46")), nil) -- no bonus count: none
    T.eq(select(5, G.ParseLink("item:7484::::::::46::::0")), nil)
    T.eq(select(5, G.ParseLink("item:7484::::::::46::::3:1:2")), nil) -- fewer IDs than the count: not trusted
    T.eq(G.ItemString({ id = 7484, e = 0, s = 0, b = { 6655, 1700 } }), "item:7484:0:0:0:0:0:0:0:0:0:0:0:2:6655:1700")
    T.eq(G.ItemString({ id = 7484, e = 1887, s = -17, u = 5, b = { 6655 } }), "item:7484:1887:0:0:0:0:-17:5:0:0:0:0:1:6655")
    T.eq({ G.ParseLink(G.ItemString({ id = 7484, e = 0, s = 0, b = { 6655, 1700 } })) }, { 7484, 0, 0, 0, { 6655, 1700 } })
    local items = G.FromLinks({ [5] = TIGER_LINK }, { [5] = 7484 }, info({ [TIGER_LINK] = { 2, 39 } }))
    T.eq(items[5], { id = 7484, e = 0, s = 0, l = 39, q = 2, b = { 6655, 1700 } })
  end)

  T.it("sends the bonus IDs beside the item list and reads them back", function()
    local r = rec({ [5] = { id = 7484, e = 0, s = 0, l = 39, q = 2, b = { 6655, 1700 } },
      [6] = { id = 600, e = 0, s = 0, l = 39, q = 2 } }, NOW, "self")
    local wire = G.Wire(r)
    T.eq(wire.i, { "5:7484:0:0:39:2", "6:600:0:0:39:2" })
    T.eq(wire.b, { "5:6655,1700" })
    T.eq(G.Validate(wire, NOW), r)
    T.eq(G.Wire(rec({ [6] = { id = 600, e = 0, s = 0, l = 39, q = 2 } })).b, nil)
    local bad = G.Validate({ ts = NOW, i = { "5:7484:0:0:39:2", "6:600:0:0:39:2" }, b = { "5:x", "6:1.5", "9:7", "5" } }, NOW)
    T.eq(bad.items[5].b, nil)
    T.eq(bad.items[6].b, nil)
  end)

  T.it("takes a record of the same time that carries more of the items than the stored one", function()
    local plain = { [5] = { id = 7484, e = 0, s = 0, l = 39, q = 2 } }
    local full = { [5] = { id = 7484, e = 0, s = 0, l = 39, q = 2, b = { 6655 } } }
    local book = { a = rec(plain, NOW, "seen") }
    T.eq(G.Merge(book, "a", rec(full, NOW, "relay")), true)
    T.eq(book.a.items[5].b, { 6655 })
    T.eq(G.Merge(book, "a", rec(plain, NOW, "self")), false) -- the poorer one never comes back at the same time
    T.eq(G.Merge(book, "a", rec(full, NOW, "relay")), false) -- the same again: nothing new
    T.eq(G.Merge(book, "a", rec(full, NOW - 1, "api")), false) -- older stays out, rich or not
  end)

  T.it("keeps the member's own record against a richer api or seen one of the same time (as bnet-sync)", function()
    local plain = { [5] = { id = 7484, e = 0, s = 0, l = 39, q = 2 } }
    local full = { [5] = { id = 7484, e = 0, s = 0, l = 39, q = 2, b = { 6655 }, st = { ITEM_MOD_AGILITY_SHORT = 13 } } }
    local book = { a = rec(plain, NOW, "self") }
    T.eq(G.Merge(book, "a", rec(full, NOW, "api")), false)
    T.eq(G.Merge(book, "a", rec(full, NOW, "seen")), false)
    T.eq(book.a.src, "self")
    T.eq(G.Merge(book, "a", rec(full, NOW + 1, "api")), true) -- a newer one does replace it
    book.a = rec(plain, NOW, "self")
    T.eq(G.Merge(book, "a", rec(full, NOW, "relay")), true) -- a relayed copy of the same reading, richer
  end)

  T.it("sends the unique ID and stored stats beside the item list, which old clients read unchanged", function()
    local r = rec({ [5] = { id = 7484, e = 0, s = -17, u = 2752512, l = 39, q = 2 },
      [6] = { id = 600, e = 0, s = 0, l = 39, q = 2, st = { ITEM_MOD_AGILITY_SHORT = 13, ITEM_MOD_STRENGTH_SHORT = 13 } },
      [7] = { id = 700, e = 0, s = 0, l = 39, q = 2, st = {} } }, NOW, "api")
    local wire = G.Wire(r)
    T.eq(wire.i, { "5:7484:0:-17:39:2", "6:600:0:0:39:2", "7:700:0:0:39:2" }) -- six fields, as before
    T.eq(wire.u, { "5:2752512" })
    T.eq(wire.t, { "6:AGILITY=13,STRENGTH=13", "7:" })
    T.eq(G.Validate(wire, NOW), r)
    -- an old client's message has neither
    T.eq(G.Validate({ ts = NOW, i = { "5:7484:0:-17:39:2" } }, NOW).items[5], { id = 7484, e = 0, s = -17, l = 39, q = 2 })
    -- wrong entries are dropped, the item stays
    local bad = G.Validate({ ts = NOW, i = { "5:7484:0:-17:39:2", "6:600:0:0:39:2" },
      u = { "5:1.5", "9:7", "x" }, t = { "6:AGILITY=x", "5:agility=3", "9:AGILITY=3" } }, NOW)
    T.eq(bad.items[5], { id = 7484, e = 0, s = -17, l = 39, q = 2 })
    T.eq(bad.items[6], { id = 600, e = 0, s = 0, l = 39, q = 2 })
  end)

  T.it("makes items from the links of a complete read only", function()
    local links = { [1] = "item:10:0", [4] = "item:44", [5] = "item:50:1887", [19] = "item:190" }
    local ids = { [1] = 10, [4] = 44, [5] = 50, [19] = 190 }
    local map = { ["item:10:0"] = { 2, 30 }, ["item:44"] = { 1, 1 }, ["item:50:1887"] = { 9, 40 }, ["item:190"] = { -1, 1 } }
    local items = G.FromLinks(links, ids, info(map))
    T.eq(items[5], { id = 50, e = 1887, s = 0, l = 40, q = 5 })
    T.eq(items[4].id, 44)
    T.eq(items[19].q, 0)
    T.eq(items[1], { id = 10, e = 0, s = 0, l = 30, q = 2 })
    ids[7] = 70 -- an item ID without its link: incomplete
    T.eq(G.FromLinks(links, ids, info(map)), nil)
    ids[7] = nil
    map["item:44"] = nil -- item info not loaded
    T.eq(G.FromLinks(links, ids, info(map)), nil)
  end)

  T.it("checks a record from the guild", function()
    local good = { ts = NOW, src = "self", r = 4, x = 3, i = { "5:12345:1887:0:52:3", "1:100:0:-17:50:2" } }
    T.eq(G.Validate(good, NOW), { ts = NOW, src = "self", race = 4, sex = 3, items = {
      [5] = { id = 12345, e = 1887, s = 0, l = 52, q = 3 }, [1] = { id = 100, e = 0, s = -17, l = 50, q = 2 } } })
    local bad = G.Validate({ ts = NOW, src = "boss", r = -1, x = 1, i = { "0:1:0:0:1:1", "20:1:0:0:1:1",
      "2:1.5:0:0:1:1", "3:5:0:0:1:9", "6:5:0:0:1.5:1", "7:5:0:0:10:1", "junk" } }, NOW)
    T.eq(bad, { ts = NOW, src = "relay", items = { [7] = { id = 5, e = 0, s = 0, l = 10, q = 1 } } })
    T.eq(G.Validate({ ts = NOW + 301, i = {} }, NOW), nil)
    T.eq(G.Validate({ i = {} }, NOW), nil)
    T.eq(G.Validate("x", NOW), nil)
    T.eq(G.Validate({ ts = NOW, r = 2.5, x = 2, i = { "1:1:0:0:1:1" } }, NOW).race, nil)
    local many = {}
    for i = 1, 40 do many[i] = ((i - 1) % 19 + 1) .. ":" .. (1000 + i) .. ":0:0:10:2" end
    local read = G.Validate({ ts = NOW, i = many }, NOW)
    T.eq(read.items[19].id, 1019) -- the first 19 strings only
    T.eq(read.items[1].id, 1001)
  end)

  T.it("refuses a record without items, so it never wipes good gear", function()
    T.eq(G.Validate({ ts = NOW, src = "self", r = 4, x = 3, i = {} }, NOW), nil)
    T.eq(G.Validate({ ts = NOW, i = "x" }, NOW), nil)
    T.eq(G.Validate({ ts = NOW, i = { "junk", "0:1:0:0:1:1" } }, NOW), nil) -- nothing usable left
    local book = { a = rec({ [1] = { id = 100, e = 0, s = 0, l = 50, q = 2 } }, NOW, "seen") }
    T.eq(G.Merge(book, "a", rec({}, NOW + 1, "relay")), false)
    T.eq(book.a.items[1].id, 100)
  end)

  T.it("sends a record and reads it back the same", function()
    local r = rec({ [1] = { id = 100, e = 0, s = -17, l = 50, q = 2 }, [4] = { id = 44, e = 0, s = 0, l = 1, q = 1 },
      [16] = { id = 160, e = 1900, s = 0, l = 60, q = 4 } }, NOW, "self")
    local wire = G.Wire(r)
    T.eq(wire.i, { "1:100:0:-17:50:2", "4:44:0:0:1:1", "16:160:1900:0:60:4" })
    T.eq(G.Validate(wire, NOW), r)
  end)

  T.it("merges: newer wins, the member's own reading at the same time", function()
    local ONE = { [1] = { id = 1, e = 0, s = 0, l = 1, q = 1 } }
    local book = { a = rec(ONE, NOW, "seen") }
    T.eq(G.Merge(book, "a", rec(ONE, NOW - 1, "self")), false)
    T.eq(G.Merge(book, "a", rec(ONE, NOW, "relay")), false)
    T.eq(G.Merge(book, "a", rec(ONE, NOW, "self")), true)
    T.eq(book.a.src, "self")
    T.eq(G.Merge(book, "a", rec(ONE, NOW, "relay")), false)
    T.eq(book.a.src, "self")
    T.eq(G.Merge(book, "a", rec(ONE, NOW + 1, "relay")), true)
    T.eq(G.Merge(book, "b", rec(ONE, NOW, "api")), true)
  end)

  T.it("offers young records only and prunes members who left", function()
    local book = { a = rec({}, NOW), b = rec({}, NOW - 61 * DAY), c = rec({}, NOW - DAY) }
    T.eq(G.Digest(book, NOW), { a = NOW, c = NOW - DAY })
    T.eq(G.Prune(book, { a = true }), 2)
    T.eq(book.b, nil)
    T.truthy(book.a)
  end)

  T.it("averages the item levels of the listed slots", function()
    local r = rec({ [1] = { id = 1, e = 0, s = 0, l = 30, q = 2 }, [5] = { id = 2, e = 0, s = 0, l = 20, q = 2 },
      [16] = { id = 3, e = 0, s = 0, l = 40, q = 2 }, [4] = { id = 4, e = 0, s = 0, l = 1, q = 1 } })
    T.eq(G.Average(r), 300)
    T.eq(G.Average(rec({})), nil)
    -- an item without a level (bnet-sync, when the API left it out) counts for nothing; none at all: nil
    T.eq(G.Average(rec({ [1] = { id = 1, e = 0, s = 0, l = 30, q = 2 }, [5] = { id = 2, e = 0, s = 0, l = 0, q = 4 } })), 300)
    T.eq(G.Average(rec({ [5] = { id = 2, e = 0, s = 0, l = 0, q = 4 } })), nil)
  end)

  T.it("flags the enchantable slots without an enchantment", function()
    local locs = { [17] = "INVTYPE_HOLDABLE", [27] = "INVTYPE_SHIELD" }
    local function loc(id) return locs[id] end
    local items = { [5] = { id = 5, e = 0, s = 0, l = 1, q = 1 }, [8] = { id = 8, e = 0, s = 0, l = 1, q = 1 },
      [1] = { id = 1, e = 0, s = 0, l = 1, q = 1 }, [15] = { id = 15, e = 20, s = 0, l = 1, q = 1 },
      [17] = { id = 17, e = 0, s = 0, l = 1, q = 1 } }
    local set, count = G.Unenchanted(rec(items), loc)
    T.eq(set, { [5] = true, [8] = true })
    T.eq(count, 2)
    items[17] = { id = 27, e = 0, s = 0, l = 1, q = 1 }
    set, count = G.Unenchanted(rec(items), loc)
    T.eq(set[17], true)
    T.eq(count, 3)
    items[17] = { id = 99, e = 0, s = 0, l = 1, q = 1 } -- equip location not known yet
    T.eq(select(2, G.Unenchanted(rec(items), loc)), 2)
    items[17] = nil -- empty off hand under a two-hander
    T.eq(select(2, G.Unenchanted(rec(items), loc)), 2)
  end)

  T.it("computes the ready mark from at least five members of the level", function()
    local list = { { 60, 400 }, { 60, 420 }, { 60, 450 }, { 60, 470 }, { 59, 100 } }
    T.eq(G.ReadyMark(list, 60), nil)
    list[#list + 1] = { 60, 500 }
    T.eq(G.ReadyMark(list, 60), 450)
    list[#list + 1] = { 60, 510 }
    T.eq(G.ReadyMark(list, 60), 450) -- even count: the lower of the two middle values
  end)

  T.it("finds the enchant line in the tooltip", function()
    T.eq(G.EnchantLine({ "Name", "Brust", "|cff00ff00+4 Werte|r", "Rüstung" }, { "Name", "Brust", "Rüstung" }), "+4 Werte")
    T.eq(G.EnchantLine({ "Name", "Brust" }, { "Name", "Brust" }), nil)
    T.eq(G.EnchantLine({ "A", "A", "B" }, { "A", "B" }), "A")
  end)

  T.it("keeps the enchant texts per language", function()
    local db = {}
    local names = G.EnchantCache(db, "deDE")
    names[1887] = "+4 Werte"
    T.eq(G.EnchantCache(db, "deDE")[1887], "+4 Werte")
    T.eq(G.EnchantCache(db, "frFR")[1887], nil)
    T.eq(db.enchantText.locale, "frFR")
  end)

  T.it("fits the list into the box", function()
    T.eq((G.Fit(17 * 18 + 52, 900)), 18)
    T.eq((G.Fit(300, 900)), 18)
    T.eq((G.Fit(17 * 24 + 52, 900)), 24)
    local _, barW, nameW, enchantW = G.Fit(400, 900)
    T.eq(barW, 130)
    T.eq(nameW, G.NAME_MAX)
    T.eq(enchantW, G.ENCHANT_MAX)
    _, barW, nameW, enchantW = G.Fit(400, 560)
    T.eq(barW, 60)
    T.truthy(enchantW < 200, "enchant text narrower")
    T.eq(nameW + G.GAP + enchantW + G.GAP + barW + G.NAME_X + G.LEVEL_W, 560 - 2 * G.PAD, "the row filled")
    _, barW, nameW, enchantW = G.Fit(400, 300)
    T.eq(barW, 60)
    T.eq(enchantW, 0)
  end)

  T.it("keeps the columns of the gear list apart and still", function()
    for width = 300, 1400, 7 do
      for _, markW in ipairs({ 0, 40, 99, 180, 400 }) do
        local _, barW, nameW, enchantW = G.Fit(400, width, markW)
        local used = G.NAME_X + nameW + G.GAP + enchantW + G.GAP + barW + G.LEVEL_W
        T.truthy(used <= math.max(width - 2 * G.PAD, G.NAME_X + G.LEVEL_W + 2 * G.GAP + 60), width .. ": inside the row")
        T.truthy(enchantW <= G.ENCHANT_MAX and nameW <= G.NAME_MAX, width .. ": within the maxima")
        T.truthy(barW >= 60, width .. ": the bar keeps its minimum")
        if enchantW > 0 then T.truthy(nameW >= G.NAME_MIN, width .. ": the enchantment gives way before the name") end
      end
    end
    -- the smallest window (gear box 509 px): the German mark "keine Verzauberung" whole
    local _, _, nameW, enchantW = G.Fit(400, 509, 99)
    T.eq(nameW, G.NAME_MIN)
    T.truthy(enchantW >= 99, "the mark fits, " .. enchantW)
  end)

  T.it("lets a name use the enchantment column in a row without enchantment text", function()
    for _, width in ipairs({ 509, 700, 1400 }) do
      local _, barW, nameW, enchantW = G.Fit(400, width, 99)
      T.eq(G.NameWidth(nameW, enchantW, true), nameW, width .. ": with enchantment the name keeps its column")
      T.eq(G.NameWidth(nameW, enchantW, false), nameW + G.GAP + enchantW, width .. ": without, up to the bar")
      T.truthy(G.NAME_X + G.NameWidth(nameW, enchantW, false) + G.GAP + barW + G.LEVEL_W <= width - 2 * G.PAD,
        width .. ": the long name ends before the bar")
    end
  end)
end)

T.describe("Gear best per slot", function()
  -- the game's item data of the test: id -> { item level, equip location }; ids 100 + slot (base 100) or
  -- 200 + slot are plain armor of the slot's kind
  local LOCS = { [1] = "INVTYPE_HEAD", [2] = "INVTYPE_NECK", [3] = "INVTYPE_SHOULDER", [5] = "INVTYPE_CHEST",
    [6] = "INVTYPE_WAIST", [7] = "INVTYPE_LEGS", [8] = "INVTYPE_FEET", [9] = "INVTYPE_WRIST", [10] = "INVTYPE_HAND",
    [11] = "INVTYPE_FINGER", [12] = "INVTYPE_FINGER", [13] = "INVTYPE_TRINKET", [14] = "INVTYPE_TRINKET",
    [15] = "INVTYPE_CLOAK", [16] = "INVTYPE_WEAPON", [17] = "INVTYPE_WEAPON", [18] = "INVTYPE_RANGED" }
  local GAME, loading = {}, {}
  local function check(id, group)
    if loading[id] then return nil end
    local known = GAME[id]
    if not known then return false end
    return G.Fits(known[2], group) and known[1] or false
  end
  -- an item the game knows at level l (the record's own level is a lie on purpose: it never counts)
  local function it(id, l, loc)
    GAME[id] = { l, loc }
    return { id = id, e = 0, s = 0, l = 999, q = 3 }
  end
  local function full(l, base)
    local items = {}
    for _, slot in ipairs(G.LIST_SLOTS) do items[slot] = it((base or 100) + slot, l, LOCS[slot]) end
    return items
  end

  T.it("is the average of the best item seen in each slot, at the level the game gives", function()
    local hist = {}
    G.NoteBest(hist, full(60), check)
    local resist = full(60)
    resist[1], resist[5] = it(900, 50, "INVTYPE_HEAD"), it(901, 50, "INVTYPE_CHEST") -- a resistance set worn today
    G.NoteBest(hist, resist, check)
    T.eq(G.BestAverage(hist), 600)
  end)

  T.it("counts no item in a slot it does not fit, nor one the game does not know", function()
    local hist = {}
    local items = full(50)
    items[1] = it(910, 90, "INVTYPE_TRINKET") -- a trinket claimed as a head
    items[5] = { id = 911, e = 0, s = 0, l = 99, q = 4 } -- no such item
    G.NoteBest(hist, items, check)
    -- head and chest count nowhere: 15 slots at 50
    T.eq(G.BestAverage(hist), 500)
    T.eq(hist[1], nil)
  end)

  T.it("keeps the best ever seen and only the items that can count", function()
    local hist = {}
    G.NoteBest(hist, full(60), check)
    G.NoteBest(hist, full(50, 200), check) -- worse gear later: the best stays
    T.eq(G.BestAverage(hist), 600)
    for group, entries in pairs(hist) do
      local n = 0
      for id in pairs(entries) do
        n = n + 1
        T.truthy(id < 200, "worse item kept: " .. id)
      end
      T.truthy(n <= ((group == "ring" or group == "trinket") and 2 or 1), "too many kept in " .. tostring(group))
    end
  end)

  T.it("waits for items the game is still loading, and keeps only a few of them", function()
    local hist = {}
    local items = full(50)
    items[1] = it(920, 70, "INVTYPE_HEAD")
    loading[920] = true
    G.NoteBest(hist, items, check)
    T.eq(G.BestAverage(hist), 500)
    T.truthy(G.BestPending(hist), "the head waits")
    T.eq(G.ResolveBest(hist, check), false) -- still loading
    loading[920] = nil
    T.eq(G.ResolveBest(hist, check), true)
    T.eq(G.BestPending(hist), false)
    T.eq(G.BestAverage(hist), math.floor((16 * 50 + 70) / 17 * 10 + 0.5))
    -- a flood of items that never load
    local flood = {}
    for n = 1, 20 do
      loading[1000 + n] = true
      G.NoteBest(flood, { [1] = { id = 1000 + n, e = 0, s = 0, l = 1, q = 1 } }, check)
    end
    local kept = 0
    for _ in pairs(flood[1]) do kept = kept + 1 end
    T.eq(kept, G.MAX_PENDING)
    -- an item that turns out to be none is dropped
    for n = 1, 20 do loading[1000 + n] = nil end
    T.eq(G.ResolveBest(flood, check), true)
    T.eq(flood[1], nil)
  end)

  T.it("adds the gear worn now without keeping it", function()
    local hist = {}
    G.NoteBest(hist, full(60), check)
    local now = full(60)
    now[5] = it(930, 77, "INVTYPE_CHEST") -- a new chest the member reports themselves
    local extra = G.BestEntries(now, check)
    T.eq(G.BestAverage(hist, extra), math.floor((16 * 60 + 77) / 17 * 10 + 0.5))
    T.eq(G.BestAverage(hist), 600) -- kept for good: nothing of it
    T.eq(G.BestAverage(nil, extra), math.floor((16 * 60 + 77) / 17 * 10 + 0.5))
  end)

  T.it("takes the best items a member sends about themselves, each checked by the game", function()
    -- the member's own client: its best ever, a high head worn once, a resistance head on now
    local hist = {}
    local once = full(60)
    once[1] = it(940, 80, "INVTYPE_HEAD")
    G.NoteBest(hist, once, check)
    local now = full(60)
    now[1] = it(941, 50, "INVTYPE_HEAD")
    G.NoteBest(hist, now, check)
    local own = G.BestAverage(hist, G.BestEntries(now, check))
    -- their gear goes out with the best items; another client gets the same number from it
    local wire = G.Wire(rec(now, NOW, "self"), hist)
    T.truthy(type(wire.c) == "table" and #wire.c > 0, "best items on the wire")
    local got = G.Validate(wire, NOW)
    T.truthy(G.BestPending(got.claim), "levels come from the game, not the wire")
    G.ResolveBest(got.claim, check)
    T.eq(G.BestAverage(nil, G.BestEntries(got.items, check), got.claim), own)
    -- a record without them, or with nothing usable, carries none
    T.eq(G.Wire(rec(now, NOW, "self")).c, nil)
    T.eq(G.Validate({ ts = NOW, i = { "1:1:0:0:1:1" }, c = { "junk", "0:5:1", "1:0:1", "x:5:1", "1:5:9" } }, NOW).claim, nil)
  end)

  T.it("counts no claimed item the game does not confirm, and caps the list", function()
    local items = full(50)
    local raw = { ts = NOW, i = { "1:1:0:0:1:1" }, c = { "1:" .. 910 .. ":1", "5:911:1", "ring:500:2" } }
    it(910, 90, "INVTYPE_TRINKET") -- a trinket claimed as a head
    it(500, 70, "INVTYPE_FINGER")
    local got = G.Validate(raw, NOW)
    G.ResolveBest(got.claim, check)
    T.eq(got.claim[1], nil)
    T.eq(got.claim[5], nil) -- no such item
    T.eq(G.BestAverage(G.BestEntries(items, check), nil, got.claim), math.floor((15 * 50 + 140) / 17 * 10 + 0.5))
    local many = {}
    for n = 1, 100 do many[n] = "1:" .. (5000 + n) .. ":1" end
    local capped = G.Validate({ ts = NOW, i = { "1:1:0:0:1:1" }, c = many }, NOW).claim
    local kept = 0
    for _ in pairs(capped[1]) do kept = kept + 1 end
    T.truthy(kept <= G.MAX_PENDING, "too many kept: " .. kept)
  end)

  T.it("keeps a member's best items when a newer reading without them replaces the record", function()
    local book = {}
    local own = rec(full(60), NOW, "self")
    own.claim = { [1] = { [940] = { n = 1 } } }
    T.eq(G.Merge(book, "a", own), true)
    T.eq(G.Merge(book, "a", rec(full(60), NOW + 10, "seen")), true)
    T.eq(book.a.claim, { [1] = { [940] = { n = 1 } } })
    local newer = rec(full(60), NOW + 20, "relay")
    newer.claim = { [1] = { [941] = { n = 1 } } }
    T.eq(G.Merge(book, "a", newer), true)
    T.eq(book.a.claim, { [1] = { [941] = { n = 1 } } })
  end)

  T.it("is nil without anything seen", function()
    T.eq(G.BestAverage({}), nil)
    T.eq(G.BestAverage(nil), nil)
    T.eq(G.BestAverage(nil, G.BestEntries(nil, check)), nil)
  end)

  T.it("takes the two best rings and trinkets, a ring worn twice only when it was", function()
    local hist = {}
    local a = full(50)
    a[11], a[12] = it(500, 70, "INVTYPE_FINGER"), it(501, 50, "INVTYPE_FINGER")
    G.NoteBest(hist, a, check)
    local b = full(50)
    b[11], b[12] = it(500, 70, "INVTYPE_FINGER"), it(502, 60, "INVTYPE_FINGER")
    G.NoteBest(hist, b, check)
    T.eq(G.BestAverage(hist), math.floor((15 * 50 + 130) / 17 * 10 + 0.5))
    local twice = {}
    local c = full(50)
    c[13], c[14] = it(600, 66, "INVTYPE_TRINKET"), it(600, 66, "INVTYPE_TRINKET")
    G.NoteBest(twice, c, check)
    T.eq(G.BestAverage(twice), math.floor((15 * 50 + 132) / 17 * 10 + 0.5))
  end)

  T.it("weighs a two-hander against main hand and off hand", function()
    local hist = {}
    local dual = full(50)
    dual[16], dual[17] = it(700, 60, "INVTYPE_WEAPON"), it(701, 56, "INVTYPE_WEAPON")
    G.NoteBest(hist, dual, check)
    local two = full(50)
    two[16], two[17] = it(702, 66, "INVTYPE_2HWEAPON"), nil
    G.NoteBest(hist, two, check)
    T.eq(G.BestAverage(hist), 510) -- (15 * 50 + 66) / 16 beats (15 * 50 + 116) / 17
    local better = full(50)
    better[16], better[17] = it(703, 70, "INVTYPE_WEAPON"), it(704, 70, "INVTYPE_SHIELD")
    G.NoteBest(hist, better, check)
    T.eq(G.BestAverage(hist), math.floor((15 * 50 + 140) / 17 * 10 + 0.5))
    -- a two-hander claimed in the main hand beside an off hand counts nowhere
    local wrong = {}
    local w = full(50)
    w[16] = it(705, 90, "INVTYPE_2HWEAPON")
    G.NoteBest(wrong, w, check)
    T.eq(wrong.mh, nil)
  end)

  T.it("ignores what is no record of items", function()
    local hist = {}
    G.NoteBest(hist, nil, check)
    G.NoteBest(hist, { [1] = "x", [2] = { id = -5 } }, check)
    G.NoteBest(hist, full(50), nil)
    T.eq(G.BestAverage(hist), nil)
  end)
end)
