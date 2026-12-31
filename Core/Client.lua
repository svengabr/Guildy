-- Which game Guildy runs in: WoW Forever (interface 1.60, 16001) or Retail (12.x, 120000 and up). The two
-- clients share most of their code and also the project constants, so the interface number tells them apart.
-- Everything that depends on the game asks ns.Client.retail; without a client (tests) it is Forever.
local _, ns = ...

local Client = {}
ns.Client = Client

Client.RETAIL_FROM = 100000

local getBuildInfo = rawget(_G, "GetBuildInfo")
local interface = getBuildInfo and select(4, getBuildInfo())
Client.retail = type(interface) == "number" and interface >= Client.RETAIL_FROM

-- The top level: Retail's changes with every expansion, so the game says it (90 with Midnight)
Client.maxLevel = 60
if Client.retail then
  local getMax = rawget(_G, "GetMaxLevelForLatestExpansion")
  local level = getMax and getMax()
  Client.maxLevel = type(level) == "number" and level > 60 and level or 90
end

Client.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
if Client.retail then
  for _, classFile in ipairs({ "DEATHKNIGHT", "MONK", "DEMONHUNTER", "EVOKER" }) do
    Client.CLASSES[#Client.CLASSES + 1] = classFile
  end
end
