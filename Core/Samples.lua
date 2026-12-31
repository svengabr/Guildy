-- Retail: the guild of the pictures (/guildy shots, UI/Shots.lua). Few guilds there have several Guildy
-- users yet, so the Hall of Fame and the overview would show one member. Samples.Guild gives a copy of the
-- guild's data in which most members have sample statistics, item levels and professions; ns.GuildData hands
-- it out as ns.sampleGuild while names are made up. The guild itself is not touched, and nothing is sent
-- meanwhile (Game/Sync.lua). Pure; the same member always gets the same values.
local _, ns = ...

local Samples = {}
ns.Samples = Samples

local DAY = 86400
local floor = math.floor

-- what a busy member gains a day; a statistic without an entry: 1
local PER_DAY = {
  [107] = 260, [1487] = 90, [108] = 6, [60] = 1.6, [112] = 0.01, [114] = 0.05, [115] = 0.01, [113] = 0.01,
  [98] = 9, [94] = 0.3, [328] = 9e6, [333] = 2.5e6, [326] = 3e6, [919] = 3e6, [921] = 5e5, [334] = 7e6,
  [1146] = 3e4, [1148] = 2e3, [1147] = 3e3, [329] = 5, [330] = 3, [331] = 8e5, [332] = 6e5, [932] = 1.4,
  [349] = 2, [353] = 1.5, [588] = 6, [319] = 0.05, [320] = 0.04, [839] = 0.3,
}

-- 0 .. 1 from a member and a purpose, always the same
local function Roll(key, what)
  local h = 5381
  for i = 1, #key do h = (h * 33 + key:byte(i)) % 2147483647 end
  for i = 1, #what do h = (h * 33 + what:byte(i)) % 2147483647 end
  for _ = 1, 3 do h = (h * 16807 + 11) % 2147483647 end
  return h / 2147483647
end

local function Gear(values, key, level)
  local S = ns.Stats
  local ilvl = floor((level >= ns.Client.maxLevel and 238 + 50 * Roll(key, "ilvl") or level * 1.6) * 10)
  values[S.GEAR.ILVL], values[S.GEAR.COUNT] = ilvl, #S.GEAR_SLOTS
  local epics = 0
  for _, slot in ipairs(S.GEAR_SLOTS) do
    local epic = Roll(key, "slot" .. slot) < (ilvl - 2300) / 550
    if epic then epics = epics + 1 end
    values[S.GEAR_SLOT_BASE + slot] = epic and 5 or 4
  end
  values[S.GEAR.EPIC] = epics > 0 and epics or nil
  values[S.GEAR.RARE] = epics < #S.GEAR_SLOTS and #S.GEAR_SLOTS - epics or nil
end

local function Values(key, level, days)
  local values = {}
  for id in pairs(ns.Stats.Wanted()) do
    local value = floor((PER_DAY[id] or 1) * days * (0.3 + 1.4 * Roll(key, "stat" .. id)))
    if value > 0 then values[id] = value end
  end
  Gear(values, key, level)
  values[ns.Stats.DAYS] = floor(days)
  return values
end

-- Sample statistics of roster member m, nil for the three in ten without any
local function Stats(m, now, date)
  if Roll(m.key, "has") < 0.3 then return nil end
  local pace = 0.05 + 1.2 * Roll(m.key, "pace") ^ 2
  local days = 60 + 900 * Roll(m.key, "days") * pace
  local ts = now - floor((m.online and 0 or tonumber(m.daysOffline) or 0) * DAY) - 600
  local this = ns.Stats.MonthKey(ts, date)
  local level = tonumber(m.level) or 1
  local rec = { ts = ts, src = Roll(m.key, "src") < 0.6 and "relay" or "seen", months = {} }
  rec.v = Values(m.key, level, days)
  rec.months[this] = { ts = ts - 12 * DAY, v = Values(m.key, level, days - 12 * pace) }
  rec.months[ns.Stats.PreviousMonth(this)] = { ts = ts - 40 * DAY, v = Values(m.key, level, days - 40 * pace) }
  return rec
end

local function Profs(profs, m, now)
  local P = ns.Professions
  local list = {}
  for skillLine, rec in pairs(profs) do
    -- (the game's guild list names a profession without a skill)
    list[skillLine] = rec.game and { ts = now - 3600, src = "relay", max = 100,
      rank = 20 + floor(80 * Roll(m.key, "rank" .. skillLine)) } or rec
  end
  for skillLine in pairs(list) do if P.PRIMARY[skillLine] then return list end end
  local primary = {}
  for _, skillLine in ipairs(P.ORDER) do if P.PRIMARY[skillLine] then primary[#primary + 1] = skillLine end end
  for n = 1, 2 do
    local skillLine = table.remove(primary, 1 + floor(Roll(m.key, "prof" .. n) * #primary))
    list[skillLine] = { ts = now - 3600, src = "relay", rank = 20 + floor(80 * Roll(m.key, "rank" .. n)), max = 100 }
  end
  return list
end

-- The guild with sample data for members (the roster); own: the name key of the player, whose real
-- statistics stay
function Samples.Guild(guild, members, own, now, date)
  local copy = {}
  for field, value in pairs(guild) do copy[field] = value end
  copy.members = {}
  for key, record in pairs(guild.members or {}) do copy.members[key] = record end
  for _, m in ipairs(members) do
    local record = { name = m.fullName or m.name }
    for field, value in pairs(copy.members[m.key] or {}) do record[field] = value end
    record.profs = Profs(record.profs or {}, m, now)
    if m.key ~= own then record.stats = Stats(m, now, date) or record.stats end
    record.seen = {}
    local last = ns.Activity.LastSeenDay(now, m.online, m.daysOffline)
    for back = 0, last and 45 or -1 do
      if back == 0 or Roll(m.key, "seen" .. back) < 0.75 then record.seen[last - back] = true end
    end
    copy.members[m.key] = record
  end
  copy.seenSince = ns.Activity.Day(now) - 50
  return copy
end
