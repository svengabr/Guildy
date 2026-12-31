-- Which language Guildy's own texts are in. One file per language fills ns.LocaleTables (they stand
-- before this file in the TOC). ns.L reads from the language in force: the client's while the files
-- load, the saved choice from ADDON_LOADED on (Core/Init.lua), so no text may be read at load time.
-- A text missing in a language reads in English, a key nobody has reads as the key name.
local _, ns = ...
ns.LocaleTables = ns.LocaleTables or {}
local TABLES = ns.LocaleTables

local Locale = {}
ns.Locale = Locale

-- every language Guildy can have, in the order they are listed and photographed (/guildy shots all)
Locale.ORDER = { "enUS", "deDE", "frFR", "esES", "ruRU", "ukUA", "ptBR", "koKR" }
-- each in its own language, never translated: found again from any language
Locale.NAMES = { enUS = "English", deDE = "Deutsch", frFR = "Français", esES = "Español", ruRU = "Русский",
  ukUA = "Українська", ptBR = "Português (Brasil)", koKR = "한국어" }
-- (no client runs in Ukrainian: ukUA is only ever a choice in the options)
-- client locales that share another one's texts
local SAME = { esMX = "esES", enGB = "enUS" }

-- The languages there are texts for, in order
function Locale.Languages()
  local list = {}
  for _, code in ipairs(Locale.ORDER) do
    if TABLES[code] then list[#list + 1] = code end
  end
  return list
end

local function Known(code)
  if type(code) ~= "string" then return nil end
  code = SAME[code] or code
  return TABLES[code] and code or nil
end

-- setting: the saved choice (nil: automatic), clientLocale: GetLocale()
function Locale.Resolve(setting, clientLocale)
  return Known(setting) or Known(clientLocale) or "enUS"
end

local current, english = TABLES.enUS or {}, TABLES.enUS or {}

function Locale.Apply(code)
  code = Known(code) or "enUS"
  Locale.current = code
  current = TABLES[code] or english
end

-- The texts that name the top level, written for Forever's 60: Retail reads its own there (Core/Client.lua)
Locale.LEVEL_KEYS = {}
for _, key in ipairs({ "NEWS_LEVEL", "OPTIONS_PHASE_TIP", "ILVL_HINT", "ENDGAME_NO_60", "ENDGAME_NO_READING", "OPTIONS_DING",
  "OPTIONS_AWAY_TIP", "AWAY_LEVELS", "AWAY_TILE_LEVELS", "AWAY_LINE_AT60" }) do
  Locale.LEVEL_KEYS[key] = true
end

ns.L = setmetatable({}, { __index = function(_, key)
  local client = ns.Client
  if client and client.retail and (Locale.LEVEL_KEYS[key] or key == "AWAY_DEEDS_NONE") then
    if key == "AWAY_DEEDS_NONE" then key = "AWAY_DEEDS_NONE_RETAIL" end -- (no legacy challenges)
    return ((current[key] or english[key] or key):gsub("60", tostring(client.maxLevel)))
  end
  return current[key] or english[key] or key
end })

Locale.Apply(Locale.Resolve(nil, rawget(_G, "GetLocale") and GetLocale() or nil))
