-- The tab the window opens on after a login (settings.startTab, Options > General "Opens on"): chat by
-- default, a chosen tab, or where it was left, also in an earlier session ("last", settings.leftTab).
-- Within a session opening it again comes back to where it was left.
local T = ...

local function World(settings)
  local w = dofile(T.testsDir .. "/wow.lua")(T, {
    setup = function(env)
      settings.language = "enUS"
      env.GuildyDB = { settings = settings }
    end })
  w.Fire("ADDON_LOADED", "Guildy")
  w.Fire("PLAYER_LOGIN")
  w.Fire("GUILD_ROSTER_UPDATE")
  w.RunTimers()
  w.env.CommunitiesFrame:Show()
  return w
end

T.describe("Start tab", function()
  T.it("opens on chat when nothing is chosen", function()
    local w = World({})
    T.eq(w.ns.UI.Current(), "chat")
    T.eq(w.ns.Settings().leftTab, nil, "nothing saved without \"last\"")
  end)

  T.it("opens on the chosen tab after a login, and on the last one within the session", function()
    local w = World({ startTab = "members" })
    T.eq(w.ns.UI.Current(), "members")
    w.ns.UI.SelectTab("events")
    w.ns.UI.Hide()
    w.env.CommunitiesFrame:Show()
    T.eq(w.ns.UI.Current(), "events")
    T.eq(w.errors, {})
  end)

  T.it("opens where it was left in the last session with \"last\"", function()
    local w = World({ startTab = "last", leftTab = "fame" })
    T.eq(w.ns.UI.Current(), "fame")
    w.ns.UI.SelectTab("professions")
    T.eq(w.ns.Settings().leftTab, "professions")
    w.ns.UI.SelectTab("communities")
    T.eq(w.ns.Settings().leftTab, "professions", "the communities are a side tab")
  end)

  T.it("falls back to chat for a tab that does not exist", function()
    T.eq(World({ startTab = "nope" }).ns.UI.Current(), "chat")
    T.eq(World({ startTab = "last" }).ns.UI.Current(), "chat")
  end)

  T.it("lists every tab of the bottom row and \"where I left it\" in the options", function()
    local w = World({ startTab = "bank" })
    local items = w.ns.UI.StartTabItems()
    T.eq(#items, #w.ns.UI.GuildTabs() + 1)
    T.eq(items[#items].text, w.ns.L.OPTIONS_START_LAST)
    for _, item in ipairs(items) do
      if item.checked then T.eq(item.text, w.ns.L.TAB_BANK) end
    end
    items[#items].onClick()
    T.eq(w.ns.Settings().startTab, "last")
    items[1].onClick()
    T.eq(w.ns.Settings().startTab, nil, "chat is the default and saves nothing")
  end)
end)
