-- The Profit tab's detail pane with a long list of materials, and its WHO
-- column with two-part names.
--
-- Seven or more materials ran the list into the summary block below it. The
-- list now stops where it fits and ends in a "+N more materials" line whose
-- tooltip holds the whole list.

local check = Suite.Check

--------------------------------------------------------------------------------
-- Short names
--------------------------------------------------------------------------------

print("\nshort names for the WHO column")

do
    local ns = {}
    ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
    ns.RegisterCommand = function() end
    ns.RegisterEvent = function() end
    ns.Warn, ns.Print, ns.PrintRaw, ns.Debug = function() end, function() end, function() end, function() end
    ns.COLORS = {}
    ns.Util = { Count = function(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end }
    ns.Cost = { InvalidateIndex = function() end }
    ns.Compat = { Get = function() return { tradeskill = {} } end }

    assert(loadfile(lfs_cwd .. "/Core/Config.lua"))("Blackthornes_TS", ns)
    assert(loadfile(lfs_cwd .. "/Data/Recipes.lua"))("Blackthornes_TS", ns)

    ns.db = { characters = {
        ["Player-1-A"] = { name = "Bob", surname = "Ashenmoor" },
        ["Player-1-B"] = { name = "Bob", surname = "Blackthorne" },
        ["Player-1-C"] = { name = "Mirel", surname = "Blackthorne" },
        ["Player-1-D"] = { name = "Tomas" },
        ["Old-Forever PvE"] = { name = "Grunt" },
        ["Player-1-E"] = { name = "Aria", surname = "\195\137lan" },
        ["Player-1-F"] = { name = "Aria", surname = "Stone" },
    } }

    local Recipes = ns.Recipes
    -- Never shortened (the owner's rule, 2026-10-11): first and last name.
    check("a first name no one else has keeps its last name",
        Recipes:GetShortCharacterName("Player-1-C") == "Mirel Blackthorne")
    check("a shared first name keeps the whole last name",
        Recipes:GetShortCharacterName("Player-1-A") == "Bob Ashenmoor")
    check("and the other one its own",
        Recipes:GetShortCharacterName("Player-1-B") == "Bob Blackthorne")
    check("a character with no last name known keeps its name",
        Recipes:GetShortCharacterName("Player-1-D") == "Tomas")
    check("an old record keeps its name", Recipes:GetShortCharacterName("Old-Forever PvE") == "Grunt")
    check("an accented last name is whole",
        Recipes:GetShortCharacterName("Player-1-E") == "Aria \195\137lan")
end

--------------------------------------------------------------------------------
-- The Profit tab, drawn without a game client
--------------------------------------------------------------------------------

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.Debug, ns.Warn = function() end, function() end, function() end

local function Stub(fields)
    local frame = fields or {}
    frame.GetParent = frame.GetParent or function() return Stub() end
    frame.IsVisible = frame.IsVisible or function() return true end
    return setmetatable(frame, { __index = function(self, key)
        local noop = function() end
        rawset(self, key, noop)
        return noop
    end })
end

local labels = {}
local function Label()
    local label = Stub({
        text = "",
        shown = true,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, v) self.shown = v and true or false end,
        IsShown = function(self) return self.shown end,
        SetText = function(self, value) self.text = tostring(value) end,
        SetTextColor = function() end,
        -- How far down its parent a summary row sits.
        SetPoint = function(self, _, _, y) self.y = y end,
    })
    labels[#labels + 1] = label
    return label
end

-- Every frame remembers whether it is shown and what runs on mouse-over.
local headingBottom, summaryTop
-- Set to lay the summary out as the game does: its bottom stays put and its
-- top moves with its height.
local summaryBottom

local function Frame()
    return Stub({
        GetTop = function(self)
            if summaryBottom then return summaryBottom + (rawget(self, "height") or 0) end
            return summaryTop
        end,
        SetHeight = function(self, height) self.height = height end,
        points = {},
        SetPoint = function(self, point, beside) self.points[point] = beside end,
        shown = true,
        scripts = {},
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, v) self.shown = v and true or false end,
        IsShown = function(self) return self.shown end,
        SetScript = function(self, name, fn) self.scripts[name] = fn end,
    })
end

local frames = {}
CreateFrame = function() local f = Frame(); frames[#frames + 1] = f; return f end
C_Timer = { After = function() end, NewTicker = function() return Stub() end }

local tooltip = {}
GameTooltip = Stub({
    SetOwner = function() tooltip = {} end,
    -- The game reads SetText(text, r, g, b, alpha, wrap) and raises when
    -- a colour or the alpha is not a number (a Discord report, 2026-11-18).
    SetText = function(_, text, ...)
        tooltip[#tooltip + 1] = text
        for i = 1, math.min(select("#", ...), 4) do
            local value = select(i, ...)
            if value ~= nil and type(value) ~= "number" then
                error("bad argument #" .. (i + 2) .. " to 'SetText'")
            end
        end
    end,
    AddLine = function(_, text) tooltip[#tooltip + 1] = text end,
    AddDoubleLine = function(_, left) tooltip[#tooltip + 1] = left end,
    IsShown = function() return true end,
})

ns.Theme = {
    Hex = function() return "ffffffff" end,
    SetRowName = function(label, text) label:SetText(text) end,
    SetItemNameColor = function() return false end,
    FONT = "font",
    sizes = { tiny = 10, small = 11, normal = 12, large = 14, title = 16 },
    CreateLabel = function(parent) local label = Label(); label.parent = parent; return label end,
    CreatePanel = function() return Frame() end,
    CreateDivider = function() return Stub() end,
    Unpack = function(key) return key end,
    ProfitColor = function(value) return (value or 0) >= 0 and "profit" or "loss" end,
    CreateMark = function() return Stub({ tier = false }) end,
    SetMark = function(mark, tier) mark.tier = tier or false end,
    AccentStripe = function() return Stub() end,
    CreateItemIcon = function() return Stub() end,
    SetItemIcon = function() end,
    SetMoneyText = function(label, copper, opts) label:SetText(ns.Util.FormatMoney(copper, opts)) end,
    CreateBar = function() return Stub() end,
    -- Where the MATERIALS heading ends, once the pane is laid out.
    CreateHeading = function() return Stub({ rule = Stub(), GetBottom = function() return headingBottom end }) end,
    StyleHeading = function(label) label.rule = Stub(); return label end,
}

local checkboxes = {}
ns.Widgets = {
    CreateSearchBox = function() return Stub() end,
    CreateDropdown = function() return Stub() end,
    CreateCheckbox = function(_, text, onChange)
        local box = Stub({ SetShown = function() end })
        checkboxes[text] = onChange
        return box
    end,
    ShowItemTooltip = function() return true end,
    ShowItemOnly = function() end,
    CreateNumberBox = function() return Stub({ editBox = Stub() }) end,
    CreateButton = function() return Stub() end,
}
-- Toolbars use switches since 2026-12-04; the fake answers both.
ns.Widgets.CreateSwitch = rawget(ns.Widgets, "CreateSwitch") or ns.Widgets.CreateCheckbox
ns.Widgets.GrowToFit = function() end

ns.Util = {
    GetItemQualityColor = function() end,
    FormatMoney = function(copper) return tostring(copper or 0) end,
    FormatAge = function() return "1h" end,
    GetItemLabel = function(itemID) return "item" .. tostring(itemID) end,
    FormatAgeAgo = function() return "1h ago" end,
    Round = function(v) return v end,
    HasFunction = function() return false end,
}

local reagents = {}
for i = 1, 9 do
    reagents[i] = { itemID = 500 + i, quantity = 1, shortfall = 0, lineCost = 10 }
end

local analyses = {
    { recipeID = 1, name = "Big Kit", outputItemID = 11, priceable = true, totalCost = 90,
      revenue = 700, unitRevenue = 700, profit = 565, margin = 0.8, craftableNow = 1,
      cost = { reagents = reagents },
      ownerName = "Bob Ashenmoor", ownerShortName = "Bob A.", isMine = true },
}

-- As Logic/Profit.lua says it (tested in tools/test_profitsum.lua).
local function YieldText(yield)
    if yield == math.floor(yield) then return tostring(math.floor(yield)) end
    return ("%.1f"):format(yield)
end
ns.Profit = { YieldText = YieldText, GetRanked = function() return analyses end, Analyse = function() return analyses[1] end,
              MaxCrafts = function(craftableNow) return math.max(1, craftableNow or 1) end }
ns.Recipes = { Count = function() return 1 end, GetAll = function() return {} end,
               GetAccountWide = function() return {} end, IsDropped = function() return false end }
ns.Prices = { Count = function() return 1 end }
ns.Auctions = { SetLimit = function() end }
local settings = {}
ns.Config = { Get = function(_, key)
    if settings[key] ~= nil then return settings[key] end
    return 0
end, Set = function(_, key, value) settings[key] = value end }
-- The price graph, drawn where the materials go.
local graphFrame
ns.PriceGraph = { Create = function()
    graphFrame = Frame()
    graphFrame.SetItems = function(self, items) self.items = items end
    return graphFrame
end }
ns.Queue = { Add = function() end }

local lists = {}
ns.Widgets.CreateScrollList = function(_, opts)
    local list = Stub({ SetData = function(self, data) self.data = data end })
    list.opts = opts
    lists[#lists + 1] = list
    return list
end

local tabs = {}
ns.UI = Stub({ RegisterTab = function(_, registered) tabs[registered.key] = registered end })

assert(loadfile(lfs_cwd .. "/UI/Columns.lua"))("Blackthornes_TS", ns)

assert(loadfile(lfs_cwd .. "/UI/Tab_Profit.lua"))("Blackthornes_TS", ns)

tabs.profit.build(Stub())

-- The summary's rows hang from its top, so its height has to fit the rows it
-- says it has: 13 of 17 to start with.
do
    local tall = false
    for _, frame in ipairs(frames) do
        if rawget(frame, "height") == 13 * 17 then tall = true end
    end
    check("the summary is as tall as its thirteen rows from the start", tall)
end
tabs.profit.refresh()
local list = lists[#lists]

print("\na craft with nine materials")

list.opts.onClick(analyses[1], 1, "LeftButton")

local shownLines, moreLabel = 0, nil
for _, label in ipairs(labels) do
    if label.text:match("^%dx item") then shownLines = shownLines + 1 end
    if label.text:match("more materials") then moreLabel = label end
end

-- Six lines fit: five materials and the line saying how many more.
check("only the materials that fit are listed", shownLines == 5)
check("the last line says how many more", moreLabel and moreLabel.text == "+4 more materials")

-- The label's frame is the one whose tooltip lists them all.
local moreFrame
for _, frame in ipairs(frames) do
    if rawget(frame, "label") == moreLabel then moreFrame = frame end
end
check("the more line is shown", moreFrame and moreFrame.shown)
tooltip = {}
moreFrame.scripts.OnEnter(moreFrame)
check("its tooltip lists every material", #tooltip == 1 + 9 and tooltip[10] == "1x item509")

print("\nthe same craft in a taller pane")

-- Room for eleven lines between the heading and the summary.
headingBottom, summaryTop = 400, 200
analyses[1] = setmetatable({ recipeID = 2 }, { __index = analyses[1] })
list.opts.onClick(analyses[1], 1, "LeftButton")

shownLines = 0
for _, label in ipairs(labels) do
    if label.text:match("^%dx item") then shownLines = shownLines + 1 end
end
check("all nine materials are listed when they fit", shownLines == 9)
check("and there is no more line", not moreFrame.shown)

print("\nthe WHO column")

checkboxes["All Characters:"](true)
local row = Stub()
list.opts.createRow(row)
list.opts.updateRow(row, analyses[1])
check("WHO shows the short name", row.cells.who.text == "Bob A.")

tooltip = {}
list.opts.onEnter(row, analyses[1])
local named = false
for _, line in ipairs(tooltip) do
    if tostring(line):find("Bob Ashenmoor", 1, true) then named = true end
end
check("the row's tooltip has the full name", named)

print("\nthe price graph has room")

-- With the graph up, the summary keeps only its main rows, so the graph is
-- tall enough to read. The rest come back with the materials.
local function Row(text)
    for _, label in ipairs(labels) do
        if label.text == text then return label end
    end
end
local cut, deposit, profit, perHour = Row("Auction Cut:"), Row("Deposit:"), Row("Can Make:"), Row("A Day:")
check("the rows are there to start with", cut and deposit and profit and perHour and cut.shown and deposit.shown)

settings.profitShowsGraph = true
analyses[1] = setmetatable({ recipeID = 3 }, { __index = analyses[1] })
list.opts.onClick(analyses[1], 1, "LeftButton")
check("the graph shows", graphFrame.shown)
check("the auction cut steps aside", not cut.shown)
-- The unseen frames under the mouse, found by the line they start at.
local function HoverFrom(label)
    for _, frame in ipairs(frames) do
        if frame.points.TOPLEFT == label then return frame end
    end
end
local depositHover = HoverFrom(deposit)
check("the hidden deposit line's hover goes with it", depositHover and not depositHover.shown)
local postAt = Row("You Post At:")
check("the price's hover starts at the price, not the hidden rival line", HoverFrom(postAt) ~= nil)
check("and the deposit", not deposit.shown)
check("Can Make stays", profit.shown)
check("and so does a day", perHour.shown)

settings.profitShowsGraph = false
analyses[1] = setmetatable({ recipeID = 4 }, { __index = analyses[1] })
list.opts.onClick(analyses[1], 1, "LeftButton")
check("back to the materials, the graph goes", not graphFrame.shown)
check("and the cut comes back", cut.shown)
check("with the deposit", deposit.shown)
check("and its hover", depositHover.shown)
check("the price's hover covers the rival line again", HoverFrom(postAt) == nil)

print("\na short pane with gold an hour showing")

-- A player's Reinforced Linen Cape: the materials ran over the price lines.
-- The room was worked out before the gold an hour rows grew the summary by
-- two rows, and at least two lines were drawn even with less room.
local function LinesShown()
    local count = 0
    for _, label in ipairs(labels) do
        if label.text:match("^%dx item") and label.parent and label.parent.shown then
            count = count + 1
        end
    end
    return count
end

local function ListBottom()
    local lines = LinesShown() + (moreFrame.shown and 1 or 0)
    return headingBottom - 6 - lines * 16
end

-- Where the first price line that shows starts. The hidden rows leave their
-- room empty above it.
local SUMMARY_ROWS = { "Can Make:", "Skill Up:", "None Listed:", "Your Listing:", "You Post At:",
    "Auction Cut:", "Deposit:", "Materials:", "If Sold at AH:", "If Vendored:", "If Disenchanted:",
    "Craft Time:", "A Day:", "An Hour:", "Best Plan:" }
local function PricesTop(rowsOfRoom)
    local first, shown = nil, 0
    for _, text in ipairs(SUMMARY_ROWS) do
        local row = Row(text)
        if row and row.shown then
            shown = shown + 1
            first = math.max(first or row.y, row.y)
        end
    end
    return summaryBottom + rowsOfRoom * 17 + first, shown
end

-- The rows that show for this craft: with gold an hour, 10 of 15.
local function Pick(id, linesOfRoom)
    headingBottom = 500
    summaryBottom = headingBottom - 6 - linesOfRoom * 16 - 10 * 17
    analyses[1] = setmetatable({ recipeID = id, hourPlans = { best = { kind = "buy", perHour = 900 } } },
        { __index = analyses[1] })
    list.opts.onClick(analyses[1], 1, "LeftButton")
    local top, shown = PricesTop(15)
    check("ten price lines show", shown == 10)
    return top
end

local top = Pick(5, 3.5)
check("the materials end above the price lines", ListBottom() >= top)
check("and some still show", LinesShown() == 2 and moreFrame.shown)

top = Pick(6, 1.5)
check("with room for one line, only the more line shows", LinesShown() == 0 and moreFrame.shown)
check("and it ends above the price lines", ListBottom() >= top)

top = Pick(7, 0.5)
check("with no room, nothing is drawn over the prices", LinesShown() == 0 and not moreFrame.shown)

print("\na short pane with three materials")

-- Seen in a player's screenshot: "+3 more materials" and nothing else, over
-- several empty lines. The room the hidden price lines leave at the top of
-- the summary counted as taken.
local three = { reagents[1], reagents[2], reagents[3] }
local function PickThree(id, height, more)
    headingBottom = 500
    summaryBottom = headingBottom - height
    local fields = { recipeID = id, hourPlans = {}, cost = { reagents = three } }
    for key, value in pairs(more or {}) do fields[key] = value end
    analyses[1] = setmetatable(fields, { __index = analyses[1] })
    list.opts.onClick(analyses[1], 1, "LeftButton")
end

-- The summary's 13 rows start 30 under the heading, and 5 of them are hidden.
PickThree(8, 30 + 13 * 17)
local pricesTop, pricesShown = PricesTop(13)
check("eight price lines show", pricesShown == 8)
check("all three materials are listed", LinesShown() == 3)
check("with no more line", not moreFrame.shown)
check("and they end above the price lines", ListBottom() >= pricesTop)

-- The graph puts more price lines away. They are back before the materials
-- are drawn, so the list must not count their room.
settings.profitShowsGraph = true
PickThree(9, 30 + 8 * 17)
check("the graph takes the materials' place", LinesShown() == 0 and not moreFrame.shown)
settings.profitShowsGraph = false
PickThree(10, 30 + 8 * 17)
check("back from the graph, only what fits is listed", LinesShown() == 0 and moreFrame.shown)
check("above the price lines", ListBottom() >= (PricesTop(13)))

-- No price, no summary: the whole space is the materials'.
PickThree(11, 6 + 3 * 16 + 4, { priceable = false, reason = "no price" })
check("a craft with no price lists them where the summary would be", LinesShown() == 3)
analyses[1] = setmetatable({ recipeID = 12, priceable = true, cost = { reagents = reagents } }, { __index = analyses[1] })

summaryBottom = nil
headingBottom, summaryTop = 400, 200

print("\nthe STOCK column's hover")
local StockLine = ns.ProfitTab.StockLine
check("a typed number says so", StockLine({ stock = 1, postLimit = 4 }) == "You have 1. You keep 4 (Keep in Stock).")
check("a learned one says where it came from",
    StockLine({ stock = 0, learnedLimit = 3 }) == "You have 0. You keep 3 (learned from your sales).")
check("no number, no line", StockLine({ stock = 2 }) == nil)

print("\nthe STOCK column tells a typed number from a learned one")
local StockCell = ns.ProfitTab.StockCell
check("the cell helper is there", type(StockCell) == "function")
if type(StockCell) == "function" then
    local text, color = StockCell({ stock = 2, postLimit = 5 })
    check("a typed number reads 2/5", text == "2/5" and color == "muted")
    text, color = StockCell({ stock = 4, postLimit = 4, atPostLimit = true })
    check("a full typed number warns", text == "4/4" and color == "warn")
    text, color = StockCell({ stock = 0, learnedLimit = 3 })
    check("a learned one wears the ~ mark", text == "0/~3" and color == "dim")
    text, color = StockCell({ stock = 0, postLimit = 6, learnedLimit = 3 })
    check("a typed number wins over a learned one", text == "0/6")
    check("stock alone is just the count", StockCell({ stock = 3 }) == "3")
    check("nothing held, nothing shown", StockCell({}) == "")
end

print("\nthe yield shows when one craft makes more")
local WithYield = ns.ProfitTab.WithYield
check("two a craft adds x2", WithYield("10g", 2) == "10g x2")
check("one a craft adds nothing", WithYield("10g", 1) == "10g")
check("no yield adds nothing", WithYield("10g", nil) == "10g")

analyses[1] = setmetatable({ recipeID = 5, yield = 2 }, { __index = analyses[1] })
list.opts.onClick(analyses[1], 1, "LeftButton")
local marked = false
for _, label in ipairs(labels) do
    if label.shown ~= false and tostring(label.text or ""):find(" x2$") then marked = true end
end
check("a price in the summary shows x2", marked)

-- Hovering the price says how many one craft makes, and does not raise.
local yieldShown, yieldRaised = false, nil
for _, frame in ipairs(frames) do
    local onEnter = frame.scripts and frame.scripts.OnEnter
    if onEnter then
        tooltip = {}
        local ok, err = pcall(onEnter, frame)
        if tostring(tooltip[1] or ""):find("Each craft makes 2") then
            yieldShown, yieldRaised = true, (not ok) and err or nil
        end
    end
end
check("the price's hover says how many one craft makes", yieldShown)
check("and the game takes it without an error", yieldShown and yieldRaised == nil)

-- An average (Master Chef's 1.5) is said as it is. "%d" cut it to 1, under a
-- price marked x1.5 (a player's report, 2026-12-19: SELLS, 1.5 times the
-- auction price, was read as an old price).
check("an average keeps its tenth", WithYield("10g", 1.5) == "10g x1.5")
check("and no more than that", WithYield("10g", 1 + 0.5 / 3) == "10g x1.2")
analyses[1] = setmetatable({ recipeID = 7, yield = 1.5 }, { __index = analyses[1] })
list.opts.onClick(analyses[1], 1, "LeftButton")
local averageShown = false
for _, frame in ipairs(frames) do
    local onEnter = frame.scripts and frame.scripts.OnEnter
    if onEnter then
        tooltip = {}
        pcall(onEnter, frame)
        if tostring(tooltip[1] or "") == "Each craft makes 1.5." then averageShown = true end
    end
end
check("the price's hover says 1.5, not 1", averageShown)

--- What a list row's hover says about how many one craft makes.
local function RowYield(analysis)
    tooltip = {}
    list.opts.onEnter(row, analysis)
    for _, line in ipairs(tooltip) do
        local said = tostring(line):match("Each craft makes ([%d%.]+)%.")
        if said then return said end
    end
end
check("the row's hover says 1.5 too, where SELLS is", RowYield(analyses[1]) == "1.5")
check("a row that makes one says nothing",
    RowYield(setmetatable({ yield = 1 }, { __index = analyses[1] })) == nil)
check("nor does a row with no price", RowYield(setmetatable({ priceable = false }, { __index = analyses[1] })) == nil)

analyses[1] = setmetatable({ recipeID = 6, yield = 1 }, { __index = analyses[1] })
list.opts.onClick(analyses[1], 1, "LeftButton")
local still = false
for _, label in ipairs(labels) do
    if tostring(label.text or ""):find(" x%d+$") then still = true end
end
check("one a craft shows no x", not still)

print("\nthe row menu sets Keep in Stock")
local RowMenu = ns.ProfitTab.RowMenu
local oldStock = ns.StockBox
local openedFor
ns.StockBox = { Open = function(_, itemID) openedFor = itemID end }
local lines = RowMenu({ recipeID = 1, name = "Runecloth Bag", outputItemID = 100 })
check("Queue One stays first", lines[1].text == "Queue One")
check("Set Keep in Stock comes next", lines[2] and lines[2].text == "Set Keep in Stock")
lines[2].run()
check("it opens the box for the item", openedFor == 100)
local enchant = RowMenu({ recipeID = 2, name = "Enchant Bracer" })
local offered = false
for _, line in ipairs(enchant) do if line.text == "Set Keep in Stock" then offered = true end end
check("a craft with nothing to hold has no Set Keep in Stock", not offered)
ns.StockBox = oldStock

print("\nlists that read faster: 7 Days, the sell bar, the cards")
do
    local ProfitTab = ns.ProfitTab
    local oldSeries, oldTime = ns.PriceGraph.Series, time
    local readings = {}
    ns.PriceGraph.Series = function(itemID) return readings[itemID] or {} end
    readings[100] = { { t = 0, p = 100 }, { t = 3600, p = 110 }, { t = 7200, p = 150 } }
    readings[200] = { { t = 0, p = 300 }, { t = 7200, p = 200 } }
    readings[300] = { { t = 0, p = 300 } }
    local up = ProfitTab.TrendFor(100)
    check("a price that rose goes up", up and up.way == "up")
    check("its line starts low and ends high", up and up.shape[1] == 0 and up.shape[#up.shape] == 1)
    check("a price that fell goes down", ProfitTab.TrendFor(200).way == "down")
    check("one reading draws no line", ProfitTab.TrendFor(300) == nil)
    readings[100] = { { t = 0, p = 150 }, { t = 7200, p = 100 } }
    check("kept until a price changes", ProfitTab.TrendFor(100).way == "up")
    ns.Prices.changes = (ns.Prices.changes or 0) + 1
    check("and read again once one does", ProfitTab.TrendFor(100).way == "down")

    -- How fast it sells: a bar under DEMAND, a third for Low, full for High.
    local bars = {}
    local oldBar = ns.Theme.CreateBar
    ns.Theme.CreateBar = function()
        local bar = { Set = function(self, fraction, color) self.fraction, self.color = fraction, color end,
            SetPoint = function() end }
        bars[#bars + 1] = bar
        return bar
    end
    local oldDemand = ns.Demand
    ns.Demand = {
        Get = function() return { level = "high" } end,
        Label = function() return "High" end,
        Color = function() return "profit" end,
        Rank = function() return 3.4 end,
    }
    local sellRow = Stub()
    list.opts.createRow(sellRow)
    list.opts.updateRow(sellRow, analyses[1])
    check("a craft that sells fast fills its bar", sellRow.demandBar and sellRow.demandBar.fraction == 1)
    check("in the demand's own colour", sellRow.demandBar.color == "profit")
    ns.Demand = oldDemand
    ns.Theme.CreateBar = oldBar

    -- The three cards: the best each, how many pay, how old the prices are.
    local oldGetAll, oldLast = ns.Recipes.GetAll, ns.Prices.GetLastScan
    ns.Recipes.GetAll = function()
        return { [1] = { outputItemID = 100 }, [2] = { outputItemID = 200 }, [3] = { outputItemID = 300 } }
    end
    ns.Prices.GetLastScan = function() return time() - 720 end
    ProfitTab.UpdateCards({
        { name = "Runecloth Bag", outputItemID = 100, priceable = true, profit = 8329, profitPerUnit = 8329 },
        { name = "Truefaith Gloves", outputItemID = 101, priceable = true, profit = 131750, profitPerUnit = 131750 },
        { name = "Rough Stone", outputItemID = 102, priceable = true, profit = -20 },
    })
    local function Shown(text)
        for _, label in ipairs(labels) do if label.text == text then return true end end
        return false
    end
    check("Best Right Now names the craft that pays most each", Shown("Truefaith Gloves"))
    check("Crafts That Pay counts the ones that pay", Shown("2"))
    check("of every craft in view", Shown("of 3"))
    check("Prices Read says how long ago", Shown("1h ago"))
    -- The list leaves out crafts of a dropped profession, ignored ones and,
    -- with the switch on, camp crafts, so the count does too.
    local oldDropped, oldIgnored = ns.Recipes.IsDropped, ns.Profit.IsIgnored
    local oldCamp, oldHides = ns.Profit.NeedsCamp, ns.Profit.HidesCamp
    ns.Recipes.GetAll = function()
        local all = {}
        for id = 1, 7 do all[id] = { outputItemID = id * 100 } end
        return all
    end
    ns.Recipes.IsDropped = function(_, recipe) return recipe.outputItemID == 500 end
    ns.Profit.IsIgnored = function(_, recipeID) return recipeID == 6 end
    ns.Profit.NeedsCamp = function(recipeID) return recipeID == 7 end
    ns.Profit.HidesCamp = function() return true end
    checkboxes["All Characters:"](false)
    ProfitTab.UpdateCards({})
    check("of only the crafts the list can show", Shown("of 4"))
    ns.Profit.HidesCamp = function() return false end
    ProfitTab.UpdateCards({})
    check("camp crafts count while they show", Shown("of 5"))
    ns.Recipes.IsDropped, ns.Profit.IsIgnored = oldDropped, oldIgnored
    ns.Profit.NeedsCamp, ns.Profit.HidesCamp = oldCamp, oldHides
    checkboxes["All Characters:"](true)
    ProfitTab.UpdateCards({})
    check("with nothing listed, the best is a dash", Shown("--"))
    ns.Recipes.GetAll, ns.Prices.GetLastScan = oldGetAll, oldLast
    ns.PriceGraph.Series, time = oldSeries, oldTime
end
