-- The Tradeskills drawer beside the auction house (UI/PostPanel.lua).
--
-- The owner's mockup (2026-10-13): one drawer the full height of the auction
-- window, Scan and Post Crafted in its header, List all at its foot.
--
-- What must hold:
--   1. Folded, the drawer is its header, so Scan is still in reach.
--   2. The close gem puts it away until the auction house is opened again.
--   3. List all lists the most valuable stack Sell shows, one a click, and
--      says how many are left to list.
--   4. Search all on Buy (2026-10-14) looks up every line the auction house
--      sells at once, with each shortfall, or one a click where the game
--      takes one a search; vendor materials are left out.
--   5. With Crate Shopping List ticked and crates in the bags (2026-11-16),
--      Buy shows a Waylaid Crates group above a Craft Queue group; Search all
--      covers both, adding what both want; folding and sorting a group work.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.Print, ns.Debug, ns.Warn = function() end, function() end, function() end
ns.RegisterEvent = function() return true end

local function Stub(fields)
    local frame = fields or {}
    return setmetatable(frame, { __index = function(self, key)
        local noop = function() end
        rawset(self, key, noop)
        return noop
    end })
end

CreateFrame = function() return Stub() end
C_Timer = { After = function() end }

ns.Theme = {
    sizes = { tiny = 10, small = 11, normal = 12 },
    CreateLabel = function() return Stub() end,
    CreateDivider = function() return Stub() end,
    Unpack = function(key) return key end,
    MeasureText = function(_, text) return #text * 6 end,
}
ns.Widgets = { CreateButton = function() return Stub() end }
ns.Util = { AuctionCut = function() return 0.05 end, GetItemIcon = function() end, FormatMoney = function(c) return tostring(c) end }
ns.COLORS = { accent = "ffffd100" }

local settings = {}
ns.Config = { Get = function(_, key) return settings[key] end, Set = function(_, key, v) settings[key] = v end }
ns.Collapse = { IsCollapsed = function(key) return settings[key] == true end }

local said, requested
ns.Print = function(text) said = text end
ns.Posting = {
    GetNextPostable = function(_, _, lines)
        for _, line in ipairs(lines or {}) do
            if line.unitPrice and not line.atALoss then return line end
        end
    end,
    GetSummary = function(_, _, lines)
        local count = 0
        for _, line in ipairs(lines or {}) do
            if line.unitPrice and not line.atALoss then count = count + 1 end
        end
        return count, 0
    end,
    CanPost = function() return true end,
    Request = function(_, itemID, quantity, price) requested = { itemID, quantity, price } end,
}

assert(loadfile(lfs_cwd .. "/UI/PostPanel.lua"))("Blackthornes_TS", ns)
local PostPanel = ns.PostPanel

local check = Suite.Check

-- 1
local AH = { GetTop = function() return 1091 end, GetBottom = function() return 551 end,
    GetRight = function() return 851 end }
ns.UI = { FindAuctionFrame = function() return AH end }
settings.postPanelCollapsed = false
check("open: the auction window's height", PostPanel:TargetHeight() == 540)
settings.postPanelCollapsed = true
check("folded: the header, Scan strip and all", PostPanel:TargetHeight() == PostPanel.FOLDED_HEIGHT)
check("which is taller than the Scan strip itself", PostPanel.FOLDED_HEIGHT > 44)
settings.postPanelCollapsed = false

-- 2
local shown = true
PostPanel.frame = Stub({
    IsShown = function() return shown end,
    Show = function() shown = true end,
    Hide = function() shown = false end,
})
PostPanel.attached = true
PostPanel:CloseForVisit()
check("the close gem puts the drawer away", shown == false)
PostPanel:Redock()
check("and it stays away while the auction house is open", shown == false)
PostPanel:Hide()
check("leaving the auction house forgets it", PostPanel.closedThisVisit == false)

-- Dragged somewhere by the player: every visit opens it there. It went back
-- to the auction window's edge from the second visit on.
do
    local at
    PostPanel.frame.SetPoint = function(_, _, _, _, x, y) at = x .. "," .. y end
    PostPanel.WatchSideFrames, PostPanel.PlaceBar, PostPanel.Refresh = function() end, function() end, function() end
    local build = PostPanel.Build
    PostPanel.Build = function(self) return self.frame end
    ns.db = { postPanelSpot = { x = 200, y = -50 } }
    PostPanel:Attach()
    check("the first visit opens at the dragged spot", at == "200,-50")
    PostPanel:Attach()
    check("and so does the next", at == "200,-50")
    PostPanel.Build, PostPanel.Refresh, ns.db = build, nil, nil
    PostPanel.WatchSideFrames, PostPanel.PlaceBar = nil, nil
end

-- 3
local button = Stub({ SetText = function(self, text) self.text = text end,
    SetEnabledState = function(self, on) self.enabled = on end })
PostPanel.listAll = button
local lines = {
    { itemID = 7, atALoss = true, unitPrice = 50, postQuantity = 1 },
    { itemID = 8, unitPrice = 900, postQuantity = 3 },
    { itemID = 9, unitPrice = 400, postQuantity = 2 },
}
PostPanel:UpdateListAll(lines)
check("List all counts what it can list", button.text == "List Next (2 left)")
check("and can be clicked", button.enabled == true)

PostPanel.shownLines = lines
PostPanel:ListNext()
check("a click lists the most valuable stack it can", requested and requested[1] == 8 and requested[2] == 3)

-- The hover previews the next stack.
local tip = { lines = {} }
function tip:SetText(text) self.lines = { text } end
function tip:AddLine(text) self.lines[#self.lines + 1] = text end
function tip:AddDoubleLine(left, right) self.lines[#self.lines + 1] = left .. "=" .. right end
local function Has(text)
    for _, line in ipairs(tip.lines) do if line == text then return true end end
    return false
end
ns.Util.GetItemLabel = function(id) return "Item " .. id end
PostPanel.shownLines = lines
PostPanel:UpdateListAll(lines)
check("the hover is drawn", PostPanel.ListNextTooltip(button, tip) == true)
check("it names the next stack", Has("Next to list") and Has("Item 8"))
check("how many at what price", Has("3 at 900 each"))
check("its total", Has("Total=2700"))
check("and what comes after", Has("Then: Item 9 x2"))

-- Still hovered after a click: the hover is drawn again for the next stack,
-- once, and never for a tooltip that belongs to something else.
local entered = 0
button.IsMouseOver = function() return true end
button.GetScript = function(_, name)
    if name == "OnEnter" then return function() entered = entered + 1 end end
end
local owner = button
GameTooltip = { IsOwned = function(_, frame) return frame == owner end }
PostPanel:UpdateListAll(lines)
check("an unchanged next stack leaves the hover alone", entered == 0)
local listed = table.remove(lines, 2)
PostPanel:UpdateListAll(lines)
check("a new next stack draws the hover again", entered == 1)
PostPanel:UpdateListAll(lines)
check("but only once", entered == 1)
owner = nil
table.insert(lines, 2, listed)
PostPanel:UpdateListAll(lines)
check("someone else's tooltip is left alone", entered == 1)
GameTooltip, button.IsMouseOver, button.GetScript = nil, nil, nil

ns.Posting.WouldCheckAll = function() return true end
PostPanel:UpdateListAll(lines)
check("a click that checks prices says so", button.text == "Check Prices (2 to list)")
PostPanel.ListNextTooltip(button, tip)
check("and its hover too", Has("Check prices first"))
tip.lines = {}
PostPanel.ListNextTooltip(button, tip, "Waiting: busy.")
check("a wait goes first", tip.lines[1] == "Waiting: busy.")
ns.Posting.WouldCheckAll = nil
PostPanel:UpdateListAll(lines)
check("back to List Next", button.text == "List Next (2 left)")

PostPanel:UpdateListAll({})
check("nothing to list: no count", button.text == "List Next")
check("no preview with nothing to list", PostPanel.ListNextTooltip(button, tip) == false)
check("and greyed", button.enabled == false)

requested = nil
PostPanel.shownLines = {}
PostPanel:ListNext()
check("a click with nothing to list lists nothing", requested == nil and said ~= nil)

-- 4
local shopping = {
    { itemID = 20, shortfall = 6 },
    { itemID = 21, shortfall = 0 },
    { itemID = 22, shortfall = 4, fromVendor = true },
    { itemID = 23, shortfall = 9, fromVendor = true, vendorLimited = true },
    { itemID = 24, shortfall = 2 },
}
PostPanel.ShoppingLines = function() return shopping end
local search = Stub({ SetText = function(self, text) self.text = text end,
    SetEnabledState = function(self, on) self.enabled = on end })
PostPanel.searchAll = search
PostPanel:UpdateSearchAll()
check("Search all counts what the auction house can sell", search.text == "Search all 3" and search.enabled == true)

local many, single = nil, {}
ns.ShoppingLists = { SearchMany = function(_, ids, counts) many = { ids = ids, counts = counts }; return true end }
ns.UI.SearchAuctionHouse = function(_, id, count) single[#single + 1] = { id, count }; return true end
PostPanel:SearchAll()
check("all at once, vendor-only left out", many and #many.ids == 3 and many.ids[1] == 20
    and many.ids[2] == 23 and many.ids[3] == 24 and #single == 0)
check("each with its shortfall", many.counts[20] == 6 and many.counts[23] == 9 and many.counts[24] == 2)

ns.ShoppingLists.SearchMany = function() return false, "single" end
PostPanel:SearchAll()
check("one a search: the first, then Next", single[1][1] == 20 and single[1][2] == 6 and search.text == "Next 2/3")
PostPanel:SearchAll()
PostPanel:SearchAll()
check("Next walks the rest and ends", #single == 3 and single[3][1] == 24 and search.text == "Search all 3")

shopping = {}
said = nil
PostPanel:SearchAll()
check("nothing to look for: says so", said ~= nil and #single == 3)
PostPanel:UpdateSearchAll()
check("and greyed", search.text == "Search All" and search.enabled == false)

-- 5
local savedGetTime = GetTime
GetTime = function() return 100 end
ns.Util.GetItemName = function(itemID) return ({ [30] = "Linen Cloth", [31] = "Bruiseweed", [20] = "Coarse Thread" })[itemID] end
local crateLines = {
    { kind = "crate", itemID = 30, needed = 80, have = 23, shortfall = 57, estimatedCost = 570 },
    { kind = "crate", itemID = 31, needed = 10, have = 0, shortfall = 10, estimatedCost = 180 },
    { kind = "crate", itemID = 20, needed = 4, have = 0, shortfall = 4, estimatedCost = 40 },
}
ns.MerchantsFavor = { held = {}, CrateShoppingLines = function() return crateLines, 4 end }
shopping = { { itemID = 20, shortfall = 6, estimatedCost = 60 }, { itemID = 24, shortfall = 2, estimatedCost = 20 } }

local data, lines, crates = PostPanel:BuyData()
check("off by default: Buy is the queue's list alone", crates == 0 and data == shopping and not PostPanel.grouped)

settings.crateShoppingList = true
PostPanel.crateAt = nil
data, lines, crates = PostPanel:BuyData()
check("ticked: the crate group comes first", crates == 4 and PostPanel.grouped and data[1].kind == "group"
    and data[1].group == "crates" and data[1].label == "Waylaid Crates: 4" and data[1].total == 790)
check("then its column names and lines", data[2].kind == "heading" and data[3] == crateLines[1])
check("then the craft queue group", data[6].kind == "group" and data[6].label == "Craft Queue:"
    and data[6].total == 80 and data[7].kind == "heading" and data[8] == shopping[1])
check("both groups can be bought", #lines == 5)

-- A crate line's hover says once what a click does.
do
    local tip, said = _G.GameTooltip, 0
    local names = { ns.Widgets.ShowItemTooltip, PostPanel.CanSearch }
    _G.GameTooltip = { AddDoubleLine = function() end, Show = function() end, AddLine = function(_, text)
        if text == "Click to search the auction house" then said = said + 1 end
    end }
    ns.Widgets.ShowItemTooltip = function() end
    PostPanel.CanSearch = function() return true end
    PostPanel.ShowShoppingTooltip({}, crateLines[1])
    check("a crate line's hover names the click once", said == 1)
    _G.GameTooltip, ns.Widgets.ShowItemTooltip, PostPanel.CanSearch = tip, names[1], names[2]
end

many = nil
ns.ShoppingLists.SearchMany = function(_, ids, counts) many = { ids = ids, counts = counts }; return true end
PostPanel:SearchAll()
check("Search all covers both, adding what both want", many and #many.ids == 4
    and many.counts[20] == 10 and many.counts[30] == 57 and many.counts[24] == 2)

PostPanel.Refresh = function() end
PostPanel:SortGroup("crates", "cost")
data = PostPanel:BuyData()
check("COST sorts the group, dearest first", data[3] == crateLines[1] and data[5] == crateLines[3])
PostPanel:SortGroup("crates", "cost")
data = PostPanel:BuyData()
check("a second click turns it round", data[3] == crateLines[3] and data[5] == crateLines[1])
PostPanel:SortGroup("crates", "cost")
PostPanel:SortGroup("crates", "name")
data = PostPanel:BuyData()
check("ITEM sorts A to Z", data[3] == crateLines[2] and data[4] == crateLines[3])
PostPanel.buySort = {}

PostPanel:FoldGroup("crates")
data = PostPanel:BuyData()
check("a folded group is its bar", data[1].folded == true and data[2].kind == "group" and data[2].group == "queue")
PostPanel:FoldGroup("crates")

for _, line in ipairs(crateLines) do line.shortfall = 0 end
data = PostPanel:BuyData()
check("every crate ready: the group says so", data[2].kind == "note"
    and data[2].text == "Every crate in your bags is ready to fill." and data[3].group == "queue")

-- The rows draw each kind without an error.
local function Label() return Stub({ SetText = function(self, text) self.text = text end,
    SetShown = function(self, on) self.shown = on end, Show = function(self) self.shown = true end,
    Hide = function(self) self.shown = false end }) end
local row = Stub({ count = Label(), tag = Label(), name = Label(), icon = Label(), search = Label(),
    bar = Stub(), CreateTexture = function() return Label() end })
CreateFrame = function() return Stub() end
ns.Theme.SetRowName = function(label, text) label:SetText(text) end
ns.Theme.CreateLabel = function() return Label() end
ns.Theme.SetItemIcon = function() end
ns.CraftPanel = { UpdateShoppingRow = function() end, ShoppingLook = function(_, line)
    return { colour = (line.shortfall or 0) > 0 and "loss" or "profit" } end }
PostPanel.grouped = true
check("a group row shows its name", PostPanel.UpdateGroupedRow(row, data[1]) and row.name.text == "Waylaid Crates: 4")
check("a heading row hides the item parts", PostPanel.UpdateGroupedRow(row, { kind = "heading", group = "crates" })
    and row.icon.shown == false and row.search.shown == false)
check("a note row says it", PostPanel.UpdateGroupedRow(row, data[2]) and row.groupParts.note.text
    == "Every crate in your bags is ready to fill.")
check("a line ready shows Have", PostPanel.UpdateGroupedRow(row, crateLines[1]) and row.groupParts.have.shown == true
    and row.count.text == "")
crateLines[2].shortfall = 10
check("a line short shows BUY and COST", PostPanel.UpdateGroupedRow(row, crateLines[2]) and row.count.text == "10"
    and row.groupParts.cost.text == "180" and row.groupParts.have.shown == false)
PostPanel.grouped = false
check("off: drawn as before", PostPanel.UpdateGroupedRow(row, crateLines[2]) == false
    and row.groupParts.cost.shown == false)

crateLines = {}
ns.MerchantsFavor.CrateShoppingLines = function() return crateLines, 0 end
PostPanel.crateAt = nil
data, lines, crates = PostPanel:BuyData()
check("no crates: no group", crates == 0 and data == shopping and not PostPanel.grouped)
settings.crateShoppingList = nil
GetTime = savedGetTime
ns.MerchantsFavor = nil
