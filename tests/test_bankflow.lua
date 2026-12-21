-- A visit to the guild banker in the stubbed client (tests/wow.lua): Guildy asks for the logs and the
-- tabs, reads what the game answers, shows it on the Bank tab and shares it with the guild.
local T = ...

local clock = 1000
local atBanker = true -- what the client answers when asked whether the player is at a guild banker
local sent, queried = {}, {}
local LINK = "|cffffffff|Hitem:13446::::::::60:::::|h[Erheblicher Heiltrank]|h|r"
local money = {
  { "deposit", "Makira-Farron", 500000, 0, 0, 2, 3 },
  { "repair", "Au-Tsch", 12345, 0, 0, 0, 5 },
  { "withdraw", "Xii-Lightspark", 100000, 0, 0, 0, 1 },
}
local items = {
  [1] = { { "deposit", "Makira-Farron", LINK, 20, 1, nil, 0, 0, 1, 0 }, { "withdraw", "Au-Tsch", LINK, 5, 1, nil, 0, 0, 0, 2 } },
  [2] = { { "move", "Ran-Fred", LINK, 10, 2, 1, 0, 0, 0, 4 } },
}

local function Setup(env)
  env.GetTime = function() return clock end
  env.C_ChatInfo.SendAddonMessage = function(_, text) sent[#sent + 1] = text end
  env.MAX_GUILDBANK_TABS = 6
  env.GetNumGuildBankTabs = function() return 3 end
  -- tab 3 is not for this rank
  env.GetGuildBankTabInfo = function(tab)
    if tab == 1 then return "Tränke", 134829, true, true, 10, 8 end
    if tab == 2 then return "Kräuter", 134830, true, false, 0, 0 end
    return "Offiziere", 134831, false, false, 0, 0
  end
  env.QueryGuildBankLog = function(tab) queried[#queried + 1] = "log" .. tab end
  env.QueryGuildBankTab = function(tab) queried[#queried + 1] = "tab" .. tab end
  env.QueryGuildBankText = function(tab) queried[#queried + 1] = "text" .. tab end
  env.GetGuildBankMoney = function() return 12340000 end
  env.GetGuildBankWithdrawMoney = function() return 380000 end
  env.GetNumGuildBankMoneyTransactions = function() return #money end
  env.GetGuildBankMoneyTransaction = function(i) return unpack(money[i], 1, 7) end
  env.GetNumGuildBankTransactions = function(tab) return items[tab] and #items[tab] or 0 end
  env.GetGuildBankTransaction = function(tab, i) return unpack(items[tab][i], 1, 10) end
  env.GetGuildBankItemLink = function(tab, slot) if tab == 1 and slot <= 3 then return LINK end end
  env.GetGuildBankItemInfo = function() return 134829, 20, false end
  env.GetGuildBankText = function(tab) return tab == 1 and "Für Raids" or "" end
  env.Enum = { PlayerInteractionType = { GuildBanker = 10, Banker = 8 } }
  env.C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function(kind) return atBanker and kind == 10 end }
end
local world = dofile(T.testsDir .. "/wow.lua")(T, { setup = Setup })
local env, ns, errors = world.env, world.ns, world.errors
local Fire, RunTimers = world.Fire, world.RunTimers

-- Time passes until everything that waited to be sent is out (Guildy sends ten messages, then one a second)
local function SendAll()
  for _ = 1, 200 do
    if ns.Sync.Waiting() == 0 then return end
    clock = clock + 20
    ns.Sync.Pump()
  end
end

local function Messages(kind)
  SendAll()
  local P = ns.Protocol
  local assembler, found = P.NewAssembler(), {}
  for _, part in ipairs(sent) do
    local payload = P.AddPart(assembler, "x", part, 0)
    local envelope = payload and P.Decode(payload)
    if envelope and envelope.t == kind then found[#found + 1] = envelope.d end
  end
  return found
end

T.describe("Guild bank", function()
  Fire("ADDON_LOADED", "Guildy")
  Fire("PLAYER_LOGIN")
  Fire("GUILD_ROSTER_UPDATE")
  RunTimers()

  T.it("shows the tab before anything was read", function()
    env.CommunitiesFrame:Show()
    ns.UI.SelectTab("bank")
    T.eq(ns.UI.Current(), "bank")
    local view = ns.UI.TabView("bank")
    T.eq(#view.List.items, 0)
    T.eq(view.Empty:GetText(), ns.L.BANK_EMPTY)
    T.eq(errors, {})
  end)

  T.it("asks for the money log and every tab the rank may view, and reads the answers", function()
    Fire("GUILDBANKFRAME_OPENED")
    RunTimers()
    T.eq(table.concat(queried, " "), "log7 tab1 log1 text1 tab2 log2 text2")
    local bank = ns.GuildData().bank
    T.eq(bank.money, 12340000)
    T.eq(bank.by, "Ran Fred")
    T.eq(#bank.logs.money, 3)
    T.eq(bank.logs.money[1].w, "Makira Farron") -- oldest first, names as Guildy writes them
    T.eq(bank.logs.money[1].ts, 1700000000 - (2 * 24 + 3) * 3600)
    T.eq(#bank.logs["1"], 2)
    T.eq(bank.logs["1"][1].i, "item:13446::::::::60")
    T.eq(bank.logs["1"][1].nm, "Erheblicher Heiltrank")
    T.eq(bank.logs["2"][1].b, 1)
    T.eq(bank.logs["3"], nil)
    T.eq(bank.tabs[3].name, "Offiziere")
    T.eq(bank.tabs[1].slots, nil) -- contents only once the answers had time to arrive
    clock = clock + 60
    Fire("GUILDBANKBAGSLOTS_CHANGED")
    RunTimers()
    T.eq(ns.Bank.Used(bank.tabs[1]), 3)
    T.eq(bank.tabs[1].slots[2], { i = "item:13446::::::::60", id = 13446, nm = "Erheblicher Heiltrank", n = 20,
      s = bank.tabs[1].at, f = true }) -- first reading of the tab: there since at least now
    T.eq(bank.tabs[1].text, "Für Raids")
    T.eq(ns.Bank.Used(bank.tabs[3]), nil)
    local mine = ns.GameBank.Mine()
    T.eq(mine.gold, 380000)
    T.eq(mine.tabs[1], { view = true, deposit = true, limit = 10, left = 8 })
    T.eq(mine.tabs[3].view, false)
    T.eq(errors, {})
  end)

  T.it("reads the same log again without adding anything", function()
    Fire("GUILDBANKLOG_UPDATE")
    Fire("GUILDBANK_UPDATE_MONEY")
    RunTimers()
    local bank = ns.GuildData().bank
    T.eq(#bank.logs.money, 3)
    T.eq(#bank.logs["1"], 2)
    T.eq(#bank.samples, 1)
  end)

  T.it("lists every movement on the Bank tab and filters them", function()
    local view = ns.UI.TabView("bank")
    view:Refresh()
    T.eq(#view.List.items, 6)
    T.eq(#view.Tabs.items, 3)
    T.eq(view.Empty:IsShown(), false)
    local first = view.List.rows[1]
    T.truthy(first and first.entry and first.entry.k == "withdraw", "newest first")
    T.truthy(first.After:GetText():find("1,234", 1, true) or first.After:GetText():find("1234", 1, true), first.After:GetText())
    first.Pick:GetScript("OnClick")(first.Pick)
    T.eq(view.filter.who, "xii lightspark")
    T.eq(#view.List.items, 1)
    T.eq(view.Only:IsShown(), true)
    view.Only:GetScript("OnClick")(view.Only)
    T.eq(#view.List.items, 6)
    view.filter.kind = "gold"
    view:Refresh()
    T.eq(#view.List.items, 3)
    view.filter.kind, view.filter.tab = nil, 2
    view:Refresh()
    T.eq(#view.List.items, 1)
    view.filter.tab = nil
    view:Refresh()
    T.eq(errors, {})
  end)

  T.it("copies what the ledger lists as a table", function()
    local view = ns.UI.TabView("bank")
    view.filter.kind = "items"
    view:Refresh()
    view.Export:GetScript("OnClick")(view.Export)
    local box = env.GuildyCopyLines
    T.truthy(box and box:IsShown(), "the copy window opens")
    local text = box.Area.EditBox:GetText()
    local _, lines = text:gsub("\n", "")
    T.eq(lines, #view.List.items, "the headings and one line per listed entry")
    T.truthy(text:find("Erheblicher Heiltrank", 1, true), text)
    T.truthy(text:find("Tränke > ", 1, true) or text:find("Kräuter > ", 1, true), "moves name both tabs")
    -- the days to copy: typed in as the oldest listed day and today
    local range = box.Range
    T.eq(range:IsShown(), true)
    T.eq(range.To:GetText(), os.date("%Y-%m-%d", ns.Now()))
    -- a range that ends before every entry leaves only the headings
    range.From:SetText("1.1.2020")
    range.To:SetText("2.1.2020")
    range.Apply:GetScript("OnClick")(range.Apply)
    T.eq(box.Area.EditBox:GetText():find("\n"), nil)
    T.truthy(box.Title:GetText():find("0", 1, true), box.Title:GetText())
    -- days that are no days: the text stays, the hint says how to type them
    range.From:SetText("gestern")
    range.Apply:GetScript("OnClick")(range.Apply)
    T.eq(box.Hint:GetText(), ns.L.COPY_RANGE_BAD)
    -- up to today again: every listed entry
    range.From:SetText("1.1.2020")
    range.To:SetText(os.date("%d.%m.%Y", ns.Now()))
    range.Apply:GetScript("OnClick")(range.Apply)
    local _, again = box.Area.EditBox:GetText():gsub("\n", "")
    T.eq(again, #view.List.items)
    T.eq(box.Hint:GetText(), ns.L.BANK_EXPORT_HINT)
    box:Hide()
    view.filter.kind = nil
    view:Refresh()
    T.eq(errors, {})
  end)

  T.it("shows a button per tab, what the next one costs and what the player may still take", function()
    env.GetGuildBankTabCost = function() return 2500000 end
    Fire("GUILDBANK_UPDATE_MONEY")
    RunTimers()
    local view = ns.UI.TabView("bank")
    view:Refresh()
    T.eq(ns.GuildData().bank.cost, 2500000)
    T.eq(view.Cost:IsShown(), true)
    T.truthy(view.Cost:GetText():find(ns.L.BANK_TAB_COST:format(4), 1, true), view.Cost:GetText())
    -- "All" and the three tabs; a click filters, the chosen one is the one that cannot be clicked
    T.eq(view.TabButtons[1]:GetText(), ns.L.BANK_TABS_ALL)
    T.eq(view.TabButtons[3]:GetText(), "Kräuter")
    T.eq(#view.TabButtons, 4)
    view.TabButtons[3]:GetScript("OnClick")(view.TabButtons[3])
    T.eq(view.filter.tab, 2)
    T.eq(#view.List.items, 1)
    view.TabButtons[1]:GetScript("OnClick")(view.TabButtons[1])
    T.eq(view.filter.tab, nil)
    T.eq(#view.List.items, 6)
    -- the own limits, one line per tab
    T.eq(view.AccessEmpty:IsShown(), false)
    T.truthy(view.AccessGold:GetText():find("38", 1, true), view.AccessGold:GetText())
    T.truthy(view.AccessRows[1].Value:GetText():find("8", 1, true), view.AccessRows[1].Value:GetText())
    T.truthy(view.AccessRows[2].Value:GetText():find(ns.L.BANK_TAB_VIEW, 1, true), view.AccessRows[2].Value:GetText())
    T.truthy(view.AccessRows[3].Value:GetText():find(ns.L.BANK_TAB_HIDDEN, 1, true), view.AccessRows[3].Value:GetText())
    T.eq(errors, {})
  end)

  T.it("marks large movements in the chart and looks back the chosen days", function()
    local view = ns.UI.TabView("bank")
    local function Marks()
      local shown = 0
      for _, mark in ipairs(view.Chart.Marks) do
        if mark:IsShown() then shown = shown + 1 end
      end
      return shown
    end
    view.Chart.Plot:SetSize(800, 120)
    view:Refresh()
    T.eq(Marks(), 0) -- 50 of 1 234 gold is no quarter of the bank
    ns.UI.SetBankSetting("share", 0.01)
    view:Refresh()
    T.eq(Marks(), 1)
    ns.UI.SetBankSetting("share", 0.005) -- the repair in between never counts
    view:Refresh()
    T.eq(Marks(), 2)
    -- the chart's own option switches them off
    T.eq(view.board:Toggle("chart", "marks"), true)
    T.eq(view.Chart.opts, { marks = false })
    T.eq(Marks(), 0)
    T.eq(view.board:Toggle("chart", "marks"), true)
    T.eq(Marks(), 2)
    ns.UI.SetBankSetting("share", nil)
    ns.UI.SetBankSetting("layout", nil)
    T.eq(ns.Settings().bank, nil) -- nothing differs from what Guildy ships: nothing is stored
    -- the days: chosen in the toolbar, for every box
    T.eq(view.Period.buttons[1].value, 7)
    view.Period.buttons[1]:GetScript("OnClick")(view.Period.buttons[1])
    T.eq(ns.UI.BankSetting("days"), 7)
    T.eq(ns.UI.BankDays(), 7)
    T.eq(view.SumsLabel:GetText(), ns.L.BANK_WEEK:format(7))
    view.Period.buttons[2]:GetScript("OnClick")(view.Period.buttons[2])
    T.eq(ns.UI.BankSetting("days"), nil)
    T.eq(errors, {})
  end)

  T.it("adds boxes at the free places, with a preview, and removes, moves and sizes them", function()
    local view = ns.UI.TabView("bank")
    local board = view.board
    local function Has(key) return board.placed[key] ~= nil end
    local function Row(key)
      for _, row in ipairs(board:PickRows()) do
        if row.key == key then return row end
      end
    end
    view.pick, view.pickName = nil, nil -- (an earlier click on a name in the ledger picked someone)
    -- the ledger preset to start with
    T.eq(Has("ledger") and Has("chart") and Has("total") and Has("tabs") and Has("access"), true)
    T.eq(Has("balance"), false)
    T.eq(view.More.balance:IsShown(), false)
    T.eq(#board:Slots(), 0)
    board.Edit:GetScript("OnClick")(board.Edit)
    T.eq(board.editing, true)
    T.eq(board.Edit:GetText(), ns.L.BOARD_DONE)
    T.eq(board.Presets:IsShown(), true)
    T.eq(board.defs.ledger.Cover:IsShown(), true)
    -- the tab is full: no free place among the boxes. The bar at the bottom adds below everything,
    -- where anything fits
    T.eq(#board:Slots(), 0)
    T.eq(board.AddBar:IsShown(), true)
    T.eq(board.AddBar.gap.tail, true)
    board.AddBar:GetScript("OnClick")(board.AddBar)
    T.eq(#board:PickRows(), 7)
    -- the box under the mouse shows where it will stand, filled, and goes when the mouse leaves
    local row = Row("balance")
    row:GetScript("OnEnter")(row)
    T.eq(Has("balance"), true)
    T.eq(view.More.balance:IsShown(), true)
    T.eq(#view.More.balance.List.items, 4)
    T.eq(ns.Settings().bank, nil)
    row:GetScript("OnLeave")(row)
    T.eq(Has("balance"), false)
    -- a click puts it there
    row:GetScript("OnClick")(row)
    T.eq(board.placed.balance, { k = "balance", x = 0, y = 12, w = 8, h = 6 })
    T.eq(#board:PickRows(), 0)
    -- a box removed leaves a free place among the others; only what fits it stands first
    board.defs.access.Cover.Remove:GetScript("OnClick")(board.defs.access.Cover.Remove)
    T.eq(Has("access"), false)
    T.eq(view.Access:IsShown(), false)
    local slots = board:Slots()
    T.eq(#slots, 2) -- that place and the room beside the member table
    T.eq(slots[1].gap, { x = 0, y = 8, w = 3, h = 4 })
    T.eq(board:Offers(slots[1].gap), { { key = "access", fits = true }, { key = "largest", fits = true },
      { key = "givers", fits = true }, { key = "tiles", fits = false }, { key = "detail", fits = false },
      { key = "contents", fits = false }, { key = "where", fits = false } })
    slots[1]:GetScript("OnClick")(slots[1])
    row = Row("givers")
    row:GetScript("OnEnter")(row)
    row:GetScript("OnClick")(row)
    T.eq(board.placed.givers, { k = "givers", x = 0, y = 8, w = 3, h = 4 })
    T.eq(#view.More.givers.List.items, 1) -- Makira paid in
    -- a box too large for a place goes under everything instead
    slots = board:Slots()
    slots[1]:GetScript("OnClick")(slots[1])
    row = Row("tiles")
    T.truthy(row.About:GetText():find("8 x 2", 1, true), row.About:GetText())
    row:GetScript("OnClick")(row)
    T.eq(board.placed.tiles, { k = "tiles", x = 0, y = 18, w = 12, h = 2 })
    -- drag a corner: one cell wider (what stands there makes room)
    local x, y, down = 100, 100, true
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function() return down end
    board:Start("size", "givers")
    x = 100 + board.cw
    board:Track()
    T.eq(board.Ghost:IsShown(), true)
    down = false
    board:Track()
    T.eq(board.placed.givers.w, 4)
    T.eq(board.Ghost:IsShown(), false)
    -- and back: everything stands as before
    down, x, y = true, 100, 100
    board:Start("size", "givers")
    x = 100 - board.cw
    board:Track()
    down = false
    board:Track()
    T.eq(board.placed.givers, { k = "givers", x = 0, y = 8, w = 3, h = 4 })
    -- drag the row of figures from the bottom to the very top: everything else makes room
    T.eq(board.placed.tiles.y, 18)
    T.eq(board.placed.total.y, 0)
    down, x, y = true, 100, 100
    T.eq(board:Dragging(), nil)
    board:Start("move", "tiles")
    y = 100 + 30 * board.ch
    board:Track()
    T.eq(board.Ghost:IsShown(), true)
    -- while it is still held, the tab already shows what letting go will do, and nothing is stored yet
    local would = {}
    for _, item in ipairs(board:Dragging()) do would[item.k] = item.y end
    T.eq({ would.tiles, would.total, would.ledger, would.balance }, { 0, 2, 6, 14 })
    T.eq(board.placed.tiles.y, 18)
    down = false
    board:Track()
    T.eq(board:Dragging(), nil)
    T.eq(board.placed.tiles.y, 0)
    T.eq({ board.placed.total.y, board.placed.chart.y, board.placed.tabs.y, board.placed.ledger.y }, { 2, 2, 6, 6 })
    T.eq(board.placed.balance.y, 14)
    T.eq(board:Rows(), 20)
    -- taken away again: they all move back up
    board:Remove("tiles")
    T.eq({ board.placed.total.y, board.placed.ledger.y, board.placed.balance.y }, { 0, 4, 12 })
    -- never smaller than it works at
    down, x, y = true, 100, 100
    board:Start("size", "givers")
    x, y = 0, 900
    board:Track()
    down = false
    board:Track()
    T.eq({ board.placed.givers.w, board.placed.givers.h }, { 3, 3 })
    env.GetCursorPosition = function() return 100, 100 end
    env.IsMouseButtonDown = function() return false end
    T.eq(errors, {})
  end)

  T.it("makes boxes narrower by switching columns off", function()
    local view = ns.UI.TabView("bank")
    local board = view.board
    board:Preset(nil)
    -- while customizing, the heading of every column that can go carries a handle with an x
    local was = board.editing
    board:SetEditing(true)
    local cover = board.defs.ledger.Cover
    T.eq(cover.Name:GetText(), ns.L.BANK_LEDGER)
    local parts = board:Parts("ledger")
    T.eq(#parts, 3)
    T.eq(parts[2].Remove:IsShown(), true)
    T.eq(cover.Add:IsShown(), false) -- nothing is switched off: nothing to add
    T.eq(cover.Gear:IsShown(), false) -- and the ledger has no options that are no column
    T.eq(#board:OptionItems("ledger"), 1)
    T.eq(#board:AddItems("ledger"), 1)
    T.eq(view.Head.Tab:IsShown(), true)
    parts[2].Remove:GetScript("OnClick")(parts[2].Remove)
    T.eq(board.placed.ledger.o, { tab = false })
    T.eq(view.Head.Tab:IsShown(), false)
    T.eq(view.List.rows[1].Tab:IsShown(), false)
    T.eq(view.List.rows[1].After:IsShown(), true)
    T.eq(#board:Parts("ledger"), 2)
    -- the + of the box brings it back
    T.eq(cover.Add:IsShown(), true)
    local hidden = board:AddItems("ledger")
    T.eq({ #hidden, hidden[1].isTitle, hidden[2].text }, { 2, true, ns.L.BANK_COL_TAB })
    hidden[2].onClick()
    T.eq(board.placed.ledger.o, nil)
    T.eq(#board:Parts("ledger"), 3)
    T.eq(cover.Add:IsShown(), false)
    -- what is no part stays under "Options": how the chart draws
    local chart = board.defs.chart.Cover
    T.eq(chart.Gear:IsShown(), true)
    T.eq(chart.Add:IsShown(), false)
    T.eq(#board:OptionItems("chart"), 3)
    T.eq(#board:Parts("chart"), 0)
    -- the total has neither parts nor options: its strip has the x alone
    T.eq({ board.defs.total.Cover.Gear:IsShown(), board.defs.total.Cover.Add:IsShown() }, { false, false })
    board:SetEditing(false)
    T.eq(#board:Parts("ledger"), 0)
    board:SetEditing(was)
    board:Toggle("ledger", "tab")
    -- without two columns it stands on six cells instead of eight
    board:Toggle("ledger", "after")
    local layout = ns.Settings().bank.layout
    for _, item in ipairs(layout) do
      if item.k == "ledger" then item.w = 6 end
    end
    board:Apply()
    T.eq(board.placed.ledger.w, 6)
    -- switching one on again makes it a cell wider, as there is room
    T.eq(board:Toggle("ledger", "after"), true)
    T.eq(board.placed.ledger.w, 7)
    T.eq(board.placed.ledger.o, { tab = false })
    -- the member table and the figures likewise
    board:Preset(ns.UI.BANK_PRESETS.overview)
    board:Toggle("tiles", "repairs")
    T.eq(view.More.tiles.Tiles.repairs:IsShown(), false)
    T.eq(view.More.tiles.Tiles.gold:IsShown(), true)
    board:Preset(ns.UI.BANK_PRESETS.members)
    T.eq(view.More.balance.Heads.rankIndex:IsShown(), true)
    board:Toggle("balance", "rank")
    T.eq(view.More.balance.Heads.rankIndex:IsShown(), false)
    T.eq(view.More.balance.List.rows[1].Cells.rankIndex:IsShown(), false)
    T.eq(errors, {})
  end)

  T.it("shows the members, their movements and the figures from the presets", function()
    local view = ns.UI.TabView("bank")
    local board = view.board
    local function Has(key) return board.placed[key] ~= nil end
    view.pick, view.pickName = nil, nil
    board:Preset(ns.UI.BANK_PRESETS.members)
    T.eq(Has("balance") and Has("detail") and Has("largest"), true)
    T.eq(Has("ledger"), false)
    T.eq(#view.More.balance.List.items, 4)
    T.eq(view.More.detail.Hint:IsShown(), true)
    -- a click on a member shows their movements beside
    local row = view.More.balance.List.rows[1]
    row.Click:GetScript("OnClick")(row.Click)
    T.eq(view.pick, row.member.key)
    T.eq(view.More.detail.Hint:IsShown(), false)
    T.truthy(#view.More.detail.List.items >= 1, "the member's movements")
    -- a click on a heading sorts
    local heads = view.More.balance.Heads
    heads.name:GetScript("OnClick")(heads.name)
    T.eq(view.More.balance.sort, "name")
    T.eq(view.More.balance.List.items[1].name, "Au Tsch")
    T.eq(#view.More.largest.List.items, 3)
    -- the overview, with the figures in a row
    board:Preset(ns.UI.BANK_PRESETS.overview)
    T.eq(Has("tiles") and Has("givers") and Has("ledger"), true)
    local gold = view.More.tiles.Tiles.gold.Value:GetText()
    T.truthy(gold:find("1,234", 1, true) or gold:find("1234", 1, true), gold)
    -- everything removed: free places while customizing, a hint afterwards
    for _, key in ipairs({ "tiles", "chart", "givers", "ledger", "tabs" }) do board:Remove(key) end
    T.eq(ns.Settings().bank.layout, {})
    T.eq(board.Empty:IsShown(), false)
    T.eq(#board:Slots(), 1) -- the whole page is one free place
    board.Edit:GetScript("OnClick")(board.Edit)
    T.eq(board.editing, false)
    T.eq(board.Empty:IsShown(), true)
    T.eq(#board:Slots(), 0)
    T.eq(board.AddBar:IsShown(), false)
    -- back to the ledger: nothing is stored for what Guildy ships
    board:Preset(nil)
    T.eq(ns.Settings().bank, nil)
    T.eq(board.defs.ledger.Cover:IsShown(), false)
    T.eq(#view.List.items, 6)
    T.eq(errors, {})
  end)

  T.it("lists what lies in the tabs, as a list or as the grid, and shows where the picked item lies", function()
    local view = ns.UI.TabView("bank")
    local board = view.board
    view.pickItem, view.pickTab = nil, nil
    board:Preset(nil)
    -- the second page, with a board of its own: the ledger's layout stays as it is
    T.eq(view.Pages.buttons[2]:GetText(), ns.L.BANK_CONTENTS)
    view.Pages.buttons[2]:GetScript("OnClick")(view.Pages.buttons[2])
    T.eq(ns.UI.BankPage(), "contents")
    T.eq(ns.Settings().bank.page, "contents")
    T.truthy(board.placed.contents and board.placed.where and not board.placed.ledger, "the contents page")
    local contents, where = view.More.contents, view.More.where
    -- every item once: three stacks of 20 healing potions in the first tab
    T.eq(#contents.List.items, 1)
    local e = contents.List.items[1]
    T.eq({ e.n, e.stacks, e.tabs, e.flow }, { 60, 3, { 1 }, 15 }) -- 20 put in, 5 taken out
    T.eq(contents.List:IsShown(), true)
    T.eq(contents.Grid:IsShown(), false)
    T.eq(where.Hint:IsShown(), true)
    -- a click on the row shows where it lies
    local row = contents.List.rows[1]
    row.Click:GetScript("OnClick")(row.Click)
    T.eq(view.pickItem, "id:13446")
    T.eq(where.Hint:IsShown(), false)
    T.eq(where.Rows[1]:IsShown(), true)
    T.eq(where.Grid:IsShown(), true)
    T.eq(where.Grid.Buttons[2].Edge:IsShown(), true)
    T.eq(where.Grid.Buttons[4].item, nil)
    -- since when it lies there: in the slot's tooltip, and the oldest stack in the sum
    T.truthy(where.Sum:GetText():find(ns.L.BANK_OLDEST_LEAST:match("^[^%%]*"), 1, true), where.Sum:GetText())
    world.calls.texts = {}
    local slot = where.Grid.Buttons[2]
    slot:GetScript("OnEnter")(slot)
    local said = table.concat(world.calls.texts, " | ")
    world.calls.texts = nil
    T.truthy(said:find(ns.L.BANK_SINCE_LEAST:match("^[^%%]*"), 1, true), said)
    -- the search
    contents.Search:SetText("heil")
    contents.Search:GetScript("OnTextChanged")(contents.Search)
    T.eq(#contents.List.items, 1)
    contents.Search:SetText("Kraut")
    contents.Search:GetScript("OnTextChanged")(contents.Search)
    T.eq(#contents.List.items, 0)
    T.eq(contents.Empty:GetText(), ns.L.BANK_CONTENTS_NONE)
    contents.Search:SetText("")
    contents.Search:GetScript("OnTextChanged")(contents.Search)
    -- the grid shows the first tab that was read; the choice is kept
    local grid = contents.Mode.buttons[2]
    grid:GetScript("OnClick")(grid)
    T.eq(ns.Settings().bank.contents, "grid")
    T.eq(contents.Grid:IsShown(), true)
    T.eq(contents.shownTab, 1)
    T.eq(contents.Grid.Buttons[1].item.id, 13446)
    T.eq(contents.Grid.Buttons[1].Count:GetText(), "20")
    -- a tab that was never opened says so
    contents.tab = 3
    view:Refresh()
    T.eq(contents.Grid:IsShown(), false)
    T.eq(contents.Empty:GetText(), ns.L.BANK_CONTENTS_UNREAD)
    contents.tab = nil
    local list = contents.Mode.buttons[1]
    list:GetScript("OnClick")(list)
    -- the gold above the contents; the auction house value only with a price addon and the option on
    local tiles = view.More.tiles
    T.eq({ tiles.Tiles.gold:IsShown(), tiles.Tiles.slots:IsShown(), tiles.Tiles.paid:IsShown() }, { true, true, false })
    T.eq(tiles.Tiles.worth:IsShown(), false)
    T.eq(contents.Heads.value:IsShown(), false)
    env.Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
      T.eq(caller, "Guildy")
      return id == 13446 and 250 or nil
    end } } }
    T.eq(ns.Prices.Available(), { "auctionator" })
    view:Refresh()
    T.eq(tiles.Tiles.worth:IsShown(), false) -- installed is not chosen
    ns.UI.SetBankSetting("prices", "auctionator")
    view:Refresh()
    T.eq({ tiles.Tiles.worth:IsShown(), tiles.Tiles.total:IsShown() }, { true, true })
    T.truthy(tiles.Tiles.worth.Value:GetText():find("1", 1, true), tiles.Tiles.worth.Value:GetText()) -- 60 x 250 = 1 g 50 s
    T.eq(contents.Heads.value:IsShown(), true)
    T.eq(contents.List.items[1].value, 15000)
    T.truthy(where.Sum:GetText():find(ns.L.BANK_COL_VALUE, 1, true), where.Sum:GetText())
    -- the addon gone: nothing of it shows, the choice is kept for when it is back
    env.Auctionator = nil
    view:Refresh()
    T.eq({ tiles.Tiles.worth:IsShown(), contents.Heads.value:IsShown() }, { false, false })
    ns.UI.SetBankSetting("prices", nil)
    -- back on the ledger page: its boxes as they were
    view.Pages.buttons[1]:GetScript("OnClick")(view.Pages.buttons[1])
    T.truthy(board.placed.ledger and board.placed.tabs and not board.placed.contents, "the ledger page")
    T.eq(ns.Settings().bank, nil) -- nothing differs from what Guildy ships
    -- a click on a tab in the tabs box shows it on the contents page, as the grid
    local tabRow = view.Tabs.rows[1]
    tabRow.Click:GetScript("OnClick")(tabRow.Click)
    T.eq(ns.UI.BankPage(), "contents")
    T.eq({ contents.tab, contents.grid }, { 1, true })
    -- a click on an item in the ledger picks it there and shows where it lies
    view.Pages.buttons[1]:GetScript("OnClick")(view.Pages.buttons[1])
    view.pickItem = nil
    for _, ledgerRow in ipairs(view.List.rows) do
      if ledgerRow.entry and ledgerRow.entry.id and ledgerRow:IsShown() then
        ledgerRow.Hover:GetScript("OnMouseUp")(ledgerRow.Hover)
        break
      end
    end
    T.eq(ns.UI.BankPage(), "contents")
    T.eq(view.pickItem, "id:13446")
    T.eq(contents.tab, nil)
    T.eq(where.Grid:IsShown(), true)
    contents.Mode.buttons[1]:GetScript("OnClick")(contents.Mode.buttons[1])
    view.Pages.buttons[1]:GetScript("OnClick")(view.Pages.buttons[1])
    T.eq(ns.Settings().bank, nil)
    T.eq(errors, {})
  end)

  T.it("shares the reading, and a guild member's Guildy takes it in", function()
    Fire("GUILDBANKFRAME_CLOSED")
    RunTimers()
    local messages = Messages("BANK")
    T.truthy(#messages >= 1, "a BANK message was sent")
    local data = messages[#messages]
    T.eq(data.money, 12340000)
    T.eq(#data.logs.money, 3)
    -- the receiving side: the same message arrives at someone who knows nothing yet
    local P = ns.Protocol
    ns.GuildData().bank = nil
    for _, part in ipairs(P.Chunk("b1", P.Encode("BANK", data, "1.6.0"))) do
      Fire("CHAT_MSG_ADDON", "GUILDY", part, "GUILD", "Makira-Farron")
    end
    local bank = ns.GuildData().bank
    T.eq(bank.money, 12340000)
    T.eq(bank.by, "Ran Fred")
    T.eq(#bank.logs.money, 3)
    T.eq(#bank.logs["1"], 2)
    T.eq(ns.Bank.Used(bank.tabs[1]), 3)
    T.eq(bank.mine, {}) -- what the reader may take is theirs alone
    -- a second time: nothing doubles
    for _, part in ipairs(P.Chunk("b2", P.Encode("BANK", data, "1.6.0"))) do
      Fire("CHAT_MSG_ADDON", "GUILDY", part, "GUILD", "Au-Tsch")
    end
    T.eq(#bank.logs.money, 3)
    T.eq(errors, {})
  end)

  T.it("tells the guild what it knows after login and offers it to who knows less", function()
    local summaries = Messages("SUM")
    T.truthy(#summaries >= 1, "a summary was sent")
    SendAll()
    clock = clock + 60
    sent = {}
    ns.Sync.SendSummary()
    T.eq(Messages("SUM")[1].b.n, 6)
    SendAll()
    clock = clock + 60
    sent = {}
    local P = ns.Protocol
    for _, part in ipairs(P.Chunk("s1", P.Encode("SUM", { d = {}, b = { at = 5, ts = 5, n = 0 } }, "1.6.0"))) do
      Fire("CHAT_MSG_ADDON", "GUILDY", part, "GUILD", "Au-Tsch")
    end
    RunTimers()
    T.eq(#Messages("BANK"), 1)
    -- 1.6.0 said nothing of the bank while it knew nothing: it gets the offer all the same; an older
    -- Guildy, which has no Bank tab, gets none
    SendAll()
    clock = clock + 60
    sent = {}
    for _, part in ipairs(P.Chunk("s3", P.Encode("SUM", { d = {} }, "1.6.0"))) do
      Fire("CHAT_MSG_ADDON", "GUILDY", part, "GUILD", "Au-Tsch")
    end
    RunTimers()
    T.eq(#Messages("BANK"), 1)
    SendAll()
    clock = clock + 60
    sent = {}
    for _, part in ipairs(P.Chunk("s4", P.Encode("SUM", { d = {} }, "1.5.0"))) do
      Fire("CHAT_MSG_ADDON", "GUILDY", part, "GUILD", "Au-Tsch")
    end
    RunTimers()
    T.eq(#Messages("BANK"), 0)
    -- and who knows nothing says so from now on
    local known = ns.GuildData().bank
    ns.GuildData().bank = nil
    SendAll()
    clock = clock + 60
    sent = {}
    ns.Sync.SendSummary()
    T.eq(Messages("SUM")[1].b, { at = 0, ts = 0, n = 0 })
    ns.GuildData().bank = known
    -- someone who knows as much gets no offer
    SendAll()
    clock = clock + 60
    sent = {}
    local digest = ns.Bank.Digest(ns.GuildData().bank)
    for _, part in ipairs(P.Chunk("s2", P.Encode("SUM", { d = {}, b = digest }, "1.6.0"))) do
      Fire("CHAT_MSG_ADDON", "GUILDY", part, "GUILD", "Au-Tsch")
    end
    RunTimers()
    T.eq(#Messages("BANK"), 0)
    T.eq(errors, {})
  end)

  -- In a big guild with many Guildy users a summary comes in slices, from everyone who logs in: what this
  -- client knows is worked out once for all of them, not per slice (reported as "resource-intensive",
  -- 2026-11-29), and anew once it changed or a few seconds went by
  T.it("works out what it knows once for the summary slices that come in together", function()
    SendAll()
    clock = clock + 60
    sent = {}
    local P = ns.Protocol
    local counted = {}
    local wrapped = { { ns.Professions, "Digest" }, { ns.Gear, "Digest" }, { ns.Stats, "Digest" },
      { ns.Talents, "Digest" }, { ns.Cooldowns, "Digest" }, { ns.Family, "Digest" } }
    local originals = {}
    for i, w in ipairs(wrapped) do
      originals[i] = w[1][w[2]]
      counted[i] = 0
      w[1][w[2]] = function(...)
        counted[i] = counted[i] + 1
        return originals[i](...)
      end
    end
    local n = 0
    local function Summary(sender, r)
      n = n + 1
      local data = { d = {}, s = {}, g = {}, k = {}, c = {}, f = {}, r = r }
      for _, part in ipairs(P.Chunk("c" .. n, P.Encode("SUM", data, "1.22.0"))) do
        Fire("CHAT_MSG_ADDON", "GUILDY", part, "GUILD", sender)
      end
    end
    Summary("Au-Tsch", { 0, 2 })
    Summary("Au-Tsch", { 1, 2 })
    Summary("Xii-Lightspark", nil)
    T.eq(counted, { 1, 1, 1, 1, 1, 1 })
    -- new gear: only the gear is worked out anew
    ns.Fire("GEAR", "makira")
    Summary("Makira-Farron", nil)
    T.eq(counted, { 1, 2, 1, 1, 1, 1 })
    -- some seconds later: all of it
    clock = clock + 10
    Summary("Au-Tsch", nil)
    T.eq(counted, { 2, 3, 2, 2, 2, 2 })
    for i, w in ipairs(wrapped) do w[1][w[2]] = originals[i] end
    RunTimers()
    SendAll()
    T.eq(errors, {})
  end)

  T.it("stays under the game's limit for addon messages and sends again what the game refuses", function()
    SendAll()
    clock = clock + 60
    sent = {}
    local refuse = false
    local raw = env.C_ChatInfo.SendAddonMessage
    env.C_ChatInfo.SendAddonMessage = function(prefix, text)
      if refuse then return 3 end -- Enum.SendAddonMessageResult.AddonMessageThrottle
      sent[#sent + 1] = text
      return 0
    end
    -- twelve greetings at once: nine go out, the others wait for their second each
    for _ = 1, 12 do ns.Sync.SendHello() end
    T.eq(#sent, 9)
    T.eq(ns.Sync.Waiting(), 3)
    clock = clock + 1.2
    ns.Sync.Pump()
    T.eq(#sent, 10)
    -- the game refuses one: it stays in line and goes out later, nothing is lost
    clock = clock + 5
    refuse = true
    ns.Sync.Pump()
    T.eq(#sent, 10)
    T.eq(ns.Sync.Waiting(), 2)
    refuse = false
    clock = clock + 1 -- (after a refusal Guildy counts from nothing again)
    ns.Sync.Pump()
    T.eq(#sent, 10)
    clock = clock + 3
    ns.Sync.Pump()
    T.eq(#sent, 12)
    T.eq(ns.Sync.Waiting(), 0)
    -- the bank goes ahead of what waits, behind a message that is already on its way
    clock = clock + 60
    sent = {}
    for _ = 1, 9 do ns.Sync.SendHello() end
    ns.Sync.SendSummary()
    ns.Sync.SendSummary()
    ns.Sync.ShareBank(nil)
    T.eq(ns.Sync.Waiting(), 3)
    local before = #sent
    clock = clock + 3
    ns.Sync.Pump()
    local P, bankFirst = ns.Protocol, false
    local assembler = P.NewAssembler()
    for index = before + 1, #sent do
      local payload = P.AddPart(assembler, "x", sent[index], 0)
      local envelope = payload and P.Decode(payload)
      if envelope then
        bankFirst = envelope.t == "BANK"
        break
      end
    end
    T.eq(bankFirst, true)
    env.C_ChatInfo.SendAddonMessage = raw
    SendAll()
    -- the summary of a guild of 1500 members is too long for one message (its receivers take 64 parts):
    -- it goes out in slices that each fit and together name everyone
    local guild = ns.GuildData()
    local saved = guild.members
    guild.members = {}
    math.randomseed(7)
    for i = 1, 1500 do
      local name = ""
      for _ = 1, 8 do name = name .. string.char(97 + math.random(0, 25)) end
      local record = ns.Store.Member(guild, name .. i .. "-Realm")
      record.profs[171] = { ts = 1760000000 + math.random(0, 9000000), src = "self", rank = 1, max = 300, recipes = {} }
    end
    local full = ns.Professions.Digest(guild)
    sent = {}
    ns.Sync.SendSummary()
    RunTimers()
    local sums = Messages("SUM")
    T.truthy(#sums >= 2, tostring(#sums))
    local union, slices = {}, {}
    for _, sum in ipairs(sums) do
      local slice = ns.Protocol.ValidSlice(sum.r)
      T.truthy(slice ~= nil, "a slice names itself")
      slices[slice[1] .. "/" .. slice[2]] = true
      T.truthy(type(sum.b) == "table" and type(sum.j) == "table", "bank and join dates ride in every slice")
      for key, ts in pairs(sum.d) do
        T.eq(ns.Protocol.SliceOf(key, slice[2]), slice[1])
        union[key] = ts
      end
    end
    T.eq(union, full)
    for _, part in ipairs(sent) do
      local total = tonumber(part:match("^~%w+:%d+/(%d+):"))
      T.truthy(total and total <= 40, "a slice has at most 40 parts")
    end
    -- a message still too long for its receivers (more than Protocol.MAX_PARTS parts) is not sent at all,
    -- and what comes after it still goes out (such a message held up the line for good)
    guild.members = saved
    local giant = ns.Store.Member(guild, "Makira-Farron")
    local recipes = {}
    for r = 1, 20000 do recipes[r] = math.random(1, 9999999) end
    local before = giant.profs[164]
    giant.profs[164] = { ts = 1760000000, src = "relay", rank = 300, max = 300, recipes = recipes }
    ns.Sync.Share(ns.Names.Key("Makira-Farron"))
    T.eq(ns.Sync.Waiting(), 0)
    giant.profs[164] = before
    ns.Sync.SendHello()
    SendAll()
    T.eq(ns.Sync.Waiting(), 0)
    -- /guildy sync lists in the chat what is sent and received, until it is switched off
    local lines = {}
    local print0 = ns.Print
    ns.Print = function(text) lines[#lines + 1] = text end
    env.SlashCmdList.GUILDY("sync")
    T.eq(ns.Sync.debug, true)
    clock = clock + 60
    for _, part in ipairs(P.Chunk("d1", P.Encode("SUM", { d = {}, b = { at = 0, ts = 0, n = 0 } }, "1.6.1"))) do
      Fire("CHAT_MSG_ADDON", "GUILDY", part, "GUILD", "Au-Tsch")
    end
    RunTimers()
    SendAll()
    local all = table.concat(lines, " | ")
    for _, expect in ipairs({ "summary from Au Tsch", "offering it in", "queued BANK", "sent BANK" }) do
      T.truthy(all:find(expect, 1, true), expect .. " missing in: " .. all)
    end
    env.SlashCmdList.GUILDY("sync")
    T.eq(ns.Sync.debug, false)
    ns.Print = print0
    T.eq(errors, {})
  end)

  -- receivers drop what they have of a message EXPIRE seconds after its last part (Protocol.AddPart): when
  -- the game refuses parts for longer than that, the rest alone never makes a message (eggntoast, 2026-12-03)
  T.it("starts a message again from its first part when the game refused its parts for longer than receivers wait", function()
    SendAll()
    clock = clock + 60
    local guild = ns.GuildData()
    local saved = guild.members
    guild.members = {}
    math.randomseed(11)
    for i = 1, 600 do
      local record = ns.Store.Member(guild, "Pause" .. i .. "-Realm")
      record.profs[171] = { ts = 1760000000 + math.random(0, 9000000), src = "self", rank = 1, max = 300, recipes = {} }
    end
    local P = ns.Protocol
    local raw = env.C_ChatInfo.SendAddonMessage
    local out, refuse = {}, false
    env.C_ChatInfo.SendAddonMessage = function(_, text)
      if refuse then return 8 end -- Enum.SendAddonMessageResult.ChannelThrottle
      out[#out + 1] = { text = text, at = clock }
      return 0
    end
    -- the receiver sees the parts at the time they went out
    local function Received()
      local assembler, found = P.NewAssembler(), 0
      for _, part in ipairs(out) do
        local payload = P.AddPart(assembler, "Makira-Farron", part.text, part.at)
        local envelope = payload and P.Decode(payload)
        if envelope and envelope.t == "SUM" then found = found + 1 end
      end
      return found
    end
    ns.Sync.SendSummary()
    RunTimers()
    local total = tonumber(out[1] and out[1].text:match("^~%w+:%d+/(%d+):"))
    T.truthy(total and total > 9, "the summary takes more parts than go out at once: " .. tostring(total))
    T.eq(#out, 9)
    -- the game refuses everything for 70 seconds, then lets it through again
    refuse = true
    for _ = 1, 70 do
      clock = clock + 1
      ns.Sync.Pump()
    end
    refuse = false
    for _ = 1, 200 do
      if ns.Sync.Waiting() == 0 then break end
      clock = clock + 1
      ns.Sync.Pump()
    end
    T.eq(ns.Sync.Waiting(), 0)
    T.truthy(Received() >= 1, "the receiver puts the summary together")
    T.eq(#out, 9 + total) -- once the nine before the pause, then all of it under a new id
    -- a message the game keeps refusing is given up after two new starts, and what waits behind it goes out
    out = {}
    clock = clock + 20 -- (the game's allowance full again)
    ns.Sync.SendSummary()
    RunTimers()
    T.eq(#out, 9)
    for _ = 1, 3 do
      refuse = true
      for _ = 1, 70 do
        clock = clock + 1
        ns.Sync.Pump()
      end
      refuse = false
      clock = clock + 10
      ns.Sync.Pump()
    end
    ns.Sync.SendHello()
    for _ = 1, 200 do
      if ns.Sync.Waiting() == 0 then break end
      clock = clock + 1
      ns.Sync.Pump()
    end
    T.eq(ns.Sync.Waiting(), 0)
    T.eq(Received(), 0)
    local hello = false
    local assembler = P.NewAssembler()
    for _, part in ipairs(out) do
      local payload = P.AddPart(assembler, "x", part.text, part.at)
      local envelope = payload and P.Decode(payload)
      if envelope and envelope.t == "HI" then hello = true end
    end
    T.eq(hello, true)
    env.C_ChatInfo.SendAddonMessage = raw
    guild.members = saved
    T.eq(errors, {})
  end)

  T.it("shows no real name while names are made up for pictures", function()
    env.SlashCmdList.GUILDY("shots anon")
    world.calls.texts = {}
    ns.UI.SelectTab("bank")
    local shown = table.concat(world.calls.texts, " ;; ")
    world.calls.texts = nil
    env.SlashCmdList.GUILDY("shots anon")
    T.truthy(#shown > 100, "the tab was drawn")
    for _, real in ipairs({ "Makira", "Farron", "Au Tsch", "Lightspark", "Ran Fred" }) do
      T.truthy(not shown:find(real, 1, true), real .. " shown")
    end
    T.eq(errors, {})
  end)
end)

-- Which event says that the bank opened differs between clients: each of them starts a visit
T.describe("Guild bank, however the client says it opened", function()
  local function Visit(open)
    local other = dofile(T.testsDir .. "/wow.lua")(T, { setup = Setup })
    other.Fire("ADDON_LOADED", "Guildy")
    other.Fire("PLAYER_LOGIN")
    other.Fire("GUILD_ROSTER_UPDATE")
    other.RunTimers()
    open(other)
    other.RunTimers()
    return other
  end

  T.it("reads when the interaction manager shows the guild banker", function()
    local other = Visit(function(w) w.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10) end)
    T.eq(#other.ns.GuildData().bank.logs.money, 3)
    T.eq(other.ns.GameBank.IsOpen(), true)
    other.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10)
    T.eq(other.ns.GameBank.IsOpen(), false)
    T.eq(other.errors, {})
  end)

  T.it("asks again for a log that came back empty", function()
    queried = {}
    local other = Visit(function(w)
      w.env.GetNumGuildBankMoneyTransactions = function() return 0 end
      w.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
    end)
    local asks = 0
    for _, query in ipairs(queried) do
      if query == "log7" then asks = asks + 1 end
    end
    T.eq(asks, 7) -- on opening and six times more; the tabs' logs had entries and are asked once
    T.eq(#queried, 13)
    T.eq(other.errors, {})
  end)

  T.it("asks for the logs again when gold or items move during the visit", function()
    queried = {}
    local other = Visit(function(w) w.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10) end)
    local function Asked(what)
      local count = 0
      for _, query in ipairs(queried) do
        if query == what then count = count + 1 end
      end
      return count
    end
    T.eq(Asked("log7"), 1)
    -- a deposit: the money changes at once, the log only once it was asked for again
    money[#money + 1] = { "deposit", "Ran-Fred", 100, 0, 0, 0, 0 }
    other.Fire("GUILDBANK_UPDATE_MONEY")
    other.RunTimers()
    T.eq(Asked("log7"), 3) -- a moment later, and once more
    T.eq(Asked("log1"), 1)
    other.Fire("GUILDBANKLOG_UPDATE")
    other.RunTimers()
    T.eq(#other.ns.GuildData().bank.logs.money, 4)
    money[#money] = nil
    -- an item moved: the logs of the tabs
    other.Fire("GUILDBANKBAGSLOTS_CHANGED")
    other.RunTimers()
    T.eq(Asked("log1"), 3)
    T.eq(Asked("log2"), 3)
    T.eq(Asked("log7"), 3)
    T.eq(other.errors, {})
  end)

  T.it("does nothing at login, when the client sends news about a bank that is not open", function()
    atBanker = false
    local other = Visit(function(w)
      w.env.GetGuildBankMoney = function() return 0 end
      w.Fire("GUILDBANK_UPDATE_MONEY")
      w.Fire("GUILDBANK_UPDATE_WITHDRAWMONEY")
      w.Fire("GUILDBANK_UPDATE_TABS")
      w.Fire("GUILDBANKLOG_UPDATE")
      w.Fire("GUILDBANKBAGSLOTS_CHANGED")
    end)
    atBanker = true
    T.eq(other.ns.GuildData().bank, nil)
    T.eq(other.ns.GameBank.IsOpen(), false)
    T.eq(other.ns.UI.IsShown(), false)
    T.eq(other.errors, {})
  end)

  T.it("ignores other windows of the interaction manager", function()
    local other = Visit(function(w) w.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 8) end)
    T.eq(other.ns.GuildData().bank, nil)
  end)

  T.it("reads when only news about the bank arrive", function()
    local other = Visit(function(w) w.Fire("GUILDBANKLOG_UPDATE") end)
    T.eq(#other.ns.GuildData().bank.logs.money, 3)
    T.eq(other.errors, {})
  end)

  T.it("reads with Blizzard's bank window hidden: bag addons show their own", function()
    local other = Visit(function(w)
      w.env.GuildBankFrame = w.env.CreateFrame("Frame", "GuildBankFrame") -- loaded, never shown
      w.Fire("GUILDBANK_UPDATE_MONEY")
    end)
    T.eq(other.ns.GuildData().bank.money, 12340000)
    T.eq(#other.ns.GuildData().bank.logs.money, 3)
    T.eq(other.errors, {})
  end)

  T.it("reads nothing when the bank closes, and asks anew at the next visit", function()
    queried = {}
    local other = Visit(function(w) w.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10) end)
    local first = #queried
    local bank = other.ns.GuildData().bank
    -- the game answers nonsense about a closed bank: none of it is kept
    other.env.GetGuildBankMoney = function() return 0 end
    other.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10)
    other.Fire("GUILDBANKFRAME_CLOSED")
    other.RunTimers()
    T.eq(bank.money, 12340000)
    T.eq(other.ns.GameBank.IsOpen(), false)
    other.env.GetGuildBankMoney = function() return 12340000 end
    other.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
    other.Fire("GUILDBANKFRAME_OPENED") -- said twice: asked once
    other.RunTimers()
    T.eq(#queried, first * 2)
    T.eq(#bank.logs.money, 3)
    T.eq(other.errors, {})
  end)

  T.it("asks anew when the closing was never said and news arrive much later", function()
    queried = {}
    local other = Visit(function(w) w.Fire("GUILDBANKLOG_UPDATE") end)
    local first = #queried
    other.Fire("GUILDBANKLOG_UPDATE")
    other.RunTimers()
    T.eq(#queried, first) -- the same visit
    clock = clock + 3600
    other.Fire("GUILDBANKLOG_UPDATE")
    other.RunTimers()
    T.eq(#queried, first * 2)
    T.eq(other.errors, {})
  end)

  T.it("says what it sees on /guildy bank and keeps no reading without a reader", function()
    local other = Visit(function(w)
      w.env.UnitName = function() return "" end
      w.Fire("GUILDBANKLOG_UPDATE")
    end)
    T.eq(other.ns.GuildData().bank, nil)
    other.env.UnitName = function() return "Ran", "Fred" end
    other.env.SlashCmdList.GUILDY("bank")
    other.RunTimers()
    T.eq(other.ns.GuildData().bank.by, "Ran Fred")
    other.env.SlashCmdList.GUILDY("bank reset")
    T.eq(other.ns.GuildData().bank, nil)
    T.eq(other.ns.GameBank.IsOpen(), false)
    other.Fire("GUILDBANKLOG_UPDATE") -- the next news about the bank reads it anew
    other.RunTimers()
    T.eq(#other.ns.GuildData().bank.logs.money, 3)
    T.eq(other.errors, {})
  end)
end)

-- Guildy opens on its Bank tab with the guild bank, without Blizzard's guild window
T.describe("Guild bank opens Guildy", function()
  local function Login()
    local other = dofile(T.testsDir .. "/wow.lua")(T, { setup = Setup })
    other.Fire("ADDON_LOADED", "Guildy")
    other.Fire("PLAYER_LOGIN")
    other.Fire("GUILD_ROSTER_UPDATE")
    other.RunTimers()
    return other
  end

  T.it("shows on the Bank tab at the banker and closes with the bank", function()
    local other = Login()
    local UI = other.ns.UI
    T.eq(UI.IsShown(), false)
    other.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
    other.RunTimers()
    T.eq(UI.IsShown(), true)
    T.eq(UI.Current(), "bank")
    T.eq(UI.AtBank(), true)
    T.eq(UI.frame:GetParent(), other.env.UIParent)
    T.eq(UI.frame.BlizzardButton:IsShown(), false) -- no Blizzard window under Guildy at the bank
    T.eq(#UI.TabView("bank").List.items, 6)
    -- the other tabs are there to read
    for _, key in ipairs({ "members", "overview", "fame", "professions", "info", "ranks", "chat", "bank" }) do
      UI.SelectTab(key)
      T.eq(UI.Current(), key)
    end
    T.eq(UI.AtBank(), true)
    other.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10)
    T.eq(UI.IsShown(), false)
    T.eq(UI.AtBank(), false)
    -- J afterwards: the whole window, on the chat as after every login
    other.env.CommunitiesFrame:Show()
    T.eq(UI.Current(), "chat")
    T.eq(UI.frame.BlizzardButton:IsShown(), true)
    T.eq(UI.frame:GetParent(), other.env.CommunitiesFrame)
    T.eq(other.errors, {})
  end)

  T.it("becomes the whole window when J is pressed at the banker", function()
    local other = Login()
    local UI = other.ns.UI
    other.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
    other.RunTimers()
    other.env.CommunitiesFrame:Show()
    T.eq(UI.AtBank(), false)
    T.eq(UI.Current(), "bank")
    other.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10)
    T.eq(UI.IsShown(), true) -- the bank no longer closes it
    T.eq(other.errors, {})
  end)

  T.it("selects the Bank tab when Guildy is already open", function()
    local other = Login()
    other.env.CommunitiesFrame:Show()
    T.eq(other.ns.UI.Current(), "chat")
    other.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
    other.RunTimers()
    T.eq(other.ns.UI.Current(), "bank")
    T.eq(other.ns.UI.AtBank(), false)
    T.eq(other.errors, {})
  end)

  T.it("stays closed when the option is off, and still reads the bank", function()
    local other = Login()
    other.env.CommunitiesFrame:Show()
    other.ns.UI.ShowOptions("bank")
    local check = other.ns.UI.Options().Panels.bank.Open
    T.eq(check:GetChecked(), true)
    check:SetChecked(false)
    check:GetScript("OnClick")(check)
    T.eq(other.ns.Settings().bankOpen, false)
    other.ns.UI.Hide()
    other.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
    other.RunTimers()
    T.eq(other.ns.UI.IsShown(), false)
    T.eq(#other.ns.GuildData().bank.logs.money, 3)
    T.eq(other.errors, {})
  end)
end)

-- /guildy shots bank: the Bank tab in every state, with a made-up bank that is not kept
T.describe("Pictures of the Bank tab", function()
  T.it("walks through its states and leaves bank, layout and settings as they were", function()
    local other = dofile(T.testsDir .. "/wow.lua")(T, { setup = Setup })
    local UI = other.ns.UI
    other.Fire("ADDON_LOADED", "Guildy")
    other.Fire("PLAYER_LOGIN")
    other.Fire("GUILD_ROSTER_UPDATE")
    other.RunTimers()
    other.env.CommunitiesFrame:Show()
    local taken, seen = 0, {}
    other.env.Screenshot = function()
      taken = taken + 1
      local view = UI.TabView("bank")
      seen[taken] = { boxes = 0, editing = view.board.editing, entries = #view.List.items, picker = #view.board:PickRows(),
        preview = view.board.preview ~= nil }
      for _ in pairs(view.board.placed) do seen[taken].boxes = seen[taken].boxes + 1 end
    end
    UI.SelectTab("members")
    other.env.SlashCmdList.GUILDY("shots bank")
    other.RunTimers(1)
    T.eq(taken, #UI.BANK_SHOTS)
    T.eq(taken, 17)
    T.truthy(seen[1].entries > 30 and seen[1].boxes == 5, "the made-up bank in the ledger")
    T.eq(seen[3].entries < seen[1].entries, true)       -- one member only
    T.eq(seen[4].editing, true)
    T.truthy(seen[5].picker >= 5, "the picker is open")
    T.eq(seen[6].preview, true)
    T.eq(seen[6].boxes, 5)                               -- four and the one shown at the free place
    T.eq(seen[8].boxes, 3)
    T.eq(seen[11].boxes, 5)
    T.eq(seen[13].entries, 0)                            -- nothing read
    T.eq(seen[14].boxes, 0)
    T.eq({ seen[15].boxes, seen[16].boxes }, { 3, 3 })  -- the figures, the contents and where it lies
    -- afterwards: no made-up bank, no layout of the run, back on the tab it started on
    T.eq(UI.bankShot, nil)
    T.eq(other.ns.GuildData().bank, nil)
    T.eq(other.ns.Settings().bank, nil)
    T.eq(UI.Current(), "members")
    T.eq(UI.TabView("bank").board.editing, false)
    T.eq(#UI.TabView("bank").List.items, 0)
    -- the list of the gallery pictures is as it was: collect.py tells the two lists apart by their names
    for _, shot in ipairs(UI.SHOTS) do T.truthy(shot[1]:match("^%d%d%-"), shot[1]) end
    for _, shot in ipairs(UI.BANK_SHOTS) do T.truthy(shot[1]:match("^bank%-%d%d%-[a-z%-]+$"), shot[1]) end
    T.eq(other.errors, {})
  end)
end)
