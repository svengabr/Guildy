-- Retail: the professions Blizzard's guild window lists for every member, online or not (C_Club.GetMemberInfo:
-- profession1ID, profession1Rank ... as CommunitiesMemberList.lua reads them). Forever has no such list.
-- Asked for after the login and when the professions tab opens; the answer (GUILD_TRADESKILL_UPDATE) is read
-- in portions, a big guild has a thousand members. The rules are Professions.ApplyGame.
local _, ns = ...

local GuildProfs = {}
ns.GuildProfs = GuildProfs

GuildProfs.GAP = 60    -- seconds between two requests
GuildProfs.PORTION = 50 -- members read per frame
GuildProfs.TRIES = 5   -- the club's member list can come later than the login

local asked, reading, scheduled

local function Skill(id, name)
  if ns.AnySecret(id, name) then return nil end
  return ns.Professions.SKILL_LINES[id] and id or ns.TradeSkill.SkillByName(name)
end

-- { [skillLine] = rank } of a member's club info, nil when the game says nothing about them
local function Known(info)
  local list
  for n = 1, 2 do
    local skillLine = Skill(info["profession" .. n .. "ID"], info["profession" .. n .. "Name"])
    if skillLine and ns.Professions.PRIMARY[skillLine] then
      local rank = info["profession" .. n .. "Rank"]
      list = list or {}
      list[skillLine] = type(rank) == "number" and not ns.IsSecret(rank) and rank or 0
    end
  end
  return list
end

local function Paused() return ns.Anon.on or ns.Stress.on or ns.ChatLockdown() end

-- tries: how often to look again when the club has no members yet
function GuildProfs.Read(tries)
  if not ns.Client.retail or reading or Paused() or not IsInGuild() then return end
  if not (C_Club and C_Club.GetGuildClubId and C_Club.GetClubMembers and C_Club.GetMemberInfo) then return end
  local clubId = ns.Try(C_Club.GetGuildClubId)
  local ids = clubId and not ns.IsSecret(clubId) and ns.Try(C_Club.GetClubMembers, clubId)
  if type(ids) ~= "table" or #ids == 0 or #ns.Roster.Members() == 0 then
    if (tries or 0) > 0 then C_Timer.After(5, function() ns.SafeCall(GuildProfs.Read, tries - 1) end) end
    return
  end
  local guild, changed = ns.GuildData(), false
  if not guild then return end
  reading = true
  local function Portion(from)
    if Paused() or ns.GuildData() ~= guild then
      reading = nil
      return
    end
    for i = from, math.min(#ids, from + GuildProfs.PORTION - 1) do
      local info = ns.Try(C_Club.GetMemberInfo, clubId, ids[i])
      local m = type(info) == "table" and not ns.IsSecret(info.guid) and ns.Roster.FindByGuid(info.guid)
      local list = m and Known(info)
      -- (the own character's professions come from its own skill list)
      if list and m ~= ns.Roster.Me() and ns.Professions.ApplyGame(ns.Store.Member(guild, m.name), list) then
        changed = true
      end
    end
    if from + GuildProfs.PORTION <= #ids then
      C_Timer.After(0, function()
        if not ns.SafeCall(Portion, from + GuildProfs.PORTION) then reading = nil end
      end)
      return
    end
    reading = nil
    if changed then ns.Fire("PROFS") end
  end
  if not ns.SafeCall(Portion, 1) then reading = nil end
end

function GuildProfs.Ask()
  if not ns.Client.retail or not IsInGuild() then return end
  if asked and GetTime() - asked < GuildProfs.GAP then return end
  asked = GetTime()
  ns.Ask("QueryGuildRecipes", rawget(_G, "QueryGuildRecipes"))
  C_Timer.After(2, function() ns.SafeCall(GuildProfs.Read, GuildProfs.TRIES) end)
end

-- GUILD_TRADESKILL_UPDATE: can come several times in a row
function GuildProfs.OnUpdate()
  if not ns.Client.retail or scheduled then return end
  scheduled = true
  C_Timer.After(1, function()
    scheduled = nil
    ns.SafeCall(GuildProfs.Read)
  end)
end
