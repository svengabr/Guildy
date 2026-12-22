-- Talent specs in the stubbed client (tests/wow.lua): the own talents read and shared, a member's read
-- inside Guildy's inspect, records from the guild, the upgrades scored by the spec, the heading text.
local T = ...

local AGI, STR, STA, INT, SPI, AP = "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_STAMINA_SHORT",
  "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPIRIT_SHORT", "ITEM_MOD_ATTACK_POWER_SHORT"

local function IdOf(item)
  return type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
end

-- A world with the player Ran Fred (a mage), a feral druid Au Tsch (level 46) in leather and Makira who
-- makes pieces; every message Guildy sends is kept
local function World()
  local w = { INFO = {}, STATS = {}, sent = {}, clock = 1000, notified = 0, inspectReads = 0 }
  w.own = { { "Arkan", 135932, 0, "MageArcane" }, { "Feuer", 135810, 31, "MageFire" }, { "Frost", 135846, 5, "MageFrost" } }
  w.inspected = { { "Gleichgewicht", 1, 0, "DruidBalance" }, { "Wildheit", 2, 31, "DruidFeralCombat" },
    { "Wiederherstellung", 3, 20, "DruidRestoration" } }
  local world = dofile(T.testsDir .. "/wow.lua")(T, {
    roster = {
      { "Ran-Fred", "Offizier", 1, 60, "Magier", "Sturmwind", "", "", true, 0, "MAGE", nil, nil, false, nil, nil, "Player-1-01" },
      { "Makira-Farron", "Offizier", 1, 50, "Paladin", "Eisenschmiede", "", "", true, 0, "PALADIN", nil, nil, false, nil, nil, "Player-1-02" },
      { "Au-Tsch", "Haifutter", 2, 46, "Druide", "Dämmerwald", "", "", true, 0, "DRUID", nil, nil, false, nil, nil, "Player-1-03" },
    },
    setup = function(env)
      env.GetTime = function() return w.clock end
      env.C_ChatInfo.SendAddonMessage = function(_, text) w.sent[#w.sent + 1] = text end
      env.C_Item = {
        IsItemDataCachedByID = function(id) return w.INFO[id] ~= nil end,
        GetItemStats = function(link)
          local stats = w.STATS[IdOf(link)]
          if not stats then return nil end
          local copy = {}
          for k, v in pairs(stats) do copy[k] = v end
          return copy
        end,
      }
      env.GetItemInfo = function(item)
        local it = w.INFO[IdOf(item)]
        if it then
          return it.name, "item:" .. IdOf(item), it.quality or 2, it.level, it.reqLevel or 1, "Rüstung", "Leder", 1, it.equipLoc,
            134, 1, it.classID or 4, it.subclassID or 2, it.bind or 2
        end
      end
      env.C_TooltipInfo = { GetItemByID = function(id)
        local it = w.INFO[id]
        return it and { lines = { { leftText = it.name } } } or nil
      end }
      env.LOCALIZED_CLASS_NAMES_MALE = { DRUID = "Druide", PALADIN = "Paladin", MAGE = "Magier" }
      env.GetNumTalentTabs = function() return 3 end
      env.GetTalentTabInfo = function(i, inspect)
        if inspect then
          w.inspectReads = w.inspectReads + 1
          return unpack(w.inspected[i])
        end
        return unpack(w.own[i])
      end
      env.NotifyInspect = function() w.notified = w.notified + 1 end
      env.ClearInspectPlayer = function() end
    end,
  })
  w.env, w.ns, w.errors, w.Fire, w.RunTimers, w.SECRET = world.env, world.ns, world.errors, world.Fire, world.RunTimers, world.SECRET
  w.Fire("ADDON_LOADED", "Guildy")
  w.Fire("PLAYER_LOGIN")
  w.Fire("GUILD_ROSTER_UPDATE")
  w.RunTimers()
  w.env.CommunitiesFrame:Show()

  -- the druid's leather: agility, strength, stamina, attack power; the chest a weak piece
  local items = {}
  for i, slot in ipairs({ 1, 3, 7, 8, 10, 6, 5 }) do
    local id = 7000 + i
    w.INFO[id] = { name = "Leder " .. i, level = 40, equipLoc = "INVTYPE_HEAD", subclassID = 2 }
    w.STATS[id] = slot == 5 and { [AGI] = 6, [STA] = 5 } or { [AGI] = 6, [STR] = 4, [STA] = 6, [AP] = 10 }
    items[slot] = { id = id, e = 0, s = 0, l = 40, q = 2 }
  end
  local guild = w.ns.GuildData()
  guild.gear = guild.gear or {}
  guild.gear["au tsch"] = { ts = w.ns.Now() - 100, src = "seen", items = items }
  w.INFO[702] = { name = "Wildlederweste", level = 44, reqLevel = 40, equipLoc = "INVTYPE_CHEST", subclassID = 2 }
  w.STATS[702] = { [AGI] = 14, [STA] = 8 }
  guild.members["makira farron"] = guild.members["makira farron"] or {}
  guild.members["makira farron"].profs = { [165] = { ts = w.ns.Now(), src = "relay", rank = 250, max = 300, recipes = { 99702 } } }
  w.env.GuildyDB.craftItems = { [99702] = 702 }
  w.sent = {}

  function w.Member() return w.ns.Roster.Find("Au Tsch") end
  function w.Offered()
    local rows, state, _, spec, tree = w.ns.GameGear.UpgradesFor(w.Member())
    local ids = {}
    for _, row in ipairs(rows) do ids[#ids + 1] = row.itemID end
    return ids, state, spec, tree
  end
  -- every message sent so far of kind, once time let them all out
  function w.Messages(kind)
    for _ = 1, 200 do
      if w.ns.Sync.Waiting() == 0 then break end
      w.clock = w.clock + 20
      w.ns.Sync.Pump()
    end
    local P = w.ns.Protocol
    local assembler, found = P.NewAssembler(), {}
    for _, part in ipairs(w.sent) do
      local payload = P.AddPart(assembler, "x", part, 0)
      local envelope = payload and P.Decode(payload)
      if envelope and envelope.t == kind then found[#found + 1] = envelope.d end
    end
    return found
  end
  -- a message from another Guildy user
  function w.Receive(kind, data, sender)
    local P = w.ns.Protocol
    w.clock = w.clock + 1
    for _, part in ipairs(P.Chunk("ab" .. w.clock, P.Encode(kind, data, "1.8.0"))) do
      w.ns.Sync.OnAddonMessage(P.PREFIX, part, "GUILD", sender or "Au-Tsch")
    end
  end
  return w
end

T.describe("Talent specs in the game", function()
  T.it("reads the own talent points at login and shares them with the guild", function()
    local w = World()
    T.eq(w.ns.GuildData().talents["ran fred"].trees, { 0, 31, 5 }) -- read with the own statistics at login
    w.ns.GuildData().talents = nil
    w.ns.GameTalents.ReadOwn()
    local rec = w.ns.GuildData().talents["ran fred"]
    T.eq(rec.trees, { 0, 31, 5 })
    T.eq(rec.src, "self")
    local gear = w.Messages("GEAR")
    T.eq(#gear, 1)
    T.eq(gear[1].m, "Ran Fred")
    T.eq(gear[1].k.p, { 0, 31, 5 })
    T.eq(gear[1].g, nil) -- no own gear known in this world: the talents alone
    T.eq(w.env.GuildyDB.talentNames.classes.MAGE, { "Arkan", "Feuer", "Frost" })
    T.eq(w.errors, {})
  end)

  T.it("keeps unchanged own talents and sends nothing again", function()
    local w = World()
    w.ns.GuildData().talents = nil
    w.ns.GameTalents.ReadOwn()
    local ts = w.ns.GuildData().talents["ran fred"].ts
    w.ns.GameTalents.ReadOwn()
    T.eq(w.ns.GuildData().talents["ran fred"].ts, ts)
    T.eq(#w.Messages("GEAR"), 1)
    T.eq(w.errors, {})
  end)

  T.it("stores but never sends the own talents with share off", function()
    local w = World()
    w.ns.Settings().share = false
    w.ns.GuildData().talents = nil
    w.ns.GameTalents.ReadOwn()
    T.eq(w.ns.GuildData().talents["ran fred"].trees, { 0, 31, 5 })
    T.eq(#w.Messages("GEAR"), 0)
    -- nor on a summary that asks for them
    w.Receive("SUM", { d = {}, k = { ["ran fred"] = 1 } }, "Makira-Farron")
    w.RunTimers(10)
    T.eq(#w.Messages("GEAR"), 0)
    T.eq(w.errors, {})
  end)

  T.it("reads again a moment after points were spent", function()
    local w = World()
    w.ns.GameTalents.ReadOwn()
    w.own[2][3] = 32
    w.Fire("CHARACTER_POINTS_CHANGED", -1)
    T.eq(w.ns.GuildData().talents["ran fred"].trees, { 0, 31, 5 })
    w.RunTimers()
    T.eq(w.ns.GuildData().talents["ran fred"].trees, { 0, 32, 5 })
    T.eq(w.errors, {})
  end)

  T.it("reads nothing from a client without the talent API or with secret values", function()
    local w = World()
    w.ns.GuildData().talents = nil
    w.env.GetTalentTabInfo = nil
    w.ns.GameTalents.ReadOwn()
    T.eq((w.ns.GuildData().talents or {})["ran fred"], nil)
    w.env.GetTalentTabInfo = function(i) if i == 2 then return "Feuer", 1, w.SECRET end return "Arkan", 1, 0 end
    w.ns.GameTalents.ReadOwn()
    T.eq((w.ns.GuildData().talents or {})["ran fred"], nil)
    T.eq(w.errors, {})
  end)

  T.it("takes a member's talents from the guild, validated, beside the gear", function()
    local w = World()
    local guild = w.ns.GuildData()
    local gearWire = w.ns.Gear.Wire({ ts = w.ns.Now(), src = "self", items = { [1] = { id = 7001, e = 0, s = 0, l = 41, q = 2 } } })
    w.Receive("GEAR", { m = "Au Tsch", g = gearWire, k = { ts = w.ns.Now(), src = "self", p = { 0, 31, 20 } } })
    T.eq(guild.talents["au tsch"].trees, { 0, 31, 20 })
    T.eq(guild.talents["au tsch"].src, "self")
    T.eq(guild.gear["au tsch"].items[1].l, 41)
    -- a wrong record is dropped, the gear beside it still taken
    gearWire.ts = gearWire.ts + 5
    w.Receive("GEAR", { m = "Au Tsch", g = gearWire, k = { ts = w.ns.Now() + 5, p = { 0, 99999, 20 } } })
    T.eq(guild.talents["au tsch"].trees, { 0, 31, 20 })
    T.eq(guild.gear["au tsch"].ts, gearWire.ts)
    -- an older Guildy's message without talents: the gear as before, the talents kept
    gearWire.ts = gearWire.ts + 5
    w.Receive("GEAR", { m = "Au Tsch", g = gearWire })
    T.eq(guild.gear["au tsch"].ts, gearWire.ts)
    T.eq(guild.talents["au tsch"].trees, { 0, 31, 20 })
    -- talents alone, relayed by someone else
    w.Receive("GEAR", { m = "Au Tsch", k = { ts = w.ns.Now() + 50, src = "self", p = { 0, 11, 40 } } }, "Makira-Farron")
    T.eq(guild.talents["au tsch"].trees, { 0, 11, 40 })
    T.eq(guild.talents["au tsch"].src, "relay")
    T.eq(w.errors, {})
  end)

  T.it("offers known talents on a summary that names older ones, not to an older Guildy", function()
    local w = World()
    local guild = w.ns.GuildData()
    guild.talents = { ["au tsch"] = { ts = w.ns.Now(), src = "seen", trees = { 0, 31, 20 } } }
    local mine = w.ns.Talents.Digest(guild.talents, w.ns.Now())
    w.Receive("SUM", { d = {}, g = w.ns.Gear.Digest(guild.gear, w.ns.Now()) }, "Makira-Farron")
    w.RunTimers(10)
    T.eq(#w.Messages("GEAR"), 0)
    w.Receive("SUM", { d = {}, g = w.ns.Gear.Digest(guild.gear, w.ns.Now()), k = { ["au tsch"] = mine["au tsch"] - 10 } },
      "Makira-Farron")
    w.RunTimers(10)
    local gear = w.Messages("GEAR")
    T.eq(#gear, 1)
    T.eq(gear[1].k.p, { 0, 31, 20 })
    T.truthy(gear[1].g) -- the gear rides along
    T.eq(w.errors, {})
  end)

  T.it("still offers the talents when an older Guildy sent the newer gear first, without them", function()
    local w = World()
    local guild = w.ns.GuildData()
    local now = w.ns.Now()
    guild.gear = { ["au tsch"] = { ts = now, src = "seen", items = { [1] = { id = 7001, e = 0, s = 0, l = 41, q = 2 } } } }
    guild.talents = { ["au tsch"] = { ts = now, src = "seen", trees = { 0, 31, 20 } } }
    w.Receive("SUM", { d = {}, g = { ["au tsch"] = now - 10 }, k = { ["au tsch"] = now - 10 } }, "Makira-Farron")
    -- a 1.7 client sends the same gear meanwhile, without k
    local gearWire = w.ns.Gear.Wire(guild.gear["au tsch"])
    w.Receive("GEAR", { m = "Au Tsch", g = gearWire }, "Makira-Farron")
    local before = #w.Messages("GEAR")
    w.RunTimers(10)
    local gear = w.Messages("GEAR")
    T.eq(#gear, before + 1)
    T.eq(gear[#gear].k.p, { 0, 31, 20 })
    -- gear and talents both sent by someone else: nothing
    w.Receive("SUM", { d = {}, g = { ["au tsch"] = now - 10 }, k = { ["au tsch"] = now - 10 } }, "Makira-Farron")
    w.Receive("GEAR", { m = "Au Tsch", g = gearWire, k = w.ns.Talents.Wire(guild.talents["au tsch"]) }, "Makira-Farron")
    before = #w.Messages("GEAR")
    w.RunTimers(10)
    T.eq(#w.Messages("GEAR"), before)
    T.eq(w.errors, {})
  end)

  -- found in game 2026-11-30: a record that went out once (own or relayed) was never offered again that
  -- session, so a member who logged in afterwards never got it ("no one can see my gear")
  T.it("offers gear on a later summary even when it went out on the channel before", function()
    local w = World()
    local guild = w.ns.GuildData()
    local now = w.ns.Now()
    guild.gear["au tsch"].ts = now
    -- someone else sends it while the later member is still offline
    w.Receive("GEAR", { m = "Au Tsch", g = w.ns.Gear.Wire(guild.gear["au tsch"]) }, "Makira-Farron")
    w.clock = w.clock + 60
    w.Receive("SUM", { d = {}, g = { ["au tsch"] = now - 10 } }, "Makira-Farron")
    w.RunTimers(10)
    T.eq(#w.Messages("GEAR"), 1)
    -- the own gear, sent on a change, then asked for by a member who logged in later
    guild.gear["ran fred"] = { ts = now, src = "self", items = { [1] = { id = 7001, e = 0, s = 0, l = 41, q = 2 } } }
    w.ns.Sync.ShareGear("ran fred")
    local before = #w.Messages("GEAR")
    w.clock = w.clock + 60
    w.Receive("SUM", { d = {}, g = { ["au tsch"] = now } }, "Makira-Farron")
    w.RunTimers(10)
    local gear = w.Messages("GEAR")
    T.eq(#gear, before + 1)
    T.eq(gear[#gear].m, "Ran Fred")
    T.eq(w.errors, {})
  end)

  -- found in game 2026-11-30: after a login the offers wait minutes in the queue (under one part a second),
  -- and what others sent meanwhile went out a second time from here
  T.it("drops a queued offer that someone else sent while it waited", function()
    local w = World()
    local guild = w.ns.GuildData()
    local now = w.ns.Now()
    guild.gear["au tsch"].ts = now
    local send = w.env.C_ChatInfo.SendAddonMessage
    w.env.C_ChatInfo.SendAddonMessage = function() return 3 end -- the game's limit: everything waits
    w.Receive("SUM", { d = {}, g = { ["au tsch"] = now - 10 } }, "Makira-Farron")
    w.RunTimers(10)
    T.truthy(w.ns.Sync.Waiting() >= 1, "the offer waits in the queue")
    w.Receive("GEAR", { m = "Au Tsch", g = w.ns.Gear.Wire(guild.gear["au tsch"]) }, "Au-Tsch")
    w.env.C_ChatInfo.SendAddonMessage = send
    T.eq(#w.Messages("GEAR"), 0, "sent by someone else meanwhile")
    T.eq(w.ns.Sync.Waiting(), 0)
    -- nobody else sent it: it goes out once the game lets it
    w.env.C_ChatInfo.SendAddonMessage = function() return 3 end
    w.clock = w.clock + 60
    w.Receive("SUM", { d = {}, g = { ["au tsch"] = now - 10 } }, "Makira-Farron")
    w.RunTimers(10)
    w.env.C_ChatInfo.SendAddonMessage = send
    T.eq(#w.Messages("GEAR"), 1)
    T.eq(w.errors, {})
  end)

  -- many stats per item: a record of several parts, which takes a while at under one part a second
  local function MakeLong(rec)
    for _, item in pairs(rec.items) do
      item.st = {}
      for k = 1, 16 do item.st["ITEM_MOD_STAT" .. k .. "X" .. (k * 7919 + item.id) .. "_SHORT"] = k * 1000 + item.id end
    end
  end

  -- found by review 2026-12-03: a record that was on its way when a member logged in counted as sent to
  -- them once its last part went out, but they missed its first parts and never got it
  T.it("offers a record to a member whose summary came while it was still going out", function()
    local w = World()
    local guild = w.ns.GuildData()
    local now = w.ns.Now()
    guild.gear["au tsch"].ts = now
    MakeLong(guild.gear["au tsch"])
    w.Messages("GEAR")
    w.sent = {}
    local send, passed = w.env.C_ChatInfo.SendAddonMessage, 0
    w.env.C_ChatInfo.SendAddonMessage = function(_, text) -- the first part goes out, then the game's limit
      if passed >= 1 then return 3 end
      passed = passed + 1
      w.sent[#w.sent + 1] = text
    end
    w.ns.Sync.ShareGear("au tsch")
    T.eq({ passed, w.ns.Sync.Waiting() }, { 1, 1 }, "on its way: the first part went out")
    w.Receive("SUM", { d = {}, g = { ["au tsch"] = now - 10 } }, "Makira-Farron")
    w.env.C_ChatInfo.SendAddonMessage = send
    w.RunTimers(10)
    T.eq(#w.Messages("GEAR"), 2, "sent once more for Makira, who missed the first part")
    T.eq(w.errors, {})
  end)

  -- the same for a record another member sent: it began before the summary, so it did not reach its sender
  T.it("offers a record whose first part came from someone else before the summary", function()
    local w = World()
    local guild = w.ns.GuildData()
    local now = w.ns.Now()
    guild.gear["au tsch"].ts = now
    MakeLong(guild.gear["au tsch"])
    w.Messages("GEAR")
    w.sent = {}
    local P = w.ns.Protocol
    local parts = P.Chunk("cd1", P.Encode("GEAR", { m = "Au Tsch", g = w.ns.Gear.Wire(guild.gear["au tsch"]) }, "1.8.0"))
    T.truthy(#parts > 2, "a record of several parts")
    w.ns.Sync.OnAddonMessage(P.PREFIX, parts[1], "GUILD", "Au-Tsch")
    w.clock = w.clock + 5
    w.Receive("SUM", { d = {}, g = { ["au tsch"] = now - 10 } }, "Makira-Farron")
    w.clock = w.clock + 5
    for i = 2, #parts do w.ns.Sync.OnAddonMessage(P.PREFIX, parts[i], "GUILD", "Au-Tsch") end
    w.RunTimers(10)
    T.eq(#w.Messages("GEAR"), 1, "offered to Makira, who missed the first part")
    T.eq(w.errors, {})
  end)

  T.it("says what it knows of talents in its summary", function()
    local w = World()
    local guild = w.ns.GuildData()
    guild.talents = { ["au tsch"] = { ts = w.ns.Now(), src = "seen", trees = { 0, 31, 20 } } }
    w.ns.Sync.SendSummary()
    local sum = w.Messages("SUM")
    T.eq(sum[#sum].k, { ["au tsch"] = w.ns.Now() })
    T.eq(w.errors, {})
  end)

  T.it("reads a member's talents only inside Guildy's own inspect", function()
    local w = World()
    local guild = w.ns.GuildData()
    w.env.UnitGUID = function(unit) if unit == "target" then return "Player-1-03" end end
    w.env.UnitClass = function(unit) if unit == "target" then return "Druide", "DRUID" end return "Magier", "MAGE" end
    w.env.GetInventoryItemLink = function(unit, slot)
      if unit == "target" and (slot == 1 or slot == 3) then return "|cff1eff00|Hitem:700" .. slot .. "::::::::|h[Leder]|h|r" end
    end
    w.env.GetInventoryItemID = function(unit, slot) if unit == "target" and (slot == 1 or slot == 3) then return 7000 + slot end end
    -- an inspect someone else started (Blizzard's window): nothing is read
    w.Fire("INSPECT_READY", "Player-1-03")
    w.RunTimers()
    T.eq(w.inspectReads, 0)
    local request = { key = "au tsch", name = "Au Tsch", guid = "Player-1-03", unit = "target" }
    local job = w.ns.GameStats.StartInspect(request, {})
    T.eq(w.notified, 1)
    w.ns.GameStats.StatsDone(request, {}, job)
    T.eq(w.inspectReads, 0)
    w.Fire("INSPECT_READY", "Player-1-03")
    w.RunTimers(3)
    T.eq(w.notified, 1) -- no inspect of its own for the talents
    T.truthy(w.inspectReads > 0)
    T.eq(guild.talents["au tsch"].trees, { 0, 31, 20 })
    T.eq(guild.talents["au tsch"].src, "seen")
    T.eq(w.env.GuildyDB.talentNames.classes.DRUID, { "Gleichgewicht", "Wildheit", "Wiederherstellung" })
    local gear = w.Messages("GEAR")
    T.eq(gear[#gear].k.p, { 0, 31, 20 })
    T.eq(w.errors, {})
  end)

  T.it("stores no inspected talents when the game gives no points", function()
    local w = World()
    w.inspected = { { "Gleichgewicht", 1, 0 }, { "Wildheit", 2, 0 }, { "Wiederherstellung", 3, 0 } }
    w.env.UnitGUID = function(unit) if unit == "target" then return "Player-1-03" end end
    w.env.UnitClass = function() return "Druide", "DRUID" end
    w.env.GetInventoryItemLink = function(unit, slot)
      if unit == "target" and slot == 1 then return "|cff1eff00|Hitem:7001::::::::|h[Leder]|h|r" end
    end
    local request = { key = "au tsch", name = "Au Tsch", guid = "Player-1-03", unit = "target" }
    local job = w.ns.GameStats.StartInspect(request, {})
    w.ns.GameStats.StatsDone(request, {}, job)
    w.Fire("INSPECT_READY", "Player-1-03")
    w.RunTimers(3)
    T.eq((w.ns.GuildData().talents or {})["au tsch"], nil)
    T.eq(w.errors, {})
  end)

  T.it("forgets the talents of members who left", function()
    local w = World()
    local guild = w.ns.GuildData()
    guild.talents = { ["gone guy"] = { ts = 1, src = "seen", trees = { 1, 2, 3 } },
      ["au tsch"] = { ts = 1, src = "seen", trees = { 0, 31, 20 } } }
    w.Fire("GUILD_ROSTER_UPDATE")
    w.RunTimers()
    T.eq(guild.talents["gone guy"], nil)
    T.truthy(guild.talents["au tsch"])
    T.eq(w.errors, {})
  end)
end)

T.describe("Upgrades by talent spec in the game", function()
  T.it("falls back to the worn gear while the spec is unknown, and works out anew when the talents change", function()
    local w = World()
    local guild = w.ns.GuildData()
    local ids, state, spec = w.Offered()
    T.eq(ids, { 702 })
    T.eq(spec, nil)
    -- balance: the agility chest is nothing for a caster
    guild.talents = { ["au tsch"] = { ts = w.ns.Now(), src = "seen", trees = { 31, 0, 20 } } }
    ids, state, spec = w.Offered()
    T.eq(ids, {})
    T.eq(state, "none")
    T.eq(spec, "DRUID_BALANCE")
    -- feral in cat gear: cat weights
    guild.talents["au tsch"] = { ts = w.ns.Now() + 1, src = "seen", trees = { 0, 31, 20 } }
    local tree
    ids, state, spec, tree = w.Offered()
    T.eq(ids, { 702 })
    T.eq(spec, "DRUID_CAT")
    T.eq(tree, 2)
    T.eq(w.errors, {})
  end)

  T.it("says in the upgrades heading what the pieces are rated for", function()
    local w = World()
    local L = w.ns.L
    local page
    local function Basis()
      w.ns.UI.ShowMember(w.Member())
      page = w.ns.UI.MemberPage()
      page:SetSize(1130 - 22, 760)
      page:Render()
      return page.Upgrades.Basis:GetText()
    end
    T.eq(Basis(), L.UPGRADES_RATED_GEAR)
    local guild = w.ns.GuildData()
    guild.talents = { ["au tsch"] = { ts = w.ns.Now(), src = "seen", trees = { 0, 31, 20 } } }
    w.ns.Fire("TALENTS", "au tsch")
    -- the tree's name from Core/TalentTreeNames.lua in the client's language, no cache needed
    w.env.GuildyDB.talentNames = nil
    T.eq(Basis(), "bewertet für Wilder Kampf (Katze)")
    -- the static table goes before the cache
    w.env.GuildyDB.talentNames = { locale = "deDE", classes = { DRUID = { "Gleichgewicht", "Wildheit", "Wiederherstellung" } } }
    guild.talents["au tsch"] = { ts = w.ns.Now() + 1, src = "seen", trees = { 0, 31, 20 } }
    T.eq(Basis(), L.UPGRADES_RATED_SPEC:format(L.TALENT_CAT:format("Wilder Kampf")))
    guild.talents["au tsch"] = { ts = w.ns.Now() + 2, src = "seen", trees = { 0, 11, 40 } }
    T.eq(Basis(), L.UPGRADES_RATED_SPEC:format("Wiederherstellung"))
    -- a client language the table lacks: the cache of that language, else the tab number
    w.env.GetLocale = function() return "zhCN" end
    w.env.GuildyDB.talentNames = { locale = "zhCN", classes = { DRUID = { "A", "B", "C" } } }
    guild.talents["au tsch"] = { ts = w.ns.Now() + 3, src = "seen", trees = { 0, 31, 20 } }
    T.eq(Basis(), L.UPGRADES_RATED_SPEC:format(L.TALENT_CAT:format("B")))
    w.env.GuildyDB.talentNames.locale = "deDE" -- names of another language are not used
    guild.talents["au tsch"] = { ts = w.ns.Now() + 4, src = "seen", trees = { 0, 31, 21 } }
    T.eq(Basis(), L.UPGRADES_RATED_SPEC:format(L.TALENT_CAT:format(L.TALENT_TREE:format(2))))
    T.eq(w.errors, {})
  end)
end)

-- WoW Forever has no GetTalentTabInfo: the points live in the trait system (C_ClassTalents, C_Traits).
-- shape "trees": the config has one treeID per talent tab, in tab order; shape "subtrees": one tree whose
-- nodes name their tab through their entry's subTreeID (the nodes listed out of tab order). points[config]:
-- { p1, p2, p3 } per config ID (77 the own active one, -1 the inspected unit's).
local function Traits(w, shape, points, names)
  local env = w.env
  env.GetTalentTabInfo, env.GetNumTalentTabs = nil, nil
  env.Constants = { TraitConsts = { INSPECT_TRAIT_CONFIG_ID = -1 } }
  w.active = 77
  env.C_ClassTalents = { GetActiveConfigID = function() return w.active end }
  local function Rank(config, node)
    local p = points[config]
    if not p then return nil end
    local tab, k = math.floor(node / 10), node % 10
    local half = math.floor(p[tab] / 2)
    return k == 1 and half or p[tab] - half
  end
  env.C_Traits = {
    GetConfigInfo = function(config)
      if not points[config] then return nil end
      if w.secretConfig then return w.SECRET end
      return { ID = config, type = 1, name = "", treeIDs = shape == "trees" and { 701, 702, 703 } or { 700 } }
    end,
    GetTreeNodes = function(tree)
      if shape == "trees" then
        local tab = tree - 700
        return { tab * 10 + 1, tab * 10 + 2 }
      end
      return { 31, 32, 11, 12, 21, 22 }
    end,
    GetNodeInfo = function(config, node)
      local rank = Rank(config, node)
      if rank == nil then return nil end
      if w.secretRank and node == 21 then rank = w.SECRET end
      return { ID = node, ranksPurchased = rank, activeRank = rank, currentRank = rank, maxRanks = 50,
        entryIDs = { node * 100 }, activeEntry = { entryID = node * 100, rank = rank } }
    end,
    GetEntryInfo = function(_, entry)
      return { definitionID = entry + 1, type = 1, maxRanks = 50,
        subTreeID = shape == "subtrees" and 900 + math.floor(entry / 1000) or nil }
    end,
    GetSubTreeInfo = function(_, sub)
      return names and { ID = sub, name = names[sub - 900] } or nil
    end,
  }
end

-- The layout WoW Forever really has (/guildy talentprobe, feral druid 7/31/0): one tree (1089), no subtrees,
-- 52 nodes in twelve columns; the three classic tabs are three blocks of four columns 600 apart, about 2200
-- between the blocks. columns[config]: the ranks per column (12 values, left to right); xs: the columns'
-- posX (the real ones by default). Each column has four nodes (the first five), its ranks on the first.
local FOREVER_X = { 1020, 1620, 2220, 2820, 5020, 5620, 6220, 6820, 9080, 9680, 10280, 10880 }
local function TraitsByX(w, columns, xs)
  xs = xs or FOREVER_X
  local env = w.env
  env.GetTalentTabInfo, env.GetNumTalentTabs = nil, nil
  env.Constants = { TraitConsts = { INSPECT_TRAIT_CONFIG_ID = -1 } }
  w.active = 1280196
  env.C_ClassTalents = { GetActiveConfigID = function() return w.active end }
  local nodes, column = {}, {}
  for c = 1, #xs do
    for k = 1, c <= 4 and 5 or 4 do
      local id = 4000 + c * 10 + k
      nodes[#nodes + 1] = id
      column[id] = { c = c, first = k == 1 }
    end
  end
  env.C_Traits = {
    GetConfigInfo = function(config)
      if not columns[config] then return nil end
      return { ID = config, type = 1, name = "", treeIDs = { 1089 } }
    end,
    GetTreeNodes = function() return nodes end,
    GetNodeInfo = function(config, node)
      local at, ranks = column[node], columns[config]
      if not (at and ranks) then return nil end
      local rank = at.first and ranks[at.c] or 0
      return { ID = node, posX = xs[at.c], posY = 1200, ranksPurchased = rank, activeRank = rank, currentRank = rank,
        maxRanks = 5, groupIDs = { 3000 + at.c % 2 }, entryIDs = { node * 10 }, activeEntry = { entryID = node * 10, rank = rank } }
    end,
    GetEntryInfo = function(_, entry) return { definitionID = entry + 1, type = 1, maxRanks = 5, entryCost = { { ID = 3820, amount = 1 } } } end,
  }
  return #nodes
end
local FERAL = { 0, 0, 5, 2, 8, 12, 1, 10, 0, 0, 0, 0 } -- 7/31/0

T.describe("Talent points from one trait tree split by x position (WoW Forever)", function()
  T.it("reads 7/31/0 from the real layout, tree 2, rated for Wilder Kampf (Katze)", function()
    local w = World()
    T.eq(TraitsByX(w, { [1280196] = FERAL }), 52)
    w.ns.GuildData().talents = nil
    w.env.GuildyDB.talentNames = nil
    w.ns.GameTalents.ReadOwn()
    T.eq(w.ns.GuildData().talents["ran fred"].trees, { 7, 31, 0 })
    local spec, tree = w.ns.Talents.Decide("DRUID", 60, w.ns.GuildData().talents["ran fred"])
    T.eq({ spec, tree }, { "DRUID_CAT", 2 })
    T.eq(w.errors, {})
  end)

  T.it("reads an inspected unit's points from the inspect config the same way", function()
    local w = World()
    TraitsByX(w, { [1280196] = FERAL, [-1] = { 0, 0, 0, 0, 3, 4, 7, 7, 10, 10, 10, 0 } })
    w.env.UnitGUID = function(unit) if unit == "target" then return "Player-1-03" end end
    w.env.UnitClass = function(unit) if unit == "target" then return "Druide", "DRUID", 11 end return "Magier", "MAGE", 8 end
    local read = w.ns.GameTalents.ReadInspect("target", "Player-1-03")
    T.eq(read.trees, { 0, 21, 30 })
    T.eq(w.errors, {})
  end)

  T.it("reads nothing from evenly spaced columns, two blocks, or four blocks", function()
    local w = World()
    local even = {}
    for c = 1, 12 do even[c] = 1000 + 600 * (c - 1) end
    TraitsByX(w, { [1280196] = FERAL, [-1] = FERAL }, even)
    w.env.UnitGUID = function(unit) if unit == "target" then return "Player-1-03" end end
    w.env.UnitClass = function() return "Druide", "DRUID", 11 end
    w.ns.GuildData().talents = nil
    w.ns.GameTalents.ReadOwn()
    T.eq((w.ns.GuildData().talents or {})["ran fred"], nil)
    T.eq(w.ns.GameTalents.ReadInspect("target", "Player-1-03"), nil)
    -- two blocks of six
    TraitsByX(w, { [1280196] = FERAL }, { 1020, 1620, 2220, 2820, 3420, 4020, 7020, 7620, 8220, 8820, 9420, 10020 })
    w.ns.GameTalents.ReadOwn()
    T.eq((w.ns.GuildData().talents or {})["ran fred"], nil)
    -- four blocks of three
    TraitsByX(w, { [1280196] = FERAL }, { 1020, 1620, 2220, 4420, 5020, 5620, 7820, 8420, 9020, 11220, 11820, 12420 })
    w.ns.GameTalents.ReadOwn()
    T.eq((w.ns.GuildData().talents or {})["ran fred"], nil)
    T.eq(w.errors, {})
  end)

  T.it("prints /guildy talentprobe without touching secret node groups or positions", function()
    local w = World()
    local lines = {}
    w.env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) lines[#lines + 1] = text end }
    TraitsByX(w, { [1280196] = FERAL })
    local nodeInfo = w.env.C_Traits.GetNodeInfo
    w.env.C_Traits.GetNodeInfo = function(...)
      local info = nodeInfo(...)
      if info and info.ID % 2 == 0 then info.groupIDs = w.SECRET end
      if info and info.ID % 3 == 0 then info.posX = w.SECRET end
      return info
    end
    w.env.SlashCmdList.GUILDY("talentprobe")
    local all = table.concat(lines, " | ")
    T.truthy(all:find("groups", 1, true), all)
    T.eq(w.errors, {})
  end)

  T.it("says in /guildy talentprobe that it read by x position", function()
    local w = World()
    local lines = {}
    w.env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) lines[#lines + 1] = text end }
    TraitsByX(w, { [1280196] = FERAL })
    w.env.SlashCmdList.GUILDY("talentprobe")
    local all = table.concat(lines, "\n")
    T.truthy(all:find("7/31/0 (by x position)", 1, true), all)
    T.eq(w.errors, {})
  end)
end)

T.describe("Talent points from the trait system (WoW Forever)", function()
  T.it("reads the own points per tree from three trait trees and shares them", function()
    local w = World()
    Traits(w, "trees", { [77] = { 0, 31, 5 } })
    w.ns.GuildData().talents = nil
    w.ns.GameTalents.ReadOwn()
    local rec = w.ns.GuildData().talents["ran fred"]
    T.eq(rec.trees, { 0, 31, 5 })
    T.eq(rec.src, "self")
    local gear = w.Messages("GEAR")
    T.eq(gear[#gear].k.p, { 0, 31, 5 })
    -- the trait config changed (points spent): read again a moment later
    Traits(w, "trees", { [77] = { 0, 32, 5 } })
    w.Fire("TRAIT_CONFIG_UPDATED", 77)
    w.RunTimers()
    T.eq(w.ns.GuildData().talents["ran fred"].trees, { 0, 32, 5 })
    T.eq(w.errors, {})
  end)

  T.it("reads the own points from one tree whose nodes name their tab by subtree, with the tabs' names", function()
    local w = World()
    Traits(w, "subtrees", { [77] = { 7, 31, 0 } }, { "Arkan", "Feuer", "Frost" })
    w.ns.GuildData().talents = nil
    w.env.GuildyDB.talentNames = nil
    w.ns.GameTalents.ReadOwn()
    T.eq(w.ns.GuildData().talents["ran fred"].trees, { 7, 31, 0 })
    T.eq(w.env.GuildyDB.talentNames.classes.MAGE, { "Arkan", "Feuer", "Frost" })
    T.eq(w.errors, {})
  end)

  T.it("reads an inspected druid's points from the inspect config, names the trees by spec ID, rates for Wilder Kampf (Katze)", function()
    local w = World()
    local L = w.ns.L
    Traits(w, "trees", { [77] = { 0, 31, 5 }, [-1] = { 7, 31, 0 } })
    w.env.C_SpecializationInfo = { GetSpecIDs = function(classID) if classID == 11 then return { 574, 134, 573 } end end }
    local SPEC = { [574] = "Gleichgewicht", [134] = "Wilder Kampf", [573] = "Wiederherstellung" }
    w.env.GetSpecializationInfoByID = function(id) if SPEC[id] then return id, SPEC[id], "", 1, "DAMAGER" end end
    w.env.GuildyDB.talentNames = nil
    w.env.UnitGUID = function(unit) if unit == "target" then return "Player-1-03" end end
    w.env.UnitClass = function(unit) if unit == "target" then return "Druide", "DRUID", 11 end return "Magier", "MAGE", 8 end
    local read = w.ns.GameTalents.ReadInspect("target", "Player-1-03")
    T.eq(read.trees, { 7, 31, 0 })
    T.truthy(w.ns.GameTalents.StoreInspect({ key = "au tsch" }, read))
    T.eq(w.ns.GuildData().talents["au tsch"].src, "seen")
    T.eq(w.env.GuildyDB.talentNames.classes.DRUID, { "Gleichgewicht", "Wilder Kampf", "Wiederherstellung" })
    local _, _, spec, tree = w.Offered()
    T.eq(spec, "DRUID_CAT")
    T.eq(tree, 2)
    w.ns.UI.ShowMember(w.Member())
    local page = w.ns.UI.MemberPage()
    page:SetSize(1130 - 22, 760)
    page:Render()
    T.eq(page.Upgrades.Basis:GetText(), L.UPGRADES_RATED_SPEC:format(L.TALENT_CAT:format("Wilder Kampf")))
    T.eq(w.errors, {})
  end)

  T.it("stores nothing without an active config, for an inspect without points, or with secret values", function()
    local w = World()
    w.env.UnitGUID = function(unit) if unit == "target" then return "Player-1-03" end end
    w.env.UnitClass = function() return "Druide", "DRUID", 11 end
    Traits(w, "trees", { [77] = { 0, 31, 5 }, [-1] = { 0, 0, 0 } })
    w.ns.GuildData().talents = nil
    w.active = nil
    w.ns.GameTalents.ReadOwn()
    T.eq((w.ns.GuildData().talents or {})["ran fred"], nil)
    w.active = 0
    w.ns.GameTalents.ReadOwn()
    T.eq((w.ns.GuildData().talents or {})["ran fred"], nil)
    T.eq(w.ns.GameTalents.ReadInspect("target", "Player-1-03"), nil)
    w.active = 77
    w.secretConfig = true
    w.ns.GameTalents.ReadOwn()
    T.eq((w.ns.GuildData().talents or {})["ran fred"], nil)
    w.secretConfig = nil
    Traits(w, "subtrees", { [77] = { 7, 31, 0 } })
    w.secretRank = true
    w.ns.GameTalents.ReadOwn()
    T.eq((w.ns.GuildData().talents or {})["ran fred"], nil)
    -- no inspect config on this client: nothing
    w.env.C_Traits.GetConfigInfo = function() return nil end
    T.eq(w.ns.GameTalents.ReadInspect("target", "Player-1-03"), nil)
    T.eq(w.errors, {})
  end)

  T.it("takes a record with the spec ID beside the points and one with the points alone", function()
    local w = World()
    local guild = w.ns.GuildData()
    w.Receive("GEAR", { m = "Au Tsch", k = { ts = w.ns.Now(), src = "self", p = { 0, 31, 20 }, s = 134 } })
    T.eq(guild.talents["au tsch"].trees, { 0, 31, 20 })
    T.eq(guild.talents["au tsch"].spec, 134)
    T.eq(w.ns.Talents.Wire(guild.talents["au tsch"]).s, 134)
    w.Receive("GEAR", { m = "Au Tsch", k = { ts = w.ns.Now() + 5, src = "self", p = { 0, 11, 40 } } })
    T.eq(guild.talents["au tsch"].trees, { 0, 11, 40 })
    T.eq(guild.talents["au tsch"].spec, nil)
    T.eq(w.ns.Talents.Wire(guild.talents["au tsch"]).s, nil)
    -- a spec ID that is no number is dropped, the points kept
    w.Receive("GEAR", { m = "Au Tsch", k = { ts = w.ns.Now() + 10, src = "self", p = { 0, 12, 40 }, s = "x" } })
    T.eq(guild.talents["au tsch"].trees, { 0, 12, 40 })
    T.eq(guild.talents["au tsch"].spec, nil)
    T.eq(w.errors, {})
  end)

  T.it("prints the trait shapes with /guildy talentprobe, with and without a target", function()
    local w = World()
    local lines = {}
    w.env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) lines[#lines + 1] = text end }
    w.env.SlashCmdList.GUILDY("talentprobe") -- no trait system at all
    T.truthy(#lines > 0)
    Traits(w, "subtrees", { [77] = { 7, 31, 0 }, [-1] = { 0, 21, 30 } }, { "Arkan", "Feuer", "Frost" })
    w.env.UnitExists = function(unit) return unit == "target" end
    w.env.UnitGUID = function(unit) if unit == "target" then return "Player-1-03" end end
    lines = {}
    w.env.SlashCmdList.GUILDY("talentprobe")
    local all = table.concat(lines, "\n")
    T.truthy(all:find("config 77", 1, true), all)
    T.truthy(all:find("tree 700", 1, true), all)
    T.truthy(all:find("ranksPurchased", 1, true), all)
    T.truthy(all:find("subTreeID", 1, true), all)
    T.truthy(all:find("inspect", 1, true), all)
    T.truthy(all:find("38", 1, true), all) -- the own ranks purchased in the tree
    T.eq(w.errors, {})
  end)
end)

-- Found in game 2026-11-14: a member's own gear never reached a guild that had a newer bnet-sync record of
-- him (ts = his last login). His unchanged reading kept its older time for a day, so his summary never
-- offered it, and the others offered at most 25 records in name order: "wuzuw ..." never came up.
T.describe("Own gear against a newer record of oneself", function()
  local function WithOwnGear(w)
    w.INFO[7101] = { name = "Eigener Reif", level = 54, equipLoc = "INVTYPE_HEAD", subclassID = 1 }
    w.env.GetInventoryItemLink = function(unit, slot)
      if unit == "player" and slot == 1 then return "item:7101:0:0:0:0:0:0:0" end
    end
    w.env.GetInventoryItemID = function(unit, slot)
      if unit == "player" and slot == 1 then return 7101 end
    end
    w.ns.Settings().share = true
    local guild = w.ns.GuildData()
    guild.gear = guild.gear or {}
    guild.gear["ran fred"] = nil
    w.ns.GameGear.ReadOwn()
    w.ns.GameTalents.ReadOwn()
    return guild
  end

  T.it("reads and shares the own gear and talents anew when a summary names newer ones of oneself", function()
    local w = World()
    local guild = WithOwnGear(w)
    local own = guild.gear["ran fred"]
    T.eq(own.src, "self")
    w.clock = w.clock + 3600
    w.sent = {}
    -- an unchanged reading an hour later is kept and not sent
    w.ns.GameGear.ReadOwn()
    T.eq(#w.Messages("GEAR"), 0)
    -- the summary of someone with a bnet-sync record of me, newer than my own reading
    -- my readings an hour old, the other's record of me a minute old
    own.ts = w.ns.Now() - 3600
    guild.talents["ran fred"].ts = w.ns.Now() - 3600
    local newer = w.ns.Now() - 60
    local g = w.ns.Gear.Digest(guild.gear, w.ns.Now())
    g["ran fred"] = newer
    w.Receive("SUM", { d = {}, g = g, k = { ["ran fred"] = newer } }, "Makira-Farron")
    w.RunTimers(30)
    local gear = w.Messages("GEAR")
    T.truthy(#gear >= 1)
    local last = gear[#gear]
    T.eq(last.m, "Ran Fred")
    T.truthy(last.g.ts > newer)
    T.truthy(last.k and last.k.ts > newer)
    T.eq(guild.gear["ran fred"].src, "self")
    T.eq(w.errors, {})
  end)

  T.it("does not read anew when the summary names nothing newer of oneself", function()
    local w = World()
    local guild = WithOwnGear(w)
    local ts = guild.gear["ran fred"].ts
    w.sent = {}
    w.Receive("SUM", { d = {}, g = w.ns.Gear.Digest(guild.gear, w.ns.Now()), k = w.ns.Talents.Digest(guild.talents, w.ns.Now()) },
      "Makira-Farron")
    w.RunTimers(30)
    T.eq(#w.Messages("GEAR"), 0)
    T.eq(guild.gear["ran fred"].ts, ts)
    T.eq(w.errors, {})
  end)

  T.it("takes the own reading back at once when a newer record of oneself arrives", function()
    local w = World()
    local guild = WithOwnGear(w)
    local own = guild.gear["ran fred"]
    w.sent = {}
    local api = { ts = own.ts + 60, src = "api", items = { [1] = { id = 7101, e = 0, s = 0, l = 54, q = 2 } } }
    w.Receive("GEAR", { m = "Ran Fred", g = w.ns.Gear.Wire(api) }, "Makira-Farron")
    w.RunTimers(30)
    T.eq(guild.gear["ran fred"].src, "self")
    T.truthy(guild.gear["ran fred"].ts > api.ts)
    local gear = w.Messages("GEAR")
    T.truthy(#gear >= 1)
    T.truthy(gear[#gear].g.ts > api.ts)
    T.eq(w.errors, {})
  end)

  T.it("offers the summary sender's own gear first, ahead of the name order and its limit", function()
    local w = World()
    local guild = w.ns.GuildData()
    local now = w.ns.Now()
    guild.gear = {}
    for i = 1, 40 do
      guild.gear[("aa member %02d"):format(i)] = { ts = now, src = "api", items = { [1] = { id = 7001, e = 0, s = 0, l = 40, q = 2 } } }
    end
    guild.gear["makira farron"] = { ts = now, src = "api", items = { [1] = { id = 7001, e = 0, s = 0, l = 40, q = 2 } } }
    w.sent = {}
    w.Receive("SUM", { d = {}, g = { ["makira farron"] = now - 100 } }, "Makira-Farron")
    w.RunTimers(30)
    local names = {}
    for _, msg in ipairs(w.Messages("GEAR")) do names[msg.m] = true end
    T.truthy(names["Makira Farron"])
    T.eq(w.errors, {})
  end)
end)

T.describe("Dual specialization on WoW Forever", function()
  local HOLY = { 0, 0, 0, 0, 10, 10, 11, 0, 5, 5, 5, 5 }
  local function Groups(w, count, active)
    w.env.GetNumSpecGroups = function() return count end
    w.env.C_SpecializationInfo = w.env.C_SpecializationInfo or {}
    w.env.C_SpecializationInfo.GetActiveSpecGroup = function() return active end
    w.env.C_SpecializationInfo.GetCombatConfigIDForSpecGroup = function(group) return group == active and 1280196 or 88 end
  end

  T.it("reads the points of the other group beside the active one and sends them", function()
    local w = World()
    TraitsByX(w, { [1280196] = FERAL, [88] = HOLY })
    Groups(w, 2, 1)
    w.ns.GuildData().talents = nil
    w.ns.GameTalents.ReadOwn()
    local rec = w.ns.GuildData().talents["ran fred"]
    T.eq({ rec.trees, rec.second }, { { 7, 31, 0 }, { 0, 31, 20 } })
    T.eq(w.ns.Talents.Wire(rec).d, { 0, 31, 20 })
    T.eq(w.errors, {})
  end)

  T.it("has none without dual specialization, with an empty group or a secret answer", function()
    for _, case in ipairs({ { 1, HOLY }, { 2, { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } }, { "secret", HOLY } }) do
      local w = World()
      TraitsByX(w, { [1280196] = FERAL, [88] = case[2] })
      Groups(w, case[1] == "secret" and w.SECRET or case[1], 1)
      w.ns.GuildData().talents = nil
      w.ns.GameTalents.ReadOwn()
      local rec = w.ns.GuildData().talents["ran fred"]
      T.eq({ rec.trees, rec.second }, { { 7, 31, 0 } })
      T.eq(w.errors, {})
    end
  end)

  T.it("names the second role only where it differs from the first", function()
    local w = World()
    local m = w.ns.Roster.Find("Makira Farron")
    local book = { [m.key] = { ts = 1, src = "self", trees = { 51, 0, 0 }, second = { 0, 51, 0 } } }
    w.ns.GuildData().talents = book
    local GE = w.ns.GameEvents
    T.eq({ GE.MemberRole(m), GE.SecondRole(m, GE.MemberRole(m)) }, { "heal", "tank" })
    book[m.key].second = { 40, 11, 0 }
    T.eq(GE.SecondRole(m, "heal"), nil)
    book[m.key].second = nil
    T.eq(GE.SecondRole(m, "heal"), nil)
  end)
end)
