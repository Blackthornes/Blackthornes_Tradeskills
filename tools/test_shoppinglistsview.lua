-- The drawer's Lists view (UI/ShoppingListsView.lua), driven as a player would.
--
-- What must hold:
--   1. The craft queue's list is first, then the player's, and only the open
--      one shows its tools and items.
--   2. New List opens a List Name: row at the top; Make List (or Enter)
--      makes the list and opens it with the keyboard in its Add Item: row,
--      which sits under the items. Rename and Copy use the same row in place
--      of the list's name, Paste a List at the top; Cancel puts it away
--      (the owner's yes on the mockup, 2026-12-08).
--   2b. At the auction house the open list has one wide Search All under
--      its name, and it is the only bronze button; the list rows have no
--      Search of their own. Away from it, no Search All and no item Search.
--   3. Delete takes a second click, and nothing else deletes.
--   4. A list's Search steps through its items when the game can only look
--      for one at a time.
--   5. After a buy from a list's search, the results look again for only
--      what is still needed, and stop once another search took them over.
--   6. Away from the auction house the Lists window shows the same lists and
--      changes them; the drawer's Lists tab takes them back and it closes
--      (a player's report, 2026-11-28: lists only changed at the AH).
--   7. The Lists window opens on top of the Tradeskills window, whose Lists
--      button opened it (the owner, 2026-11-28: it opened behind). Both are
--      HIGH, and the main window comes to the front when clicked.

local function noop() end

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
ns.Debug, ns.Warn = noop, noop
local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })
ns.COLORS = { accent = "ffc8a44d", muted = "ff7a8089", profit = "ff4fd18b" }

-- Other suites run first in the same Lua and may leave these behind.
C_Timer, hooksecurefunc = nil, nil

local clock = 100
GetTime = function() return clock end

local function Stub(fields)
    local frame = fields or {}
    frame.shown = frame.shown ~= false
    frame.Show = function(self) self.shown = true end
    frame.Hide = function(self) self.shown = false end
    frame.SetShown = function(self, on) self.shown = on and true or false end
    frame.IsShown = function(self) return self.shown end
    frame.SetText = function(self, text) self.text = text end
    frame.GetText = function(self) return self.text end
    frame.SetFocus = function(self) self.focused = true end
    frame.ClearFocus = function(self) self.focused = false end
    frame.HasFocus = function(self) return self.focused == true end
    frame.SetToplevel = function(self, on) self.toplevel = on end
    frame.raised = 0
    frame.Raise = function(self) self.raised = self.raised + 1 end
    frame.scripts = {}
    frame.SetScript = function(self, name, fn) self.scripts[name] = fn end
    return setmetatable(frame, { __index = function(self, key)
        rawset(self, key, noop)
        return noop
    end })
end

CreateFrame = function() return Stub() end

local functions = {}
ns.Util = {
    HasFunction = function(path) return functions[path] == true end,
    GetItemLabel = function(id) return "[item " .. id .. "]" end,
    FormatMoney = function(c) return tostring(c) end,
    GetItemName = function(id) return "Item " .. id end,
    GetItemQualityColor = function() return 1, 1, 1 end,
}
ns.Theme = {
    FONT = "font", sizes = { small = 11, tiny = 10 },
    CreateLabel = function() return Stub() end,
    CreatePanel = function() return Stub() end,
    CreateItemIcon = function() return Stub() end,
    SetItemIcon = noop,
    Unpack = function() return 1, 1, 1, 1 end,
}
local buttons = {}
ns.Widgets = {
    CreateButton = function(_, text, onClick, opts)
        local button = Stub({ text = text, click = onClick, primary = opts and opts.primary or false })
        button.enabled = true
        button.SetEnabledState = function(self, on) self.enabled = on and true or false end
        buttons[text] = button
        return button
    end,
    CreateNumberBox = function()
        local box = Stub({ editBox = Stub() })
        box.SetValue = function(self, v) self.value = v end
        return box
    end,
    -- Draws a row per entry, as the game's list does.
    CreateScrollList = function(_, opts)
        local list = Stub({ opts = opts, rows = {} })
        list.SetData = function(self, data)
            self.data = data
            for i, entry in ipairs(data) do
                local row = self.rows[i]
                if not row then
                    row = Stub()
                    opts.createRow(row)
                    self.rows[i] = row
                end
                row.data = entry
                row:Show()
                opts.updateRow(row, entry, i)
            end
            for i = #data + 1, #self.rows do
                self.rows[i].data = nil
                self.rows[i]:Hide()
            end
        end
        return list
    end,
    ShowItemTooltip = noop,
}

local PEACE, SILVER = 2447, 765
ns.Inventory = { GetOwnedCount = function() return 0 end }
ns.Prices = { GetValue = function() return 30 end }
ns.Vendor = { GetUnitPrice = noop, IsLimited = noop, KeepsInStock = function() return false end }
ns.Queue = { GetShoppingList = function() return {} end }
ns.db = {}

local searched = {}
ns.UI = { SearchAuctionHouse = function(_, id) searched[#searched + 1] = id; return true end }
ns.Scanner = { isAuctionHouseOpen = true, SearchWouldCutShort = function(self) return self.isScanning == true end }

assert(loadfile(lfs_cwd .. "/Logic/ShoppingLists.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/ShoppingListsView.lua"))("Blackthornes_TS", ns)
local Lists, View = ns.ShoppingLists, ns.ShoppingListsView

local check = Suite.Check

print("\nshopping lists view")

View:Build(Stub(), Stub(), Stub(), {})
View:SetShown(true)
View:Refresh(true)
local data = View.list.data
local function Kinds()
    local kinds = {}
    for _, e in ipairs(View.list.data) do kinds[#kinds + 1] = e.kind end
    return table.concat(kinds, ",")
end
local function RowOf(kind)
    for _, row in ipairs(View.list.rows) do
        if row.shown and row.data and row.data.kind == kind then return row end
    end
end
check("the craft queue's list comes first, then what to do", Kinds() == "list,note" and data[1].auto
    and RowOf("note").name.text == "Make a list, then add items to it.")
check("no box at the foot: nothing to type in until asked", not View.nameHolder.shown and not View.addHolder.shown)

local function TypeName(text)
    View.nameBox.edit:SetText(text)
    View.nameBox.edit.scripts.OnEnterPressed(View.nameBox.edit)
end
local function TypeAdd(text)
    View.addBox.edit:SetText(text)
    View.addBox.edit.scripts.OnEnterPressed(View.addBox.edit)
end

-- 2. New list, add, rename, copy, paste
buttons["New List"].click()
check("New List opens the List Name: row at the top", View.mode == "new" and Kinds() == "name,list"
    and View.nameHolder.shown and View.nameRow == View.list.rows[1])
check("with the label, Make List and the keyboard in the box", View.nameLabel.shown
    and View.make.shown and View.make.text == "Make List" and View.nameBox.edit.focused)
buttons["Cancel"].click()
check("Cancel puts it away and makes nothing", View.mode == nil and #Lists:Readable() == 0
    and Kinds() == "list,note" and not View.nameHolder.shown)

buttons["New List"].click()
View.nameBox.edit:SetText("Potion herbs")
buttons["Make List"].click()
check("Make List makes the list and opens it", Lists:Get(1).name == "Potion herbs" and View.open == 1
    and View.mode == nil and not View.nameHolder.shown)
check("the open list: Search All, its tools, then Add Item:", Kinds() == "list,list,searchall,tools,add")
check("the keyboard waits in Add Item:", View.addHolder.shown and View.addRow == RowOf("add")
    and View.addBox.edit.focused and not View.nameBox.edit.focused)
check("the box tells what to type", View.addBox.hint.text == "Type a name, or Shift-click an item")
check("Search All is greyed out with nothing to buy", RowOf("searchall").searchAll.enabled == false)

TypeAdd("2447 40")
check("adding by item ID and how many", Lists:Get(1).items[1].id == PEACE and Lists:Get(1).items[1].want == 40)
check("the box is cleared for the next and keeps the keyboard", View.addBox.edit.text == ""
    and View.addBox.edit.focused)
View.addBox.edit:SetText("765")
buttons["Add"].click()
data = View.list.data
check("Add puts it on; the items sit above Add Item:", Kinds() == "list,list,searchall,tools,item,item,add"
    and data[5].itemID == PEACE and data[6].itemID == SILVER)
check("Add Item: moved down with the list", View.addRow == RowOf("add") and View.addRow == View.list.rows[7]
    and View.addHolder.shown)
check("Search All is ready", RowOf("searchall").searchAll.enabled and RowOf("searchall").searchAll.text == "Search All")
check("an unknown item is said, not added", (function() TypeAdd("Nothing here"); return #Lists:Get(1).items == 2 and #printed > 0 end)())

-- A click on New List leaves an amount box with the keyboard in the game,
-- and the rows are never redrawn under one: the row still comes.
RowOf("item").want.editBox:SetFocus()
buttons["New List"].click()
check("New List shows its row while an amount box had the keyboard", Kinds():sub(1, 4) == "name"
    and RowOf("item").want.editBox.focused ~= true and rawget(View.list.rows[5].want.editBox, "focused") == false)
buttons["Cancel"].click()

View:SetMode("rename", 1)
check("Rename shows the row in place of the list's name", Kinds() == "list,name,searchall,tools,item,item,add"
    and View.nameBox.edit.text == "Potion herbs" and View.make.text == "Save" and View.nameLabel.shown)
check("Add Item: stays with the open list", View.addHolder.shown)
TypeName("Herbs")
check("Enter renames it", Lists:Get(1).name == "Herbs" and View.mode == nil
    and Kinds() == "list,list,searchall,tools,item,item,add")

View:SetMode("copy", 1)
local line = View.nameBox.edit.text
check("copy shows the line to copy", line == "BTSlist1:Herbs:2447x40,765x1" and not View.make.shown
    and not View.nameLabel.shown and Kinds():find("name", 1, true))
View.nameBox.edit.scripts.OnEscapePressed(View.nameBox.edit)
check("Escape puts it away", View.mode == nil and not Kinds():find("name", 1, true))
buttons["Paste a List"].click()
check("Paste a List takes its line at the top", View.mode == "paste" and Kinds():sub(1, 4) == "name"
    and not View.nameLabel.shown and View.make.text == "Save")
TypeName(line)
check("paste makes a new list and opens it", Lists:Get(2) and Lists:Get(2).name == "Herbs 2" and View.open == 2)

-- 2b. Search All and the bronze button
check("Search All is the one bronze button; New List and Buy Sets are plain", buttons["Search All"].primary
    and not buttons["New List"].primary and not buttons["Buy Sets"].primary and not buttons["Make List"].primary)
check("a list's own row has no Search", rawget(RowOf("list"), "listSearch") == nil
    and not RowOf("list").searchAll.shown)
check("an item's Search shows at the auction house", RowOf("item").itemSearch.shown)
ns.Scanner.isAuctionHouseOpen = false
View:Refresh(true)
check("away from it: no Search All", not Kinds():find("searchall", 1, true))
check("and no item Search", not RowOf("item").itemSearch.shown)
ns.Scanner.isAuctionHouseOpen = true
View:Refresh(true)

-- In the game a row let go is put away a frame later, so the row that takes
-- the Add Item: parts in the same redraw keeps them shown and typing.
do
    local later = {}
    C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
    local function Flush() local run = later; later = {}; for _, fn in ipairs(run) do fn() end end
    View.addBox.edit:SetFocus()
    TypeAdd("765")
    Lists:Add(2, PEACE, 3)
    View:Refresh(true)
    Flush()
    check("Add Item: follows its row down and stays shown", View.addHolder.shown and View.addRow == RowOf("add")
        and View.addBox.edit.focused)
    View.list.opts.onClick(View.list.data[3])
    Flush()
    check("closing the list puts Add Item: away", View.open == nil and not View.addHolder.shown
        and View.addRow == nil)
    View.list.opts.onClick(View.list.data[3])
    C_Timer = nil
end

-- 3. Delete takes a second click
View:Refresh(true)
local row = Stub({ tools = {} })
View.list.opts.createRow(row)
row.data = { kind = "tools", key = 2 }
row.delete.click()
check("one click arms Delete", Lists:Get(2) ~= nil)
View.list.opts.updateRow(row, row.data)
check("it asks if you are sure", row.delete.text == "Confirm")
clock = clock + 10
row.delete.click()
check("a click after the wait only arms it again", Lists:Get(2) ~= nil)
row.delete.click()
check("the second click deletes", Lists:Get(2) == nil and #Lists:Readable() == 1 and View.open == nil)

-- 4. Search one at a time
View:Refresh(true)
local entry = View.list.data[2]
check("the list row offers its two items", entry.kind == "list" and #entry.searchable == 2)
View:SearchList(entry)
check("first search, then Next", searched[1] == PEACE and View:SearchLabel(entry) == "Next 2/2")
View:SearchList(entry)
check("Next looks for the second and ends", searched[2] == SILVER and View:SearchLabel(entry) == "Search All")

-- The Search All button does the same, reading Next as it goes.
View.list.opts.onClick(View.list.data[2])
local all = RowOf("searchall")
check("an open list's Search All is for that list", all and all.data.list.key == 1)
all.searchAll.click()
View:Refresh(true)
check("Search All reads Next 2/2", searched[3] == PEACE and RowOf("searchall").searchAll.text == "Next 2/2")
RowOf("searchall").searchAll.click()
View:Refresh(true)
check("and Search All again at the end", searched[4] == SILVER and RowOf("searchall").searchAll.text == "Search All")
View.list.opts.onClick(View.list.data[2])

-- All at once, where the game allows it: each item's need goes with it, so
-- the buy box fills (the craft queue list's Search left it at 1, 2026-10-14).
do
    local savedMany, gotIDs, gotCounts = Lists.SearchMany, nil, nil
    Lists.SearchMany = function(_, ids, counts) gotIDs, gotCounts = ids, counts; return true end
    View:SearchList(entry)
    local needs = {}
    for _, line in ipairs(entry.lines) do needs[line.itemID] = line.need end
    check("all at once carries every need", gotIDs and #gotIDs == 2 and gotCounts
        and gotCounts[PEACE] == needs[PEACE] and gotCounts[SILVER] == needs[SILVER]
        and (needs[PEACE] or 0) > 0)
    Lists.SearchMany = savedMany
end

-- Opening a list by its row
View.list.opts.onClick(View.list.data[2])
check("a click opens it", View.open == 1 and Kinds():find("add", 1, true))
View:SetMode("new")
View.list.opts.onClick(View.list.data[3])
check("a click on a list puts the List Name: row away", View.mode == nil and View.open == nil
    and not Kinds():find("name", 1, true) and not Kinds():find("add", 1, true))

-- 5. After a buy, the craft queue's search looks again for what is left
do
    functions["C_AuctionHouse.SearchForItemKeys"] = true
    functions["C_AuctionHouse.MakeItemKey"] = true
    local sent = {}
    C_AuctionHouse = {
        MakeItemKey = function(id) return { itemID = id } end,
        SearchForItemKeys = function(keys) sent[#sent + 1] = keys end,
        SendBrowseQuery = noop, SearchForFavorites = noop,
    }
    hooksecurefunc = function(t, name, post)
        local real = t[name]
        t[name] = function(...) real(...); post(...) end
    end
    ns.AHQueue = { PRIORITY = { urgent = 1 }, Request = function(_, job) job.send() end }
    local timer
    C_Timer = { NewTimer = function(_, fn) timer = { fn = fn, Cancel = function() timer = nil end }; return timer end }
    local wants
    ns.BuyQuantity = { WantMany = function(_, counts) wants = counts end }

    local need = { [PEACE] = 10, [SILVER] = 4 }
    ns.Queue.GetShoppingList = function()
        local out = {}
        for _, id in ipairs({ PEACE, SILVER }) do
            out[#out + 1] = { itemID = id, needed = need[id], shortfall = need[id], have = 0 }
        end
        return out
    end
    View:Refresh(true)
    local queue = View.list.data[1]
    View:SearchList(queue)
    check("the queue's search goes out with both items", #sent == 1 and #sent[1] == 2
        and Lists.lastSearch and Lists.lastSearch.owner == "queue")

    need[PEACE] = 6
    View:OnBought(PEACE, 4)
    check("a buy waits a moment before looking again", timer ~= nil and #sent == 1)
    timer.fn()
    check("part of one bought: no new search, the buy box counts move", #sent == 1 and wants[PEACE] == 6)

    need[PEACE] = 0
    View:OnBought(PEACE, 6)
    timer.fn()
    check("all of one bought: the search goes again without it", #sent == 2 and #sent[2] == 1
        and sent[2][1].itemID == SILVER)

    C_AuctionHouse.SendBrowseQuery({ searchString = "linen" })
    check("the player's own search takes the results over", Lists.lastSearch == nil)
    timer = nil
    View:OnBought(SILVER, 4)
    check("so a buy then searches nothing", timer == nil and #sent == 2)

    View:SearchList(View.list.data[1])
    need[SILVER] = 0
    printed = {}
    View:OnBought(SILVER, 4)
    timer.fn()
    check("the last one bought says so and searches nothing", #sent == 3 and Lists.lastSearch == nil
        and printed[#printed] == "That's everything on the list.")

    -- A list of the player's own counts a buy on its way to the mail
    -- (AHBuys.OwnedWithBuys, written down before the view hears of it), so
    -- the view must not count it again (a bug pass, 2026-12-14: buying some
    -- of what it needed dropped the item while more were still needed).
    View:Refresh(true)
    local own = View.list.data[2]
    View:SearchList(own)
    local before = #sent
    check("a list of your own searches its items", #sent[before] == 2 and Lists.lastSearch.owner == own.key)
    local peaceNeed
    for _, l in ipairs(own.lines) do if l.itemID == PEACE then peaceNeed = l.need end end
    local inMail = {}
    ns.AHBuys = { OwnedWithBuys = function(id) return inMail[id] or 0 end }
    inMail[PEACE] = peaceNeed - 1
    View:OnBought(PEACE, peaceNeed - 1)
    timer.fn()
    check("one short of all: its item stays", #sent == before and Lists.lastSearch ~= nil
        and Lists.lastSearch.owner == own.key)
    inMail[PEACE] = peaceNeed
    View:OnBought(PEACE, 1)
    timer.fn()
    check("all bought: its item drops out though the mail is unread", #sent == before + 1 and #sent[#sent] == 1
        and sent[#sent][1].itemID == SILVER)
    ns.AHBuys = nil
end

-- 6. Away from the auction house
do
    ns.Scanner.isAuctionHouseOpen = false
    local drawer = View.frame
    check("the lists start in the drawer", View:HeldBy(drawer))
    View:SetShown(false)  -- the auction house closed: the drawer hid them

    check("the lists can be opened away from the auction house", type(View.OpenWindow) == "function")
    View:OpenWindow()
    local win = View.window
    -- The stub fires OnHide as the game does.
    local plainHide = win.Hide
    win.Hide = function(self) plainHide(self); if self.scripts.OnHide then self.scripts.OnHide(self) end end
    check("the Lists window opens and holds the lists", win:IsShown() and View:HeldBy(win)
        and View.shown and View.list.shown)
    check("the Lists window comes to the front when clicked", win.toplevel == true)
    check("and opens in front of the window that opened it", (win.raised or 0) >= 1)

    local before = #Lists:All()
    buttons["New List"].click()
    TypeName("Made away")
    check("a list made away from the auction house is kept", #Lists:All() == before + 1
        and Lists:Get(before + 1).name == "Made away")
    TypeAdd("2447 5")
    check("and takes an item", Lists:Get(before + 1).items[1].id == PEACE)
    View:Refresh(true)
    check("the window shows it", View.list.data ~= nil and #View.list.data > 0)

    View:Place(Stub(), drawer, Stub(), {})
    check("the drawer's Lists tab takes them back and the window closes",
        View:HeldBy(drawer) and not win:IsShown())

    local raisedBefore = win.raised or 0
    View:OpenWindow()
    check("opened again it comes to the front again", (win.raised or 0) > raisedBefore)
    check("opened again it holds them again", win:IsShown() and View:HeldBy(win) and View.shown)
    View:ToggleWindow()
    check("closing it puts the lists away", not win:IsShown() and not View.shown)
end

-- 8. Delete goes back to its word when the wait is up, by itself: it read
-- Confirm on, and a click then only asked again.
do
    local later = {}
    C_Timer = { After = function(wait, fn) later[#later + 1] = { wait = wait, fn = fn } end }
    ns.db.shoppingLists = {}
    Lists:Make("First")
    Lists:Make("Second")
    View:SetShown(true)
    View.open = 1
    View:Refresh(true)
    local tools = RowOf("tools")
    tools.delete.click()
    check("Delete asks", tools.delete.text == "Confirm")
    -- The wait of the last click on Delete, among the shorter ones the
    -- redraw asks for.
    local function Wait()
        for i = #later, 1, -1 do if later[i].wait > 1 then return later[i] end end
    end
    local wait = Wait()
    clock = clock + (wait and wait.wait or 0)
    if wait then wait.fn() end
    check("and stops asking by itself", View.armed == nil and RowOf("tools").delete.text == "Delete")

    -- Asked again meanwhile: the first wait leaves the second one be.
    RowOf("tools").delete.click()
    local first = Wait()
    clock = clock + 5
    RowOf("tools").delete.click()
    if first then first.fn() end
    check("an old wait never ends a newer one", View.armed ~= nil)

    -- 9. What was typed in Spend Up To: goes with its list, not its place.
    ns.PriceEditor = { MoneyBoxes = function(_, changed)
        local box = Stub({ boxes = { { editBox = Stub() } } })
        box.Set = function(self, copper) self.copper = copper end
        box.boxes[1].editBox.SetText = function() box.copper = false end
        box.type = function(copper) box.copper = copper; changed(copper) end
        return box
    end }
    local row = Stub()
    View:CreateSetParts(row)
    row.data = { kind = "sets", key = 1 }
    View:ShowSpend(row, row.data)
    row.spend.type(5000)
    View:ShowSpend(row, row.data)
    check("the typed amount stays with the first list", row.spend.copper == 5000)
    Lists:Delete(1)
    View:ShowSpend(row, row.data)
    check("deleted: the next list doesn't take its amount", Lists:Get(1).name == "Second"
        and row.spend.copper == false)
    C_Timer = nil

    -- 10. A number typed on a row that is then handed another item (a scroll,
    -- another list opened) is saved for the item it was typed for, never on
    -- the new one. It was dropped.
    local function TypedBox(changed)
        local box = Stub({ editBox = Stub() })
        box.SetValue = function(self, value, silent)
            local moved = value ~= self.value
            self.value = value
            if moved and not silent then changed(value) end
        end
        box.GetValue = function(self) return self.value end
        box.type = function(value) box.editBox.focused, box.typed = true, value end
        box.editBox.ClearFocus = function(self)
            if not self.focused then return end
            self.focused = false
            box:SetValue(box.typed)
        end
        return box
    end
    local plain = ns.Widgets.CreateNumberBox
    ns.Widgets.CreateNumberBox = function(_, opts) return TypedBox(opts.onChange) end
    ns.PriceEditor.MoneyBoxes = function(_, changed)
        local gold = TypedBox(changed)
        return Stub({ boxes = { gold }, Set = function(_, copper) gold:SetValue(copper, true) end,
            Flush = function() gold.editBox:ClearFocus() end })
    end
    ns.db.shoppingLists = {}
    Lists:Make("First")
    Lists:Make("Second")
    Lists:Add(1, PEACE, 5)
    Lists:Add(1, SILVER, 6)
    Lists:Add(2, SILVER, 7)
    Lists:Readable()
    local item = Stub()
    View.list.opts.createRow(item)
    local function Hand(key, itemID)
        local entry = { kind = "item", key = key, itemID = itemID,
            line = { itemID = itemID, have = 0, need = 1, want = 1 } }
        for _, i in ipairs(Lists:Get(key).items) do
            if i.id == itemID then entry.line.want, entry.line.maxPay = i.want, i.maxPay end
        end
        item.data = entry
        View.list.opts.updateRow(item, entry)
    end
    local function Kept(list, itemID, field)
        for _, i in ipairs(list.items) do if i.id == itemID then return i[field] end end
    end
    local one, two = Lists:Get(1), Lists:Get(2)
    Hand(1, PEACE)
    item.want.type(40)
    Hand(1, SILVER)
    check("scrolled on: the amount is the first item's", Kept(one, PEACE, "want") == 40)
    check("and the new item keeps its own", Kept(one, SILVER, "want") == 6 and item.want.value == 6)
    item.want.type(50)
    Hand(2, SILVER)
    check("another list, the same item: saved on the first list only", Kept(one, SILVER, "want") == 50
        and Kept(two, SILVER, "want") == 7 and item.want.value == 7)
    item.maxPay.boxes[1].type(300)
    Hand(1, SILVER)
    check("Most I'll Pay the same way", Kept(two, SILVER, "maxPay") == 300
        and Kept(one, SILVER, "maxPay") == nil and item.maxPay.boxes[1].value == 0)
    item.want.type(60)
    Lists:Delete(1)
    Hand(1, SILVER)
    check("typed on a list since deleted: the one that moved up is left be",
        Lists:Get(1) == two and Kept(two, SILVER, "want") == 7)
    ns.PriceEditor, ns.Widgets.CreateNumberBox = nil, plain
end
