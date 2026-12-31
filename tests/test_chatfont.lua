-- The text size of the chat (options, chat): the messages of the chat tab and of the communities
local T = ...

local function World()
  local world = dofile(T.testsDir .. "/wow.lua")(T, { width = 3000, height = 2000 })
  world.Fire("ADDON_LOADED", "Guildy")
  world.Fire("PLAYER_LOGIN")
  world.Fire("GUILD_ROSTER_UPDATE")
  world.RunTimers()
  world.env.CommunitiesFrame:Show()
  return world
end

-- The sizes a message frame is given from now on
local function Watch(messages)
  local sizes = {}
  rawset(messages, "SetFont", function(_, _, size) sizes[#sizes + 1] = size end)
  return sizes
end

T.describe("Chat text size", function()
  T.it("is the game's chat font, one larger, until the player chooses", function()
    local world = World()
    T.eq(world.ns.UI.ChatFontSize(), 13) -- (the stubbed font has 12)
    T.eq(world.ns.Settings().chatFont, nil)
    T.eq(world.errors, {})
  end)

  T.it("changes the open chat while the slider moves", function()
    local world = World()
    local ns = world.ns
    ns.UI.SelectTab("chat")
    local sizes = Watch(ns.UI.TabView("chat").Messages)
    ns.UI.ShowOptions("chat")
    local panel = ns.UI.Options().Panels.chat
    T.eq(panel.FontValue:GetText(), "13")
    local slider = panel.Font
    slider:GetScript("OnValueChanged")(slider, 18.2)
    T.eq(ns.Settings().chatFont, 18)
    T.eq(panel.FontValue:GetText(), "18")
    T.eq(sizes, { 18 })
    slider:GetScript("OnValueChanged")(slider, 99) -- never beyond the slider's ends
    T.eq(ns.Settings().chatFont, ns.UI.CHAT_FONT_MAX)
    slider:GetScript("OnValueChanged")(slider, 1)
    T.eq(ns.Settings().chatFont, ns.UI.CHAT_FONT_MIN)
    slider:GetScript("OnValueChanged")(slider, 13)
    T.eq(ns.Settings().chatFont, nil) -- the size Guildy ships is no setting
    world.RunTimers()
    T.eq(world.errors, {})
  end)

  T.it("goes back with the options' reset", function()
    local world = World()
    local ns = world.ns
    ns.UI.SelectTab("chat")
    ns.UI.SetChatFontSize(20)
    local sizes = Watch(ns.UI.TabView("chat").Messages)
    ns.UI.ShowOptions("chat")
    ns.UI.ShowOptions("general")
    local reset = ns.UI.Options().Panels.general.ResetAll
    reset:GetScript("OnClick")(reset)
    T.eq(ns.Settings().chatFont, nil)
    T.eq(sizes, { 13 })
    T.eq(ns.UI.Options().Panels.chat.FontValue:GetText(), "13")
    T.eq(world.errors, {})
  end)

  T.it("ignores a saved size that is none", function()
    local world = World()
    for _, bad in ipairs({ "big", 400, -3, 0 / 0 }) do
      world.ns.Settings().chatFont = bad
      T.eq(world.ns.UI.ChatFontSize(), 13)
    end
  end)
end)
