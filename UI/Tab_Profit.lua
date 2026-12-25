-- Blackthornes Tradeskills -- UI/Tab_Profit.lua
-- The headline table: what is worth making, and why.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

-- Headings and tab words in Title Case under the glass look (Core/Util.lua).
local function Titled(text)
    local fn = ns.Util and ns.Util.Titled
    if fn then return fn(text) end
    return text
end

local Theme = ns.Theme
local Widgets = ns.Widgets
local Util = ns.Util
-- Costliest material first; a list as it came when Util is not loaded.
local function CostliestFirst(list)
    if Util.CostliestFirst then return Util.CostliestFirst(list) end
    return list
end

local UI = ns.UI

local ROW_HEIGHT = 22
local DETAIL_WIDTH = 300
-- The narrowest the filter row's search box and Profit: choice get when a
-- longer language needs the room (FitToolbar).
local SEARCH_MIN, METHOD_MIN = 90, 140
-- The filter row's profession and Profit: boxes at their full width, and
-- how tall each of its lines stands with the gap between two.
local PROFESSION_WIDTH, METHOD_WIDTH = 150, 170
local TOOLBAR_LINE, TOOLBAR_GAP = 24, 6
-- The guildmates line: its label, then one row of names.
local CRAFTERS_HEIGHT = 32

-- The detail pane's summary lines: materials, prices, cut, profit.
local SUMMARY_ROW_HEIGHT = 17

-- Room at the left of every row for the skill-up star. Always reserved, shown
-- or not, so the craft names stay in one straight line down the list -- names
-- that shuffle sideways as the marks come and go are worse than the gap.
local MARK_GUTTER = 16

-- The made item's icon, between the star and the name.
local ICON_SIZE = 16
local ICON_GUTTER = ICON_SIZE + 4

-- The 7 Days line: at most this many steps, this tall.
local TREND_POINTS = 12
local TREND_HEIGHT = 10

-- The three cards over the list.
local CARDS_HEIGHT = 44
local CARD_GAP = 8

-- The columns, measured from the right edge of the list and laid out right
-- to left. Money sits to the right, so its coins line up down the column;
-- everything else is centred under its heading. `width` is the least each
-- gets: Widgets.FitColumns widens it to fit the heading and a full amount.
-- WHO only earns its space when more than one character is in play, so it
-- is hidden otherwise and the craft name takes the room back.
local COLUMNS = {
    { key = "age",    label = L["AGE"],    width = 40, justify = "CENTER" },
    { key = "posted", label = L["STOCK"],  width = 44, justify = "CENTER" },
    -- How well it sells (Logic/Demand.lua), beside what you already hold:
    -- together they say whether to make more.
    { key = "demand", label = L["DEMAND"], width = 50, justify = "CENTER" },
    { key = "make",   label = L["MAKE"],   width = 40, justify = "CENTER" },
    { key = "who",    label = L["WHO"],    width = 96, justify = "CENTER", accountWideOnly = true },
    { key = "margin", label = L["MARGIN"], width = 46, justify = "CENTER" },
    -- Which way the profit is for (AH, Vendor, DE), when the list is
    -- ranked by whichever pays most. Ranked by one way, it says nothing.
    { key = "via",    label = L["VIA"],    width = 44, justify = "CENTER", bestOnly = true },
    -- How long one takes, sub-crafts included (asked 2026-10-09), and what
    -- it makes a day at the rate it sells (A DAY, 2026-10-16, in place of
    -- GOLD/HR). Shown with the "Per day" tick box. The key stays "perHour"
    -- so the saved column choices still find it.
    { key = "time",    label = L["TIME"],    width = 44, justify = "CENTER", perHourOnly = true },
    { key = "perHour", label = L["A DAY"],   width = 74, money = true, perHourOnly = true },
    -- Gold an hour by the best plan, buying the parts or making them
    -- (Logic/HourPlans.lua). Shown with "Gold an Hour:" ticked.
    { key = "goldHour", label = L["GOLD/HR"], width = 74, money = true, goldHourOnly = true },
    { key = "profit", label = L["PROFIT"], width = 74, money = true },
    -- Beside SELLS so the two read against each other. Only shown when
    -- something in the list can be disenchanted.
    { key = "disenchant", label = L["DISENCHANT"], width = 62, money = true, disenchantOnly = true },
    { key = "sells",  label = L["SELLS"],  width = 70, money = true },
    { key = "cost",   label = L["COST"],   width = 70, money = true },
    -- A small line of the price over the last 7 days (ts-improve-6), beside
    -- the name: green when it rose, red when it fell.
    { key = "trend",  label = L["7 DAYS"], width = 56, justify = "CENTER" },
}

-- Any column but the craft's name can be hidden as well (UI/Columns.lua).
ns.Columns:Register("profit", L["Profit"], COLUMNS)

local MARGIN_COLUMN, SELLS_COLUMN
for _, column in ipairs(COLUMNS) do
    if column.key == "margin" then MARGIN_COLUMN = column end
    if column.key == "sells" then SELLS_COLUMN = column end
end

-- Bumped whenever the visible column set changes, so recycled rows know to
-- re-anchor rather than keeping a stale layout.
local layoutVersion = 1

-- Forward declaration: defined below, used by the toolbar built after it.
local ApplyHeadingLayout

-- Defined with the cells below, used by the rows.
local UpdateTimeCells

local state = {
    search = "",
    accountWide = false,
    showDisenchant = false,
    ignorePostLimit = false,
    profession = nil,
    craftableOnly = false,
    includeUnpriceable = false,
    sortBy = "profit",
    selected = nil,
}

local widgets = {}

-- The row's menu (a right-click, the house kit, 2026-10-29): queue one
-- first, as the right-click did, then search the auction house.
local function RowMenu(analysis)
    local lines = {
        { text = L["Queue One"], run = function()
            ns.Queue:Add(analysis.recipeID, 1)
            ns.Print(L.Format("queued 1x %s", analysis.name or L["craft"]))
            if ns.Demand then ns.Demand:WarnIfLow(analysis.outputItemID, analysis.name) end
        end },
    }
    -- The Keep in Stock box (UI/StockBox.lua, 2026-11-17).
    if analysis.outputItemID and ns.StockBox then
        lines[#lines + 1] = { text = L["Set Keep in Stock"], run = function()
            ns.StockBox:Open(analysis.outputItemID, analysis.name)
        end }
    end
    if analysis.outputItemID and ns.Scanner and ns.Scanner.isAuctionHouseOpen then
        lines[#lines + 1] = { text = L["Search the Auction House"], run = function()
            ns.UI:SearchAuctionHouse(analysis.outputItemID)
        end }
    end
    return lines
end

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------

--- What the profit is for: Settings' "profitBy", "best" unless picked.
local function Method()
    return ns.Profit.GetMethod and ns.Profit:GetMethod() or nil
end

-- With every column on (Per day ticked, All characters, disenchants) the
-- columns can take more room than the list has and run over the craft names
-- and each other. Then the ones read least are set aside for as long as it
-- lasts, least needed first, so the name keeps NAME_MIN. Nothing saved: they
-- come back once there is room. COST, SELLS, PROFIT, TIME and A DAY stay.
local NAME_MIN = 160
local SQUEEZE_ORDER = { "trend", "age", "via", "make", "posted", "demand", "margin", "disenchant", "who" }
local squeezed = {}
local squeezedKey = ""

-- The sideways bar under the list (an outside idea rebuilt, 2026-12-17):
-- when the ticked columns don't all fit, it steps through them so every one
-- can be reached. Left alone, the list is drawn as above. Moved, the
-- columns left of the one it points at are off to the side, that one always
-- shows, and the rest are set aside by the same order if they still don't
-- fit. The craft names stay where they are. `at` is nil until it is moved.
local scrolledOff = {}
local sideways = { at = nil, home = 1, high = 1, strip = "" }

--- The list's own rules for a column, before any is set aside for room.
local function ColumnWanted(column)
    if column.accountWideOnly then return state.accountWide end
    if column.bestOnly then
        local method = Method()
        return method == "best" or method == "vendordisenchant"
    end
    if column.disenchantOnly then return state.showDisenchant end
    if column.perHourOnly then return ns.Config:Get("profitShowsPerHour") == true end
    if column.goldHourOnly then return ns.HourPlans ~= nil and ns.HourPlans:IsOn() end
    return true
end

local function IsColumnVisible(column)
    if not ns.Columns:Shown("profit", column) then return false end
    if squeezed[column.key] or scrolledOff[column.key] then return false end
    return ColumnWanted(column)
end

--- Position the numeric columns and give the craft name whatever is left.
local function ApplyRowLayout(row)
    local offset = -8

    for _, column in ipairs(COLUMNS) do
        local cell = row.cells[column.key]

        if IsColumnVisible(column) then
            cell:SetPoint("RIGHT", row, "RIGHT", offset, 0)
            cell:SetWidth(column.width)
            cell:Show()
            offset = offset - column.width - 6
        else
            cell:Hide()
        end
    end

    row.name:SetPoint("RIGHT", row, "RIGHT", offset - 4, 0)

    -- The margin's bar sits centred under its number.
    row.marginBar:SetPoint("TOP", row.cells.margin, "BOTTOM", 0, -1)
    -- So does how well it sells, under DEMAND.
    if row.demandBar then row.demandBar:SetPoint("TOP", row.cells.demand, "BOTTOM", 0, -1) end
    -- The 7 Days line fills its cell, a little in from each side.
    if row.spark then
        row.spark:ClearAllPoints()
        row.spark:SetPoint("LEFT", row.cells.trend, "LEFT", 4, -TREND_HEIGHT / 2)
        row.spark:SetPoint("RIGHT", row.cells.trend, "RIGHT", -4, 0)
        row.spark:SetHeight(TREND_HEIGHT)
        row.spark:SetShown(row.cells.trend:IsShown())
        row.spark.key = false
    end

    row.layoutVersion = layoutVersion
    row.columnsVersion = ns.Columns.version
end

--------------------------------------------------------------------------------
-- 7 Days: a small line of the price (the owner said build it, 2026-11-26)
--------------------------------------------------------------------------------


-- An item's line, kept until a price changes or the hour turns, so a row
-- redrawn with the same numbers draws nothing new.
local trendKept = {}

--- An item's price over the last 7 days, in at most TREND_POINTS steps,
--- each 0 to 1 from its lowest to its highest, and which way it went
--- ("up", "down" or "flat"). nil with under two readings.
local function TrendFor(itemID)
    if not itemID then return nil end
    local stamp = tostring(ns.Prices and ns.Prices.changes or 0) .. ":" .. math.floor(time() / 3600)
    local kept = trendKept[itemID]
    if kept and kept.stamp == stamp then return kept.trend end

    local trend
    local graph = ns.PriceGraph
    local ok, points = false, nil
    if graph and graph.Series then ok, points = pcall(graph.Series, itemID, "week") end
    if ok and type(points) == "table" and #points >= 2 then
        -- Bucketed by time into even steps, each the average of its readings.
        local first, last = points[1].t, points[#points].t
        local span = math.max(1, last - first)
        local sums, counts = {}, {}
        for _, point in ipairs(points) do
            local step = math.min(TREND_POINTS, math.floor((point.t - first) / span * (TREND_POINTS - 1)) + 1)
            sums[step] = (sums[step] or 0) + point.p
            counts[step] = (counts[step] or 0) + 1
        end
        local values = {}
        for step = 1, TREND_POINTS do
            if counts[step] then values[#values + 1] = sums[step] / counts[step] end
        end
        if #values >= 2 then
            local low, high = math.huge, -math.huge
            for _, value in ipairs(values) do
                low, high = math.min(low, value), math.max(high, value)
            end
            local shape = {}
            for index, value in ipairs(values) do
                shape[index] = high > low and (value - low) / (high - low) or 0.5
            end
            local change = (values[#values] - values[1]) / math.max(1, values[1])
            trend = {
                shape = shape,
                change = change,
                way = change > 0.02 and "up" or change < -0.02 and "down" or "flat",
            }
        end
    end
    trendKept[itemID] = { stamp = stamp, trend = trend }
    return trend
end

--- Draw an item's 7 Days line in a row's cell; the row keeps what it drew,
--- so the same line is never drawn twice.
local function DrawTrend(row, analysis, shown)
    local spark = row.spark
    if not spark then return end
    local trend = shown and TrendFor(analysis.outputItemID) or nil
    local key = trend and (tostring(analysis.outputItemID) .. ":" .. table.concat(trend.shape, ",")) or nil
    if key == spark.key then return end
    spark.key = key
    for _, line in ipairs(spark.lines) do line:Hide() end
    row.cells.trend:SetText(trend and "" or "--")
    row.cells.trend:SetTextColor(Theme.Unpack("dim"))
    if not trend or type(spark.CreateLine) ~= "function" then return end

    local color = trend.way == "up" and "profit" or trend.way == "down" and "loss" or "muted"
    local width = (spark.GetWidth and spark:GetWidth()) or 48
    if type(width) ~= "number" or width <= 0 then width = 48 end
    local count = #trend.shape
    for index = 1, count - 1 do
        local line = spark.lines[index]
        if not line then
            line = spark:CreateLine(nil, "ARTWORK")
            line:SetThickness(1.2)
            spark.lines[index] = line
        end
        local x1 = (index - 1) / (count - 1) * width
        local x2 = index / (count - 1) * width
        line:SetStartPoint("BOTTOMLEFT", spark, x1, trend.shape[index] * TREND_HEIGHT)
        line:SetEndPoint("BOTTOMLEFT", spark, x2, trend.shape[index + 1] * TREND_HEIGHT)
        line:SetColorTexture(Theme.Unpack(color))
        line:Show()
    end
end

--- What the How This Profit Adds Up card opens beside: the main window
--- while it shows, else `fallback`.
local function CardAnchor(fallback)
    local window = _G.BlackthornesTSWindow
    if window and window.IsShown and window:IsShown() then return window end
    return fallback
end

local function CreateRow(row)
    row.mark = Theme.CreateMark(row)
    row.mark:SetPoint("LEFT", 7, 0)

    row.icon = Theme.CreateItemIcon(row, ICON_SIZE)
    row.icon:SetPoint("LEFT", 8 + MARK_GUTTER, 0)

    row.name = Theme.CreateLabel(row, "small", "text")
    row.name:SetPoint("LEFT", 8 + MARK_GUTTER + ICON_GUTTER, 0)

    row.cells = {}
    for _, column in ipairs(COLUMNS) do
        row.cells[column.key] = Theme.CreateLabel(row, "small", "text", column.justify or "RIGHT")
    end

    row.marginBar = Theme.CreateBar(row, 40, 2)
    row.demandBar = Theme.CreateBar(row, 40, 2)
    row.spark = CreateFrame("Frame", nil, row)
    row.spark.lines = {}

    -- Hovering the profit says a click shows how it adds up (UI/ProfitCard.lua).
    -- Clicks still reach the row, which opens the card when over the profit.
    row.profitHover = CreateFrame("Frame", nil, row)
    row.profitHover:SetAllPoints(row.cells.profit)
    row.profitHover:EnableMouse(true)
    if row.profitHover.SetMouseClickEnabled then row.profitHover:SetMouseClickEnabled(false) end
    row.profitHover:SetScript("OnEnter", function()
        local enter = row:GetScript("OnEnter")
        if enter then enter(row) end
        if row.data and row.data.priceable and ns.ProfitCard and GameTooltip:IsShown() then
            ns.ProfitCard.AddHint(GameTooltip)
            GameTooltip:Show()
        end
    end)
    row.profitHover:SetScript("OnLeave", function()
        GameTooltip:Hide()
        local script = row:GetScript(row:IsMouseOver() and "OnEnter" or "OnLeave")
        if script then script(row) end
    end)

    ApplyRowLayout(row)
end

-- Item data arrives from the server on its own schedule, so the first pass
-- over a recipe whose output is not cached yet gets no colour back. Those rows
-- are drawn in the plain text colour and remembered here; GET_ITEM_INFO_RECEIVED
-- redraws them once the client has the item.
local awaitingItemData = false

--- Colour a craft's name by the rarity of the item it makes.
--
-- Rarity is what tells the player whether a craft is worth making at all, so it
-- is on every row, including ones that cannot be made or priced right now.
local function ApplyNameColor(row, analysis)
    local r, g, b = Util.GetItemQualityColor(analysis.outputItemID)

    if r then
        row.name:SetTextColor(r, g, b)
        return
    end

    row.name:SetTextColor(Theme.Unpack("text"))
    if analysis.outputItemID then awaitingItemData = true end
end

--- How many of this craft the materials on hand cover.
--
-- This column exists because the name no longer carries it: greying the name
-- out was the old "you are short of materials", and it drowned out rarity.
local function UpdateMakeCell(cells, analysis)
    -- A craft with a wait makes 1 when ready, 0 while it waits.
    local craftable = ns.Profit.MakeNow and ns.Profit.MakeNow(analysis) or analysis.craftableNow or 0

    if craftable > 0 then
        cells.make:SetText(tostring(craftable))
        cells.make:SetTextColor(Theme.Unpack("text"))
    else
        cells.make:SetText("0")
        cells.make:SetTextColor(Theme.Unpack("loss"))
    end
end

--- What the craft is worth disenchanted. Green when that beats selling it,
--- so the rows where it does stand out down the column.
local function UpdateDisenchantCell(cells, analysis)
    local cell = cells.disenchant

    if analysis.disenchantValue then
        Theme.SetMoneyText(cell, analysis.disenchantValue, { short = true })
        cell:SetTextColor(Theme.Unpack(analysis.disenchantBeatsSale and "profit" or "muted"))
    elseif analysis.disenchantable then
        cell:SetText(L["no price"])
        cell:SetTextColor(Theme.Unpack("dim"))
    else
        cell:SetText("")
    end
end

--- How many a day A DAY counts on, in words: "About 4 sell a day.", or
--- "You keep 2 listed, so it counts 2." when Keep in stock caps it.
local function PerDayNote(analysis)
    local sells = analysis.perDaySells or 0
    local count = sells >= 10 and ("%d"):format(math.floor(sells + 0.5))
        or ("%.1f"):format(sells):gsub("%.0$", "")
    if analysis.perDayCapped then
        return L.Format("You keep %s listed, so it counts %s a day.", count, count)
    end
    return L.Format("About %s sell a day.", count)
end

--- How long the craft takes, and what it makes a day at the rate it sells.
--- The time is "?" until a cast of every craft in it has been seen or the
--- game says how long it is, and "--" for a recipe the character playing
--- does not know. A day is "--" without a sales estimate.
function UpdateTimeCells(cells, analysis)
    local plans = analysis.hourPlans
    local perHour = plans and plans.best and plans.best.perHour
    if type(rawget(cells, "goldHour")) == "table" then
        if perHour then
            Theme.SetMoneyText(cells.goldHour, perHour, { short = true })
            cells.goldHour:SetTextColor(Theme.ProfitColor(perHour))
        else
            cells.goldHour:SetText("--")
            cells.goldHour:SetTextColor(Theme.Unpack("dim"))
        end
    end
    if analysis.perDay then
        Theme.SetMoneyText(cells.perHour, analysis.perDay, { short = true })
        cells.perHour:SetTextColor(Theme.ProfitColor(analysis.perDay))
    else
        cells.perHour:SetText("--")
        cells.perHour:SetTextColor(Theme.Unpack("dim"))
    end

    local CraftTime = ns.CraftTime
    if not CraftTime then
        cells.time:SetText("")
        return
    end

    if analysis.knownByMe == false then
        cells.time:SetText("--")
        cells.time:SetTextColor(Theme.Unpack("dim"))
        return
    end

    local seconds = analysis.timeSeconds or analysis.craftSeconds
    cells.time:SetText(CraftTime.Format(seconds))
    cells.time:SetTextColor(Theme.Unpack(seconds and "muted" or "dim"))
end

--- The time line on a row's tooltip: how long it takes, what is in that
--- time, and what it makes an hour.
local function AddTimeLines(analysis)
    local CraftTime = ns.CraftTime
    if not CraftTime or not GameTooltip:IsShown() then return end

    local timing = analysis.craftTime
    local seconds = analysis.timeSeconds or analysis.craftSeconds
    if not timing then return end

    local r, g, b = 0.7, 0.7, 0.7
    if not seconds then
        GameTooltip:AddLine(L["Make one to learn how long it takes."], r, g, b, true)
        GameTooltip:Show()
        return
    end

    local parts = {}
    if (timing.casts or 1) > 1 + 1e-6 then parts[#parts + 1] = L["sub-crafts included"] end
    if analysis.via == "disenchant" and analysis.timeSeconds then parts[#parts + 1] = L["and disenchanting"] end
    local note = #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or ""

    GameTooltip:AddDoubleLine(L["Craft time"] .. note, CraftTime.Format(seconds), r, g, b, 1, 1, 1)
    GameTooltip:Show()
end

--- The A DAY line on a row's tooltip: what it makes a day and how many
--- that counts on selling.
local function AddPerDayLine(analysis)
    if not analysis.perDay or not GameTooltip:IsShown() then return end
    local r, g, b = 0.7, 0.7, 0.7
    local vr, vg, vb = Theme.Unpack(analysis.perDay >= 0 and "profit" or "loss")
    GameTooltip:AddDoubleLine(L["Profit a day"],
        Util.FormatMoney(analysis.perDay, { noColor = true, short = true }), r, g, b, vr, vg, vb)
    GameTooltip:AddLine(PerDayNote(analysis), r, g, b, true)
    GameTooltip:Show()
end

--- A craft with a wait: how often it can be made, what A DAY counts, and
--- Ready or the time left (Profit.CooldownLines). With Gold an Hour ticked,
--- why GOLD/HR shows --.
local function AddCooldownLines(analysis)
    if type(analysis.cooldown) ~= "table" or not ns.Profit.CooldownLines or not GameTooltip:IsShown() then return end
    local r, g, b = 0.7, 0.7, 0.7
    for _, line in ipairs(ns.Profit.CooldownLines(analysis, state.accountWide, analysis.perDay ~= nil)) do
        if line.ready then
            GameTooltip:AddLine(line.text, Theme.Unpack("profit"))
        else
            GameTooltip:AddLine(line.text, r, g, b, true)
        end
    end
    if state.goldHour then
        GameTooltip:AddLine(L["It has a wait, so gold an hour doesn't count it."], r, g, b, true)
    end
    GameTooltip:Show()
end

--- What the STOCK column's "0/3" means (a player asked, the owner said yes,
--- 2026-10-22): how many you have, and how many you keep and why.
--- A price for one item, with " x2" after it when one craft makes more,
--- so the profit (for the whole craft) adds up.
local function WithYield(text, yield)
    if type(yield) == "number" and yield > 1 then
        return text .. " x" .. ns.Profit.YieldText(yield)
    end
    return text
end

--- SELLS: the price of one, then "x1.5" when one craft makes more, as the
--- craft's pane says it (the owner, 2026-12-22). The coins give way first.
local function YieldMark(analysis)
    local mark = WithYield("", analysis.yield)
    if mark == "" then return nil end
    return ("|c%s%s|r"):format(ns.COLORS.muted, mark:sub(2))
end

--- SELLS holds a whole amount with the longest "x1.5" listed after it, and
--- is no wider when every craft makes one. True when its width changed.
local function FitSells(...)
    if not (Widgets.FitColumns and Widgets.MONEY_SAMPLE) then return false end
    local longest = ""
    for _, rows in ipairs({ ... }) do
        for _, analysis in ipairs(rows) do
            local mark = analysis.priceable and YieldMark(analysis)
            if mark and #mark > #longest then longest = mark end
        end
    end
    local sample = longest ~= "" and (Widgets.MONEY_SAMPLE .. " " .. longest) or nil
    if sample == SELLS_COLUMN.sample then return false end
    SELLS_COLUMN.sample = sample
    local before = SELLS_COLUMN.width
    Widgets.FitColumns({ SELLS_COLUMN })
    return SELLS_COLUMN.width ~= before
end

local function StockLine(analysis)
    local stock = analysis.stock or 0
    if analysis.postLimit and analysis.postLimit > 0 then
        return L.Format("You have %d. You keep %d (Keep in Stock).", stock, analysis.postLimit)
    elseif analysis.learnedLimit then
        return L.Format("You have %d. You keep %d (learned from your sales).", stock, analysis.learnedLimit)
    end
end

--- The STOCK cell's words and colour. A number you typed shows as "2/5".
--- One learned from your sales shows as "0/~3" in a quieter colour, so the
--- two kinds read apart (a player asked, the owner said yes, 2026-12-09).
local function StockCell(analysis)
    local stock = analysis.stock or 0
    if analysis.postLimit and analysis.postLimit > 0 then
        return ("%d/%d"):format(stock, analysis.postLimit), analysis.atPostLimit and "warn" or "muted"
    elseif analysis.learnedLimit then
        return ("%d/~%d"):format(stock, analysis.learnedLimit), "dim"
    elseif stock > 0 then
        return tostring(stock), "muted"
    end
    return ""
end

local function AddStockLine(analysis)
    local text = StockLine(analysis)
    if not text or not GameTooltip:IsShown() then return end
    local r, g, b = 0.7, 0.7, 0.7
    GameTooltip:AddLine(text, r, g, b, true)
    GameTooltip:Show()
end

--- Say so on the row's tooltip when disenchanting pays more than selling.
local function AddDisenchantLine(analysis)
    if not analysis.disenchantBeatsSale or not GameTooltip:IsShown() then return end

    GameTooltip:AddLine(L.Format("Disenchanting it is worth %s more than selling it.",
        Util.FormatMoney(analysis.disenchantValue - (analysis.unitRevenue or 0), { noColor = true })),
        0.35, 0.85, 0.45, true)
    GameTooltip:Show()
end

--- What the craft makes each way it can be turned into gold, the one the
--- profit is for in gold. Returns whether it added anything.
local function AddWaysLines(analysis)
    if not ns.Profit.DescribeWays or not GameTooltip:IsShown() then return false end

    local lines = ns.Profit:DescribeWays(analysis)
    if #lines == 0 then return false end

    GameTooltip:AddLine(" ")
    for _, line in ipairs(lines) do
        local label = line.label .. (line.note and (" (" .. line.note .. ")") or "")
        local r, g, b = 0.7, 0.7, 0.7
        if line.chosen then r, g, b = Theme.Unpack("accent") end
        local vr, vg, vb = Theme.Unpack(line.profit >= 0 and "profit" or "loss")
        GameTooltip:AddDoubleLine(label, Util.FormatMoney(line.profit, { noColor = true }),
            r, g, b, vr, vg, vb)
    end
    GameTooltip:Show()
    return true
end

--- How many one craft makes, when it is more than one: the "x1.5" after the
--- price under SELLS, in words.
local function AddYieldLine(analysis)
    local yield = analysis.yield
    if not analysis.priceable or type(yield) ~= "number" or yield <= 1 or not GameTooltip:IsShown() then return end

    GameTooltip:AddLine(L.Format("Each craft makes %s.", ns.Profit.YieldText(yield)), 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end

--- The full name of who can make it, for the WHO column's tooltip.
local function AddOwnerLine(analysis)
    if not state.accountWide or not analysis.ownerName or not GameTooltip:IsShown() then return end

    GameTooltip:AddLine(L.Format("Crafted by %s", analysis.ownerName), 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

--- A cell's text, or its short form when the full one runs past the cell.
--- Measured, so a narrow column never ends in "..." on a wide font.
local function SetFitted(cell, text, short)
    cell:SetText(text)
    if not short then return end

    local ok, width = pcall(cell.GetStringWidth, cell)
    local room = cell:GetWidth()
    if ok and type(width) == "number" and type(room) == "number" and room > 0 and width > room then
        cell:SetText(short)
    end
end

--- A cell's words whole, never "..." (a player's screenshot, 2026-12-18:
--- a roll craft's "+24s to ..."): the first of `texts` that fits on one
--- line, else the last wrapped a size smaller, and the row grows to hold it
--- (Theme.SetRowName). The row's next fill puts the cell back (OneLine).
local function WrapToFit(cell, texts)
    local chosen = Theme.FitText(cell, texts)
    if not (Theme.TextWidth and Theme.SetRowName) then return end
    -- A column turned off or scrolled aside must not make its row taller.
    if cell.IsShown and not cell:IsShown() then return end
    local width, room = Theme.TextWidth(cell), cell:GetWidth()
    if type(width) ~= "number" or type(room) ~= "number" or room <= 0 or width <= room then return end
    Theme.SetRowName(cell, chosen)
    cell.wrapped = true
    -- Smaller words that fit on one line leave the row its own height.
    local small = Theme.TextWidth(cell)
    if type(small) == "number" and small <= room then
        pcall(cell.SetWordWrap, cell, false)
        pcall(cell.SetHeight, cell, 0)
        cell.rowNeed, cell.rowNeedText = nil, nil
    end
end

--- A cell WrapToFit wrapped, back on one line in its own size, for a row
--- used again.
local function OneLine(cell)
    if not rawget(cell, "wrapped") then return end
    cell.wrapped = nil
    pcall(cell.SetFont, cell, Theme.Font(), Theme.sizes.small, "")
    pcall(cell.SetWordWrap, cell, false)
    pcall(cell.SetHeight, cell, 0)
    cell.rowNeed, cell.rowNeedText = nil, nil
end

-- The heading over the crafts that almost pay (Profit.AlmostPays), a row of
-- the list with words alone on it.
local NEAR_HEADING = { heading = true }
-- At most this many of them.
local NEAR_MOST = 8

local function IsHeading(entry)
    return entry == NEAR_HEADING
end

--- Turn a row into the heading, or back into a craft's row.
local function ShowHeading(row, on)
    if (rawget(row, "headed") == true) == on then return end
    row.headed = on
    if on and not rawget(row, "heading") then
        row.heading = Theme.CreateLabel(row, "small", "accent")
        row.heading:SetPoint("LEFT", 8 + MARK_GUTTER, 0)
        row.heading:SetText(L["Almost There"])
    end
    row.heading:SetShown(on)
    row.icon:SetShown(not on)
    if not on then return end
    row.name:SetText("")
    for _, cell in pairs(row.cells) do
        OneLine(cell)
        cell:SetText("")
    end
    row.marginBar:Set(nil)
    row.demandBar:Set(nil)
    Theme.SetMark(row.mark, nil)
    -- Takes the week's line off, and has the next craft draw its own.
    DrawTrend(row, NEAR_HEADING, false)
    row.cells.trend:SetText("")
    if row.spark then row.spark.key = false end
end

local function UpdateRow(row, analysis)
    ShowHeading(row, IsHeading(analysis))
    if IsHeading(analysis) then return end

    -- Rows are recycled, so one built under a different column set has to
    -- be re-anchored before it is filled.
    if row.layoutVersion ~= layoutVersion or row.columnsVersion ~= ns.Columns.version then
        ApplyRowLayout(row)
    end
    OneLine(row.cells.sells)
    OneLine(row.cells.profit)

    -- Gear another of your characters would wear, from Blackthornes
    -- Equipment (Logic/Upgrades.lua).
    local name = analysis.name or L.Format("recipe %s", analysis.recipeID)
    if ns.Upgrades and ns.Upgrades.WithAltText then name = ns.Upgrades:WithAltText(name, analysis.outputItemID) end
    -- A craft with a wait: Ready, or the time left (Profit.WithCooldownMark).
    if ns.Profit.WithCooldownMark then name = ns.Profit.WithCooldownMark(name, analysis, state.accountWide) end
    Theme.SetRowName(row.name, name)
    Theme.SetItemIcon(row.icon, analysis.outputItemID)
    row.marginBar:Set(nil)
    DrawTrend(row, analysis, row.cells.trend:IsShown())

    local cells = row.cells

    -- All three hold whatever the row's price data looks like, so they are
    -- filled before the unpriceable case takes its early exit.
    ApplyNameColor(row, analysis)
    UpdateMakeCell(cells, analysis)
    UpdateDisenchantCell(cells, analysis)

    -- The star: this craft raises your skill AND turns a profit. Set from
    -- analysis.recommended rather than from the tier alone, so an orange
    -- recipe that loses gold is not recommended by the back door.
    Theme.SetMark(row.mark, analysis.recommended
        and analysis.skillUp and analysis.skillUp.tier or nil)

    -- Only meaningful when several characters are in play.
    if state.accountWide then
        -- The whole name, wrapped smaller when it is long (never shortened).
        Theme.SetRowName(cells.who, analysis.ownerShortName or analysis.ownerName or "")
        cells.who:SetTextColor(Theme.Unpack(analysis.isMine and "accent" or "muted"))
    else
        cells.who:SetText("")
    end

    -- Shown on unpriced rows too: what sold needs no price.
    local reading = ns.Demand and ns.Demand:Get(analysis.outputItemID)
    if reading then
        cells.demand:SetText(ns.Demand:Label(reading))
        cells.demand:SetTextColor(Theme.Unpack(ns.Demand:Color(reading)))
        -- A small bar for how fast it sells: a third for Low, full for High.
        local rank = ns.Demand.Rank and ns.Demand:Rank(reading) or 0
        row.demandBar:Set(cells.demand:IsShown() and rank > 0 and math.min(1, math.floor(rank) / 3) or nil,
            ns.Demand:Color(reading))
    else
        cells.demand:SetText("--")
        cells.demand:SetTextColor(Theme.Unpack("dim"))
        row.demandBar:Set(nil)
    end

    -- Everything you already hold: listed, plus bags and bank.
    local stockText, stockColor = StockCell(analysis)
    cells.posted:SetText(stockText)
    if stockColor then cells.posted:SetTextColor(Theme.Unpack(stockColor)) end

    -- The time needs no price, so it shows on unpriced rows too.
    UpdateTimeCells(cells, analysis)

    if not analysis.priceable then
        cells.cost:SetText("--")
        cells.sells:SetText("--")
        cells.via:SetText("")
        cells.margin:SetText("")
        cells.age:SetText("")

        -- STOCK stays: what you hold needs no price, and it was blanked
        -- here on exactly the rows the Keep in stock limit still applies to.
        cells.profit:SetText(analysis.soulbound and L["soulbound"]
            or analysis.reason == L["output has no price data"] and L["no price"]
            or L["no data"])
        cells.profit:SetTextColor(Theme.Unpack("dim"))
        return
    end

    -- Measured: "12g 34s 56c" is wider than these columns and ended in
    -- "...". It drops to "12g 35s" instead.
    Theme.SetMoneyText(cells.cost, analysis.totalCost, { short = true })
    cells.cost:SetTextColor(Theme.Unpack("muted"))

    Theme.SetMoneyText(cells.sells, analysis.unitRevenue or analysis.revenue,
        { short = true, suffix = YieldMark(analysis) })
    cells.sells:SetTextColor(Theme.Unpack("text"))

    Theme.SetMoneyText(cells.profit, analysis.profit, { short = true })
    cells.profit:SetTextColor(Theme.ProfitColor(analysis.profit))

    -- Random rolls (of the Bear, of the Eagle...): each roll sells for its
    -- own price, so Sells For says "by roll" and Profit gives the range,
    -- cheapest roll to dearest (Profit:RollRange). Sorting stays on profit.
    local low, high
    if ns.Profit.RollRange then low, high = ns.Profit:RollRange(analysis) end
    if low and ns.ProfitCard then
        WrapToFit(cells.sells, { L["by roll"] })
        cells.sells:SetTextColor(Theme.Unpack("muted"))
        WrapToFit(cells.profit, { ns.ProfitCard.RangeText(low, high, 2), ns.ProfitCard.RangeText(low, high, 1) })
        cells.profit:SetTextColor(Theme.Unpack("text"))
    end

    cells.via:SetText(ns.Profit.WAY_LABELS and ns.Profit.WAY_LABELS[analysis.via] or "")
    cells.via:SetTextColor(Theme.Unpack(analysis.via == "disenchant" and "accent" or "muted"))

    cells.margin:SetText(("%d%%"):format(math.floor((analysis.margin or 0) * 100)))
    cells.margin:SetTextColor(Theme.ProfitColor(analysis.profit))

    -- Full at 100% and over; a loss draws no bar, its red number says it.
    -- Nor does a hidden MARGIN column.
    if (analysis.profit or 0) > 0 and IsColumnVisible(MARGIN_COLUMN) then
        row.marginBar:Set(math.min(1, analysis.margin or 0), "profit")
    end

    if analysis.priceDerived then
        -- There is no scan behind this row, so an age would be a blank or a
        -- lie. The column says what the price actually is instead: the
        -- materials-plus-markup estimate, which is a different kind of
        -- number from everything else in the list.
        SetFitted(cells.age, L["estimate"], L["est."])
        cells.age:SetTextColor(Theme.Unpack("warn"))
    elseif analysis.priceBasis == "vendor" then
        -- What a vendor pays never goes out of date, so there is no age to
        -- show. VIA already says Vendor; repeating it here read as a bug
        -- (Discord, 2026-10-08).
        cells.age:SetText("--")
        cells.age:SetTextColor(Theme.Unpack("dim"))
    elseif analysis.priceBasis == "mine" or analysis.priceBasis == "floor"
        or analysis.priceBasis == "highest" then
        -- Priced at what the player set on the Prices tab, not a scan.
        SetFitted(cells.age, L["my price"], L["mine"])
        cells.age:SetTextColor(Theme.Unpack("warn"))
    else
        local age = Util.FormatAge(analysis.age)
        SetFitted(cells.age, age, age == L["just now"] and L["now"] or nil)
        -- Orange when a price in the sum is stale, or the newest scan did
        -- not read it (Profit.AgeIsOld).
        local old = ns.Profit.AgeIsOld and ns.Profit.AgeIsOld(analysis) or analysis.stale
        cells.age:SetTextColor(Theme.Unpack(old and "warn" or "dim"))
    end
end

--- Why this row is wearing a star.
--
-- The mark is small and new, so it has to be able to explain itself; a symbol
-- nobody can interrogate is a symbol people learn to ignore.
local function ShowMarkTooltip(row, analysis)
    local skillUp = analysis.skillUp
    if not skillUp then return end

    ns.Widgets.ShowItemTooltip(row, "ANCHOR_LEFT", analysis.outputItemID, analysis.name or L["craft"])
    GameTooltip:AddLine(" ")

    local r, g, b = ns.SkillUp:GetTierColor(skillUp.tier)
    GameTooltip:AddDoubleLine(L["Skill up"], ns.SkillUp:GetTierLabel(skillUp.tier),
        0.7, 0.7, 0.7, r, g, b)

    local steps = ns.SkillUp:ColorSteps(analysis.recipeID)
    if steps then GameTooltip:AddLine(steps, 1, 1, 1, true) end

    GameTooltip:AddDoubleLine(L["Profit each"],
        Util.FormatMoney(analysis.profit, { noColor = true }), 0.7, 0.7, 0.7, 1, 1, 1)

    -- Skill only rises, so a reading taken lower down may have gone green
    -- since. Better said than quietly trusted.
    if skillUp.stale then
        GameTooltip:AddLine(L.Format("Read at skill %d, and you're %d now. Open your profession to refresh it.",
            skillUp.skill or 0, skillUp.currentSkill or 0), 0.91, 0.76, 0.35, true)
    end

    GameTooltip:AddLine(L["Starred: it raises your skill and it pays."], 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

--------------------------------------------------------------------------------
-- Detail panel
--------------------------------------------------------------------------------

-- Defined below; the Price graph button redraws the pane with it.
local UpdateDetail
local ShowHourPlans

--- The tooltip on "If disenchanted": what the craft breaks into, the chance
--- of each, and what each is worth, as the Enchanting tab's pane showed it.
local function ShowBreaksInto(owner, analysis)
    local itemID = analysis and analysis.outputItemID
    if not itemID or not ns.Disenchant or not ns.Disenchant.GetValue then return end

    local _, _, breakdown = ns.Disenchant:GetValue(itemID)
    breakdown = breakdown or {}

    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText(L["Breaks into"], 1, 1, 1)

    for _, outcome in ipairs(breakdown.outcomes or {}) do
        local count = outcome.min == outcome.max and tostring(outcome.min)
            or ("%d-%d"):format(outcome.min, outcome.max)
        GameTooltip:AddDoubleLine(
            ("%s%%  %sx %s"):format(Util.Round(outcome.chance * 100, 1), count,
                Util.ColorItemName(outcome.itemID, outcome.name) or Util.GetItemLabel(outcome.itemID)),
            outcome.price and L.Format("%s each", Util.FormatMoney(outcome.price, { noColor = true, short = true }))
                or L["no price"],
            1, 1, 1, 0.8, 0.8, 0.8)
    end

    local facts = breakdown.facts or {}
    if facts.source == "yours" then
        GameTooltip:AddLine(L.Format("Chances come from %s.", ns.Disenchant:YoursPhrase(facts)), 0.5, 0.5, 0.5, true)
    else
        GameTooltip:AddLine(L["Rough chances for now. They get better as you disenchant."], 0.5, 0.5, 0.5, true)
    end
    GameTooltip:Show()
end

--- A plan's "12c in 1.5s": what one craft earns and how long it takes.
local function PlanEach(plan)
    local money = Util.FormatMoney(plan.profit, { short = true, noColor = true })
    local time = plan.seconds and ns.CraftTime and ns.CraftTime.Format(plan.seconds) or "?"
    return L.Format("%s in %s", money, time)
end

--- A plan's name: buying every part, or making some of them.
local function PlanName(plan)
    return plan.kind == "buy" and L["Buy the parts"] or L["Make the parts"]
end

--- A part's name for the notes, coloured as the game colours it.
local function PartName(itemID)
    return Util.ColorItemName(itemID) or Util.GetItemLabel(itemID) or tostring(itemID)
end

--- The tooltip on the gold an hour rows: both plans, which wins and why,
--- and the parts that only go one way.
ShowHourPlans = function(owner, analysis)
    local plans = analysis and analysis.hourPlans
    if not (plans and plans.best) then return end

    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText(L["An hour"], 1, 1, 1)

    local shown = {}
    local function Line(plan)
        if not plan or shown[plan] then return end
        shown[plan] = true
        local hour = plan.perHour and Util.FormatMoney(plan.perHour, { short = true, noColor = true }) or "?"
        local r, g, b = 0.8, 0.8, 0.8
        if plan == plans.best then r, g, b = Theme.Unpack("accent") end
        GameTooltip:AddDoubleLine(PlanName(plan) .. (plan == plans.best and ("  " .. L["BEST"]) or ""),
            hour, r, g, b, r, g, b)
        GameTooltip:AddLine("   " .. PlanEach(plan), 0.6, 0.6, 0.6)
        if plan.kind == "mix" then
            local names = {}
            for itemID in pairs(plan.made or {}) do names[#names + 1] = PartName(itemID) end
            table.sort(names)
            GameTooltip:AddLine("   " .. table.concat(names, ", "), 0.6, 0.6, 0.6, true)
        end
    end
    Line(plans.best)
    Line(plans.buy)
    Line(plans.make)

    -- Why the winner wins, when both plans can be weighed.
    local buy, make = plans.buy, plans.make
    if buy and make and buy.perHour and make.perHour then
        if buy.perHour >= make.perHour and make.profit > buy.profit then
            local first
            for _, part in ipairs(plans.parts or {}) do
                if make.made[part.itemID] then first = part.itemID; break end
            end
            if first then
                GameTooltip:AddLine(L.Format("Making the %s earns more each time, but it takes longer. Buying it earns more an hour.",
                    PartName(first)), 0.9, 0.9, 0.9, true)
            end
        elseif buy.perHour >= make.perHour then
            GameTooltip:AddLine(L["Buying the parts earns more each time, and it's faster too."], 0.9, 0.9, 0.9, true)
        end
    end

    local anyMade = false
    for _, part in ipairs(plans.parts or {}) do
        if part.canMake then anyMade = true end
    end
    for _, part in ipairs(plans.parts or {}) do
        if not part.canBuy and part.canMake then
            GameTooltip:AddLine(L.Format("Nobody sells %s right now, so you make it.", PartName(part.itemID)),
                0.7, 0.7, 0.7, true)
        elseif anyMade and part.canBuy and not part.canMake then
            GameTooltip:AddLine(L.Format("You can't make %s, so you buy it.", PartName(part.itemID)),
                0.7, 0.7, 0.7, true)
        end
    end
    GameTooltip:AddLine(L["Only crafting time counts, not buying or selling."], 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

--- Widen a fixed-width button to its label when the label is longer (a
--- German one is): never narrower than it was made, never "...".
local function GrowToFit(button)
    local label = rawget(button, "label")
    if type(label) ~= "table" or not Theme.TextWidth then return end
    local text = Theme.TextWidth(label)
    local ok, width = pcall(button.GetWidth, button)
    if type(text) == "number" and ok and type(width) == "number" and text + 12 > width then
        button:SetWidth(math.ceil(text + 12))
    end
end

--- One name on the guildmates line: gold, lit under the mouse, a click
--- opens a whisper. `name` is nil for the "+N more" button, whose hover
--- lists the rest.
local function CrafterButton(crafters, index)
    local button = crafters.names[index]
    if button then return button end
    button = CreateFrame("Button", nil, crafters)
    button:SetHeight(14)
    button.text = Theme.CreateLabel(button, "small", "accent")
    button.text:SetPoint("LEFT", 0, 0)
    button:SetScript("OnEnter", function(self)
        self.text:SetTextColor(Theme.Unpack("text"))
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.name then
            GameTooltip:SetText(L.Format("Click to whisper %s.", self.name), 1, 1, 1, 1, true)
        else
            for _, other in ipairs(self.rest or {}) do GameTooltip:AddLine(other, 1, 0.82, 0) end
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        self.text:SetTextColor(Theme.Unpack(self.name and "accent" or "muted"))
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", function(self)
        if self.name and ns.GuildCrafters then ns.GuildCrafters.Whisper(self.name) end
    end)
    crafters.names[index] = button
    return button
end

--- The material price that makes a craft that almost pays break even, under
--- its profit. @return true while the line shows
local function UpdatePaysWhen(detail, analysis)
    local line = rawget(detail, "paysWhen")
    if type(line) ~= "table" then return false end
    local itemID, each
    if analysis and ns.Profit.PaysWhen then itemID, each = ns.Profit.PaysWhen(analysis) end
    line:SetShown(itemID ~= nil)
    if not itemID then return false end
    local name = Util.GetItemName(itemID)
    if name == L.Format("item %d", itemID) then awaitingItemData = true end
    -- A price stays whole when the line wraps.
    local price = Util.FormatMoney(each, { short = true }):gsub("(|[rt]) ", "%1\194\160")
    line:SetText(L.Format("Pays when %s costs %s or less.", name, price))
    return true
end

--- Fill the guildmates line for a craft, or hide it. The names go on one
--- row, as many as fit, then "+N more".
local function UpdateCrafters(detail, analysis)
    local crafters = rawget(detail, "crafters")
    if type(crafters) ~= "table" then return end
    -- Under the profit, or under the "Pays when" line while it shows.
    local above, indent = detail.subtitle, 0
    if UpdatePaysWhen(detail, analysis) then above, indent = detail.paysWhen, 38 end
    for _, button in ipairs(crafters.names) do button:Hide() end

    local names = {}
    if analysis and ns.GuildCrafters and ns.GuildCrafters.WhoCanMake then
        local ok, found = pcall(ns.GuildCrafters.WhoCanMake, ns.GuildCrafters, analysis.recipeID)
        if ok and type(found) == "table" then names = found end
    end

    detail.reagentHeading:ClearAllPoints()
    if #names == 0 then
        crafters:Hide()
        detail.reagentHeading:SetPoint("TOPLEFT", above, "BOTTOMLEFT", indent - 38, -12)
        return
    end
    crafters:ClearAllPoints()
    crafters:SetPoint("TOPLEFT", above, "BOTTOMLEFT", indent, -6)
    crafters:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    crafters:Show()
    detail.reagentHeading:SetPoint("TOPLEFT", crafters, "BOTTOMLEFT", -38, -8)

    local okWidth, room = pcall(crafters.GetWidth, crafters)
    if not okWidth or type(room) ~= "number" or room <= 0 then room = DETAIL_WIDTH - 62 end
    -- The names go under the heading however many lines it wraps to
    -- (German runs longer), and the line grows to hold them.
    local line = (Theme.sizes.small or 11) + 2
    local lines = math.max(1, math.ceil((Theme.TextWidth(crafters.label) or 0) / room))
    local okTall, tall = pcall(crafters.label.GetStringHeight, crafters.label)
    tall = math.max(lines * line, okTall and tonumber(tall) or 0)
    local top = -math.ceil(tall + 3)
    crafters:SetHeight(math.max(CRAFTERS_HEIGHT, math.ceil(tall + 3) + 16))
    local gap = 10
    local x, shown = 0, 0
    for index, name in ipairs(names) do
        local button = CrafterButton(crafters, index)
        button.name, button.rest = name, nil
        button.text:SetText(name)
        button.text:SetTextColor(Theme.Unpack("accent"))
        local width = math.ceil(Theme.TextWidth(button.text) or (#name * 6))
        -- Room left for this name, and for a "+N more" after it when more follow.
        local need = width + (index < #names and 60 or 0)
        if shown > 0 and x + need > room then break end
        button:SetWidth(width)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", crafters, "TOPLEFT", x, top)
        button:Show()
        x = x + width + gap
        shown = index
    end

    if shown < #names then
        local more = CrafterButton(crafters, shown + 1)
        more.name = nil
        more.rest = {}
        for index = shown + 1, #names do more.rest[#more.rest + 1] = names[index] end
        more.text:SetText(L.Format("+%d more", #names - shown))
        more.text:SetTextColor(Theme.Unpack("muted"))
        more:SetWidth(math.ceil(Theme.TextWidth(more.text) or 50))
        more:ClearAllPoints()
        more:SetPoint("TOPLEFT", crafters, "TOPLEFT", x, top)
        more:Show()
    end
end

local function BuildDetail(parent)
    local detail = Theme.CreatePanel(parent, "window")
    detail:SetWidth(DETAIL_WIDTH)

    -- In the glass look the pane sits on the window's glass, parted from
    -- the list by a line cut into it.
    if Theme.Glass and Theme.Glass() == true then
        Theme.Bare(detail)
        Theme.CutLine(detail, "LEFT", 4)
    else
        Theme.AccentStripe(detail, 2, 0.6)
    end

    local icon = Theme.CreateItemIcon(detail, 30)
    icon:SetPoint("TOPLEFT", 12, -12)
    detail.icon = icon
    if Widgets.ItemHotspot then Widgets.ItemHotspot(icon) end

    -- What it makes, on the Stats tab (UI/Tab_Stats.lua), as the Prices
    -- tab has it.
    detail.stats = Widgets.CreateButton(detail, L["Stats"], function()
        if detail.statsItem and ns.StatsUI then ns.StatsUI:ShowItem(detail.statsItem) end
    end, { width = 50, height = 20, tooltip = L["See this item's charts on the Stats tab"] })
    detail.stats:SetPoint("TOPRIGHT", -8, -9)
    detail.stats:Hide()

    local title = Theme.CreateLabel(detail, "large", "accent")
    title:SetPoint("TOPLEFT", 50, -12)
    title:SetPoint("TOPRIGHT", detail.stats, "TOPLEFT", -6, -3)
    title:SetWordWrap(true)
    detail.title = title

    -- Profit leads, big under the title (2026-12-04). Can Make and Skill Up
    -- are rows in the summary. With no price, the reason shows here.
    local subtitle = Theme.CreateLabel(detail, "title", "text")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    -- Held inside the pane and wrapped there. On one line, "You have 12 and
    -- 4 more queued, your limit" ended in "..."; the materials below move
    -- down to make room.
    subtitle:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    subtitle:SetWordWrap(true)
    detail.subtitle = subtitle

    -- A craft that almost pays says what its costliest material must cost
    -- (UpdatePaysWhen). Out under the icon and wrapped inside the pane.
    local paysWhen = Theme.CreateLabel(detail, "small", "text")
    paysWhen:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", -38, -6)
    paysWhen:SetWidth(DETAIL_WIDTH - 24)
    paysWhen:SetJustifyH("LEFT")
    paysWhen:SetWordWrap(true)
    paysWhen:Hide()
    detail.paysWhen = paysWhen

    -- Guildmates online who can make it (Logic/GuildCrafters.lua): a line
    -- under the subtitle, shown only when someone is, each name a click
    -- that opens a whisper. The materials move down under it.
    local crafters = CreateFrame("Frame", nil, detail)
    crafters:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -6)
    crafters:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    crafters:SetHeight(CRAFTERS_HEIGHT)
    crafters.label = Theme.CreateLabel(crafters, "small", "muted")
    crafters.label:SetPoint("TOPLEFT", 0, 0)
    crafters.label:SetPoint("RIGHT", crafters, "RIGHT", 0, 0)
    crafters.label:SetWordWrap(true)
    crafters.label:SetText(L["Guildmates Who Can Make It:"])
    crafters.names = {}
    crafters:Hide()
    detail.crafters = crafters

    local reagentHeading = Theme.CreateHeading(detail, L["Materials"])
    -- Back out under the icon, so the list of materials starts at the edge.
    reagentHeading:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", -38, -12)
    detail.reagentHeading = reagentHeading

    -- The price graph (2026-10-06) goes where the materials list
    -- does, for the craft and each material, hour by hour. This swaps the
    -- two; which one shows is remembered.
    if ns.PriceGraph then
        local graphButton = Widgets.CreateButton(detail, L["Price Graph"], function()
            ns.Config:Set("profitShowsGraph", not ns.Config:Get("profitShowsGraph"))
            UpdateDetail(state.selected)
        end, { width = 76, height = 16, fontSize = "tiny" })
        GrowToFit(graphButton)
        graphButton:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -12, 0)
        graphButton:SetPoint("TOP", reagentHeading, "TOP", 0, 4)
        detail.graphButton = graphButton
        if reagentHeading.rule then
            reagentHeading.rule:ClearAllPoints()
            reagentHeading.rule:SetPoint("LEFT", reagentHeading, "RIGHT", 6, 0)
            reagentHeading.rule:SetPoint("RIGHT", graphButton, "LEFT", -6, 0)
        end

        local graph = ns.PriceGraph.Create(detail, { picker = true, ticks = true })
        graph:SetPoint("TOPLEFT", reagentHeading, "BOTTOMLEFT", 0, -6)
        graph:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -12, 84 + 170 + 6)
        graph:Hide()
        detail.graph = graph
    end

    -- Disenchant, for a craft you carry (it came from the Enchanting tab,
    -- 2026-10-07). The click itself is taken by the secure button
    -- UI/Disenchanter.lua lays over this one; this handler only runs when
    -- that button is not there, so it says why.
    local disenchantButton = Widgets.CreateButton(detail, L["Disenchant"], function()
        local analysis = state.selected
        local check = ns.Disenchanter:Check(analysis and analysis.outputItemID)

        if not check.ok then
            ns.Print(check.why)
        else
            ns.Warn(L["that click missed the Disenchant button. Click it again, and if it misses twice, type /bts disenchant and send the lines it prints."])
        end
    end, { width = 76, height = 16, fontSize = "tiny", primary = true })
    GrowToFit(disenchantButton)
    disenchantButton:SetPoint("TOP", reagentHeading, "TOP", 0, 4)
    if detail.graphButton then
        disenchantButton:SetPoint("RIGHT", detail.graphButton, "LEFT", -6, 0)
    else
        disenchantButton:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    end
    disenchantButton:Hide()
    detail.disenchantButton = disenchantButton

    detail.reagentLines = {}

    -- The last line when the materials do not all fit above the summary. The
    -- whole list is in its tooltip.
    local more = CreateFrame("Frame", nil, detail)
    more:SetHeight(16)
    more:EnableMouse(true)
    more.label = Theme.CreateLabel(more, "small", "muted")
    more.label:SetPoint("LEFT", 18, 0)
    more:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(L["Materials"], 1, 1, 1)
        for _, reagent in ipairs(self.reagents or {}) do
            GameTooltip:AddDoubleLine(
                ("%dx %s"):format(reagent.quantity, Util.GetItemLabel(reagent.itemID)),
                reagent.shortfall > 0 and L.Format("need %d", reagent.shortfall)
                    or Util.FormatMoney(reagent.lineCost, { short = true }),
                1, 1, 1, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    more:SetScript("OnLeave", function() GameTooltip:Hide() end)
    more:Hide()
    detail.moreLine = more

    -- Summary block, anchored to the bottom so it never collides with a long
    -- reagent list.
    local summary = CreateFrame("Frame", nil, detail)
    summary:SetPoint("BOTTOMLEFT", 12, 84)
    summary:SetPoint("BOTTOMRIGHT", -12, 84)
    -- Twelve rows of 17: the sale, what each way makes, then the time;
    -- fourteen while gold an hour shows (UpdateHourRows).
    summary:SetHeight(204)
    detail.summary = summary
    detail.summaryRows = {}

    local function SummaryRow(index, labelText)
        local label = Theme.CreateLabel(summary, "small", "muted")
        label:SetPoint("TOPLEFT", 0, -(index - 1) * SUMMARY_ROW_HEIGHT)
        label:SetText(labelText)

        local value = Theme.CreateLabel(summary, "small", "text", "RIGHT")
        value:SetPoint("TOPRIGHT", 0, -(index - 1) * SUMMARY_ROW_HEIGHT)

        detail.summaryRows[index] = { label = label, value = value }
        return value, label
    end

    detail.costValue = SummaryRow(1, L["Materials:"])
    detail.rivalValue, detail.rivalLabel = SummaryRow(2, L["Cheapest Rival:"])
    detail.ownValue, detail.ownLabel = SummaryRow(3, L["Your Listing:"])
    detail.postValue, detail.postLabel = SummaryRow(4, L["You Post At:"])
    detail.cutValue = SummaryRow(5, L["Auction Cut:"])
    detail.depositValue, detail.depositLabel = SummaryRow(6, L["Deposit:"])
    detail.profitValue = SummaryRow(7, L["Profit"])
    -- What each way makes, when there is more than one. The one the
    -- profit above is for is lit.
    detail.wayRows = {
        auction = { SummaryRow(8, L["If Sold at AH:"]) },
        vendor = { SummaryRow(9, L["If Vendored:"]) },
        disenchant = { SummaryRow(10, L["If Disenchanted:"]) },
    }
    -- How long one takes, sub-crafts included, and the profit an hour.
    detail.timeValue = SummaryRow(11, L["Craft Time:"])
    detail.perHourValue = SummaryRow(12, L["A Day:"])
    -- Gold an hour, buying the parts or making them (only with "Gold an
    -- Hour:" ticked): the best an hour, then the plan that earns it.
    detail.hourValue, detail.hourLabel = SummaryRow(13, L["An Hour:"])
    detail.planValue, detail.planLabel = SummaryRow(14, L["Best Plan:"])
    -- What it takes and whether it levels you, first (2026-12-04).
    detail.canMakeValue = SummaryRow(15, L["Can Make:"])
    detail.skillUpValue, detail.skillUpLabel = SummaryRow(16, L["Skill Up:"])
    -- Profit leads up top; its row stays empty and hidden.
    detail.summaryRows[7].label:Hide()
    detail.summaryRows[7].value:Hide()
    detail.summaryOrder = { 15, 16, 2, 3, 4, 5, 6, 1, 7, 8, 9, 10, 11, 12, 13, 14 }
    -- The best plan is named in the row's value; no tag.
    local best = Theme.CreateLabel(summary, "small", "accent")
    best:Hide()
    detail.planBest = best
    local hourHover = CreateFrame("Frame", nil, summary)
    hourHover:SetPoint("TOPLEFT", detail.hourLabel, "TOPLEFT", 0, 2)
    hourHover:SetPoint("BOTTOMRIGHT", detail.planValue, "BOTTOMRIGHT", 0, -2)
    hourHover:EnableMouse(true)
    hourHover:SetScript("OnEnter", function(self) ShowHourPlans(self, state.selected) end)
    hourHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    detail.hourHover = hourHover
    -- Hovering the price says how many one craft makes, when it is more
    -- than one.
    local yieldHover = CreateFrame("Frame", nil, summary)
    yieldHover:SetPoint("TOPLEFT", detail.rivalLabel, "TOPLEFT", 0, 2)
    yieldHover:SetPoint("BOTTOMRIGHT", detail.postValue, "BOTTOMRIGHT", 0, -2)
    yieldHover:EnableMouse(true)
    yieldHover:SetScript("OnEnter", function(self)
        local yield = detail.yield
        if not (type(yield) == "number" and yield > 1) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.Format("Each craft makes %s.", ns.Profit.YieldText(yield)), 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    yieldHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    detail.yieldHover = yieldHover

    -- The deposit shows coins only; when it comes back is on its hover.
    local depositHover = CreateFrame("Frame", nil, summary)
    depositHover:SetPoint("TOPLEFT", detail.depositLabel, "TOPLEFT", 0, 2)
    depositHover:SetPoint("BOTTOMRIGHT", detail.depositValue, "BOTTOMRIGHT", 0, -2)
    depositHover:EnableMouse(true)
    depositHover:SetScript("OnEnter", function(self)
        if not detail.depositNote then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(detail.depositNote, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    depositHover:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- A click on the profit shows how it adds up (UI/ProfitCard.lua).
    local profitClick = CreateFrame("Button", nil, summary)
    profitClick:SetParent(detail)
    profitClick:SetPoint("TOPLEFT", detail.subtitle, "TOPLEFT", 0, 2)
    profitClick:SetPoint("BOTTOMRIGHT", detail.subtitle, "BOTTOMRIGHT", 0, -2)
    profitClick:SetScript("OnClick", function()
        local selected = state.selected
        if selected and ns.ProfitCard then
            ns.ProfitCard:ShowRecipe(selected.recipeID,
                CardAnchor(detail), Method())
        end
    end)
    profitClick:SetScript("OnEnter", function(self)
        if not (state.selected and state.selected.priceable and ns.ProfitCard) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["How This Profit Adds Up"], 1, 1, 1)
        ns.ProfitCard.AddHint(GameTooltip)
        GameTooltip:Show()
    end)
    profitClick:SetScript("OnLeave", function() GameTooltip:Hide() end)
    detail.profitClick = profitClick
    for index = 13, 14 do
        detail.summaryRows[index].label:Hide()
        detail.summaryRows[index].value:Hide()
    end
    best:Hide()
    hourHover:Hide()
    detail.summaryRoom = 13

    -- What the craft breaks into, with each chance, under the mouse on the
    -- "If disenchanted" line (from the Enchanting tab, 2026-10-07).
    local breaks = CreateFrame("Frame", nil, summary)
    breaks:SetPoint("TOPLEFT", detail.wayRows.disenchant[2], "TOPLEFT", 0, 2)
    breaks:SetPoint("BOTTOMRIGHT", detail.wayRows.disenchant[1], "BOTTOMRIGHT", 0, -2)
    breaks:EnableMouse(true)
    breaks:SetScript("OnEnter", function(self) ShowBreaksInto(self, state.selected) end)
    breaks:SetScript("OnLeave", function() GameTooltip:Hide() end)
    detail.breaksInto = breaks

    -- Per-item posted limit. Sits with the queue controls because it is the
    -- thing that decides how many you should be adding.
    local limitLabel = Theme.CreateLabel(detail, "small", "muted")
    limitLabel:SetPoint("BOTTOMLEFT", 12, 46)
    limitLabel:SetText(L["Keep in Stock:"])
    detail.limitLabel = limitLabel

    detail.limitBox = Widgets.CreateNumberBox(detail, {
        width = 46, min = 0, max = 999,
        onChange = function(value)
            if not state.selected or not state.selected.outputItemID then return end
            -- Zero means "use the profession's number, or the usual one",
            -- which is what clearing the override does.
            ns.Auctions:SetLimit(state.selected.outputItemID,
                value > 0 and value or nil)
        end,
    })
    -- Beside its words, however long they run in a language.
    detail.limitBox:SetPoint("LEFT", limitLabel, "RIGHT", 6, 0)

    -- What the box shows when this item has no number of its own: its
    -- profession's or the usual one, greyed, with where it comes from
    -- under the mouse (2026-10-13). The x puts an item's own number back.
    detail.limitBox:SetScript("OnEnter", function(self)
        Theme.SetBorderColor(self, "borderLit")
        if not (GameTooltip and self.sourceTip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Keep in Stock"], Theme.Unpack("accent"))
        -- Where the stock is ("3 listed, 1 in mail, room for 2."), which
        -- sat beside the box until 2026-12-04.
        local hint = detail.limitHint and detail.limitHint:GetText()
        if hint and hint ~= "" then GameTooltip:AddLine(Util.Sentences(hint), 1, 1, 1, true) end
        GameTooltip:AddLine(self.sourceTip, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    detail.limitBox:SetScript("OnLeave", function(self)
        Theme.SetBorderColor(self, "border")
        if GameTooltip then GameTooltip:Hide() end
    end)

    detail.limitClear = Widgets.CreateButton(detail, "x", function()
        if not state.selected or not state.selected.outputItemID then return end
        ns.Auctions:SetLimit(state.selected.outputItemID, nil)
    end, { width = 20, height = 20,
           tooltip = L["Use the usual number again"] })
    detail.limitClear:SetPoint("LEFT", detail.limitBox, "RIGHT", 4, 0)
    detail.limitClear:Hide()

    detail.limitHint = Theme.CreateLabel(detail, "tiny", "dim")
    detail.limitHint:SetPoint("LEFT", detail.limitBox, "RIGHT", 6, 0)
    -- Out to the pane's edge and onto a second line: "3 listed, 1 in mail,
    -- room for 2" is wider than the 144 there, and ended in "..." just
    -- where the room left was. Two lines, centred on the box, clear both
    -- the buttons below and the summary above; a third would not.
    detail.limitHint:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    detail.limitHint:SetWordWrap(true)
    if detail.limitHint.SetMaxLines then detail.limitHint:SetMaxLines(2) end

    -- Queue controls
    local quantityBox = Theme.CreatePanel(detail, "row")
    quantityBox:SetSize(46, 24)
    quantityBox:SetPoint("BOTTOMLEFT", 12, 14)

    local quantity = CreateFrame("EditBox", nil, quantityBox)
    quantity:SetAllPoints(quantityBox)
    quantity:SetAutoFocus(false)
    quantity:SetNumeric(true)
    quantity:SetJustifyH("CENTER")
    quantity:SetFont(Theme.FONT, Theme.sizes.small, "")
    quantity:SetTextColor(Theme.Unpack("text"))
    if ns.GlassLook and ns.GlassLook.ShadeWords then ns.GlassLook.ShadeWords(quantity) end
    quantity:SetText("1")
    quantity:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    quantity:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    detail.quantity = quantity

    local addButton = Widgets.CreateButton(detail, L["Add to Queue"], function()
        if not state.selected then return end

        -- Whole crafts, one at least: Queue:Add clamps the same way, and the
        -- line printed should say what was queued.
        local count = math.max(1, math.floor(tonumber(quantity:GetText()) or 1))

        -- Max writes 0 when the stock limit leaves no room. Queue:Add would
        -- still make that one craft, which is not what the box says.
        if tonumber(quantity:GetText()) == 0 then
            ns.Print(L.Format("nothing queued: the amount for %s is 0",
                state.selected.name or L["that craft"]))
            return
        end

        local recipeID, name = state.selected.recipeID, state.selected.name
        ns.Queue:Add(recipeID, count)
        ns.Print(L.Format("queued %dx %s", count, name or L["craft"]))
        if ns.Demand then ns.Demand:WarnIfLow(state.selected.outputItemID, name) end

        -- Suggest again from what is now queued, as Max would. Left as it
        -- was, a second click queued the full amount again over the limit.
        -- Set here rather than by the redraw Queue:Add makes, which has
        -- already run by now and keeps the box as it was for the same craft.
        local fresh = ns.Profit:Analyse(recipeID, nil, Method())
        if fresh then
            quantity:SetText(tostring(ns.Profit.MaxCrafts(fresh.craftableNow, fresh.roomInCrafts,
                fresh.learnedRoomInCrafts)))
        end
    end, { width = 100, primary = true, height = 24 })
    GrowToFit(addButton)
    addButton:SetPoint("BOTTOMLEFT", quantityBox, "BOTTOMRIGHT", 8, 0)
    detail.addButton = addButton

    local maxButton = Widgets.CreateButton(detail, L["Max"], function()
        if not state.selected then return end

        -- Whichever runs out first: materials, or room under the limit.
        -- Room is counted in items and this box is counted in crafts, so it
        -- is the converted figure that may be compared against a craft count.
        local most = ns.Profit.MaxCrafts(state.selected.craftableNow,
            state.selected.roomInCrafts, state.selected.learnedRoomInCrafts)
        if most == 0 and state.selected.waitingForLow then
            ns.Print(L.Format("no more %s yet: Restock When Down To is on, so more are made once you are down to %d",
                state.selected.name or L["of that craft"], state.selected.restockAt or 0))
        elseif most == 0 then
            ns.Print(L.Format("no room for more %s: you already have your Max on hand (Keep in stock in Settings)",
                state.selected.name or L["of that craft"]))
        end

        quantity:SetText(tostring(most))
    end, { width = 44, height = 24,
           tooltip = L["As many as your materials and stock limit allow"] })
    GrowToFit(maxButton)
    maxButton:SetPoint("BOTTOMLEFT", addButton, "BOTTOMRIGHT", 8, 0)
    detail.maxButton = maxButton

    -- Takes the craft off this list for good, on every character. Settings
    -- lists what is ignored, with a Restore button for each.
    local ignoreButton = Widgets.CreateButton(detail, L["Ignore"], function()
        local analysis = state.selected
        if not analysis then return end

        -- Cleared first: SetIgnored redraws the tab, and the pane should
        -- not go on showing a craft the list no longer has.
        state.selected = nil
        ns.Profit:SetIgnored(analysis.recipeID, true, analysis.name)
        ns.Print(L.Format("ignored %s: it no longer shows on the Profit tab. Restore it under Ignored crafts in Settings.",
            analysis.name or L["that craft"]))
    end, { width = 60, height = 24,
           tooltip = L["Stops suggesting this craft. Restore it in Settings."] })
    GrowToFit(ignoreButton)
    ignoreButton:SetPoint("BOTTOMLEFT", maxButton, "BOTTOMRIGHT", 8, 0)
    detail.ignoreButton = ignoreButton

    -- Held inside the pane and wrapped: German and Russian run wider than it.
    local empty = Theme.CreateLabel(detail, "small", "dim", "CENTER")
    empty:SetPoint("CENTER")
    empty:SetWidth(DETAIL_WIDTH - 24)
    empty:SetWordWrap(true)
    empty:SetText(L["Pick a craft to see the breakdown."])
    detail.empty = empty

    return detail
end

-- How many material lines fit between the MATERIALS heading and the summary.
-- Six always fit, which is what is assumed when the pane has not been laid
-- out yet; a seventh ran into the summary.
local REAGENT_LINE_HEIGHT = 16
local REAGENT_LINES_FALLBACK = 6

local function ReagentRoom(detail)
    local ok, top, bottom = pcall(function()
        return detail.reagentHeading:GetBottom(), detail.summary:GetTop()
    end)
    if not (ok and type(top) == "number" and type(bottom) == "number") then
        return REAGENT_LINES_FALLBACK
    end

    -- 6 above the first line (its anchor offset) and a little air above the
    -- summary. A short pane can have room for one line or none.
    return math.max(0, math.floor((top - bottom - 6 - 4) / REAGENT_LINE_HEIGHT))
end

--- Close the summary up around the rows that are hidden. "Your listing" with
--- nothing listed left a blank line between the prices; now a hidden row's
--- space goes to the top of the block, and the rows shown stay together just
--- above the queue controls, in their order.
--- The craft pane's time rows: how long one takes and the profit a day.
local function UpdateTimeRows(detail, analysis)
    if type(rawget(detail, "timeValue")) ~= "table" then return end
    local CraftTime = ns.CraftTime
    local seconds = analysis.timeSeconds or analysis.craftSeconds

    if analysis.perDay then
        detail.perHourValue:SetText(Util.FormatMoney(analysis.perDay))
        detail.perHourValue:SetTextColor(Theme.ProfitColor(analysis.perDay))
    else
        detail.perHourValue:SetText("--")
        detail.perHourValue:SetTextColor(Theme.Unpack("dim"))
    end

    if not CraftTime then
        detail.timeValue:SetText("--")
        return
    end

    -- A recipe this character does not know: nothing to time.
    if analysis.knownByMe == false then
        detail.timeValue:SetText("--")
        detail.timeValue:SetTextColor(Theme.Unpack("dim"))
        return
    end

    if seconds then
        local casts = analysis.craftTime and analysis.craftTime.casts or 1
        local text = CraftTime.Format(seconds)
        if casts > 1 + 1e-6 then
            local count = ("%.1f"):format(casts):gsub("%.0$", "")
            text = L.Format("%s  (%s casts)", text, count)
        end
        detail.timeValue:SetText(text)
        detail.timeValue:SetTextColor(Theme.Unpack("text"))
    else
        detail.timeValue:SetText(L["make one to learn it"])
        detail.timeValue:SetTextColor(Theme.Unpack("dim"))
    end
end

--- The gold an hour rows: shown only with "Gold an Hour:" ticked and plans
--- worked out. The summary grows by two rows while they show.
local function UpdateHourRows(detail, analysis)
    if type(rawget(detail, "hourValue")) ~= "table" then return end
    local plans = analysis and analysis.hourPlans
    local best = plans and plans.best
    local rows = detail.summaryRows
    for index = 13, 14 do
        rows[index].label:SetShown(best ~= nil)
        rows[index].value:SetShown(best ~= nil)
    end
    detail.planBest:Hide()
    detail.hourHover:SetShown(best ~= nil)
    local room = best and 15 or 13
    if detail.summaryRoom ~= room then
        detail.summaryRoom = room
        detail.summary:SetHeight(room * SUMMARY_ROW_HEIGHT)
    end
    if not best then return end

    detail.hourValue:SetText(Util.FormatMoney(best.perHour))
    detail.hourValue:SetTextColor(Theme.ProfitColor(best.perHour))
    detail.planValue:SetText(PlanName(best))
    detail.planValue:SetTextColor(Theme.Unpack("text"))
end

--- How many rows of room sit empty at the top of the summary.
local function SummarySkipped(detail)
    local shown = 0
    for _, row in ipairs(detail.summaryRows) do
        if row.label:IsShown() then shown = shown + 1 end
    end
    return math.max(0, (detail.summaryRoom or #detail.summaryRows) - shown)
end

local function LayoutSummary(detail)
    local rows = detail.summaryRows
    local shown = {}

    local order = rawget(detail, "summaryOrder")
    if type(order) == "table" then
        for _, index in ipairs(order) do
            local row = rows[index]
            if row and row.label:IsShown() then shown[#shown + 1] = row end
        end
    else
        for _, row in ipairs(rows) do
            if row.label:IsShown() then shown[#shown + 1] = row end
        end
    end

    local skipped = SummarySkipped(detail)
    for position, row in ipairs(shown) do
        local y = -(skipped + position - 1) * SUMMARY_ROW_HEIGHT
        row.label:SetPoint("TOPLEFT", 0, y)
        row.value:SetPoint("TOPRIGHT", 0, y)
    end
end

-- The summary rows put away while the price graph shows: the cheapest
-- rival, your listing, the auction cut, the deposit and what each way
-- makes. "always" marks the rows that show for every craft.
local GRAPH_HIDES = {
    [2] = "always", [3] = "sometimes", [5] = "always", [6] = "always",
    [8] = "sometimes", [9] = "sometimes", [10] = "sometimes",
}

--- Show the price graph or the materials list, and fit the graph above the
--- summary rows that are shown.
local function UpdateGraph(detail, analysis)
    -- rawget: a test's stand-in frame answers any field with a function.
    if type(rawget(detail, "graph")) ~= "table" then return false end
    local showGraph = analysis ~= nil and ns.Config:Get("profitShowsGraph") == true

    detail.graphButton:SetShown(analysis ~= nil)
    detail.graphButton:SetText(showGraph and L["Materials"] or L["Price Graph"])
    GrowToFit(detail.graphButton)
    detail.graphButton.tooltipText = not showGraph
        and L["The cheapest price hour by hour, and the best times to buy and sell"] or nil
    detail.reagentHeading:SetText(showGraph and L["Price History"] or L["Materials"])
    detail.graph:SetShown(showGraph)

    -- With the graph up, only the summary's main rows show, so the graph
    -- has room to be read; the rest are back with the materials. Rows that
    -- are always there come back here; the others were set again just now.
    for index in pairs(GRAPH_HIDES) do
        local row = detail.summaryRows[index]
        if row and row.graphHidden then
            row.graphHidden = nil
            if GRAPH_HIDES[index] == "always" then
                row.label:Show()
                row.value:Show()
            end
        end
    end
    if not showGraph then
        LayoutSummary(detail)
        return false
    end
    for index in pairs(GRAPH_HIDES) do
        local row = detail.summaryRows[index]
        if row and row.label:IsShown() then
            row.graphHidden = true
            row.label:Hide()
            row.value:Hide()
        end
    end
    if type(rawget(detail, "breaksInto")) == "table" then detail.breaksInto:Hide() end
    LayoutSummary(detail)

    -- Hidden summary rows leave their room at the top of the block.
    local skipped = SummarySkipped(detail)
    if not detail.summary:IsShown() then skipped = detail.summaryRoom or #detail.summaryRows end

    detail.graph:ClearAllPoints()
    detail.graph:SetPoint("TOPLEFT", detail.reagentHeading, "BOTTOMLEFT", 0, -8)
    detail.graph:SetPoint("BOTTOMRIGHT", detail.summary, "TOPRIGHT", 0,
        6 - skipped * SUMMARY_ROW_HEIGHT)

    -- The craft first, then its materials, dearest line first.
    local items = {}
    if analysis.outputItemID then items[1] = analysis.outputItemID end
    for _, reagent in ipairs((analysis.cost and analysis.cost.reagents) or {}) do
        if reagent.itemID then items[#items + 1] = reagent.itemID end
    end
    detail.graph:SetItems(items, analysis.outputItemID)
    return true
end

--- Show the Disenchant button for a craft that is in the bags and can be
--- disenchanted, armed when it can be used now and saying why when not.
-- The heading's rule stops short of it.
local function UpdateDisenchantButton(detail, analysis)
    local button = rawget(detail, "disenchantButton")
    if type(button) ~= "table" or not ns.Disenchanter then return end

    local itemID = analysis and analysis.outputItemID
    local carried = itemID and analysis.disenchantable == true
        and ns.Disenchanter:FindSlot(itemID) ~= nil or false

    button:SetShown(carried)

    local rule = rawget(detail.reagentHeading, "rule")
    if type(rule) == "table" then
        local stop = carried and button or rawget(detail, "graphButton")
        rule:ClearAllPoints()
        rule:SetPoint("LEFT", detail.reagentHeading, "RIGHT", 6, 0)
        if type(stop) == "table" then
            rule:SetPoint("RIGHT", stop, "LEFT", -6, 0)
        else
            rule:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
        end
    end

    local disenchanter = ns.Disenchanter
    if not carried then
        if disenchanter.anchor == button then disenchanter:Disarm() end
        return
    end

    local check = disenchanter:Check(itemID)
    button:SetEnabledState(check.ok)
    button.tooltipText = check.ok
        and L.Format("Disenchant one %s from your bags.", analysis.name or L["item"]) or check.why

    if check.ok then
        disenchanter:Arm(button, itemID, check.bag, check.slot)
    elseif disenchanter.anchor == button then
        disenchanter:Disarm()
    end
end

function UpdateDetail(analysis)
    local detail = widgets.detail

    local hasSelection = analysis ~= nil
    detail.empty:SetShown(not hasSelection)

    -- A new craft starts the box at a suggestion; the same craft redrawn
    -- (a bag change, an auction update) keeps what was typed there.
    local newCraft = not analysis or detail.shownRecipeID ~= analysis.recipeID
    detail.shownRecipeID = analysis and analysis.recipeID or nil

    for _, line in ipairs(detail.reagentLines) do
        line.frame:Hide()
    end
    detail.moreLine:Hide()

    detail.title:SetShown(hasSelection)
    detail.statsItem = analysis and analysis.outputItemID or nil
    detail.stats:SetShown(detail.statsItem ~= nil)
    detail.subtitle:SetShown(hasSelection)
    detail.reagentHeading:SetShown(hasSelection)
    detail.maxButton:SetShown(hasSelection)
    detail.ignoreButton:SetShown(hasSelection)
    detail.icon:SetShown(hasSelection)
    detail.summary:SetShown(hasSelection)
    detail.addButton:SetShown(hasSelection)
    detail.limitLabel:SetShown(hasSelection)
    detail.limitBox:SetShown(hasSelection)
    detail.limitHint:Hide()
    if not hasSelection then detail.limitClear:Hide() end
    detail.quantity:GetParent():SetShown(hasSelection)

    UpdateDisenchantButton(detail, analysis)

    if not hasSelection then
        UpdateCrafters(detail, nil)
        UpdateGraph(detail, nil)
        return
    end

    detail.title:SetText(analysis.name or L.Format("recipe %s", analysis.recipeID))
    -- In the rarity of what it makes, as its row is; gold for an enchant.
    if not Theme.SetItemNameColor(detail.title, analysis.outputItemID, "accent")
        and analysis.outputItemID then
        awaitingItemData = true
    end
    Theme.SetItemIcon(detail.icon, analysis.outputItemID)

    local skillUp = analysis.skillUp

    -- Profit leads, in green or red, with "Profit" after it.
    local mr, mg, mb = Theme.Unpack("muted")
    local muted = type(mr) == "number"
        and ("ff%02x%02x%02x"):format(mr * 255 + 0.5, mg * 255 + 0.5, mb * 255 + 0.5) or "ffffffff"
    local profitWord = ("  |c%s%s|r"):format(muted, L["Profit"])
    if analysis.priceable then
        detail.subtitle:SetText(Util.FormatMoney(analysis.profit, { short = true })
            .. profitWord)
        detail.subtitle:SetTextColor(Theme.ProfitColor(analysis.profit))
    end

    -- Can Make: and Skill Up: rows.
    if type(rawget(detail, "canMakeValue")) == "table" then
        local can = analysis.craftableNow or 0
        detail.canMakeValue:SetText(can > 0 and tostring(can) or L["Missing materials"])
        detail.canMakeValue:SetTextColor(Theme.Unpack(can > 0 and "profit" or "muted"))
        local tiered = skillUp and skillUp.tier ~= "trivial"
        detail.skillUpLabel:SetShown(tiered and true or false)
        detail.skillUpValue:SetShown(tiered and true or false)
        if tiered then
            detail.skillUpValue:SetText(ns.SkillUp:GetTierLabel(skillUp.tier))
            detail.skillUpValue:SetTextColor(ns.SkillUp:GetTierColor(skillUp.tier))
        end
    end

    if not analysis.priceable then
        detail.summary:Hide()
        UpdateHourRows(detail, nil)
        detail.subtitle:SetText(analysis.reason or L["cannot be priced"])
        detail.subtitle:SetTextColor(Theme.Unpack("warn"))
    end

    UpdateCrafters(detail, analysis)

    -- Reagent lines. When there are more than fit, the last line that fits
    -- says how many more there are instead.
    local y = -12
    local anchor = detail.reagentHeading

    -- Costliest first, so the line that says how many more only hides
    -- the cheapest (a player asked, 2026-11-25).
    local reagents = CostliestFirst((analysis.cost and analysis.cost.reagents) or {})
    local shownCount = #reagents
    -- The gold an hour rows grow the summary upward, so size it before
    -- measuring the room above it.
    if analysis.priceable then UpdateHourRows(detail, analysis) end
    local room = ReagentRoom(detail)
    if shownCount > room then shownCount = math.max(0, room - 1) end

    for index = 1, shownCount do
        local reagent = reagents[index]
        local line = detail.reagentLines[index]

        if not line then
            local frame = CreateFrame("Frame", nil, detail)
            frame:SetHeight(16)

            local icon = Theme.CreateItemIcon(frame, 14)
            icon:SetPoint("LEFT", 0, 0)
            if Widgets.ItemHotspot then Widgets.ItemHotspot(icon, frame) end

            local name = Theme.CreateLabel(frame, "small", "text")
            name:SetPoint("LEFT", 18, 0)
            name:SetPoint("RIGHT", -70, 0)

            local value = Theme.CreateLabel(frame, "small", "muted", "RIGHT")
            value:SetPoint("RIGHT", 0, 0)

            line = { frame = frame, icon = icon, name = name, value = value }
            detail.reagentLines[index] = line
        end

        line.frame:ClearAllPoints()
        line.frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, index == 1 and -6 or 0)
        line.frame:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -12, 0)

        local label = Util.GetItemLabel(reagent.itemID)
        -- A link carries its rarity colour; a name before the client has the
        -- item is drawn again when it comes.
        if not label:find("|c", 1, true) then awaitingItemData = true end
        Theme.SetItemIcon(line.icon, reagent.itemID)
        -- Made by an alt and mailed here, priced at its materials.
        local maker = ns.Cost and ns.Cost.MadeByName and ns.Cost.MadeByName(reagent.madeBy)
        if maker then
            label = L.Format("%s (made by %s)", label, maker)
        end

        -- Showing have/need inline is the whole point: it answers "can I make
        -- this" without a second screen.
        if reagent.shortfall > 0 then
            line.name:SetText(("%dx %s"):format(reagent.quantity, label))
            line.value:SetText(L.Format("need %d", reagent.shortfall))
            line.value:SetTextColor(Theme.Unpack("loss"))
        elseif reagent.source == "mine" then
            -- Costed at the player's own price from the Prices tab.
            line.name:SetText(L.Format("%dx %s |c%s(my price)|r", reagent.quantity, label, ns.COLORS.warn))
            line.value:SetText(Util.FormatMoney(reagent.lineCost, { short = true }))
            line.value:SetTextColor(Theme.Unpack("warn"))
        else
            line.name:SetText(("%dx %s"):format(reagent.quantity, label))
            line.value:SetText(Util.FormatMoney(reagent.lineCost, { short = true }))
            line.value:SetTextColor(Theme.Unpack("muted"))
        end

        line.frame:Show()
        anchor = line.frame
        y = y - 16
    end

    if shownCount < #reagents and room > 0 then
        local more = detail.moreLine
        more:ClearAllPoints()
        more:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, shownCount == 0 and -6 or 0)
        more:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -12, 0)
        more.label:SetText(L.Format("+%d more materials", #reagents - shownCount))
        more.reagents = reagents
        more:Show()
    end

    if analysis.priceable then
        detail.summary:Show()
        detail.costValue:SetText(Util.FormatMoney(analysis.totalCost))
        detail.yield = analysis.yield

        if analysis.undercut then
            -- An item auction that cannot be undercut by less than a silver is
            -- matched instead, and the label says so rather than implying a
            -- price below the rival's.
            detail.rivalLabel:SetText(analysis.matchedRival
                and L["Matching Rival:"] or L["Cheapest Rival:"])
            detail.rivalValue:SetText(WithYield(Util.FormatMoney(analysis.competitorPrice), analysis.yield))
            detail.rivalValue:SetTextColor(Theme.Unpack("muted"))
        elseif analysis.priceUncontested then
            -- Nobody is competing, so the price above is the markup over
            -- materials rather than anything the book says. Checked before
            -- "You hold lowest" below, which is the same situation described
            -- less usefully: what matters is where the price came from.
            -- What the Sell tab lists at; the sale price above is now the
            -- market value the profit is counted at.
            detail.rivalLabel:SetText(L["No Competition:"])
            detail.rivalValue:SetText(analysis.listsAt
                and WithYield(Util.FormatMoney(analysis.listsAt), analysis.yield)
                or L["materials + markup"])
            detail.rivalValue:SetTextColor(Theme.Unpack("profit"))
        elseif analysis.youHoldLowest then
            -- Your own auction is the cheapest. Undercutting it would just walk
            -- your own price down, so we hold at market and say so.
            detail.rivalLabel:SetText(L["You Hold Lowest:"])
            detail.rivalValue:SetText(L["no rival"])
            detail.rivalValue:SetTextColor(Theme.Unpack("profit"))
        elseif analysis.priceDerived then
            -- No scan has ever priced this one, so the sale price above is
            -- the material value plus the markup in Settings. Named
            -- differently from "None listed" below, which is an item the
            -- auction house has seen and simply has none of right now.
            detail.rivalLabel:SetText(L["Never Scanned:"])
            detail.rivalValue:SetText(L["from materials"])
            detail.rivalValue:SetTextColor(Theme.Unpack("warn"))
        elseif analysis.priceBasis == "vendor" then
            -- Nothing listed, and the price below is what a vendor pays:
            -- not an estimate, as "None listed" below would call it.
            detail.rivalLabel:SetText(L["None Listed:"])
            detail.rivalValue:SetText(L["no rival"])
            detail.rivalValue:SetTextColor(Theme.Unpack("muted"))
        else
            -- Nothing listed means no competition to undercut, so the number
            -- shown is an estimate rather than an observed price.
            detail.rivalLabel:SetText(L["None Listed:"])
            detail.rivalValue:SetText(L["estimate"])
            detail.rivalValue:SetTextColor(Theme.Unpack("warn"))
        end

        -- Your own listing, shown whenever you have one, so it is obvious
        -- whether the rival price above sits below or above where you already
        -- are. Hidden entirely when you have nothing listed.
        if analysis.ownListing then
            detail.ownLabel:Show()
            detail.ownValue:Show()
            detail.ownValue:SetText(WithYield(Util.FormatMoney(analysis.ownListing), analysis.yield))

            -- Undercut by a rival: your listing is not the one that sells.
            local beaten = analysis.competitorPrice
                and analysis.competitorPrice < analysis.ownListing
            detail.ownValue:SetTextColor(Theme.Unpack(beaten and "loss" or "profit"))
        else
            detail.ownLabel:Hide()
            detail.ownValue:Hide()
        end

        -- Valued at what a vendor pays when that beats the listing, which
        -- then takes no cut and no deposit. Disenchanted, the cut is the
        -- one on selling the materials, and there is no deposit.
        local toVendor = analysis.priceBasis == "vendor"
        local toEnchanter = analysis.priceBasis == "disenchant"

        detail.postLabel:SetText(toVendor and L["Vendor Pays:"]
            or toEnchanter and L["Disenchants To:"]
            -- List At: Average Price lists it higher than what is counted.
            or analysis.countsCheapest and L["Sells For:"] or L["You Post At:"])
        detail.postValue:SetText(WithYield(Util.FormatMoney(analysis.unitRevenue), analysis.yield))
        detail.postValue:SetTextColor(Theme.Unpack("accent"))

        if toVendor then
            detail.cutValue:SetText(L["none"])
            detail.cutValue:SetTextColor(Theme.Unpack("dim"))
        else
            detail.cutValue:SetText("-" .. Util.FormatMoney(analysis.cut))
            detail.cutValue:SetTextColor(Theme.Unpack("text"))
        end

        -- Only known once the item has been priced at an auction house.
        detail.depositNote = nil
        if toVendor or toEnchanter then
            detail.depositLabel:SetText(L["Deposit:"])
            detail.depositValue:SetText(L["none"])
            detail.depositValue:SetTextColor(Theme.Unpack("dim"))
        elseif analysis.depositKnown and (analysis.deposit or 0) <= 0 and analysis.depositHeld then
            -- Paid when listing and handed back with the sale, so it costs
            -- nothing here. Shown so the player knows to have it on hand.
            detail.depositLabel:SetText(L["Deposit:"])
            detail.depositValue:SetText(Util.FormatMoney(analysis.depositHeld))
            detail.depositNote = L["Back when it sells."]
            detail.depositValue:SetTextColor(Theme.Unpack("dim"))
        elseif analysis.depositKnown then
            detail.depositLabel:SetText(L["Deposit:"])
            detail.depositValue:SetText("-" .. Util.FormatMoney(analysis.deposit))
            detail.depositValue:SetTextColor(Theme.Unpack("muted"))
        else
            detail.depositLabel:SetText(L["Deposit:"])
            detail.depositValue:SetText(L["unknown"])
            detail.depositValue:SetTextColor(Theme.Unpack("dim"))
        end

        detail.profitValue:SetText(Util.FormatMoney(analysis.profit))
        detail.profitValue:SetTextColor(Theme.ProfitColor(analysis.profit))

        -- What each way makes, when there is more than one to compare.
        -- Something that can be disenchanted but whose materials have no
        -- price yet says so on its row.
        local lines = ns.Profit.DescribeWays and ns.Profit:DescribeWays(analysis) or {}
        local byWay = {}
        for _, line in ipairs(lines) do byWay[line.way] = line end

        for way, pair in pairs(detail.wayRows) do
            local value, label = pair[1], pair[2]
            local line = byWay[way]
            local unscanned = way == "disenchant" and analysis.disenchantable == true
                and not analysis.disenchantValue

            label:SetShown(line ~= nil or unscanned)
            value:SetShown(line ~= nil or unscanned)
            if way == "disenchant" and type(rawget(detail, "breaksInto")) == "table" then
                detail.breaksInto:SetShown(line ~= nil)
            end

            if line then
                local text = Util.FormatMoney(line.profit, { short = true })
                if line.note then text = text .. "  " .. line.note end
                value:SetText(text)
                value:SetTextColor(Theme.ProfitColor(line.profit))
                label:SetTextColor(Theme.Unpack(line.chosen and "accent" or "muted"))
            elseif unscanned then
                value:SetText(L["materials not scanned"])
                value:SetTextColor(Theme.Unpack("dim"))
                label:SetTextColor(Theme.Unpack("muted"))
            end
        end

        UpdateTimeRows(detail, analysis)
        UpdateHourRows(detail, analysis)

        LayoutSummary(detail)
    end

    -- After the summary, which decides how much room the graph has.
    if UpdateGraph(detail, analysis) then
        for _, line in ipairs(detail.reagentLines) do line.frame:Hide() end
        detail.moreLine:Hide()
    end

    -- Limit control reflects the override if there is one, else the default.
    if analysis.outputItemID then
        detail.limitLabel:Show()
        detail.limitBox:Show()
        detail.limitHint:Hide()

        -- Not over a number being typed: a bag update mid-typing put the
        -- old limit back and the next key landed after it (1, then 5 from
        -- the redraw, then 2, saved as 52). A different craft does replace
        -- it, and drops the half-typed number with it.
        local box = detail.limitBox
        local typing = box.editBox.HasFocus and box.editBox:HasFocus()
        if not typing then
            box:SetValue(analysis.baseLimit or analysis.postLimit or 0, true)
        elseif newCraft then
            box:SetValue(analysis.baseLimit or analysis.postLimit or 0, true)
            box.editBox:ClearFocus()
        end

        -- Whose number it is: the item's own in white with its x, else
        -- greyed, its profession's or the usual one.
        local source, profession, professionName
        if ns.Auctions.GetLimit then
            local ok, _, from, name = pcall(ns.Auctions.GetLimit, ns.Auctions, analysis.outputItemID)
            if ok then source, profession = from, name end
        end
        if profession and ns.Auctions.ProfessionLabel then
            professionName = ns.Auctions:ProfessionLabel(profession)
        end
        professionName = professionName or profession
        local own = source == "item"
        box.editBox:SetTextColor(Theme.Unpack(own and "text" or "dim"))
        local raised = own and ns.SellOut and ns.SellOut.GetRaised
            and ns.SellOut:GetRaised(analysis.outputItemID)
        if raised and raised.lowered and ns.db.postLimits and raised.to == ns.db.postLimits[analysis.outputItemID] then
            box.sourceTip = L.Format("Lowered from %d to %d because it came back unsold 3 times in a row. Click x to use the usual number again.",
                raised.from or 0, raised.to or 0)
        elseif raised and ns.db.postLimits and raised.to == ns.db.postLimits[analysis.outputItemID] then
            box.sourceTip = L.Format("Raised from %d to %d because every copy you listed sold. Click x to use the usual number again.",
                raised.from or 0, raised.to or 0)
        elseif own then
            box.sourceTip = L["Set for this item only. Click x to use the usual number again."]
        elseif source == "profession" then
            box.sourceTip = L.Format("From %s in Settings. Type a number to set it for this item only.", professionName)
        else
            box.sourceTip = L["The usual amount from Settings. Type a number to set it for this item only."]
        end
        detail.limitClear:SetShown(own)
        detail.limitHint:ClearAllPoints()
        detail.limitHint:SetPoint("LEFT", own and detail.limitClear or box, "RIGHT", 6, 0)
        detail.limitHint:SetPoint("RIGHT", detail, "RIGHT", -12, 0)

        -- Spell out where the stock is, so a hidden craft is explicable.
        local parts = {}
        if (analysis.posted or 0) > 0 then
            parts[#parts + 1] = L.Format("%d listed", analysis.posted)
        end
        if (analysis.onHand or 0) > 0 then
            parts[#parts + 1] = L.Format("%d held", analysis.onHand)
        end
        -- Named separately from "held": an item in the mailbox is one that came
        -- back from a listing that did not sell, which is worth knowing.
        if (analysis.inMail or 0) > 0 then
            parts[#parts + 1] = L.Format("%d in mail", analysis.inMail)
        end
        if (analysis.queuedElsewhere or 0) > 0 then
            parts[#parts + 1] = L.Format("%d queued", analysis.queuedElsewhere)
        end

        local where = #parts > 0 and table.concat(parts, ", ") or L["none yet"]
        if source == "profession" then
            where = L.Format("From %s. %s", professionName, where)
        end
        -- A fast seller's limit is the box's number plus the extra; said
        -- here, since the box shows only the number set.
        if (analysis.fastSellerExtra or 0) > 0 then
            where = L.Format("%s, +%d fast seller", where, analysis.fastSellerExtra)
        end

        if analysis.postLimit and analysis.postLimit > 0 and analysis.waitingForLow then
            detail.limitHint:SetText(L.Format("%s, restock at %d", where, analysis.restockAt or 0))
            detail.limitHint:SetTextColor(Theme.Unpack("warn"))
        elseif analysis.postLimit and analysis.postLimit > 0 then
            detail.limitHint:SetText(L.Format("%s, room for %d", where, analysis.postRoom or 0))
            detail.limitHint:SetTextColor(Theme.Unpack(
                analysis.atPostLimit and "warn" or "dim"))
        elseif analysis.learnedLimit then
            -- No number set: Queue All keeps what your sales taught.
            detail.limitHint:SetText(L.Format("%s, learned %d from your sales", where, analysis.learnedLimit))
            detail.limitHint:SetTextColor(Theme.Unpack("dim"))
        elseif (analysis.stockDivisor or 1) > 1 then
            -- Say out loud that the list order is not pure profit. A craft
            -- sitting lower than its profit suggests, with no explanation, is
            -- exactly the sort of thing that reads as a bug.
            detail.limitHint:SetText(L.Format("%s, so ranked as %s",
                where, Util.FormatMoney(
                    (analysis.profit or 0) > 0
                        and (analysis.profit / analysis.stockDivisor)
                        or analysis.profit)))
            detail.limitHint:SetTextColor(Theme.Unpack("dim"))
        elseif #parts > 0 then
            detail.limitHint:SetText(where)
            detail.limitHint:SetTextColor(Theme.Unpack("dim"))
        else
            detail.limitHint:SetText(source == "profession" and where or L["none on hand"])
            detail.limitHint:SetTextColor(Theme.Unpack("dim"))
        end
    else
        detail.limitLabel:Hide()
        detail.limitBox:Hide()
        detail.limitClear:Hide()
        detail.limitHint:Hide()
    end

    -- Crafts, not items, and what Max would write: 0 once the limit is
    -- reached. Floored at 1, the box said 1 at "room for 0" and Add queued
    -- one past the limit.
    local suggested = ns.Profit.MaxCrafts(analysis.craftableNow, analysis.roomInCrafts,
        analysis.learnedRoomInCrafts)
    if newCraft then detail.quantity:SetText(tostring(suggested)) end

    -- At the limit, the stock line on the box's hover says so in its own
    -- words ("room for 0"); the profit keeps the top (2026-12-04).
end

--------------------------------------------------------------------------------
-- Filtering
--------------------------------------------------------------------------------

--- The list's width, or nil while it is not known yet.
local function ListRoom()
    local frame = widgets.headingFrame
    local ok, room = pcall(function() return frame and frame:GetWidth() end)
    if ok and type(room) == "number" and room > 0 then return room end
    return nil
end

-- Room left of the columns: the marks, the icon and the name's least.
local NAME_LEFT = 8 + MARK_GUTTER + ICON_GUTTER + 4

--- The ticked columns the list wants, left to right as they are drawn.
local function Strip()
    local strip = {}
    for index = #COLUMNS, 1, -1 do
        local column = COLUMNS[index]
        if ns.Columns:Shown("profit", column) and ColumnWanted(column) then strip[#strip + 1] = column end
    end
    return strip
end

--- Whether the strip's columns from `first` on all fit beside the names.
local function StripFits(strip, first, room)
    local used = 8 + NAME_LEFT + NAME_MIN
    for index = first, #strip do used = used + strip[index].width + 6 end
    return used <= room
end

--- The columns set aside for room, leaving out those `off` to the side
--- and never the `pinned` one.
local function SqueezeFor(room, off, pinned)
    local order = SQUEEZE_ORDER
    if pinned then
        order = {}
        for _, key in ipairs(SQUEEZE_ORDER) do
            if key ~= pinned then order[#order + 1] = key end
        end
    end
    return ns.Columns:Squeeze("profit", COLUMNS, room, {
        order = order, nameMin = NAME_MIN, left = NAME_LEFT,
        visible = function(column) return not off[column.key] and ColumnWanted(column) end })
end

--- Work out which columns fit the headings' width (the list's) and where
--- the sideways bar is; a width not known yet sets nothing aside. A change
--- moves layoutVersion, so the rows lay themselves out again on their next
--- draw.
local function Squeeze()
    local room = ListRoom()
    local strip = Strip()

    -- Other columns ticked, or Per Day, All Characters or Disenchant
    -- turned: the bar starts over.
    local stripKeys = {}
    for index, column in ipairs(strip) do stripKeys[index] = column.key end
    local stripKey = table.concat(stripKeys, ",")
    if stripKey ~= sideways.strip then
        sideways.strip = stripKey
        sideways.at = nil
    end

    -- The list as drawn when the bar is left alone, and its first column.
    local home = SqueezeFor(room, {}, nil)
    sideways.home = 1
    for index, column in ipairs(strip) do
        if not home[column.key] then
            sideways.home = index
            break
        end
    end

    -- How far right the bar goes: the first column from which every
    -- column to its right fits.
    local high = 1
    if room then
        while high < #strip and not StripFits(strip, high, room) do high = high + 1 end
    end
    sideways.high = math.max(high, sideways.home)
    if sideways.high <= 1 then
        sideways.at = nil
    elseif sideways.at then
        sideways.at = math.max(1, math.min(sideways.high, sideways.at))
    end

    scrolledOff = {}
    squeezed = {}
    if sideways.at then
        for index = 1, sideways.at - 1 do scrolledOff[strip[index].key] = true end
        local pinned = strip[sideways.at] and strip[sideways.at].key
        for key in pairs(SqueezeFor(room, scrolledOff, pinned)) do squeezed[key] = true end
    else
        for key in pairs(home) do squeezed[key] = true end
    end

    local keys = {}
    for _, column in ipairs(COLUMNS) do
        if squeezed[column.key] or scrolledOff[column.key] then keys[#keys + 1] = column.key end
    end
    local key = table.concat(keys, ",")
    if key ~= squeezedKey then
        squeezedKey = key
        layoutVersion = layoutVersion + 1
    end
end

--- A sort holds while its column is only out of room or off to the side.
local function SortKept(key)
    for _, column in ipairs(COLUMNS) do
        if column.key == key then return ns.Columns:Shown("profit", column) and ColumnWanted(column) end
    end
    return false
end

ApplyHeadingLayout = function()
    if not widgets.headings then return end
    Squeeze()

    local offset = -8
    for _, column in ipairs(COLUMNS) do
        local heading = widgets.headings[column.key]

        if IsColumnVisible(column) then
            heading:SetPoint("RIGHT", offset, 0)
            heading:SetWidth(column.width)
            heading:Show()
            offset = offset - column.width - 6
        else
            heading:Hide()
        end
    end

    if widgets.sorter then widgets.sorter:Sync(SortKept) end
    if widgets.sideways then widgets.sideways:Update() end
end

--------------------------------------------------------------------------------
-- The sideways bar
--------------------------------------------------------------------------------

local SIDEWAYS_HEIGHT = 14
local SIDEWAYS_ARROW = 18
local SIDEWAYS_THUMB_MIN = 24
-- Clear of the tabs and Queue All under it, and close under the rows.
local SIDEWAYS_ABOVE = 32
local SIDEWAYS_UNDER = 2
local SORT_ARROW = [[Interface\AddOns\]] .. (ns.ADDON_NAME or "Blackthornes_TS") .. [[\Media\Frame\SortArrow]]

--- Shift held, read safely.
local function ShiftDown()
    local ok, down = pcall(function() return IsShiftKeyDown and IsShiftKeyDown() end)
    return ok and down == true
end

--- The bar sits under the list, as wide as the columns, with an arrow at
--- each end. Shown only while the ticked columns don't all fit; then the
--- list gives it room at its foot. `onMoved` redraws the rows.
local function BuildSideways(container, list, onMoved)
    local bar = CreateFrame("Frame", nil, container)
    bar:SetHeight(SIDEWAYS_HEIGHT)
    -- Right under the rows, from where the columns start to the list's
    -- right edge; in from it while the list's own scroll bar shows.
    function bar:Fit(scrollbarShown)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", list, "BOTTOMLEFT", NAME_LEFT + NAME_MIN, -SIDEWAYS_UNDER)
        self:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", scrollbarShown and -10 or 0, -SIDEWAYS_UNDER)
    end
    bar:Fit(false)
    bar:EnableMouseWheel(true)
    bar:Hide()

    local function Arrow(way)
        local button = Widgets.CreateButton(bar, "", function()
            if bar.Step then bar:Step(way == "left" and -1 or 1) end
        end, { width = SIDEWAYS_ARROW, height = SIDEWAYS_HEIGHT })
        local tex = button:CreateTexture(nil, "OVERLAY")
        tex:SetSize(10, 10)
        tex:SetPoint("CENTER", 0, 0)
        tex:SetTexture(SORT_ARROW)
        -- The sort arrow points down; turned on its side (each corner's
        -- spot on the art: top left, bottom left, top right, bottom right).
        if way == "left" then
            tex:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
        else
            tex:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1)
        end
        tex:SetVertexColor(Theme.Unpack("accent"))
        button.arrow = tex
        return button
    end

    bar.left = Arrow("left")
    bar.left:SetPoint("LEFT", bar, "LEFT", 0, 0)
    bar.right = Arrow("right")
    bar.right:SetPoint("RIGHT", bar, "RIGHT", 0, 0)

    local track = CreateFrame("Frame", nil, bar)
    track:SetPoint("TOPLEFT", bar.left, "TOPRIGHT", 3, -3)
    track:SetPoint("BOTTOMRIGHT", bar.right, "BOTTOMLEFT", -3, 3)
    track:EnableMouse(true)
    bar.track = track

    local back = track:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(track)
    back:SetColorTexture(Theme.Unpack("panel"))

    local thumb = track:CreateTexture(nil, "ARTWORK")
    thumb:SetColorTexture(Theme.Unpack("metal"))
    thumb:SetPoint("TOP", track, "TOP", 0, 0)
    thumb:SetPoint("BOTTOM", track, "BOTTOM", 0, 0)
    bar.thumb = thumb
    -- Dressed and lit as the list's own scroll bar is, while the mouse is
    -- on the track (the arrows light themselves). In the Blizzard window
    -- style that is the game's knob, turned on its side here.
    Widgets.LightThumb(track, thumb)
    if rawget(thumb, "blizzard") then
        pcall(thumb.SetTexCoord, thumb, 0.8, 0.125, 0.2, 0.125, 0.8, 0.875, 0.2, 0.875)
    end

    bar.min, bar.max, bar.value = 1, 1, 1

    local function TrackWidth()
        local ok, width = pcall(track.GetWidth, track)
        return ok and type(width) == "number" and width or 0
    end

    local function ThumbWidth()
        local positions = (bar.max - bar.min) + 1
        return math.max(SIDEWAYS_THUMB_MIN, math.floor(TrackWidth() / math.max(1, positions)))
    end

    local function Place()
        local size = ThumbWidth()
        local room = math.max(0, TrackWidth() - size)
        local span = bar.max - bar.min
        local x = span > 0 and room * (bar.value - bar.min) / span or 0
        thumb:SetWidth(size)
        bar.thumbX = math.floor(x + 0.5)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPLEFT", track, "TOPLEFT", math.floor(x + 0.5), 0)
        thumb:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", math.floor(x + 0.5), 0)
        for _, button in ipairs({ bar.left, bar.right }) do
            local open = (button == bar.left) and bar.value > bar.min or (button == bar.right and bar.value < bar.max)
            button:SetEnabled(open)
            -- At the end it points nowhere: its arrow goes dim.
            if button.arrow then button.arrow:SetVertexColor(Theme.Unpack(open and "accent" or "dim")) end
        end
    end
    track:SetScript("OnSizeChanged", Place)

    function bar:GetMinMaxValues() return self.min, self.max end
    function bar:GetValue() return self.value end

    --- Points the bar at a column; the list redraws if that moved anything.
    function bar:SetValue(value)
        value = math.floor((tonumber(value) or self.min) + 0.5)
        value = math.max(self.min, math.min(self.max, value))
        if value == self.value then return end
        self.value = value
        sideways.at = value ~= sideways.home and value or nil
        local before = squeezedKey
        ApplyHeadingLayout()
        if squeezedKey ~= before and onMoved then onMoved() end
    end

    function bar:Step(by) self:SetValue(self.value + by) end

    --- Follows the list: where the bar is, how far it goes, and whether it
    --- shows at all.
    function bar:Update()
        local shown = sideways.high > 1
        self.min, self.max = 1, math.max(1, sideways.high)
        self.value = sideways.at or sideways.home
        if shown ~= self:IsShown() then
            self:SetShown(shown)
            list:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -DETAIL_WIDTH - 16,
                shown and (SIDEWAYS_ABOVE + SIDEWAYS_HEIGHT + SIDEWAYS_UNDER) or 24)
        end
        Place()
    end

    -- Drag the thumb, or click the track to jump there.
    local function CursorAt()
        local left = track:GetLeft()
        if type(left) ~= "number" or type(GetCursorPosition) ~= "function" then return nil end
        local x = GetCursorPosition()
        if type(x) ~= "number" then return nil end
        local scale = track:GetEffectiveScale()
        if type(scale) ~= "number" or scale <= 0 then scale = 1 end
        return x / scale - left
    end
    local function ValueAt(pos)
        local room = TrackWidth() - ThumbWidth()
        if room <= 0 then return bar.min end
        return bar.min + math.max(0, math.min(room, pos)) / room * (bar.max - bar.min)
    end
    track:SetScript("OnMouseDown", function(self, button)
        if button ~= nil and button ~= "LeftButton" then return end
        local pos = CursorAt()
        if not pos then return end
        -- Caught on the thumb, it is held where it was caught; off it, its
        -- middle jumps under the cursor.
        local size, at = ThumbWidth(), bar.thumbX or 0
        local grab = (pos >= at and pos <= at + size) and (pos - at) or size / 2
        bar:SetValue(ValueAt(pos - grab))
        self:SetScript("OnUpdate", function()
            local now = CursorAt()
            if now then bar:SetValue(ValueAt(now - grab)) end
        end)
    end)
    local function StopDrag(self) self:SetScript("OnUpdate", nil) end
    track:SetScript("OnMouseUp", StopDrag)
    track:SetScript("OnHide", StopDrag)

    -- The wheel over the bar moves it; over the list, with Shift held.
    bar:SetScript("OnMouseWheel", function(_, delta) bar:Step(delta > 0 and -1 or 1) end)
    local listWheel = list:GetScript("OnMouseWheel")
    list:SetScript("OnMouseWheel", function(self, delta)
        if bar:IsShown() and ShiftDown() then
            bar:Step(delta > 0 and -1 or 1)
            return
        end
        if listWheel then listWheel(self, delta) end
    end)

    list.sideways = bar
    return bar
end

--- How wide the filter row runs: the profession and Profit: boxes, the
--- search, then each switch with its gap.
local function ToolbarWidth(switches, professionWidth, methodWidth, searchWidth)
    local width = professionWidth + 8 + methodWidth + 8 + searchWidth
    for _, part in ipairs(switches) do
        local ok, each = pcall(part.GetWidth, part)
        width = width + 12 + (ok and tonumber(each) or 0)
    end
    return width
end

--- Where the filter row's parts go in `room` (a player's screenshot,
--- 2026-12-18: at Larger text the row ran past the window and the search
--- box's words ran into the first switch). One line while it fits, the
--- search box giving up room first, then the Profit: box. Too long even
--- then, the switches move to lines of their own under it, over the list
--- and clear of the craft pane, as evenly filled as they go; the search
--- box then takes the rest of the first line. The search box is never
--- narrower than its words (`searchLeast`).
---
--- Returns { method, search, lines, height, spots }: the two boxes'
--- widths, how many lines and how tall, and each switch's { x, line }.
local function PlanToolbar(room, widths, searchLeast)
    local full = math.max(Widgets.SEARCH_WIDTH or 170, searchLeast or 0)
    local least = math.max(SEARCH_MIN, searchLeast or 0)
    local lead = PROFESSION_WIDTH + 8 + METHOD_WIDTH + 8
    local switches = 0
    for _, width in ipairs(widths) do switches = switches + 12 + width end

    local plan = { method = METHOD_WIDTH, search = full, lines = 1, spots = {} }
    local over = lead + full + switches - room
    if over > 0 then
        local give = math.min(over, full - least)
        plan.search, over = full - give, over - give
        give = math.max(0, math.min(over, METHOD_WIDTH - METHOD_MIN))
        plan.method, over = METHOD_WIDTH - give, over - give
    end

    if over <= 0 then
        local x = lead - (METHOD_WIDTH - plan.method) + plan.search
        for index, width in ipairs(widths) do
            plan.spots[index] = { x = x + 12, line = 1 }
            x = x + 12 + width
        end
    else
        plan.method = METHOD_WIDTH
        plan.search = math.max(least, room - lead)
        -- The switches' own lines stop where the craft pane starts.
        local lineRoom = room - DETAIL_WIDTH - 8
        local function Pack(most)
            local spots, x, line, onLine = {}, 0, 2, 0
            for index, width in ipairs(widths) do
                if onLine > 0 and (x + width > lineRoom or onLine >= most) then
                    line, x, onLine = line + 1, 0, 0
                end
                spots[index] = { x = x, line = line }
                x, onLine = x + width + 12, onLine + 1
            end
            return spots, line
        end
        -- As many lines as it takes, then as even as that many allow.
        local spots, lines = Pack(#widths)
        local even, evenLines = Pack(math.ceil(#widths / (lines - 1)))
        if evenLines == lines then spots = even end
        plan.spots, plan.lines = spots, lines
    end
    plan.height = plan.lines * TOOLBAR_LINE + (plan.lines - 1) * TOOLBAR_GAP
    return plan
end

--- Is "Hide Camp Crafts:" on? (Logic/Profit.lua; the tests may load
--- this file without it.)
local function HidesCamp()
    return ns.Profit ~= nil and ns.Profit.HidesCamp ~= nil and ns.Profit.HidesCamp() == true
end

--- What the list's order was worked out for. While it stays the same, rows
--- keep their places: queueing a craft counts it as stock you will have and
--- ranks it lower, so a right-click to queue dropped the row from under the
--- cursor and the next click queued a different craft. The order is worked
--- out afresh when a filter, the sort or the search changes, or when the tab
--- is opened again.
local function OrderKey()
    return table.concat({ tostring(state.accountWide), tostring(state.ignorePostLimit),
        tostring(state.sortBy), tostring(state.craftableOnly),
        tostring(state.includeUnpriceable), tostring(state.profession),
        tostring(Method()), tostring(HidesCamp()), state.search or "" }, "|")
end

--- The empty list's words when some professions have minimums of their
--- own: the one picked by name, else that some have their own. False
--- when the profession picked has none, so today's words stay.
local function ShowProfessionHidden(hidden)
    local best = hidden[1]
    local bestText = Util.FormatMoney(best and best.profit or 0, { noColor = true, short = true })

    if state.profession then
        local profit, margin, profession = ns.Profit:MinimumsFor({ skillLineID = state.profession })
        if not profession then return false end
        local name = ns.Auctions and ns.Auctions.ProfessionLabel
            and ns.Auctions:ProfessionLabel(profession) or profession
        local floor = Util.FormatMoney(profit or 0, { noColor = true, short = true })
        widgets.emptyLabel:SetText(#hidden == 1
            and L.Format("%d craft hidden by your minimums in Settings.\n%s asks for %s profit and %d%% margin.\nThe best right now makes %s.",
                #hidden, name, floor, margin or 0, bestText)
            or L.Format("%d crafts hidden by your minimums in Settings.\n%s asks for %s profit and %d%% margin.\nThe best right now makes %s.",
                #hidden, name, floor, margin or 0, bestText))
        return true
    end

    widgets.emptyLabel:SetText(#hidden == 1
        and L.Format("%d craft hidden by your minimums in Settings.\nSome professions have their own.\nThe best right now makes %s.",
            #hidden, bestText)
        or L.Format("%d crafts hidden by your minimums in Settings.\nSome professions have their own.\nThe best right now makes %s.",
            #hidden, bestText))
    return true
end

--- What the list asks the ranking for.
local function RankOptions()
    local key = OrderKey()
    if key ~= state.orderKey then
        state.orderKey, state.heldOrder = key, nil
    end

    return {
        accountWide = state.accountWide,
        ignorePostLimit = state.ignorePostLimit,
        sortBy = state.sortBy,
        craftableOnly = state.craftableOnly,
        includeUnpriceable = state.includeUnpriceable,
        hideCamp = HidesCamp(),
        skillLineID = state.profession,
        method = Method(),
        keepOrder = state.heldOrder,
        near = true,
    }
end

--- The ranking narrowed to the search, its order held for the next redraw.
--- The crafts that almost pay wait in state.near for Draw; only the ones
--- that belong on the list are returned, so Queue All takes no others.
local function Narrow(ranked, near)
    if state.search ~= "" then
        local needle = state.search:lower()
        local function Named(list)
            local filtered = {}
            for _, analysis in ipairs(list or {}) do
                if (analysis.name or ""):lower():find(needle, 1, true) then
                    filtered[#filtered + 1] = analysis
                end
            end
            return filtered
        end
        ranked, near = Named(ranked), Named(near)
    end

    -- The rows that almost pay are held too, after the rest: queueing one up
    -- to its limit must not make it vanish under the cursor either.
    state.heldOrder = {}
    for index, analysis in ipairs(ranked) do
        state.heldOrder[analysis.recipeID] = index
    end
    state.near = near or {}
    for index, analysis in ipairs(state.near) do
        state.heldOrder[analysis.recipeID] = #ranked + index
    end

    return ranked
end

-- The last ranking worked out, before the search narrowed it, with what it
-- was worked out from. Typing in the search box narrows this instead of
-- analysing every recipe again on each key (SearchChanged).
local kept = nil

--- Everything but the search that the ranking is made from.
local function RankedFrom()
    return table.concat({ tostring(state.accountWide), tostring(state.ignorePostLimit),
        tostring(state.sortBy), tostring(state.craftableOnly),
        tostring(state.includeUnpriceable), tostring(state.profession), tostring(Method()),
        tostring(HidesCamp()), tostring(ns.Prices and ns.Prices.changes), tostring(ns.Inventory and ns.Inventory.changes),
        tostring(ns.Config and ns.Config.changes) }, "|")
end

local function Keep(from, ranked, near)
    local copy = {}
    for index, analysis in ipairs(ranked) do copy[index] = analysis end
    kept = { results = copy, near = near, from = from }
    return ranked, near
end

local function BuildList()
    local from = RankedFrom()
    return Narrow(Keep(from, ns.Profit:GetRanked(RankOptions())))
end

-- Picking the tab analysed every recipe in one frame, a stall with a few
-- hundred recipes and a long one with every character's (the owner's
-- report, 2026-11-21, swapping tabs at the auction house). When the tab is
-- picked the list now keeps the rows it had and the ranking runs a few
-- recipes a frame (Profit:BeginRanked, RankOne, FinishRanked: the same
-- steps GetRanked takes), then the list is drawn from it. Any other
-- refresh (a click, a price) still answers at once and drops a ranking
-- under way. Since 2026-12-04 the bags and coins rank across frames too
-- (UI:RefreshActiveTabOverFrames), and so does the first draw, under
-- "Working it out...": it used to be made at login, with the window shut.
local SLICE_MS = 4
local spreadNext = false
local ranking = nil
-- Item names came while a ranking ran: rank once more when it is done.
local namesCame = false
-- Still on this tab's My Crafts view; set once the views are made.
local StillShowing = function() return true end

local function StopRanking()
    local worker = ranking
    ranking = nil
    namesCame = false
    if worker then worker:Cancel() end
end

local Draw
-- Set when the cards are made (see PlaceCards).
local FitCards

--- Rank across frames, then draw. False when it must be done at once.
local RankInSlices
function RankInSlices()
    if not (Util and type(Util.NewWorker) == "function"
        and ns.Profit.BeginRanked and ns.Profit.RankOne and ns.Profit.FinishRanked) then
        return false
    end

    -- Never drawn (the list is no longer worked out at login): say so
    -- while the first ranking runs, where an empty list's words go.
    if not state.drawn and widgets.emptyLabel then
        if Widgets.EmptyAction then Widgets.EmptyAction(widgets.emptyLabel, nil) end
        widgets.emptyLabel:SetText(L["Working it out"])
        widgets.emptyLabel:Show()
    end

    local steps = ns.Profit:BeginRanked(RankOptions())
    local from = RankedFrom()
    local worker
    worker = Util.NewWorker({
        budgetMs = SLICE_MS,
        onItem = function(item)
            if ranking ~= worker then return end
            -- Another tab or view was picked, or the window shut: the next
            -- time this one shows it ranks afresh.
            if not StillShowing() then
                StopRanking()
                return
            end
            ns.Profit:RankOne(steps, item)
        end,
        onDone = function()
            if ranking ~= worker then return end
            local again = namesCame
            ranking, namesCame = nil, false
            if not StillShowing() then return end
            -- Kept only when nothing moved while it was worked out.
            local ranked, near = ns.Profit:FinishRanked(steps)
            if from == RankedFrom() then Keep(from, ranked, near) else kept = nil end
            Draw(Narrow(ranked, near))
            if again then RankInSlices() end
        end,
    })
    ranking = worker
    worker:Start(steps.items)
    return true
end

--- The English name of a My Crafts profession choice (a skill line), or
--- nil when it is none of the known ones.
local function EnglishOfLine(skillLineID, text)
    local Profit = ns.Profit
    local english = Profit and Profit.ProfessionOfLine and Profit.ProfessionOfLine(skillLineID)
    if not english and text and ns.Recipes and ns.Recipes.EnglishProfessionName then
        local ok, name = pcall(ns.Recipes.EnglishProfessionName, text)
        if ok then english = name end
    end
    return english
end

--- Take the profession picked on All Recipes or Recipes to Learn
--- (Profit.PickProfession), once per pick. A profession with no crafts
--- here leaves the list on All professions.
local function AdoptPickedProfession()
    local dropdown = widgets.professionDropdown
    local Profit = ns.Profit
    if not (dropdown and Profit and Profit.PickedProfession) then return end
    local version, english = Profit.PickedProfession()
    if version == (state.pickSeen or 0) then return end
    state.pickSeen = version

    local value
    if english then
        for _, option in ipairs(dropdown.options or {}) do
            if option.value ~= nil and not option.header
                and EnglishOfLine(option.value, option.text) == english then
                value = option.value
                break
            end
        end
    end
    dropdown:SetValue(value)
    state.profession = value
end

local function Refresh()
    if not widgets.list then return end

    AdoptPickedProfession()
    -- All Recipes has the same Hide Camp Crafts switch.
    if widgets.hideCamp then widgets.hideCamp:SetChecked(HidesCamp()) end

    -- Recipes to Learn can change the Profit: choice too. VIA shows only
    -- when more than one way can win, so the headings follow.
    local method = Method() or "best"
    if widgets.methodDropdown and state.shownMethod ~= method then
        widgets.methodDropdown:SetValue(method)
        if state.shownMethod ~= nil then
            layoutVersion = layoutVersion + 1
            ApplyHeadingLayout()
        end
        state.shownMethod = method
    end

    StopRanking()
    local spread = spreadNext
    spreadNext = false
    if spread and RankInSlices() then return end

    Draw(BuildList())
end

--- The search box changed: narrow the ranking already worked out. Rows
--- held in place past the listing limit leave, as a fresh ranking would
--- have them (Profit:RankAgain). Anything else changed too, or no ranking
--- is kept, and it is all worked out afresh.
local function SearchChanged()
    local last = kept
    if not (widgets.list and last and not ranking and ns.Profit.RankAgain
        and last.from == RankedFrom()) then
        return Refresh()
    end
    Draw(Narrow(ns.Profit:RankAgain(last.results, RankOptions(), last.near)))
end

--- The name under Best Right Now: gold under the mouse, else its rarity.
local function ColorBest()
    local first = widgets.cardPanels and widgets.cardPanels[1]
    if not (first and widgets.best) then return end
    if first.pick and first.pick.hovered then
        first.value:SetTextColor(Theme.Unpack("accentHi"))
    else
        Theme.SetItemNameColor(first.value, widgets.best.outputItemID, "text")
    end
end

--- Show a craft in the detail pane, and light its row.
local function Pick(analysis)
    state.selected, state.picked = analysis, true
    local fresh = ns.Profit:Analyse(analysis.recipeID, nil, Method())
    UpdateDetail(fresh)
    return fresh
end

--- The three cards over the list: the craft that pays most each, how many
--- of the crafts in view pay, and how long ago prices were read.
local function UpdateCards(data)
    local panels = widgets.cardPanels
    if not panels then return end

    local best, paying = nil, 0
    for _, analysis in ipairs(data) do
        if analysis.priceable and (analysis.profit or 0) > 0 then
            paying = paying + 1
            local each = analysis.profitPerUnit or analysis.profit
            if not best or each > (best.profitPerUnit or best.profit) then best = analysis end
        end
    end

    local first = panels[1]
    widgets.best = best
    if first.pick then first.pick:SetShown(best ~= nil) end
    if best then
        first.value:SetText(best.name or "")
        ColorBest()
        first.note:SetText(L.Format("%s each", "+" .. Util.FormatMoney(best.profitPerUnit or best.profit)))
    else
        first.value:SetText("--")
        first.value:SetTextColor(Theme.Unpack("dim"))
        first.note:SetText("")
    end

    -- Every craft in view, the ones with no price or a loss too.
    local all = state.accountWide and ns.Recipes.GetAccountWide and ns.Recipes:GetAccountWide(true)
        or ns.Recipes:GetAll() or {}
    local total = 0
    for _, recipe in pairs(all) do
        if type(recipe) == "table" and recipe.outputItemID
            and (not state.profession or recipe.skillLineID == state.profession) then
            total = total + 1
        end
    end
    local second = panels[2]
    second.value:SetText(tostring(paying))
    second.value:SetTextColor(Theme.Unpack(paying > 0 and "profit" or "dim"))
    second.note:SetText(L.Format("of %d", math.max(total, #data)))

    local third = panels[3]
    local last = ns.Prices.GetLastScan and ns.Prices:GetLastScan()
    third.value:SetText(last and Util.FormatAgeAgo(math.max(0, time() - last)) or L["never"])
    local stale = not last or time() - last > (ns.Config:Get("staleAfterSeconds") or 172800)
    third.value:SetTextColor(Theme.Unpack(stale and "warn" or "text"))
    third.note:SetText("")
    if FitCards then
        FitCards()
    end
end

--- The crafts that minimums keep off the list, for its message when it is
--- empty.
local function HiddenByMinimums()
    return ns.Profit:GetRanked({
        accountWide = state.accountWide,
        ignorePostLimit = state.ignorePostLimit,
        craftableOnly = state.craftableOnly,
        includeUnpriceable = state.includeUnpriceable,
        hideCamp = HidesCamp(),
        skillLineID = state.profession,
        method = Method(),
        minProfit = 0,
        minMargin = 0,
    })
end

--- How many rows of the usual height the list holds, and its size in short.
local function NearFit()
    local okHeight, height = pcall(widgets.list.GetHeight, widgets.list)
    local okWidth, width = pcall(widgets.list.GetWidth, widgets.list)
    if not okHeight or type(height) ~= "number" then return 0, "" end
    local rows = math.floor((height + 0.5) / Widgets.RowHeight(ROW_HEIGHT))
    return rows, rows .. ":" .. tostring(okWidth and width)
end

-- The size the list was last filled for. Filling it can bring in the bar
-- under it, which changes its size and back again; without this, each change
-- would fill it once more without end.
local filledFor, refillWaiting

--- Put the crafts on the list and, in the room they leave, the ones that
--- almost pay under their own heading: whole rows only, and none when the
--- list is full. The headings sort the crafts that pay; these stay smallest
--- loss first.
local function FillList(data, near)
    local list = widgets.list
    local count = 0
    filledFor = nil
    if #near > 0 then
        local fit
        fit, filledFor = NearFit()
        count = math.min(NEAR_MOST, #near, fit - #data - 1)
    end
    local offset = list.offset

    while count > 0 do
        local rows = {}
        for index, analysis in ipairs(data) do rows[index] = analysis end
        rows[#rows + 1] = NEAR_HEADING
        for index = 1, count do rows[#rows + 1] = near[index] end
        list:SetData(rows)
        -- A long name wraps its row taller: then fewer fit.
        if not list.canScroll then break end
        count = count - 1
    end

    if count <= 0 then
        count = 0
        list.offset = offset
        list:SetData(data)
    end
    widgets.nearShown = count
    return count
end

--- How many crafts are listed, and how many are ignored. Gone while the
--- crafts that almost pay show, since the list then has more rows than that.
local function UpdateCount()
    local shown = #(widgets.listed or {})
    local ignored = ns.Profit.GetIgnored and #ns.Profit:GetIgnored() or 0
    widgets.countLabel:SetText(widgets.nearShown > 0 and ""
        or (shown == 1 and L.Format("%d craft", shown) or L.Format("%d crafts", shown))
        .. (ignored > 0 and L.Format(", %d ignored", ignored) or ""))
end

--- The list changed size: more or fewer of the crafts that almost pay fit.
local RefillList
function RefillList()
    local data, near = widgets.listed, state.near
    if not data or not near or #near == 0 then return end
    -- The game can say so while the rows are being drawn: after that, then.
    if widgets.list:IsDrawing() then
        if refillWaiting then return end
        refillWaiting = true
        C_Timer.After(0, function()
            refillWaiting = nil
            RefillList()
        end)
        return
    end
    local _, size = NearFit()
    if size == filledFor then return end
    FillList(data, near)
    local bare = #data == 0 and widgets.nearShown == 0
    if bare then widgets.emptyLabel:SetText(L["Nothing matches these filters."]) end
    widgets.emptyLabel:SetShown(bare)
    UpdateCount()
end

function Draw(data)
    state.drawn = true
    UpdateCards(data)

    -- A clicked heading's order over the ranking's.
    if widgets.sorter then data = widgets.sorter:Sort(data) end

    -- The DISENCHANT column earns its space only when something listed can
    -- be disenchanted: an alchemist's list would otherwise carry an empty one.
    local anyDisenchantable = false
    for _, analysis in ipairs(data) do
        if analysis.disenchantable then
            anyDisenchantable = true
            break
        end
    end

    if anyDisenchantable ~= state.showDisenchant then
        state.showDisenchant = anyDisenchantable
        layoutVersion = layoutVersion + 1
        ApplyHeadingLayout()
    end

    if FitSells(data, state.near or {}) then
        layoutVersion = layoutVersion + 1
        ApplyHeadingLayout()
    end

    -- GOLD/HR follows "Gold an Hour:", which is ticked on the Settings tab.
    local goldHour = ns.HourPlans ~= nil and ns.HourPlans:IsOn()
    if goldHour ~= state.goldHour then
        state.goldHour = goldHour
        layoutVersion = layoutVersion + 1
        ApplyHeadingLayout()
    end

    -- Rows set this again while they draw if an item is still uncached.
    awaitingItemData = false

    -- Opened for the first time, the tab shows its top craft. Once only: from
    -- then on the pick is the player's (2026-12-22).
    local firstPick = not state.picked and not state.selected and data[1] or nil
    if firstPick then state.selected, state.picked = firstPick, true end

    -- With nothing on the list, minimums that hide crafts that do pay are
    -- what the player needs to hear of, not crafts that lose gold.
    local near, hidden = state.near or {}, nil
    if #data == 0 and #near > 0 and state.search == ""
        and ((ns.Config:Get("minProfit") or 0) > 0 or (ns.Config:Get("minMarginPercent") or 0) > 0
            or (ns.Profit.HasProfessionMinimums and ns.Profit:HasProfessionMinimums())) then
        hidden = HiddenByMinimums()
        if #hidden > 0 then near = {} end
        state.near = near
    end
    widgets.listed = data
    local nearShown = FillList(data, near)

    widgets.emptyLabel:SetShown(#data == 0 and nearShown == 0)
    widgets.emptyScan:Hide()
    if Widgets.EmptyAction then Widgets.EmptyAction(widgets.emptyLabel, nil) end

    if #data == 0 and nearShown == 0 then
        if ns.Recipes:Count() == 0 then
            widgets.emptyLabel:SetText(L["Open a profession window once so your recipes can be read."])
        elseif ns.Prices:Count() == 0 then
            widgets.emptyLabel:SetText(L["No prices yet. Visit an auctioneer and the list fills in by itself."])
            widgets.emptyScan:Show()
        else
            -- "Nothing matches these filters" is true and useless. A threshold
            -- set once and forgotten now survives logout, so the message says
            -- which one is doing the hiding and what it would take to see them.
            -- Not for a search that matched nothing: its words need no ranking.
            hidden = hidden or (state.search ~= "" and {} or HiddenByMinimums())

            local minProfit = ns.Config:Get("minProfit") or 0
            local minMargin = ns.Config:Get("minMarginPercent") or 0

            -- A search that matches nothing says so first: the minimums
            -- message would be about crafts the search never named.
            if state.search ~= "" then
                widgets.emptyLabel:SetText(L.Format("Nothing matching \"%s\".", state.search))
                if Widgets.EmptyAction then Widgets.EmptyAction(widgets.emptyLabel, L["Clear Search"], function() widgets.search:SetText("") end) end
            elseif #hidden > 0 and ns.Profit.HasProfessionMinimums
                and ns.Profit:HasProfessionMinimums()
                and ShowProfessionHidden(hidden) then
                -- A profession's own minimums (2026-11-17) name it, or say
                -- some have their own, since one number would be wrong.
            elseif #hidden > 0 and (minProfit > 0 or minMargin > 0) then
                local best = hidden[1]

                local floor = Util.FormatMoney(minProfit, { noColor = true, short = true })
                local bestText = Util.FormatMoney(best.profit or 0, { noColor = true, short = true })
                widgets.emptyLabel:SetText(#hidden == 1
                    and L.Format("%d craft hidden by your minimums in Settings (%s profit, %d%% margin).\nThe best right now makes %s.",
                        #hidden, floor, minMargin, bestText)
                    or L.Format("%d crafts hidden by your minimums in Settings (%s profit, %d%% margin).\nThe best right now makes %s.",
                        #hidden, floor, minMargin, bestText))

            else
                widgets.emptyLabel:SetText(L["Nothing matches these filters."])
            end
        end
    end

    -- Keep the detail panel in step with the refreshed numbers.
    if state.selected then
        -- Written back, so Max reads what can be made now and not what could
        -- be made when the row was clicked.
        -- The first pick was worked out with the list just now.
        local fresh = firstPick or ns.Profit:Analyse(state.selected.recipeID, nil, Method())
        if fresh then state.selected = fresh end
        UpdateDetail(fresh)
    else
        UpdateDetail(nil)
    end

    UpdateCount()
end

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------

--- Fill the profession dropdown from the skill lines the listed recipes carry.
--
-- Built from the recipes themselves, not from the profession list. Forever
-- reports each profession under two skill-line IDs (Leatherworking is both
-- 2945 and 165) and a recipe may be tagged with either, so matching the two
-- lists against each other drops entries.
--
-- With "All characters" ticked the list shows every character's recipes, so
-- the choices come from all of them too; otherwise an alt's profession could
-- not be picked at all.
local function RefreshProfessionOptions()
    local dropdown = widgets.professionDropdown
    if not dropdown then return end

    local recipes = state.accountWide and ns.Recipes:GetAccountWide(true) or ns.Recipes:GetAll()

    -- Names the characters' own profession reads saved, for a skill line the
    -- client will not name for this character.
    local savedNames = {}
    for _, record in pairs(ns.db and ns.db.characters or {}) do
        if type(record) == "table" and type(record.professions) == "table" then
            for _, profession in ipairs(record.professions) do
                if type(profession) == "table" and profession.skillLineID and profession.name then
                    savedNames[profession.skillLineID] = profession.name
                end
            end
        end
    end

    local options = { { text = L["All professions"], value = nil } }

    local seen = {}
    for _, recipe in pairs(recipes) do
        local skillLineID = recipe.skillLineID

        -- A dropped profession has no crafts left to list. The account-wide
        -- list has already left out each character's own dropped ones.
        if not state.accountWide and ns.Recipes:IsDropped(recipe) then skillLineID = nil end

        if skillLineID and not seen[skillLineID] then
            seen[skillLineID] = true

            local name
            if ns.Util.HasFunction("C_TradeSkillUI.GetProfessionInfoBySkillLineID") then
                local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, skillLineID)
                if ok and info and info.professionName ~= "" then name = info.professionName end
            end

            options[#options + 1] = {
                text = name or savedNames[skillLineID] or L.Format("Skill line %s", skillLineID),
                value = skillLineID,
            }
        end
    end

    table.sort(options, function(a, b)
        if a.value == nil then return true end
        if b.value == nil then return false end
        return a.text < b.text
    end)

    dropdown:SetOptions(options)

    -- Unticking can take away the profession that was picked. The dropdown
    -- falls back to "All professions" on its own, and the filter has to
    -- follow it or the list would stay filtered to a choice no longer shown.
    state.profession = dropdown:GetValue()

    -- A profession picked on another Profit view comes along.
    AdoptPickedProfession()

    -- And named on its face. The dropdown writes that only when the choice
    -- changes, and "All professions" is already the choice when the tab
    -- first opens, so the face stayed blank until something was picked.
    dropdown:SetValue(state.profession)
end

--- Queue All: every row given goes up to its Keep in Stock, less what is
--- already held, listed, in the mail or queued, and chat says what came of
--- it. My Crafts and All Recipes both use it.
local function QueueRows(rows)
    local crafts, items, noLimit, learned = ns.Queue:AddUpToLimit(rows)

    if crafts > 0 then
        ns.Print(L.Format("queued %d %s (%d %s) from %d listed%s",
            crafts, crafts == 1 and L["craft"] or L["crafts"],
            items, items == 1 and L["item"] or L["items"], #rows,
            (learned or 0) > 0 and L[", topping up what sells for you"] or ""))
    elseif #rows == 0 then
        ns.Print(L["nothing listed to queue"])
    elseif noLimit == #rows and not ns.Auctions:LearnsFromSales() then
        ns.Print(L["nothing queued: none of these has a Keep in stock number, so set one per item in Settings"])
    elseif noLimit == #rows then
        ns.Print(L["nothing queued: none of these has sold for you this week, so set Keep in Stock in Settings"])
    else
        local waiting = false
        for _, row in ipairs(rows) do
            if row.waitingForLow then waiting = true break end
        end
        if waiting then
            ns.Print(L["nothing queued: every listed craft is at its Max on hand or waiting until it runs low"])
        else
            ns.Print(L["nothing queued: every listed craft is already at its Max on hand"])
        end
    end
end

local function BuildCrafts(container)
    -- Before any row or heading is laid out: they read these widths.
    if Widgets.FitColumns then Widgets.FitColumns(COLUMNS) end

    -- Toolbar
    local toolbar = CreateFrame("Frame", nil, container)
    toolbar:SetPoint("TOPLEFT", 8, -8)
    toolbar:SetPoint("TOPRIGHT", -8, -8)
    toolbar:SetHeight(TOOLBAR_LINE)
    -- Glass: the filter row sits on a band a step lighter than the glass.
    if ns.GlassLook and ns.GlassLook.Raise then
        ns.GlassLook.Raise(toolbar, { top = 5, bottom = 5 })
    end

    -- Every tab's option bar runs dropdowns, then search, then tick boxes
    -- (a player's request, 2026-10-06). The headings do the sorting.
    local profession = Widgets.CreateDropdown(toolbar, { { text = L["All professions"], value = nil } },
        function(value)
            state.profession = value
            -- All Recipes and Recipes to Learn follow (2026-11-27).
            local Profit = ns.Profit
            if Profit and Profit.PickProfession then
                local english
                if value ~= nil then
                    for _, option in ipairs(widgets.professionDropdown.options or {}) do
                        if option.value == value then english = EnglishOfLine(value, option.text) end
                    end
                end
                if value == nil or english then
                    Profit.PickProfession(english)
                    state.pickSeen = (Profit.PickedProfession())
                end
            end
            Refresh()
        end, { width = 150 })
    -- On the first line's middle, so the row can grow lines under it.
    profession:SetPoint("LEFT", toolbar, "TOPLEFT", 0, -TOOLBAR_LINE / 2)
    widgets.professionDropdown = profession

    -- What the profit is for (2026-10-06): whichever way pays
    -- most, or one way alone. Kept in Settings, so /bts top and /bts why
    -- rank the same way, and the Level Up tab counts what a craft gets
    -- back by it too.
    local methodOptions = ns.Profit.MethodOptions and ns.Profit.MethodOptions()
        or { { text = L["Profit: Best"], value = "best" } }
    local method = Widgets.CreateDropdown(toolbar, methodOptions, function(value)
        if ns.Profit.SetMethod then ns.Profit:SetMethod(value) else ns.Config:Set("profitBy", value) end

        -- VIA shows only when more than one way can win.
        layoutVersion = layoutVersion + 1
        ApplyHeadingLayout()

        Refresh()
    end, { width = 170 })
    method:SetPoint("LEFT", profession, "RIGHT", 8, 0)
    state.shownMethod = Method() or "best"
    method:SetValue(state.shownMethod)
    widgets.methodDropdown = method

    local search = Widgets.CreateSearchBox(toolbar, L["Search crafts"], function(text)
        state.search = text or ""
        SearchChanged()
    end)
    search:SetPoint("LEFT", method, "RIGHT", 8, 0)
    search:SetWidth(Widgets.SEARCH_WIDTH)
    widgets.search = search

    local craftable = Widgets.CreateSwitch(toolbar, L["Craftable Now:"], function(checked)
        state.craftableOnly = checked
        Refresh()
    end, false)
    craftable:SetPoint("LEFT", search, "RIGHT", 12, 0)

    local unpriceable = Widgets.CreateSwitch(toolbar, L["Show Unpriced:"], function(checked)
        state.includeUnpriceable = checked
        Refresh()
    end, false)
    unpriceable:SetPoint("LEFT", craftable, "RIGHT", 12, 0)

    local accountWide = Widgets.CreateSwitch(toolbar, L["All Characters:"], function(checked)
        state.accountWide = checked
        RefreshProfessionOptions()

        -- The WHO column appears or disappears with this.
        layoutVersion = layoutVersion + 1
        ApplyHeadingLayout()

        Refresh()
    end, false)
    accountWide:SetPoint("LEFT", unpriceable, "RIGHT", 12, 0)

    local showMaxed = Widgets.CreateSwitch(toolbar, L["Show Maxed:"], function(checked)
        state.ignorePostLimit = checked
        Refresh()
    end, false)
    showMaxed:SetPoint("LEFT", accountWide, "RIGHT", 12, 0)

    -- Hide Camp Crafts (a player's ask, 2026-12-09): crafts that need a
    -- camp station leave My Crafts, All Recipes and Recipes to Learn. One
    -- saved choice for the account, off by default.
    local hideCamp = Widgets.CreateSwitch(toolbar, L["Hide Camp Crafts:"], function(checked)
        ns.Config:Set("profitHideCamp", checked == true)
        Refresh()
    end, HidesCamp())
    hideCamp:SetPoint("LEFT", showMaxed, "RIGHT", 12, 0)
    hideCamp:HookScript("OnEnter", function(box)
        GameTooltip:SetOwner(box, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L["Leaves out crafts that need a camp station, like a Loom or an Iron Oven."], 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    hideCamp:HookScript("OnLeave", function() GameTooltip:Hide() end)
    widgets.hideCamp = hideCamp

    -- The row gives up room in a longer language or at a larger Text Size:
    -- the search box first, then the Profit: choice. Still too long, its
    -- switches go to lines under it (PlanToolbar), and the cards and list
    -- move down with it.
    local rowParts = { craftable, unpriceable, accountWide, showMaxed, hideCamp }
    local function FitToolbar()
        local okWidth, room = pcall(toolbar.GetWidth, toolbar)
        if not okWidth or type(room) ~= "number" or room <= 0 then return end
        local widths = {}
        for index, part in ipairs(rowParts) do
            local ok, each = pcall(part.GetWidth, part)
            widths[index] = ok and tonumber(each) or 0
        end
        local least = search.LeastWidth and search:LeastWidth()
        local plan = PlanToolbar(room, widths, least)
        search:SetWidth(plan.search)
        method:SetWidth(plan.method)
        for index, part in ipairs(rowParts) do
            local spot = plan.spots[index]
            part:ClearAllPoints()
            part:SetPoint("LEFT", toolbar, "TOPLEFT", spot.x,
                -((spot.line - 1) * (TOOLBAR_LINE + TOOLBAR_GAP) + TOOLBAR_LINE / 2))
        end
        toolbar:SetHeight(plan.height)
        -- Wrapped onto lines beside the craft pane, the row keeps no band,
        -- so none crosses the pane.
        if ns.GlassLook and ns.GlassLook.RaiseShown then ns.GlassLook.RaiseShown(toolbar, plan.lines <= 1) end
    end
    toolbar:SetScript("OnSizeChanged", FitToolbar)
    FitToolbar()
    widgets.fitToolbar = FitToolbar

    -- TIME and A DAY (asked 2026-10-09; A DAY was GOLD/HR until
    -- 2026-10-16). Kept in Settings (the key still says per hour); off, the
    -- craft names keep their room. The craft pane always shows both. Its
    -- switch sits in the window's top bar, left of Lists, while this tab
    -- is up (2026-12-09), and redraws the list through here.
    widgets.perDayChanged = function()
        layoutVersion = layoutVersion + 1
        ApplyHeadingLayout()
        Refresh()
    end

    -- Three cards over the list (ts-improve-6): the best craft now, how
    -- many pay, and how old the prices are. Filled by Draw (UpdateCards).
    local cards = CreateFrame("Frame", nil, container)
    cards:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -8)
    cards:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", -DETAIL_WIDTH - 8, -8)
    cards:SetHeight(CARDS_HEIGHT)
    widgets.cards = cards
    widgets.cardPanels = {}
    local glass = Theme.Glass and Theme.Glass() == true
    for index, title in ipairs({ L["Best Right Now"], L["Crafts That Pay"], L["Prices Read"] }) do
        local panel = Theme.CreatePanel(cards, "glass", "border")
        panel:SetHeight(CARDS_HEIGHT)
        panel.title = Theme.CreateLabel(panel, "tiny", "accent")
        panel.title:SetPoint("TOPLEFT", 8, -6)
        -- TOPRIGHT, not RIGHT: a RIGHT point also set the title's middle to
        -- the card's, so the title ran the card's full height and pushed
        -- the value down past the card.
        panel.title:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -6)
        panel.title:SetJustifyH("LEFT")
        panel.title:SetText(title)
        panel.value = Theme.CreateLabel(panel, "normal", "text")
        panel.value:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -3)
        panel.value:SetJustifyH("LEFT")
        panel.note = Theme.CreateLabel(panel, "small", "muted")
        panel.note:SetPoint("LEFT", panel.value, "RIGHT", 6, 0)
        panel.note:SetJustifyH("LEFT")
        widgets.cardPanels[index] = panel
        -- In the glass look the cards lose their boxes: their titles go
        -- quiet and a line cut into the glass parts each from the next.
        if glass then
            Theme.Bare(panel)
            panel.title:SetTextColor(Theme.Unpack("muted"))
            if index < 3 then Theme.CutLine(panel, "RIGHT", 4, CARD_GAP / 2) end
        end
    end
    -- A click on the best craft's name picks it (2026-12-22).
    local first = widgets.cardPanels[1]
    first.pick = CreateFrame("Button", nil, first)
    first.pick:SetAllPoints(first.value)
    first.pick:SetScript("OnEnter", function(self)
        if Widgets.InFoldedWindow(self) then return end
        self.hovered = true
        ColorBest()
    end)
    first.pick:SetScript("OnLeave", function(self)
        self.hovered = false
        ColorBest()
    end)
    first.pick:SetScript("OnClick", function(self)
        if Widgets.InFoldedWindow(self) or not widgets.best then return end
        Pick(widgets.best)
        widgets.list:Refresh()
    end)
    first.pick:HookScript("OnHide", function(self) self.hovered = false end)
    first.pick:Hide()
    -- A card's words show whole, never "..." (a player's screenshot,
    -- 2026-12-18: "Mechanical D..."). The note follows its value, as in
    -- "Flask of Supreme Power  +7g 50s each" or "14 of 14", when both fit
    -- the card; else it goes on a line under the value, and a value too
    -- long for the card wraps. Measured whole: a label's own width can stop
    -- at what it drew last time. Returns how much taller than one line the
    -- words stand.
    local function FitCard(panel)
        local room = panel.cardRoom
        if type(room) ~= "number" or room <= 0 then return 0 end
        local value, note = panel.value, panel.note
        local function Wide(label)
            local width = Theme.TextWidth and Theme.TextWidth(label)
            return type(width) == "number" and math.ceil(width) + 2 or 2
        end
        local function Tall(label, width, size)
            local line = (Theme.sizes[size] or 12) + 2
            local lines = width > room and math.ceil(width / room) or 1
            local ok, height = pcall(label.GetStringHeight, label)
            return math.max(lines * line, (ok and type(height) == "number") and height or 0), line
        end
        local valueWidth = Wide(value)
        local hasNote = (note:GetText() or "") ~= ""
        local noteWidth = hasNote and Wide(note) or 0
        note:ClearAllPoints()
        if not hasNote or valueWidth + 6 + noteWidth <= room then
            value:SetWordWrap(false)
            value:SetWidth(math.max(12, valueWidth))
            note:SetWordWrap(false)
            note:SetPoint("LEFT", value, "RIGHT", 6, 0)
            note:SetWidth(math.max(1, noteWidth))
            return 0
        end
        value:SetWordWrap(true)
        value:SetWidth(math.min(valueWidth, room))
        note:SetWordWrap(true)
        note:SetPoint("TOPLEFT", value, "BOTTOMLEFT", 0, -2)
        note:SetWidth(math.min(noteWidth, room))
        local valueTall, valueLine = Tall(value, valueWidth, "normal")
        return valueTall - valueLine + 2 + Tall(note, noteWidth, "small")
    end
    -- All three cards stand as tall as the tallest one's words.
    function FitCards()
        local extra = 0
        for _, panel in ipairs(widgets.cardPanels) do
            extra = math.max(extra, FitCard(panel))
        end
        local height = CARDS_HEIGHT + math.ceil(extra)
        for _, panel in ipairs(widgets.cardPanels) do panel:SetHeight(height) end
        cards:SetHeight(height)
    end
    local function PlaceCards()
        local width = cards:GetWidth()
        if type(width) ~= "number" or width <= 0 then return end
        local each = (width - CARD_GAP * 2) / 3
        for index, panel in ipairs(widgets.cardPanels) do
            panel:ClearAllPoints()
            panel:SetPoint("TOPLEFT", cards, "TOPLEFT", (index - 1) * (each + CARD_GAP), 0)
            panel:SetWidth(each)
            panel.cardRoom = each - 16 - (glass and 6 or 0)
        end
        FitCards()
    end
    cards:SetScript("OnSizeChanged", PlaceCards)
    PlaceCards()

    -- Column headings
    local headings = CreateFrame("Frame", nil, container)
    headings:SetPoint("TOPLEFT", cards, "BOTTOMLEFT", 0, -8)
    headings:SetPoint("TOPRIGHT", cards, "BOTTOMRIGHT", 0, -8)
    headings:SetHeight(16)
    widgets.headingFrame = headings

    -- The width is known only once the window is laid out, and Text size
    -- or a scale change can move it: fit the columns again then.
    headings:SetScript("OnSizeChanged", function()
        local before = squeezedKey
        ApplyHeadingLayout()
        if squeezedKey ~= before and widgets.list then widgets.list:Refresh() end
    end)

    local nameHeading = Theme.CreateLabel(headings, "tiny", "muted")
    nameHeading:SetPoint("LEFT", 8 + MARK_GUTTER + ICON_GUTTER, 0)
    nameHeading:SetText(Titled(L["CRAFT"]))

    widgets.headings = {}
    for _, column in ipairs(COLUMNS) do
        local heading = Theme.CreateLabel(headings, "tiny", "muted", column.justify or "RIGHT")
        heading:SetText(Titled(column.label))
        widgets.headings[column.key] = heading
    end

    -- Click a heading to sort by it.
    local sortLabels = { name = nameHeading }
    for key, heading in pairs(widgets.headings) do sortLabels[key] = heading end
    widgets.sorter = Widgets.SortableHeadings and Widgets.SortableHeadings(sortLabels, {
        name = function(a) return a.name end,
        -- What the cells show: one craft's cost, and the price of one.
        cost = function(a) return a.priceable and a.totalCost or nil end,
        sells = function(a) return a.priceable and (a.unitRevenue or a.revenue) or nil end,
        profit = function(a) return a.priceable and a.profit or nil end,
        margin = function(a) return a.priceable and a.margin or nil end,
        age = function(a) return a.age end,
        posted = function(a) return a.stock end,
        make = function(a) return ns.Profit.MakeNow and ns.Profit.MakeNow(a) or a.craftableNow end,
        who = function(a) return a.ownerName end,
        disenchant = function(a) return a.disenchantValue end,
        via = function(a) return a.via end,
        time = function(a) return a.timeSeconds or a.craftSeconds end,
        perHour = function(a) return a.perDay end,
        goldHour = function(a) return a.hourPlans and a.hourPlans.best and a.hourPlans.best.perHour end,
        demand = function(a)
            return ns.Demand and ns.Demand:Rank(ns.Demand:Get(a.outputItemID)) or 0
        end,
        trend = function(a)
            local trend = TrendFor(a.outputItemID)
            return trend and trend.change or nil
        end,
    }, function() Refresh() end)
    if widgets.sorter then widgets.sorter:SetText({ "name", "who", "via" }) end

    ApplyHeadingLayout()

    -- Right-click the headings to choose the columns.
    ns.Columns:Attach(headings, "profit", widgets.sorter)
    ns.Columns:OnChange("profit", function()
        layoutVersion = layoutVersion + 1
        ApplyHeadingLayout()
        if widgets.list then widgets.list:Refresh() end
    end)

    local divider = Theme.CreateDivider(container, "borderLit")
    divider:SetPoint("TOPLEFT", headings, "BOTTOMLEFT", 0, -2)
    divider:SetPoint("TOPRIGHT", headings, "BOTTOMRIGHT", 0, -2)
    -- Glass: the headings sit on a band right on the list, whose top edge
    -- is the one line under them.
    if ns.GlassLook and ns.GlassLook.Raise then
        ns.GlassLook.Raise(headings, { top = 5, bottom = 7, foot = false, rules = { divider } })
    end

    -- List
    local list = Widgets.CreateScrollList(container, {
        -- The headings move in with the rows when the scrollbar takes its room.
        onScrollbarShown = function(shown)
            headings:SetPoint("TOPRIGHT", cards, "BOTTOMRIGHT", -(shown and 10 or 0), -8)
            if widgets.sideways then widgets.sideways:Fit(shown) end
        end,
        rowHeight = ROW_HEIGHT,
        createRow = CreateRow,
        updateRow = UpdateRow,
        isHeading = IsHeading,

        -- Every row shows the item it makes, as the bags would. A starred
        -- row adds why it wears the star underneath.
        onEnter = function(row, analysis)
            if analysis.recommended and analysis.skillUp then
                ShowMarkTooltip(row, analysis)
            else
                Widgets.ShowItemOnly(row, analysis.outputItemID, analysis.name)
            end
            if not AddWaysLines(analysis) then AddDisenchantLine(analysis) end
            AddYieldLine(analysis)
            AddTimeLines(analysis)
            AddPerDayLine(analysis)
            AddCooldownLines(analysis)
            AddStockLine(analysis)
            AddOwnerLine(analysis)
        end,

        onLeave = function() GameTooltip:Hide() end,
        clickHint = L["Right-click for more."],
        menu = RowMenu,

        -- The row the detail pane is showing stays lit.
        isSelected = function(entry)
            return state.selected ~= nil and entry.recipeID == state.selected.recipeID
        end,

        onClick = function(analysis, _, mouseButton, row)
            if mouseButton == "RightButton" then return end

            local fresh = Pick(analysis)

            -- A click on the profit shows how it adds up.
            local cell = row and row.cells and row.cells.profit
            if cell and cell:IsShown() and cell:IsMouseOver() and ns.ProfitCard then
                ns.ProfitCard:Show(fresh, CardAnchor(container))
            end
        end,
    })

    list:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -4)
    list:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -DETAIL_WIDTH - 16, 24)
    widgets.list = list
    list:HookScript("OnSizeChanged", RefillList)

    -- The bar is extra: if it can't be made, the list works as before.
    local madeBar, sidewaysBar = pcall(BuildSideways, container, list, function() list:Refresh() end)
    if madeBar and sidewaysBar then
        widgets.sideways = sidewaysBar
        sidewaysBar:Update()
    elseif ns.Debug then
        ns.Debug("profit sideways bar: " .. tostring(sidewaysBar))
    end

    local emptyLabel = Theme.CreateLabel(container, "small", "dim", "CENTER")
    emptyLabel:SetPoint("CENTER", list, "CENTER", 0, 10)
    emptyLabel:SetWidth(320)
    emptyLabel:SetWordWrap(true)
    widgets.emptyLabel = emptyLabel
    if Widgets.DressEmpty then Widgets.DressEmpty(emptyLabel) end

    -- When there is simply no data, the fix is one click away; put it here
    -- rather than making the player go hunting for the header.
    local emptyScan = Widgets.CreateButton(container, L["Scan Auctions"], function()
        UI:TriggerScan()
    end, { width = 130, height = 26, primary = true })
    GrowToFit(emptyScan)
    emptyScan:SetPoint("TOP", emptyLabel, "BOTTOM", 0, -12)
    emptyScan:Hide()
    widgets.emptyScan = emptyScan

    local countLabel = Theme.CreateLabel(container, "tiny", "dim")
    countLabel:SetPoint("BOTTOMLEFT", 8, 8)
    widgets.countLabel = countLabel

    -- Queues every row on screen, so the filters and search above decide
    -- what it covers. Each craft goes up to its Max on hand, less what is
    -- already held, listed, in the mail or queued.
    local queueAll = Widgets.CreateButton(container, L["Queue All"], function()
        QueueRows(BuildList())
    end, { width = 90, height = 20,
           tooltip = L["Queues every craft in this list up to Keep in Stock, less what you have or have queued."] })
    GrowToFit(queueAll)
    queueAll:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -DETAIL_WIDTH - 16, 2)
    widgets.queueAll = queueAll
    -- In the glass look the window's tabs sit where the count was, so it
    -- moves up beside Queue All.
    if Theme.Glass and Theme.Glass() == true then
        countLabel:ClearAllPoints()
        countLabel:SetPoint("RIGHT", queueAll, "LEFT", -10, 0)
    end

    -- Detail panel
    local detail = BuildDetail(container)
    -- Under the filter row's first line: lines under it stop short of the
    -- pane (PlanToolbar).
    detail:SetPoint("TOPRIGHT", container, "TOPRIGHT", -8, -16 - TOOLBAR_LINE)
    detail:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -8, 8)
    widgets.detail = detail

    UpdateDetail(nil)

    -- A rarity colour needs the client to have the item, and it may not when
    -- the list is first drawn. Redraw once the missing ones arrive, coalescing
    -- a burst of arrivals into a single pass and doing nothing at all unless a
    -- visible row is actually waiting.
    local redrawQueued = false

    ns.RegisterEvent(UI, "GET_ITEM_INFO_RECEIVED", function()
        if redrawQueued or not awaitingItemData then return end
        if not widgets.list:IsVisible() then return end

        redrawQueued = true
        C_Timer.After(0.2, function()
            redrawQueued = false
            -- The colours at once, on the rows up. What a craft is worth
            -- can hang on the item too, so the crafts are ranked again, a
            -- few a frame: all of them in one frame, five times a second
            -- while names came in, was a stall. One under way is let
            -- finish first, or a stream of names would keep starting it over.
            if ranking then
                namesCame = true
                widgets.list:Refresh()
            else
                -- Out of sight by now: drawn at once, ready for its return.
                spreadNext = widgets.list:IsVisible() and true or false
                if spreadNext then widgets.list:Refresh() end
                Refresh()
            end
        end)
    end)
end

--------------------------------------------------------------------------------
-- Views: your crafts, and recipes to learn
--------------------------------------------------------------------------------

-- Recipes to learn (UI/RecipeBookView.lua) was asked for 2026-10-05: every
-- recipe of a profession you have not learned, and whether it is worth
-- getting. It is the same question as this tab's, asked before the recipe
-- is bought, so it lives here behind a switch like the Characters tab's.
-- Without that file (the tests load this one alone) the tab is the crafts.
local switch = ns.RecipeBookView and ns.RecipeBookView.WithSwitch({
    mainKey = "crafts",
    mainText = L["My Crafts"],
    mainTip = L["The crafts you know, by profit"],
    buildMain = BuildCrafts,
    refreshMain = Refresh,
    corner = function(parent)
        return ns.Upgrades and ns.Upgrades.CreateAltCheckbox and ns.Upgrades:CreateAltCheckbox(parent)
    end,
    -- Your time (UI/YourTimeView.lua, the owner said build it 2026-10-15):
    -- farming a craft's materials against selling them and buying them.
    -- Shuffles (UI/ShuffleView.lua, the owner said build it 2026-10-25):
    -- every way to turn one item into gold, after RECIPES TO LEARN.
    extras = (function()
        local list = {}
        -- All Recipes (UI/AllRecipesView.lua, the owner said build it
        -- 2026-11-17): every recipe you know, right after My Crafts.
        if ns.AllRecipesView then
            list[#list + 1] = { key = "all", text = L["All Recipes"],
                tip = L["Every recipe you know, grey ones too"],
                build = ns.AllRecipesView.Build, refresh = ns.AllRecipesView.Refresh }
        end
        if ns.YourTimeView then
            list[#list + 1] = { key = "time", text = L["Your Time"],
                tip = L["Farm it, sell the mats, or buy them: which pays best for your time"],
                build = ns.YourTimeView.Build, refresh = ns.YourTimeView.Refresh }
        end
        if ns.ShuffleView then
            list[#list + 1] = { key = "shuffles", text = L["Shuffles"], last = true,
                build = ns.ShuffleView.Build, refresh = ns.ShuffleView.Refresh }
        end
        return list[1] and list or nil
    end)(),
})

local Build = switch and switch.Build or BuildCrafts
local RefreshView = switch and switch.Refresh or Refresh
local ShowView = switch and switch.ShowView or function() end

local function OnShow()
    -- Opening the tab again sorts afresh.
    state.orderKey, state.heldOrder = nil, nil

    RefreshProfessionOptions()
end

StillShowing = function()
    if UI.activeTab ~= "profit" then return false end
    if switch and switch.view ~= "crafts" then return false end
    return not (UI.window and UI.window.IsShown) or UI.window:IsShown() == true
end

--- The tab was picked (UI:SelectTab): My Crafts ranks a few recipes a frame.
local function RefreshPicked()
    spreadNext = true
    -- The view switch's Refresh takes `spread` for Learn Next too.
    local ok, err = pcall(RefreshView, switch ~= nil or nil)
    spreadNext = false
    if not ok then error(err, 0) end
end

--- /bts recipes and the Settings button: the window, on this tab, on
--- Recipes to learn, optionally on one profession.
ns.ProfitTab = {
    ShowView = ShowView,
    QueueRows = QueueRows,
    RowMenu = RowMenu,
    StockLine = StockLine,
    StockCell = StockCell,
    WithYield = WithYield,
    TrendFor = TrendFor,
    UpdateCards = function(data) return UpdateCards(data) end,
    ToolbarWidth = ToolbarWidth,
    PlanToolbar = PlanToolbar,
    --- The Per Day switch in the window's top bar (UI/Main.lua) was
    --- clicked: kept as before, and My Crafts redraws its columns.
    SetPerDay = function(checked)
        ns.Config:Set("profitShowsPerHour", checked == true)
        if widgets.perDayChanged then widgets.perDayChanged() end
    end,
    ShowRecipesToLearn = function(profession)
        if not (ns.UI and ns.UI.Show) then
            ns.Print(L["the window is not ready yet, try again in a moment"])
            return
        end
        if profession and ns.RecipeBookView then ns.RecipeBookView.SetProfession(profession) end
        ns.UI:Show()
        if ns.UI.SelectTab then ns.UI:SelectTab("profit") end
        ShowView("learn")
    end,
}

UI:RegisterTab({
    key = "profit",
    text = L["Profit"],
    order = 1,
    build = Build,
    refresh = RefreshView,
    refreshPicked = RefreshPicked,
    onShow = OnShow,
})
