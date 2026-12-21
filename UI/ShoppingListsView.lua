-- Blackthornes Tradeskills -- UI/ShoppingListsView.lua
-- The auction house drawer's Lists view: the player's named shopping lists
-- (Logic/ShoppingLists.lua), beside Sell and Buy (UI/PostPanel.lua).
--
-- A list is a row with its name, how many items and what is still to buy. A
-- click opens it: at the auction house one wide Search All that looks up
-- every item on it the player still needs, a row of tools (Rename, Copy,
-- Rules, Delete), then a row per item with how many are owned, how many are
-- wanted (a box to change it), its own Search (auction house only) and an x,
-- and last an Add Item: row. The first list, "From your craft queue", is the
-- Buy view's list and only offers Save as a list.
--
-- New List and Paste a List sit at the top. Naming a list is its own row at
-- the top of the lists (List Name:, Make List, Cancel); Rename and Copy show
-- the same row in place of the list's name. Adding an item happens in the
-- open list's Add Item: row (type part of a name and pick it from the names
-- under the box), or by a Shift-click on an item anywhere while a list of
-- your own is open. Enter does what the row is for (the owner's yes on the
-- mockup, 2026-12-08: players found the one box at the foot confusing).

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

-- Headings and tab words in Title Case under the glass look (Core/Util.lua).
local function Titled(text)
    local fn = ns.Util and ns.Util.Titled
    if fn then return fn(text) end
    return text
end

local View = ns.NewModule("ShoppingListsView")

local Theme = ns.Theme
local Widgets = ns.Widgets
local Util = ns.Util

local ROW_HEIGHT = 30
-- At most this often the rows are worked out again while nothing moved; a
-- change to a list (ShoppingLists.version) or a click redraws at once.
local REFRESH_SECONDS = 2
local RESTATE_SECONDS = 30
-- How long Delete waits for its second click.
local ARM_SECONDS = 4
-- Names are looked up this long after the last key, not on every key.
local SUGGEST_DELAY = 0.15
local SUGGEST_ROW = 20
-- One shift-click reaches both of the game's calls this addon listens to;
-- the second within this long is the same click.
local SAME_CLICK = 0.3
local QUEUE_KEY = "queue"

View.open = nil       -- the key of the open list: an index, or QUEUE_KEY
View.mode = nil       -- what the List Name: row does: new, rename, copy, paste
View.step = nil       -- a list searched one item at a time: { key, ids, needs, pos }
View.armed = nil      -- { key, at } while Delete waits for its second click

local function Lists() return ns.ShoppingLists end

--- Searching needs the auction house: Search All and each item's Search
--- show only while it is open.
local function AtAuctionHouse()
    return ns.Scanner ~= nil and ns.Scanner.isAuctionHouseOpen == true
end
View.AtAuctionHouse = AtAuctionHouse

--------------------------------------------------------------------------------
-- Building the rows
--------------------------------------------------------------------------------

local function LinesFor(key)
    if key == QUEUE_KEY then return Lists():QueueLines() end
    -- The other account's lists (Share Shopping Lists), read only.
    if Lists().IsLinkedKey(key) then return Lists():LinkedLines(key) end
    return Lists():Lines(key)
end

--- Is this list still there to show? A list deleted here, or one the other
--- account took away or stopped sharing, is not.
local function StillThere(key)
    if type(key) == "number" then return Lists():Get(key) ~= nil end
    if Lists().IsLinkedKey(key) then return Lists():LinkedList(key) ~= nil end
    return true
end

--- Every row to draw, in order: each list, and the open one's tools and items.
function View:Entries()
    local entries = {}
    local atHouse = AtAuctionHouse()
    -- A new list's name, or a pasted line, is typed at the top.
    local naming = self.mode == "new" or self.mode == "paste"
    if naming then entries[1] = { kind = "name", mode = self.mode } end
    local function AddList(key, name, lines, auto, rules, linked)
        local total, unpriced = Lists().Total(lines)
        local open = self.open == key
        local header = {
            kind = "list", key = key, name = name, auto = auto, open = open,
            count = #lines, total = total, unpriced = unpriced, linked = linked,
            searchable = Lists().Searchable(lines), lines = lines, rules = rules or 0,
        }
        -- Rename and Copy show the List Name: row in place of the name.
        local editing = (self.mode == "rename" or self.mode == "copy") and self.modeKey == key
        entries[#entries + 1] = editing and { kind = "name", mode = self.mode, key = key } or header
        if not open then return end
        -- Buy Sets under way on this list (Logic/ListSets.lua): its rows
        -- show what to buy, and the tools wait.
        local run = not auto and not linked and ns.ListSets and ns.ListSets:RunFor(key)
        -- Search All, under the open list's name, only at the auction house.
        -- It reads Stop while Buy Sets runs.
        if atHouse then
            entries[#entries + 1] = { kind = "searchall", key = key, list = header }
        end
        if run and run.phase == "ready" then
            entries[#entries + 1] = { kind = "result", key = key, run = run }
            local active = ns.ListSets:Active()
            for i, setRow in ipairs(run.rows) do
                entries[#entries + 1] = { kind = "setitem", key = key, run = run, index = i,
                    setRow = setRow, itemID = setRow.itemID, active = i == active }
            end
            return
        end
        -- The other account's lists are read only: no tools to change them.
        if not linked and not run then
            entries[#entries + 1] = { kind = "tools", key = key, auto = auto }
        end
        local wanted = false
        for _, line in ipairs(lines) do
            entries[#entries + 1] = { kind = "item", key = key, auto = auto, linked = linked,
                line = line, itemID = line.itemID }
            if (line.want or 0) > 0 then wanted = true end
        end
        -- Add Item:, under the items of a list of your own.
        if not auto and not linked and not run then
            entries[#entries + 1] = { kind = "add", key = key }
        end
        -- Buy Sets' foot row: Spend Up To: and the button.
        if not auto and not linked and not run and wanted and ns.ListSets then
            entries[#entries + 1] = { kind = "sets", key = key }
        end
    end

    AddList(QUEUE_KEY, L["From your craft queue"], LinesFor(QUEUE_KEY), true)
    for _, held in ipairs(Lists():Readable()) do
        AddList(held.index, held.list.name, LinesFor(held.index), false,
            ns.ListRules and ns.ListRules.Count(held.list) or 0)
    end
    local linked = Lists():Linked()
    for _, list in ipairs(linked) do
        AddList(list.key, list.name, LinesFor(list.key), true, 0, true)
    end
    if #Lists():Readable() == 0 and #linked == 0 and not naming then
        entries[#entries + 1] = { kind = "note" }
    end
    return entries
end

--------------------------------------------------------------------------------
-- Searching
--------------------------------------------------------------------------------

local function NeedOf(lines, itemID)
    for _, line in ipairs(lines or {}) do
        if line.itemID == itemID then return line.need end
    end
end

--- Search a list: every item at once where the game allows it, else one at
--- a time, the button reading "Next 2/5" until the last.
function View:SearchList(entry)
    local step = self.step
    if step and step.key == entry.key and step.pos <= #step.ids then
        local id = step.ids[step.pos]
        if ns.UI:SearchAuctionHouse(id, NeedOf(entry.lines, id)) then step.pos = step.pos + 1 end
        if step.pos > #step.ids then self.step = nil end
        self:Refresh(true)
        return
    end

    local ids = entry.searchable
    if #ids == 0 then
        ns.Print(L["Nothing on this list to look for on the auction house."])
        return
    end
    local counts = {}
    for _, id in ipairs(ids) do counts[id] = NeedOf(entry.lines, id) end
    local ok, why = Lists():SearchMany(ids, counts, entry.key)
    if ok then
        self.step = nil
    elseif why == "single" then
        if ns.UI:SearchAuctionHouse(ids[1], NeedOf(entry.lines, ids[1])) and #ids > 1 then
            self.step = { key = entry.key, ids = ids, pos = 2 }
        end
    elseif why then
        ns.Print(why)
    end
    self:Refresh(true)
end

-- After a buy from a list's search, its results are searched again this long
-- later, once for a run of buys, so they show only what is still needed.
local AFTER_BUY = 1.5

--- Something was bought on the auction house. When the results shown are a
--- list's search, look again soon for what that list still needs.
function View:OnBought(itemID, quantity)
    local last = Lists().lastSearch
    if not last then return end
    -- The other account's list takes the count it was sent, so it sees a
    -- buy only through this. Your own lists and the craft queue count a buy
    -- on its way to the mail already (AHBuys): counted here too, buying 12
    -- of 20 dropped the item while 8 were still needed (a bug pass,
    -- 2026-12-14).
    if Lists().IsLinkedKey(last.owner) and itemID and quantity then
        last.bought[itemID] = (last.bought[itemID] or 0) + quantity
    end
    if self.afterBuy then self.afterBuy:Cancel() end
    self.afterBuy = C_Timer.NewTimer(AFTER_BUY, function()
        self.afterBuy = nil
        self:SearchAgain()
    end)
end

--- Search the list the results show again, without what was just bought.
--- Nothing is sent when the same items are still needed: only the counts
--- for the buy box change.
function View:SearchAgain()
    local lists = Lists()
    local last = lists.lastSearch
    if not last then return end
    if not (ns.Scanner and ns.Scanner.isAuctionHouseOpen) then lists.lastSearch = nil; return end
    if not StillThere(last.owner) then lists.lastSearch = nil; return end

    local ids, counts = {}, {}
    for _, line in ipairs(LinesFor(last.owner)) do
        local need = (line.need or 0) - (last.bought[line.itemID] or 0)
        if need > 0 and Lists().CanSearch(line) then
            ids[#ids + 1] = line.itemID
            counts[line.itemID] = need
        end
    end

    if #ids == 0 then
        lists.lastSearch = nil
        ns.Print(L["That's everything on the list."])
        self:Refresh(true)
        return
    end
    local same = #ids == #(last.ids or {})
    for _, id in ipairs(same and last.ids or {}) do
        if not counts[id] then same = false; break end
    end
    if same then
        if ns.BuyQuantity then ns.BuyQuantity:WantMany(counts) end
    else
        lists:SearchMany(ids, counts, last.owner)
    end
    self:Refresh(true)
end

function View:SearchLabel(entry)
    local step = self.step
    if step and step.key == entry.key and step.pos <= #step.ids then
        return L.Format("Next %d/%d", step.pos, #step.ids)
    end
    return L["Search All"]
end

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------

local function Arm(key)
    View.armed = { key = key, at = GetTime() }
end

local function Armed(key)
    local armed = View.armed
    return armed and armed.key == key and GetTime() - armed.at <= ARM_SECONDS
end

--- Which list and item a row's want box is for.
local function WantKey(data)
    return tostring(data.key) .. ":" .. tostring(data.itemID)
end

-- An item row on a list you can change is taller: under the name and what
-- you have, a third line holds Most I'll Pay (Snipe's My Lists, 2026-11-06).
-- The scroll list grows a row by its name's rowNeed (Theme.SetRowName).
local PAY_ROW_NEED = 40

local function TallRow(row, tall)
    local name = row.name
    if tall then
        rawset(name, "rowNeed", PAY_ROW_NEED)
        rawset(name, "rowNeedText", name:GetText())
    else
        rawset(name, "rowNeed", nil)
        rawset(name, "rowNeedText", nil)
    end
end

--- True while one of a row's boxes is being typed in.
local function Typing(row)
    if not row:IsShown() then return false end
    local function Focused(box)
        local edit = box and box.editBox
        return edit and edit.HasFocus and edit:HasFocus() and true or false
    end
    if row.want and row.want:IsShown() and Focused(row.want) then return true end
    local spend = rawget(row, "spend")
    if spend and row.spendHolder:IsShown() then
        for _, box in ipairs(spend.boxes) do
            if Focused(box) then return true end
        end
    end
    local pay = rawget(row, "maxPay")
    if pay and row.payHolder:IsShown() then
        for _, box in ipairs(pay.boxes) do
            if Focused(box) then return true end
        end
    end
    return false
end
View.Typing = Typing

local function CreateRow(row)
    -- Open or shut: our own mark, or a typed + and - on a client that lacks
    -- it. Either has its middle 10 in.
    local mark = ns.HouseKit and ns.HouseKit.FoldMark and ns.HouseKit.FoldMark(row)
    row.chevron = mark or Theme.CreateLabel(row, "small", "accent", "CENTER")
    row.chevron:SetPoint("CENTER", row, "LEFT", 10, 0)
    if not mark then row.chevron:SetWidth(12) end

    row.icon = Theme.CreateItemIcon(row, 14)
    row.icon:SetPoint("TOPLEFT", 20, -4)

    -- A click on an item's icon opens its Price History, up to where its
    -- name starts (40, ITEM_NAME_LEFT below; Widgets.PriceHistorySpot).
    if Widgets.PriceHistorySpot then
        Widgets.PriceHistorySpot(row, {
            right = 40,
            item = function(entry)
                if entry.kind ~= "item" then return nil end
                return entry.itemID
            end,
        })
    end

    -- Search All: the one bronze button, the width of the open list.
    row.searchAll = Widgets.CreateButton(row, L["Search All"], function()
        local data = row.data
        if not (data and data.kind == "searchall") then return end
        if ns.ListSets and ns.ListSets:RunFor(data.key) then return ns.ListSets:Stop() end
        View:SearchList(data.list)
    end, { width = 120, height = 22, primary = true })
    row.searchAll:SetPoint("LEFT", row, "LEFT", 22, 0)
    row.searchAll:SetPoint("RIGHT", row, "RIGHT", -6, 0)

    row.total = Theme.CreateLabel(row, "small", "text", "RIGHT")
    row.total:SetPoint("RIGHT", row, "RIGHT", -6, 0)

    row.remove = Widgets.CreateButton(row, "x", function()
        local data = row.data
        if data and data.kind == "item" and not data.auto then
            Lists():Remove(data.key, data.itemID)
            View:Refresh(true)
        end
    end, { width = 18, height = 18, danger = true, tooltip = L["Take this off the list."] })
    row.remove:SetPoint("RIGHT", row, "RIGHT", -6, 0)

    row.itemSearch = Widgets.CreateButton(row, L["Search"], function()
        local data = row.data
        if data and data.kind == "item" and Lists().CanSearch(data.line) then
            ns.UI:SearchAuctionHouse(data.itemID, data.line.need)
        end
    end, { width = 50, height = 18,
        tooltip = L["Searches the auction house. Pick it and how many you need fills in."] })
    row.itemSearch:SetPoint("RIGHT", row.remove, "LEFT", -4, 0)

    row.want = Widgets.CreateNumberBox(row, { width = 46, height = 18, min = 1, max = Lists().MAX_WANT,
        onChange = function(value)
            local data = row.data
            -- Only for the item the number was typed for: a scroll can hand
            -- the row another item while the box has focus.
            if data and row.wantFor ~= WantKey(data) then return end
            if data and data.kind == "item" and not data.auto and value then
                Lists():SetWant(data.key, data.itemID, value)
                View:Refresh(true)
            end
        end })
    row.want:SetPoint("RIGHT", row.itemSearch, "LEFT", -4, 0)

    -- "N rules", after a list's name.
    if ns.ListRulesUI then
        row.chip = ns.ListRulesUI.CreateChip(row)
        row.chip:SetPoint("RIGHT", row.total, "LEFT", -6, 0)
    end

    row.name = Theme.CreateLabel(row, "small", "text")
    row.name:SetPoint("TOPLEFT", 20, -4)
    row.name:SetPoint("RIGHT", row.total, "LEFT", -6, 0)
    row.name:SetWordWrap(false)

    row.sub = Theme.CreateLabel(row, "tiny", "muted")
    row.sub:SetPoint("TOPLEFT", 40, -17)
    row.sub:SetPoint("RIGHT", row.want, "LEFT", -6, 0)
    row.sub:SetWordWrap(false)

    -- An item's have and need, in color on its name line; the price is on
    -- the name's hover. On a row with Most I'll Pay the amount box is on the
    -- name line too (ItemControls), so the count never drops onto the boxes.
    row.count = Theme.CreateLabel(row, "small", "loss", "RIGHT")
    row.count:SetPoint("TOPRIGHT", row.want, "TOPLEFT", -10, -1)
    row.count:SetWordWrap(false)
    row.count:Hide()
    row.nameHover = CreateFrame("Frame", nil, row)
    row.nameHover:SetAllPoints(row.name)
    row.nameHover:EnableMouse(true)
    row.nameHover:SetScript("OnEnter", function(self)
        local note = rawget(row, "nameNote")
        if not note then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(note, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row.nameHover:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Most I'll Pay: the price Snipe's My Lists stops at for this item, and
    -- the buy box fills with only what costs this or less (BuyQuantity).
    row.payHolder = CreateFrame("Frame", nil, row)
    row.payHolder:SetPoint("TOPLEFT", row, "TOPLEFT", 40, -22)
    -- The whole width: the amount box, Search and x sit on the name line
    -- above, so nothing shares this line (the owner's screenshot,
    -- 2026-12-08: the boxes ran under the amount box).
    row.payHolder:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.payHolder:SetHeight(16)
    row.payLabel = Theme.CreateLabel(row.payHolder, "tiny", "muted")
    row.payLabel:SetPoint("LEFT", row.payHolder, "LEFT", 0, 0)
    row.payLabel:SetText(L["Most I'll Pay:"])
    local make = ns.PriceEditor and ns.PriceEditor.MoneyBoxes
    if make then
        row.maxPay = make(row.payHolder, function(copper)
            local data = row.data
            -- Only for the item it was typed for (the want box's rule).
            if not data or row.maxPayFor ~= WantKey(data) then return end
            if data.kind == "item" and not data.auto then
                Lists():SetMaxPay(data.key, data.itemID, copper)
                View:Refresh(true)
            end
        end)
        for _, box in ipairs(row.maxPay.boxes) do box:SetHeight(16) end
        local width = Theme.TextWidth and Theme.TextWidth(row.payLabel)
        row.maxPay:SetPoint("LEFT", row.payLabel, "LEFT",
            math.ceil(type(width) == "number" and width or 70) + 6, 0)
        row.payRule = Theme.CreateLabel(row.payHolder, "tiny", "muted")
        row.payRule:SetPoint("LEFT", row.maxPay.boxes[3], "RIGHT", 14, 0)
        row.payRule:SetPoint("RIGHT", row.payHolder, "RIGHT", 0, 0)
        row.payRule:SetWordWrap(false)
        -- The list's rule is on the boxes' hover, not beside them.
        row.payRule:Hide()
        row.payHolder:EnableMouse(true)
        row.payHolder:SetScript("OnEnter", function(self)
            local note = row.payRule:GetText()
            if not note or note == "" then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(note, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        row.payHolder:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    row.payHolder:Hide()

    View:CreateSetParts(row)

    -- The tools under an open list.
    row.tools = {}
    local function Tool(text, width, onClick, opts)
        opts = opts or {}
        opts.width, opts.height = width, 20
        local button = Widgets.CreateButton(row, text, onClick, opts)
        row.tools[#row.tools + 1] = button
        return button
    end
    row.rename = Tool(L["Rename"], 70, function() View:SetMode("rename", row.data.key) end)
    row.rename:SetPoint("LEFT", row, "LEFT", 22, 0)
    row.copy = Tool(L["Copy"], 60, function() View:SetMode("copy", row.data.key) end,
        { tooltip = L["Gives you a line of text to paste in chat or Discord. Paste a list turns it back into a list."] })
    row.copy:SetPoint("LEFT", row.rename, "RIGHT", 6, 0)
    -- The list's rules (UI/ListRulesWindow.lua, 2026-10-19).
    row.rules = Tool(L["Rules"], 60, function()
        if ns.ListRulesUI then ns.ListRulesUI:Toggle(row.data.key, View.frame) end
    end, { tooltip = L["Set prices and amounts for everything on this list."] })
    row.rules:SetPoint("LEFT", row.copy, "RIGHT", 6, 0)
    row.delete = Tool(L["Delete"], 70, function()
        local key = row.data.key
        if Armed(key) then
            -- The lists after it move up a place, so nothing keeps a key.
            View.armed, View.open, View.step = nil, nil, nil
            Lists():Delete(key)
            View:SetMode(nil)
        else
            Arm(key)
        end
        View:Refresh(true)
    end, { danger = true, tooltip = L["Deletes this list. Click twice to be sure."] })
    row.delete:SetPoint("LEFT", row.rules, "RIGHT", 6, 0)
    row.saveQueue = Tool(L["Save as a list"], 110, function()
        local index, why = Lists():SaveQueue()
        if index then
            View.open = index
            View:SetMode("rename", index)
        elseif why then
            ns.Print(why)
        end
        View:Refresh(true)
    end, { tooltip = L["Saves a copy of what the queue needs now as a list you can change."] })
    row.saveQueue:SetPoint("LEFT", row, "LEFT", 22, 0)
end

-- What sits right of an item's name on a row you can change: the gap before
-- the amount box, the box, Search, x and the edge.
local ITEM_RIGHT = 10 + 46 + 4 + 50 + 4 + 18 + 6
local ITEM_NAME_LEFT = 40

--- Where an item row's amount box, Search and x go. With Most I'll Pay under
--- the name they go up on the name line, so the boxes below have the whole
--- width; else they sit in the middle. The craft queue's list has no x, so
--- its Search sits at the edge. Away from the auction house there is no
--- Search, and the amount box takes its place.
local function ItemControls(row, tall, auto, search)
    row.remove:ClearAllPoints()
    row.itemSearch:ClearAllPoints()
    row.want:ClearAllPoints()
    if tall then
        row.remove:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -1)
    else
        row.remove:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    end
    if auto then
        row.itemSearch:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    else
        row.itemSearch:SetPoint("RIGHT", row.remove, "LEFT", -4, 0)
    end
    if search or auto then
        row.want:SetPoint("RIGHT", row.itemSearch, "LEFT", -4, 0)
    else
        row.want:SetPoint("RIGHT", row.remove, "LEFT", -4, 0)
    end
end

--- How wide the count may be beside a name, or nil when it can't be told.
local function CountRoom(row, name)
    local width = row.GetWidth and row:GetWidth()
    if type(width) ~= "number" or width <= 0 then return nil end
    local nameWidth = Theme.MeasureText and (Theme.MeasureNow or Theme.MeasureText)("small", name or "") or 0
    return width - ITEM_NAME_LEFT - ITEM_RIGHT - 6 - (nameWidth or 0)
end

local function HideAll(row)
    View:Release(row)
    for _, part in ipairs({ row.chevron, row.icon, row.searchAll, row.total, row.remove,
        row.itemSearch, row.want, row.name, row.sub, row.count, row.payHolder, row.spendHolder,
        row.setBuy, row.setCost, row.setAct, row.setActGold, row.setTag, row.headBuy, row.headCost }) do
        part:Hide()
    end
    row.icon:SetAlpha(1)
    row.name:SetAlpha(1)
    row.nameNote = nil
    TallRow(row, false)
    for _, tool in ipairs(row.tools) do tool:Hide() end
    local chip = rawget(row, "chip")
    if chip then chip:Set(nil) end
end

local function Money(copper)
    return Util.FormatMoney(copper or 0, { short = true })
end

local function UpdateRow(row, entry)
    HideAll(row)
    row.name:SetTextColor(Theme.Unpack("text"))

    if entry.kind == "list" then
        if rawget(row.chevron, "SetFolded") then
            row.chevron:SetFolded(not entry.open)
        else
            row.chevron:SetText(entry.open and "-" or "+")
        end
        row.chevron:Show()
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", 20, 0)
        local tag = ns.ListRulesUI and ns.ListRulesUI.CountText(entry.rules)
        local chip = rawget(row, "chip")
        if chip and tag then
            chip:Set(tag)
            row.name:SetPoint("RIGHT", chip, "LEFT", -6, 0)
        else
            row.name:SetPoint("RIGHT", row.total, "LEFT", -6, 0)
        end
        local count = entry.count == 1 and L["1 item"] or L.Format("%d items", entry.count)
        row.name:SetText(("|c%s%s|r  |c%s%s|r"):format(ns.COLORS.accent, entry.name, ns.COLORS.muted, count))
        row.name:Show()
        row.total:SetText(entry.total > 0 and Money(entry.total) or "")
        row.total:Show()
        return
    end

    if entry.kind == "searchall" then
        local list = entry.list
        if ns.ListSets and ns.ListSets:RunFor(entry.key) then
            row.searchAll:SetText(L["Stop"])
            row.searchAll:SetEnabledState(true)
        else
            row.searchAll:SetText(View:SearchLabel(list))
            -- Greyed out once nothing on the list is left to buy.
            row.searchAll:SetEnabledState(#list.searchable > 0)
        end
        row.searchAll:Show()
        return
    end
    if entry.kind == "add" then return View:Attach("add", row) end
    if entry.kind == "name" then
        View:Attach("name", row)
        return View:LayName()
    end
    if entry.kind == "note" then
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", 22, 0)
        row.name:SetPoint("RIGHT", -6, 0)
        row.name:SetText(L["Make a list, then add items to it."])
        row.name:SetTextColor(Theme.Unpack("muted"))
        row.name:Show()
        return
    end

    if entry.kind == "sets" then return View:ShowSpend(row, entry) end
    if entry.kind == "result" then return View:ShowResult(row, entry) end
    if entry.kind == "setitem" then return View:ShowSetItem(row, entry) end

    if entry.kind == "tools" then
        if entry.auto then
            row.saveQueue:Show()
        else
            row.rename:Show()
            row.copy:Show()
            row.rules:Show()
            row.delete:SetText(Armed(entry.key) and L["Confirm"] or L["Delete"])
            row.delete:SetConfirming(Armed(entry.key))
            row.delete:Show()
        end
        return
    end

    local line = entry.line
    Theme.SetItemIcon(row.icon, line.itemID)
    row.icon:Show()
    local search = AtAuctionHouse() and Lists().CanSearch(line)
    ItemControls(row, not entry.auto and rawget(row, "maxPay") ~= nil, entry.auto, search)
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", 40, -3)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    -- The plain name in its rarity colour; plain until the client has the
    -- item, and coloured by the redraw when it comes (View:OnItemInfo).
    row.name:SetText(Util.GetItemName(line.itemID))
    local r, g, b = Util.GetItemQualityColor(line.itemID)
    if r then
        row.name:SetTextColor(r, g, b)
    else
        row.name:SetTextColor(Theme.Unpack("text"))
        View.waiting = true
    end
    row.name:Show()

    local have
    if entry.linked then
        -- What the other account has, as it last said.
        have = line.need > 0 and L.Format("Other account has %d, needs %d", line.have, line.need)
            or L.Format("Other account has %d", line.have)
    else
        have = line.need > 0 and L.Format("You have %d, need %d", line.have, line.need)
            or L.Format("You have %d", line.have)
    end
    local haveWords = have
    local price
    if line.fromVendor and line.unit then
        price = L.Format("|c%svendor|r %s each", ns.COLORS.profit, Money(line.unit))
    elseif line.unit then
        price = L.Format("%s each", Money(line.unit))
    else
        price = L["no price"]
    end
    -- Got everything the list wants: said plainly and dimmed.
    if line.need <= 0 and line.want and line.want > 0 then
        have = entry.linked and L["Other account has all it needs"] or L["Got all you need"]
    end
    row.icon:SetAlpha(line.need <= 0 and 0.5 or 1)
    row.name:SetAlpha(line.need <= 0 and 0.5 or 1)
    -- Have and need as a count in color on the name line; the words and
    -- the price each sit on the name's hover.
    row.sub:SetText(have .. "  " .. price)
    row.sub:Hide()
    local done = line.need <= 0 and line.want and line.want > 0
    local note = haveWords
    if done then
        -- The words when they fit beside the name, else the count; the words
        -- then lead the name's hover (German runs long).
        local shown = Theme.FitText(row.count, { have, ("%d/%d"):format(line.have or 0, line.want) },
            CountRoom(row, row.name:GetText()))
        if shown ~= have then note = have end
    elseif line.want and line.want > 0 then
        row.count:SetText(("%d/%d"):format(line.have or 0, line.want))
    else
        row.count:SetText(tostring(line.have or 0))
    end
    row.count:SetTextColor(Theme.Unpack(done and "profit" or (line.need > 0 and "loss" or "text")))
    row.count:Show()
    row.nameNote = Util.Sentences and Util.Sentences(note, price) or (note .. " " .. price)

    if entry.auto then
        -- The queue's own list: how many it needs, nothing to change here.
        row.want:SetValue(line.want, true)
        row.want:Hide()
    else
        local key = WantKey(entry)
        local focused = row.want.editBox.HasFocus and row.want.editBox:HasFocus()
        if focused and row.wantFor ~= key then
            -- Another item now: what was typed is dropped, not saved on it.
            row.wantFor = nil
            row.want.editBox:ClearFocus()
            focused = false
        end
        if not focused then
            row.want:SetValue(line.want, true)
            row.wantFor = key
        end
        row.want:Show()
        row.remove:Show()
        View:ShowMaxPay(row, entry, key)
    end
    TallRow(row, not entry.auto and rawget(row, "maxPay") ~= nil)
    row.itemSearch:SetShown(search and true or false)
end

--- The item's own Most I'll Pay in its boxes, or the list's rule beside
--- them when it has none.
function View:ShowMaxPay(row, entry, key)
    local pay = rawget(row, "maxPay")
    if not pay then return end
    local typing = false
    for _, box in ipairs(pay.boxes) do
        local edit = box.editBox
        if edit.HasFocus and edit:HasFocus() then typing = true end
    end
    if typing and row.maxPayFor ~= key then
        -- Another item now: what was typed is dropped, not saved on it.
        row.maxPayFor = nil
        pay:Flush()
        typing = false
    end
    local own = entry.line.maxPay
    if not typing then
        pay:Set(own or 0)
        row.maxPayFor = key
    end
    local rule
    if not own and ns.ListRules and ns.ListRules.Of then
        local list = Lists():Get(entry.key)
        local ok, rules = pcall(ns.ListRules.Of, list)
        rule = ok and type(rules) == "table" and tonumber(rules.maxPay) or nil
    end
    row.payRule:SetText(rule and rule > 0 and L.Format("List rule, %s", Money(rule)) or "")
    row.payHolder:Show()
end

--------------------------------------------------------------------------------
-- Buy Sets (Logic/ListSets.lua): the foot row, the result line and the rows
--------------------------------------------------------------------------------

View.spend = {}       -- what was typed in Spend Up To:, by list key (memory only)

--- A button just wide enough for its widest word (German runs longer).
local function FitWidth(words, least, pad)
    local width = least
    if Theme.MeasureText then
        for _, word in ipairs(words) do
            local ok, w = pcall(Theme.MeasureNow or Theme.MeasureText, "small", word)
            if ok and type(w) == "number" then width = math.max(width, math.ceil(w) + (pad or 20)) end
        end
    end
    return width
end

local SET_COST_WIDTH = 74
local SET_BUY_WIDTH = 34

function View:CreateSetParts(row)
    -- Spend Up To: and Buy Sets, under an open list's items.
    row.spendHolder = CreateFrame("Frame", nil, row)
    row.spendHolder:SetAllPoints(row)
    row.spendLabel = Theme.CreateLabel(row.spendHolder, "small", "accent")
    row.spendLabel:SetPoint("LEFT", row.spendHolder, "LEFT", 22, 0)
    row.spendLabel:SetText(L["Spend Up To:"])
    local make = ns.PriceEditor and ns.PriceEditor.MoneyBoxes
    if make then
        row.spend = make(row.spendHolder, function(copper)
            local data = row.data
            if data and data.kind == "sets" and row.spendFor == data.key then
                View.spend[data.key] = copper > 0 and copper or nil
            end
        end)
        local width = Theme.TextWidth and Theme.TextWidth(row.spendLabel)
        row.spend:SetPoint("LEFT", row.spendLabel, "LEFT",
            math.ceil(type(width) == "number" and width or 80) + 8, 0)
    end
    row.buySets = Widgets.CreateButton(row.spendHolder, L["Buy Sets"], function()
        local data = row.data
        if not (data and data.kind == "sets") then return end
        local spend = rawget(row, "spend")
        local copper = 0
        if spend then
            spend:Flush()
            copper = spend:Get()
            View.spend[data.key] = copper > 0 and copper or nil
        end
        if copper <= 0 then
            if spend then spend.gold.editBox:SetFocus() end
            return
        end
        ns.ListSets:Start(data.key, copper)
    end, { width = FitWidth({ L["Buy Sets"] }, 80), height = 20 })
    row.buySets:SetPoint("RIGHT", row.spendHolder, "RIGHT", -6, 0)
    row.spendHolder:Hide()

    -- The row of each item while Buy Sets runs: BUY, COST and its button.
    row.setActGold = Widgets.CreateButton(row, L["Buy"], function() View:PressSet(row) end,
        { width = FitWidth({ L["Buy"], L["Confirm"] }, 64), height = 20, primary = true })
    row.setActGold:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.setAct = Widgets.CreateButton(row, L["Buy"], function() View:PressSet(row) end,
        { width = FitWidth({ L["Buy"], L["Confirm"] }, 64), height = 20 })
    row.setAct:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.setTag = Theme.CreateLabel(row, "tiny", "profit", "CENTER")
    row.setTag:SetPoint("CENTER", row.setAct, "CENTER", 0, 0)
    row.setCost = Theme.CreateLabel(row, "small", "text", "RIGHT")
    row.setCost:SetPoint("RIGHT", row.setAct, "LEFT", -8, 0)
    row.setCost:SetWidth(SET_COST_WIDTH)
    row.setBuy = Theme.CreateLabel(row, "small", "text", "RIGHT")
    row.setBuy:SetPoint("RIGHT", row.setCost, "LEFT", -8, 0)
    row.setBuy:SetWidth(SET_BUY_WIDTH)

    -- The result line's column heads, over BUY and COST.
    row.headCost = Theme.CreateLabel(row, "tiny", "muted", "RIGHT")
    row.headCost:SetPoint("BOTTOMRIGHT", row.setCost, "TOPRIGHT", 0, -2)
    row.headCost:SetText(Titled(L["COST"]))
    row.headBuy = Theme.CreateLabel(row, "tiny", "muted", "RIGHT")
    row.headBuy:SetPoint("BOTTOMRIGHT", row.setBuy, "TOPRIGHT", 0, -2)
    row.headBuy:SetText(Titled(L["BUY"]))
    for _, part in ipairs({ row.setActGold, row.setAct, row.setTag, row.setCost, row.setBuy,
        row.headCost, row.headBuy }) do
        part:Hide()
    end
end

--- The foot row: Spend Up To: (empty until something is typed) and Buy Sets.
function View:ShowSpend(row, entry)
    local spend = rawget(row, "spend")
    if spend then
        local typing = false
        for _, box in ipairs(spend.boxes) do
            local edit = box.editBox
            if edit.HasFocus and edit:HasFocus() then typing = true end
        end
        if typing and row.spendFor ~= entry.key then
            row.spendFor = nil
            spend:Flush()
            typing = false
        end
        if not typing then
            row.spendFor = entry.key
            local copper = self.spend[entry.key]
            if copper then
                spend:Set(copper)
            else
                -- Empty, not 0: nothing happens until a number is typed.
                for _, box in ipairs(spend.boxes) do box.editBox:SetText("") end
            end
        end
    end
    row.spendHolder:Show()
end

--- Sets That Fit: N and Total: X, over the BUY and COST columns.
function View:ShowResult(row, entry)
    local run = entry.run
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", 22, 0)
    row.name:SetPoint("RIGHT", row.setBuy, "LEFT", -6, 0)
    row.name:SetText(("%s |c%s%d|r     %s %s"):format(L["Sets That Fit:"], ns.COLORS.accent,
        run.sets or 0, L["Total:"], Money(run.total or 0)))
    row.name:Show()
    row.headBuy:Show()
    row.headCost:Show()
end

--- One item while Buy Sets runs: how many to buy, what it costs, and Buy,
--- Confirm, Got or Only N Up.
function View:ShowSetItem(row, entry)
    local setRow = entry.setRow
    Theme.SetItemIcon(row.icon, setRow.itemID)
    row.icon:Show()
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", 40, 0)
    row.name:SetPoint("RIGHT", row.setBuy, "LEFT", -6, 0)
    row.name:SetText(Util.GetItemName(setRow.itemID))
    local r, g, b = Util.GetItemQualityColor(setRow.itemID)
    if r then row.name:SetTextColor(r, g, b) else View.waiting = true end
    row.name:Show()
    row.setBuy:SetText(tostring(setRow.buy or 0))
    row.setBuy:Show()
    row.setCost:SetText(Money(setRow.quote or setRow.cost or 0))
    row.setCost:Show()

    local got = setRow.state == "got"
    local dim = got and 0.5 or 1
    row.icon:SetAlpha(dim)
    row.name:SetAlpha(dim)
    row.setBuy:SetAlpha(dim)
    row.setCost:SetAlpha(dim)

    if got then
        row.setTag:SetText(("|TInterface\\AddOns\\Blackthornes_TS\\Media\\Arrow\\Check:12:12|t %s"):format(L["Got"]))
        row.setTag:SetTextColor(Theme.Unpack("profit"))
        row.setTag:Show()
        return
    end
    if not setRow.state then return end   -- nothing to buy of this one
    if setRow.short and not entry.active then
        row.setTag:SetText(L.Format("Only %d Up", setRow.buy or 0))
        row.setTag:SetTextColor(Theme.Unpack("loss"))
        row.setTag:Show()
        return
    end
    local button = entry.active and row.setActGold or row.setAct
    local quoted = setRow.state == "quoted"
    button:SetText(quoted and L["Confirm"] or L["Buy"])
    -- Waiting on the game: the button rests until it answers.
    button:SetEnabledState(setRow.state == "todo" or quoted)
    button:Show()
end

function View:PressSet(row)
    local data = row.data
    if data and data.kind == "setitem" and ns.ListSets then ns.ListSets:Press(data.index) end
end

local function ShowTooltip(row, entry)
    if entry.kind == "item" then
        Widgets.ShowItemTooltip(row, "ANCHOR_LEFT", entry.itemID)
    elseif entry.kind == "list" then
        GameTooltip:SetOwner(row, "ANCHOR_LEFT")
        GameTooltip:SetText(entry.name)
        if entry.linked then
            GameTooltip:AddLine(L["From your other account. It changes when theirs does."], 1, 1, 1, true)
        elseif entry.auto then
            GameTooltip:AddLine(L["What your craft queue still needs. It changes with the queue."], 1, 1, 1, true)
        end
        if entry.unpriced > 0 then
            GameTooltip:AddLine(L.Format("%d without a price yet.", entry.unpriced), 0.6, 0.6, 0.6, true)
        end
        GameTooltip:AddLine(entry.open and L["Click to close it."] or L["Click to open it."], 0.78, 0.64, 0.30)
        GameTooltip:Show()
    end
end

--------------------------------------------------------------------------------
-- The List Name: row and the Add Item: row
--------------------------------------------------------------------------------

local NAME_LEFT = 10

-- What each box shows while it is empty.
local HINTS = {
    add = L["Type a name, or Shift-click an item"],
    copy = L["Press Ctrl+C to copy, then Escape"],
    paste = L["Paste a copied list here"],
}

--- Set what the List Name: row does: new, rename, copy or paste, or nil to
--- put it away. key is the list it acts on, where it needs one.
function View:SetMode(mode, key)
    self.mode, self.modeKey = mode, key
    local box = self.nameBox
    if not box then return end
    box.edit:SetText("")
    if mode == "rename" then
        local list = Lists():Get(key)
        box.edit:SetText(list and list.name or "")
    elseif mode == "copy" then
        box.edit:SetText(Lists():Export(key) or "")
    end
    if not mode then box.edit:ClearFocus() end
    -- A click on a button leaves an amount box with the keyboard, and the
    -- rows are never redrawn under one: let it go first (what was typed is
    -- kept, as when it loses the keyboard any other way).
    for _, row in ipairs(self.list and self.list.rows or {}) do
        if Typing(row) then
            local boxes = { row.want }
            for _, name in ipairs({ "spend", "maxPay" }) do
                local set = rawget(row, name)
                for _, money in ipairs(set and set.boxes or {}) do boxes[#boxes + 1] = money end
            end
            for _, b in ipairs(boxes) do
                local edit = b.editBox
                if edit and edit.HasFocus and edit:HasFocus() then edit:ClearFocus() end
            end
        end
    end
    -- The row is drawn now, so the box is there to type in.
    self:Refresh(true)
    self:LayName()
    if mode then
        box.edit:SetFocus()
        if mode == "copy" or mode == "rename" then box.edit:HighlightText() end
    end
end

--- Lay out the List Name: row for what it does now.
function View:LayName()
    local holder = self.nameHolder
    if not holder then return end
    local mode = self.mode
    local box, make = self.nameBox, self.make
    -- Paste and Copy hold a list's copy line, not a name.
    local named = mode == "new" or mode == "rename"
    self.nameLabel:SetShown(named)
    make:SetShown(mode ~= nil and mode ~= "copy")
    local word = mode == "new" and L["Make List"] or L["Save"]
    make:SetText(word)
    -- Only as wide as the word it shows, so the box keeps its room.
    make:SetWidth(FitWidth({ word }, 50, 16))
    box:ClearAllPoints()
    if named then
        box:SetPoint("LEFT", self.nameLabel, "RIGHT", 6, 0)
    else
        box:SetPoint("LEFT", holder, "LEFT", NAME_LEFT, 0)
    end
    box:SetPoint("RIGHT", mode == "copy" and self.cancel or make, "LEFT", -6, 0)
    box.hint:SetText(mode and HINTS[mode] or "")
    box.hint:SetShown(HINTS[mode or ""] ~= nil and (box.edit:GetText() or "") == "")
end

--- Put a row's holder (the List Name: or Add Item: parts) on the list row
--- that shows it. One set of parts, moved from row to row as the list
--- scrolls or grows; the box keeps what was typed.
function View:Attach(which, row)
    local holder = self[which .. "Holder"]
    if not holder then return end
    local held = self[which .. "Row"]
    if held ~= row then
        if held then rawset(held, "holds" .. which, nil) end
        self[which .. "Row"] = row
        rawset(row, "holds" .. which, true)
        holder:SetParent(row)
        holder:ClearAllPoints()
        holder:SetAllPoints(row)
        if holder.SetFrameLevel and row.GetFrameLevel then
            holder:SetFrameLevel((row:GetFrameLevel() or 0) + 5)
        end
    end
    holder:Show()
end

--- A row now shows something else: what it held is put away, unless
--- another row takes it in the same redraw.
function View:Release(row)
    for _, which in ipairs({ "name", "add" }) do
        if rawget(row, "holds" .. which) then
            rawset(row, "holds" .. which, nil)
            if self[which .. "Row"] == row then self[which .. "Row"] = nil end
            local function Check()
                if self[which .. "Row"] then return end
                local holder = self[which .. "Holder"]
                if holder then holder:Hide() end
                if which == "add" then self:ClearSuggestions() end
            end
            if C_Timer and C_Timer.After then C_Timer.After(0, Check) else Check() end
        end
    end
end

--- After a redraw: a holder left on a row the list no longer uses (one past
--- the end, hidden without being drawn again) is let go.
function View:CheckHolders()
    for _, which in ipairs({ "name", "add" }) do
        local row = self[which .. "Row"]
        local data = row and rawget(row, "data")
        if row and not (data and data.kind == which) then self:Release(row) end
    end
end

--- Make List, Save, or Enter in the List Name: row.
function View:SubmitName()
    local text = self.nameBox and self.nameBox.edit:GetText() or ""
    local mode, key = self.mode, self.modeKey
    local ok, why, index

    if mode == "new" then
        index, why = Lists():Make(text)
        ok = index ~= nil
    elseif mode == "rename" then
        ok, why = Lists():Rename(key, text)
    elseif mode == "paste" then
        index, why = Lists():Import(text)
        ok = index ~= nil
    elseif mode == "copy" then
        ok = true
    end

    if not ok then
        if why then ns.Print(why) end
        return
    end
    if index then
        self.open, self.armed, self.step = index, nil, nil
    end
    self.nameBox.edit:ClearFocus()
    self:SetMode(nil)
    -- A new list opens with the keyboard in Add Item.
    if mode == "new" and self.addRow then
        self.addBox.edit:SetFocus()
    end
end

--- Add, or Enter in the Add Item: row: put what was typed on the open list.
function View:SubmitAdd()
    local box = self.addBox
    local key = self.open
    if not (box and type(key) == "number" and Lists():Get(key)) then return end
    local text = box.edit:GetText() or ""
    local id, count
    local picked = self.suggestions and self.suggestions[self.pick or 0]
    if picked then
        id = picked.id
        count = select(2, View.SplitCount(text))
    else
        id, count = View.ParseAdd(text)
    end
    if not id then
        ns.Print(L["No item by that name yet. Shift-click it, or hover over it once and try again."])
        return
    end
    local ok, why = Lists():Add(key, id, count)
    if ok then box.edit:SetText("") elseif why then ns.Print(why) end
    self:ClearSuggestions()
    self:Refresh(true)
    -- The row moves down as the list grows: keep the keyboard in the box.
    if ok and self.addRow then box.edit:SetFocus() end
end

--- The name part and how many of what was typed: "Peacebloom 40" and
--- "40 Peacebloom" both give "Peacebloom", 40; anything else is all name.
function View.SplitCount(text)
    if type(text) ~= "string" then return "", 1 end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    local name, count = text:match("^(.-)%s+[xX%*]?(%d+)$")
    if name and name ~= "" then return name, tonumber(count) end
    count, name = text:match("^(%d+)%s*[xX%*]?%s+(.+)$")
    if name then return name, tonumber(count) end
    return text, 1
end

--- An item from the text typed, with how many: "Peacebloom 40", "40
--- Peacebloom", a link, an item ID, or part of a name in any case ("linen
--- 20"), which takes the best of the names the box suggests.
function View.ParseAdd(text)
    if type(text) ~= "string" then return nil end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    local id = Lists().ResolveItem(text)
    if id then return id, 1 end
    local name, count = View.SplitCount(text)
    if name ~= text then
        id = Lists().ResolveItem(name)
        if id then return id, count end
    end
    local best = Lists():Suggest(name, 1)[1]
    if best then return best.id, count end
    return nil
end

--- True while the player is typing in a chat box, where a Shift-click
--- links the item in chat and must stay that way.
local function ChatOpen()
    local util = _G.ChatFrameUtil
    local get = (type(util) == "table" and type(util.GetActiveWindow) == "function" and util.GetActiveWindow)
        or _G.ChatEdit_GetActiveWindow
    if type(get) ~= "function" then return false end
    local ok, box = pcall(get)
    return ok and box ~= nil and box ~= false
end

--- True while the Lists view is on screen with a list of your own open to
--- add to.
function View:Adding()
    if not (self.shown and self.addBox) or type(self.open) ~= "number" then return false end
    if self.list and self.list.IsVisible and not self.list:IsVisible() then return false end
    return Lists():Get(self.open) ~= nil
end

--- A Shift-click on an item while a list is open puts it on that list: from
--- the bags, a chat link, the auction house's own list or any item the addon
--- shows (Widgets.ItemShiftClick). Not while a chat box is being typed in,
--- unless the list's Add Item: box has the keyboard, and never while a
--- list's name is typed. From the addon's own rows
--- (`fromAddon`) an item already on the list is left to its usual click, so a
--- Shift-click on the list's own rows still searches.
-- @return true when the item was taken
function View:TakeItem(itemID, fromAddon)
    if not self:Adding() then return false end
    itemID = tonumber(itemID)
    if not itemID then return false end
    local key = self.open
    -- Typing a list's name: the click is not for the open list.
    local naming = self.nameBox and self.nameBox.edit
    if naming and naming.HasFocus and naming:HasFocus() then return false end
    local edit = self.addBox.edit
    local typing = edit.HasFocus and edit:HasFocus()
    if not typing then
        if ChatOpen() then return false end
        if fromAddon then
            for _, line in ipairs(Lists():Lines(key)) do
                if line.itemID == itemID then return false end
            end
        end
    end

    local now = GetTime()
    local last = self.lastTaken
    if last and last.id == itemID and now - last.at < SAME_CLICK then return true end
    self.lastTaken = { id = itemID, at = now }

    local ok, why = Lists():Add(key, itemID, 1)
    if ok then
        local list = Lists():Get(key)
        ns.Print(L.Format("Added %s to %s.", Util.GetItemLabel(itemID), list and list.name or ""))
    elseif why then
        ns.Print(why)
    end
    self:Refresh(true)
    return true
end

local function TakeLink(link)
    if not (IsShiftKeyDown and IsShiftKeyDown()) then return end
    local ok, id = pcall(function() return tonumber(link:match("item:(%d+)")) end)
    if ok and id then View:TakeItem(id) end
end

--- Listens after the game's own Shift-click handling, never instead of it:
--- the bags and chat links go through HandleModifiedItemClick, and some of
--- the game's lists put a link straight into chat.
function View:HookShiftClick()
    if self.hooked or type(hooksecurefunc) ~= "function" then return end
    self.hooked = true
    if type(_G.HandleModifiedItemClick) == "function" then
        hooksecurefunc("HandleModifiedItemClick", TakeLink)
    end
    if type(_G.ChatEdit_InsertLink) == "function" then
        hooksecurefunc("ChatEdit_InsertLink", TakeLink)
    end
    local util = _G.ChatFrameUtil
    if type(util) == "table" and type(util.InsertLink) == "function" then
        hooksecurefunc(util, "InsertLink", TakeLink)
    end
end

--------------------------------------------------------------------------------
-- Names under the fingers
--------------------------------------------------------------------------------

--- Look the typed words up a moment after the last key.
function View:SuggestSoon()
    self.suggestToken = (self.suggestToken or 0) + 1
    local token = self.suggestToken
    local function Run()
        if token == View.suggestToken then View:UpdateSuggestions() end
    end
    if C_Timer and C_Timer.After then C_Timer.After(SUGGEST_DELAY, Run) else Run() end
end

function View:ClearSuggestions()
    self.suggestions, self.pick = nil, nil
    if self.suggest then self.suggest:Hide() end
end

function View:UpdateSuggestions()
    if not (self.addBox and self:Adding() and self.addRow) then return self:ClearSuggestions() end
    local text = self.addBox.edit:GetText() or ""
    local name = View.SplitCount(text)
    if name == "" or name:find("|H", 1, true) or name:match("^%d+$") then return self:ClearSuggestions() end

    -- The index may still be on its way: look again when it is in.
    Lists():BuildNames(function() View:UpdateSuggestions() end)
    local found = Lists():Suggest(name)
    if #found == 0 then return self:ClearSuggestions() end

    self.suggestions, self.pick = found, nil
    self:DrawSuggestions()
end

function View:DrawSuggestions()
    local pop = self.suggest
    if not pop then return end
    local found = self.suggestions or {}
    pop:SetHeight(#found * SUGGEST_ROW + 4)
    pop.list:SetData(found)
    pop:Show()
end

--- Up and Down walk the names; nothing picked means Enter takes the best.
function View:MovePick(step)
    local found = self.suggestions
    if not found or #found == 0 then return end
    local pick = (self.pick or 0) + step
    if pick < 1 then pick = #found elseif pick > #found then pick = 1 end
    self.pick = pick
    self:DrawSuggestions()
end

--- Put a suggestion on the open list, keeping a count typed with the name.
function View:TakeSuggestion(entry)
    if not (entry and self:Adding()) then return end
    local _, count = View.SplitCount(self.addBox.edit:GetText() or "")
    local ok, why = Lists():Add(self.open, entry.id, count)
    if ok then self.addBox.edit:SetText("") elseif why then ns.Print(why) end
    self:ClearSuggestions()
    self:Refresh(true)
end

local function BuildSuggest(body, box)
    local pop = Theme.CreatePanel(body, "glass", "accent")
    -- Under the box, over the rows below it.
    pop:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
    pop:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -2)
    pop:SetHeight(SUGGEST_ROW)
    if pop.SetFrameLevel and body.GetFrameLevel then pop:SetFrameLevel((body:GetFrameLevel() or 0) + 30) end
    pop:Hide()

    local list = Widgets.CreateScrollList(pop, {
        rowHeight = SUGGEST_ROW,
        createRow = function(row)
            row.icon = Theme.CreateItemIcon(row, 14)
            row.icon:SetPoint("LEFT", 6, 0)
            row.name = Theme.CreateLabel(row, "small", "text")
            row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
            row.name:SetPoint("RIGHT", -6, 0)
            row.name:SetWordWrap(false)
        end,
        updateRow = function(row, entry)
            Theme.SetItemIcon(row.icon, entry.id)
            row.name:SetText(entry.name)
            local r, g, b = Util.GetItemQualityColor(entry.id)
            if r then row.name:SetTextColor(r, g, b) else row.name:SetTextColor(Theme.Unpack("text")) end
        end,
        isSelected = function(entry)
            local picked = View.suggestions and View.suggestions[View.pick or 0]
            return picked == entry
        end,
        searchItem = function() return nil end,
        onEnter = function(row, entry) Widgets.ShowItemTooltip(row, "ANCHOR_RIGHT", entry.id) end,
        onLeave = function() GameTooltip:Hide() end,
        onClick = function(entry) View:TakeSuggestion(entry) end,
    })
    list:SetPoint("TOPLEFT", 2, -2)
    list:SetPoint("BOTTOMRIGHT", -2, 2)
    pop.list = list
    return pop
end

--------------------------------------------------------------------------------
-- Building and drawing
--------------------------------------------------------------------------------

--- A box to type in, with a dim hint while it is empty.
local function MakeBox(parent)
    local box = Theme.CreatePanel(parent, "row") -- house-ok: a typing well, not a list row (as before)
    box:SetHeight(22)
    if Theme.Recess then Theme.Recess(box) end
    local edit = CreateFrame("EditBox", nil, box)
    edit:SetPoint("TOPLEFT", 6, 0)
    edit:SetPoint("BOTTOMRIGHT", -6, 0)
    edit:SetAutoFocus(false)
    edit:SetFont(Theme.FONT, Theme.sizes.small, "")
    edit:SetTextColor(Theme.Unpack("text"))
    if ns.GlassLook and ns.GlassLook.ShadeWords then ns.GlassLook.ShadeWords(edit) end
    edit:SetMaxLetters(4000)
    local hint = Theme.CreateLabel(box, "small", "dim")
    hint:SetPoint("LEFT", 6, 0)
    hint:SetPoint("RIGHT", -6, 0)
    hint:SetWordWrap(false)
    box.edit, box.hint = edit, hint
    return box
end

--- The List Name: row's parts: the label, the box, Make List (or Save) and
--- Cancel. They sit on whichever list row shows it (View:Attach).
function View:BuildNameRow(body)
    local holder = CreateFrame("Frame", nil, body)
    holder:Hide()
    -- Nearer the edge than the rows under it: German and French need the room.
    local label = Theme.CreateLabel(holder, "small", "accent")
    label:SetPoint("LEFT", holder, "LEFT", NAME_LEFT, 0)
    label:SetText(L["List Name:"])
    local cancel = Widgets.CreateButton(holder, L["Cancel"], function() View:SetMode(nil) end,
        { width = FitWidth({ L["Cancel"] }, 56, 16), height = 22 })
    cancel:SetPoint("RIGHT", holder, "RIGHT", -6, 0)
    local make = Widgets.CreateButton(holder, L["Make List"], function() View:SubmitName() end,
        { width = FitWidth({ L["Make List"] }, 50), height = 22 })
    make:SetPoint("RIGHT", cancel, "LEFT", -6, 0)
    local box = MakeBox(holder)
    local edit = box.edit
    edit:SetScript("OnTextChanged", function(self)
        box.hint:SetShown(HINTS[View.mode or ""] ~= nil and (self:GetText() or "") == "")
    end)
    edit:SetScript("OnEnterPressed", function() View:SubmitName() end)
    edit:SetScript("OnEscapePressed", function() View:SetMode(nil) end)
    self.nameHolder, self.nameLabel, self.nameBox = holder, label, box
    self.make, self.cancel = make, cancel
end

--- The Add Item: row's parts: the label, the box with names under it, and
--- Add. They sit on the open list's Add Item: row (View:Attach).
function View:BuildAddRow(body)
    local holder = CreateFrame("Frame", nil, body)
    holder:Hide()
    local label = Theme.CreateLabel(holder, "small", "accent")
    label:SetPoint("LEFT", holder, "LEFT", 22, 0)
    label:SetText(L["Add Item:"])
    local add = Widgets.CreateButton(holder, L["Add"], function() View:SubmitAdd() end,
        { width = FitWidth({ L["Add"] }, 50), height = 22 })
    add:SetPoint("RIGHT", holder, "RIGHT", -6, 0)
    local box = MakeBox(holder)
    box:SetPoint("LEFT", label, "RIGHT", 8, 0)
    box:SetPoint("RIGHT", add, "LEFT", -6, 0)
    box.hint:SetText(HINTS.add)
    local edit = box.edit
    edit:SetScript("OnTextChanged", function(self, userInput)
        box.hint:SetShown((self:GetText() or "") == "")
        if userInput then View.pick = nil end
        View:SuggestSoon()
    end)
    edit:SetScript("OnEditFocusGained", function() Lists():BuildNames() end)
    edit:SetScript("OnEditFocusLost", function()
        -- A click on a name lands after the box lets go of the keyboard.
        if C_Timer and C_Timer.After then
            C_Timer.After(0.2, function()
                if not (edit.HasFocus and edit:HasFocus()) then View:ClearSuggestions() end
            end)
        end
    end)
    edit:SetScript("OnArrowPressed", function(_, key)
        if key == "UP" then View:MovePick(-1) elseif key == "DOWN" then View:MovePick(1) end
    end)
    edit:SetScript("OnTabPressed", function()
        local best = View.suggestions and (View.suggestions[View.pick or 0] or View.suggestions[1])
        if best then
            local _, count = View.SplitCount(edit:GetText() or "")
            edit:SetText(count > 1 and ("%s %d"):format(best.name, count) or best.name)
            edit:SetCursorPosition(#(edit:GetText() or ""))
        end
    end)
    edit:SetScript("OnEnterPressed", function() View:SubmitAdd() end)
    edit:SetScript("OnEscapePressed", function(self)
        if View.suggestions then return View:ClearSuggestions() end
        self:SetText("")
        self:ClearFocus()
    end)
    holder:SetScript("OnHide", function() View:ClearSuggestions() end)
    self.addHolder, self.addLabel, self.addBox, self.addButton = holder, label, box, add
    self.suggest = BuildSuggest(body, box)
end

--- Make the view inside the drawer. topAnchor is the frame the list hangs
--- under; New List and Paste a List sit above it, at the right.
function View:Build(body, frame, topAnchor, opts)
    if self.list then return self:Place(body, frame, topAnchor, opts) end
    opts = opts or {}

    local list = Widgets.CreateScrollList(body, {
        rowHeight = ROW_HEIGHT,
        createRow = CreateRow,
        updateRow = function(row, entry, index)
            UpdateRow(row, entry, index)
            local spot = rawget(row, "priceSpot")
            if spot then spot:Follow() end
        end,
        onEnter = ShowTooltip,
        onLeave = function() GameTooltip:Hide() end,
        isSelected = function(entry)
            return (entry.kind == "list" and entry.open) or entry.kind == "name" or entry.active == true
        end,
        onClick = function(entry)
            if entry.kind ~= "list" then return end
            View.open = (View.open ~= entry.key) and entry.key or nil
            View.armed = nil
            View:ClearSuggestions()
            if View.mode then View:SetMode(nil) else View:Refresh(true) end
        end,
    })
    list:Hide()
    self.list = list

    local newList = Widgets.CreateButton(body, L["New List"], function()
        View:SetMode("new")
    end, { width = FitWidth({ L["New List"] }, 80), height = 20 })
    self.newList = newList

    local paste = Widgets.CreateButton(body, L["Paste a List"], function()
        View:SetMode("paste")
    end, { width = FitWidth({ L["Paste a List"] }, 90), height = 20,
        tooltip = L["Makes a new list from a line someone copied with Copy."] })
    self.paste = paste

    self:BuildNameRow(body)
    self:BuildAddRow(body)

    self.parts = { list, newList, paste, self.suggest }
    self:HookShiftClick()
    self:Place(body, frame, topAnchor, opts)
    self:SetShown(false)
end

--- Put the Lists pieces into `frame`: the drawer at the auction house, or
--- the Lists window anywhere else. One set of pieces, moved, never two. The
--- one that held them before is told (`opts.onLeave`) so it can close.
-- @param opts { bottom, placePaste(button), onLeave() }
function View:Place(body, frame, topAnchor, opts)
    if not self.list then return end
    opts = opts or {}
    local before = self.holder
    if before and before.frame ~= frame and before.onLeave then pcall(before.onLeave) end
    self.holder = { frame = frame, onLeave = opts.onLeave }
    self.frame = frame
    for _, part in ipairs(self.parts or {}) do
        if part.SetParent then part:SetParent(body) end
    end
    if self.suggest and self.suggest.SetFrameLevel and body.GetFrameLevel then
        self.suggest:SetFrameLevel((body:GetFrameLevel() or 0) + 30)
    end

    local list = self.list
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", topAnchor, "BOTTOMLEFT", 0, -4)
    list:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, opts.bottom or 49)
    -- New List takes the top right spot; Paste a List sits left of it.
    self.newList:ClearAllPoints()
    if opts.placePaste then
        opts.placePaste(self.newList)
    else
        self.newList:SetPoint("BOTTOMRIGHT", topAnchor, "TOPRIGHT", 0, 3)
    end
    self.paste:ClearAllPoints()
    self.paste:SetPoint("RIGHT", self.newList, "LEFT", -6, 0)
end

--- True when `frame` holds the Lists pieces now.
function View:HeldBy(frame)
    return self.holder ~= nil and self.holder.frame == frame
end

function View:SetShown(on)
    for _, part in ipairs(self.parts or {}) do
        if part == self.suggest then
            if not on then self:ClearSuggestions() end
        else
            part:SetShown(on)
        end
    end
    self.shown = on
end

--- Draw the rows again: at once when forced or a list changed, otherwise at
--- most every REFRESH_SECONDS (the drawer redraws every second).
function View:Refresh(force)
    if not (self.list and self.shown) then return end
    local now = GetTime()
    -- Laid out again only when the lists, the bags, a price or the queue
    -- moved, and at least every RESTATE_SECONDS for anything else (mail,
    -- another character's bags): every list's lines are worked out each time.
    local version = table.concat({ tostring(Lists().version),
        tostring(ns.Inventory and ns.Inventory.changes or 0),
        tostring(ns.Prices and ns.Prices.changes or 0),
        tostring(ns.Queue and ns.Queue.version or 0),
        tostring(ns.Vendor and ns.Vendor.isMerchantOpen or false),
        tostring(AtAuctionHouse()), tostring(self.mode) }, ":")
    if not force and self.drawnAt then
        local since = now - self.drawnAt
        if since < REFRESH_SECONDS then return end
        if self.drawnVersion == version and since < RESTATE_SECONDS then return end
    end
    -- Never under a box being typed in: rows are reused, and the number would
    -- land on another item.
    for _, row in ipairs(self.list.rows or {}) do
        if Typing(row) then return end
    end
    self.drawnVersion, self.drawnAt = version, now

    if self.open ~= nil and not StillThere(self.open) then self.open = nil end
    local entries = self:Entries()
    self.entries = entries
    self.list:SetData(entries)
    self:CheckHolders()
end

--- Item data arrived: names drawn before it get their rarity colour, the
--- rows on screen drawn again once for a burst, only while one waits.
function View:OnItemInfo()
    if self.itemRedrawQueued or not self.waiting then return end
    if not (self.list and self.shown) then return end
    self.itemRedrawQueued = true
    C_Timer.After(0.2, function()
        View.itemRedrawQueued = false
        if not (View.list and View.shown) then return end
        -- Never under a box being typed in (View:Refresh's rule).
        for _, row in ipairs(View.list.rows or {}) do
            if Typing(row) then return end
        end
        View.waiting = false
        View.list:Refresh()
    end)
end

if ns.RegisterEvent then
    ns.RegisterEvent(View, "GET_ITEM_INFO_RECEIVED", function() View:OnItemInfo() end)
end

--- What the drawer's summary line says on Lists.
function View:Summary()
    local count = #Lists():Readable()
    -- None yet: the list itself says what to do, and the line stays empty
    -- so it never wraps under New List and Paste a List.
    if count == 0 then return "" end
    return count == 1 and L["1 list of your own"] or L.Format("%d lists of your own", count)
end

-- The Lists window: the same lists, away from the auction house (a player's
-- report, 2026-11-28: they could only be changed with it open). It borrows
-- the drawer's pieces (View:Place) and gives them back when the drawer's
-- Lists tab is picked, closing as it does. Searching still needs the
-- auction house, and says so.
local WINDOW_WIDTH, WINDOW_HEIGHT = 400, 520
local WINDOW_TOP = 62
local WINDOW_NAME = "BlackthornesTSLists"

function View:BuildWindow()
    if self.window then return self.window end
    local frame = CreateFrame("Frame", WINDOW_NAME, UIParent)
    frame:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    frame:SetFrameStrata("HIGH")
    -- The Tradeskills window is HIGH too and comes to the front when
    -- clicked, so a click on its Lists button left this window behind it
    -- (the owner, 2026-11-28). Come to the front when clicked as well, and
    -- when opened (View:OpenWindow).
    if frame.SetToplevel then frame:SetToplevel(true) end
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetPoint("CENTER")
    frame:Hide()

    if Theme.Fill then Theme.Fill(frame, "window") end
    if ns.Titanforged and ns.Titanforged.Dress then
        ns.Titanforged:Dress(frame, { title = L["Shopping lists"], close = function() View:CloseWindow() end })
    elseif Theme.AddGameOutline then
        Theme.AddGameOutline(frame, { style = "dialog", color = "natural" })
    end
    if Theme.Halo then Theme.Halo(frame, 10, 0.10) end
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, WINDOW_NAME) end

    local summary = Theme.CreateLabel(frame, "small", "muted")
    summary:SetPoint("TOPLEFT", 14, -(WINDOW_TOP - 18))
    summary:SetPoint("RIGHT", frame, "RIGHT", -110, 0)
    frame.summary = summary

    local top = CreateFrame("Frame", nil, frame)
    top:SetPoint("TOPLEFT", 14, -WINDOW_TOP)
    top:SetPoint("TOPRIGHT", -14, -WINDOW_TOP)
    top:SetHeight(1)
    frame.top = top

    -- The drawer redraws its view every second; this window does the same
    -- for its own, only while shown. View:Refresh skips what didn't move.
    local since = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 1 then return end
        since = 0
        if View:HeldBy(frame) then
            summary:SetText(View:Summary())
            View:Refresh()
        end
    end)
    frame:SetScript("OnHide", function()
        if View:HeldBy(frame) then View:SetShown(false) end
        if ns.ListRulesUI and ns.ListRulesUI.Hide then pcall(ns.ListRulesUI.Hide, ns.ListRulesUI) end
    end)

    if ns.SharedWindow and ns.SharedWindow.KeepSpot then ns.SharedWindow.KeepSpot(frame, "ts.lists") end
    self.window = frame
    return frame
end

--- Open the lists anywhere. At the auction house, the drawer's Lists tab.
function View:OpenWindow()
    local panel = ns.PostPanel
    if ns.Scanner and ns.Scanner.isAuctionHouseOpen and panel and panel.IsShown
            and panel:IsShown() and panel.SetView then
        panel:SetView("lists")
        return
    end
    local frame = self:BuildWindow()
    self:Build(frame, frame, frame.top, { bottom = 16, onLeave = function() View:CloseWindow() end })
    -- The summary stops short of Paste a List and New List.
    frame.summary:SetPoint("RIGHT", self.paste, "LEFT", -8, 0)
    frame:Show()
    if frame.Raise then pcall(frame.Raise, frame) end
    if ns.Titanforged and ns.Titanforged.Opened then pcall(ns.Titanforged.Opened, ns.Titanforged, frame) end
    self:SetShown(true)
    frame.summary:SetText(self:Summary())
    self:Refresh(true)
end

function View:CloseWindow()
    if self.window then self.window:Hide() end
end

function View:ToggleWindow()
    if self.window and self.window:IsShown() then return self:CloseWindow() end
    self:OpenWindow()
end

if ns.RegisterCommand then
    ns.RegisterCommand("lists", L["open your shopping lists"], function() View:ToggleWindow() end)
end
