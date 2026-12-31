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
      env.GetMaxLevelForLatestExpansion = function() return 90 end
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
    T.eq(ns.News.Filters(), { "all", "loot", "achieve", "level", "guild" })
    T.eq(#T.pureNs().News.Filters(), 5) -- (Forever keeps it)
  end)

  T.it("takes the top level and the classes from the game", function()
    local ns = World().ns
    T.eq(ns.Census.MAX_LEVEL, 90)
    T.eq(ns.Census.Bracket(90), 9)
    T.eq(ns.Census.BracketLabel(9), "80-90")
    T.eq(#ns.Client.CLASSES, 13)
    local forever = T.pureNs()
    T.eq(forever.Census.MAX_LEVEL, 60)
    T.eq(forever.Census.BracketLabel(6), "50-60")
    T.eq(#forever.Client.CLASSES, 9)
  end)

  T.it("names the game's top level in its texts, in every language", function()
    local ns = World().ns
    for _, code in ipairs(ns.Locale.Languages()) do
      ns.Locale.Apply(code)
      for key in pairs(ns.Locale.LEVEL_KEYS) do
        T.truthy(ns.LocaleTables[code][key]:find("60", 1, true), code .. " " .. key .. " names no 60")
        T.truthy(ns.L[key]:find("90", 1, true) and not ns.L[key]:find("60", 1, true), code .. " " .. key)
      end
      T.eq(ns.L.AWAY_DEEDS_NONE, (ns.LocaleTables[code].AWAY_DEEDS_NONE_RETAIL:gsub("60", "90")))
    end
    -- no other text names the level
    for key, text in pairs(ns.LocaleTables.enUS) do
      if (" " .. text .. " "):find("[^%d]60[^%d%%]") then
        T.truthy(ns.Locale.LEVEL_KEYS[key] or key:find("^AWAY_DEEDS_NONE"), key .. " names level 60")
      end
    end
  end)

  T.it("knows Retail's professions", function()
    local ns = World().ns
    local P = ns.Professions
    T.eq(P.SKILL_LINES[755], "JEWELCRAFTING")
    T.eq(P.SKILL_LINES[773], "INSCRIPTION")
    T.eq(P.SKILL_LINES[794], "ARCHAEOLOGY")
    T.eq(P.SKILL_LINES[129], nil)
    T.eq(P.ParseNote("Juwe / Inschriftenkunde, Erste Hilfe"), { [755] = true, [773] = true })
    for _, skillLine in ipairs(P.ORDER) do
      T.truthy(P.SKILL_LINES[skillLine] and P.ICONS[skillLine], "profession " .. skillLine)
    end
    local forever = T.pureNs().Professions
    T.eq(forever.SKILL_LINES[755], nil)
    T.eq(forever.ParseNote("Juwelierskunst, Erste Hilfe"), { [129] = true })
  end)

  T.it("leaves out Forever's dungeons, PvP rank and talent trees", function()
    local ns = World().ns
    T.eq(#ns.Stats.DUNGEONS, 0)
    for _, page in ipairs(ns.Stats.PAGES) do
      T.truthy(page.key ~= "dungeons", "no dungeon page")
      for _, title in ipairs(page.titles) do T.truthy(title.stat ~= "resident", "no dungeon title") end
    end
    T.eq(ns.Activity.MONTH_ROWS, { 932, 98, 588, "days" })
    for _, key in ipairs(ns.UI.MEMBER_COLUMNS) do T.truthy(key ~= "role", "no role by talents") end
    T.eq(#T.pureNs().Stats.PAGES, 6)
    T.eq(#T.pureNs().Activity.MONTH_ROWS, 6)
  end)

  T.it("keeps only the statistics it uses: the others would not fit into a message", function()
    local world = World({ setup = function(env)
      env.GetStatisticsCategoryList = function() return { 1 } end
      env.GetCategoryNumAchievements = function() return 2000 end
      env.GetStatistic = function(_, i) return tostring(i), nil, i end
    end })
    local values = world.ns.GameStats.ReadOwn()
    T.eq(values[107], 107)
    T.eq(values[1999], nil)
  end)

  -- the guild news as C_GuildInfo.GetGuildNewsInfo gives them (day and month count from 0)
  local LINK = "|cnIQ4:|Hitem:212345::::::::90:::::2:1234:5678:|h[Klinge der Tests]|h|r"
  local function News(env)
    local function Row(newsType, who, what, id, data)
      return { isHeader = false, isSticky = false, newsType = newsType, whoText = who, whatText = what,
        newsDataID = id or 0, data = data or {}, weekday = 0, day = 29, month = 11, year = 26 }
    end
    local list = {
      { isHeader = true, isSticky = false, newsType = 0, newsDataID = 0, data = {}, weekday = 3, day = 29, month = 11, year = 26 },
      Row(3, "Bob-Blackrock", LINK, 212345),
      Row(1, "Ran", "Stufe 90", 6193),
      Row(0, nil, "Gildenruhm", 5000),
      Row(2, nil, "Ragnaros", 1, { 409, 0, 16 }),
      Row(1, "Ran", nil, 1), -- (not loaded yet)
      { isHeader = true, isSticky = false, newsType = 0, newsDataID = 0, data = {}, weekday = 0, day = 11, month = 11, year = 26 },
      Row(4, "Bob", LINK, 212345),
    }
    local now = os.time({ year = 2026, month = 12, day = 31, hour = 18 })
    env.GetServerTime = function() return now end
    env.QueryGuildNews = function() env.newsAsked = (env.newsAsked or 0) + 1 end
    env.GuildNewsSort = function() end
    env.GetNumGuildNews = function() return #list end
    env.C_GuildInfo.GetGuildNewsInfo = function(i) return list[i] end
    env.GUILD_NEWS_FORMAT0 = "Die Gilde hat %s errungen."
    env.GUILD_NEWS_FORMAT1 = "%s hat %s errungen."
    env.GUILD_NEWS_FORMAT2 = "%s: %s wurde besiegt."
    env.GUILD_NEWS_FORMAT3 = "%s hat %s erbeutet."
    env.GUILD_NEWS_FORMAT4 = "%s hat %s hergestellt."
    env.ACHIEVEMENTS = "Erfolge"
  end

  T.it("reads loot, achievements and bosses from the game's guild news", function()
    local world = World({ setup = News })
    local list = world.ns.GameNews.Entries()
    T.eq(#list, 5)
    local kinds = {}
    for i, e in ipairs(list) do kinds[i] = e.k end
    T.eq(kinds, { "loot", "achieve", "achieve", "achieve", "loot" })
    T.eq(list[1].p, "Bob-Blackrock")
    T.eq({ list[1].i, list[1].q }, { 212345, 4 })
    T.eq(os.date("%m-%d", list[1].at), "12-30")
    T.eq(os.date("%m-%d", list[5].at), "12-12")
    local text = world.ns.UI.NewsRowText({ row = "entry", e = list[1] })
    T.truthy(text:find("Bob-Blackrock", 1, true) and text:find("hat " .. LINK .. " erbeutet", 1, true), text)
    T.truthy(world.ns.UI.NewsRowText({ row = "entry", e = list[3] }):find("Gildenruhm", 1, true))
    T.truthy(world.ns.UI.NewsRowText({ row = "entry", e = list[4] }):find("Ragnaros wurde besiegt", 1, true))
    T.eq(world.ns.UI.NewsLink({ e = list[1] }), LINK)
  end)

  T.it("stores and shares nothing of what the game tells everyone itself", function()
    local world = World({ setup = function(env)
      News(env)
      env.LOOT_ITEM_SELF = "Ihr erhaltet Beute: %s."
    end })
    world.Fire("CHAT_MSG_LOOT", "Ihr erhaltet Beute: " .. LINK .. ".")
    T.eq(world.ns.GuildData().news or {}, {})
  end)

  T.it("shows the news in the log and the overview, asked once per visit and not again by the answer", function()
    local world = World({ setup = News })
    world.ns.UI.SelectTab("info")
    local view = world.ns.UI.TabView("info")
    local asked = world.env.newsAsked
    T.truthy(asked and asked >= 1, "the game was asked")
    for _ = 1, 3 do
      world.Fire("GUILD_NEWS_UPDATE", true)
      world.RunTimers()
    end
    T.eq(world.env.newsAsked, asked)
    view:SetFilter("achieve")
    local shown = 0
    for _, row in ipairs(view.feedRows) do if row.row == "entry" then shown = shown + 1 end end
    T.eq(shown, 3)
    -- the overview's news box: every kind the game tells is drawn
    world.ns.UI.SelectTab("overview")
    local box = world.ns.UI.OverviewChangesBox(world.env.CreateFrame("Frame"))
    box:Fill()
    local drawn = 0
    for _, row in ipairs(box.List.rows) do
      if row:IsShown() and (row.Text:GetText() or ""):find("Gildenruhm", 1, true) then drawn = drawn + 1 end
    end
    T.eq(drawn, 1)
    T.eq(world.errors, {})
  end)

  T.it("counts for the time away only days after the logout: the game tells no time", function()
    local world = World({ setup = News })
    local entries = world.ns.GameNews.Entries()
    local noon = entries[1].at
    T.eq(#world.ns.GameNews.Since(noon - 3 * 3600), 0)
    T.eq(#world.ns.GameNews.Since(noon - 86400), 4)
  end)

  T.it("draws both views of the overview, a page and the fame pages with Retail's classes", function()
    local world = World({ setup = News })
    local ns = world.ns
    ns.UI.SelectTab("overview")
    for _, phase in ipairs({ "level", "endgame" }) do
      ns.Settings().overviewPhase = phase
      ns.UI.TabView("overview"):Refresh()
    end
    ns.UI.ShowMember(ns.Roster.Find("Bob-Blackrock"))
    world.RunTimers()
    ns.UI.SelectTab("fame")
    local fame = ns.UI.TabView("fame")
    for _, page in ipairs(ns.Stats.PAGES) do
      fame.page = page.key
      fame:Refresh()
    end
    T.eq(world.errors, {})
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
