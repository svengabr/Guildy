-- Mains and nicknames set by officers, in the game (Core/OfficerBook.lua holds the rules): who may set them,
-- what counts for this player, and the nicknames the lists, the chat and the search show. Every change goes
-- out at once (Game/Sync.lua, message OFC) and fires "FAMILY".
local _, ns = ...

local GameOfficerBook = {}
ns.GameOfficerBook = GameOfficerBook

local Rules = ns.OfficerBook

local function Book()
  local guild = ns.GuildData()
  return guild and Rules.Book(guild)
end

-- Whether the player may set them: officers
function GameOfficerBook.Can()
  return ns.Roster.IsOfficer(ns.PlayerName())
end

local function InRoster()
  local keys = {}
  for _, m in ipairs(ns.Roster.Members()) do keys[m.key] = true end
  return keys
end

-- What is set for Family.Groups, Family.Of and Family.Mains: the player's own settings, then the officers'
function GameOfficerBook.Mains()
  return Rules.Mains(Book(), ns.Family.Manual(ns.DB()), InRoster())
end

local function Changed(entries)
  if not entries then return false end
  ns.Fire("FAMILY")
  ns.Sync.ShareOfficerBook(entries)
  return true
end

-- The real name of a member (m.name is a made-up one in pictures)
local function NameOf(m)
  return ns.Names.Normalize(m.fullName or m.name)
end

-- value: the main (a member), false (no alt) or nil (take back). Returns whether it changed.
function GameOfficerBook.SetMain(m, value)
  local guild = ns.GuildData()
  if not (guild and m and GameOfficerBook.Can()) then return false end
  if value then value = NameOf(value) elseif value == nil then value = "" end
  return Changed(Rules.SetMain(Rules.Book(guild), NameOf(m), value, ns.PlayerName(), ns.Now()))
end

-- The nicknames by key, kept as long as the families are (GameActivity.Get works the mains out anew after
-- "FAMILY" and every roster change)
local nicks, nicksFor
local function Nicks()
  local mains = ns.GameActivity.Get().mains
  if nicksFor ~= mains then nicks, nicksFor = Rules.Nicks(Book(), ns.Roster.Members(), mains), mains end
  return nicks
end

-- The nickname of a character's player, whatever the options say (the box to set it)
function GameOfficerBook.RawNick(key)
  return key and Nicks()[key] or nil
end

-- The entry the nickname of key comes from, nil without one
local function NickEntry(key)
  local nick, book = GameOfficerBook.RawNick(key), Book()
  if not (nick and book) then return nil end
  local mains = ns.GameActivity.Get().mains
  local best
  for other, entry in pairs(book) do
    local k = entry.k
    if k and k.v == nick and (other == key or (mains[key] and mains[other] == mains[key]))
      and (not best or k.ts > best.k.ts) then best = entry end
  end
  return best
end

-- Gives the member's player a nickname, "" takes it back. It is kept on the main as the guild sees it: what
-- the officer set by hand for themselves alone does not decide that.
function GameOfficerBook.SetNick(m, text)
  local guild, db = ns.GuildData(), ns.DB()
  if not (guild and m and GameOfficerBook.Can()) then return false end
  local book, members = Rules.Book(guild), ns.Roster.Members()
  local mains = ns.Family.Mains(members, guild.families, db and db.ownChars, Rules.Mains(book, nil, InRoster()))
  local mainKey, others = mains[m.key] or m.key, {}
  local main = m
  for _, other in ipairs(members) do
    if other.key == mainKey then
      main = other
    elseif mains[other.key] == mainKey then
      others[#others + 1] = NameOf(other)
    end
  end
  -- taking back goes for the one that shows, also when only a main set by hand brings it here
  local shown = Rules.CleanNick(text) == "" and NickEntry(m.key)
  if shown then others[#others + 1] = shown.n end
  return Changed(Rules.SetNick(book, NameOf(main), text, others, ns.PlayerName(), ns.Now()))
end

-- The nickname to show: none in pictures (it may be a real name), none when switched off in the options
function GameOfficerBook.Nick(key)
  if ns.Anon.on or ns.Settings().nicknames == false then return nil end
  return GameOfficerBook.RawNick(key)
end

-- What officers set as a member's main, { v = name or false, by, ts }, nil without
function GameOfficerBook.MainSet(key)
  local book = Book()
  local entry = type(book) == "table" and key and book[key]
  local set = entry and entry.m
  return set and set.v ~= "" and set or nil
end

-- The same while that is what counts here: nil with a setting by hand, in pictures, and for a main who left
function GameOfficerBook.MainInfo(key)
  local set = GameOfficerBook.MainSet(key)
  local manual = ns.Family.Manual(ns.DB())
  if not set or ns.Anon.on or manual[key] ~= nil then return nil end
  for _, main in pairs(manual) do
    if main == key then return nil end -- (a main by hand is no alt here)
  end
  if set.v and not ns.Roster.Find(set.v) then return nil end
  return set
end

-- Who gave the nickname that shows for key and when, { v, by, ts }
function GameOfficerBook.NickInfo(key)
  local entry = GameOfficerBook.Nick(key) and NickEntry(key)
  return entry and entry.k or nil
end
