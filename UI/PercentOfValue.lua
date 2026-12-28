-- Blackthornes Tradeskills -- UI/PercentOfValue.lua
-- "Show Percent of Value:" on Blizzard's own auction house (the owner said
-- build it on 2026-12-09, from the mockup ts-ah-percent-of-value). Each
-- price in Blizzard's lists gets a small number beside it: that price as a
-- percent of the item's Auction Value, the same value the item tooltip
-- shows (ItemTooltip:AuctionValue). Green under 90%, white from 90% to
-- 110%, red over 110%. Hovering it shows "Auction Value:" and the coins.
-- An item with no value gets no number.
--
-- Where: the Browse Auctions results, and once an item is picked, every
-- price in the commodity buy list and every listing in the item buy list.
--
-- Off until ticked, saved account wide as `percentOfValue` (never rename).
--
-- How: Blizzard's lists are scroll boxes that reuse a few row frames. A hook
-- after each list's Update (and after RefreshScrollFrame) asks for one look
-- on the next frame, so a burst of updates is one pass. The pass walks only
-- the rows on screen. Each row's data (rowData) and price cell are read by
-- name inside a pcall; nothing is written into Blizzard's tables. The number
-- is the addon's own small frame, parented to the row, kept in a weak table
-- here. It takes the mouse for its hover only, never clicks, so a click on
-- it still picks the row.

local _, ns = ...

local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local PercentOfValue = ns.NewModule("PercentOfValue")

-- Under LOW is a good price (green), over HIGH a dear one (red).
PercentOfValue.LOW = 90
PercentOfValue.HIGH = 110

-- Blizzard's lists, under AuctionHouseFrame, and what each row holds.
PercentOfValue.LISTS = {
    { path = "BrowseResultsFrame.ItemList", kind = "browse" },
    { path = "CommoditiesBuyFrame.ItemList", kind = "commodity" },
    { path = "ItemBuyFrame.ItemList", kind = "item" },
}

-- Lists already hooked, and the number frame on each row. Kept here rather
-- than marked on Blizzard's frames.
local hooked = setmetatable({}, { __mode = "k" })
local labels = setmetatable({}, { __mode = "k" })

local function Field(t, key)
    if type(t) ~= "table" then return nil end
    local ok, value = pcall(function() return t[key] end)
    if ok then return value end
end

local function Call(t, method, ...)
    local fn = Field(t, method)
    if type(fn) ~= "function" then return false end
    local ok, a, b = pcall(fn, t, ...)
    return ok, a, b
end

local function Descend(t, path)
    local current = t
    for segment in path:gmatch("[^%.]+") do
        current = Field(current, segment)
        if current == nil then return nil end
    end
    return current
end

-- A plain number, or nil: in a dungeon the game can hand back values that
-- raise when touched.
local function Number(value)
    local ok, n = pcall(function()
        if type(value) == "number" and value > 0 then return value + 0 end
    end)
    if ok then return n end
end

function PercentOfValue:IsOn()
    return ns.Config ~= nil and ns.Config:Get("percentOfValue") == true
end

--------------------------------------------------------------------------------
-- The number
--------------------------------------------------------------------------------

--- `price` as a whole percent of `value`, or nil when either is missing.
function PercentOfValue.Percent(price, value)
    price, value = Number(price), Number(value)
    if not price or not value then return nil end
    return math.floor(price * 100 / value + 0.5)
end

--- The colour for a percent: ns.COLORS key, or nil for white.
function PercentOfValue.ColorKey(percent)
    if percent < PercentOfValue.LOW then return "profit" end
    if percent > PercentOfValue.HIGH then return "loss" end
    return nil
end

--- The text for a percent, coloured.
function PercentOfValue.Text(percent)
    local key = PercentOfValue.ColorKey(percent)
    local text = percent .. "%"
    local color = key and ns.COLORS and ns.COLORS[key]
    if color then return "|c" .. color .. text .. "|r" end
    return text
end

--- The item's Auction Value, as the tooltip has it.
function PercentOfValue:ValueOf(itemID, link)
    local tooltip = ns.ItemTooltip
    if not itemID or not tooltip or type(tooltip.AuctionValue) ~= "function" then return nil end
    -- Grey items are worth what a vendor pays, and the tooltip shows no
    -- Auction Value for them either.
    local poorOk, poor = pcall(function()
        local _, _, quality = C_Item.GetItemInfo(itemID)
        return quality == 0
    end)
    if poorOk and poor then return nil end
    local ok, value = pcall(tooltip.AuctionValue, tooltip, itemID, link)
    if ok then return Number(value) end
end

-- A browse row stands for one random suffix ("of the Monkey") but carries
-- no link, only its key: the suffix goes in a link's old field, as
-- ItemTooltip:LinkForTooltip builds it, so the row is judged by that
-- suffix's own price. Nil for a key with none.
local function KeyLink(key)
    local suffix = type(key) == "table" and tonumber(key.itemSuffix) or 0
    if suffix == 0 or not key.itemID then return nil end
    return ("item:%d:0:0:0:0:0:%d"):format(key.itemID, suffix)
end

--- The unit price, item ID and link a row of `kind` shows.
function PercentOfValue.PriceOf(kind, data)
    if type(data) ~= "table" then return nil end
    local ok, price, itemID, link = pcall(function()
        if kind == "commodity" then
            return data.unitPrice, data.itemID
        end
        local key = data.itemKey
        local id = type(key) == "table" and key.itemID or data.itemID
        -- Battle pets have no item value.
        if type(key) == "table" and type(key.battlePetSpeciesID) == "number" and key.battlePetSpeciesID > 0 then
            return nil
        end
        if kind == "browse" then
            return data.minPrice, id, KeyLink(key)
        end
        -- One listing: its buyout, per item when it holds a stack. A count
        -- beside gear is no stack.
        local buyout = data.buyoutAmount
        if type(buyout) ~= "number" or buyout <= 0 then return nil end
        local quantity = type(data.quantity) == "number" and data.quantity > 1 and data.quantity or 1
        return ns.Util.UnitPriceFromStack(id, buyout, quantity), id, data.itemLink or KeyLink(key)
    end)
    if not ok then return nil end
    return Number(price), Number(itemID), type(link) == "string" and link or nil
end

--------------------------------------------------------------------------------
-- Blizzard's rows
--------------------------------------------------------------------------------

--- The data a row shows, by the first way this client offers.
function PercentOfValue.RowData(list, row)
    local data = Field(row, "rowData")
    if type(data) == "table" then return data end

    local ok, got = Call(row, "GetRowData")
    if ok and type(got) == "table" then return got end

    ok, got = Call(row, "GetElementData")
    if ok and type(got) == "table" then return got end
    if ok and type(got) == "number" then
        local getEntry = Field(list, "getEntry")
        if type(getEntry) == "function" then
            local fine, entry = pcall(getEntry, got)
            if fine and type(entry) == "table" then return entry end
        end
    end
end

--- The row's price cell (the one holding a MoneyDisplay) and that display.
function PercentOfValue.PriceCell(row)
    local cells = Field(row, "cells")
    if type(cells) ~= "table" then return nil end
    for i = 1, 8 do
        local cell = Field(cells, i)
        if cell == nil then break end
        local money = Field(cell, "MoneyDisplay")
        if type(money) == "table" then return cell, money end
    end
end

--- The rows a list shows now.
function PercentOfValue.ShownRows(list)
    local rows = {}
    local scroll = Field(list, "ScrollBox")
    local ok, frames = Call(scroll, "GetFrames")
    if ok and type(frames) == "table" then
        for _, frame in ipairs(frames) do rows[#rows + 1] = frame end
        return rows
    end
    local each = Field(scroll, "ForEachFrame")
    if type(each) == "function" then
        pcall(each, scroll, function(frame) rows[#rows + 1] = frame end)
    end
    return rows
end

local function Shown(frame)
    local ok, shown = Call(frame, "IsVisible")
    return ok and shown == true
end

--------------------------------------------------------------------------------
-- The number's frame
--------------------------------------------------------------------------------

local function ShowValueTip(owner)
    local value = owner.value
    if not value or not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddDoubleLine(L["Auction Value:"], ns.Util.FormatMoney(value), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:Show()
end

function PercentOfValue:LabelFor(row)
    local label = labels[row]
    if label then return label end

    local ok, frame = pcall(CreateFrame, "Frame", nil, row)
    if not ok or type(frame) ~= "table" then return nil end
    frame:SetSize(40, 14)
    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.text:SetPoint("LEFT", frame, "LEFT", 0, 0)
    frame.text:SetJustifyH("LEFT")
    -- The hover is its own; a click still goes to Blizzard's row.
    pcall(frame.EnableMouse, frame, true)
    pcall(frame.SetMouseClickEnabled, frame, false)
    frame:SetScript("OnEnter", ShowValueTip)
    frame:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    labels[row] = frame
    return frame
end

local function Edge(region, method)
    local ok, at = Call(region, method)
    if ok then return Number(at) end
end

-- The parts of Blizzard's MoneyDisplay, one per coin.
local COIN_PARTS = { "GoldDisplay", "SilverDisplay", "CopperDisplay" }

--- The first and last coin shown, each as { part, edge }. The MoneyDisplay
--- frame itself spans the whole cell, so its own left edge is the cell's.
local function CoinEnds(money)
    local first, last
    for _, name in ipairs(COIN_PARTS) do
        local part = Field(money, name)
        if type(part) == "table" and Shown(part) then
            local left, right = Edge(part, "GetLeft"), Edge(part, "GetRight")
            if left and (not first or left < first[2]) then first = { part, left } end
            if right and (not last or right > last[2]) then last = { part, right } end
        end
    end
    return first, last
end

--- Where the price column really ends. In the buy window the price cell is
--- wider than its column and reaches under the next one, so the number
--- placed by the cell's own edge sat over the next column (the owner's
--- screenshot, 2026-12-11). The next cell's left and the row's right both
--- cut it short.
local function ColumnRight(cell, row)
    local right = Edge(cell, "GetRight")
    if not right then return nil end
    local left = Edge(cell, "GetLeft")
    local cells = Field(row, "cells")
    if type(cells) == "table" then
        for i = 1, 8 do
            local other = Field(cells, i)
            if other == nil then break end
            if other ~= cell and Shown(other) then
                local at = Edge(other, "GetLeft")
                if at and at < right and (not left or at > left) then right = at end
            end
        end
    end
    local rowRight = Edge(row, "GetRight")
    if rowRight and rowRight < right then right = rowRight end
    return right
end

--- At the price column's left edge, lined up down the list, with the
--- coins kept where they are (the owner, 2026-12-19). When the coins leave
--- no room there, to the right of the coins if the column has room, else at
--- the cell's start. Never left of the MoneyDisplay frame, which starts at
--- the cell's edge: the number went out of sight there and only the "%"
--- showed (the owner's screenshot, 2026-12-09).
function PercentOfValue.Place(label, cell, money, row)
    local width = 4 + ((select(2, Call(label.text, "GetStringWidth"))) or 30)
    pcall(label.SetWidth, label, width)
    pcall(label.ClearAllPoints, label)
    local first, last = CoinEnds(money)
    if not last then
        local right = Edge(money, "GetRight")
        if right then last = { money, right } end
    end
    local cellLeft, cellRight = Edge(cell, "GetLeft"), ColumnRight(cell, row)
    if first and cellLeft and first[2] - cellLeft >= width + 8 then
        pcall(label.SetPoint, label, "LEFT", cell, "LEFT", 4, 0)
        return "left"
    end
    if last and cellRight and cellRight - last[2] >= width + 2 then
        pcall(label.SetPoint, label, "LEFT", last[1], "RIGHT", 2, 0)
        return "right"
    end
    pcall(label.SetPoint, label, "LEFT", cell, "LEFT", 4, 0)
    return "start"
end

--------------------------------------------------------------------------------
-- A pass over what shows
--------------------------------------------------------------------------------

--- Put the number on every row shown, or take them off when switched off.
function PercentOfValue:Refresh()
    self.pending = false
    local house = Field(_G, "AuctionHouseFrame")
    local on = self:IsOn()
    local rowsSeen, numbers = 0, 0
    local values = {}

    for _, spec in ipairs(self.LISTS) do
        local list = Descend(house, spec.path)
        local listShown = on and list and Shown(list)
        for _, row in ipairs(list and self.ShownRows(list) or {}) do
            local label = labels[row]
            local price, itemID, link, value
            if listShown and Shown(row) then
                rowsSeen = rowsSeen + 1
                price, itemID, link = self.PriceOf(spec.kind, self.RowData(list, row))
                if itemID then
                    local key = link or itemID
                    if values[key] == nil then values[key] = self:ValueOf(itemID, link) or false end
                    value = values[key] or nil
                end
            end
            local percent = self.Percent(price, value)
            local cell, money
            if percent then cell, money = self.PriceCell(row) end
            if percent and cell then
                label = label or self:LabelFor(row)
                if label then
                    label.value = value
                    label.text:SetText(self.Text(percent))
                    self.Place(label, cell, money, row)
                    label:Show()
                    numbers = numbers + 1
                end
            elseif label then
                label.value = nil
                label:Hide()
            end
        end
    end

    self.lastResult = ("%d rows, %d numbers"):format(rowsSeen, numbers)
end

--- One pass on the next frame, however many updates ask before then.
function PercentOfValue:RefreshSoon()
    if self.pending then return end
    self.pending = true
    C_Timer.After(0, function() PercentOfValue:Refresh() end)
end

--- Hook each of Blizzard's lists once. Its auction UI loads on demand, so
--- this runs each time the auction house opens.
function PercentOfValue:Hook()
    local house = Field(_G, "AuctionHouseFrame")
    if type(house) ~= "table" or type(hooksecurefunc) ~= "function" then return false end
    local any = false
    for _, spec in ipairs(self.LISTS) do
        local list = Descend(house, spec.path)
        if type(list) == "table" and not hooked[list] then
            hooked[list] = true
            any = true
            local function Soon()
                if PercentOfValue:IsOn() or next(labels) then PercentOfValue:RefreshSoon() end
            end
            if type(Field(list, "RefreshScrollFrame")) == "function" then
                pcall(hooksecurefunc, list, "RefreshScrollFrame", Soon)
            end
            local scroll = Field(list, "ScrollBox")
            if type(Field(scroll, "Update")) == "function" then
                pcall(hooksecurefunc, scroll, "Update", Soon)
            end
            if type(Field(list, "HookScript")) == "function" then
                pcall(list.HookScript, list, "OnShow", Soon)
            end
        end
    end
    return any
end

--- The switch was flipped: show or take off the numbers now.
function PercentOfValue:SetOn(on)
    if ns.Config then ns.Config:Set("percentOfValue", on == true) end
    self:Hook()
    self:RefreshSoon()
end

--- The probe's line.
function PercentOfValue:ProbeText()
    if not Field(_G, "AuctionHouseFrame") then return "open the auction house and run this again" end
    local found = {}
    for _, spec in ipairs(self.LISTS) do
        local list = Descend(Field(_G, "AuctionHouseFrame"), spec.path)
        local row = list and self.ShownRows(list)[1]
        found[#found + 1] = ("%s %s"):format(spec.kind,
            not list and "no list" or not row and "no rows"
            or (self.RowData(list, row) and "data" or "no data") .. (self.PriceCell(row) and "+cell" or ""))
    end
    local text = table.concat(found, ", ")
    if self.lastResult then text = text .. ", last: " .. self.lastResult end
    return text
end

function PercentOfValue:OnEnable()
    ns.RegisterEvent(self, "AUCTION_HOUSE_SHOW", function()
        PercentOfValue:Hook()
        -- The auction UI may not exist yet on the first open of a session.
        C_Timer.After(0.5, function() PercentOfValue:Hook() end)
    end)
end
