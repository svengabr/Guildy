-- The guild's news, pure: loot of epic quality or better (or a mount), legacy challenges and level 60, as
-- Guildy users saw them, shared between them (Game/Sync.lua, message NEWS). One event is one entry,
-- whoever saw it: several witnesses of one drop merge into its w.
--   guild.news = { [id] = { k = "loot" | "legacy" | "level", p = member's full name, at = server time,
--     i = item ID | achievement ID | level, q = quality (loot), m = true for a mount item (loot),
--     z = instance name (loot, as the witness's client names it), w = { witness names, at most 5 } } }
-- Forever's server sends no guild news (QueryGuildNews gave 0 in game, 2026-12-03), so this is all there is.
local _, ns = ...

local News = {}
ns.News = News

News.KEEP = 30 * 86400     -- seconds an entry is kept
News.MAX_ENTRIES = 400     -- entries kept, the oldest go first
News.MERGE = 600           -- seconds within which one member's same item is one drop (two witnesses' clocks)
News.FUTURE = 3600         -- seconds a received time may lie after the own clock
News.WITNESSES = 5         -- witness names kept per entry
News.WIRE_ENTRIES = 20     -- entries a message carries
News.BLOCK_GAP = 7200      -- seconds between two drops that still fold into one raid block
News.NAME_MAX = 64

local KINDS = { loot = true, legacy = true, level = true }
local WIRE_MAX = 2000      -- entries of a message that are looked at
local FIELDS = { "k", "p", "at", "i", "q", "m", "z", "w" }
local floor, abs = math.floor, math.abs

function News.Book(guild)
  if type(guild.news) ~= "table" then guild.news = {} end
  return guild.news
end

local function Text(value)
  return type(value) == "string" and value ~= "" and #value <= News.NAME_MAX and not value:find("|", 1, true)
end

local function Integer(value, low, high)
  return type(value) == "number" and value == floor(value) and value >= low and value <= high
end

function News.Id(entry)
  local key = ns.Names.Key(entry.p)
  if entry.k == "loot" then return "loot:" .. key .. ":" .. entry.i .. ":" .. floor(entry.at / News.MERGE) end
  if entry.k == "legacy" then return "legacy:" .. key .. ":" .. entry.i .. ":" .. floor(entry.at / 86400) end
  return "level:" .. key .. ":" .. entry.i
end

-- witness names: strings that pass as names, unique by key, at most WITNESSES
local function Witnesses(list, into)
  into = into or {}
  local known = {}
  for _, name in ipairs(into) do known[ns.Names.Key(name)] = true end
  if type(list) ~= "table" then return into end
  for n = 1, math.min(#list, 50) do
    local name = list[n]
    if #into >= News.WITNESSES then break end
    if Text(name) and not known[ns.Names.Key(name)] then
      known[ns.Names.Key(name)] = true
      into[#into + 1] = name
    end
  end
  return into
end

-- A clean copy of an entry, nil when it cannot be trusted
local function Clean(item, now)
  if type(item) ~= "table" or not KINDS[item.k] or not Text(item.p) then return nil end
  if type(item.at) ~= "number" or item.at ~= item.at or item.at > now + News.FUTURE or item.at < now - News.KEEP then
    return nil
  end
  local entry = { k = item.k, p = item.p, at = item.at, i = item.i, w = Witnesses(item.w) }
  if item.k == "level" then
    if not Integer(item.i, 1, 200) then return nil end
  elseif not Integer(item.i, 1, 10000000) then
    return nil
  end
  if item.k == "loot" then
    if not Integer(item.q, 0, 7) then return nil end
    entry.q, entry.m = item.q, item.m == true or nil
    if entry.q < 4 and not entry.m then return nil end
    if item.z ~= nil then
      if not Text(item.z) then return nil end
      entry.z = item.z
    end
  end
  return entry
end

-- The stored loot entry of the same member and item within MERGE seconds, and its id
local function SameDrop(book, entry)
  local key = ns.Names.Key(entry.p)
  for id, other in pairs(book) do
    if other.k == "loot" and other.i == entry.i and abs(other.at - entry.at) <= News.MERGE
      and ns.Names.Key(other.p) == key then
      return other, id
    end
  end
end

local function Merge(book, entry)
  local id = News.Id(entry)
  local stored = book[id]
  local storedId = id
  if not stored and entry.k == "loot" then stored, storedId = SameDrop(book, entry) end
  if not stored then
    book[id] = entry
    return entry, true
  end
  local changed = false
  local count = #stored.w
  Witnesses(entry.w, stored.w)
  if #stored.w > count then changed = true end
  if entry.at < stored.at then
    -- the earlier sighting wins, under its own id
    stored.at = entry.at
    book[storedId] = nil
    book[News.Id(stored)] = stored
    changed = true
  end
  if entry.k == "loot" then
    if entry.m and not stored.m then stored.m, changed = true, true end
    if not stored.z and entry.z then stored.z, changed = entry.z, true end
  end
  return stored, changed
end

-- Keeps KEEP seconds and MAX_ENTRIES entries, the oldest go first
function News.Prune(book, now)
  local list = {}
  for id, entry in pairs(book) do
    if type(entry) ~= "table" or type(entry.at) ~= "number" or entry.at < now - News.KEEP then
      book[id] = nil
    else
      list[#list + 1] = id
    end
  end
  if #list <= News.MAX_ENTRIES then return end
  table.sort(list, function(a, b)
    if book[a].at ~= book[b].at then return book[a].at > book[b].at end
    return a < b
  end)
  for n = News.MAX_ENTRIES + 1, #list do book[list[n]] = nil end
end

local function Take(book, item, now)
  local entry = Clean(item, now)
  if not entry then return nil, false end
  return Merge(book, entry)
end

-- Adds one entry (own or received). Returns the stored entry and whether anything changed; nil for an
-- entry that cannot be trusted.
function News.Add(book, item, now)
  local stored, changed = Take(book, item, now)
  if changed then
    News.Prune(book, now)
    if not book[News.Id(stored)] then return stored, false end -- older than all that is kept
  end
  return stored, changed
end

-- Takes in a received list. Returns whether anything changed.
function News.Apply(book, list, now)
  if type(list) ~= "table" then return false end
  local changed = false
  for n = 1, math.min(#list, WIRE_MAX) do
    local _, took = Take(book, list[n], now)
    if took then changed = true end
  end
  if changed then News.Prune(book, now) end
  return changed
end

-- Entries newest first
function News.Sorted(book)
  local list, ids = {}, {}
  for id, entry in pairs(book or {}) do
    if type(entry) == "table" and type(entry.at) == "number" then
      list[#list + 1] = entry
      ids[entry] = id
    end
  end
  table.sort(list, function(a, b)
    if a.at ~= b.at then return a.at > b.at end
    return ids[a] < ids[b]
  end)
  return list
end

-- How many different Guildy users are named as witnesses
function News.SharedBy(book)
  local names, count = {}, 0
  for _, entry in pairs(book or {}) do
    for _, name in ipairs(type(entry) == "table" and type(entry.w) == "table" and entry.w or {}) do
      local key = ns.Names.Key(name)
      if not names[key] then
        names[key] = true
        count = count + 1
      end
    end
  end
  return count
end

-- Sharing ---------------------------------------------------------------------------------------------------

function News.Item(entry)
  local item = {}
  for _, field in ipairs(FIELDS) do item[field] = entry[field] end
  return item
end

-- The whole store as messages: lists of WIRE_ENTRIES items, in id order
function News.Wire(book)
  local ids = {}
  for id, entry in pairs(book or {}) do
    if type(entry) == "table" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  local messages = {}
  for n, id in ipairs(ids) do
    local at = floor((n - 1) / News.WIRE_ENTRIES) + 1
    messages[at] = messages[at] or {}
    messages[at][#messages[at] + 1] = News.Item(book[id])
  end
  return messages
end

-- What a client knows, in three numbers: entries, the newest, a checksum of times and witness counts
function News.Digest(book)
  local digest = { n = 0, m = 0, s = 0 }
  for _, entry in pairs(type(book) == "table" and book or {}) do
    if type(entry) == "table" and type(entry.at) == "number" then
      digest.n = digest.n + 1
      digest.m = math.max(digest.m, entry.at)
      digest.s = (digest.s + entry.at + (type(entry.w) == "table" and #entry.w or 0)) % 2147483647
    end
  end
  return digest
end

News.Differs = function(mine, theirs) return ns.Blacklist.Differs(mine, theirs) end
News.Ahead = function(mine, theirs) return ns.Blacklist.Ahead(mine, theirs) end
