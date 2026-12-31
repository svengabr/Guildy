-- Guildy on Retail: a character is "Name-Realm" there (on Forever the last name stands in the realm's place),
-- guilds belong to a realm, and there are achievements but no legacy challenges
local T = ...

local function World(opts)
  opts = opts or {}
  local world = dofile(T.testsDir .. "/wow.lua")(T, {
    width = 3000, height = 2000,
    roster = {
      { "Ran-AzjolNerub", "Offizier", 1, 90, "Druide", "Sturmwind", "", "", true, 0, "DRUID", nil, nil, false, nil, nil, "Player-1-01" },
      { "Bob-Blackrock", "Offizier", 1, 90, "Paladin", "Eisenschmiede", "Twink von Ran", "", false, 0, "PALADIN", nil, nil, false, nil, nil, "Player-2-02" },
      { "Bob-AzjolNerub", "Haifutter", 2, 21, "Schurke", "Dämmerwald", "", "", true, 0, "ROGUE", nil, nil, false, nil, nil, "Player-1-03" },
    },
    setup = function(env)
      env.GetBuildInfo = function() return "12.1.7", "71586", "Dec 20 2026", 120107 end
      env.GetNormalizedRealmName = function() return "AzjolNerub" end
      env.GetRealmName = function() return "Azjol-Nerub" end
      env.UnitName = function() return "Ran", nil end
      env.GetGuildInfo = function() return "Murloc Mafia", "Haifutter", 1, opts.guildRealm end
      -- (the client has Forever's rules in its enum, none of them active)
      env.Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
      env.C_GameRules = { IsGameRuleActive = function() return false end }
      if opts.setup then opts.setup(env) end
    end,
  })
  world.Fire("ADDON_LOADED", "Guildy")
  world.Fire("PLAYER_LOGIN")
  world.Fire("GUILD_ROSTER_UPDATE")
  world.RunTimers()
  world.env.CommunitiesFrame:Show()
  return world
end

T.describe("Retail", function()
  T.it("is told from Forever by the interface number", function()
    T.eq(World().ns.Client.retail, true)
    local forever = dofile(T.testsDir .. "/wow.lua")(T, { setup = function(env)
      env.GetBuildInfo = function() return "1.60.1", "71619", "Dec 20 2026", 16001 end
    end })
    T.eq(forever.ns.Client.retail, false)
    T.eq(T.pureNs().Client.retail, false)
  end)

  T.it("keeps the realm in a name, however it is written", function()
    local Names = World().ns.Names
    T.eq(Names.Normalize("Bob-Blackrock"), "Bob-Blackrock")
    T.eq(Names.Normalize("Bob"), "Bob-AzjolNerub")
    T.eq(Names.Normalize("Bob-Azjol-Nerub"), "Bob-AzjolNerub")
    T.eq(Names.Normalize("Bob-Area 52"), "Bob-Area52")
    T.eq(Names.Normalize(Names.Normalize("Bob-Azjol-Nerub")), "Bob-AzjolNerub")
    T.eq(Names.Normalize(""), "")
    T.eq(Names.Key("BOB-Blackrock"), "bob-blackrock")
    T.eq(Names.Same("Bob", "Bob-Azjol-Nerub"), true)
    T.eq(Names.Same("Bob", "Bob-Blackrock"), false)
    T.eq(Names.FromUnit("Bob", "Blackrock"), "Bob-Blackrock")
    T.eq(Names.FromUnit("Bob", nil), "Bob-AzjolNerub")
    T.eq(Names.ToServer("Bob-Blackrock"), "Bob-Blackrock")
  end)

  T.it("does not remember a key made before the realm was known", function()
    local known
    local world = World({ setup = function(env)
      env.GetNormalizedRealmName = function() return known end
      env.GetRealmName = function() return known or "" end
    end })
    T.eq(world.ns.Names.Key("Bob"), "bob")
    known = "Blackrock"
    T.eq(world.ns.Names.Key("Bob"), "bob-blackrock")
  end)

  T.it("finds the player and tells members of two realms apart", function()
    local world = World()
    local Roster = world.ns.Roster
    T.eq(Roster.Find(world.ns.PlayerName()).guid, "Player-1-01")
    T.eq(Roster.Find("Bob").guid, "Player-1-03")
    T.eq(Roster.Find("Bob-Blackrock").guid, "Player-2-02")
    T.eq(world.errors, {})
  end)

  T.it("shows the realm only of characters from another one", function()
    local ns = World().ns
    T.eq(ns.DisplayName("Bob-AzjolNerub"), "Bob")
    T.eq(ns.DisplayName("Bob-Blackrock"), "Bob-Blackrock")
  end)

  T.it("links an alt by a note that names the main without the realm", function()
    local ns = World().ns
    T.eq(ns.GameActivity.MainOf("bob-blackrock"), "ran-azjolnerub")
  end)

  T.it("keys the guild by its realm, not by a ruleset", function()
    T.eq(World().ns.GuildKey(), "Murloc Mafia@AzjolNerub")
    T.eq(World({ guildRealm = "Blackrock" }).ns.GuildKey(), "Murloc Mafia@Blackrock")
    -- a guild of the same name on another realm is another guild
    local world = World()
    world.ns.DB().guilds = { ["Murloc Mafia@Blackrock"] = { members = { a = {} } } }
    T.eq(world.ns.GuildKey(), "Murloc Mafia@AzjolNerub")
  end)

  T.it("takes one name with a realm on the blacklist", function()
    local format = World().ns.Blacklist.FormatName
    T.eq(format("bob"), "Bob-AzjolNerub")
    T.eq(format("bob-Blackrock"), "Bob-Blackrock")
    T.eq(format("b0b"), nil)
  end)

  T.it("records no achievement as a legacy challenge and offers no filter for them", function()
    local world = World({ setup = function(env)
      env.GetAchievementInfo = function(id) return id, "Stufe 90" end
    end })
    local ns = world.ns
    world.Fire("ACHIEVEMENT_EARNED", 6193)
    T.eq(ns.GuildData().news or {}, {})
    for _, filter in ipairs(ns.News.Filters()) do T.truthy(filter ~= "legacy") end
    T.eq(#ns.News.Filters(), 4)
    T.eq(#T.pureNs().News.Filters(), 5) -- (Forever keeps it)
  end)

  T.it("opens every tab without an error", function()
    local world = World()
    world.calls.texts = {}
    local texts = world.calls.texts
    for _, tab in ipairs({ "overview", "chat", "members", "professions", "fame", "bank", "events", "info", "communities", "blacklist" }) do
      world.ns.UI.SelectTab(tab)
      world.RunTimers()
    end
    for _, text in ipairs(texts) do
      T.truthy(not text:find("AzjolNerub", 1, true), "the own realm shows: " .. text)
    end
    -- the texts of the member list's rows are kept by the stubs themselves
    world.ns.UI.SelectTab("members")
    local shown = {}
    for _, row in ipairs(world.ns.UI.TabView("members").List.rows) do
      if row:IsShown() and row.member then shown[#shown + 1] = row.Cells.name:GetText() end
    end
    T.truthy(#shown >= 2, "rows are shown")
    for _, text in ipairs(shown) do T.truthy(not text:find("AzjolNerub", 1, true), text) end
    T.eq(world.errors, {})
  end)
end)
