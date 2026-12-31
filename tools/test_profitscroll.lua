-- My Crafts with every column ticked in a narrow window: the columns set
-- aside for room could not be reached at all. A sideways bar under the list
-- now steps through them, while the list as first drawn stays the same
-- (tools/test_profitsqueeze.lua keeps that). Shift and the wheel move it
-- sideways, the wheel alone still scrolls the crafts, and a sort holds while
-- its column is off to the side.

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
Suite.Keep({ "CreateFrame", "UIParent", "GameTooltip", "C_Timer", "GetTime", "IsShiftKeyDown" })

local function noop() end

-- Frames whose methods do nothing unless named here; fields read as nil.
local function NewFrame(kind)
    local f = { kind = kind, scripts = {}, shown = true, text = "", points = {} }

    setmetatable(f, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })

    f.SetScript = function(self, n, fn) self.scripts[n] = fn end
    f.GetScript = function(self, n) return self.scripts[n] end
    f.HookScript = function(self, n, fn)
        local old = self.scripts[n]
        self.scripts[n] = function(...) if old then old(...) end fn(...) end
    end
    f.Show = function(self) self.shown = true end
    f.Hide = function(self) self.shown = false end
    f.SetShown = function(self, v) self.shown = v and true or false end
    f.IsShown = function(self) return self.shown end
    f.IsVisible = function(self) return self.shown end
    f.SetText = function(self, t) self.text = t end
    f.GetText = function(self) return self.text end
    f.SetTextColor = function(self, color) self.color = color end
    f.SetWordWrap = function(self, wrap) self.wrap = wrap end
    f.GetStringWidth = function(self) return #tostring(self.text or "") * 6 end
    f.CreateTexture = function() return NewFrame() end
    f.CreateFontString = function() return NewFrame() end
    -- Each anchor point remembers where it was last put.
    f.SetPoint = function(self, point, ...) self.points[point] = { ... } end
    f.SetWidth = function(self, w) self.width = w end
    f.GetWidth = function(self) return self.width end
    f.EnableMouseWheel = function(self, on) self.wheel = on end
    f.ClearAllPoints = function(self) self.points = {} end
    f.GetParent = function() return NewFrame() end
    f.HasFocus = function() return false end
    return f
end

CreateFrame = function(kind) return NewFrame(kind) end
UIParent = NewFrame()
GameTooltip = NewFrame()
C_Timer = { After = noop, NewTicker = function() return { Cancel = noop } end }
GetTime = function() return 1000 end

local check = Suite.Same

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
local said = {}
ns.Print = function(text) said[#said + 1] = text end
ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop

-- Every label, with the frame it was made on; the detail pane is the one
-- panel made as a "window".
local labels, detail = {}, nil
ns.Theme = setmetatable({
    Hex = function() return "ffffffff" end,
    FONT = "font",
    sizes = { tiny = 10, small = 11, normal = 12, large = 14, title = 16 },
    CreateLabel = function(parent)
        local label = NewFrame("FontString")
        label.parent = parent
        labels[#labels + 1] = label
        return label
    end,
    CreatePanel = function(_, background)
        local panel = NewFrame("Frame")
        if background == "window" then detail = panel end
        return panel
    end,
    Unpack = function() return 1, 1, 1, 1 end,
    ProfitColor = function(value) return (value or 0) >= 0 and "profit" or "loss" end,
    CreateHeading = function() local h = NewFrame(); h.rule = NewFrame(); return h end,
    -- Dropdown faces set their words through FitText; nothing is measured.
    FitText = function(label, texts) label:SetText(texts[1]); return texts[1] end,
    TextWidth = function() return nil end,
}, { __index = function(_, k)
    if type(k) == "string" and k:match("^%u") then return function() return NewFrame() end end
end })

local settings = { profitBy = "best", profitShowsPerHour = true }
ns.Config = { Get = function(_, key) return settings[key] end, Set = function(_, key, value) settings[key] = value end }
ns.Util = {
    GetItemQualityColor = noop,
    FormatMoney = function(copper) return tostring(copper or 0) end,
    FormatAge = function() return "1h" end,
    GetItemLabel = function(itemID) return "item" .. tostring(itemID) end,
    HasFunction = function() return false end,
}

assert(loadfile(lfs_cwd .. "/UI/Widgets.lua"))("Blackthornes_TS", ns)
-- The real Profit module, for MaxCrafts; the list and the analyses are
-- this test's own.
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)

local dropdowns, buttons, list, sorter = {}, {}, nil, nil
local realSortable = ns.Widgets.SortableHeadings
ns.Widgets.SortableHeadings = function(...)
    sorter = realSortable(...)
    return sorter
end
local realDropdown, realButton = ns.Widgets.CreateDropdown, ns.Widgets.CreateButton
ns.Widgets.CreateDropdown = function(...)
    local dropdown = realDropdown(...)
    dropdowns[#dropdowns + 1] = dropdown
    return dropdown
end
ns.Widgets.CreateButton = function(parent, text, onClick, opts)
    buttons[text] = onClick
    return realButton(parent, text, onClick, opts)
end
ns.Widgets.CreateScrollList = function(_, opts)
    list = NewFrame()
    list.opts = opts
    list.SetData = function(self, data) self.data = data end
    list.Refresh = noop
    list.offset = 0
    -- The list's own wheel scrolls the crafts, as Widgets' does.
    list.scripts.OnMouseWheel = function(self, delta) self.offset = self.offset - delta * 3 end
    return list
end

-- One craft: Keep in stock 5, nothing held, materials for 10 crafts.
local LIMIT, queued = 5, 0
local extra = {}
local function Analysis(recipeID)
    local room = math.max(0, LIMIT - queued)
    local analysis = { recipeID = recipeID or 1, name = "Linen Bag", outputItemID = 11, priceable = true,
        totalCost = 90, revenue = 700, unitRevenue = 700, cut = 35, profit = 575, margin = 0.8,
        craftableNow = 10, cost = { reagents = {} }, stock = 0, posted = 0, onHand = 0, inMail = 0,
        queuedElsewhere = queued, postLimit = LIMIT, postRoom = room, roomInCrafts = room,
        atPostLimit = room <= 0, priceBasis = "market", depositKnown = true, deposit = 6 }
    for key, value in pairs(extra) do analysis[key] = value end
    return analysis
end

local tabs = {}
ns.UI = setmetatable({ RegisterTab = function(_, tab) tabs[tab.key] = tab end },
    { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return noop end end })

ns.Profit.GetRanked = function() return { Analysis() } end
ns.Profit.Analyse = function(_, recipeID) return Analysis(recipeID) end
ns.Recipes = { Count = function() return 1 end, GetAll = function() return {} end,
    GetAccountWide = function() return {} end, IsDropped = function() return false end }
ns.Prices = { Count = function() return 1 end }
ns.Auctions = { SetLimit = noop }
ns.db = { characters = {} }

-- Queue:Add redraws the tab before it returns, as Logic/Queue.lua does:
-- Queue:Notify, UI:OnQueueUpdated, UI:RefreshActiveTab, the tab's refresh.
ns.Queue = { Add = function(_, _, count)
    queued = queued + count
    tabs.profit.refresh()
    return true
end }

assert(loadfile(lfs_cwd .. "/UI/Columns.lua"))("Blackthornes_TS", ns)

assert(loadfile(lfs_cwd .. "/UI/Tab_Profit.lua"))("Blackthornes_TS", ns)

tabs.profit.build(NewFrame())
tabs.profit.onShow()
tabs.profit.refresh()

local function Label(text)
    for _, label in ipairs(labels) do
        if label.text == text then return label end
    end
end

local headings = Label("CRAFT").parent
local width = 0
headings.GetWidth = function() return width end
local function Resize(to)
    width = to
    headings.scripts.OnSizeChanged()
end

local function Shown(text) return Label(text).shown end

local bar = function() return list.sideways end

-- Every column My Crafts wants with Per Day on, left to right.
local WANTED = { "7 DAYS", "COST", "SELLS", "PROFIT", "A DAY", "TIME", "VIA", "MARGIN", "MAKE", "DEMAND", "STOCK", "AGE" }
local NAME_ROOM = 8 + 16 + 20 + 4 + 160

local function Visible()
    local seen = {}
    for _, text in ipairs(WANTED) do if Shown(text) then seen[#seen + 1] = text end end
    return table.concat(seen, ",")
end

--- The headings shown keep clear of the craft names.
local function ClearOfNames()
    for _, text in ipairs(WANTED) do
        local label = Label(text)
        if label.shown then
            local right = label.points.RIGHT and label.points.RIGHT[1] or 0
            if width + right - (label.width or 0) < NAME_ROOM - 1 then return false end
        end
    end
    return true
end

--- Steps the bar from one end to the other; every heading seen on the way.
local function Reach()
    local low, high = bar():GetMinMaxValues()
    local seen, clear = {}, true
    for value = low, high do
        bar():SetValue(value)
        for _, text in ipairs(WANTED) do if Shown(text) then seen[text] = true end end
        if not ClearOfNames() then clear = false end
    end
    local missing = {}
    for _, text in ipairs(WANTED) do if not seen[text] then missing[#missing + 1] = text end end
    return table.concat(missing, ","), clear
end

print("")
print("the sideways bar")

check("the list has a sideways bar", type(bar()) == "table", true)

Resize(2000)
check("wide: every column fits, no bar", bar():IsShown(), false)
check("wide: AGE shows", Shown("AGE"), true)

Resize(800)
check("narrow: the bar shows", bar():IsShown(), true)
check("narrow, as first drawn: AGE is set aside", Shown("AGE"), false)
check("narrow, as first drawn: VIA is set aside", Shown("VIA"), false)
check("narrow, as first drawn: MAKE stays", Shown("MAKE"), true)
local home = Visible()
local start = bar():GetValue()
local low, high = bar():GetMinMaxValues()
check("narrow: the bar has room to move right", high > start, true)

local missing, clear = Reach()
check("narrow: every ticked column can be reached", missing, "")
check("narrow: no step runs over the craft names", clear, true)

bar():SetValue(high)
check("scrolled right: AGE shows", Shown("AGE"), true)
check("scrolled right: COST is off to the side", Shown("COST"), false)
bar():SetValue(start)
check("back where it started: the list as first drawn", Visible(), home)

print("")
print("the thumb under the mouse")

do
    local thumb, track = bar().thumb, bar().track
    local unpackBefore, setBefore = ns.Theme.Unpack, thumb.SetColorTexture
    ns.Theme.Unpack = function(key) return key end
    thumb.SetColorTexture = function(self, color) self.lit = color end
    track.scripts.OnEnter(track)
    check("the mouse on the track lights the thumb", thumb.lit, "accent")
    track.scripts.OnLeave(track)
    check("and off it, the thumb goes back", thumb.lit, "metal")
    ns.Theme.Unpack, thumb.SetColorTexture = unpackBefore, setBefore
end

print("")
print("the wheel")

local function Wheel(delta, shift)
    IsShiftKeyDown = function() return shift end
    list.scripts.OnMouseWheel(list, delta)
    IsShiftKeyDown = nil
end

list.offset = 0
Wheel(-1, true)
check("Shift and wheel down: one step right", bar():GetValue(), start + 1)
check("and the crafts stay where they were", list.offset, 0)
Wheel(1, true)
check("Shift and wheel up: back a step", bar():GetValue(), start)
Wheel(-1, false)
check("the wheel alone scrolls the crafts", list.offset, 3)
check("and leaves the columns be", bar():GetValue(), start)

print("")
print("a sort off to the side")

check("COST can be sorted", sorter and sorter.buttons.cost ~= nil, true)
sorter.buttons.cost.scripts.OnClick(sorter.buttons.cost)
check("sorted by COST", sorter.key, "cost")
bar():SetValue(high)
check("COST off to the side", Shown("COST"), false)
check("the list is still sorted by COST", sorter.key, "cost")
bar():SetValue(start)
check("COST back, still sorted by it", sorter.key, "cost")
sorter.buttons.cost.scripts.OnClick(sorter.buttons.cost)
sorter.buttons.cost.scripts.OnClick(sorter.buttons.cost)

print("")
print("very narrow")

Resize(300)
check("very narrow: COST still stays as first drawn", Shown("COST"), true)
check("very narrow: the bar shows", bar():IsShown(), true)
missing = Reach()
check("very narrow: every ticked column can be reached", missing, "")

settings.profitShowsPerHour = false
Resize(2000)
check("Per Day off and wide: no bar", bar():IsShown(), false)

Resize(0)
check("a width not known yet: no bar", bar():IsShown(), false)

-- The Columns menu showed Time, A day and Gold/hr ticked while their
-- switches were off, and ticking them did nothing (a player's report,
-- 2026-12-31). The menu shows what the list shows, and a tick turns on the
-- switch a column needs.
print("")
print("the Columns menu and the switches")

do
    assert(loadfile(lfs_cwd .. "/Logic/HourPlans.lua"))("Blackthornes_TS", ns)
    local Columns, UI = ns.Columns, ns.UI
    settings.profitShowsPerHour, settings.profitGoldAnHour, settings.hiddenColumns = false, false, ""
    Columns:Reload()

    local redraws = 0
    UI.RefreshActiveTab = function() redraws = redraws + 1; tabs.profit.refresh() end
    UI.perDaySwitch = NewFrame()
    UI.perDaySwitch.SetChecked = function(self, on) self.checked = on end
    tabs.profit.refresh()
    Resize(2000)

    -- A box's words are set through its label.
    local function Box(key)
        for _, box in ipairs(Columns.popup.boxes) do
            if box.shown and box.column.key == key then return box end
        end
    end
    local function Ticked(key)
        local box = Box(key)
        if not box then return "not there" end
        return box:GetChecked()
    end
    local function Click(key) local box = Box(key); box.scripts.OnClick(box) end

    Columns:Open("profit", headings)
    check("PROFIT shows and is ticked", Ticked("profit"), true)
    check("Per Day off: Time is not ticked", Ticked("time"), false)
    check("Per Day off: A day is not ticked", Ticked("perHour"), false)
    check("Buy or Make off: Gold/hr is not ticked", Ticked("goldHour"), false)
    check("All Characters off: Who is not ticked", Ticked("who"), false)
    check("ranked by the best way: Via is ticked", Ticked("via"), true)
    check("nothing to disenchant: no Disenchant to tick", Ticked("disenchant"), "not there")
    check("opening the menu saves nothing", settings.hiddenColumns, "")
    check("and turns nothing on", settings.profitShowsPerHour or settings.profitGoldAnHour, false)

    Click("time")
    check("a tick on Time shows TIME", Shown("TIME"), true)
    check("and is ticked", Ticked("time"), true)
    check("Per Day is on", settings.profitShowsPerHour, true)
    check("its switch in the top bar too", UI.perDaySwitch.checked, true)
    check("A day comes with it, ticked and shown", Ticked("perHour") and Shown("A DAY"), true)

    Click("time")
    check("unticking Time hides it", Shown("TIME"), false)
    check("and leaves A day", Shown("A DAY"), true)
    check("and leaves Per Day on", settings.profitShowsPerHour, true)

    -- A click on the switch itself leaves its knob to slide.
    UI.perDaySwitch.checked = "sliding"
    ns.ProfitTab.SetPerDay(false)
    check("the switch's own click does not set it again", UI.perDaySwitch.checked, "sliding")

    -- The report's own steps: untick, then tick, with the switches off.
    for _, key in ipairs({ "time", "goldHour" }) do
        Columns:SetShown("profit", key, false)
        Columns:SetShown("profit", key, true)
    end
    check("unticked and ticked: TIME shows", Shown("TIME"), true)
    check("unticked and ticked: GOLD/HR shows", Shown("GOLD/HR"), true)
    check("Buy or Make is on", settings.profitGoldAnHour, true)

    Click("who")
    check("a tick on Who shows WHO", Shown("WHO"), true)
    Click("who")
    check("and unticking hides it", Shown("WHO"), false)

    -- Nothing a tick could turn on: left out until the list has it.
    settings.profitBy = "vendor"
    Columns:Open("profit", headings)
    check("ranked one way: no Via to tick", Ticked("via"), "not there")
    settings.profitBy = "best"
    extra.disenchantable = true
    tabs.profit.refresh()
    check("something to disenchant: the open menu gets it, ticked", Ticked("disenchant"), true)
    check("and DISENCHANT shows", Shown("DISENCHANT"), true)

    settings.profitShowsPerHour, settings.profitGoldAnHour = false, false
    tabs.profit.refresh()
    Columns:Open("profit", headings)
    redraws = 0
    buttons["Show All"]()
    local unticked = {}
    for _, box in ipairs(Columns.popup.boxes) do
        if box.shown and not box:GetChecked() then unticked[#unticked + 1] = box.column.key end
    end
    check("Show All ticks every column", table.concat(unticked, ","), "")
    check("and TIME, GOLD/HR and WHO show", Shown("TIME") and Shown("GOLD/HR") and Shown("WHO"), true)
    check("with one redraw", redraws, 1)

    settings.profitShowsPerHour = false
    settings.hiddenColumns = "profit.age"
    Columns:Reload()
    Columns:ShowAll()
    check("Settings' Show All brings hidden columns back", Shown("AGE"), true)
    check("and turns no switch on", settings.profitShowsPerHour, false)
end
