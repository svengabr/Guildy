-- Talent specs of guild members, pure: the record of points per talent tree, its wire form, merge, and
-- the spec decided from it (weights in Core/StatWeights.lua). The game side is Game/Talents.lua.
-- (Talent specs, not the profession specializations of Core/Specs.lua.)
--   guild.talents[nameKey] = { ts = when read, src = "self"|"seen"|"relay"|"api", trees = { p1, p2, p3 } }
--   p1..p3: points spent in the class's three talent trees, in the game's tab order
--   optional second: the points of the other talent group (dual specialization), { p1, p2, p3 }. The game
--   tells it only for the own character, so it comes from the member's own Guildy or from tools/bnet-sync.
--   optional spec: the specialization ID of the main tree (tools/bnet-sync knows it from the API)
-- On the wire it rides in the GEAR message as k = { ts, src, p = { p1, p2, p3 }, s = specID?, d = second? }
-- (Game/Sync.lua); older Guildy versions ignore the field, and records without s parse as before.
local _, ns = ...

local Talents = {}
ns.Talents = Talents

Talents.MIN_LEVEL = 10    -- the first talent point
Talents.MIN_POINTS = 5    -- points the main tree needs before it says anything
Talents.MAX_POINTS = 100  -- per tree (Classic has 51 at level 60)
Talents.MAX_AGE = 60 * 86400
Talents.SOURCES = { self = true, seen = true, relay = true, api = true }
-- feral cat or bear by the worn gear: bear with this much defense on it, or with stamina at least this
-- many times agility and strength together
Talents.BEAR_DEFENSE = 10
Talents.BEAR_STAMINA = 1.2

local STA, AGI, STR, DEF = "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STRENGTH_SHORT",
  "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"

local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end
local function IsPoints(n) return IsInt(n) and n >= 0 and n <= Talents.MAX_POINTS end

-- One talent tab of GetTalentTabInfo's results: { name, points }, nil when they make no sense. Classic
-- clients give name, icon, pointsSpent, fileName; later ones id, name, description, icon, pointsSpent, ...
function Talents.TabPoints(...)
  local a, b, c, _, e = ...
  local name, points
  if type(a) == "string" then
    name, points = a, c
  elseif type(b) == "string" then
    name, points = b, e
  end
  if not (name and IsPoints(points)) then return nil end
  return { name = name, points = points }
end

-- The trees { p1, p2, p3 } of three tabs (TabPoints), nil for anything else
function Talents.FromTabs(tabs)
  if type(tabs) ~= "table" or #tabs ~= 3 then return nil end
  local trees = {}
  for i = 1, 3 do
    local points = type(tabs[i]) == "table" and tabs[i].points
    if not IsPoints(points) then return nil end
    trees[i] = points
  end
  return trees
end

local function Trees(list)
  if type(list) ~= "table" or #list ~= 3 then return nil end
  for i = 1, 3 do
    if not IsPoints(list[i]) then return nil end
  end
  return { list[1], list[2], list[3] }
end

-- A record from the guild (wire form) as stored, or nil
function Talents.Validate(raw, now)
  if type(raw) ~= "table" or not IsInt(raw.ts) or raw.ts <= 0 or raw.ts > now + 300 then return nil end
  local trees = Trees(raw.p)
  if not trees then return nil end
  local rec = { ts = raw.ts, src = Talents.SOURCES[raw.src] and raw.src or "relay", trees = trees }
  if IsInt(raw.s) and raw.s > 0 then rec.spec = raw.s end
  rec.second = Trees(raw.d)
  return rec
end

-- The wire form of a stored record (s: the main tree's specialization ID, where known)
function Talents.Wire(rec)
  return { ts = rec.ts, src = rec.src, p = { rec.trees[1], rec.trees[2], rec.trees[3] },
    s = IsInt(rec.spec) and rec.spec > 0 and rec.spec or nil, d = Trees(rec.second) }
end

local function SamePoints(a, b)
  return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
end

-- A reading by someone else (an inspect, the script, an older Guildy) shows the active group only. What the
-- member's own Guildy told of the other group stays while the points still fit: unchanged, or switched over.
local function KeepSecond(have, rec)
  if rec.second or rec.src == "self" or type(have) ~= "table" then return end
  local first, second = Trees(have.trees), Trees(have.second)
  if not (first and second) then return end
  if SamePoints(rec.trees, first) then
    rec.second = second
  elseif SamePoints(rec.trees, second) then
    rec.second = first
  end
end

-- Newer wins; at the same time the member's own reading wins. True when rec was taken.
function Talents.Merge(book, key, rec)
  if type(rec) ~= "table" or not Trees(rec.trees) or not IsInt(rec.ts) then return false end
  local have = book[key]
  if type(have) == "table" and type(have.ts) == "number" then
    if have.ts > rec.ts then return false end
    -- (an older Guildy passes a record on without the second group: the full one still completes it)
    local completes = Trees(rec.second) ~= nil and not have.second and Talents.Same({ trees = rec.trees }, { trees = have.trees })
    if have.ts == rec.ts and not completes and (rec.src ~= "self" or have.src == "self") then return false end
  end
  KeepSecond(have, rec)
  book[key] = rec
  return true
end

-- Whether two records hold the same points
function Talents.Same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" or type(a.trees) ~= "table" or type(b.trees) ~= "table" then return false end
  for i = 1, 3 do
    if a.trees[i] ~= b.trees[i] then return false end
  end
  local x, y = Trees(a.second), Trees(b.second)
  if not (x and y) then return x == y end
  return SamePoints(x, y)
end

-- { [nameKey] = ts } of the records younger than MAX_AGE
function Talents.Digest(book, now)
  local digest = {}
  for key, rec in pairs(type(book) == "table" and book or {}) do
    if type(rec) == "table" and type(rec.ts) == "number" and now - rec.ts <= Talents.MAX_AGE then digest[key] = rec.ts end
  end
  return digest
end

-- Removes the records of members not in keep. Returns how many were removed.
function Talents.Prune(book, keep)
  local removed = 0
  for key in pairs(book) do
    if not keep[key] then
      book[key] = nil
      removed = removed + 1
    end
  end
  return removed
end

-- Cat or bear by the worn pieces' stats (a list of stat tables): bear with defense or a stamina-heavy set
local function Feral(worn)
  local sta, agiStr, def = 0, 0, 0
  for _, stats in ipairs(worn or {}) do
    local function N(key) local v = stats[key] return type(v) == "number" and v > 0 and v or 0 end
    sta, agiStr, def = sta + N(STA), agiStr + N(AGI) + N(STR), def + N(DEF)
  end
  if def >= Talents.BEAR_DEFENSE or (sta > 0 and sta >= Talents.BEAR_STAMINA * agiStr) then return "DRUID_BEAR" end
  return "DRUID_CAT"
end

-- The spec (a key of StatWeights.WEIGHTS) of a member of classFile at level with rec (a talent record),
-- and the main tree's number; nil below MIN_LEVEL, with fewer than MIN_POINTS in the main tree, for a tie
-- between trees of different specs, or without a record. worn: the worn pieces' stats (feral cat or bear).
function Talents.Decide(classFile, level, rec, worn)
  local specs = classFile and ns.StatWeights.TREES[classFile]
  local trees = specs and type(rec) == "table" and Trees(rec.trees)
  if not trees or (level or 0) < Talents.MIN_LEVEL then return nil end
  local top = math.max(trees[1], trees[2], trees[3])
  if top < Talents.MIN_POINTS then return nil end
  local spec, tree
  for i = 1, 3 do
    if trees[i] == top then
      if not spec then
        spec, tree = specs[i], i
      elseif specs[i] ~= spec then
        return nil
      end
    end
  end
  if spec == "DRUID_FERAL" then spec = Feral(worn) end
  return spec, tree
end

-- The spec of the other talent group, nil without one. A second feral spec stays unknown: cat or bear is
-- told by the worn gear, and that belongs to the active group.
function Talents.DecideSecond(classFile, level, rec)
  local second = type(rec) == "table" and Trees(rec.second)
  local spec = second and Talents.Decide(classFile, level, { trees = second })
  if spec == "DRUID_CAT" or spec == "DRUID_BEAR" then return nil end
  return spec
end
