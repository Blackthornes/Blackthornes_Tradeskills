-- Blackthornes Tradeskills -- UI/Tab_Disenchanting.lua
-- Items on the auction house worth buying to disenchant.
--
-- Every weapon or piece of armour someone else has listed, priced at their
-- cheapest listing from your last scan, against what it breaks into. Profit
-- is the disenchant value less the auction house cut on selling the
-- materials, less the buy price. The numbers come from Logic/Disenchant.lua,
-- the same ones the Profit tab's DISENCHANT column shows.
--
-- For a while (2026-10-07) this tab was folded into Deals. It came back on
-- its own at the owner's ask (2026-10-08): Deals sells to the auction house
-- or a vendor, and disenchanting lives here.
--
-- The addon cannot buy for you: the game wants a real click on its own Buy
-- button for every purchase. What it can do is send the search, so the item
-- is in the auction house list ready to click.
--
-- The second view lists what you carry that can be disenchanted, against what
-- it would sell for, with a Disenchant button. That button is the same secure
-- one the Profit tab and the queue use (UI/Disenchanter.lua): one disenchant
-- per click.
--
-- Items bought on the auction house to disenchant (Logic/DisenchantBuys.lua,
-- 2026-10-11) head the bags list, tagged, and are picked first, so clicking
-- on down the Disenchant button breaks them before anything else. A buy is
-- marked when it follows a search sent from here; a right-click on a bags
-- row marks or unmarks it by hand.
--
-- The fourth page, Bought and Broken (2026-11-30), is drawn by
-- UI/DisenchantLedgerView.lua: what each buy to disenchant cost and gave.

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

local UI = ns.UI

local ROW_HEIGHT = 22
local DETAIL_WIDTH = 300
local ICON_GUTTER = 20

-- Columns per view, laid out right to left. Money sits to the right, so its
-- coins line up; the rest is centred under its heading. `width` is the least
-- each gets: Widgets.FitColumns widens it to fit the heading and an amount.
local VIEWS = {
    auction = {
        columns = {
            { key = "gain",   label = L["PROFIT"],     width = 66, money = true },
            { key = "margin", label = L["MARGIN"],     width = 50, justify = "CENTER" },
            { key = "value",  label = L["DISENCHANT"], width = 70, money = true },
            { key = "buy",    label = L["BUY"],        width = 66, money = true },
            { key = "age",    label = L["AGE"],        width = 44, justify = "CENTER" },
        },
        hint = L["Right-click for more."],
    },
    bag = {
        columns = {
            { key = "difference", label = L["DIFFERENCE"], width = 74, money = true },
            { key = "value",      label = L["DISENCHANT"], width = 70, money = true },
            { key = "sells",      label = L["SELLS"],      width = 70, money = true },
            { key = "count",      label = L["HAVE"],       width = 40, justify = "CENTER" },
        },
        hint = L["Right-click for more."],
    },
    -- Find a material (2026-10-16): where to get one enchanting material.
    material = {
        columns = {
            { key = "each",  label = L["COST EACH"], width = 70, money = true },
            { key = "odds",  label = L["ODDS"],      width = 84, justify = "CENTER" },
            { key = "where", label = L["WHERE"],     width = 150, justify = "LEFT" },
        },
        hint = L["Pick a row to see more."],
    },
}

local MAX_COLUMNS = 6

-- Any column but the item's name can be hidden, each view on its own
-- (UI/Columns.lua).
local LIST_IDS = { auction = "disenchant", bag = "disenchantbags", material = "disenchantmaterial" }
--- The Minimum Profit (copper) and Minimum Margin (percent) the deals
--- here must clear: the Disenchanting row in Minimums by Profession, else
--- the usual ones.
local function DisenchantMinimums()
    if ns.Profit and ns.Profit.DisenchantMinimums then
        local ok, profit, margin = pcall(ns.Profit.DisenchantMinimums, ns.Profit)
        if ok and profit then return profit, margin or 0 end
    end
    return ns.Config:Get("minProfit") or 0, ns.Config:Get("minMarginPercent") or 0
end

ns.Columns:Register("disenchant", L["Disenchanting: auction house"], VIEWS.auction.columns)
ns.Columns:Register("disenchantbags", L["Disenchanting: my bags"], VIEWS.bag.columns)
ns.Columns:Register("disenchantmaterial", L["Disenchanting: find a material"], VIEWS.material.columns)

local state = {
    view = "auction",
    search = "",
    dealsOnly = true,
    hideTooHigh = false,
    beatsOnly = false,
    selected = nil,
    hidden = 0,
    -- The material Find a material shows, picked the first time it opens.
    material = nil,
    -- With Keep Salvager Results Apart ticked: "plain", "salvager" or
    -- "side", the switch above Breaks Into.
    salvagerView = "side",
}

local widgets = {}

local LedgerShown

local shownColumns = {}

--- The view's columns that show, kept until the choice changes: every row
--- asks.
local function ViewColumns()
    if not VIEWS[state.view] then return {} end
    local kept = shownColumns[state.view]
    if not kept or kept.version ~= ns.Columns.version then
        kept = { version = ns.Columns.version,
            columns = ns.Columns:Visible(LIST_IDS[state.view], VIEWS[state.view].columns) }
        shownColumns[state.view] = kept
    end
    return kept.columns
end

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

local function Money(value)
    return Util.FormatMoney(value, { short = true })
end

--- The item's rarity in words, as players read it.
local function QualityWord(name)
    local words = ns.Disenchant and ns.Disenchant.QUALITY_WORDS
    return words and name and words[name] or name or ""
end

local function MarginText(margin)
    return ("%d%%"):format(math.floor((margin or 0) * 100))
end

--- The time now, or nil without a clock (a test's).
local function Now()
    return type(time) == "function" and time() or nil
end

--- The row's rarity, from the item facts kept in the saved data, or nil.
local function KnownQuality(entry)
    local facts = entry.breakdown and entry.breakdown.facts
    if facts and facts.quality then return facts.quality end
    local known = ns.Disenchant and ns.Disenchant.GetItemFacts and ns.Disenchant:GetItemFacts(entry.itemID)
    return known and known.quality
end

-- The tag on a bags row bought to disenchant.
local BOUGHT_TAG = L["  |cffb98cff(bought to DE)|r"]

--- Mark or unmark a bags row as bought to disenchant (its right-click).
local function ToggleBought(entry)
    local buys = ns.DisenchantBuys
    if not (buys and entry and entry.itemID) then return end
    if buys:Count(entry.itemID) > 0 then
        buys:Unmark(entry.itemID)
        ns.Print(L.Format("%s is no longer marked bought to disenchant.", Util.GetItemLabel(entry.itemID)))
    else
        buys:Mark(entry.itemID, entry.count or 1)
        ns.Print(L.Format("marked %d %s bought to disenchant.", entry.count or 1, Util.GetItemLabel(entry.itemID)))
    end
end

local function SameRow(a, b)
    return a and b and a.kind == b.kind and a.itemID == b.itemID and a.mob == b.mob
        and a.recipeID == b.recipeID
end

--- How many disenchants this session and what they gave, or 0 before the first.
local function Session()
    local log = ns.DisenchantLog
    if not log or not log.GetSession then return 0, 0 end

    local count, worth = log:GetSession()
    return count or 0, worth or 0
end

--- Send a search for this item, so it shows in the auction house list ready
--- to buy. Your own click on the game's Buy button still does the buying.
local function SearchAuctionHouse(entry)
    if not entry then return end

    local scanner = ns.Scanner
    if not scanner or not scanner.isAuctionHouseOpen then
        ns.Print(L["Open the auction house first, then search again."])
        return
    end

    if scanner.isScanning then
        ns.Print(L["A scan is running. Search again once it finishes."])
        return
    end

    -- The same search as the rest of the addon's item clicks: its own slot
    -- in the queue, at click priority. The scan's slot was shared, so this
    -- could replace a waiting scan (or a scan could drop this search).
    if not ns.UI:SearchAuctionHouse(entry.itemID) then return end

    -- What is bought of it now is marked to disenchant.
    if ns.DisenchantBuys then ns.DisenchantBuys:Intend(entry.itemID) end

    -- Buy One (2026-11-24): its listings, so the same button can buy them.
    if ns.DisenchantQuickBuy then ns.DisenchantQuickBuy:Start(entry) end

    ns.Print(L.Format("Searching the auction house for %s. Buy it in the auction house window at %s or less and it's marked to disenchant. If the list there doesn't change, type the name into its search box.",
        Util.GetItemLabel(entry.itemID), Util.FormatMoney(entry.buy, { noColor = true })))
end

--- Buy One: what the side pane's auction button says, and its line under.
-- Before a search it reads "Search the auction house". Once the search is
-- back it buys the cheapest listing on each click (Logic/DisenchantQuickBuy).
local function Picked()
    local entry = state.selected
    if entry and entry.source and entry.kind == "auction" then entry = entry.source end
    return entry
end

local function QuickBuyState(entry)
    local quick = ns.DisenchantQuickBuy
    if not (quick and entry and entry.kind == "auction") then return nil end
    return quick:StateFor(entry.itemID), quick
end

local function UpdateQuickBuy()
    local detail = widgets.detail
    if not detail then return end
    local button, under = detail.searchButton, detail.quickLine
    local entry = Picked()
    local phase, quick = QuickBuyState(entry)

    -- A different deal picked lets the last one go, so the key never buys
    -- something the pane doesn't show.
    if quick and not phase and quick.current and entry and entry.kind == "auction" then
        quick:Closed()
    end

    local text, enabled, confirming, line = L["Search the Auction House"], true, false, nil
    if phase == "ready" or phase == "confirm" then
        local nextOne = quick:Next()
        text = phase == "confirm" and L["Confirm"]
            or L.Format("Buy One for %s", Util.FormatMoney(nextOne.total, { noColor = true }))
        confirming = phase == "confirm"
        local more = quick:MoreAfterNext()
        if more > 0 and quick.current.most then
            line = L.Format("%d more at %s or less", more, Util.FormatMoney(quick.current.most, { noColor = true }))
        end
    elseif phase == "done" then
        text, enabled = L["No more deals for this item"], false
        local cur = quick.current
        if cur.bought > 0 then
            line = L.Format("Bought %d for %s", cur.bought, Util.FormatMoney(cur.spent, { noColor = true }))
        end
    end

    button:SetText(text)
    -- Its tooltip tells how Search works; a buy needs none.
    button.tooltipText = phase == nil and L["Finds this item on the auction house. You click Buy yourself."] or nil
    if button.SetEnabledState then button:SetEnabledState(enabled) end
    if button.SetConfirming then button:SetConfirming(confirming) end
    -- Wide enough for the longest of its words, never past the pane.
    local width = 180
    if Theme.MeasureText then
        for _, word in ipairs({ L["Search the Auction House"], L["No more deals for this item"], text }) do
            local ok, measured = pcall(Theme.MeasureText, "small", word)
            if ok and type(measured) == "number" then width = math.max(width, measured + 24) end
        end
    end
    button:SetWidth(math.min(width, DETAIL_WIDTH - 24))
    under:SetText(line or "")
    under:SetShown(line ~= nil and button:IsShown())
end

--- The button's click: buy the next listing once the search is back, else
--- search.
local function AuctionButtonClicked()
    local entry = Picked()
    local phase, quick = QuickBuyState(entry)
    if phase == "ready" or phase == "confirm" then
        quick:Click()
    elseif phase ~= "done" then
        SearchAuctionHouse(entry)
    end
    UpdateQuickBuy()
end

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------

local function ApplyRowLayout(row)
    local columns = ViewColumns()
    local offset = -8

    for index = 1, MAX_COLUMNS do
        local cell = row.cells[index]
        local column = columns[index]

        cell:ClearAllPoints()

        if column then
            cell:SetPoint("RIGHT", row, "RIGHT", offset, 0)
            cell:SetWidth(column.width)
            cell:SetJustifyH(column.justify or "RIGHT")
            cell:Show()
            offset = offset - column.width - 6
        else
            cell:Hide()
        end
    end

    row.name:SetPoint("RIGHT", row, "RIGHT", offset - 4, 0)
    row.view = state.view
    row.columnsVersion = ns.Columns.version
end

local function CreateRow(row)
    row.icon = Theme.CreateItemIcon(row, 16)
    row.icon:SetPoint("LEFT", 8, 0)

    row.name = Theme.CreateLabel(row, "small", "text")
    row.name:SetPoint("LEFT", 8 + ICON_GUTTER, 0)

    row.cells = {}
    for index = 1, MAX_COLUMNS do
        row.cells[index] = Theme.CreateLabel(row, "small", "text", "RIGHT")
    end

    -- The purple dot beside a value from your Salvager results (Price By:
    -- Salvager), the same purple as the Salvager line.
    local dot = row:CreateTexture(nil, "ARTWORK")
    if type(dot) == "table" then
        dot:SetSize(6, 6)
        dot:SetColorTexture(Theme.Unpack("way_disenchant"))
        dot:Hide()
        row.salvagerDot = dot
    end

    ApplyRowLayout(row)
end

--- "Looted, Felpaw Ravager", "You made it" or "Broken by you", for a row of
--- what you've gotten the material from.
local function HowText(entry)
    if entry.how == "made" then return L["You made it"] end
    if entry.how == "looted" and entry.mob then return L.Format("Looted, %s", entry.mob) end
    return L["Broken by you"]
end

--- A cell of the Find a material view.
local function FillMaterialCell(cell, key, entry)
    local Finder = ns.MaterialFinder
    local color, text = "muted", ""

    if entry.kind == "section" then
        text = ""
    elseif key == "each" then
        if entry.costEach then
            cell:SetText(Money(entry.costEach))
            cell:SetTextColor(Theme.Unpack("text"))
            return
        elseif entry.kind == "farm" and entry.perHour then
            text, color = L.Format("about %s an hour", tostring(math.floor(entry.perHour * 10 + 0.5) / 10)), "dim"
        elseif entry.kind == "bag" then
            text, color = L.Format("you have %d", entry.count or 0), "dim"
        end
    elseif key == "odds" then
        if entry.kind == "had" then
            text, color = L.Format("%d of %d", entry.times or 0, entry.casts or 0), "text"
        elseif entry.kind == "farm" then
            text, color = Finder.KillText(entry.perKill), "text"
        else
            text, color = Finder.OddsText(entry.chance), "text"
        end
    elseif key == "where" then
        if entry.kind == "had" then
            text = HowText(entry)
        elseif entry.kind == "bag" then
            text = L.Format("In your bags (%d)", entry.count or 0)
        elseif entry.kind == "auction" then
            text = L["Auction house"]
        elseif entry.kind == "craft" then
            text = L["Your craft"]
        elseif entry.kind == "farm" then
            text = entry.shownZone or entry.zone or ""
        end
    end

    cell:SetText(text or "")
    cell:SetTextColor(Theme.Unpack(color))
end

local function FillCell(cell, key, entry)
    if state.view == "material" then return FillMaterialCell(cell, key, entry) end

    local color = "muted"
    local text

    if key == "gain" then
        cell:SetText(Money(entry.gain))
        cell:SetTextColor(Theme.ProfitColor(entry.gain))
        return
    elseif key == "margin" then
        cell:SetText(MarginText(entry.margin))
        cell:SetTextColor(Theme.ProfitColor(entry.gain))
        return
    elseif key == "value" then
        if entry.value then
            text = Money(entry.value) .. (entry.partial and "+" or "")
            color = entry.kind == "bag" and entry.beatsSale and "profit" or "text"
        else
            text, color = L["no price"], "dim"
        end
    elseif key == "difference" then
        -- How much more disenchanting pays than selling, or less.
        if entry.value and entry.sells then
            cell:SetText(Money(entry.value - entry.sells))
            cell:SetTextColor(Theme.ProfitColor(entry.value - entry.sells))
            return
        end
        text, color = "", "dim"
    elseif key == "sells" then
        if entry.sells then
            text = Money(entry.sells)
        elseif entry.soulbound then
            text, color = L["soulbound"], "dim"
        else
            text, color = L["no price"], "dim"
        end
    elseif key == "count" then
        text = tostring(entry.count or 0)
    elseif key == "buy" then
        text = Money(entry.buy)
    elseif key == "age" then
        -- Read now, as the list itself can be kept for a while.
        local age = ns.Prices:GetAge(entry.itemID) or entry.age
        text = age and Util.FormatAge(age) or ""
        color = ns.Prices:IsStale(entry.itemID) and "warn" or "dim"
    end

    cell:SetText(text or "")
    cell:SetTextColor(Theme.Unpack(color))
end

local function UpdateRow(row, entry)
    if row.view ~= state.view or row.columnsVersion ~= ns.Columns.version then ApplyRowLayout(row) end

    -- A section's heading in the Find a material view: gold words, no icon.
    if entry.kind == "section" then
        Theme.SetItemIcon(row.icon, nil)
        Theme.SetRowName(row.name, entry.name)
        row.name:SetTextColor(Theme.Unpack("accent"))
        for index in ipairs(ViewColumns()) do row.cells[index]:SetText("") end
        if type(row.salvagerDot) == "table" then row.salvagerDot:Hide() end
        return
    end

    -- A mob to farm wears the icon of its best drop.
    if entry.kind == "farm" then
        Theme.SetRowName(row.name, entry.name or "")
        local best = entry.items and entry.items[1]
        Theme.SetItemIcon(row.icon, best and best.id)
        row.name:SetTextColor(Theme.Unpack("text"))
        for index, column in ipairs(ViewColumns()) do
            FillCell(row.cells[index], column.key, entry)
        end
        if type(row.salvagerDot) == "table" then row.salvagerDot:Hide() end
        return
    end

    Theme.SetRowName(row.name, (entry.name or L.Format("item %s", tostring(entry.itemID)))
        .. (entry.bought and BOUGHT_TAG or ""))
    -- A bag row carries its link, so the upgrade arrow judges that very copy.
    Theme.SetItemIcon(row.icon, entry.itemID, entry.link)

    -- Coloured by rarity from the facts kept in the saved data: most rows
    -- are items the client's cache no longer holds, which drew white.
    local r, g, b = Util.GetItemQualityColor(entry.itemID, KnownQuality(entry))
    if r then
        row.name:SetTextColor(r, g, b)
    else
        row.name:SetTextColor(Theme.Unpack("text"))
    end

    local dotAt
    for index, column in ipairs(ViewColumns()) do
        FillCell(row.cells[index], column.key, entry)
        if column.key == "value" then dotAt = row.cells[index] end
    end

    local dot = row.salvagerDot
    if type(dot) == "table" then
        dot:ClearAllPoints()
        if entry.bySalvager and dotAt then
            dot:SetPoint("LEFT", dotAt, "RIGHT", 2, 0)
            dot:Show()
        else
            dot:Hide()
        end
    end
end

local function ShowBagTooltip(entry)
    if entry.value and entry.sells then
        GameTooltip:AddLine(" ")
        if entry.beatsSale then
            GameTooltip:AddLine(L.Format("Disenchanting it is worth %s more than selling it.",
                Util.FormatMoney(entry.value - entry.sells, { noColor = true })), 0.35, 0.85, 0.45, true)
        else
            GameTooltip:AddLine(L.Format("Selling it is worth %s more than disenchanting it.",
                Util.FormatMoney(entry.sells - entry.value, { noColor = true })), 0.7, 0.7, 0.7, true)
        end
    end

    if entry.sellsAt == "vendor" then
        GameTooltip:AddLine(L["Its sale price is what a vendor pays."], 0.7, 0.7, 0.7, true)
    end

    if entry.bought then
        GameTooltip:AddLine(L.Format("%d bought on the auction house to disenchant.", entry.bought),
            0.73, 0.55, 1, true)
    end

    GameTooltip:AddLine(L["Click to pick it, then click Disenchant."], 0.5, 0.5, 0.5)
    GameTooltip:AddLine(entry.bought and L["Right-click to unmark it."] or L["Right-click to mark it bought to disenchant."],
        0.5, 0.5, 0.5)
    GameTooltip:Show()
end

--- The material's name, as the client gives it.
local function MaterialName()
    return state.material and ns.Disenchant:ItemName(state.material) or L["it"]
end

--- The tooltip of a row in the Find a material view.
local function ShowMaterialTooltip(row, entry)
    if entry.kind == "farm" then
        GameTooltip:SetOwner(row, "ANCHOR_LEFT")
        GameTooltip:SetText(entry.name or "", 1, 1, 1)
        if entry.zone then GameTooltip:AddLine(entry.shownZone or entry.zone, 0.7, 0.7, 0.7) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.Format("You've killed %d. From their drops, about %s.", entry.kills or 0,
            ns.MaterialFinder.KillText(entry.perKill)), 0.9, 0.9, 0.9, true)
        if entry.perHour then
            GameTooltip:AddLine(L.Format("At your pace, about %s an hour.",
                tostring(math.floor(entry.perHour * 10 + 0.5) / 10)), 0.35, 0.85, 0.45, true)
        end
        for _, item in ipairs(entry.items or {}) do
            GameTooltip:AddLine(L.Format("Drops %s (%d times)", item.name or "?", item.corpses or 0), 0.7, 0.7, 0.7)
        end
        GameTooltip:AddLine(L["Click to see more."], 0.5, 0.5, 0.5)
        GameTooltip:Show()
        return
    end

    Widgets.ShowItemTooltip(row, "ANCHOR_LEFT", entry.itemID, entry.name)
    GameTooltip:AddLine(" ")

    if entry.kind == "had" then
        GameTooltip:AddLine(L.Format("You broke %d. %d of them gave %s.", entry.casts or 0, entry.times or 0,
            MaterialName()), 0.9, 0.9, 0.9, true)
    else
        if (entry.chance or 0) >= 0.995 then
            GameTooltip:AddLine(L.Format("Breaking one gives %s every time.", MaterialName()), 0.9, 0.9, 0.9, true)
        else
            GameTooltip:AddLine(L.Format("Breaking one gives %s about 1 in %d times.", MaterialName(),
                math.max(2, math.floor(1 / math.max(entry.chance or 0, 0.0001) + 0.5))), 0.9, 0.9, 0.9, true)
        end
        if entry.costEach then
            GameTooltip:AddLine(L.Format("That's about %s for each one you get.",
                Util.FormatMoney(entry.costEach, { noColor = true })), 0.35, 0.85, 0.45, true)
        end
    end
    GameTooltip:AddLine(L["Click to see more."], 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local function ShowRowTooltip(row, entry)
    if entry.kind == "section" then return end
    if state.view == "material" then return ShowMaterialTooltip(row, entry) end

    Widgets.ShowItemTooltip(row, "ANCHOR_LEFT", entry.itemID, entry.name)

    if entry.kind == "bag" then return ShowBagTooltip(entry) end

    GameTooltip:AddLine(" ")
    if entry.gain > 0 then
        GameTooltip:AddLine(L.Format("Buy at %s, disenchant, and sell the materials: about %s profit.",
            Util.FormatMoney(entry.buy, { noColor = true }),
            Util.FormatMoney(entry.gain, { noColor = true })), 0.35, 0.85, 0.45, true)
    else
        GameTooltip:AddLine(L.Format("Buying it to disenchant loses about %s.",
            Util.FormatMoney(-entry.gain, { noColor = true })), 0.85, 0.35, 0.35, true)
    end

    if entry.canDisenchant == nil then
        GameTooltip:AddLine(L["None of your characters has Enchanting."], 0.85, 0.35, 0.35, true)
    end

    if entry.stale then
        GameTooltip:AddLine(L["Scanned a while ago, so it may have sold."], 0.91, 0.76, 0.35, true)
    end

    GameTooltip:AddLine(L["Right-click to search the auction house for it. What you buy then is marked to disenchant."],
        0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

--------------------------------------------------------------------------------
-- Detail panel
--------------------------------------------------------------------------------

local function BuildDetail(parent)
    local detail = Theme.CreatePanel(parent, "window")
    detail:SetWidth(DETAIL_WIDTH)

    Theme.AccentStripe(detail, 2, 0.6)

    local icon = Theme.CreateItemIcon(detail, 30)
    icon:SetPoint("TOPLEFT", 12, -12)
    detail.icon = icon
    if Widgets.ItemHotspot then Widgets.ItemHotspot(icon) end

    local title = Theme.CreateLabel(detail, "large", "accent")
    title:SetPoint("TOPLEFT", 50, -12)
    title:SetPoint("TOPRIGHT", -12, -12)
    title:SetWordWrap(true)
    detail.title = title

    local subtitle = Theme.CreateLabel(detail, "small", "muted")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    subtitle:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    subtitle:SetWordWrap(true)
    detail.subtitle = subtitle

    -- Arcane Salvager (the owner said build it, 2026-11-24): a purple line
    -- across the top while Salvager mode is on, with Stop when only the
    -- cast turned it on, and a Plain / Salvager / Side by Side switch above
    -- Breaks Into. Both show only with Keep Salvager Results Apart ticked.
    local bar = CreateFrame("Frame", nil, detail)
    bar:SetPoint("TOPLEFT", 8, -8)
    bar:SetPoint("TOPRIGHT", -8, -8)
    bar:SetHeight(34)
    if Theme.Fill then Theme.Fill(bar, "xp", 0.28) end
    if Theme.Border then Theme.Border(bar, "way_disenchant", 0.8) end
    bar:Hide()
    detail.salvagerBar = bar

    local dot = bar.CreateTexture and bar:CreateTexture(nil, "ARTWORK")
    if dot then
        dot:SetSize(6, 6)
        dot:SetPoint("LEFT", 8, 0)
        dot:SetColorTexture(Theme.Unpack("way_disenchant"))
    end

    local stop = Widgets.CreateButton(bar, L["Stop"], function()
        if ns.DisenchantLog then ns.DisenchantLog:StopSalvager() end
    end, { height = 20 })
    stop:SetPoint("RIGHT", -6, 0)
    do  -- As wide as its word, in any language.
        local label = rawget(stop, "label")
        local ok, width = false, nil
        if label then ok, width = pcall(label.GetStringWidth, label) end
        stop:SetWidth(math.max(44, (ok and type(width) == "number" and math.ceil(width) or 30) + 20))
    end
    detail.salvagerStop = stop

    local barText = Theme.CreateLabel(bar, "tiny", "text")
    barText:SetPoint("LEFT", 20, 0)
    barText:SetPoint("RIGHT", stop, "LEFT", -6, 0)
    barText:SetWordWrap(true)
    barText:SetText(L["Arcane Salvager is up. Your disenchants count as Salvager ones."])
    detail.salvagerText = barText

    local switch = Widgets.CreateTabStrip(detail, {
        { key = "plain",    text = L["Plain"] },
        { key = "salvager", text = L["Salvager"] },
        { key = "side",     text = L["Side by Side"] },
    }, function(key)
        state.salvagerView = key
        detail.salvagerSwitch:Select(key)
        if detail.redraw then detail.redraw() end
    end)
    switch:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", -38, -8)
    switch:Select(state.salvagerView)
    switch:Hide()
    detail.salvagerSwitch = switch

    local heading = Theme.CreateHeading(detail, L["Breaks Into"])
    heading:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", -38, -12)
    detail.heading = heading

    -- Where the chances come from, on the heading's hover (2026-12-04).
    local headingHover = CreateFrame("Frame", nil, detail)
    headingHover:SetAllPoints(heading)
    headingHover:EnableMouse(true)
    headingHover:SetScript("OnEnter", function(self)
        if not detail.chanceNote or detail.chanceNote == "" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(detail.chanceNote, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    headingHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    detail.headingHover = headingHover

    detail.sideLines = {}

    detail.outcomeLines = {}

    local summary = CreateFrame("Frame", nil, detail)
    summary:SetPoint("BOTTOMLEFT", 12, 110)
    summary:SetPoint("BOTTOMRIGHT", -12, 110)
    summary:SetHeight(70)
    detail.summary = summary

    local function SummaryRow(index)
        local label = Theme.CreateLabel(summary, "small", "muted")
        label:SetPoint("TOPLEFT", 0, -(index - 1) * 17)

        local value = Theme.CreateLabel(summary, "small", "text", "RIGHT")
        value:SetPoint("TOPRIGHT", 0, -(index - 1) * 17)

        return { label = label, value = value }
    end

    detail.lines = { SummaryRow(1), SummaryRow(2), SummaryRow(3), SummaryRow(4) }

    -- The session's worth, on its line's hover (2026-12-04).
    local sessionHover = CreateFrame("Frame", nil, summary)
    sessionHover:SetPoint("TOPLEFT", detail.lines[4].label, "TOPLEFT", 0, 2)
    sessionHover:SetPoint("BOTTOMRIGHT", detail.lines[4].value, "BOTTOMRIGHT", 0, -2)
    sessionHover:EnableMouse(true)
    sessionHover:SetScript("OnEnter", function(self)
        if not detail.sessionNote then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(detail.sessionNote, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    sessionHover:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local verdict = Theme.CreateLabel(detail, "small", "profit")
    verdict:SetPoint("BOTTOMLEFT", summary, "TOPLEFT", 0, 6)
    verdict:SetPoint("BOTTOMRIGHT", summary, "TOPRIGHT", 0, 6)
    verdict:SetWordWrap(true)
    detail.verdict = verdict

    local note = Theme.CreateLabel(detail, "tiny", "dim")
    note:SetPoint("BOTTOMLEFT", 12, 50)
    note:SetPoint("BOTTOMRIGHT", -12, 50)
    note:SetWordWrap(true)
    note:SetJustifyV("BOTTOM")
    note:SetHeight(60)
    detail.note = note

    -- Search, then Buy One on each click once the search is back.
    local searchButton = Widgets.CreateButton(detail, L["Search the Auction House"], AuctionButtonClicked,
        { width = 180, primary = true, height = 24 })
    searchButton:SetPoint("BOTTOMLEFT", 12, 20)
    searchButton.tooltipText = L["Finds this item on the auction house. You click Buy yourself."]
    detail.searchButton = searchButton

    -- Under it: how many more are deals, or how many were bought.
    local quickLine = Theme.CreateLabel(detail, "tiny", "muted")
    quickLine:SetPoint("BOTTOMLEFT", 12, 5)
    quickLine:SetPoint("BOTTOMRIGHT", -12, 5)
    quickLine:SetWordWrap(false)
    quickLine:Hide()
    detail.quickLine = quickLine

    -- Disenchant, for an item in the bags. The click itself is taken by the
    -- secure button UI/Disenchanter.lua lays over this one; this handler
    -- only runs when that button is not there, so it says why.
    local disenchantButton = Widgets.CreateButton(detail, L["Disenchant"], function()
        local entry = state.selected
        local check = ns.Disenchanter:Check(entry and entry.itemID)

        if not check.ok then
            ns.Print(check.why)
        else
            ns.Warn(L["that click missed the Disenchant button. Click it again, and if it misses twice, type /bts disenchant and send the lines it prints."])
        end
    end, { width = 120, primary = true, height = 24 })
    disenchantButton:SetPoint("BOTTOMLEFT", 12, 14)
    detail.disenchantButton = disenchantButton

    -- Find a material: Queue one for a craft, Show for a mob to farm.
    local actionButton = Widgets.CreateButton(detail, L["Queue One"], function()
        local entry = state.selected
        if not entry then return end
        if entry.kind == "craft" and entry.recipeID then
            local ok, why = ns.Queue:Add(entry.recipeID, 1)
            if ok then
                ns.Print(L.Format("Queued one %s to make and break.", entry.name or L["item"]))
            else
                ns.Print(why or L["That craft can't be queued right now."])
            end
        elseif entry.kind == "farm" then
            local farm = _G.BlackthornesFarmer and _G.BlackthornesFarmer.DisenchantFarm
            local ok, shown = pcall(function() return farm:Show(entry.mob) end)
            if not (ok and shown) then
                ns.Print(L.Format("Couldn't open %s in Farmer.", entry.mob or L["it"]))
            end
        end
    end, { width = 140, primary = true, height = 24 })
    actionButton:SetPoint("BOTTOMLEFT", 12, 14)
    actionButton:Hide()
    detail.actionButton = actionButton

    local disenchantStatus = Theme.CreateLabel(detail, "tiny", "warn")
    disenchantStatus:SetPoint("LEFT", disenchantButton, "RIGHT", 8, 0)
    disenchantStatus:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    disenchantStatus:SetWordWrap(true)
    detail.disenchantStatus = disenchantStatus

    local empty = Theme.CreateLabel(detail, "small", "dim", "CENTER")
    empty:SetPoint("CENTER")
    empty:SetWidth(DETAIL_WIDTH - 40)
    empty:SetWordWrap(true)
    empty:SetText(L["Pick a row to see what it breaks into."])
    detail.empty = empty

    return detail
end

local function SetLine(line, label, value, color)
    line.label:SetShown(label ~= nil)
    line.value:SetShown(label ~= nil)
    if not label then return end

    line.label:SetText(label)
    line.value:SetText(value or "")
    line.value:SetTextColor(Theme.Unpack(color or "text"))
end

--- Arm the Disenchant button for a bag item, or say why it cannot be.
local function UpdateDisenchantButton(entry)
    local detail = widgets.detail
    local button = detail.disenchantButton
    local disenchanter = ns.Disenchanter

    local check = disenchanter:Check(entry and entry.itemID)

    button:SetEnabledState(check.ok)
    button.tooltipText = check.ok
        and L.Format("Disenchant one %s from your bags.", entry.name or L["item"]) or check.why
    detail.disenchantStatus:SetText(check.ok and "" or check.why)

    if check.ok then
        disenchanter:Arm(button, entry.itemID, check.bag, check.slot)
    elseif disenchanter.anchor == button then
        disenchanter:Disarm()
    end
end

-- A "breaks into" line runs the width of the detail panel, less its margins.
local OUTCOME_WIDTH = DETAIL_WIDTH - 24

--- Give a "breaks into" line's name the room its price leaves, and the line
--- the height the name wraps to. With a fixed room, a long name ran under a
--- wide price ("12g 34s 56c each") or ended in "...".
local function FitOutcomeLine(line)
    local ok, priceWidth = pcall(line.value.GetStringWidth, line.value)
    if not ok or type(priceWidth) ~= "number" then priceWidth = 74 end

    line.name:SetWidth(math.max(40, OUTCOME_WIDTH - 18 - 6 - math.ceil(priceWidth)))

    local gotHeight, height = pcall(line.name.GetStringHeight, line.name)
    if not gotHeight or type(height) ~= "number" then height = 0 end
    line.frame:SetHeight(math.max(16, math.ceil(height) + 2))
end

--- Draw what the chances and prices are for one outcome list, under the heading.
local function DrawOutcomes(detail, breakdown)
    local anchor = detail.heading
    for index, outcome in ipairs(breakdown.outcomes or {}) do
        local line = detail.outcomeLines[index]

        if not line then
            local frame = CreateFrame("Frame", nil, detail)
            frame:SetHeight(16)

            local icon = Theme.CreateItemIcon(frame, 14)
            icon:SetPoint("LEFT", 0, 0)
            if Widgets.ItemHotspot then Widgets.ItemHotspot(icon, frame) end

            -- Its width is set to what the price leaves, see FitOutcomeLine.
            local name = Theme.CreateLabel(frame, "small", "text")
            name:SetPoint("LEFT", 18, 0)
            name:SetWordWrap(true)

            local value = Theme.CreateLabel(frame, "small", "muted", "RIGHT")
            value:SetPoint("RIGHT", 0, 0)

            line = { frame = frame, icon = icon, name = name, value = value }
            detail.outcomeLines[index] = line
        end

        line.frame:ClearAllPoints()
        line.frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, index == 1 and -6 or 0)
        line.frame:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -12, 0)

        local count = outcome.min == outcome.max and tostring(outcome.min)
            or ("%d-%d"):format(outcome.min, outcome.max)

        -- Each disenchant gives one of these; the value is their average.
        local named = Util.ColorItemName(outcome.itemID, outcome.name) or Util.GetItemLabel(outcome.itemID)
        if outcome.soFar then
            line.name:SetText(("%s  %s"):format(L.Format("%d so far", outcome.soFar), named))
        else
            line.name:SetText(("%s%%  %sx %s"):format(Util.Round(outcome.chance * 100, 1), count, named))
        end
        Theme.SetItemIcon(line.icon, outcome.itemID)

        if outcome.price then
            line.value:SetText(L.Format("%s each", Money(outcome.price)))
            line.value:SetTextColor(Theme.Unpack("muted"))
        else
            line.value:SetText(L["no price"])
            line.value:SetTextColor(Theme.Unpack("dim"))
        end

        FitOutcomeLine(line)
        line.frame:Show()
        anchor = line.frame
    end
end

--------------------------------------------------------------------------------
-- At an Arcane Salvager
--------------------------------------------------------------------------------

--- Price By: Salvager (Disenchant:PricedBySalvager), false without it.
local function PricedBySalvager()
    local Disenchant = ns.Disenchant
    return Disenchant ~= nil and Disenchant.PricedBySalvager ~= nil and Disenchant:PricedBySalvager() or false
end

local function SalvagerOn()
    local log = ns.DisenchantLog
    return log ~= nil and log.SalvagerApart ~= nil and log:SalvagerApart() or false
end

--- The purple line, and the icon and title moved down under it.
local function UpdateSalvagerBar(detail)
    local up, byBuff = false, false
    if SalvagerOn() then up, byBuff = ns.DisenchantLog:SalvagerUp() end

    detail.salvagerBar:SetShown(up)
    detail.salvagerStop:SetShown(up and not byBuff)
    if up and not byBuff then
        detail.salvagerText:SetPoint("RIGHT", detail.salvagerStop, "LEFT", -6, 0)
    else
        detail.salvagerText:SetPoint("RIGHT", detail.salvagerBar, "RIGHT", -8, 0)
    end

    local top = up and -50 or -12
    detail.icon:ClearAllPoints()
    detail.icon:SetPoint("TOPLEFT", 12, top)
    detail.title:ClearAllPoints()
    detail.title:SetPoint("TOPLEFT", 50, top)
    detail.title:SetPoint("TOPRIGHT", -12, top)
end

--- Show the switch (or not), and hang Breaks Into under whichever is last.
local function PlaceSwitch(detail, shown)
    detail.salvagerSwitch:SetShown(shown)
    if shown then detail.salvagerSwitch:Select(state.salvagerView) end

    detail.heading:ClearAllPoints()
    if shown then
        detail.heading:SetPoint("TOPLEFT", detail.salvagerSwitch, "BOTTOMLEFT", 0, -8)
    else
        detail.heading:SetPoint("TOPLEFT", detail.subtitle, "BOTTOMLEFT", -38, -12)
    end
end

local function HideSideLines(detail)
    for _, line in ipairs(detail.sideLines) do line.frame:Hide() end
end

--- "58% (1.4)": how often, and how many on average when it is not one.
--- Under 10% it keeps one decimal, so a 0.5% Nexus Crystal reads 0.5%, not 1%.
local function ChanceText(outcome)
    if not outcome then return "" end
    local percent = (outcome.chance or 0) * 100
    local text = ("%s%%"):format(Util.Round(percent, percent < 10 and 1 or 0))
    local average = outcome.average or ((outcome.min or 1) + (outcome.max or 1)) / 2
    if math.abs(average - 1) > 0.05 then
        text = ("%s (%s)"):format(text, Util.Round(average, 1))
    end
    return text
end

--- For the tests (tools/test_disenchantchance.lua).
UI.DisenchantChanceText = ChanceText

local SIDE_PLAIN_X, SIDE_SALVAGER_X = -70, 0
local SIDE_COLUMN = 64

--- One Side by Side line: a name on the left, Plain and Salvager on the right.
local function SideLine(detail, index)
    local line = detail.sideLines[index]
    if line then return line end

    local frame = CreateFrame("Frame", nil, detail)
    frame:SetHeight(16)

    local name = Theme.CreateLabel(frame, "small", "text")
    name:SetPoint("LEFT", 0, 0)
    name:SetPoint("RIGHT", frame, "RIGHT", SIDE_PLAIN_X - SIDE_COLUMN - 4, 0)
    name:SetWordWrap(true)

    local plain = Theme.CreateLabel(frame, "small", "text", "RIGHT")
    plain:SetPoint("RIGHT", SIDE_PLAIN_X, 0)
    plain:SetWidth(SIDE_COLUMN)
    plain:SetWordWrap(true)

    local salvager = Theme.CreateLabel(frame, "small", "text", "RIGHT")
    salvager:SetPoint("RIGHT", SIDE_SALVAGER_X, 0)
    salvager:SetWidth(SIDE_COLUMN)
    salvager:SetWordWrap(true)

    line = { frame = frame, name = name, plain = plain, salvager = salvager }
    detail.sideLines[index] = line
    return line
end

local function Height(label)
    local ok, height = pcall(label.GetStringHeight, label)
    return ok and type(height) == "number" and height or 12
end

--- Draw the Side by Side lines under Breaks Into.
-- @param rows { { name, plain, salvager, nameColor, plainColor, salvagerColor } }
local function DrawSide(detail, rows)
    local anchor = detail.heading
    for index, row in ipairs(rows) do
        local line = SideLine(detail, index)

        line.frame:ClearAllPoints()
        line.frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, index == 1 and -6 or -2)
        line.frame:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -12, 0)

        line.name:SetText(row.name or "")
        line.name:SetTextColor(Theme.Unpack(row.nameColor or "text"))
        line.plain:SetText(row.plain or "")
        line.plain:SetTextColor(Theme.Unpack(row.plainColor or "text"))
        line.salvager:SetText(row.salvager or "")
        line.salvager:SetTextColor(Theme.Unpack(row.salvagerColor or "text"))

        line.frame:SetHeight(math.max(16, math.ceil(math.max(Height(line.name), Height(line.plain),
            Height(line.salvager))) + 2))
        line.frame:Show()
        anchor = line.frame
    end
end

--- "From your own 40 plain and 14 Salvager disenchants of this item."
local function SideNote(itemID, salvagerFacts)
    local log = ns.DisenchantLog
    local _, plainFacts = ns.Disenchant:GetOutcomes(itemID)
    local plainCasts = 0
    if salvagerFacts.byItem then
        local own = log and log:GetItem(itemID)
        plainCasts = own and own.casts or 0
        return L.Format("From your own %d plain and %d Salvager disenchants of this item.",
            plainCasts, salvagerFacts.casts or 0)
    end
    local band = log and plainFacts and log:GetBand(plainFacts.key)
    plainCasts = band and band.casts or 0
    return L.Format("From your own %d plain and %d Salvager disenchants of items like this.",
        plainCasts, salvagerFacts.casts or 0)
end

--- Draw Breaks Into for the view picked on the switch.
--
-- @return nil for the plain view (the caller fills it as always), else
--   { view, value, partial, note } for the Salvager or Side by Side view.
local function DrawView(detail, entry, breakdown)
    HideSideLines(detail)

    local on = SalvagerOn() and entry.itemID ~= nil
    PlaceSwitch(detail, on)

    local view = on and state.salvagerView or "plain"

    -- Side by Side has its own value lines, and its list runs down into the
    -- summary's place (seen in game 2026-11-24: the compare line sat on top
    -- of Disenchant value and Sells for), so the summary steps aside.
    detail.summary:SetShown(view ~= "side")
    if view == "plain" then
        DrawOutcomes(detail, breakdown)
        return nil
    end

    local Disenchant = ns.Disenchant
    local value, partial, salvaged = Disenchant:GetSalvagerValue(entry.itemID)
    local facts = salvaged and salvaged.facts or {}
    local enough = salvaged and #(salvaged.outcomes or {}) > 0
    local seen = facts.seen and facts.seen.got or {}

    local result = { view = view, value = value, partial = partial }
    if not enough then
        local more = math.max(1, facts.need or Disenchant.SALVAGER_LEARN_AFTER)
        result.note = PricedBySalvager()
            and L.Format("This item keeps its plain price until you disenchant %d more at a Salvager.", more)
            or L.Format("Disenchant %d more at a Salvager to see its chances.", more)
    elseif view == "salvager" then
        result.note = facts.byItem
            and L.Format("Chances come from your own %d Salvager disenchants of this item.", facts.casts or 0)
            or L.Format("Chances come from your own %d Salvager disenchants of items like this.", facts.casts or 0)
    else
        result.note = SideNote(entry.itemID, facts)
    end

    if view == "salvager" then
        if enough then
            DrawOutcomes(detail, salvaged)
        else
            -- Too few yet: what came out so far, by how often.
            local soFar = {}
            for materialID, got in pairs(seen) do
                soFar[#soFar + 1] = { itemID = materialID, soFar = got.times or 0,
                    min = got.min or 1, max = got.max or 1,
                    name = Disenchant:MaterialName(materialID),
                    price = Disenchant:GetMaterialPrice(materialID) }
            end
            table.sort(soFar, function(a, b)
                if a.soFar ~= b.soFar then return a.soFar > b.soFar end
                return a.itemID < b.itemID
            end)
            DrawOutcomes(detail, { outcomes = soFar })
        end
        return result
    end

    -- Side by Side: every material either record has, plain order first.
    local plainBy, salvagerBy, order, listed = {}, {}, {}, {}
    for _, outcome in ipairs(breakdown.outcomes or {}) do
        plainBy[outcome.itemID] = outcome
        if not listed[outcome.itemID] then order[#order + 1] = outcome.itemID; listed[outcome.itemID] = true end
    end
    for _, outcome in ipairs(enough and salvaged.outcomes or {}) do
        salvagerBy[outcome.itemID] = outcome
        if not listed[outcome.itemID] then order[#order + 1] = outcome.itemID; listed[outcome.itemID] = true end
    end
    if not enough then
        for materialID in pairs(seen) do
            if not listed[materialID] then order[#order + 1] = materialID; listed[materialID] = true end
        end
    end

    local rows = { { name = L["Gives"], plain = L["Plain"], salvager = L["Salvager"],
        nameColor = "muted", plainColor = "muted", salvagerColor = "muted" } }

    for _, materialID in ipairs(order) do
        local cell
        if enough then
            cell = ChanceText(salvagerBy[materialID])
        else
            local got = seen[materialID]
            cell = got and L.Format("%d so far", got.times or 0) or ""
        end
        rows[#rows + 1] = {
            name = Util.ColorItemName(materialID, Disenchant:MaterialName(materialID))
                or Util.GetItemLabel(materialID),
            plain = ChanceText(plainBy[materialID]),
            salvager = cell,
            salvagerColor = enough and "text" or "dim",
        }
    end

    local plainValue = entry.value or Disenchant:GetValue(entry.itemID)
    if enough then
        rows[#rows + 1] = {
            name = L["Disenchant value"],
            plain = plainValue and Util.FormatMoney(plainValue) or "",
            salvager = value and Util.FormatMoney(value) or "",
        }
        if value and plainValue and plainValue > 0 then
            local gap = value - plainValue
            local percent = math.floor(math.abs(gap) / plainValue * 100 + 0.5)
            local text = gap >= 0
                and L.Format("%s more (%d%%)", Util.FormatMoney(gap, { noColor = true }), percent)
                or L.Format("%s less (%d%%)", Util.FormatMoney(-gap, { noColor = true }), percent)
            rows[#rows + 1] = { name = L["The Salvager gives"], salvager = text,
                salvagerColor = gap >= 0 and "profit" or "loss" }
            -- The compare text is wide: it takes both columns.
            result.compareWide = true
        end
    end

    DrawSide(detail, rows)

    -- The compare line's words run across both columns.
    local last = detail.sideLines[#rows]
    if result.compareWide and last then
        last.salvager:SetWidth(SIDE_COLUMN * 2 + 6)
    end
    for index = 1, #rows - (result.compareWide and 1 or 0) do
        detail.sideLines[index].salvager:SetWidth(SIDE_COLUMN)
    end
    if result.compareWide and last then
        last.frame:SetHeight(math.max(16, math.ceil(math.max(Height(last.name), Height(last.salvager))) + 2))
    end

    return result
end

--- A row priced by the Salvager, with its plain figures back in place: the
--- detail's Plain and Side by Side views show plain ones, and its Salvager
--- view works the Salvager's out for itself. Any other row as it is.
local function PlainEntry(entry)
    if not (entry and entry.plain) then return entry end
    local copy = {}
    for key, value in pairs(entry) do copy[key] = value end
    local plain = entry.plain
    copy.value, copy.partial, copy.gain, copy.beatsSale = plain.value, plain.partial, plain.gain, plain.beatsSale
    if entry.kind == "auction" then copy.net, copy.margin = plain.net, plain.margin end
    copy.plain, copy.bySalvager = nil, nil
    return copy
end

--- The detail panel for an item in the bags (2026-12-04): no line under the
--- name, Disenchant leads, the better price is green with how much more
--- beside it, and where the chances come from is on Breaks Into's hover.
local function UpdateBagDetail(entry)
    local detail = widgets.detail
    local breakdown = entry.breakdown or {}
    local facts = breakdown.facts or {}

    detail.subtitle:SetText("")

    local salvagerView = DrawView(detail, entry, breakdown)

    local lines = detail.lines
    local gap = entry.value and entry.sells and (entry.value - entry.sells) or nil
    local function More(amount)
        local r, g, b = Theme.Unpack("profit")
        local hex = type(r) == "number"
            and ("ff%02x%02x%02x"):format(r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5)
            or "ffffffff"
        return ("  |c%s+%s|r"):format(hex,
            Util.FormatMoney(amount, { noColor = true, short = true }))
    end
    if entry.value then
        local text = entry.partial and L.Format("%s  or more", Util.FormatMoney(entry.value))
            or Util.FormatMoney(entry.value)
        if gap and gap > 0 then text = text .. More(gap) end
        SetLine(lines[1], L["Disenchant:"], text, entry.beatsSale and "profit" or "text")
    else
        SetLine(lines[1], L["Disenchant:"], L["materials not scanned"], "dim")
    end

    if entry.sells then
        local text = Util.FormatMoney(entry.sells)
        if gap and gap < 0 then text = text .. More(-gap) end
        SetLine(lines[2], entry.sellsAt == "vendor" and L["Vendor Pays:"] or L["Sells For:"],
            text, gap and gap < 0 and "profit" or "muted")
    else
        SetLine(lines[2], L["Sells For:"], entry.soulbound and L["soulbound, no vendor price"] or L["no price"], "dim")
    end

    if entry.bought then
        SetLine(lines[3], L["In Your Bags:"], L.Format("%d, %d bought to disenchant", entry.count or 0, entry.bought), "muted")
    else
        SetLine(lines[3], L["In Your Bags:"], tostring(entry.count or 0), "muted")
    end

    -- A running total that grows with every click; its worth on the hover.
    local count, worth = Session()
    detail.sessionNote = nil
    if count > 0 then
        SetLine(lines[4], L["Disenchanted This Session:"], tostring(count), "text")
        detail.sessionNote = L.Format("Worth %s.", Util.FormatMoney(worth, { noColor = true, short = true }))
    else
        SetLine(lines[4], nil)
    end

    -- Only the bought-to-disenchant note stays as a sentence.
    if entry.bought then
        detail.verdict:SetText(L["You bought it to disenchant. Right-click its row to unmark it."])
        detail.verdict:SetTextColor(0.73, 0.55, 1) -- house-ok (the bought-to-disenchant purple it always had)
    else
        detail.verdict:SetText("")
    end

    local note
    if facts.source == "yours" then
        note = L.Format("Chances come from %s.", ns.Disenchant:YoursPhrase(facts))
    else
        note = L["Rough chances for now. They get better as you disenchant."]
    end
    if not entry.soulbound then
        note = note .. L[" If it is already bound to you, only a vendor will buy it."]
    end

    -- The Salvager's own value and note; prices elsewhere stay plain.
    if salvagerView then
        if salvagerView.view == "salvager" then
            if salvagerView.value then
                SetLine(lines[1], L["Disenchant:"], salvagerView.partial
                    and L.Format("%s  or more", Util.FormatMoney(salvagerView.value))
                    or Util.FormatMoney(salvagerView.value), "text")
            else
                SetLine(lines[1], nil)
            end
        end
        detail.verdict:SetText("")
        note = salvagerView.note
    end
    -- The chance note sits on the heading's hover; the Salvager's own
    -- note stays in sight, since it says what to do next.
    if salvagerView and note then
        detail.chanceNote = nil
        detail.note:SetText(note)
    else
        detail.chanceNote = note
        detail.note:SetText("")
    end

    UpdateDisenchantButton(entry)
end

-- Rows of the Find a material view with a detail of their own; its bag and
-- auction rows show their item as the other views do.
local OWN_DETAIL = { had = true, craft = true, farm = true }

--- Give the action button its words and the width they need.
local function SetAction(text)
    local button = widgets.detail.actionButton
    button:SetText(text)
    local label = rawget(button, "label")
    local ok, width = false, nil
    if label then ok, width = pcall(label.GetStringWidth, label) end
    button:SetWidth(math.max(140, (ok and type(width) == "number" and math.ceil(width) or 0) + 28))
    button:Show()
end

--- The detail panel for a row of the Find a material view that is not an
--- item to break now or buy.
local function UpdateMaterialDetail(entry)
    local detail = widgets.detail
    local lines = detail.lines
    local material = MaterialName()
    local Finder = ns.MaterialFinder

    detail.subtitle:SetTextColor(Theme.Unpack("muted"))

    if entry.kind == "had" then
        detail.heading:Hide()
        detail.subtitle:SetText(L.Format("You've broken this before, and it gave %s.", material))
        SetLine(lines[1], L["You broke"], tostring(entry.casts or 0), "text")
        SetLine(lines[2], L["Times it gave one"], tostring(entry.times or 0), "profit")
        SetLine(lines[3], L["How many in all"], tostring(entry.total or 0), "text")
        SetLine(lines[4], L["How you got it"], HowText(entry), "muted")
        detail.verdict:SetText(L.Format("%d of your %d gave %s.", entry.times or 0, entry.casts or 0, material))
        detail.verdict:SetTextColor(Theme.Unpack("profit"))
        detail.note:SetText(L["From your own disenchants."])
        return
    end

    if entry.kind == "craft" then
        detail.subtitle:SetText(L.Format("You can make this. %d ready to make now.", entry.craftableNow or 0))
        DrawOutcomes(detail, entry.breakdown or {})
        SetLine(lines[1], L["Materials cost"], entry.cost and Util.FormatMoney(entry.cost) or L["no price"],
            entry.cost and "text" or "dim")
        SetLine(lines[2], L["Odds"], Finder.OddsText(entry.chance), "text")
        SetLine(lines[3], L.Format("Cost for each %s", material),
            entry.costEach and Util.FormatMoney(entry.costEach) or L["no price"], entry.costEach and "text" or "dim")
        SetLine(lines[4], nil)
        detail.verdict:SetText(L["Make it, then break it."])
        detail.verdict:SetTextColor(Theme.Unpack("profit"))
        local facts = entry.breakdown and entry.breakdown.facts or {}
        detail.note:SetText(facts.source == "yours"
            and L.Format("Chances come from %s.", ns.Disenchant:YoursPhrase(facts))
            or L["Rough chances for now. They get better as you disenchant."])
        SetAction(L["Queue One"])
        return
    end

    -- A mob to farm.
    detail.heading:Hide()
    local best = entry.items and entry.items[1]
    Theme.SetItemIcon(detail.icon, best and best.id)
    detail.subtitle:SetText(entry.shownZone or entry.zone or "")
    SetLine(lines[1], L["Your kills"], tostring(entry.kills or 0), "text")
    SetLine(lines[2], L["Odds"], Finder.KillText(entry.perKill), "text")
    SetLine(lines[3], L["An hour"], entry.perHour
        and L.Format("about %s", tostring(math.floor(entry.perHour * 10 + 0.5) / 10)) or L["not timed yet"],
        entry.perHour and "profit" or "dim")
    SetLine(lines[4], nil)

    local names = {}
    for _, item in ipairs(entry.items or {}) do names[#names + 1] = item.name end
    detail.verdict:SetText(#names > 0 and L.Format("Break what it drops: %s.", table.concat(names, ", ")) or "")
    detail.verdict:SetTextColor(Theme.Unpack("profit"))
    detail.note:SetText(L["From your own kills."])
    SetAction(L["Show in Farmer"])
end

local function UpdateDetail(entry)
    -- A bag or auction row of Find a material shows its item as the other
    -- views do.
    if entry and entry.source and (entry.kind == "bag" or entry.kind == "auction") then
        entry = entry.source
    end
    entry = PlainEntry(entry)

    local detail = widgets.detail
    local shown = entry ~= nil
    local own = shown and OWN_DETAIL[entry.kind] or false
    local isBag = shown and entry.kind == "bag"

    detail.empty:SetShown(not shown)

    for _, line in ipairs(detail.outcomeLines) do
        line.frame:Hide()
    end
    HideSideLines(detail)
    UpdateSalvagerBar(detail)
    PlaceSwitch(detail, false)

    for _, part in ipairs({ detail.icon, detail.title, detail.subtitle, detail.heading,
                            detail.summary, detail.verdict, detail.note }) do
        part:SetShown(shown)
    end

    detail.searchButton:SetShown(shown and not isBag and not own)
    UpdateQuickBuy()
    detail.actionButton:Hide()

    -- Hiding the button takes the secure button away with it.
    detail.disenchantButton:SetShown(isBag)
    detail.disenchantStatus:SetShown(isBag)

    if not shown then return end

    detail.title:SetText(entry.name or L.Format("item %s", tostring(entry.itemID)))
    Theme.SetItemNameColor(detail.title, entry.itemID, "accent", KnownQuality(entry))
    Theme.SetItemIcon(detail.icon, entry.itemID, entry.link)

    if isBag then return UpdateBagDetail(entry) end
    if own then return UpdateMaterialDetail(entry) end

    local breakdown = entry.breakdown or {}
    local facts = breakdown.facts or {}

    if entry.canDisenchant == nil then
        detail.subtitle:SetText(L.Format(facts.isWeapon and L["Item level %d %s weapon. %s"]
                or L["Item level %d %s armor. %s"],
            facts.itemLevel or 0, QualityWord(facts.qualityName), L["None of your characters has Enchanting."]))
    else
        detail.subtitle:SetText(L.Format(facts.isWeapon and L["Item level %d %s weapon."]
                or L["Item level %d %s armor."],
            facts.itemLevel or 0, QualityWord(facts.qualityName)))
    end
    detail.subtitle:SetTextColor(Theme.Unpack(entry.canDisenchant == true and "muted" or "loss"))

    local salvagerView = DrawView(detail, entry, breakdown)

    local lines = detail.lines
    SetLine(lines[1], entry.loneLow and L["Buy for (a lone low listing)"] or L["Buy for"],
        Util.FormatMoney(entry.buy), "text")
    SetLine(lines[2], L["Disenchant value"],
        entry.partial and L.Format("%s  or more", Util.FormatMoney(entry.value)) or Util.FormatMoney(entry.value), "text")
    SetLine(lines[3], L["After the auction house cut"], Util.FormatMoney(entry.net), "muted")
    SetLine(lines[4], L["Profit"], ("%s  (%s)"):format(Util.FormatMoney(entry.gain), MarginText(entry.margin)),
        entry.gain > 0 and "profit" or "loss")

    if entry.gain > 0 then
        detail.verdict:SetText(L.Format("Buying one to disenchant makes about %s.",
            Util.FormatMoney(entry.gain, { noColor = true })))
        detail.verdict:SetTextColor(Theme.Unpack("profit"))
    else
        detail.verdict:SetText(L.Format("Buying one to disenchant loses about %s.",
            Util.FormatMoney(-entry.gain, { noColor = true })))
        detail.verdict:SetTextColor(Theme.Unpack("loss"))
    end

    local note
    if facts.source == "yours" then
        note = L.Format("Chances come from %s.", ns.Disenchant:YoursPhrase(facts))
    else
        note = L["These chances come from Classic's numbers. It's an average, so one disenchant can give more or less."]
    end
    note = note .. L.Format(" The buy price is the cheapest listing when last scanned (%s).",
        entry.age and Util.FormatAgeAgo(entry.age) or L["never"])
    if entry.stale then note = note .. L[" That was a while ago, so it may have sold."] end

    -- The Salvager's chances are shown, and the cut and profit follow its
    -- value. They once stayed plain, which showed a big cut and a loss
    -- once the plain record was moved over (a player's report, 2026-11-25).
    if salvagerView then
        if salvagerView.view == "salvager" then
            if salvagerView.value then
                local value = salvagerView.value
                local cut = ns.Config and ns.Config:Get("auctionCut") or 0.05
                local net = math.floor(value * (1 - cut) + 0.5)
                local gain = net - (entry.buy or 0)
                SetLine(lines[2], L["Disenchant value"], salvagerView.partial
                    and L.Format("%s  or more", Util.FormatMoney(value))
                    or Util.FormatMoney(value), "text")
                SetLine(lines[3], L["After the auction house cut"], Util.FormatMoney(net), "muted")
                SetLine(lines[4], L["Profit"], ("%s  (%s)"):format(Util.FormatMoney(gain),
                    MarginText(entry.buy and entry.buy > 0 and gain / entry.buy or 0)),
                    gain > 0 and "profit" or "loss")
            else
                SetLine(lines[2], nil)
                SetLine(lines[3], nil)
                SetLine(lines[4], nil)
            end
        end
        detail.verdict:SetText("")
        note = salvagerView.note
    end
    detail.note:SetText(note)
end

--------------------------------------------------------------------------------
-- List
--------------------------------------------------------------------------------

-- The last full list and what it was built from. Walking every scanned item
-- is only done again when something it depends on has changed: a redraw for
-- a bag change or an auction event reuses it. At the auction house those
-- redraws come often, and walking thousands of items each time pushed bag
-- items out of the client's memory, so Ready to sell kept losing them.
--
-- A price that moved for a few items (a buy, a search that found none, a
-- price read from a search) redoes only their rows (PatchAuctionRows), so
-- the list never walks every item for one listing.
local built = { key = nil, rows = nil, hidden = 0, pending = 0, places = nil, changes = nil }

local function BuildKey()
    local skill = ns.Disenchant:GetBestEnchanter()

    return table.concat({
        tostring(ns.Prices and ns.Prices:Count() or 0),
        tostring(ns.Prices and ns.Prices.GetLastScan and ns.Prices:GetLastScan() or 0),
        tostring(ns.Disenchant.factsVersion or 0),
        -- Your own disenchants taking over from the built-in table.
        tostring(ns.DisenchantLog and ns.DisenchantLog.version or 0),
        tostring(state.dealsOnly),
        tostring((DisenchantMinimums())),
        tostring(select(2, DisenchantMinimums())),
        tostring(ns.Config:Get("auctionCut")),
        tostring(skill),
        tostring(ns.Scanner and ns.Scanner.isAuctionHouseOpen and true or false),
        tostring(PricedBySalvager()),
    }, "|")
end

--- Everything in the bags that can be disenchanted. Only a bagful, and
--- facts are cached per item, so this is cheap to build on every redraw.
local function BuildBagRows()
    local rows = ns.Disenchant:GetBagRows({ beatsOnly = state.beatsOnly })
    if state.search == "" then return rows end

    local needle = state.search:lower()
    local filtered = {}

    for _, row in ipairs(rows) do
        if (row.name or ""):lower():find(needle, 1, true) then filtered[#filtered + 1] = row end
    end

    return filtered
end

--- The Find a material view: a heading for each way, then its rows. A way
--- with nothing to show, or nothing matching the search, is left out.
local function BuildMaterialRows()
    local Finder = ns.MaterialFinder
    local materialID = state.material
    if not (Finder and materialID) then return {} end

    local needle = state.search:lower()
    local function Matches(row)
        if needle == "" then return true end
        for _, text in ipairs({ row.name or "", row.zone or "", row.shownZone or "", row.mob or "" }) do
            if text:lower():find(needle, 1, true) then return true end
        end
        return false
    end

    local rows = {}
    local function Section(title, list)
        local headed = false
        for _, row in ipairs(list or {}) do
            if Matches(row) then
                if not headed then
                    rows[#rows + 1] = { kind = "section", name = title }
                    headed = true
                end
                rows[#rows + 1] = row
            end
        end
    end

    Section(L["You've Gotten It From"], Finder:Had(materialID))
    local ways = Finder:Ways(materialID)
    Section(L["Break What You Have"], ways.bag)
    Section(L["Buy and Break"], ways.auction)
    Section(L["Make and Break"], ways.craft)
    Section(L["Farm and Break"], ways.farm)
    return rows
end

-- Picked, the tab walked every scanned item in that one frame whenever the
-- list had to be built again (after a scan, the auction house opening or
-- shutting, or new item facts). Once it has drawn, a pick keeps the rows it
-- had and walks a few items a frame (Disenchant:BeginAuctionRows,
-- AuctionRowStep, FinishAuctionRows, the steps GetAuctionRows takes), then
-- draws. Any other refresh (a click, a filter, the bags) still answers at
-- once and drops a build under way. The first draw is at once too, so the
-- list never opens empty. The same way Level Up and Profit build when picked.
local SLICE_MS = 4
local spreadNext = false
local building = nil
local Refresh

--- "plain" or "salvager", as Price By: is set.
local function PriceBy()
    return ns.Config and ns.Config:Get("disenchantPriceBy") == "salvager" and "salvager" or "plain"
end

--- Price By: shows on the Auction House and My Bags lists, only with Keep
--- Salvager Results Apart on.
local function ShowPriceBy()
    if not widgets.priceBy then return end
    local shown = SalvagerOn() and (state.view == "auction" or state.view == "bag")
    widgets.priceBy:SetShown(shown)
    widgets.priceByLabel:SetShown(shown)
    widgets.priceByHover:SetShown(shown)
    if shown then widgets.priceBy:SetValue(PriceBy()) end
end

--- A pick on Price By: saved for the account; the detail's switch follows,
--- so its value and profit match the list.
local function PickPriceBy(value)
    value = value == "salvager" and "salvager" or "plain"
    widgets.priceBy:SetValue(value)
    if PriceBy() == value then return end
    ns.Config:Set("disenchantPriceBy", value)
    state.salvagerView = value
    if Refresh then Refresh() end
end

local function StopBuilding()
    local worker = building
    building = nil
    if worker then worker:Cancel() end
end

--- Still on this tab's auction list, with the window up.
local function StillShowing()
    if UI.activeTab ~= "disenchanting" or state.view ~= "auction" then return false end
    return not (UI.window and UI.window.IsShown) or UI.window:IsShown() == true
end

--- Build the auction rows across frames, then draw. False when it must be
--- at once.
local function BuildInSlices(key, changes, opts)
    local Disenchant = ns.Disenchant
    if not (Util and type(Util.NewWorker) == "function"
        and Disenchant.BeginAuctionRows and Disenchant.AuctionRowStep and Disenchant.FinishAuctionRows) then
        return false
    end

    -- Never built: the first pick looked at every priced item in one
    -- frame (2026-12-04). It builds over frames like any other pick, and
    -- says so where an empty list's words go.
    if not built.rows and widgets.emptyLabel then
        widgets.emptyLabel:SetText(L["Working it out"])
        widgets.emptyLabel:Show()
    end

    local steps = Disenchant:BeginAuctionRows(opts)
    local worker
    worker = Util.NewWorker({
        budgetMs = SLICE_MS,
        onItem = function(itemID)
            if building ~= worker then return end
            -- Another tab or view was picked, or the window shut: the next
            -- time this one shows it builds afresh.
            if not StillShowing() then
                StopBuilding()
                return
            end
            Disenchant:AuctionRowStep(steps, itemID)
        end,
        onDone = function()
            if building ~= worker then return end
            building = nil
            if not StillShowing() then return end

            -- Kept as of when the walk began. The draw then mends whatever
            -- moved since, as it does for any kept list: a few items' rows
            -- (PatchAuctionRows), or a fresh build at once.
            local rows, hidden, pending, places = Disenchant:FinishAuctionRows(steps)
            built.key, built.rows, built.hidden, built.pending = key, rows, hidden or 0, pending or 0
            built.places, built.changes = places, changes
            Disenchant.shownRows, Disenchant.shownBuiltAt = rows, Now()
            Refresh()
        end,
    })
    building = worker
    worker:Start(steps.items)
    return true
end

--- The rows to draw, or nil when the auction list is building over frames
--- and will draw itself.
local function BuildRows(spread)
    if state.view == "bag" then return BuildBagRows() end
    if state.view == "material" then return BuildMaterialRows() end

    local key = BuildKey()
    local changes = ns.Prices and ns.Prices.changes or 0
    local opts = { profitableOnly = state.dealsOnly }

    local patched = false
    if key == built.key and changes ~= built.changes and built.places then
        local items = ns.Prices.TouchedSince and ns.Prices:TouchedSince(built.changes)
        patched = items ~= nil and ns.Disenchant.PatchAuctionRows ~= nil
            and ns.Disenchant:PatchAuctionRows(built, items, opts)
        if patched then built.changes = changes end
    end

    if not patched and (key ~= built.key or changes ~= built.changes) then
        if spread and BuildInSlices(key, changes, opts) then return nil end

        local rows, hidden, pending, places = ns.Disenchant:GetAuctionRows(opts)
        built.key, built.rows, built.hidden, built.pending = key, rows, hidden or 0, pending or 0
        built.places, built.changes = places, changes

        -- For /bts dedeals: what the tab is showing and when it was built.
        ns.Disenchant.shownRows, ns.Disenchant.shownBuiltAt = rows, Now()
    end

    local rows = built.rows
    state.hidden = built.hidden
    state.pending = built.pending

    if state.search == "" and not state.hideTooHigh then return rows end

    local needle = state.search:lower()
    local filtered = {}

    for _, row in ipairs(rows) do
        local matches = needle == "" or (row.name or ""):lower():find(needle, 1, true)
        local canDo = not state.hideTooHigh or row.canDisenchant == true

        if matches and canDo then filtered[#filtered + 1] = row end
    end

    return filtered
end

local function EmptyText()
    if state.search ~= "" then
        return L.Format("Nothing matching \"%s\".", state.search)
    end

    if state.view == "material" then
        return L.Format("No ways to get %s yet. Scan the auction house, or break a few items, and they show up here.",
            MaterialName())
    end

    if state.view == "bag" then
        local count, worth = Session()
        if count > 0 then
            local money = Util.FormatMoney(worth, { noColor = true, short = true })
            return (count == 1 and L.Format("Done. You disenchanted %d item this session, worth about %s.", count, money)
                or L.Format("Done. You disenchanted %d items this session, worth about %s.", count, money))
                .. (state.beatsOnly and L[" Untick \"Only where disenchanting pays more\" to see the rest."] or "")
        end

        if state.beatsOnly then
            return L["Nothing in your bags is worth more disenchanted than sold. Untick \"Only where disenchanting pays more\" to see them all."]
        end
        return L["Nothing in your bags can be disenchanted."]
    end

    if (ns.Prices and ns.Prices:Count() or 0) == 0 then
        return L["Scan the auction house to find items worth buying to disenchant."]
    end

    -- Items were found, and "Only ones I can disenchant" hid all of them.
    -- Said first: the text below names the other tick box, and unticking
    -- that one showed nothing new.
    local found = built.rows and #built.rows or 0
    if state.hideTooHigh and found > 0 then
        if found == 1 then
            return L.Format("None of your characters can disenchant the %d item found yet. Untick \"Only ones I can disenchant\" to see it.", found)
        end
        return L.Format("None of your characters can disenchant the %d items found yet. Untick \"Only ones I can disenchant\" to see them.", found)
    end

    if state.dealsOnly then
        local text = L["Nothing on the auction house is worth buying to disenchant right now."]

        if state.hidden > 0 then
            text = text .. L.Format(" %d more would make a profit, but less than your minimums in Settings (%s profit, %d%% margin).",
                state.hidden,
                Util.FormatMoney((DisenchantMinimums()), { noColor = true, short = true }),
                select(2, DisenchantMinimums()))
        end

        return text .. L[" Untick \"Only deals over my minimums\" to see them all."]
    end

    if state.hideTooHigh then
        return L["Nothing listed that your enchanters can disenchant yet."]
    end

    return L["No weapons or armor from other sellers in your last scan."]
end

-- Beside the Disenchant button when the bags list has items but none is worth
-- more disenchanted than sold, so none was picked.
local NOTHING_PICKED = L["Nothing here is worth more disenchanted than sold. Click one to disenchant it anyway."]

--- No item picked in a bags list that has some: the Disenchant button shows
--- unset, and the line beside it says why.
--- Bought and Broken (2026-11-30): the fourth page, shown once anything
--- was bought to disenchant on this realm. While it is picked the other
--- pages' parts hide and the view in UI/DisenchantLedgerView.lua draws.
--- Returns true when it is the page showing (and has been drawn).
LedgerShown = function()
    local ledger, view = ns.DisenchantLedger, ns.DisenchantLedgerView
    local has = ledger ~= nil and ledger:Has()
    if widgets.ledgerTab then widgets.ledgerTab:SetShown(has) end
    if state.view ~= "ledger" then return false end
    if not has or not view then
        -- Nothing to show (another realm): back to the auction house page.
        state.view = "auction"
        if widgets.view then widgets.view:Select("auction") end
        if widgets.switchTo then widgets.switchTo("auction") end
        return true
    end
    view:Refresh()
    return true
end

local function ShowNothingPicked()
    local detail = widgets.detail
    local button = detail.disenchantButton

    button:SetShown(true)
    button:SetEnabledState(false)
    button.tooltipText = NOTHING_PICKED
    detail.disenchantStatus:SetText(NOTHING_PICKED)
    detail.disenchantStatus:SetShown(true)

    if ns.Disenchanter.anchor == button then ns.Disenchanter:Disarm() end
end

--- The count line and the picked row, for the bags list.
--- "  ·  3 on plain results for now" under Price By: Salvager, counting the
--- priced rows with too few Salvager disenchants; "" otherwise.
local function OnPlainText(rows)
    if not PricedBySalvager() then return "" end
    local onPlain = 0
    for _, row in ipairs(rows) do
        if row.value and not row.bySalvager then onPlain = onPlain + 1 end
    end
    if onPlain == 0 then return "" end
    return "  ·  " .. L.Format("%d on plain results for now", onPlain)
end

local function RefreshBags(rows)
    local beats, bought = 0, 0
    for _, row in ipairs(rows) do
        if row.beatsSale then beats = beats + 1 end
        bought = bought + (row.bought or 0)
    end

    local text = #rows == 1 and L.Format("%d item, %d worth more disenchanted", #rows, beats)
        or L.Format("%d items, %d worth more disenchanted", #rows, beats)
    if bought > 0 then text = text .. L.Format("  ·  %d bought to disenchant", bought) end
    text = text .. OnPlainText(rows)
    local count, worth = Session()
    if count > 0 then
        text = text .. L.Format("  ·  %d disenchanted this session, worth %s", count,
            Util.FormatMoney(worth, { noColor = true, short = true }))
    end
    widgets.countLabel:SetText(text)

    local before = state.selected
    local fresh
    for _, row in ipairs(rows) do
        if SameRow(row, state.selected) then
            fresh = row
            break
        end
    end

    -- When nothing is picked, the best item worth more disenchanted than sold
    -- is picked for you, so the Disenchant button is ready on it. After a
    -- disenchant the item leaves the list and the next one takes its place
    -- under the same button. One that sells for more is never picked for you,
    -- or clicking on down the list broke things worth more sold; a click on
    -- it still picks it.
    -- What was bought to disenchant is picked first, whatever it sells for.
    if not fresh then
        for _, row in ipairs(rows) do
            if row.bought then
                fresh = row
                break
            end
        end
    end
    if not fresh then
        for _, row in ipairs(rows) do
            if row.beatsSale then
                fresh = row
                break
            end
        end
    end

    state.selected = fresh
    UpdateDetail(fresh)

    if not fresh and #rows > 0 then ShowNothingPicked() end

    -- The rows were drawn before this pick, so light the picked one now.
    if fresh and not SameRow(fresh, before) then widgets.list:Refresh() end
end

--- The count line and the picked row, for Find a material.
local function RefreshMaterial(rows)
    local materialID = state.material
    local have = 0
    if materialID and ns.Inventory and ns.Inventory.GetBagCounts then
        local ok, counts = pcall(ns.Inventory.GetBagCounts, ns.Inventory)
        have = ok and type(counts) == "table" and counts[materialID] or 0
    end
    local price = materialID and ns.Prices and ns.Prices:GetValue(materialID)
    local text = L.Format("You have %d", have)
    if price and price > 0 then
        text = text .. L.Format("  ·  Sells for %s", Util.FormatMoney(price, { noColor = true, short = true }))
    end
    widgets.countLabel:SetText(text)

    local fresh
    for _, row in ipairs(rows) do
        if row.kind ~= "section" and SameRow(row, state.selected) then
            fresh = row
            break
        end
    end
    state.selected = fresh
    UpdateDetail(fresh)
end

Refresh = function()
    if not widgets.list then return end
    if LedgerShown() then return end
    ShowPriceBy()

    StopBuilding()
    local spread = spreadNext
    spreadNext = false
    local rows = BuildRows(spread)
    if not rows then return end

    -- A clicked heading's order over the list's own. Find a material keeps
    -- its ways under their headings.
    if widgets.sorter and state.view ~= "material" then rows = widgets.sorter:Sort(rows) end
    widgets.list:SetData(rows)

    widgets.emptyLabel:SetShown(#rows == 0)
    if #rows == 0 then widgets.emptyLabel:SetText(EmptyText()) end

    if state.view == "bag" then return RefreshBags(rows) end
    if state.view == "material" then return RefreshMaterial(rows) end

    local deals, total = 0, 0
    for _, row in ipairs(rows) do
        if row.gain > 0 then
            deals = deals + 1
            total = total + row.gain
        end
    end

    if deals > 0 then
        local money = Util.FormatMoney(total, { noColor = true, short = true })
        widgets.countLabel:SetText(deals == 1 and L.Format("%d deal, about %s if you buy them all", deals, money)
            or L.Format("%d deals, about %s if you buy them all", deals, money))
    else
        widgets.countLabel:SetText(#rows == 1 and L.Format("%d item", #rows) or L.Format("%d items", #rows))
    end
    local onPlain = OnPlainText(rows)
    if onPlain ~= "" then widgets.countLabel:SetText((widgets.countLabel:GetText() or "") .. onPlain) end

    -- Items not read yet wait for the auction house to close, so reading
    -- them cannot upset Ready to sell. Say so, or the list looks short.
    if (state.pending or 0) > 0 then
        local waiting = ns.Scanner and ns.Scanner.isAuctionHouseOpen
            and L["they're checked once the auction house is closed"]
            or L["reading them now"]
        widgets.countLabel:SetText(L.Format("%s  ·  %d more listed items not checked yet, %s",
            widgets.countLabel:GetText() or "", state.pending, waiting))
    end

    local fresh
    if state.selected then
        for _, row in ipairs(rows) do
            if SameRow(row, state.selected) then
                fresh = row
                break
            end
        end
    end

    state.selected = fresh
    UpdateDetail(fresh)
end

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------

--- Headings, tick boxes and hint for the view being shown.
local function ApplyView()
    -- Bought and Broken has parts of its own; the others' hide.
    local ledger = state.view == "ledger"
    for _, part in ipairs(widgets.pageParts or {}) do part:SetShown(not ledger) end
    if ns.DisenchantLedgerView then
        -- Made the first time it is picked.
        if ledger and not widgets.ledgerBuilt and widgets.container then
            widgets.ledgerBuilt = true
            ns.DisenchantLedgerView:Build(widgets.container, widgets.view)
        end
        ns.DisenchantLedgerView:Show(ledger)
    end
    if ledger then
        if widgets.detail and ns.Disenchanter and ns.Disenchanter.anchor == widgets.detail.disenchantButton then
            ns.Disenchanter:Disarm()
        end
        return
    end
    local view = VIEWS[state.view]

    local offset = -8
    for index = 1, MAX_COLUMNS do
        local heading = widgets.headings[index]
        local column = ViewColumns()[index]

        heading:ClearAllPoints()

        if column then
            heading:SetText(Titled(column.label))
            heading:SetPoint("RIGHT", offset, 0)
            heading:SetWidth(column.width)
            heading:SetJustifyH(column.justify or "RIGHT")
            heading:Show()
            offset = offset - column.width - 6
        else
            heading:Hide()
        end
    end

    -- The columns now hold other things, so a clicked heading no longer
    -- means what it did.
    if widgets.sorter then
        widgets.sorter:Reset()
        widgets.sorter:Sync()
    end

    local isBag, isMaterial = state.view == "bag", state.view == "material"
    widgets.dealsOnly:SetShown(state.view == "auction")
    widgets.hideTooHigh:SetShown(state.view == "auction")
    widgets.beatsOnly:SetShown(isBag)
    ShowPriceBy()
    widgets.hint:SetText("")

    -- The material picker, its names as the client gives them.
    if isMaterial then
        local options = {}
        for _, material in ipairs(ns.Disenchant.MATERIALS) do
            options[#options + 1] = { value = material.itemID, text = ns.Disenchant:ItemName(material.itemID) or material.name }
        end
        widgets.material:SetOptions(options)
        widgets.material:SetValue(state.material)
    end
    widgets.material:SetShown(isMaterial)
end

local function Build(container)
    -- Before any row or heading is laid out: they read these widths.
    if Widgets.FitColumns then
        for _, view in pairs(VIEWS) do Widgets.FitColumns(view.columns) end
    end

    local function SwitchTo(name)
        if name == "material" and not state.material and ns.MaterialFinder then
            state.material = ns.MaterialFinder:FirstPick()
        end
        state.view = name
        state.selected = nil
        widgets.view:Select(name)
        ApplyView()
        widgets.list:ScrollToTop()
        Refresh()
    end

    -- The three lists are pages along the top (a player asked, the owner
    -- said yes from a mockup, 2026-10-22), so the one showing is always
    -- named; tick boxes switched them before.
    local view = Widgets.CreateTabStrip(container, {
        { key = "auction",  text = L["Auction House"] },
        { key = "bag",      text = L["My Bags"] },
        { key = "material", text = L["Find a Material"] },
        { key = "ledger",   text = L["Bought and Broken"] },
    }, SwitchTo)
    view:SetPoint("TOPLEFT", 8, -8)
    view:Select(state.view)
    widgets.view = view
    widgets.switchTo = SwitchTo
    for _, button in ipairs(type(view.tabs) == "table" and view.tabs or {}) do
        if type(button) == "table" and button.key == "ledger" and type(button.SetShown) == "function" then
            widgets.ledgerTab = button
        end
    end
    if widgets.ledgerTab then widgets.ledgerTab:SetShown(false) end

    local toolbar = CreateFrame("Frame", nil, container)
    toolbar:SetPoint("TOPLEFT", view, "BOTTOMLEFT", 0, -6)
    toolbar:SetPoint("RIGHT", container, "RIGHT", -8, 0)
    toolbar:SetHeight(24)

    -- Search first, then the tick boxes, as on every tab (2026-10-06).
    local search = Widgets.CreateSearchBox(toolbar, L["Search items"], function(text)
        state.search = text or ""
        Refresh()
    end)
    search:SetPoint("LEFT", 0, 0)
    search:SetWidth(Widgets.SEARCH_WIDTH)

    local material = Widgets.CreateDropdown(toolbar, {}, function(value)
        state.material = value
        state.selected = nil
        widgets.list:ScrollToTop()
        Refresh()
    end, { width = 200 })
    material:SetPoint("LEFT", search, "RIGHT", 12, 0)
    material:Hide()
    widgets.material = material

    local dealsOnly = Widgets.CreateSwitch(toolbar, L["Only Deals Over My Minimums:"], function(checked)
        state.dealsOnly = checked
        Refresh()
    end, state.dealsOnly)
    dealsOnly:SetPoint("LEFT", search, "RIGHT", 12, 0)
    widgets.dealsOnly = dealsOnly

    local hideTooHigh = Widgets.CreateSwitch(toolbar, L["Only Ones I Can Disenchant:"], function(checked)
        state.hideTooHigh = checked
        Refresh()
    end, state.hideTooHigh)
    hideTooHigh:SetPoint("LEFT", dealsOnly, "RIGHT", 12, 0)
    widgets.hideTooHigh = hideTooHigh

    -- In the bags list: off by default, so everything that can be broken is
    -- there to break, best first.
    local beatsOnly = Widgets.CreateSwitch(toolbar, L["Only Where Disenchanting Pays More:"], function(checked)
        state.beatsOnly = checked
        Refresh()
    end, state.beatsOnly)
    beatsOnly:SetPoint("LEFT", search, "RIGHT", 12, 0)
    widgets.beatsOnly = beatsOnly

    -- Price By: Plain or Salvager (the owner said build it from a mockup,
    -- 2026-11-29, after a player at an Arcane Salvager saw a loss where
    -- their Salvager results showed a profit). Shows only with Keep Salvager
    -- Results Apart on; Plain to start with.
    if Widgets.CreatePickDropdown then
        local priceBy = Widgets.CreatePickDropdown(toolbar, {
            { text = L["Plain"], value = "plain" },
            { text = L["Salvager"], value = "salvager" },
        }, function(value) PickPriceBy(value) end)
        priceBy:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)
        priceBy:SetValue(PriceBy())
        widgets.priceBy = priceBy
        -- The detail's switch opens on the list's pick.
        if PriceBy() == "salvager" then state.salvagerView = "salvager" end

        -- Plain words in the glass look, like the other names on the bar.
        local glass = Theme.Glass and Theme.Glass() == true
        local priceByLabel = Theme.CreateLabel(toolbar, "small", glass and "text" or "accent", "RIGHT")
        priceByLabel:SetPoint("RIGHT", priceBy, "LEFT", -6, 0)
        priceByLabel:SetText(L["Price By:"])
        widgets.priceByLabel = priceByLabel

        local function ShowPriceByTip(owner)
            if not GameTooltip then return end
            GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
            GameTooltip:SetText(L["Price By"], Theme.Unpack("accent"))
            GameTooltip:AddLine(L["Plain prices each item by a normal disenchant. Salvager prices it by what your disenchants at an Arcane Salvager gave. An item with too few Salvager disenchants keeps its plain price."],
                1, 1, 1, true)
            GameTooltip:Show()
        end
        local function HideTip() if GameTooltip then GameTooltip:Hide() end end
        local labelHover = CreateFrame("Frame", nil, toolbar)
        labelHover:SetAllPoints(priceByLabel)
        labelHover:EnableMouse(true)
        labelHover:SetScript("OnEnter", ShowPriceByTip)
        labelHover:SetScript("OnLeave", HideTip)
        widgets.priceByHover = labelHover
        local segments = type(priceBy.segments) == "table" and priceBy.segments or {}
        for _, segment in ipairs(segments) do
            if segment.HookScript then
                segment:HookScript("OnEnter", ShowPriceByTip)
                segment:HookScript("OnLeave", HideTip)
            end
        end
    end

    -- Column headings
    local headings = CreateFrame("Frame", nil, container)
    headings:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -8)
    headings:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", -DETAIL_WIDTH - 8, -8)
    headings:SetHeight(16)

    local nameHeading = Theme.CreateLabel(headings, "tiny", "muted")
    nameHeading:SetPoint("LEFT", 8 + ICON_GUTTER, 0)
    nameHeading:SetText(Titled(L["ITEM"]))

    widgets.headings = {}
    for index = 1, MAX_COLUMNS do
        widgets.headings[index] = Theme.CreateLabel(headings, "tiny", "muted", "RIGHT")
    end

    -- Click a heading to sort by it. The headings change with the view, so
    -- each one reads whatever column the view puts there.
    local FIELDS = {
        difference = function(row) return row.value and row.sells and (row.value - row.sells) or nil end,
    }
    local sortLabels, values = { name = nameHeading }, {
        name = function(row) return row.name end,
    }
    for index = 1, MAX_COLUMNS do
        sortLabels[index] = widgets.headings[index]
        values[index] = function(row)
            local column = ViewColumns()[index]
            if not column then return nil end
            local field = FIELDS[column.key]
            if field then return field(row) end
            return row[column.key]
        end
    end
    widgets.sorter = Widgets.SortableHeadings and Widgets.SortableHeadings(sortLabels, values,
        function() Refresh() end)
    if widgets.sorter then widgets.sorter:SetText({ "name" }) end

    -- Right-click the headings to choose the columns of the view showing.
    ns.Columns:Attach(headings, function() return LIST_IDS[state.view] end, widgets.sorter)
    local function ColumnsChanged()
        if not widgets.list then return end
        ApplyView()
        widgets.list:Refresh()
    end
    ns.Columns:OnChange("disenchant", ColumnsChanged)
    ns.Columns:OnChange("disenchantbags", ColumnsChanged)
    ns.Columns:OnChange("disenchantmaterial", ColumnsChanged)

    local divider = Theme.CreateDivider(container, "borderLit")
    divider:SetPoint("TOPLEFT", headings, "BOTTOMLEFT", 0, -2)
    divider:SetPoint("TOPRIGHT", headings, "BOTTOMRIGHT", 0, -2)

    local list = Widgets.CreateScrollList(container, {
        -- The headings move in with the rows when the scrollbar takes its room.
        onScrollbarShown = function(shown)
            headings:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", -DETAIL_WIDTH - 8 - (shown and 10 or 0), -8)
        end,
        rowHeight = ROW_HEIGHT,
        createRow = CreateRow,
        updateRow = UpdateRow,

        onEnter = function(row, entry) ShowRowTooltip(row, entry) end,
        onLeave = function() GameTooltip:Hide() end,

        -- What a click does, on the row's hover (the house kit, 2026-10-29).
        clickHint = function(entry)
            if entry.kind == "section" then return nil end
            local view = VIEWS[state.view]
            return view and view.hint
        end,

        -- The row's menu, the usual one first: a bag item is marked bought,
        -- an auction searched for.
        menu = function(entry)
            if entry.kind ~= "bag" and entry.kind ~= "auction" then return nil end
            state.selected = entry
            UpdateDetail(entry)
            if widgets.list then widgets.list:Refresh() end
            local lines = {}
            if entry.kind == "bag" then
                local buys = ns.DisenchantBuys
                lines[1] = { text = L["Bought to Disenchant"], run = function() ToggleBought(entry) end,
                             checked = buys and entry.itemID and buys:Count(entry.itemID) > 0 or false }
            end
            if entry.kind == "auction" or (ns.Scanner and ns.Scanner.isAuctionHouseOpen) then
                lines[#lines + 1] = { text = L["Search the Auction House"], run = function() SearchAuctionHouse(entry) end }
            end
            return lines
        end,

        isSelected = function(entry)
            return SameRow(entry, state.selected)
        end,

        onClick = function(entry, _, mouseButton)
            if entry.kind == "section" or mouseButton == "RightButton" then return end
            state.selected = entry
            UpdateDetail(entry)
        end,
    })

    list:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -4)
    list:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -DETAIL_WIDTH - 16, 24)
    if ns.GlassLook and ns.GlassLook.Bands then ns.GlassLook.Bands(toolbar, headings, list, divider, true) end
    widgets.list = list

    local emptyLabel = Theme.CreateLabel(container, "small", "dim", "CENTER")
    emptyLabel:SetPoint("CENTER", list, "CENTER", 0, 10)
    emptyLabel:SetWidth(380)
    emptyLabel:SetWordWrap(true)
    widgets.emptyLabel = emptyLabel
    if Widgets.DressEmpty then Widgets.DressEmpty(emptyLabel) end

    local countLabel = Theme.CreateLabel(container, "tiny", "dim")
    countLabel:SetPoint("BOTTOMLEFT", 8, 8)
    widgets.countLabel = countLabel

    local hint = Theme.CreateLabel(container, "tiny", "dim", "RIGHT")
    hint:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -DETAIL_WIDTH - 16, 8)
    widgets.hint = hint

    -- The count line grows a long "not checked yet" note while items load,
    -- and ran under this hint. It stops short of it now and ends in "...".
    countLabel:SetPoint("RIGHT", hint, "LEFT", -12, 0)
    countLabel:SetJustifyH("LEFT")
    countLabel:SetWordWrap(false)

    local detail = BuildDetail(container)
    detail:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -8)
    detail:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -8, 8)
    widgets.detail = detail
    detail.redraw = function() UpdateDetail(state.selected) end

    -- Buy One redraws only the button and its line, and only when shown.
    if ns.DisenchantQuickBuy then
        ns.DisenchantQuickBuy.onChange = function()
            if detail:IsVisible() then UpdateQuickBuy() end
        end
    end

    -- What Bought and Broken hides while it shows.
    widgets.pageParts = { toolbar, headings, divider, list, emptyLabel, countLabel, hint, detail }
    widgets.container = container

    ApplyView()
    UpdateDetail(nil)

    -- Scanned items the client has not cached are left out until it has
    -- them, and are asked for a few dozen a second. Redraw as they arrive,
    -- coalescing a burst into one pass.
    local redrawQueued = false

    ns.RegisterEvent(UI, "GET_ITEM_INFO_RECEIVED", function(_, _, itemID)
        if redrawQueued or not widgets.list:IsVisible() then return end

        -- Only for items this tab asked for, not every item any window loads.
        if itemID and not ns.Disenchant:WasRequested(itemID) then return end

        redrawQueued = true
        C_Timer.After(1, function()
            redrawQueued = false
            -- Not once the player has moved to another tab. Redrawn hidden,
            -- this tab took the Disenchant button from the Profit tab on
            -- screen and aimed it at its own item. It redraws when shown.
            if widgets.list:IsVisible() then Refresh() end
        end)
    end)
    -- Items new to the tab wait while the auction house is open. Read them
    -- as soon as it closes rather than whenever something next redraws.
    ns.RegisterEvent(UI, "AUCTION_HOUSE_CLOSED", function()
        if not widgets.list:IsVisible() then return end
        C_Timer.After(0.5, function()
            if widgets.list:IsVisible() then Refresh() end
        end)
    end)
end

--- The tab was picked (UI:SelectTab): the auction list builds over frames.
local function RefreshPicked()
    spreadNext = true
    local ok, err = pcall(Refresh)
    spreadNext = false
    if not ok then error(err, 0) end
end

UI:RegisterTab({
    key = "disenchanting",
    text = L["Disenchanting"],
    order = 5,
    build = Build,
    refresh = Refresh,
    refreshPicked = RefreshPicked,
})
