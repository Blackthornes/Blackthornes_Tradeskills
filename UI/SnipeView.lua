local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

-- The Snipe view inside the auction house drawer. Logic/Snipe.lua does the
-- work; this file shows the settings strip, the finds and the Start button.
local SnipeView = ns.NewModule("SnipeView")
local Theme = ns.Theme
local Widgets = ns.Widgets
local Util = ns.Util

local ROW_HEIGHT = 36
local ICON_SIZE = 24
local STRIP_HEIGHT = 110
local STRIP_ROW = 26
local HEAD_HEIGHT = 18
local COLUMNS_HEIGHT = 16
-- Labels share one column as wide as the longest (so every box starts at
-- the same x), within these bounds; a longer label wraps.
local LABEL_MOST = 170
local LABEL_GAP = 10
-- Watch: and List: share one width, measured from their longest choice.
local CHOICE_LEAST, CHOICE_MOST = 140, 240
-- Average, Price and Under Average sit in cells laid out from the right, so
-- their headings line up over them and never overlap.
local CELL_WIDTH = 68
local CELL_GAP = 4
-- Room kept for the sort arrow at a cell head's right edge.
local ARROW_ROOM = 10
local RIGHT_PAD = 8
-- Each row's own Buy button sits at the right end, after Deal.
local BUY_WIDTH = 76
local BUY_HEIGHT = 24
local BUY_GAP = 6
-- The red x past Buy puts an item away for good (2026-12-08). The drawer
-- grows by its room on this tab, so names keep theirs.
local IGNORE_WIDTH = 20
local IGNORE_GAP = 5
SnipeView.EXTRA_WIDTH = IGNORE_WIDTH + IGNORE_GAP
local BUY_RIGHT = RIGHT_PAD + IGNORE_WIDTH + IGNORE_GAP
local SORT_ARROW = [[Interface\AddOns\]] .. (ns.ADDON_NAME or "Blackthornes_TS") .. [[\Media\Frame\SortArrow]]

-- Right edge of cell n (1 = Under Average, 2 = Price, 3 = Average), left of
-- the row's Buy button.
local function CellRight(n)
    return -(BUY_RIGHT + BUY_WIDTH + BUY_GAP + (n - 1) * (CELL_WIDTH + CELL_GAP))
end
local NAME_RIGHT = CellRight(3) - CELL_WIDTH - 6

SnipeView.sortKey = "deal"
SnipeView.sortDown = true

local function Config(key, default)
    local value = ns.Config and ns.Config:Get(key)
    if value == nil then return default end
    return value
end

local function Money(copper)
    return Util.FormatMoney(copper or 0, { noColor = true, short = true })
end

local function Colored(copper)
    return Util.FormatMoney(copper or 0, { short = true })
end

local function Snipe() return ns.Snipe end

local function ItemName(itemID)
    local label = Util.GetItemLabel and Util.GetItemLabel(itemID)
    return label or L["that item"]
end

function SnipeView:Changed()
    self.key = nil
    if ns.PostPanel and ns.PostPanel.Refresh then ns.PostPanel:Refresh() end
end

--------------------------------------------------------------------------------
-- Finds, sorted for showing only
--------------------------------------------------------------------------------

local function DealOf(find)
    -- A vendor find is ranked by its profit, the others by how far under.
    if find.kind == "vendor" then return Snipe().Profit(find) end
    return Snipe().Deal(find.price, find.worth) or 0
end

local function Vendoring()
    return Snipe():Watch() == "vendor"
end

local function Listing()
    return Snipe():Watch() == "lists"
end

--- "Most I'll Pay:" without its colon, for a column head.
local function MostHead()
    local text = L["Most I'll Pay:"]
    return (text:gsub("%s*[:\239\188\154]+%s*$", ""))
end

--- The finds as shown. While the mouse is on the list it holds still: the
--- rows keep the order they had (gone ones leave), and new finds wait,
--- counted in self.newCount, until the mouse leaves.
function SnipeView:SortedFinds()
    local rows = self:FreshOrder()
    local held = self.held
    if not held then
        self.newCount = 0
        return rows
    end
    local byItem, kept, waiting = {}, {}, 0
    for _, find in ipairs(rows) do
        byItem[find.itemID] = find
        if not held.seen[find.itemID] then waiting = waiting + 1 end
    end
    for _, itemID in ipairs(held.order) do
        if byItem[itemID] then kept[#kept + 1] = byItem[itemID] end
    end
    self.newCount = waiting
    return kept
end

--- Hold the list as it stands, or let it go (on = false).
function SnipeView:Hold(on)
    if on then
        local held = { order = {}, seen = {} }
        for _, find in ipairs(self:FreshOrder()) do
            held.order[#held.order + 1] = find.itemID
            held.seen[find.itemID] = true
        end
        self.held = held
    else
        self.held = nil
    end
    self.newCount = 0
    self:Changed()
end

--- Looks five times a second, only while the list shows, whether the mouse
--- came onto it or left it.
function SnipeView:WatchMouse()
    if not self.list then return end
    local over = false
    local ok, result = pcall(self.list.IsMouseOver, self.list)
    if ok then over = result and true or false end
    if over and not self.held then
        self:Hold(true)
    elseif not over and self.held then
        self:Hold(false)
    end
end

--- What a find is ranked by under the picked head.
local function RankOf(find, key)
    if key == "price" then return find.price or 0 end
    if key == "average" then return find.worth or 0 end
    if key == "name" then return ItemName(find.itemID) end
    return DealOf(find)
end

--- The finds in the picked order. Snipe asks for its top find before every
--- search and the list asks a few times a draw, so the last order is handed
--- out again while the finds and what they are ranked by are the same. Each
--- is looked at again to tell, since a find's price changes in place. The
--- table is shared: never change it.
function SnipeView:FreshOrder()
    local finds = Snipe():Finds() or {}
    local key, down = self.sortKey, self.sortDown and true or false
    local last = self.lastOrder
    local same = last ~= nil and last.key == key and last.down == down and #last.finds == #finds
    local ranks = same and last.ranks or {}
    for i = 1, #finds do
        local find = finds[i]
        local rank = RankOf(find, key)
        if same and (last.finds[i] ~= find or ranks[find] ~= rank) then
            -- Something moved: start over, ranked anew.
            same, ranks = false, {}
            for j = 1, i - 1 do ranks[finds[j]] = last.ranks[finds[j]] end
        end
        if not same then ranks[find] = rank end
    end
    if same then return last.rows end

    local rows, held = {}, {}
    for i = 1, #finds do rows[i], held[i] = finds[i], finds[i] end
    table.sort(rows, function(a, b)
        local x, y = ranks[a], ranks[b]
        if x == y then return (a.itemID or 0) < (b.itemID or 0) end
        if down then return x > y end
        return x < y
    end)
    self.lastOrder = { key = key, down = down, finds = held, ranks = ranks, rows = rows }
    return rows
end

function SnipeView:SortBy(key)
    if self.sortKey == key then
        self.sortDown = not self.sortDown
    else
        self.sortKey, self.sortDown = key, (key ~= "name")
    end
    self:Changed()
end

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------

local function CreateRow(row)
    row.icon = Theme.CreateItemIcon(row, ICON_SIZE)
    row.icon:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.name = Theme.CreateLabel(row, "small", "text")
    row.name:SetPoint("LEFT", row, "LEFT", 8 + ICON_SIZE + 8, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", NAME_RIGHT, 0)
    row.name:SetWordWrap(true)
    row.edge = Theme.AccentStripe(row, 3)
    row.edge:Hide()
    local function Cell(n, size)
        local cell = Theme.CreateLabel(row, size or "small", "text", "RIGHT")
        cell:SetPoint("RIGHT", row, "RIGHT", CellRight(n), 0)
        cell:SetWidth(CELL_WIDTH)
        cell:SetWordWrap(false)
        return cell
    end
    row.badge = Cell(1, "tiny")
    row.price = Cell(2)
    row.average = Cell(3)
    row.qty = Theme.CreateLabel(row, "tiny", "muted", "RIGHT")
    row.qty:SetPoint("TOPRIGHT", row.price, "BOTTOMRIGHT", 0, -1)

    -- The row's own Buy button. Its words wrap inside it rather than end in
    -- "...", and the button and row grow to hold them.
    row.buy = Widgets.CreateButton(row, L["Buy"], function()
        if row.data then SnipeView:RowBuy(row.data) end
    end, { width = BUY_WIDTH, height = BUY_HEIGHT, primary = true, fontSize = "tiny" })
    row.buy:SetPoint("RIGHT", row, "RIGHT", -BUY_RIGHT, 0)

    row.ignore = Widgets.CreateButton(row, "x", function()
        if row.data and Snipe().Ignore then Snipe():Ignore(row.data) end
    end, { width = IGNORE_WIDTH, height = 18,
           tooltip = L["Hides this from Snipe. Restore it in Settings."] })
    row.ignore:SetPoint("RIGHT", row, "RIGHT", -RIGHT_PAD, 0)
    local label = row.buy.label
    if label then
        label:ClearAllPoints()
        label:SetPoint("CENTER", row.buy, "CENTER", 0, 0)
        if label.SetWidth then label:SetWidth(BUY_WIDTH - 6) end
        if label.SetWordWrap then label:SetWordWrap(true) end
    end
    row.cells = row.cells or {}
    row.cells.buy = label

    -- A thin gold bar under the button: how long a material's price holds.
    local hold = row.buy:CreateTexture(nil, "OVERLAY")
    hold:SetColorTexture(Theme.Unpack("accent"))
    hold:SetHeight(2)
    hold:SetPoint("BOTTOMLEFT", row.buy, "BOTTOMLEFT", 2, 2)
    hold:Hide()
    row.hold = hold

    -- "Last Scan" after the name: a find the last full scan saw, not yet
    -- seen by a live search.
    if Widgets.CreateChip then
        local chip = Widgets.CreateChip(row, L["Last Scan"], function()
            if row.data and SnipeView.ClickFind then SnipeView.ClickFind(row.data, nil, "LeftButton") end
        end, { height = 16 })
        chip.label:SetText(L["Last Scan"])
        chip:SetPoint("RIGHT", row, "RIGHT", NAME_RIGHT, 0)
        chip:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L["From your last scan. Snipe checks it first."], 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        chip:HookScript("OnLeave", function() GameTooltip:Hide() end)
        chip:Hide()
        row.scanChip = chip
    end
end

--- Show the Last Scan chip on a find from the last scan, and give the name
--- the room left of it.
local function DressScanChip(row, find)
    local chip = row.scanChip
    local on = chip and find and find.fromScan and true or false
    if chip then chip:SetShown(on) end
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row, "LEFT", 8 + ICON_SIZE + 8, 0)
    if on then
        row.name:SetPoint("RIGHT", chip, "LEFT", -4, 0)
    else
        row.name:SetPoint("RIGHT", row, "RIGHT", NAME_RIGHT, 0)
    end
end

--- How much of a material's price time is left, 0 to 1, or nil.
function SnipeView.HoldShare()
    local snipe = Snipe()
    local pending = snipe and snipe.pending
    if not (pending and pending.phase == "quoted" and not pending.item and snipe.QuoteLeft) then return nil end
    local left = snipe:QuoteLeft()
    local whole = pending.quoteFor
    if not (left and whole and whole > 0) then return nil end
    return math.max(0, math.min(1, left / whole))
end

--- Size the price-time bar on the row being paid for. Only that one row
--- is touched, a few times a second, never the whole list.
function SnipeView:DressHold(row)
    row = row or self.holdRow
    if not (row and row.hold) then return end
    local pending = Snipe().pending
    local share = pending and row.data == pending.find and SnipeView.HoldShare()
    if not share then
        row.hold:Hide()
        if row == self.holdRow then self.holdRow = nil end
        return
    end
    local width = (row.buy.GetWidth and row.buy:GetWidth() or BUY_WIDTH) - 4
    row.hold:SetWidth(math.max(1, width * share))
    row.hold:Show()
    self.holdRow = row
end

--- Can a click pay for (or ask again about) this buy?
function SnipeView.Payable(pending)
    return pending ~= nil and (pending.phase == "quoted" or pending.phase == "planned" or pending.phase == "expired")
end

--- What a row's own Buy button says, and whether it can be clicked.
--- Buy, Checking... while that row asks, "Buy 20 for 1g 20s" once its price
--- is known, or Confirm past Double Check Over.
function SnipeView.RowBuyState(find)
    local snipe = Snipe()
    local pending = snipe and snipe.pending
    if pending and pending.find == find then
        if snipe.armed == pending then return L["Confirm"], true end
        -- An aged price is being checked again: wait for it.
        if snipe.Repricing and snipe:Repricing() then return L["Checking"], false end
        -- A material's price ran out before the click: one click asks again.
        if pending.phase == "expired" then return L["Check Price Again"], true end
        if pending.phase == "quoted" and not pending.item and pending.fromClick then
            return L.Format("Pay %s", Colored(pending.total)), true
        end
        if pending.phase == "quoted" or pending.phase == "planned" then
            local count = pending.count or (find and find.qty) or 1
            return L.Format("Buy %d for %s", count, Colored(pending.total or pending.expected)), true
        end
        return L["Checking"], false
    end
    if not pending then return L["Buy"], true end
    -- A quiet ready for another row gives way to this one.
    if pending.auto and snipe.armed ~= pending and pending.phase ~= "buying" then return L["Buy"], true end
    return L["Buy"], false
end

--- A click on a row's own Buy button: pay for that row when its price is
--- known, else ask for it now, taking over a quiet ready on another row.
--- It never buys before the price is known; Snipe keeps every other check.
function SnipeView:RowBuy(find)
    local snipe = Snipe()
    if not (snipe and find) then return end
    local pending = snipe.pending
    if pending and pending.find == find then
        if SnipeView.Payable(pending) then snipe:Pay() end
    elseif pending and pending.auto and snipe.armed ~= pending and pending.phase ~= "buying" then
        snipe:CancelBuy()
        snipe:Buy(find)
    elseif not pending then
        snipe:Buy(find)
    end
    self:Changed()
end

--- Sets the row's Buy button words, growing the button (and so the row)
--- when they wrap.
local function DressRowBuy(row, find)
    local button = row.buy
    if not button then return end
    local text, can = SnipeView.RowBuyState(find)
    button:SetText(text)
    button:SetEnabledState(can)
    local label = button.label
    local height = BUY_HEIGHT
    if label and label.GetStringHeight then
        local ok, tall = pcall(label.GetStringHeight, label)
        if ok and type(tall) == "number" and tall + 8 > height then height = math.ceil(tall + 8) end
    end
    button:SetHeight(height)
    if label then label.rowNeed, label.rowNeedText = height, text end
end

--- A find made ready before the click (quoted or planned, not yet asked
--- for by the player).
local function ReadyFor(find)
    local pending = Snipe().pending
    return pending and pending.auto and pending.find == find
        and (pending.phase == "quoted" or pending.phase == "planned") and Snipe().armed ~= pending
end

local function IsPending(find)
    local pending = Snipe().pending
    if not (pending and pending.find == find) then return false end
    -- A quiet ready still shows its price; only its badge changes. One the
    -- player has clicked once (armed) shows Confirm.
    if pending.auto and Snipe().armed ~= pending then return false end
    return true
end

--- "Buy Linen Cloth x20 for 1g 20s": what one click on Buy It does.
local function ReadyText(pending)
    local count = pending.count or (pending.find and pending.find.qty) or 1
    return L.Format("Buy %s x%d for %s", ItemName(pending.itemID), count, Money(pending.total or pending.expected))
end

local function UpdateRow(row, find)
    if not find then return end
    -- Price and deal first, so a find always shows what it costs even when
    -- its name is still loading.
    row.price:SetText(Colored(find.price))
    row.average:SetText(Colored(find.worth))
    local qty = find.qty or 1
    if find.left and find.left > 0 then
        row.qty:SetText(L.Format("%d left", find.left))
    else
        row.qty:SetText(qty > 1 and ("x" .. qty) or "")
    end

    local pending = Snipe().pending
    local busy = IsPending(find)
    row.price:SetShown(not busy)
    row.average:SetShown(not busy)
    row.qty:SetShown(not busy)
    row.badge:ClearAllPoints()
    row.badge:SetPoint("RIGHT", row, "RIGHT", CellRight(1), 0)
    row.badge:SetWidth(busy and (CELL_WIDTH * 3 + CELL_GAP * 2) or CELL_WIDTH)
    if busy then
        if Snipe().armed == pending then
            row.badge:SetText(L["Confirm"])
        elseif pending.phase == "quoted" or pending.phase == "planned" then
            -- Planned waits for the click too; "Asking..." here read as
            -- still working, and the buy was let go unclicked.
            row.badge:SetText(L.Format("Pay %s", Money(pending.total or pending.expected)))
        elseif pending.phase == "expired" then
            row.badge:SetText(L["Check Price Again"])
        else
            row.badge:SetText(L["Asking"])
        end
        row.badge:SetTextColor(Theme.Unpack("accent"))
        row.edge:Show()
    elseif ReadyFor(find) then
        row.badge:SetText(L["Ready"])
        row.badge:SetTextColor(Theme.Unpack("accent"))
        row.edge:Show()
    else
        if find.kind == "vendor" then
            row.badge:SetText(Money(Snipe().Profit(find)))
        else
            row.badge:SetText(L.Format("%d%% under", DealOf(find)))
        end
        row.badge:SetTextColor(Theme.Unpack("profit"))
        row.edge:Hide()
    end

    DressRowBuy(row, find)
    -- My Lists keeps every item: the player put it on a list.
    if row.ignore then row.ignore:SetShown(find.kind ~= "lists") end
    SnipeView:DressHold(row)
    DressScanChip(row, find)

    Theme.SetItemIcon(row.icon, find.itemID)
    local label = ItemName(find.itemID)
    if Theme.SetRowName then Theme.SetRowName(row.name, label) else row.name:SetText(label) end
    local r, g, b
    if Util.GetItemQualityColor then r, g, b = Util.GetItemQualityColor(find.itemID) end
    if not (r and g and b) then r, g, b = Theme.Unpack("text") end
    row.name:SetTextColor(r, g, b)
end

local function ShowTooltip(row, find)
    if find and Widgets.ShowItemTooltip then
        Widgets.ShowItemTooltip(row, "ANCHOR_LEFT", find.itemID)
        if find.kind == "vendor" then
            GameTooltip:AddLine(L.Format("%1$s each, a vendor pays %2$s", Colored(find.price), Colored(find.worth)), 1, 1, 1, true)
            GameTooltip:Show()
        elseif find.kind == "lists" then
            GameTooltip:AddLine(L.Format("%1$s each, you'll pay up to %2$s", Colored(find.price), Colored(find.worth)), 1, 1, 1, true)
            GameTooltip:Show()
        end
    end
end

function SnipeView.ClickFind(...) return SnipeView.ClickRow(...) end

local function ClickRow(find, _, mouseButton)
    if mouseButton == "RightButton" then return end
    local snipe = Snipe()
    if not find then return end
    local pending = snipe.pending
    if pending and pending.find == find then
        if SnipeView.Payable(pending) then snipe:Pay() end
    elseif pending and pending.auto and snipe.armed ~= pending then
        -- A quiet ready for another row gives way to the row clicked.
        snipe:CancelBuy()
        snipe:Buy(find)
    elseif not pending then
        snipe:Buy(find)
    end
end
SnipeView.ClickRow = ClickRow
SnipeView._CreateRow, SnipeView._UpdateRow, SnipeView._CellRight = CreateRow, UpdateRow, CellRight

--------------------------------------------------------------------------------
-- Settings strip
--------------------------------------------------------------------------------

local function Lock(money, locked)
    for _, box in ipairs(money.boxes or {}) do
        if box.editBox then
            box.editBox:EnableMouse(not locked)
            if locked then box.editBox:ClearFocus() end
        end
        box:SetAlpha(locked and 0.5 or 1)
    end
end

--- The Snipe Settings heading: a click opens and shuts the strip under it.
function SnipeView:BuildHead(body, topAnchor)
    local head = CreateFrame("Button", nil, body)
    head:SetHeight(HEAD_HEIGHT)
    head:SetPoint("TOPLEFT", topAnchor, "BOTTOMLEFT", 0, -4)
    head:SetPoint("TOPRIGHT", topAnchor, "BOTTOMRIGHT", 0, -4)
    head.text = Theme.CreateLabel(head, "tiny", "accent")
    -- Open or shut: our own mark, or a typed + and - before the words on a
    -- client that lacks it.
    local mark = ns.HouseKit and ns.HouseKit.FoldMark and ns.HouseKit.FoldMark(head)
    if mark then
        mark:SetPoint("CENTER", head, "LEFT", 11, 0)
        head.mark = mark
    end
    head.text:SetPoint("LEFT", head, "LEFT", mark and 19 or 8, 0)
    head:SetScript("OnClick", function()
        ns.Config:Set("snipeStripOpen", not self:StripOpen())
        self:Place()
        self:Changed()
    end)
    self.head = head
    return head
end

function SnipeView:DrawHead()
    local open, mark = self:StripOpen(), rawget(self.head, "mark")
    if mark then
        mark:SetFolded(not open)
        self.head.text:SetText(L["Snipe Settings"])
    else
        self.head.text:SetText((open and "- " or "+ ") .. L["Snipe Settings"])
    end
end

function SnipeView:BuildStrip(body, topAnchor)
    local head = self:BuildHead(body, topAnchor)

    local strip = CreateFrame("Frame", nil, body)
    strip:SetHeight(STRIP_HEIGHT)
    strip:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    strip:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, 0)
    self.strip = strip

    -- Each row is a label in the shared column and its box beside it; the
    -- boxes are placed by LayStrip once the column's width is known.
    self.rows = {}
    local function Row(y, text)
        local label = Theme.CreateLabel(strip, "small", "text")
        label:SetPoint("TOPLEFT", strip, "TOPLEFT", 8, y)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(true)
        label:SetText(text)
        label.y = y
        self.rows[#self.rows + 1] = label
        return label
    end

    -- Spending Cap
    local capLabel = Row(-4, L["Spending Cap:"])
    local money = ns.PriceEditor.MoneyBoxes(strip, function(copper)
        ns.Config:Set("snipeCap", math.max(0, copper or 0))
        self:Changed()
    end)
    money.label = capLabel
    money:Set(Snipe():Cap())
    self.cap = money

    -- Double Check Over: a buy that costs this much or more takes a second
    -- click ("Confirm").
    local confirmLabel = Row(-30, L["Double Check Over:"])
    local confirm = ns.PriceEditor.MoneyBoxes(strip, function(copper)
        ns.Config:Set("snipeConfirmOver", math.max(0, copper or 0))
        self:Changed()
    end)
    confirm.label = confirmLabel
    confirm:Set(Snipe():ConfirmOver())
    self.confirm = confirm

    -- Snipe Below
    local belowLabel = Row(-56, L["Snipe Below:"])
    local pct = Widgets.CreateNumberBox(strip, {
        width = 40, height = 20, min = 10, max = 95,
        onChange = function(value)
            if type(value) == "number" then
                ns.Config:Set("snipePct", math.max(10, math.min(95, math.floor(value))))
                self:Changed()
            end
        end,
    })
    pct.label = belowLabel
    pct:SetValue(Snipe():Percent(), true)
    self.pct = pct
    -- Tab runs Spending Cap, Double Check Over, then Snipe Below.
    money:TabTo(confirm.gold, nil)
    confirm:TabTo(pct, money.copper)
    pct.tabPrev = confirm.copper
    local sign = Theme.CreateLabel(strip, "small", "muted")
    sign:SetPoint("LEFT", pct, "RIGHT", 4, 0)
    sign:SetText(L["% of worth"])

    -- Watch
    local watchLabel = Row(-82, L["Watch:"])
    self.watchOptions = {
        { value = "priced", text = L["Priced Items"] },
        { value = "disenchant", text = L["To Disenchant"] },
        { value = "vendor", text = L["Below Vendor"] },
        { value = "lists", text = L["My Lists"] },
    }
    local watch = Widgets.CreateDropdown(strip, self.watchOptions, function(value)
        ns.Config:Set("snipeWatch", value)
        if Snipe().BuildPool and not Snipe():IsRunning() then Snipe().pool = nil end
        if Snipe():IsRunning() and Snipe().Restart then Snipe():Restart() end
        self:LayStrip()
        self:Place()
        self:Changed()
    end, { width = CHOICE_LEAST })
    watch.label = watchLabel
    watch:SetValue(Snipe():Watch())
    self.watch = watch

    -- List: shows under Watch: in My Lists only. 0 stands for All Lists.
    local listLabel = Row(-82 - STRIP_ROW, L["List:"])
    local pick = Widgets.CreateDropdown(strip, self:ListOptions(), function(value)
        ns.Config:Set("snipeList", (tonumber(value) or 0) > 0 and tonumber(value) or nil)
        if Snipe():IsRunning() and Snipe():Watch() == "lists" and Snipe().Restart then Snipe():Restart() end
        self:Changed()
    end, { width = CHOICE_LEAST })
    pick.label = listLabel
    self.listPick = pick

    local sound = Widgets.CreateSwitch(strip, L["Snipe Sound:"], function(on)
        ns.Config:Set("snipeSound", on and true or false)
    end, Config("snipeSound", true) ~= false)
    sound:SetPoint("LEFT", watch, "RIGHT", 16, 0)
    self.sound = sound
    self:LayStrip()

    -- Column heads
    local cols = CreateFrame("Frame", nil, body)
    cols:SetHeight(COLUMNS_HEIGHT)
    self.cols = cols
    -- The list sits 14 in from the right for its scroll bar; the heads match.
    local function Head(key, text, cell)
        local button = CreateFrame("Button", nil, cols)
        button:SetHeight(COLUMNS_HEIGHT)
        local justify = cell and "RIGHT" or "LEFT"
        local label = Theme.CreateLabel(button, "tiny", "muted", justify)
        label:SetWordWrap(true)
        local arrow = button:CreateTexture(nil, "OVERLAY")
        arrow:SetTexture(SORT_ARROW)
        arrow:SetSize(8, 8)
        arrow:SetVertexColor(Theme.Unpack("accent"))
        arrow:Hide()
        if cell then
            -- A cell's arrow has its own room at the right edge, so the
            -- words never sit on it, in any language.
            label:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
            label:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -ARROW_ROOM, 0)
            arrow:SetPoint("RIGHT", button, "RIGHT", 0, 0)
        else
            label:SetAllPoints(button)
        end
        button.label, button.arrow, button.key, button.text, button.cell = label, arrow, key, text, cell
        if cell then
            button:SetWidth(CELL_WIDTH)
            button:SetPoint("RIGHT", cols, "RIGHT", CellRight(cell) - 14, 0)
        else
            button:SetPoint("LEFT", cols, "LEFT", 8 + ICON_SIZE + 8, 0)
            button:SetPoint("RIGHT", cols, "RIGHT", NAME_RIGHT - 14, 0)
        end
        button:SetScript("OnClick", function() self:SortBy(key) end)
        return button
    end
    self.heads = {
        Head("name", L["Item"]),
        Head("average", L["Average"], 3),
        Head("price", L["Price"], 2),
        Head("deal", L["Under Average"], 1),
    }
end

--- The List: drop-down's choices: All Lists, then each list by name.
function SnipeView:ListOptions()
    local options = { { value = 0, text = L["All Lists"] } }
    local lists = ns.ShoppingLists
    for _, held in ipairs(lists and lists:Readable() or {}) do
        local id = tonumber(held.list.id)
        if id then options[#options + 1] = { value = id, text = held.list.name } end
    end
    return options
end

local function Measure(text)
    if not (Theme.MeasureText and text) then return nil end
    local ok, width = pcall(Theme.MeasureNow or Theme.MeasureText, "small", text)
    if ok and type(width) == "number" then return width end
end

--- How wide the label column is: the longest label, in the client's words.
function SnipeView.LabelColumn(texts)
    local widest = 0
    for _, text in ipairs(texts) do widest = math.max(widest, Measure(text) or 0) end
    if widest <= 0 then widest = 90 end
    return math.min(LABEL_MOST, math.ceil(widest))
end

--- How wide Watch: and List: are: the longest choice of either, plus room
--- for the arrow.
function SnipeView.ChoiceWidth(options)
    local widest = 0
    for _, option in ipairs(options) do widest = math.max(widest, Measure(option.text) or 0) end
    return math.max(CHOICE_LEAST, math.min(CHOICE_MOST, math.ceil(widest) + 30))
end

--- Lay the strip out: one label column, every box at the same x, List:
--- only in My Lists, and the strip as tall as its rows.
function SnipeView:LayStrip()
    if not self.strip then return end
    local listing = Snipe():Watch() == "lists"
    local texts = {}
    for _, label in ipairs(self.rows) do
        if label ~= self.listPick.label or listing then texts[#texts + 1] = label:GetText() end
    end
    local column = SnipeView.LabelColumn(texts)
    self.labelColumn = column
    local x = 8 + column + LABEL_GAP
    for _, label in ipairs(self.rows) do label:SetWidth(column) end
    for _, box in ipairs({ self.cap, self.confirm, self.pct, self.watch, self.listPick }) do
        -- Centred on its label's first line, as before.
        box:ClearAllPoints()
        box:SetPoint("LEFT", self.strip, "TOPLEFT", x, box.label.y - 6)
    end

    local options = self:ListOptions()
    self.listPick:SetOptions(options)
    local all = {}
    for _, option in ipairs(self.watchOptions) do all[#all + 1] = option end
    if listing then for _, option in ipairs(options) do all[#all + 1] = option end end
    local width = SnipeView.ChoiceWidth(all)
    self.choiceWidth = width
    self.watch:SetWidth(width)
    self.listPick:SetWidth(width)
    self.listPick:SetValue(Snipe():ListChoice() or 0)

    self.listPick:SetShown(listing)
    self.listPick.label:SetShown(listing)
    self.strip:SetHeight(STRIP_HEIGHT + (listing and STRIP_ROW or 0))
    self.listVersion = ns.ShoppingLists and ns.ShoppingLists.version
end

function SnipeView:StripOpen()
    return Config("snipeStripOpen", true) ~= false
end

function SnipeView:Place()
    if not self.head then return end
    local open = self:StripOpen()
    self.strip:SetShown(open and self.shown)
    local anchor = open and self.strip or self.head
    self.cols:ClearAllPoints()
    self.cols:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    self.cols:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
    if self.list then
        self.list:ClearAllPoints()
        self.list:SetPoint("TOPLEFT", self.cols, "BOTTOMLEFT", 0, -2)
        self.list:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -14, self.bottom or 49)
    end
end

--------------------------------------------------------------------------------
-- Built inside the drawer
--------------------------------------------------------------------------------

function SnipeView:Build(body, frame, topAnchor, opts)
    if self.list then return end
    opts = opts or {}
    self.frame, self.bottom = frame, opts.bottom

    self:BuildStrip(body, topAnchor)

    local list = Widgets.CreateScrollList(body, {
        rowHeight = ROW_HEIGHT,
        createRow = CreateRow,
        updateRow = UpdateRow,
        onClick = ClickRow,
        onEnter = ShowTooltip,
        onLeave = function() GameTooltip:Hide() end,
    })
    self.list = list

    local pad = opts.edge or 11
    local footMiddle = pad + (opts.footHeight or 34) / 2

    local width = 110
    if Theme.MeasureText then
        for _, word in ipairs({ L["Start Sniping"], L["Stop"] }) do
            local ok, measured = pcall(Theme.MeasureNow or Theme.MeasureText, "small", word)
            if ok and type(measured) == "number" then width = math.max(width, measured + 20) end
        end
    end
    local go = Widgets.CreateButton(body, L["Start Sniping"], function() SnipeView:Toggle() end,
        { width = width, height = 22, primary = true })
    go:SetPoint("RIGHT", frame, "BOTTOMRIGHT", -(pad + 6), footMiddle)
    self.go = go

    -- Buy It, left of Stop: buys the top find, then pays for it.
    local buy = Widgets.CreateButton(body, L["Buy It"], function() SnipeView:BuyTop() end,
        { width = self:BuyWidth(L["Buy It"]), height = 22, primary = true })
    buy:SetPoint("RIGHT", go, "LEFT", -6, 0)
    self.buy = buy

    local note = Theme.CreateLabel(body, "tiny", "muted")
    note:SetPoint("LEFT", frame, "BOTTOMLEFT", pad + 8, footMiddle)
    note:SetPoint("RIGHT", buy, "LEFT", -8, 0)
    note:SetWordWrap(true)
    self.note = note

    -- How far this pass is: a thin gold bar just under the list.
    local track = body:CreateTexture(nil, "ARTWORK")
    track:SetColorTexture(Theme.Unpack("border"))
    track:SetHeight(2)
    track:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -1)
    track:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", 0, -1)
    track:Hide()
    local fill = body:CreateTexture(nil, "OVERLAY")
    fill:SetColorTexture(Theme.Unpack("accent"))
    fill:SetHeight(2)
    fill:SetPoint("LEFT", track, "LEFT", 0, 0)
    fill:Hide()
    self.passTrack, self.passFill = track, fill

    local empty = Theme.CreateLabel(body, "small", "dim", "CENTER")
    empty:SetPoint("CENTER", list, "CENTER")
    empty:SetWidth(300)
    empty:SetWordWrap(true)
    self.empty = empty

    -- "3 new" on the list's top right while it holds still; a click lets
    -- them in at once.
    if Widgets.CreateChip then
        local chip = Widgets.CreateChip(body, "", function()
            SnipeView:Hold(false)
            SnipeView:Hold(true)
        end, { height = 18 })
        chip:SetPoint("TOPRIGHT", list, "TOPRIGHT", -4, -2)
        chip:SetFrameLevel((list:GetFrameLevel() or 1) + 5)
        chip:Hide()
        self.newChip = chip
    end
    local watcher = CreateFrame("Frame", nil, body)
    local since = 0
    watcher:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.2 then return end
        since = 0
        if SnipeView.shown then
            SnipeView:WatchMouse()
            SnipeView:DressHold()
            SnipeView:DressProgress()
        end
    end)
    self.watcher = watcher

    self.parts = { list = list, go = go, buy = buy, note = note, head = self.head, cols = self.cols }
    self:Place()
    self:SetShown(false)
end

--- A width that fits the Buy button's words.
function SnipeView:BuyWidth(text)
    local width = 80
    if Theme.MeasureText then
        for _, word in ipairs({ L["Buy It"], L["Asking"], L["Checking"], L["Confirm"],
            L["Check Price Again"], text }) do
            local ok, measured = pcall(Theme.MeasureNow or Theme.MeasureText, "small", word)
            if ok and type(measured) == "number" then width = math.max(width, measured + 20) end
        end
    end
    return width
end

--- What the Buy button says, and whether it can be clicked.
function SnipeView:BuyState()
    local snipe = Snipe()
    local pending = snipe and snipe.pending
    if pending then
        if snipe.armed == pending then return L["Confirm"], true end
        if snipe.Repricing and snipe:Repricing() then return L["Checking"], false end
        if pending.phase == "expired" then return L["Check Price Again"], true end
        if pending.phase == "quoted" and not pending.item and pending.fromClick then
            return L.Format("Pay %s", Money(pending.total)), true
        end
        if pending.phase == "quoted" or pending.phase == "planned" then return ReadyText(pending), true end
        if pending.auto then return L["Checking"], false end
        return L["Asking"], false
    end
    return L["Buy It"], #self:SortedFinds() > 0
end

--- Buy It: ask for the top find on the list, or pay for the one asked about.
function SnipeView:BuyTop()
    local snipe = Snipe()
    if not snipe then return end
    -- The same as the Snipe: Buy Top key: pay for what's ready, else ask
    -- for the top row as the list shows it (Snipe.topFn).
    snipe:BuyNext()
    self:Changed()
end

function SnipeView:Toggle()
    local snipe = Snipe()
    if not snipe then return end
    if snipe:IsRunning() then snipe:Stop() else snipe:Start() end
    self:Changed()
end

function SnipeView:SetShown(on)
    self.shown = on and true or false
    if not self.shown then self.held, self.newCount, self.lastOrder = nil, 0, nil end
    if self.watcher then self.watcher:SetShown(self.shown) end
    if self.newChip and not self.shown then self.newChip:Hide() end
    for _, part in pairs(self.parts or {}) do part:SetShown(self.shown) end
    if self.empty and not self.shown then self.empty:Hide() end
    self:DressProgress()
    if self.strip then self.strip:SetShown(self.shown and self:StripOpen()) end
    if self.shown then self.key = nil end
    local snipe = Snipe()
    if snipe then
        -- Snipe readies the top deal while this list shows, by the list's
        -- own order, so Buy It and the key buy the row on top.
        snipe.viewShown = self.shown
        snipe.topFn = self.shown and function() return SnipeView:SortedFinds()[1] end or nil
        if self.shown and snipe.ReadySoon then snipe:ReadySoon() end
    end
end

--------------------------------------------------------------------------------
-- Refresh
--------------------------------------------------------------------------------

function SnipeView:Refresh(force)
    if not (self.list and self.shown) then return end
    local snipe = Snipe()
    local running = snipe:IsRunning()
    local pending = snipe.pending
    local key = table.concat({
        tostring(snipe.version), tostring(running), tostring(snipe:Spent()), tostring(snipe:Cap()),
        tostring(self.sortKey), tostring(self.sortDown), tostring(self:StripOpen()), snipe:Watch(),
        pending and (pending.phase .. tostring(pending.total) .. tostring(pending.auto) .. tostring(pending.count)
            .. tostring(pending.find and pending.find.itemID)) or "-",
        tostring(snipe.armed ~= nil),
        tostring(#(snipe:Finds() or {})), tostring(snipe:ListChoice()),
        tostring(ns.ShoppingLists and ns.ShoppingLists.version), tostring(self.held ~= nil),
    }, "|")
    if not force and key == self.key then return end
    self.key = key
    -- The order may have moved (a sort, the list let go): ready its top.
    if snipe.ReadySoon then snipe:ReadySoon() end

    self:DrawHead()
    if ns.ShoppingLists and self.listVersion ~= ns.ShoppingLists.version then
        self:LayStrip()
        self:Place()
    end
    local tall = false
    for _, head in ipairs(self.heads) do
        local active = head.key == self.sortKey
        local text = head.text
        -- Below Vendor: the worth is what a vendor pays, the deal its profit.
        if Vendoring() then
            if head.key == "average" then text = L["Vendor"]
            elseif head.key == "deal" then text = L["Profit"] end
        elseif Listing() then
            if head.key == "average" then text = MostHead()
            elseif head.key == "deal" then text = L["Deal"] end
        end
        head.label:SetText(text)
        if head.cell and (SnipeView.HeadWidth(text) or 0) > CELL_WIDTH - ARROW_ROOM then tall = true end
        head.label:SetTextColor(Theme.Unpack(active and "text" or "heading"))
        head.arrow:SetShown(active)
        if active then
            -- The house arrow points down for biggest first, flipped otherwise.
            if self.sortDown then head.arrow:SetTexCoord(0, 0.5625, 0, 1)
            else head.arrow:SetTexCoord(0, 0.5625, 1, 0) end
            if not head.cell then
                -- After the name head's words, measured in the client's font.
                head.arrow:ClearAllPoints()
                local width = SnipeView.HeadWidth(text) or 0
                head.arrow:SetPoint("LEFT", head.label, "LEFT", math.ceil(width) + 3, 0)
            end
        end
    end
    -- A head too wide for its cell wraps onto a second line.
    local height = tall and COLUMNS_HEIGHT * 2 - 4 or COLUMNS_HEIGHT
    self.cols:SetHeight(height)
    for _, head in ipairs(self.heads) do head:SetHeight(height) end
    Lock(self.cap, running)
    -- Snipe Below has no say in Below Vendor, so it greys out there.
    local fixed = running or Vendoring()
    self.pct.editBox:EnableMouse(not fixed)
    if fixed then self.pct.editBox:ClearFocus() end
    self.pct:SetAlpha(fixed and 0.5 or 1)

    local rows = self:SortedFinds()
    self.list:SetData(rows)
    if self.newChip then
        local waiting = self.newCount or 0
        if waiting > 0 then
            local text = L.Format("%d new", waiting)
            self.newChip.label:SetText(text)
            self.newChip:SetText(text)
            self.newChip:Show()
        else
            self.newChip:Hide()
        end
    end
    if #rows == 0 then
        self.empty:SetText(running and L["Looking for deals"] or self:EmptyText())
        self.empty:Show()
    else
        self.empty:Hide()
    end

    self.noteText = nil
    self:DressProgress()
    self.go:SetText(running and L["Stop"] or L["Start Sniping"])
    self.go:SetEnabledState(true)
    local label, can = self:BuyState()
    self.buy:SetText(label)
    self.buy:SetWidth(self:BuyWidth(label))
    self.buy:SetEnabledState(can)
end

--- How wide a column head's words are, in the tiny size.
function SnipeView.HeadWidth(text)
    if not (Theme.MeasureText and text) then return nil end
    local ok, width = pcall(Theme.MeasureNow or Theme.MeasureText, "tiny", text)
    if ok and type(width) == "number" then return width end
end

--- What an empty list says while stopped.
function SnipeView:EmptyText()
    if not Listing() then
        -- To Disenchant with nobody to disenchant, or no gear in the scan.
        local why = Snipe():Watch() == "disenchant" and Snipe().emptyWhy
        return why or L["Nothing to snipe yet. Scan the auction house first."]
    end
    local items, order = Snipe().ListItems(Snipe():ListChoice())
    if #order == 0 then return L["Put items on a list first."] end
    for _, id in ipairs(order) do
        if Snipe().Need(items[id].want, id) > 0 then return "" end
    end
    return L["Got all you need"]
end

--- "Checked 420 of 1240. A full pass takes about 3m.", or nil before it
--- can be told.
function SnipeView.ProgressText()
    local snipe = Snipe()
    if not (snipe and snipe.Progress) then return nil end
    local checked, total, seconds = snipe:Progress()
    if not (checked and total and total > 0 and seconds) then return nil end
    local age = Util.FormatAge and Util.FormatAge(math.max(60, seconds)) or tostring(math.floor(seconds))
    return L.Format("Checked %d of %d. A full pass takes about %s.", checked, total, age)
end

--- The footer note and the pass bar. Run a few times a second while the
--- tab shows: only the note's words and the bar's width change, never the
--- list.
function SnipeView:DressProgress()
    if not self.note then return end
    local snipe = Snipe()
    local line = self.shown and SnipeView.ProgressText() or nil
    local text = self:Summary()
    if line then text = text .. "\n" .. line end
    if text ~= self.noteText then
        self.noteText = text
        self.note:SetText(text)
    end
    local checked, total = nil, nil
    if self.shown and snipe and snipe.Progress then checked, total = snipe:Progress() end
    local on = checked and total and total > 0
    self.passTrack:SetShown(on and true or false)
    self.passFill:SetShown(on and checked > 0 or false)
    if on and checked > 0 then
        local ok, width = pcall(self.passTrack.GetWidth, self.passTrack)
        width = (ok and type(width) == "number" and width > 0) and width or 300
        self.passFill:SetWidth(math.max(1, width * checked / total))
    end
end

function SnipeView:Summary()
    local snipe = Snipe()
    if not snipe then return "" end
    if snipe:Cap() <= 0 and not snipe:IsRunning() then return L["Set a Spending Cap first."] end
    return L.Format("Spent: %1$s of %2$s", Money(snipe:Spent()), Money(snipe:Cap()))
end

-- The drawer's one-line summary and title.
function SnipeView:SummaryLine()
    local snipe = Snipe()
    if not snipe then return "" end
    local count = #(snipe:Finds() or {})
    return L.Format("%d finds", count)
end

function SnipeView:Title()
    return L["Snipe"]
end
