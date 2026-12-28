-- Blackthornes Tradeskills: its own pages in the one Settings window
-- (UI/OneSettings.lua, step 3 of the build the owner said yes to,
-- 2026-12-04). Words from the Tradeskills word table. Every row writes the
-- saved key the old Settings tab writes; no key was renamed, and two rows
-- that became one choice write only the key that changes.
-- Tab_Settings.lua joins with `pages = UI.ONE_PAGES`.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Theme = ns.Theme
local Widgets = ns.Widgets
local Util = ns.Util
local UI = ns.UI

UI.ONE_PAGES = {
    { key = "pricing", text = L["Pricing"] },
    { key = "queue", text = L["Queue"] },
    { key = "mail", text = L["Mail & Vendors"] },
    { key = "auction", text = L["Auction House"] },
    { key = "chat", text = L["Chat"] },
    { key = "data", text = L["Data"] },
    { key = "panels", text = L["Panels"] },
}

local OnePage = {}
UI.OnePage = OnePage

local LIST_ROW = 26

local function Get(key) return ns.Config:Get(key) end
local function Put(key, value) ns.Config:Set(key, value) end
local function Redraw() if UI.RefreshActiveTab then UI:RefreshActiveTab() end end
local function PostRefresh() if ns.PostPanel and ns.PostPanel.Refresh then ns.PostPanel:Refresh() end end
local function MailRefresh() if ns.QueueMailPanel then ns.QueueMailPanel:Refresh() end end

--- On unless turned off, or off unless turned on.
local function OnKey(key) return function() return Get(key) ~= false end end
local function OffKey(key) return function() return Get(key) == true end end
--- Write the key, then run the rest.
local function Writes(key, ...)
    local after = { ... }
    return function(on)
        Put(key, on)
        for _, fn in ipairs(after) do fn(on) end
    end
end

local function Wide(text)
    local measure = ns.OneSettings and ns.OneSettings.Measure
    local ok, width = pcall(measure, "small", text)
    return math.ceil(ok and tonumber(width) or 60)
end

local function Size(frame, fallback)
    local ok, width = pcall(frame.GetWidth, frame)
    return ok and tonumber(width) or fallback
end

local function Typing(box)
    local edit = box and box.editBox
    return edit and edit.HasFocus and edit:HasFocus()
end

local function Grey(row, control, off)
    row:SetAlpha(off and 0.4 or 1)
    if control.EnableMouse then control:EnableMouse(not off) end
end

--- A number row: the box, with a unit after it and maybe a switch after
--- that. opts = { width, min, max, decimals, allowEmpty, placeholder, unit,
--- switch = { get, set } }. Returns row, box, switch.
local function Number(kit, label, hover, opts, get, set)
    local row = kit:Row(label, hover)
    local holder = CreateFrame("Frame", nil, row)
    holder:SetHeight(22)
    local box = Widgets.CreateNumberBox(holder, {
        width = opts.width or 70, min = opts.min, max = opts.max, decimals = opts.decimals,
        allowEmpty = opts.allowEmpty, placeholder = opts.placeholder,
        placeholderColor = opts.placeholderColor,
        onChange = function(value) set(value) end,
    })
    box:SetPoint("LEFT", holder, "LEFT", 0, 0)
    local width = opts.width or 70
    local unit
    if opts.unit then
        unit = Theme.CreateLabel(holder, "small", "muted")
        unit:SetPoint("LEFT", box, "RIGHT", 6, 0)
        unit:SetText(opts.unit)
        width = width + 6 + (opts.unitWidth or Wide(opts.unit))
    end
    local switch
    if opts.switch then
        switch = Widgets.CreateSwitch(holder, nil, function(checked) opts.switch.set(checked and true or false) end, false)
        switch:SetPoint("LEFT", holder, "LEFT", width + 12, 0)
        width = width + 12 + Size(switch, 40)
    end
    holder:SetWidth(width)
    kit:Place(row, holder)
    kit:OnSync(function()
        if not Typing(box) then box:SetValue(get(), true) end
        if switch then switch:SetChecked(opts.switch.get() and true or false) end
    end)
    row.unit = unit
    return row, box, switch
end

--- A row of toggle chips at the right end. chips = { { text, color } };
--- get(index) -> on; set(index, on).
local function Chips(kit, label, hover, chips, get, set)
    local row = kit:Row(label, hover)
    local holder = CreateFrame("Frame", nil, row)
    holder:SetHeight(22)
    local made = {}
    for index, spec in ipairs(chips) do
        made[index] = Widgets.CreateToggleChip(holder, spec.text, function(checked)
            set(index, checked and true or false)
        end, false, spec.color)
    end
    local width = Widgets.PlaceChips(holder, made, 0, 0, 6)
    holder:SetWidth(tonumber(width) or (#made * 70))
    kit:Place(row, holder)
    kit:OnSync(function()
        for index, chip in ipairs(made) do chip:SetChecked(get(index) and true or false) end
    end)
    return row, made
end

--- Two buttons at a row's right end.
local function TwoButtons(kit, label, hover, first, second)
    local row = kit:Row(label, hover)
    local holder = CreateFrame("Frame", nil, row)
    holder:SetHeight(20)
    local a = Widgets.CreateButton(holder, first[1], first[2], { width = math.max(70, Wide(first[1]) + 24), height = 20 })
    local b = Widgets.CreateButton(holder, second[1], second[2], { width = math.max(70, Wide(second[1]) + 24), height = 20 })
    a:SetPoint("LEFT", holder, "LEFT", 0, 0)
    b:SetPoint("LEFT", a, "RIGHT", 6, 0)
    holder:SetWidth(Size(a, 70) + 6 + Size(b, 70))
    kit:Place(row, holder)
    return row, a, b
end

--- The scroll follows a page that grew or shrank while it shows, and
--- stays where it was. The window belongs to the copy of OneSettings.lua
--- that draws it, often another addon's (Butler loads first), so ask that
--- copy, never this one's own Window.
local function FitScroll(kit)
    local OneSettings = ns.OneSettings
    if not OneSettings then return end
    local drawer = OneSettings.Drawer and OneSettings.Drawer()
    local api = drawer and drawer.api or OneSettings
    local Window = type(api) == "table" and rawget(api, "Window")
    local scroll = Window and Window.scroll
    if not (scroll and Window.shown and Window.shown.kit == kit) then return end
    local offset = scroll.offset
    pcall(scroll.SetHeight, scroll, kit.y)
    if offset then pcall(scroll.To, scroll, offset) end
end

--- A list drawn at the foot of a page, grown to what it holds each time
--- the page shows. make(row) adds the row's controls; fill(row, entry)
--- shows one entry. It must be the last thing on its page.
local function Block(kit, make, fill, tip)
    local block = { rows = {}, top = kit.y }
    local holder = CreateFrame("Frame", nil, kit.content)
    holder:SetPoint("TOPLEFT", kit.content, "TOPLEFT", 0, -kit.y)
    holder:SetSize(kit.width, 1)
    local empty = Theme.CreateLabel(holder, "small", "dim")
    empty:SetPoint("TOPLEFT", holder, "TOPLEFT", 14, -6)
    empty:SetPoint("RIGHT", holder, "RIGHT", -14, 0)
    empty:SetJustifyH("LEFT")
    empty:SetWordWrap(true)

    local function Paint(row, lit)
        row.band:SetColorTexture(Theme.Unpack(lit and "glassHover" or (row.index % 2 == 1 and "glass" or "glassAlt")))
        row.edge:SetShown(lit)
    end

    function block:Show(list, emptyText)
        for index, entry in ipairs(list) do
            local row = self.rows[index]
            if not row then
                row = CreateFrame("Frame", nil, holder)
                row.index = index
                row:SetSize(kit.width, LIST_ROW)
                row:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(index - 1) * LIST_ROW)
                row.band = row:CreateTexture(nil, "BACKGROUND")
                row.band:SetAllPoints(row)
                local line = row:CreateTexture(nil, "BORDER")
                line:SetPoint("BOTTOMLEFT", 0, 0)
                line:SetPoint("BOTTOMRIGHT", 0, 0)
                line:SetHeight(1)
                line:SetColorTexture(Theme.Unpack("border"))
                line:SetAlpha(0.6)
                row.edge = row:CreateTexture(nil, "ARTWORK")
                row.edge:SetPoint("TOPLEFT")
                row.edge:SetPoint("BOTTOMLEFT")
                row.edge:SetWidth(2)
                row.edge:SetColorTexture(Theme.Unpack("accentHi"))
                row.label = Theme.CreateLabel(row, "small", "text")
                row.label:SetPoint("LEFT", row, "LEFT", 14, 0)
                row.label:SetJustifyH("LEFT")
                row:EnableMouse(true)
                row:SetScript("OnEnter", function(self)
                    Paint(self, true)
                    if tip and self.entry and GameTooltip then tip(self, self.entry) end
                end)
                row:SetScript("OnLeave", function(self)
                    Paint(self, false)
                    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
                end)
                make(row)
                self.rows[index] = row
            end
            Paint(row, false)
            row.entry = entry
            fill(row, entry)
            row:Show()
        end
        for index = #list + 1, #self.rows do
            self.rows[index].entry = nil
            self.rows[index]:Hide()
        end
        empty:SetText(emptyText or "")
        empty:SetShown(#list == 0 and emptyText ~= nil)
        local height = #list > 0 and #list * LIST_ROW or (emptyText and 30 or 0)
        holder:SetHeight(math.max(1, height))
        kit.y = self.top + height + 10
        kit.content:SetHeight(kit.y)
        FitScroll(kit)
    end
    return block
end

--- A row's button at its right end; its label stops short of it.
local function RowButton(row, text, onClick)
    local button = Widgets.CreateButton(row, text, function()
        if row.entry then onClick(row.entry) end
    end, { width = math.max(70, Wide(text) + 24), height = 20 })
    button:SetPoint("RIGHT", row, "RIGHT", -26, 0)
    row.label:SetPoint("RIGHT", button, "LEFT", -10, 0)
    row.label:SetWordWrap(false)
    return button
end

--- A name in its item's colour.
local function Colored(name, itemID)
    return itemID and Util.ColorItemName(itemID, name) or name
end

local function Money(copper)
    return Util.FormatMoney(copper or 0, { short = true })
end

--------------------------------------------------------------------------------
-- Pricing
--------------------------------------------------------------------------------

function OnePage.pricing(kit)
    kit:Section(L["Auction Prices"])
    local overcut
    kit:Pick(L["List At:"], L["Average Price lists at what it usually sells for. When others ask more, it lists at their price."], {
        { text = L["Cheapest Listing"], value = "cheapest" },
        { text = L["Average Price"], value = "average" },
    }, function() return Get("listAt") == "average" and "average" or "cheapest" end, function(value)
        Put("listAt", value)
        Redraw()
        PostRefresh()
        kit:Sync()
    end)
    Number(kit, L["Undercut By:"], L["Set 0 to match the cheapest."],
        { min = 0, max = 1000000, unit = L["copper"] },
        function() return Get("undercutCopper") or 0 end,
        function(value) Put("undercutCopper", value); Redraw() end)
    local overcutRow
    overcutRow, overcut = kit:Switch(L["Post Under the Big Stack:"], ns.Profit and ns.Profit.OVERCUT_HELP,
        OffKey("overcutting"), Writes("overcutting", Redraw, PostRefresh))
    kit:OnSync(function() Grey(overcutRow, overcut, Get("listAt") == "average") end)
    Number(kit, L["Auction House Cut:"], L["The share of each sale the auction house keeps."],
        { min = 0, max = 100, decimals = 1, unit = "%" },
        function() return (Get("auctionCut") or 0.05) * 100 end,
        function(value) Put("auctionCut", value / 100); Redraw() end)
    kit:Switch(L["Leave Out Deposit:"], nil, OffKey("ignoreDeposit"), Writes("ignoreDeposit", Redraw))
    -- One box for Markup With No Rivals and Use That Markup: empty is the
    -- old switch off. Only the key that changes is written.
    Number(kit, L["Markup With No Rivals:"], L["Leave empty for no price."],
        { min = 0, max = 1000, allowEmpty = true, placeholder = L["None"], unit = L["% markup"] },
        function()
            if Get("priceUnscannedCrafts") == false then return nil end
            local markup = Get("unscannedMarkupPercent")
            return type(markup) == "number" and markup or 50
        end,
        function(value)
            if value == nil then
                if Get("priceUnscannedCrafts") ~= false then Put("priceUnscannedCrafts", false) end
            else
                Put("unscannedMarkupPercent", value)
                if Get("priceUnscannedCrafts") == false then Put("priceUnscannedCrafts", true) end
            end
            Redraw()
        end)
    kit:Switch(L["Count Materials You Have:"], nil, OnKey("valueOwnedMaterials"), Writes("valueOwnedMaterials", Redraw))
    kit:Pick(L["Prices Go Stale After:"], L["Older prices are greyed out but still used."], {
        { text = L["12 hours"], value = 12 * 3600 },
        { text = L["24 hours"], value = 24 * 3600 },
        { text = L["2 days"], value = 48 * 3600 },
        { text = L["7 days"], value = 7 * 24 * 3600 },
    }, function() return Get("staleAfterSeconds") or (48 * 3600) end,
        function(value) Put("staleAfterSeconds", value); Redraw() end)

    kit:Section(L["When to Sell"])
    -- Sell at a Loss and Never Below What I Paid as one choice. Skip leaves
    -- Never Below What I Paid as it was, so every old pair reads back the same.
    kit:Pick(L["Below What It Cost:"], nil, {
        { text = L["Skip"], value = "skip" },
        { text = L["List at Cost"], value = "cost" },
        { text = L["List Anyway"], value = "anyway" },
    }, function()
        if Get("allowPostingAtALoss") ~= true then return "skip" end
        return Get("neverBelowCraftedCost") == true and "cost" or "anyway"
    end, function(value)
        if value == "skip" then
            Put("allowPostingAtALoss", false)
        else
            if Get("allowPostingAtALoss") ~= true then Put("allowPostingAtALoss", true) end
            local floor = value == "cost"
            if (Get("neverBelowCraftedCost") == true) ~= floor then Put("neverBelowCraftedCost", floor) end
        end
        Redraw()
        PostRefresh()
    end)
    kit:Switch(L["Post at Minimum Profit:"], L["Lists at the lowest price that still makes your Minimum Profit."],
        OffKey("postAtMinProfit"), Writes("postAtMinProfit", Redraw, PostRefresh))
    local function Forget() if ns.SisterKeeps then ns.SisterKeeps:Forget() end end
    kit:Switch(L["Keep What Other Addons Need:"], L["Goal items, upgrades and pet food stay off List All."],
        OffKey("sellHoldsSisterKeeps"), Writes("sellHoldsSisterKeeps", Forget, Redraw, PostRefresh))
    kit:Switch(L["Keep Upgrades for Alts:"], L["Gear your other characters could wear stays off List all."],
        OffKey("sellHoldsAltUpgrades"), Writes("sellHoldsAltUpgrades", Forget, Redraw, PostRefresh))
    kit:Switch(L["Craft Instead of Selling:"], L["Keeps items a craft you know makes worth more."],
        OffKey("sellHoldsCraftFirst"), Writes("sellHoldsCraftFirst", Forget, Redraw, PostRefresh, function() kit:Sync() end))
    local queueRow, queueSwitch = kit:Switch(L["Queue From Sell List:"],
        L["Adds a Queue button to items worth more crafted, and a Queue All button above the list."],
        OffKey("sellQueueFromList"), Writes("sellQueueFromList", PostRefresh))
    kit:OnSync(function() Grey(queueRow, queueSwitch, Get("sellHoldsCraftFirst") ~= true) end)

    kit:Section(L["What Counts as Profit"])
    -- Typed in silver, as before; the gold, silver and copper it means after.
    local profitRow = Number(kit, L["Minimum Profit:"], L["Crafts making less are hidden on Profit. Set one per profession below."],
        { min = 0, max = 1000000, unit = "", unitWidth = 90 },
        function() return (Get("minProfit") or 0) / 100 end,
        function(value)
            Put("minProfit", value * 100)
            Redraw()
            kit:Sync()
        end)
    kit:OnSync(function() if profitRow.unit then profitRow.unit:SetText(Money(Get("minProfit") or 0)) end end)
    Number(kit, L["Minimum Margin:"], L["Profit as a share of the sale price."],
        { min = 0, max = 100, unit = "%" },
        function() return Get("minMarginPercent") or 0 end,
        function(value) Put("minMarginPercent", value); Redraw(); kit:Sync() end)
    kit:Switch(L["Buy or Make:"], L["Compares gold an hour. Only crafting time counts."],
        OffKey("profitGoldAnHour"), function(on) UI:SetGoldAnHour(on == true) end)
    kit:Switch(L["Profit at Average Price:"], L["Uses the week's average price, or today's cheapest listing when that is lower."],
        OffKey("profitAverage"), Writes("profitAverage", Redraw))
    kit:Switch(L["Count Master Chef:"], L["Prices and profit count the extra food this Legacy perk gives."],
        OnKey("countMasterChef"), Writes("countMasterChef", function()
            if ns.Legacy and ns.Legacy.CheckYield then ns.Legacy:CheckYield() end
        end))

    kit:Section(L["Other Price Addons"])
    local function PricesChanged()
        if ns.TSMPrices then ns.TSMPrices:Forget() end
        if ns.AuctionatorPrices then ns.AuctionatorPrices:Forget() end
        if ns.Prices and ns.Prices.Touch then ns.Prices:Touch() end
        -- With TSM Prices back on, Prefer TSM Prices waits for scans' hours again.
        if ns.Prices and ns.Prices.WaitForHours then ns.Prices:WaitForHours() end
        Redraw()
        kit:Sync()
    end
    -- TSM Prices, Auctionator Prices and Price Order as one choice. Picking
    -- one turns it on; both come back on only from Off.
    kit:Pick(L["Other Price Addons:"], nil, {
        { text = L["Off"], value = "off" }, { text = L["TSM First"], value = "tsm" },
        { text = L["Auctionator First"], value = "auctionator" },
    }, function()
        local tsm, auctionator = Get("tsmPrices") ~= false, Get("auctionatorPrices") ~= false
        if not tsm and not auctionator then return "off" end
        if tsm ~= auctionator then return tsm and "tsm" or "auctionator" end
        return Get("priceOrder") == "auctionator" and "auctionator" or "tsm"
    end, function(value)
        if value == "off" then
            Put("tsmPrices", false)
            Put("auctionatorPrices", false)
        else
            local wasOff = Get("tsmPrices") == false and Get("auctionatorPrices") == false
            Put("priceOrder", value)
            Put(value == "tsm" and "tsmPrices" or "auctionatorPrices", true)
            if wasOff then Put(value == "tsm" and "auctionatorPrices" or "tsmPrices", true) end
        end
        PricesChanged()
    end, { maxWidth = 320 })
    kit:Note(function()
        local lines = {}
        if Get("tsmPrices") ~= false and ns.TSMPrices then lines[#lines + 1] = ns.TSMPrices:Describe() end
        if Get("auctionatorPrices") ~= false and ns.AuctionatorPrices then lines[#lines + 1] = ns.AuctionatorPrices:Describe() end
        return table.concat(lines, "  ")
    end)
    local tsmRows = {}
    local preferRow, prefer = kit:Switch(L["Prefer TSM Prices:"],
        L["Uses TSM's price once your own scan is an hour old. Posting prices still come from your scans."],
        OffKey("preferTsmPrices"), function(on) ns.Prices:SetPrefersTSM(on); Redraw() end)
    tsmRows[#tsmRows + 1] = { preferRow, prefer }
    local function Source(key)
        return function(text)
            text = (text or ""):match("^%s*(.-)%s*$")
            if text == (Get(key) or "") then return end
            Put(key, text ~= "" and text or nil)
            if ns.TSMPrices then ns.TSMPrices:Forget() end
            Redraw()
            kit:Sync()
        end
    end
    local sourceRow, source = kit:Box(L["TSM Price Source:"], L["Like DBMarket, or one of your own."], "DBRecent",
        function() return Get("tsmPriceSource") or "" end, Source("tsmPriceSource"))
    tsmRows[#tsmRows + 1] = { sourceRow, source.editBox or source }
    kit:Note(function()
        return ns.TSMPrices and ns.TSMPrices:SourceRefused() and L["TSM doesn't know that price. Using DBRecent."] or ""
    end)
    local gearRow, gear = kit:Box(L["TSM BoE Price Source:"], L["For gear that binds when worn. Leave empty to use the one above."], "DBRecent",
        function() return Get("tsmGearPriceSource") or "" end, Source("tsmGearPriceSource"))
    tsmRows[#tsmRows + 1] = { gearRow, gear.editBox or gear }
    kit:Note(function()
        return ns.TSMPrices and ns.TSMPrices:GearSourceRefused() and L["TSM doesn't know that price. Using your TSM Price Source."] or ""
    end)
    local soldRow, sold = kit:Switch(L["TSM Sold a Day:"], L["Sold a Day on tooltips comes from TSM."],
        OffKey("tsmSoldPerDay"), Writes("tsmSoldPerDay", function()
            if ns.TSMPrices then ns.TSMPrices:Forget() end
            Redraw()
        end))
    tsmRows[#tsmRows + 1] = { soldRow, sold }
    kit:OnSync(function()
        local off = Get("tsmPrices") == false
        for _, pair in ipairs(tsmRows) do Grey(pair[1], pair[2], off) end
    end)

    -- Minimums by Profession: last, since it grows with your professions.
    kit:Section(L["Minimums by Profession"])
    local function Minimums()
        local seen, list = {}, {}
        local function Add(name)
            if type(name) == "string" and not seen[name] then
                seen[name] = true
                list[#list + 1] = name
            end
        end
        if ns.Auctions and ns.Auctions.StockProfessions then
            for _, name in ipairs(ns.Auctions:StockProfessions()) do Add(name) end
        end
        for name in pairs(ns.db and ns.db.professionMinimums or {}) do Add(name) end
        if ns.Profit and ns.Profit.DISENCHANTING then Add(ns.Profit.DISENCHANTING) end
        table.sort(list)
        return list
    end
    local block = Block(kit, function(row)
        row.clear = Widgets.CreateButton(row, "x", function()
            if row.entry then ns.Profit:ClearProfessionMinimums(row.entry); kit:Sync() end
        end, { width = 20, height = 20 })
        row.clear:SetPoint("RIGHT", row, "RIGHT", -26, 0)
        row.percent = Theme.CreateLabel(row, "small", "muted")
        row.percent:SetPoint("RIGHT", row, "RIGHT", -54, 0)
        row.percent:SetText("%")
        row.margin = Widgets.CreateNumberBox(row, {
            width = 40, min = 0, max = 100, allowEmpty = true,
            onChange = function(value)
                if row.entry then ns.Profit:SetProfessionMinimum(row.entry, "margin", value); kit:Sync() end
            end,
        })
        row.margin:SetPoint("RIGHT", row.percent, "LEFT", -4, 0)
        row.preview = Theme.CreateLabel(row, "tiny", "dim")
        row.preview:SetPoint("RIGHT", row.margin, "LEFT", -10, 0)
        row.preview:SetWidth(70)
        row.preview:SetJustifyH("LEFT")
        row.profit = Widgets.CreateNumberBox(row, {
            width = 56, min = 0, max = 1000000, allowEmpty = true,
            onChange = function(value)
                if row.entry then ns.Profit:SetProfessionMinimum(row.entry, "profit", value and value * 100); kit:Sync() end
            end,
        })
        row.profit:SetPoint("RIGHT", row.preview, "LEFT", -6, 0)
        row.label:SetPoint("RIGHT", row.profit, "LEFT", -10, 0)
        row.label:SetWordWrap(false)
    end, function(row, profession)
        row.label:SetText(ns.Auctions and ns.Auctions.ProfessionLabel and ns.Auctions:ProfessionLabel(profession) or profession)
        local profit, margin = ns.Profit:GetProfessionMinimums(profession)
        row.profit:SetPlaceholder(tostring(math.floor((Get("minProfit") or 0) / 100)))
        row.margin:SetPlaceholder(tostring(Get("minMarginPercent") or 0))
        if not Typing(row.profit) then row.profit:SetValue(profit and profit / 100, true) end
        if not Typing(row.margin) then row.margin:SetValue(margin, true) end
        row.preview:SetText(profit and Money(profit) or (margin == nil and L["usual"] or ""))
        row.clear:SetShown(profit ~= nil or margin ~= nil)
    end, function(row, profession)
        local profit, margin = ns.Profit:MinimumsFor(profession)
        GameTooltip:SetOwner(row, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, -2)
        local name = row.label:GetText() or profession
        GameTooltip:SetText(name, Theme.Unpack("accent"))
        if profession == ns.Profit.DISENCHANTING then
            profit, margin = ns.Profit:DisenchantMinimums()
            GameTooltip:AddLine(L.Format("Items on the auction house that make less than %s or %d%% when you buy and disenchant them are hidden on the Disenchanting tab.",
                Util.FormatMoney(profit or 0, { noColor = true, short = true }), margin or 0), 1, 1, 1, true)
        else
            GameTooltip:AddLine(L.Format("%s crafts that make less than %s or %d%% are hidden on the Profit tab, and Queue All skips them.",
                name, Util.FormatMoney(profit or 0, { noColor = true, short = true }), margin or 0), 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    kit:OnSync(function()
        if ns.Profit and ns.Profit.GetProfessionMinimums then
            block:Show(Minimums(), L["None yet. Open a profession window on each character once, and its professions show here."])
        end
    end)
end

--------------------------------------------------------------------------------
-- Keep on Hand (2026-12-05, Logic/KeepOnHand.lua)
--------------------------------------------------------------------------------

local KEEP_COLUMN, HAVE_COLUMN = 120, 46

--- The Keep on Hand list: Item, Keep and Have, on dark glass. It sits in
--- the middle of the Queue page, so when it grows or shrinks everything
--- built under it moves with it (Follow).
local function KeepOnHandList(kit)
    local list = {}
    local heading = CreateFrame("Frame", nil, kit.content)
    heading:SetPoint("TOPLEFT", kit.content, "TOPLEFT", 0, -kit.y)
    heading:SetSize(kit.width, 20)
    local function Column(text, right, width)
        local label = Theme.CreateLabel(heading, "small", "heading")
        label:SetPoint("RIGHT", heading, "RIGHT", -right, 0)
        label:SetWidth(width)
        label:SetJustifyH("CENTER")
        label:SetText(text)
    end
    local item = Theme.CreateLabel(heading, "small", "heading")
    item:SetPoint("LEFT", heading, "LEFT", 14, 0)
    item:SetText(L["Item"])
    Column(L["Have"], 26, HAVE_COLUMN)
    Column(L["Keep"], 26 + HAVE_COLUMN + 10, 56)
    kit.y = kit.y + 20

    local block = Block(kit, function(row)
        row.icon = Theme.CreateItemIcon(row, 18)
        row.icon:SetPoint("LEFT", row, "LEFT", 12, 0)
        row.have = Theme.CreateLabel(row, "small", "text")
        row.have:SetPoint("RIGHT", row, "RIGHT", -26, 0)
        row.have:SetWidth(HAVE_COLUMN)
        row.have:SetJustifyH("CENTER")
        row.box = Widgets.CreateNumberBox(row, {
            width = 56, min = 0, max = ns.KeepOnHand and ns.KeepOnHand.MOST or 999, allowEmpty = true,
            onChange = function(value)
                if row.entry and ns.KeepOnHand then
                    ns.KeepOnHand:Set(row.entry.itemID, value)
                    -- Emptied, the row goes when the box is left.
                    if value and value > 0 then kit:Sync() end
                end
            end,
        })
        row.box:SetPoint("RIGHT", row.have, "LEFT", -10, 0)
        local edit = row.box.editBox
        if edit and edit.HookScript then
            edit:HookScript("OnEditFocusLost", function() kit:Sync() end)
        end
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.label:SetPoint("RIGHT", row.box, "LEFT", -10, 0)
        row.label:SetWordWrap(false)
    end, function(row, entry)
        Theme.SetItemIcon(row.icon, entry.itemID)
        row.label:SetText(Colored(entry.name, entry.itemID))
        if not Typing(row.box) then row.box:SetValue(entry.keep, true) end
        row.have:SetText(tostring(entry.have))
        row.have:SetTextColor(Theme.Unpack(entry.have < entry.keep and "warn" or "text"))
    end)

    local empty = L["Set Keep on Hand: on a recipe to add it here."]
    local follow
    function list:Show()
        local rows = ns.KeepOnHand and ns.KeepOnHand:List() or {}
        local before, oldHeight = kit.y, block.height
        block:Show(rows, empty)
        block.height = #rows > 0 and #rows * LIST_ROW or 30
        if not follow or not oldHeight then return end
        -- Block:Show moved kit.y to its own bottom; the page goes on below.
        local delta = block.height - oldHeight
        kit.y = before + delta
        if delta == 0 then return end
        local children = { kit.content:GetChildren() }
        for index = follow.child + 1, #children do
            local frame = children[index]
            local point, relative, relativePoint, x, y = frame:GetPoint(1)
            if point then frame:SetPoint(point, relative, relativePoint, x, (y or 0) - delta) end
        end
        for index = follow.row, #kit.rows do kit.rows[index].top = kit.rows[index].top + delta end
        for _, other in ipairs(follow.blocks) do other.top = other.top + delta end
        kit.content:SetHeight(math.max(1, kit.y))
        FitScroll(kit)
    end
    list:Show()

    --- Everything built from here on moves with the list.
    local mark = { child = select("#", kit.content:GetChildren()), row = #kit.rows + 1 }
    --- `blocks`: lists built below, whose tops move too.
    function list:Follow(blocks)
        mark.blocks = blocks or {}
        follow = mark
    end
    kit:OnSync(function() list:Show() end)
    return list
end

--------------------------------------------------------------------------------
-- Queue
--------------------------------------------------------------------------------

function OnePage.queue(kit)
    kit:Section(L["Restocking"])
    Number(kit, L["Keep in Stock:"], L["The most of each craft to keep, counting everywhere. At 0, about two days of sales."],
        { min = 0, max = 999 },
        function() return Get("maxPostedPerItem") or 0 end,
        function(value) Put("maxPostedPerItem", value); Redraw(); kit:Sync() end)
    kit:Switch(L["Restock What Sells:"], L["Never a craft that loses money."], OnKey("restockOnSale"), Writes("restockOnSale"))
    -- Each choice keeps its two keys, and only a key that changes is written.
    kit:Pick(L["Stock From Sales:"], nil, {
        { text = L["Off"], value = "off" },
        { text = L["Follow Sales"], value = "sales", tooltip = L["At 0, Keep in Stock follows about two days of your sales."] },
        { text = L["Raise When Sold Out"], value = "sellout", tooltip = L["Keep in Stock goes up 1 when every copy you listed sells, and down 1 after 3 unsold in a row."] },
        { text = L["Both"], value = "both" },
    }, function()
        local learn = Get("learnStockFromSales") ~= false
        local raise = Get("raiseStockOnSellOut") == true
        return learn and (raise and "both" or "sales") or (raise and "sellout" or "off")
    end, function(value)
        local learn = value == "sales" or value == "both"
        local raise = value == "sellout" or value == "both"
        if (Get("learnStockFromSales") ~= false) ~= learn then Put("learnStockFromSales", learn) end
        if (Get("raiseStockOnSellOut") == true) ~= raise then Put("raiseStockOnSellOut", raise) end
        Redraw()
    end, { maxWidth = 1 })
    Number(kit, L["Restock When Down To:"], L["Off tops it up right away."],
        { min = 0, max = 999, switch = { get = OffKey("restockWhenLow"), set = Writes("restockWhenLow", Redraw) } },
        function() return Get("restockAt") or 0 end,
        function(value) Put("restockAt", value); Redraw() end)
    Number(kit, L["Extra for Fast Sellers:"], L["Items that sell fast for you can go over Keep in Stock by this many."],
        { min = 0, max = 999, switch = { get = OffKey("fastSellerBoost"), set = Writes("fastSellerBoost", Redraw) } },
        function()
            local extra = Get("fastSellerExtra")
            return type(extra) == "number" and extra or 2
        end,
        function(value) Put("fastSellerExtra", value); Redraw() end)

    -- Apart from Keep in Stock above: this one keeps copies for your own use.
    kit:Section(L["Keep on Hand"])
    kit:Switch(L["Keep on Hand:"], nil, OnKey("keepOnHandOn"), Writes("keepOnHandOn", function()
        if ns.KeepOnHandBox and ns.KeepOnHandBox.Refresh then ns.KeepOnHandBox:Refresh() end
        if ns.KeepOnHand and ns.KeepOnHand.Enabled and ns.KeepOnHand:Enabled() then ns.KeepOnHand:Soon() end
        if ns.Queue and ns.Queue.Notify then ns.Queue:Notify() end
    end))
    local keepOnHand = KeepOnHandList(kit)

    kit:Section(L["Sub-Crafts and Alts"])
    kit:Switch(L["Queue Sub-Crafts:"], L["Materials cheaper to make than buy."], OnKey("autoQueueSubCrafts"), function(on)
        Put("autoQueueSubCrafts", on)
        ns.Queue:RebuildDependencies()
        ns.Queue:Notify()
    end)
    kit:Switch(L["Alts Make Sub-Crafts:"], L["The mailbox lists what to send."], OffKey("queueAltCrafting"), function(on)
        Put("queueAltCrafting", on)
        ns.Cost:Changed()
    end)
    kit:Switch(L["Suggest Other Characters:"], L["Points out materials an alt can make for less."],
        OnKey("suggestOtherCharacters"), Writes("suggestOtherCharacters", Redraw))
    kit:Switch(L["Don't Craft With Kept Items:"], L["Your queue won't use what you keep on this character."],
        function() return ns.KeepHere and ns.KeepHere:OutOfCrafts() or false end,
        function(on)
            if ns.KeepHere then ns.KeepHere:SetOutOfCrafts(on) end
            if ns.Queue and ns.Queue.Notify then ns.Queue:Notify() end
            Redraw()
        end)

    kit:Switch(L["Keep Counts the Bank:"],
        L["What this character has in the bank counts toward Keep on This Character."],
        function() return ns.KeepHere and ns.KeepHere:CountsBank() or false end,
        function(on)
            if ns.KeepHere then ns.KeepHere:SetCountsBank(on) end
            Redraw()
        end)

    kit:Section(L["Queue List"])
    kit:Switch(L["Hide Maxed Crafts:"], nil, OnKey("hideAtPostLimit"), Writes("hideAtPostLimit", Redraw))
    kit:Switch(L["Only My Crafts:"], L["Alts' crafts show when you log in on them."], OffKey("queueOnlyMine"),
        Writes("queueOnlyMine", Redraw, function()
            if ns.CraftPanel and ns.CraftPanel.OnQueueChanged then ns.CraftPanel:OnQueueChanged() end
        end))
    kit:Switch(L["Free Bag Space First:"], L["Craft Next picks the craft that frees the most bag slots."],
        OnKey("craftFreesSpaceFirst"), Writes("craftFreesSpaceFirst", Redraw, function()
            if ns.CraftPanel and ns.CraftPanel.UpdateCraftButton then ns.CraftPanel:UpdateCraftButton() end
        end))
    kit:Switch(L["Goals Follow the Queue:"], L["Needs Farmer."], OnKey("farmerGoalsFollowQueue"),
        Writes("farmerGoalsFollowQueue", function(on) if on and ns.FarmerGoals then ns.FarmerGoals:Follow() end end))
    kit:Switch(L["Disenchant Next Button:"], L["One per click."], OffKey("queueDisenchantNext"),
        Writes("queueDisenchantNext", Redraw))

    -- The seven lists in one box, as on the old page: last, since each grows.
    kit:Section(L["Your Lists"])
    local function Lists()
        local lists = {}
        local function Add(key, title, emptyText, rows, button, act)
            lists[#lists + 1] = { key = key, title = title, empty = emptyText, rows = rows, button = button, act = act }
            lists[key] = lists[#lists]
        end
        local stock = {}
        if ns.Auctions and ns.Auctions.StockProfessions then
            for _, profession in ipairs(ns.Auctions:StockProfessions()) do
                stock[#stock + 1] = { key = profession, profession = profession,
                    name = ns.Auctions:ProfessionLabel(profession) }
            end
        end
        Add("stock", L["Keep in Stock by Profession"],
            L["None yet. Open a profession window on each character once, and its professions show here."], stock)
        local changed = {}
        for _, entry in ipairs(ns.SellOut and ns.SellOut.Changed and ns.SellOut:Changed() or {}) do
            changed[#changed + 1] = { key = entry.itemID,
                name = Colored(L.Format("%s: %d to %d", entry.name, entry.base, entry.limit), entry.itemID) }
        end
        Add("changed", L["Changed When Sold Out"], L["None yet."], changed, L["Reset"],
            function(itemID) ns.SellOut:Reset(itemID) end)
        local never = {}
        if ns.Cost and ns.Cost.GetNeverSubCrafts then
            for _, entry in ipairs(ns.Cost:GetNeverSubCrafts()) do
                never[#never + 1] = { key = entry.recipeID, name = Colored(entry.name, entry.outputItemID) }
            end
            for _, entry in ipairs(ns.Cost.GetAlwaysSubCrafts and ns.Cost:GetAlwaysSubCrafts() or {}) do
                never[#never + 1] = { key = entry.recipeID,
                    name = L.Format("%s |cff857c68· always made|r", Colored(entry.name, entry.outputItemID)) } -- house-ok: the old page's words
            end
        end
        Add("never", L["Never Made as Sub-Crafts"],
            L["None. Click Make beside a craft on the Level Up tab (tick Sub-crafts only), or the x on a sub-craft in the queue."],
            never, L["Allow"], function(recipeID)
                if ns.Cost.SetSubCraftChoice then ns.Cost:SetSubCraftChoice(recipeID, nil)
                else ns.Cost:SetNeverSubCraft(recipeID, false) end
            end)
        local ignored = {}
        for _, entry in ipairs(ns.Profit and ns.Profit.GetIgnored and ns.Profit:GetIgnored() or {}) do
            local recipe = ns.Recipes and ((ns.Recipes.Get and ns.Recipes:Get(entry.recipeID))
                or (ns.Recipes.GetAny and ns.Recipes:GetAny(entry.recipeID)))
            ignored[#ignored + 1] = { key = entry.recipeID, name = Colored(entry.name, recipe and recipe.outputItemID) }
        end
        Add("ignored", L["Ignored Crafts"], L["None. Pick a craft on the Profit tab and click Ignore."], ignored,
            L["Restore"], function(recipeID) ns.Profit:SetIgnored(recipeID, false) end)
        local items = {}
        for _, entry in ipairs(ns.Posting and ns.Posting.GetIgnored and ns.Posting:GetIgnored() or {}) do
            items[#items + 1] = { key = entry.itemID, name = Colored(entry.name, entry.itemID) }
        end
        Add("items", L["Ignored Items"], L["None. Click the x on an item in Ready to sell at the auction house."], items,
            L["Restore"], function(itemID) ns.Posting:SetIgnored(itemID, false) end)
        local sniped = {}
        for _, entry in ipairs(ns.Snipe and ns.Snipe.GetIgnored and ns.Snipe:GetIgnored() or {}) do
            sniped[#sniped + 1] = { key = entry.itemID, name = Colored(entry.name, entry.itemID) }
        end
        Add("snipe", L["Ignored in Snipe"], L["None. Click the x on a find in Snipe."], sniped,
            L["Restore"], function(itemID) ns.Snipe:SetIgnored(itemID, false) end)
        local keeps = {}
        for _, entry in ipairs(ns.KeepHere and ns.KeepHere:Items() or {}) do
            keeps[#keeps + 1] = { key = entry.itemID,
                name = L.Format("%s  |cff857c68Keep: %s|r", Colored(entry.name, entry.itemID), ns.KeepHere.Shown(entry.count)) } -- house-ok: the old page's words
        end
        Add("keep", L["Keep on This Character"], L["Right-click an item on the Sell list to keep some on this character."],
            keeps, L["Clear"], function(itemID) ns.KeepHere:Set(itemID, 0) end)
        return lists
    end
    local function Count(list)
        if list.key ~= "stock" then return #list.rows end
        local own = 0
        for _, entry in ipairs(list.rows) do
            if ns.Auctions:GetProfessionLimit(entry.profession) ~= nil then own = own + 1 end
        end
        return own
    end
    local current, active
    local _, show = kit:Pick(L["Show:"], nil, {}, function() return current end, function(key)
        Put("settingsQueueList", key)
        kit:Sync()
    end, { maxWidth = 1 })
    local block = Block(kit, function(row)
        row.button = RowButton(row, L["Restore"], function(entry)
            if active and active.act then active.act(entry.key); kit:Sync() end
        end)
        row.box = Widgets.CreateNumberBox(row, {
            width = 56, min = 0, max = 999, allowEmpty = true,
            onChange = function(value)
                if row.entry and row.entry.profession then
                    ns.Auctions:SetProfessionLimit(row.entry.profession, value)
                    kit:Sync()
                end
            end,
        })
        row.box:SetPoint("RIGHT", row, "RIGHT", -54, 0)
        row.clear = Widgets.CreateButton(row, "x", function()
            if row.entry and row.entry.profession then
                ns.Auctions:SetProfessionLimit(row.entry.profession, nil)
                kit:Sync()
            end
        end, { width = 20, height = 20 })
        row.clear:SetPoint("RIGHT", row, "RIGHT", -26, 0)
    end, function(row, entry)
        row.label:SetText(entry.name)
        local stock = entry.profession ~= nil
        row.button:SetShown(not stock)
        row.box:SetShown(stock)
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row, "LEFT", 14, 0)
        row.label:SetPoint("RIGHT", stock and row.box or row.button, "LEFT", -10, 0)
        if stock then
            local own = ns.Auctions:GetProfessionLimit(entry.profession)
            row.box:SetPlaceholder(tostring(Get("maxPostedPerItem") or 0))
            if not Typing(row.box) then row.box:SetValue(own, true) end
            row.clear:SetShown(own ~= nil)
        else
            row.clear:Hide()
            row.button:SetText(active and active.button or L["Restore"])
        end
    end)
    kit:OnSync(function()
        local lists = Lists()
        local options = {}
        for _, list in ipairs(lists) do
            options[#options + 1] = { text = L.Format("%s (%d)", list.title, Count(list)), value = list.key }
        end
        local key = Get("settingsQueueList")
        if not lists[key] then
            key = lists[1].key
            for _, list in ipairs(lists) do
                if Count(list) > 0 then key = list.key break end
            end
        end
        current = key
        if show.SetOptions then show:SetOptions(options) end
        show:SetValue(key)
        active = lists[key]
        block:Show(active.rows, active.empty)
    end)
    keepOnHand:Follow({ block })
end

--------------------------------------------------------------------------------
-- Mail & Vendors
--------------------------------------------------------------------------------

function OnePage.mail(kit)
    kit:Section(L["At the Mailbox"])
    kit:Switch(L["Mail for Alts:"], L["Lists what to send, with a button that fills it in."],
        OnKey("queueMailPanel"), Writes("queueMailPanel", MailRefresh))
    -- One box for Disenchanter and Pick One for Me: left empty, your best
    -- enchanter is picked.
    kit:Box(L["Disenchanter:"], nil, L["Best Enchanter"],
        function() return Get("disenchanterName") or "" end,
        function(text)
            local trimmed = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
            Put("disenchanterName", trimmed)
            if trimmed == "" and Get("disenchanterGuess") == false then Put("disenchanterGuess", true) end
            MailRefresh()
        end)
    kit:Pick(L["Mail Gear Up To:"], L["The best quality that goes to your disenchanter."], {
        { text = L["Greens only"], value = 2 },
        { text = L["Greens and blues"], value = 3 },
        { text = L["Up to purples"], value = 4 },
    }, function()
        return ns.QueueMail and ns.QueueMail:GetDisenchantQuality() or Get("disenchanterQuality") or 2
    end, function(value) Put("disenchanterQuality", value); MailRefresh() end, { maxWidth = 1 })
    kit:Switch(L["Take Mail in Batches:"], L["Takes the queue's materials, as much as fits. Never COD."],
        OffKey("mailBatchTake"), Writes("mailBatchTake", MailRefresh))
    Number(kit, L["Free Slots to Keep:"], nil, { min = 0, max = 50 },
        function()
            local spare = Get("bagSpareSlots")
            return type(spare) == "number" and spare or 5
        end,
        function(value) Put("bagSpareSlots", value); MailRefresh() end)

    kit:Section(L["After a Sale"])
    kit:Switch(L["Mail Report:"], L["Shows what you collected when you leave the mailbox."],
        OnKey("mailReport"), Writes("mailReport"))
    kit:Button(L["See a Sample:"], nil, L["Show"], function()
        if ns.MailReport and ns.MailHaul then ns.MailReport:Show(ns.MailHaul:Sample()) end
    end)
    kit:Switch(L["Hide Sale Messages:"], L["Keeps \"A buyer has been found\" out of chat."],
        OffKey("hideSaleChat"), Writes("hideSaleChat"))

    kit:Section(L["At Vendors"])
    kit:Switch(L["Sell Button at Vendors:"], L["Up to 12 a visit."], OnKey("sellMarkedButton"),
        Writes("sellMarkedButton", function() if ns.SellMarked then ns.SellMarked:Update() end end))
    kit:Switch(L["Buy Button at Vendors:"], nil, OnKey("buyMaterialsButton"),
        Writes("buyMaterialsButton", function() UI:AttachToMerchant() end))
    kit:Switch(L["Vendor Map Pins:"], L["Vendors that sell what your queue needs for less."], OffKey("vendorMapPins"),
        function(on) if ns.VendorPins then ns.VendorPins:SetOn(on) else Put("vendorMapPins", on) end end)

    kit:Section(L["At the Bank"])
    kit:Switch(L["Take Materials Button:"], L["Hidden while Butler is on."], OnKey("takeMaterialsButton"),
        Writes("takeMaterialsButton", function() if ns.TakeMaterials then ns.TakeMaterials:Update() end end))

    kit:Section(L["Recipes"])
    kit:Switch(L["Recipe Wishlist:"], L["Star recipes you want to learn. A vendor or trainer that teaches one will tell you."],
        OffKey("recipeWishlistOn"),
        function(on) if ns.Wishlist then ns.Wishlist:SetOn(on) else Put("recipeWishlistOn", on) end end)
    kit:Switch(L["Use Merchant's Favor:"], L["The road can pick recipes you buy with Merchant's Favor, if you have enough."],
        OffKey("roadUseFavor"), Writes("roadUseFavor", Redraw))
end

--------------------------------------------------------------------------------
-- Auction House
--------------------------------------------------------------------------------

function OnePage.auction(kit)
    kit:Section(L["Buying and Posting"])
    kit:Switch(L["Fill In Buy Amount:"], L["Fills the quantity box with how many the queue still needs."],
        OnKey("fillBuyQuantity"), Writes("fillBuyQuantity"))
    kit:Switch(L["Show Percent of Value:"], nil, OffKey("percentOfValue"), function(on)
        if ns.PercentOfValue then ns.PercentOfValue:SetOn(on) else Put("percentOfValue", on) end
    end)
    kit:Switch(L["Vendor Items at Auction:"], L["When they're cheaper there."], OffKey("vendorItemsOnAuction"),
        Writes("vendorItemsOnAuction", function()
            if ns.Queue and ns.Queue.Notify then ns.Queue:Notify() end
            Redraw()
        end))
    -- The colors kept as a string of quality numbers ("1234" to start).
    local QUALITY_RGB = { { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 } }
    local chips = {}
    for quality, key in ipairs({ "Common", "Uncommon", "Rare", "Epic" }) do
        local r, g, b = Util.GetQualityColor(quality)
        chips[quality] = { text = L[key], color = r and { r, g, b } or QUALITY_RGB[quality] }
    end
    local function Picked()
        local picked = Get("vendorPriceFor")
        return type(picked) == "string" and picked or "1234"
    end
    Chips(kit, L["Sell to a Vendor:"], L["When a vendor pays more. Grey always does."], chips,
        function(quality) return Picked():find(tostring(quality), 1, true) ~= nil end,
        function(quality, on)
            local was, picked = Picked(), ""
            for each = 1, 4 do
                local has = was:find(tostring(each), 1, true) ~= nil
                if each == quality then has = on end
                if has then picked = picked .. each end
            end
            Put("vendorPriceFor", picked)
            Redraw()
        end)
    Number(kit, L["Price Warning At:"], L["0 turns it off."], { min = 0, max = 500, unit = L["% over"] },
        function()
            local warn = Get("buyWarnPercent")
            return type(warn) == "number" and warn or 25
        end,
        function(value)
            Put("buyWarnPercent", value)
            if ns.BuyQuantity then ns.BuyQuantity:CheckCostSoon() end
        end)
    kit:Switch(L["Check Price First:"], L["Searches for the item first so your price is current."],
        OnKey("verifyPriceBeforePosting"), Writes("verifyPriceBeforePosting"))
    kit:Switch(L["Check Prices Ahead:"], L["Checks prices on your Sell list when it opens, so one click lists an item."],
        OnKey("checkPricesAhead"), Writes("checkPricesAhead"))
    -- Empty (or 0) is all of them, as it always was.
    local _, amountBox
    _, amountBox = Number(kit, L["List This Many:"], L["How many of each item your Sell list puts up, unless you change it on the item's row."],
        { min = 0, max = 9999, allowEmpty = true, placeholder = L["All"],
            placeholderColor = "muted" },
        function()
            local amount = tonumber(Get("listAmount")) or 0
            return amount > 0 and amount or nil
        end,
        function(value)
            Put("listAmount", value or 0)
            -- 0 reads as All at once, also while the box has the keyboard.
            if value == 0 then amountBox:SetValue(nil, true) end
            PostRefresh()
            kit:Sync()
        end)
    -- Fast Listing and Ask Before Listing as one choice: Ask is either old
    -- way of getting the Yes or No box.
    kit:Pick(L["Before Each Listing:"], nil, {
        { text = L["Ask"], value = "ask" }, { text = L["Don't Ask"], value = "go" },
    }, function()
        if Get("askBeforeListing") == true or Get("fastListing") == false then return "ask" end
        return "go"
    end, function(value)
        if value == "ask" then
            Put("askBeforeListing", true)
        else
            if Get("askBeforeListing") == true then Put("askBeforeListing", false) end
            if Get("fastListing") == false then Put("fastListing", true) end
        end
    end)
    kit:Switch(L["List Held Items Anyway:"], L["List items even when it would normally wait or be held back."],
        OffKey("postAnyway"), Writes("postAnyway", PostRefresh))
    local function Wheel() if ns.AuctionWheel then ns.AuctionWheel:Update() end end
    kit:Switch(L["Mouse Wheel on Sell:"], L["At the auction house, the wheel lists your next stack on Sell and cancels your next undercut auction on Auctions."],
        OffKey("mouseWheelListing"), Writes("mouseWheelListing", Wheel))
    kit:Switch(L["Snipe Tab:"], nil, OffKey("snipeTab"), Writes("snipeTab", function()
        if ns.PostPanel and ns.PostPanel.LayTabs then ns.PostPanel:LayTabs() end
        PostRefresh()
    end))
    kit:Switch(L["Mouse Wheel on Snipe:"], L["On the Snipe tab, wheel up buys the best find."],
        OffKey("snipeWheel"), Writes("snipeWheel", Wheel))
    kit:Switch(L["Crate Shopping List:"], L["Shows what your Waylaid Crates need on the Buy list at the auction house."],
        OffKey("crateShoppingList"), Writes("crateShoppingList", function()
            if ns.PostPanel and ns.PostPanel.Refresh then
                ns.PostPanel.crateAt = nil
                ns.PostPanel:Refresh()
            end
        end))

    kit:Section(L["Scanning"])
    Number(kit, L["Scan Speed:"], L["Higher is faster, but the game can stutter."], { width = 60, min = 2, max = 16, unit = L["ms"] },
        function() return Get("scanBudgetMs") or 8 end,
        function(value) Put("scanBudgetMs", value) end)
    kit:Switch(L["Auto Scan:"], L["One quick scan when you open the auction house, if none in 15 minutes."],
        OnKey("autoScan"), Writes("autoScan"))
    kit:Switch(L["Potential Sale Total:"], L["What your Sell list should bring in."], OnKey("saleTotal"),
        Writes("saleTotal", PostRefresh))
    kit:Switch(L["Learn From Searches:"], nil, OnKey("learnFromSearches"), Writes("learnFromSearches"))
end

--------------------------------------------------------------------------------
-- Chat
--------------------------------------------------------------------------------

function OnePage.chat(kit)
    kit:Section(L["Chat"])
    kit:Switch(L["Cooldowns in Chat:"], nil, OnKey("cooldownAlerts"),
        Writes("cooldownAlerts", function() if ns.Cooldowns then ns.Cooldowns:Schedule() end end))
    kit:Switch(L["Trade Requests in Chat:"], nil, OffKey("tradeRequests"), Writes("tradeRequests"))
    kit:Switch(L["Disenchants in Chat:"], nil, OnKey("disenchantChat"), function(on)
        if ns.DisenchantLog then ns.DisenchantLog:SetChat(on) else Put("disenchantChat", on) end
    end)
    kit:Switch(L["Disenchants on Screen:"], nil, OnKey("disenchantNotes"), Writes("disenchantNotes"))
    kit:Switch(L["Crafts in Chat:"], nil, OnKey("craftChat"), Writes("craftChat"))
end

--------------------------------------------------------------------------------
-- Data
--------------------------------------------------------------------------------

function OnePage.data(kit)
    kit:Section(L["Saved Data"])
    kit:Note(function()
        return L.Format("%s items priced on %s", Util.Comma(ns.Prices:Count()), ns.Config:GetRealmKey())
    end)
    kit:Note(function()
        local lastScan, capped = ns.Prices:GetLastScan()
        local lastText = L["never"]
        if lastScan then
            local age = Util.FormatAgeAgo(time() - lastScan)
            lastText = capped and L.Format("%s (stopped at the page limit)", age) or age
        end
        return L.Format("%s recipes saved  ·  last scan %s", Util.Comma(ns.Recipes:Count()), lastText)
    end)
    kit:Note(function()
        local bankAge = ns.Inventory:GetBankAge()
        return bankAge and L.Format("Bank contents last read %s.", Util.FormatAgeAgo(bankAge))
            or L["Bank never read. Visit a bank so material counts include it."]
    end)
    kit:Note(function()
        local auctionAge = ns.Auctions:GetAge()
        return auctionAge and L.Format("Your auctions last read %s.", Util.FormatAgeAgo(auctionAge))
            or L["Your auctions have never been read. Open the auction house once."]
    end)
    local _, warning = kit:Note(function()
        local Config = ns.Config
        local diagnostics = Config.GetLoadDiagnostics and Config:GetLoadDiagnostics() or {}
        if Config.IsFirstRun and Config:IsFirstRun() then
            return L["This is the first time the addon has run here, so there is no saved data yet."]
        elseif diagnostics.restoredFromCVars then
            return L["The game did not load your saved data at login, so it was recovered from the backup in CVars."]
        elseif diagnostics.globalType ~= nil and diagnostics.globalType ~= "table" and not diagnostics.restored then
            return L["The game did not load your saved data at login, so this session started fresh."]
        end
        return ""
    end)
    if warning and warning.SetTextColor then warning:SetTextColor(Theme.Unpack("warn")) end

    local sizeRow, tidy = kit:Button(L["Saved Data:"], L["A smaller save makes logging in and /reload faster."], L["Tidy Up"], function(self)
        if (self and self.disabled) or not (ns.TidyUp and ns.TidyUpBox) then return end
        ns.TidyUpBox:Open(ns.TidyUp:Days(), nil, function()
            ns.TidyUp:Measure()
            kit:Sync()
        end)
    end)
    local size = Theme.CreateLabel(sizeRow, "small", "text")
    size:SetPoint("RIGHT", tidy, "LEFT", -10, 0)
    sizeRow.label:SetPoint("RIGHT", size, "LEFT", -10, 0)
    kit:OnSync(function()
        local TidyUp = ns.TidyUp
        if not TidyUp then size:SetText("") return end
        local function Show(bytes) size:SetText(L.Format("%s on this account", TidyUp.FormatSize(bytes))) end
        if TidyUp.bytes then Show(TidyUp.bytes) else size:SetText("") end
        if not TidyUp.bytes or time() - (TidyUp.measuredAt or 0) >= 600 then pcall(TidyUp.Measure, TidyUp, Show) end
        local days = TidyUp:Days()
        if tidy.SetEnabledState then tidy:SetEnabledState(days > 0) end
        tidy.tooltipText = days == 0 and L["Pick how long to keep price history first."] or nil
    end)
    local keep
    _, keep = kit:Pick(L["Keep Price History For:"], L["For items you don't craft, star or sell. Yours are always kept in full."], {
        { text = L["30 Days"], value = 30 },
        { text = L["90 Days"], value = 90 },
        { text = L["A Year"], value = 365 },
        { text = L["Always"], value = 0 },
    }, function() return ns.TidyUp and ns.TidyUp:Days() or 0 end, function(days)
        if not ns.TidyUp then return end
        if days == 0 then
            ns.TidyUp:KeepAlways()
            kit:Sync()
            return
        end
        -- Saved only by the Tidy Up window's Confirm.
        ns.TidyUpBox:Open(days, function()
            keep:SetValue(ns.TidyUp:Days())
            kit:Sync()
        end, function()
            ns.TidyUp:Measure()
            kit:Sync()
        end)
    end)
    kit:Button(L["Remove Old Prices:"], L["Drops items not seen at the auction house for 21 days."], L["Remove"], function()
        local removed = ns.Prices:Prune()
        ns.Print(L.Format("removed %d old price(s)", removed))
        Redraw()
        kit:Sync()
    end)

    kit:Section(L["Disenchants"])
    kit:Switch(L["Salvager Results Apart:"], L["Disenchants at an Arcane Salvager get their own record."],
        OffKey("salvagerApart"), function(on)
            Put("salvagerApart", on)
            if not on and ns.DisenchantLog then ns.DisenchantLog:StopSalvager() end
            Redraw()
        end)
    local function AskPlain(title, text, act, done)
        local log = ns.DisenchantLog
        local count = log and log:PlainCount() or 0
        if count == 0 or not ns.PostConfirm then return end
        ns.PostConfirm:Show({
            title = title, text = L.Format(text, count), yes = L["Confirm"], no = L["Cancel"], noIcon = true,
            accept = function()
                local n = log[act](log)
                if n > 0 then ns.Print(done(n)) end
                if UI.RefreshSettings then UI:RefreshSettings() end
                kit:Sync()
            end,
        })
    end
    local _, move, clear = TwoButtons(kit, L["Old Disenchants:"], nil, { L["Move to Salvager"], function()
        AskPlain(L["Move to Salvager"],
            L["Move all %d plain disenchants into your Salvager results. Do this only if you did them at an Arcane Salvager."],
            "MovePlainToSalvager",
            function(n) return L.Format(L["Moved %d disenchants to your Salvager results."], n) end)
    end }, { L["Clear"], function()
        AskPlain(L["Clear Plain Results"],
            L["Clear all %d plain disenchants. Values use the built-in table until you disenchant more. This can't be undone."],
            "ClearPlain",
            function() return L["Your plain disenchant results are cleared."] end)
    end })
    kit:OnSync(function()
        local any = ns.DisenchantLog ~= nil and ns.DisenchantLog:PlainCount() > 0
        for _, button in ipairs({ move, clear }) do
            if button.SetEnabledState then button:SetEnabledState(any) end
        end
    end)

    kit:Section(L["Export and Import"])
    local _, exportQueue, importQueue = TwoButtons(kit, L["Queue and Settings:"], nil,
        { L["Export"], function() UI:ShowTransferDialog("export") end },
        { L["Import"], function() UI:ShowTransferDialog("import") end })
    exportQueue.tooltipText = L["Copy your queue, settings and stock limits as a code."]
    importQueue.tooltipText = L["Load a code."]
    local _, exportPrices, importPrices = TwoButtons(kit, L["Prices:"], nil,
        { L["Export"], function() UI:ShowTransferDialog("exportPrices") end },
        { L["Import"], function() UI:ShowTransferDialog("importPrices") end })
    exportPrices.tooltipText = L["Copy your recent auction prices as a code to use on another computer."]
    importPrices.tooltipText = L["Load a prices code. Only prices newer than yours are used."]
end

--------------------------------------------------------------------------------
-- Panels
--------------------------------------------------------------------------------

local SEE_THROUGH = {
    { text = L["Off"], value = 0 }, { text = L["Some"], value = 1 },
    { text = L["More"], value = 2 }, { text = L["Most"], value = 3 },
}

function OnePage.panels(kit)
    kit:Section(L["Windows"])
    local rowSizeRow = kit:Pick(L["Row Size:"], L["Compact fits more rows. Type /reload to see it."], {
        { text = L["Roomy"], value = "roomy" },
        { text = L["Compact"], value = "compact" },
    }, function() return Get("rowSize") == "compact" and "compact" or "roomy" end, function(value)
        Put("rowSize", value)
        kit:Sync()
    end)
    if kit.Reload then
        kit:Reload(rowSizeRow, function()
            return (Get("rowSize") == "compact") ~= (Widgets.Compact and Widgets.Compact() or false)
        end)
    end
    local windowChoices = {
        { text = L["Full Window"], value = "full" },
        { text = L["Slim Panel"], value = "slim" },
        { text = L["Round Button"], value = "button" },
        { text = L["Stay Closed"], value = "closed" },
    }
    for _, place in ipairs({
        { "auction", L["At The Auction House:"], L["What opens when you talk to an auctioneer."] },
        { "profession", L["At A Profession:"], L["What opens with a profession window."] },
        { "mail", L["At The Mailbox:"], L["What opens at a mailbox."] },
    }) do
        kit:Pick(place[2], place[3], windowChoices,
            function() return UI.WindowAt and UI.WindowAt(place[1]) end,
            function(value) Put(UI.WINDOW_AT[place[1]], value) end, { maxWidth = 1 })
    end
    Chips(kit, L["Open By Itself At:"], nil, { { text = L["Vendors"] } },
        function() return Get("openWithShops") == true end,
        function(_, on) Put("openWithShops", on) end)
    kit:Switch(L["Upgrade Arrows:"], L["Needs Blackthornes Equipment."], OnKey("showUpgradeArrows"),
        Writes("showUpgradeArrows", function() if ns.Upgrades then ns.Upgrades:Forget() end end, Redraw))

    kit:Section(L["Auction Tracker"])
    kit:Switch(L["Auction Tracker:"], nil, OffKey("auctionTracker"), function(on)
        if ns.AuctionTracker then ns.AuctionTracker:SetOn(on) else Put("auctionTracker", on) end
    end)
    kit:Pick(L["Sold Effects:"], nil, {
        { text = L["Full"], value = "full" }, { text = L["Subtle"], value = "subtle" }, { text = L["Off"], value = "off" },
    }, function()
        local fx = Get("auctionTrackerEffects")
        return (fx == "subtle" or fx == "off") and fx or "full"
    end, function(value) Put("auctionTrackerEffects", value) end)
    kit:Pick(L["See-Through:"], nil, SEE_THROUGH, function()
        return ns.AuctionTrackerUI and ns.AuctionTrackerUI.SeeThroughLevel()
            or tonumber(Get("auctionTrackerSeeThrough")) or 0
    end, function(value)
        if ns.AuctionTrackerUI then ns.AuctionTrackerUI:SetSeeThrough(value) else Put("auctionTrackerSeeThrough", value) end
    end)

    kit:Section(L["Gold Tracker"])
    kit:Switch(L["Gold Tracker:"], L["Gold on all your characters on this realm and side."], OffKey("goldTracker"),
        function(on) if ns.GoldGoal then ns.GoldGoal:SetOn(on) end end)
    kit:Pick(L["Count Gold On:"], nil, {
        { text = L["All Characters"], value = "all" },
        { text = L["This Character"], value = "character" },
    }, function() return Get("goldTrackerCount") == "character" and "character" or "all" end, function(value)
        if ns.GoldGoal then ns.GoldGoal:SetCount(value) else Put("goldTrackerCount", value) end
        kit:Sync()
    end)
    Number(kit, L["Gold Goal:"], L["Leave empty for no goal."],
        { width = 80, min = 1, max = 99999999, allowEmpty = true, placeholder = L["None"], unit = "g" },
        function()
            local goal = ns.GoldGoal and ns.GoldGoal:Goal()
            return goal and math.floor(goal / 10000) or nil
        end,
        function(value)
            if not ns.GoldGoal then return end
            local goal = ns.GoldGoal:Goal()
            if value and goal and math.floor(goal / 10000) == value then return end
            ns.GoldGoal:SetGoalGold(value)
        end)
    kit:Pick(L["See-Through:"], nil, SEE_THROUGH, function()
        return ns.GoldGoalUI and ns.GoldGoalUI.SeeThroughLevel() or tonumber(Get("goldTrackerSeeThrough")) or 0
    end, function(value)
        if ns.GoldGoalUI then ns.GoldGoalUI:SetSeeThrough(value) else Put("goldTrackerSeeThrough", value) end
    end)
    kit:Switch(L["Goal Reached Window:"], nil, OnKey("goldGoalWindow"),
        Writes("goldGoalWindow", function() if ns.GoldGoalUI then ns.GoldGoalUI:WindowChanged() end end))

    kit:Section(L["Columns"])
    local listOptions = {}
    for _, list in ipairs(ns.Columns and ns.Columns:Lists() or {}) do
        listOptions[#listOptions + 1] = { text = list.title, value = list.id }
    end
    local picked = listOptions[1] and listOptions[1].value
    local columns
    _, columns = kit:Pick(L["Columns Shown:"], L["Right-clicking a list's headings does the same."], listOptions,
        function() return picked end, function(id)
            picked = id
            if id and ns.Columns then ns.Columns:Open(id, columns) end
        end, { maxWidth = 1 })
    local hiddenRow, showAll = kit:Button(L["Hidden Columns:"], nil, L["Show All"], function()
        if ns.Columns then ns.Columns:ShowAll() end
        kit:Sync()
    end)
    local hidden = Theme.CreateLabel(hiddenRow, "small", "muted")
    hidden:SetPoint("RIGHT", showAll, "LEFT", -10, 0)
    kit:OnSync(function()
        local count = ns.Columns and ns.Columns:HiddenCount() or 0
        hidden:SetText(count == 0 and L["None"] or tostring(count))
        hidden:SetTextColor(Theme.Unpack(count == 0 and "muted" or "accent"))
        if showAll.SetEnabledState then showAll:SetEnabledState(count > 0) end
    end)
end
