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
      env.GetStatistic = function(id, i)
        env.statCalls = (env.statCalls or 0) + 1
        if i then return tostring(i), nil, i end
        return id == 107 and "660.559" or "--"
      end
    end })
    world.env.statCalls = 0
    local values = world.ns.GameStats.ReadOwn()
    T.eq(values[107], 660559)
    T.eq(values[1999], nil)
    -- (all of them, one by one, froze the game)
    T.truthy(world.env.statCalls < 60, world.env.statCalls .. " statistics asked for")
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
    fame.page = "economy"
    fame:Refresh()
    T.eq(fame.Economy.Hint:GetText(), ns.L.FAME_GEAR_HINT:format(0, #ns.Roster.Members()))
    T.eq(world.errors, {})
  end)

  T.it("shows no statistic Retail no longer has", function()
    local ns = World().ns
    local GONE = { 594, 321, 918, 1150, 1044, 1043, 339, 342, 931, 1466, 529, 378, 377 }
    for _, id in ipairs(GONE) do T.eq(ns.Stats.Wanted()[id], nil, "statistic " .. id) end
    local keys = {}
    for i, page in ipairs(ns.Stats.PAGES) do
      keys[i] = page.key
      for _, id in ipairs(page.headline) do T.truthy(not ns.Stats.GONE[id], "tile " .. tostring(id)) end
      for _, title in ipairs(page.titles) do T.truthy(not ns.Stats.GONE[title.stat], "title " .. tostring(title.stat)) end
    end
    T.eq(keys, { "general", "economy", "pvp", "fun" })
    local forever = T.pureNs().Stats
    T.eq(forever.Wanted()[594], true)
    T.eq(#forever.SPENDING, 4)
  end)

  T.it("compares the item level worn: upgrades are not in an item's ID", function()
    local S = World().ns.Stats
    T.eq(S.GearLevel({ [S.GEAR.BEST] = 511, [S.GEAR.ILVL] = 1843 }), 1843)
    T.eq(S.GearRating(20, 90), "ok")
    local F = T.pureNs().Stats
    T.eq(F.GearLevel({ [F.GEAR.BEST] = 511, [F.GEAR.ILVL] = 400 }), 511)
  end)

  T.it("reads a profession's skill of the newest expansion, not Classic's", function()
    local world = World({ setup = function(env)
      env.C_TradeSkillUI = {
        GetAllRecipeIDs = function() return { 5, 6 } end,
        GetRecipeInfo = function() return { learned = true } end,
        GetBaseProfessionInfo = function() return { professionID = 165, professionName = "Lederverarbeitung", skillLevel = 300, maxSkillLevel = 75 } end,
        GetChildProfessionInfos = function() return { { skillLevel = 0, maxSkillLevel = 100 }, { skillLevel = 88, maxSkillLevel = 100 },
          { skillLevel = 300, maxSkillLevel = 75 } } end,
      }
    end })
    world.ns.TradeSkill.ScanOpen()
    local prof = world.ns.TradeSkill.Record(world.ns.Roster.Me()).profs[165]
    T.eq({ prof.rank, prof.max, #prof.recipes }, { 88, 100, 2 })
  end)

  local function Club(env)
    env.QueryGuildRecipes = function() env.recipesAsked = (env.recipesAsked or 0) + 1 end
    env.C_Club = env.C_Club or {}
    env.C_Club.GetGuildClubId = function() return "7" end
    env.C_Club.GetClubMembers = function() return { 1, 2, 3 } end
    env.C_Club.GetMemberInfo = function(_, id)
      return ({
        { guid = "Player-1-01", name = "Ran", profession1ID = 171, profession1Rank = 5, profession1Name = "Alchemie" },
        { guid = "Player-2-02", name = "Bob-Blackrock", profession1ID = 164, profession1Rank = 95, profession1Name = "Schmiedekunst",
          profession2ID = 755, profession2Rank = 0, profession2Name = "Juwelierskunst" },
        { guid = "Player-1-03", name = "Bob" },
      })[id]
    end
  end

  T.it("reads the professions of all members from the game's guild list", function()
    local world = World({ setup = Club })
    local ns = world.ns
    local bob = ns.TradeSkill.Record(ns.Roster.FindByGuid("Player-2-02"))
    T.eq(bob.profs[164].game, true)
    T.eq(bob.profs[164].rank, nil) -- (the list's 95 is no skill of today)
    T.eq(bob.profs[755].game, true)
    T.eq(bob.profs[755].rank, nil)
    -- the own character's come from its skill list, and who has none gets none
    local mine = ns.TradeSkill.Record(ns.Roster.Me()).profs[171]
    T.eq({ mine.src, mine.rank, mine.game }, { "scan", 120, nil })
    -- a roster scan keeps them, though the notes name none; they are nobody's to send
    ns.Roster.Scan()
    T.truthy(bob.profs[164] and bob.profs[755])
    T.eq(ns.Professions.Digest(ns.GuildData())[ns.Names.Key("Bob-Blackrock")], nil)
    local asked = world.env.recipesAsked
    ns.UI.SelectTab("professions")
    for _ = 1, 3 do
      world.Fire("GUILD_TRADESKILL_UPDATE")
      world.RunTimers()
    end
    T.eq(world.env.recipesAsked, asked) -- (within a minute of the login, and no answer asks again)
    T.eq(world.errors, {})
  end)

  T.it("opens and reads the recipe book of an offline member, never as the player's own", function()
    local asked, guildMember, guildWide
    local world = World({ setup = function(env)
      Club(env)
      env.C_GuildInfo = env.C_GuildInfo or {}
      env.C_GuildInfo.QueryGuildMemberRecipes = function(guid, skillLine) asked = guid .. ":" .. skillLine end
      env.C_TradeSkillUI = {
        IsTradeSkillLinked = function() return false end,
        IsTradeSkillGuild = function() return guildWide end,
        IsTradeSkillGuildMember = function() return guildMember end,
        GetAllRecipeIDs = function() return { 5, 6, 7 } end,
        GetRecipeInfo = function() return { learned = true } end,
        GetBaseProfessionInfo = function() return { professionID = 164, professionName = "Schmiedekunst", skillLevel = 300, maxSkillLevel = 300 } end,
        GetChildProfessionInfos = function() return { { skillLevel = 71, maxSkillLevel = 100 } } end,
      }
    end })
    local ns = world.ns
    local m = ns.Roster.FindByGuid("Player-2-02")
    m.online = false
    T.eq(ns.TradeSkill.CanOpenBook(m), true)
    -- a window nobody asked for, or the whole guild's recipes: nobody's book
    guildMember = true
    ns.TradeSkill.ScanOpen()
    guildMember, guildWide = false, true
    ns.TradeSkill.ScanOpen()
    T.eq(ns.TradeSkill.Record(ns.Roster.Me()).profs[164], nil)
    guildMember, guildWide = true, false
    ns.TradeSkill.Record(m).profs[164] = { ts = 50, src = "link", rank = 1, max = 75, recipes = { 5 } }
    T.eq(ns.TradeSkill.OpenBook(m, 164), true)
    T.eq(asked, "Player-2-02:164")
    local shared = 0
    ns.Sync.Share = function() shared = shared + 1 end
    ns.TradeSkill.ScanOpen()
    T.eq(shared, 0)
    local prof = ns.TradeSkill.Record(m).profs[164]
    T.eq({ #prof.recipes, prof.src }, { 3, "link" })
    T.eq(prof.rank, nil) -- (the book of another shows Classic's base skill, not theirs)
    T.eq(prof.max, nil)
    T.eq(ns.TradeSkill.Record(ns.Roster.Me()).profs[164], nil)
    T.eq(world.errors, {})
  end)

  T.it("reads the books of offline members too, the shown profession first", function()
    local asked = {}
    local world = World({ setup = function(env)
      Club(env)
      env.C_GuildInfo = env.C_GuildInfo or {}
      env.C_GuildInfo.QueryGuildMemberRecipes = function(guid, skillLine) asked[#asked + 1] = guid .. ":" .. skillLine end
    end })
    local ns, H = world.ns, world.ns.Harvest
    local function M(key, days) return { key = key, guid = "g" .. key, online = days == nil, daysOffline = days } end
    local now = 1e9
    local guild = { members = {
      a = { profs = { [773] = { ts = 1, src = "note", game = true }, [164] = { ts = 1, src = "note", game = true } } },
      b = { profs = { [773] = { ts = now - 2 * 86400, src = "link", recipes = { 1 } } } },
      c = { profs = { [773] = { ts = 1, src = "note", game = true }, [182] = { ts = 1, src = "note", game = true } } },
      d = { profs = { [773] = { ts = now - 2 * 86400, src = "link", recipes = { 1 } } } },
      e = {},
    } }
    local queue, total = H.BuildGuildQueue({ M("a", 9), M("b", 1), M("c", 3), M("d"), M("e") }, guild, now, function() return false end, nil, 773)
    local order = {}
    for i, entry in ipairs(queue) do order[i] = entry.member.key .. entry.skillLine end
    T.eq(order, { "d773", "c773", "a773", "a164" }) -- (b, offline, was read two days ago)
    T.eq(total, 3)
    ns.Roster.FindByGuid("Player-2-02").online = false
    H.Start(755)
    T.eq(asked, { "Player-2-02:755" })
    H.Stop()
    T.eq(world.errors, {})
  end)

  T.it("shows a book's recipes by expansion, newest first, the older ones folded", function()
    local NAMES = { [1] = "Classic", [2] = "Classic", [900] = "Classic", [500] = "Legion", [800] = "Midnight" }
    local world = World({ setup = function(env)
      env.C_TradeSkillUI = {
        GetAllRecipeIDs = function() return { 1, 2, 500, 800, 900 } end,
        GetRecipeInfo = function() return { learned = true } end,
        GetBaseProfessionInfo = function() return { professionID = 171, professionName = "Alchemie", skillLevel = 300, maxSkillLevel = 300 } end,
        GetProfessionInfoByRecipeID = function(id) return { expansionName = NAMES[id] } end,
        GetChildProfessionInfos = function() return { { expansionName = "Midnight", skillLevel = 5, maxSkillLevel = 100 },
          { expansionName = "Legion", skillLevel = 1, maxSkillLevel = 100 }, { expansionName = "Classic", skillLevel = 300, maxSkillLevel = 300 } } end,
      }
    end })
    local ns = world.ns
    ns.TradeSkill.ScanOpen()
    ns.UI.SelectTab("professions")
    local view = ns.UI.TabView("professions")
    view.skill, view.memberKey = 171, ns.Roster.Me().key
    view:Refresh()
    local function Shown()
      local list = {}
      for i, item in ipairs(view.Recipes.items) do list[i] = item.expansion or item.spellID end
      return list
    end
    T.eq(Shown(), { "Midnight", 800, "Legion", "Classic" })
    view.folded.Classic = false
    view:RenderBook()
    T.eq(#Shown(), 7)
    T.eq(world.errors, {})
    -- without the game's order the middle recipe ID decides, unknown recipes come last
    local groups = ns.Professions.ByExpansion({ { spellID = 7 }, { spellID = 1 }, { spellID = 2 }, { spellID = 900 }, { spellID = 500 } },
      function(id) return NAMES[id] end, {})
    T.eq({ groups[1].name, groups[2].name, groups[3].name }, { "Legion", "Classic", false })
    T.eq(ns.Professions.MAX_RECIPES, 3000)
    T.eq(T.pureNs().Professions.MAX_RECIPES, 1000)
  end)

  T.it("counts a two-hander twice and misses no enchantment Midnight does not have", function()
    local G = World().ns.Gear
    local function rec(items) return { items = items } end
    T.eq(G.Average(rec({ [1] = { id = 1, l = 200 }, [16] = { id = 2, l = 290 } })), 2600)
    T.eq(G.Average(rec({ [16] = { id = 2, l = 290 }, [17] = { id = 3, l = 200 } })), 2450)
    local set = G.Unenchanted(rec({ [15] = { id = 1, l = 1 }, [10] = { id = 2, l = 1 }, [3] = { id = 3, l = 1 } }), function() end)
    T.eq(set, { [3] = true })
    T.eq(T.pureNs().Gear.Average(rec({ [1] = { id = 1, l = 200 }, [16] = { id = 2, l = 290 } })), 2450)
  end)

  T.it("knows that a bow takes both hands and a wand does not", function()
    local function Read(ns, equipLoc, subclass)
      return ns.Stats.ReadGear(function(slot) return slot == 16 and "weapon" or nil end,
        function() return "x", "x", 4, 300, 1, "", "", 1, equipLoc, 1, 1, 2, subclass end)
    end
    local retail, forever = World().ns, T.pureNs()
    T.eq(Read(retail, "INVTYPE_RANGED", 2)[9900117], 7)
    T.eq(Read(retail, "INVTYPE_RANGEDRIGHT", 3)[9900117], 7)
    T.eq(Read(retail, "INVTYPE_RANGEDRIGHT", 19)[9900117], nil)
    T.eq(Read(retail, "INVTYPE_2HWEAPON", 6)[9900117], 7)
    T.eq(Read(forever, "INVTYPE_RANGED", 2)[9900117], nil)
  end)

  T.it("lets the game's list decide which professions a member has", function()
    local P = World().ns.Professions
    local member = { profs = { [164] = { ts = 50, src = "relay", rank = 90, max = 100, recipes = { 1 } }, [333] = { ts = 50, src = "relay" },
      [185] = { ts = 50, src = "relay" } } }
    T.eq(P.ApplyGame(member, { [164] = true, [773] = true }), true)
    T.eq(member.profs[164].recipes, { 1 }) -- what a Guildy user shared stays
    T.eq(member.profs[333], nil)
    T.eq(member.profs[773].game, true)
    T.truthy(member.profs[185])
    T.eq(P.ApplyGame(member, { [164] = true, [773] = true }), false)
    member.profs[773].rank = 800 -- (kept by the first beta)
    T.eq(P.ApplyGame(member, { [164] = true, [773] = true }), true)
    T.eq(member.profs[773].rank, nil)
    T.eq(P.Merge(member, 333, { ts = 60, src = "relay" }), false)
    T.eq(P.Merge(member, 773, { ts = 60, src = "relay", rank = 12 }), true)
  end)

  T.it("makes up names with a realm and data for its pictures, and leaves the guild alone", function()
    local world = World({ setup = Club })
    local ns, env = world.ns, world.env
    local before = ns.GuildData()
    local member = before.members[ns.Names.Key("Bob-Blackrock")]
    world.calls.texts = {}
    env.SlashCmdList.GUILDY("shots anon")
    T.truthy(ns.Anon.on and ns.GuildData() ~= before, "the pictures have a guild of their own")
    for i = 1, 400 do
      local name = ns.Anon.Name("Test" .. i .. "-Eredar")
      T.truthy(not name:find(" ", 1, true) and name:find("^[^%-]+%-[^%-]+$"), name)
    end
    for _, key in ipairs({ "chat", "members", "overview", "fame", "professions", "info", "ranks" }) do ns.UI.SelectTab(key) end
    for _, text in ipairs(world.calls.texts) do
      text = text:gsub("|H[^|]*|h", "")
      T.truthy(not text:find("Blackrock", 1, true) and not text:find("AzjolNerub", 1, true), text)
    end
    env.SlashCmdList.GUILDY("shots anon")
    T.eq(ns.GuildData() == before, true)
    T.eq(before.members[ns.Names.Key("Bob-Blackrock")] == member, true)
    T.eq(member.stats, nil)
    T.eq(world.errors, {})
  end)

  T.it("takes all its pictures and sends nothing meanwhile", function()
    local shots = 0
    local world = World({ setup = function(env)
      Club(env)
      env.Screenshot = function() shots = shots + 1 end
    end })
    local ns = world.ns
    local sent = 0
    local encode = ns.Protocol.Encode
    ns.Protocol.Encode = function(...) sent = sent + 1 return encode(...) end
    ns.UI.SelectTab("chat")
    ns.UI.TakeShots()
    ns.Sync.ShareStats(ns.Names.Key(ns.PlayerName()))
    T.eq(sent, 0)
    for _ = 1, 5 do world.RunTimers() end
    T.eq(shots, #ns.UI.SHOTS)
    T.eq(ns.sampleGuild, nil)
    T.eq(ns.Anon.on, false)
    T.eq(world.errors, {})
  end)

  T.it("fills its pictures: most members have statistics, activity and an item level", function()
    local ns = World().ns
    local now, members = os.time({ year = 2026, month = 12, day = 31, hour = 18 }), {}
    for i = 1, 200 do
      members[i] = { key = "m" .. i, name = "M" .. i, level = 90, classFile = "MAGE", online = i % 5 == 0, daysOffline = i % 5 == 0 and 0 or i % 20 }
    end
    local guild = ns.Samples.Guild({ members = {} }, members, "m1", now, os.date)
    local levels, scored = 0, 0
    local players = ns.Activity.Players(members, {}, function(m) return guild.members[m.key] end, now, os.date, guild.seenSince)
    for _, player in pairs(players) do if player.score then scored = scored + 1 end end
    for _, record in pairs(guild.members) do
      if record.stats then
        levels = levels + 1
        T.truthy(ns.Stats.Validate({ ts = record.stats.ts, src = record.stats.src, v = record.stats.v, m = record.stats.months }), "a valid record")
      end
    end
    T.truthy(levels > 110 and levels < 170, levels .. " with statistics")
    T.truthy(scored > 60, scored .. " with an activity")
    T.eq(#ns.UI.SHOTS, 20)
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
