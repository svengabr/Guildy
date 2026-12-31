-- The guild's news in the game (Core/News.lua holds the rules): loot lines of guild members as this client
-- sees them (in a group the game shows everyone's, outside one only the own), legacy challenges completed
-- while playing, and members reaching the top level (Game/Ding.lua). Each new entry goes out at once
-- (Game/Sync.lua, message NEWS). Legacy challenges count for the whole account (a twink shows its main's
-- as done), so only the moment ACHIEVEMENT_EARNED fires tells who earned one: nothing is read at login.
local _, ns = ...

local GameNews = {}
ns.GameNews = GameNews

local Rules = ns.News

local function Book()
  local guild = ns.GuildData()
  return guild and Rules.Book(guild)
end

-- The name of an instance ID in the player's language, nil when the game has none
local function PlaceName(id)
  local name = ns.Try(rawget(_G, "GetRealZoneText"), id)
  if ns.AnySecret(name) or type(name) ~= "string" or name == "" then return nil end
  return name
end

-- Every instance name of the player's language with its ID, read from the game once per session in steps
-- (GameNews.PLACE_STEP IDs a frame, up to GameNews.PLACE_MAX) so older entries with a name only find their
-- ID without anyone looting there again. A name the game gives two IDs is left out (which one an entry
-- meant cannot be told), and so is what the game answers for an ID that is no map.
GameNews.PLACE_MAX, GameNews.PLACE_STEP = 10000, 1000
local placeNames -- name -> ID once read; false while reading
local function ReadPlaceNames()
  if placeNames ~= nil then return end
  placeNames = false
  local getName = rawget(_G, "GetRealZoneText")
  if type(getName) ~= "function" then placeNames = {} return end
  local none = ns.Try(getName, GameNews.PLACE_MAX * 100) -- (an ID no map has)
  local found, twice, id = {}, {}, 1
  local function Step()
    local last = math.min(id + GameNews.PLACE_STEP - 1, GameNews.PLACE_MAX)
    for n = id, last do
      local name = ns.Try(getName, n)
      if type(name) == "string" and name ~= "" and name ~= none and not ns.AnySecret(name) then
        if found[name] and found[name] ~= n then twice[name] = true else found[name] = n end
      end
    end
    id = last + 1
    if id <= GameNews.PLACE_MAX then
      C_Timer.After(0, function() ns.SafeCall(Step) end)
      return
    end
    for name in pairs(twice) do found[name] = nil end
    placeNames = found
    local book = Book()
    if book and Rules.Repair(book, PlaceName, placeNames) > 0 then ns.Fire("NEWS") end
  end
  Step()
end

-- (tests: read the names anew)
function GameNews.ForgetPlaceNames() placeNames = nil end

-- The store without what has grown older than News.KEEP (nothing else removes it: Prune runs on a change),
-- and with the instance IDs of older entries filled in where their name is known (News.Repair)
function GameNews.Fresh()
  local book = Book()
  if book then
    Rules.Prune(book, ns.Now())
    Rules.Repair(book, PlaceName, placeNames or nil)
    if placeNames == nil then
      -- names still without an ID: the game's names of the player's language (once, in steps)
      for _, entry in pairs(book) do
        if type(entry) == "table" and entry.k == "loot" and entry.z and not entry.zi then
          ReadPlaceNames()
          break
        end
      end
    end
  end
  return book
end

-- Retail's own guild news ---------------------------------------------------------------------------------

local gameNews -- the game's list as entries, nil until read (again)
local NEWS_GAP = 10 -- seconds between two requests
local asked

-- Asks the server for the guild news, as Blizzard's news frame does when it opens. Called when a tab that
-- shows them opens and after the login, never from a redraw: the answer (GUILD_NEWS_UPDATE) redraws.
function GameNews.Ask()
  if not ns.Client.retail or not IsInGuild() then return end
  local now = GetTime()
  if asked and now - asked < NEWS_GAP then return end
  asked = now
  ns.Ask("QueryGuildNews", rawget(_G, "QueryGuildNews"))
  ns.Try(rawget(_G, "GuildNewsSort"), 0) -- (by date, with the filters chosen in Blizzard's window)
end

local newsTimer
-- GUILD_NEWS_UPDATE: can come several times in a row
function GameNews.OnGameNews()
  if not ns.Client.retail then return end
  gameNews = nil
  if newsTimer then return end
  newsTimer = true
  C_Timer.After(0.3, function()
    newsTimer = nil
    ns.Fire("NEWS")
  end)
end

local function ReadGameNews()
  if gameNews then return gameNews end
  local get = C_GuildInfo and rawget(C_GuildInfo, "GetGuildNewsInfo")
  local infos = {}
  for i = 1, get and ns.Try(rawget(_G, "GetNumGuildNews")) or 0 do
    local info = ns.Try(get, i)
    if type(info) == "table" and not ns.AnySecret(info.whoText, info.whatText, info.newsType, info.day, info.month) then
      infos[#infos + 1] = info
    end
  end
  gameNews = Rules.FromGame(infos, ns.Now(), rawget(_G, "time") or os.time, rawget(_G, "date") or os.date)
  for _, entry in ipairs(gameNews) do
    if entry.p then entry.p = ns.Names.Normalize(entry.p) end
  end
  return gameNews
end

-- What the feed shows, newest first: Guildy's own entries, on Retail with the game's news
function GameNews.Entries()
  local own = Rules.Sorted(GameNews.Fresh() or {})
  if not ns.Client.retail then return own end
  local list = {}
  for _, entry in ipairs(own) do
    if entry.k == "level" then list[#list + 1] = { entry, #list + 1 } end
  end
  for _, entry in ipairs(ReadGameNews()) do list[#list + 1] = { entry, #list + 1 } end
  table.sort(list, function(a, b)
    if a[1].at ~= b[1].at then return a[1].at > b[1].at end
    return a[2] < b[2]
  end)
  for i, pair in ipairs(list) do list[i] = pair[1] end
  return list
end

-- Entries for the time since `since` (Game/Away.lua). The game's news tell the day only: those of the day
-- of `since` itself are left out, they may be from before it.
function GameNews.Since(since)
  local date = rawget(_G, "date") or os.date
  local first = date("%Y%m%d", since)
  local list = {}
  for _, entry in ipairs(GameNews.Entries()) do
    if entry.at >= since and not (entry.day and date("%Y%m%d", entry.at) == first) then list[#list + 1] = entry end
  end
  return list
end

-- The player as witness, only with settings.share (own data stays theirs)
local function Witness()
  return ns.Settings().share and { ns.PlayerName() } or {}
end

-- Stores an entry; shares it unless it is the player's own while sharing is off
local function Record(entry, own)
  local book = Book()
  if not book then return nil end
  local stored, changed = Rules.Add(book, entry, ns.Now())
  if not stored or not changed then return stored end
  ns.Fire("NEWS")
  if not own or ns.Settings().share then ns.Sync.ShareNews({ stored }) end
  return stored
end

local function Formats()
  return { item = rawget(_G, "LOOT_ITEM"), multiple = rawget(_G, "LOOT_ITEM_MULTIPLE"),
    self = rawget(_G, "LOOT_ITEM_SELF"), selfMultiple = rawget(_G, "LOOT_ITEM_SELF_MULTIPLE") }
end

local function IsMount(itemID)
  local journal = rawget(_G, "C_MountJournal")
  local mount = journal and journal.GetMountFromItem and ns.Try(journal.GetMountFromItem, itemID)
  return mount ~= nil and mount ~= false and not ns.AnySecret(mount)
end

-- The instance the player is in: its name as this client writes it and its ID (the same in every
-- language), nil outside one
local function Instance()
  local name, kind, _, _, _, _, _, id = ns.Try(rawget(_G, "GetInstanceInfo"))
  if ns.AnySecret(name, kind, id) or type(name) ~= "string" or name == "" or kind == "none" or kind == nil then
    return nil
  end
  if type(id) ~= "number" or id < 1 or id ~= math.floor(id) then id = nil end
  return name, id
end

-- CHAT_MSG_LOOT: an epic or better, or a mount, looted by a guild member
function GameNews.OnLoot(text)
  if ns.Client.retail then return end -- (the game's own news have it: GameNews.Entries)
  if ns.AnySecret(text) or not ns.GuildKey() then return end
  local loot = Rules.ParseLoot(text, Formats())
  if not loot then return end
  local m = ns.Roster.Find(loot.self and ns.PlayerName() or loot.name)
  if not m then return end
  local itemID, quality = Rules.LinkInfo(loot.link)
  if not itemID then return end
  if quality == nil then
    local item = rawget(_G, "C_Item")
    quality = item and item.GetItemQualityByID and ns.Try(item.GetItemQualityByID, itemID)
    if ns.AnySecret(quality) or type(quality) ~= "number" then quality = 0 end
  end
  local mount = IsMount(itemID)
  if quality < 4 and not mount then return end
  local p = ns.Names.Normalize(m.fullName)
  local zone, zoneId = Instance()
  Record({ k = "loot", p = p, at = ns.Now(), i = itemID, q = quality, m = mount or nil, z = zone, zi = zoneId,
    w = Witness() },
    ns.Names.Same(p, ns.PlayerName()))
end

-- ACHIEVEMENT_EARNED: the character playing completed a legacy challenge. On Retail these are ordinary
-- achievements, which the game tells the guild itself.
function GameNews.OnAchievement(id)
  if ns.Client.retail then return end
  if ns.AnySecret(id) or type(id) ~= "number" or not ns.GuildKey() then return end
  local _, name = ns.Try(rawget(_G, "GetAchievementInfo"), id)
  if ns.AnySecret(name) or type(name) ~= "string" or name == "" then return end
  Record({ k = "legacy", p = ns.PlayerName(), at = ns.Now(), i = id, w = Witness() }, true)
end

-- A member reached the top level (Game/Ding.lua, once per member and session)
function GameNews.OnLevel(m)
  if type(m) ~= "table" or not ns.GuildKey() then return end
  local p = ns.Names.Normalize(m.fullName or m.name or "")
  if p == "" then return end
  Record({ k = "level", p = p, at = ns.Now(), i = ns.Census.MAX_LEVEL, w = Witness() },
    ns.Names.Same(p, ns.PlayerName()))
end

-- Names and icons for the feed ---------------------------------------------------------------------------

local wanted = {} -- itemID -> true: asked the client for it, the feed waits for its name; "failed": the game has none

-- An item's name, nil until the client has it (asked for once; its answer redraws the feed)
function GameNews.ItemName(itemID)
  local item = rawget(_G, "C_Item")
  local name = item and item.GetItemNameByID and ns.Try(item.GetItemNameByID, itemID)
  if not (type(name) == "string" and name ~= "") then name = ns.Try(rawget(_G, "GetItemInfo"), itemID) end
  if type(name) == "string" and name ~= "" and not ns.AnySecret(name) then return name end
  if not wanted[itemID] then
    wanted[itemID] = true
    if item and item.RequestLoadItemDataByID then ns.Try(item.RequestLoadItemDataByID, itemID) end
  end
  return nil
end

-- The item's full link, as the chat takes it; nil (and asked for) until the client knows the item
function GameNews.ItemLink(itemID)
  local item = rawget(_G, "C_Item")
  local _, link = ns.Try(item and item.GetItemInfo or rawget(_G, "GetItemInfo"), itemID)
  if type(link) == "string" and not ns.AnySecret(link) and link:find("|Hitem:", 1, true) then return link end
  GameNews.ItemName(itemID)
  return nil
end

function GameNews.ItemIcon(itemID)
  local item = rawget(_G, "C_Item")
  local icon = item and item.GetItemIconByID and ns.Try(item.GetItemIconByID, itemID)
  if icon == nil then icon = ns.Try(rawget(_G, "GetItemIcon"), itemID) end
  return not ns.AnySecret(icon) and icon or nil
end

function GameNews.ChallengeName(id)
  local _, name = ns.Try(rawget(_G, "GetAchievementInfo"), id)
  return type(name) == "string" and not ns.AnySecret(name) and name or nil
end

-- GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT: an item the feed waited for has its name now
-- An item the game does not have stays a placeholder and is not asked for again: a redraw would ask anew,
-- and its answer would redraw again, for as long as the row is in view
function GameNews.OnItemInfo(itemID, success)
  if wanted[itemID] ~= true then return end
  if success == false then
    wanted[itemID] = "failed"
    return
  end
  wanted[itemID] = nil
  ns.Fire("NEWS")
end
