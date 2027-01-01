-- What officers set for the whole guild, pure: who is whose main, and nicknames. Shared between Guildy users
-- (Game/Sync.lua, SUM field o and message OFC) the blacklist's way.
--   guild.officerBook = { [nameKey] = { n = name, m = { v, by, ts } | nil, k = { v, by, ts } | nil } }
--   m.v: the main's name, false (no alt) or "" (taken back); k.v: the nickname, "" when taken back
-- Main and nickname each go by their own time, so two officers working on the same member do not undo each
-- other. What was taken back stays as an entry, so an older copy can't bring it back. A received value counts
-- when the officer named in it, or whoever sent it, holds an officer rank in the receiver's roster: the
-- second keeps what an officer set who has left since.
local _, ns = ...

local OfficerBook = {}
ns.OfficerBook = OfficerBook

OfficerBook.NICK_MAX = 20 -- letters
OfficerBook.NAME_MAX = 64
OfficerBook.FUTURE = 3600 -- seconds a received time may lie after the own clock
OfficerBook.WIRE_ENTRIES = 40 -- entries a message carries
local WIRE_MAX = 2000 -- entries of a message that are looked at
local FIELDS = { "m", "k" }

-- The guild's book. Checked once a session: what a damaged SavedVariables file left is thrown away.
local checked = setmetatable({}, { __mode = "k" })
function OfficerBook.Book(guild)
  if type(guild.officerBook) ~= "table" then guild.officerBook = {} end
  local book = guild.officerBook
  if checked[book] then return book end
  checked[book] = true
  for key, entry in pairs(book) do
    if type(entry) ~= "table" or type(entry.n) ~= "string" then
      book[key] = nil
    else
      for _, field in ipairs(FIELDS) do
        local f = entry[field]
        local kind = type(f) == "table" and type(f.v)
        if not (kind == "string" or (kind == "boolean" and field == "m" and not f.v)) or type(f.by) ~= "string"
          or type(f.ts) ~= "number" then entry[field] = nil end
      end
    end
  end
  return book
end

-- A nickname as it is kept: one line, without the game's markup sign, at most NICK_MAX letters
function OfficerBook.CleanNick(text)
  if type(text) ~= "string" then return "" end
  text = ns.Names.Trim((text:gsub("|", ""):gsub("[%c%s]+", " ")))
  local letters = {}
  for letter in text:gmatch("[%z\1-\127\192-\255][\128-\191]*") do -- (UTF-8: a lead byte and what follows it)
    if #letters == OfficerBook.NICK_MAX then break end
    letters[#letters + 1] = letter
  end
  return ns.Names.Trim(table.concat(letters))
end

-- A character's name, nil for what can't be one
local function Name(name)
  if type(name) ~= "string" or #name > OfficerBook.NAME_MAX or name:find("[|%c]") then return nil end
  name = ns.Names.Normalize(name)
  return name ~= "" and name or nil
end

-- A main's or nickname's value as it is kept, nil when it is none
local function Value(field, v)
  if field == "k" then return type(v) == "string" and OfficerBook.CleanNick(v) or nil end
  if v == false or v == "" then return v end
  return Name(v)
end

-- Whether b takes the place of a: later, at the same time the one of the larger name (every client ends on
-- the same)
local function Newer(a, b)
  if not a then return true end
  if a.ts ~= b.ts then return b.ts > a.ts end
  return ns.Names.Key(b.by) > ns.Names.Key(a.by)
end

-- Changing ----------------------------------------------------------------------------------------------------

-- Sets one field (m or k) of a character. Always later than what was there: two changes in one second, or one
-- after a value from a clock that runs ahead, still end everywhere on the last.
local function Set(book, name, field, value, by, now)
  local key = ns.Names.Key(name)
  local entry = book[key] or {}
  book[key] = entry
  entry.n = name
  entry[field] = { v = value, by = by, ts = math.max(now, entry[field] and entry[field].ts + 1 or 0) }
  return entry
end

-- The key of the main an officer set for key, nil without one
local function MainKey(book, key)
  local m = type(book[key]) == "table" and book[key].m
  return m and m.v and m.v ~= "" and ns.Names.Key(m.v) or nil
end

-- value: the main's name, false (no alt) or "" (take back). A main that hangs on this character itself, also
-- over others, hangs on nobody any more (the two swap). Returns the entries that changed, nil when the value is none.
function OfficerBook.SetMain(book, name, value, by, now)
  name, value = Name(name), Value("m", value)
  if not name or value == nil then return nil end
  local key, changed = ns.Names.Key(name), {}
  if value and value ~= "" then
    local mainKey = ns.Names.Key(value)
    if mainKey == key then return nil end
    local at, seen = mainKey, {}
    while at and not seen[at] do
      seen[at] = true
      local up = MainKey(book, at)
      if up == key then
        changed[#changed + 1] = Set(book, book[mainKey].n, "m", "", by, now)
        break
      end
      at = up
    end
  end
  table.insert(changed, 1, Set(book, name, "m", value, by, now))
  return changed
end

-- Gives a player a nickname, kept on name (the main); others: the names of the player's other characters,
-- whose own nicknames go. "" takes it back. Returns the entries that changed.
function OfficerBook.SetNick(book, name, text, others, by, now)
  name = Name(name)
  if not name then return nil end
  local changed = { Set(book, name, "k", OfficerBook.CleanNick(text), by, now) }
  for _, other in ipairs(others or {}) do
    local entry = book[ns.Names.Key(other)]
    if entry and entry.k and entry.k.v ~= "" and entry ~= changed[1] then
      changed[#changed + 1] = Set(book, entry.n, "k", "", by, now)
    end
  end
  return changed
end

-- Reading -----------------------------------------------------------------------------------------------------

-- What Family.Groups and Family.Mains take as set: { [key] = mainKey | false }. manual: what the player set by
-- hand (GuildyDB.myMains), which counts before the officers' (a main set by hand is no alt of anyone there).
-- inRoster: { [key] = true }; an officer's main who left the guild counts for nothing. A chain (an alt of an
-- alt) leads to its end, a circle ends at its smallest key.
function OfficerBook.Mains(book, manual, inRoster)
  manual = type(manual) == "table" and manual or {}
  if type(book) ~= "table" or next(book) == nil then return manual end
  local raw, byHand = {}, {}
  for key, main in pairs(manual) do
    raw[key] = main
    if main then byHand[main] = true end
  end
  for key, entry in pairs(book) do
    if raw[key] == nil and not byHand[key] and type(entry) == "table" and entry.m then
      if entry.m.v == false then
        raw[key] = false
      else
        local main = MainKey(book, key)
        if main and main ~= key and inRoster[main] then raw[key] = main end
      end
    end
  end
  local out = {}
  for key, main in pairs(raw) do
    if main then
      local at, seen = key, {}
      while raw[at] and not seen[at] do
        seen[at] = true
        at = raw[at]
      end
      if raw[at] then -- a circle: once around it for its smallest key
        local first, walk = at, raw[at]
        while walk ~= first do
          if walk < at then at = walk end
          walk = raw[walk]
        end
      end
      if at ~= key then out[key] = at end
    else
      out[key] = false
    end
  end
  return out
end

-- The nickname of every member that has one, { [key] = nick }: its own, else its main's, else the newest in
-- its family. mains: Family.Mains
function OfficerBook.Nicks(book, members, mains)
  local nicks, newest = {}, {}
  if type(book) ~= "table" or next(book) == nil then return nicks end
  local function Own(key)
    local k = key and type(book[key]) == "table" and book[key].k
    return k and k.v ~= "" and k or nil
  end
  for _, m in ipairs(members) do
    local own, main = Own(m.key), mains[m.key]
    if own and main and (not newest[main] or Newer(newest[main], own)) then newest[main] = own end
  end
  for _, m in ipairs(members) do
    local main = mains[m.key]
    local k = Own(m.key) or Own(main) or (main and newest[main])
    if k then nicks[m.key] = k.v end
  end
  return nicks
end

-- Sharing -----------------------------------------------------------------------------------------------------

-- An entry as it goes on the wire: the known fields only
function OfficerBook.Item(entry)
  local item = { n = entry.n }
  for _, field in ipairs(FIELDS) do
    local f = entry[field]
    if f then item[field] = { v = f.v, by = f.by, ts = f.ts } end
  end
  return item
end

-- The given entries as messages: lists of WIRE_ENTRIES items
function OfficerBook.Messages(entries)
  local messages = {}
  for i, entry in ipairs(entries) do
    local at = math.floor((i - 1) / OfficerBook.WIRE_ENTRIES) + 1
    messages[at] = messages[at] or {}
    table.insert(messages[at], OfficerBook.Item(entry))
  end
  return messages
end

-- The whole book as messages, in key order
function OfficerBook.Wire(book)
  local keys, entries = {}, {}
  for key, entry in pairs(type(book) == "table" and book or {}) do
    if type(entry) == "table" and entry.n then keys[#keys + 1] = key end
  end
  table.sort(keys)
  for i, key in ipairs(keys) do entries[i] = book[key] end
  return OfficerBook.Messages(entries)
end

-- Takes in a received list. isOfficer(name) -> bool, in the receiver's roster. Returns whether anything changed.
function OfficerBook.Apply(book, list, sender, now, isOfficer)
  if type(list) ~= "table" then return false end
  local changed, trusted = false, isOfficer(sender)
  for i = 1, math.min(#list, WIRE_MAX) do
    local item = list[i]
    local name = type(item) == "table" and Name(item.n)
    local key = name and ns.Names.Key(name)
    for _, field in ipairs(name and FIELDS or {}) do
      local raw = type(item[field]) == "table" and item[field] or {}
      local by, value = Name(raw.by), Value(field, raw.v)
      if by and value ~= nil and type(raw.ts) == "number" and raw.ts > 0 and raw.ts <= now + OfficerBook.FUTURE
        and (trusted or isOfficer(by)) and not (field == "m" and value and ns.Names.Key(value) == key) then
        local entry = book[key]
        local rec = { v = value, by = by, ts = raw.ts }
        if Newer(entry and entry[field], rec) then
          if not entry then
            entry = {}
            book[key] = entry
          end
          entry.n, entry[field] = name, rec
          changed = true
        end
      end
    end
  end
  return changed
end

-- A number for who set a value: two officers in the same second make two different checksums
local function Mark(name)
  local sum = 0
  for i = 1, #name do sum = (sum * 31 + name:byte(i)) % 65521 end
  return sum
end

-- What a client knows, in three numbers: values, the newest time, a checksum of times and officers
function OfficerBook.Digest(book)
  local digest = { n = 0, m = 0, s = 0 }
  for _, entry in pairs(type(book) == "table" and book or {}) do
    for _, field in ipairs(FIELDS) do
      local f = type(entry) == "table" and entry[field]
      if type(f) == "table" and type(f.ts) == "number" then
        digest.n, digest.m = digest.n + 1, math.max(digest.m, f.ts)
        digest.s = (digest.s + f.ts + Mark(ns.Names.Key(f.by))) % 2147483647
      end
    end
  end
  return digest
end

-- Whether this client should offer its book: it knows a newer value, or as new but more, or as many others
-- (then both sides offer, since neither can tell who has the one that counts)
function OfficerBook.Ahead(mine, theirs)
  local m, n = tonumber(theirs.m) or 0, tonumber(theirs.n) or 0
  return mine.m > m or (mine.m == m and (mine.n > n or (mine.n == n and mine.s ~= theirs.s)))
end
