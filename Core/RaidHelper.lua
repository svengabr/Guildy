-- Events of the Discord bot Raid-Helper, pure. An addon cannot open a web page, but Raid-Helper shows every
-- event as JSON without a login (https://raid-helper.xyz/api/v4/events/<event ID>): the player copies that page
-- and pastes it into Guildy's event form. Fields used: title, description, startTime (unix seconds).
local _, ns = ...

local RaidHelper = {}
ns.RaidHelper = RaidHelper

RaidHelper.URL = "https://raid-helper.xyz/api/v4/events/"
RaidHelper.DESC_MAX = 255 -- the calendar's description, in letters

-- The first count letters of a text (UTF-8)
local function Letters(text, count)
  local n = 0
  for i = 1, #text do
    local byte = text:byte(i)
    if byte < 128 or byte >= 192 then
      n = n + 1
      if n > count then return text:sub(1, i - 1) end
    end
  end
  return text
end

-- Discord's markdown, mentions and emotes as plain text; no "|" (the game's color and link codes)
function RaidHelper.Plain(text)
  if type(text) ~= "string" then return "" end
  text = text:gsub("\r\n?", "\n")
  text = text:gsub("<a?:[%w_]+:%d+>", ""):gsub("<[@#][!&]?%d+>", ""):gsub("<t:%d+:?%a?>", "")
  text = text:gsub("%[([^%]\n]*)%]%(%S-%)", "%1")
  text = text:gsub("%*%*", ""):gsub("__", ""):gsub("~~", ""):gsub("`", ""):gsub("|", "")
  text = text:gsub("[ \t]+", " "):gsub(" ?\n ?", "\n"):gsub("\n\n+", "\n")
  return (text:match("^%s*(.-)%s*$"))
end

-- The event of a pasted page: { title, description, start = unix seconds }, nil for anything else
function RaidHelper.Parse(text)
  if type(text) ~= "string" then return nil end
  -- the game doubles every "|" typed or pasted into an edit box
  text = text:gsub("||", "|"):match("^[^{]*({.*})[^}]*$")
  if not text then return nil end
  local ok, data = pcall(ns.json.decode, text)
  if not ok or type(data) ~= "table" then return nil end
  local start = tonumber(data.startTime)
  local title = RaidHelper.Plain(data.title):gsub("\n", " ")
  if not start or start ~= start or start <= 0 or start >= 2 ^ 32 or title == "" then return nil end
  return { title = title, start = math.floor(start), description = Letters(RaidHelper.Plain(data.description), RaidHelper.DESC_MAX) }
end
