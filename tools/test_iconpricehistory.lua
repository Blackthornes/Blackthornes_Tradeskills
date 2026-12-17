-- A click on an item's icon opens its Price History, on the auction house
-- drawer's Sell, Buy and Lists rows (the owner said build it from a mockup,
-- 2026-12-17).
--
-- What must hold:
--   1. Each item row has a spot over its icon, the row's full height from
--      its left edge to where the name starts. Rows with no item (a group's
--      bar, a list's own row) have none.
--   2. Under the mouse the icon gets its gold edge, the row stays lit, and
--      the row's own hover ends with "Click to see its price history". On
--      Buy the row's "Click to search the auction house" leaves while the
--      mouse is on the icon, as the click there does something else.
--   3. A plain click opens the Prices tab on the item, by the row's link so
--      a random suffix opens as itself. On Sell it also picks the row, and a
--      second click keeps it picked.
--   4. Shift-click, Ctrl-click and right-click stay the row's own.
--
-- Walked in the whole addon (tools/fullgame.lua).

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, ok, got)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %s", label, ok and "ok" or ("WRONG" .. (got ~= nil and (", got " .. tostring(got)) or ""))))
end

local HINT = "Click to see its price history"
local SEARCH = "Click to search the auction house"
local LINK = "|cff1eff00|Hitem:1001::::::::18:1485:::1:12722|h[Thing 1 of the Owl]|h|r"

local db, items, slots = Full.Save({ recipes = 20, items = 300 })
local game = Full.New({ db = db, items = items, slots = slots })
local env, ns = game.env, game.ns
assert(#game.loadFailed == 0, game.loadFailed[1])

-- A tooltip that remembers its owner and lines.
local tip = env.GameTooltip
tip.lines = {}
rawset(tip, "SetOwner", function(self, owner) self.owner = owner; self.lines = {} end)
rawset(tip, "IsOwned", function(self, owner) return self.owner == owner end)
rawset(tip, "SetText", function(self, text) self.lines = { tostring(text) } end)
rawset(tip, "AddLine", function(self, text) self.lines[#self.lines + 1] = tostring(text) end)
rawset(tip, "AddDoubleLine", function(self, left) self.lines[#self.lines + 1] = tostring(left) end)
rawset(tip, "Hide", function(self) self.owner = nil; self.lines = {} end)
local function LastLine() return tip.lines[#tip.lines] end
local function Has(text)
    for _, line in ipairs(tip.lines) do if line == text then return true end end
    return false
end

-- Keys held, as the game would answer.
local keys = {}
env.IsShiftKeyDown = function() return keys.shift == true end
env.IsControlKeyDown = function() return keys.ctrl == true end
env.IsModifiedClick = function(kind)
    if kind == "CHATLINK" then return keys.shift == true end
    if kind == "DRESSUP" then return keys.ctrl == true end
    return false
end

game:Login(2)
env.AuctionHouseFrame = game.Stub({ _shown = true, _name = "AuctionHouseFrame" })
game:Fire("AUCTION_HOUSE_SHOW")
game:Frames(120, 0.05)

local Widgets, PostPanel = ns.Widgets, ns.PostPanel
local opened, shifted, tried, kept = {}, {}, {}, {}
ns.PricesUI.ShowItem = function(_, itemID, link) opened[#opened + 1] = { itemID, link } end
Widgets.ItemShiftClick = function(itemID) shifted[#shifted + 1] = itemID; return true end
Widgets.ItemTryOn = function(itemID) tried[#tried + 1] = itemID; return true end
ns.KeepBox = { Open = function(_, line) kept[#kept + 1] = line.itemID end }

local function Enter(frame) frame:GetScript("OnEnter")(frame) end
local function Leave(frame) frame:GetScript("OnLeave")(frame) end
local function Click(frame, button) frame:GetScript("OnClick")(frame, button or "LeftButton") end
local function EdgeShown(spot)
    for _, edge in ipairs(spot.edges) do if not edge:IsShown() then return false end end
    return true
end
local function Width(spot) return spot._w end

--------------------------------------------------------------------------------
print("Sell")
--------------------------------------------------------------------------------

PostPanel.ShownLines = function() return {
    { itemID = 1001, link = LINK, label = "Thing 1", count = 5, postQuantity = 5, maxQuantity = 5,
        unitPrice = 207, priceBasis = "market" },
    { itemID = 1002, label = "Thing 2", count = 3, postQuantity = 3, maxQuantity = 3,
        unitPrice = 214, priceBasis = "market" },
}, 0, 0 end
PostPanel.list:SetHeight(400)
PostPanel:Refresh()

local row = PostPanel.list.rows[1]
local spot = row and row.priceSpot
check("a Sell row has the icon spot", spot ~= nil and row.data.itemID == 1001)
check("it shows with the item's icon", spot and spot:IsShown())
check("it reaches from the row's left edge to the name", spot and Width(spot) == 25, spot and Width(spot))
check("the gold edge is off at rest", spot and not EdgeShown(spot))

Enter(spot)
check("under the mouse the icon has its gold edge", EdgeShown(spot))
check("the row's own hover shows, owned by the row", tip.owner == row and Has("In bags"))
check("its last line says a click opens its price history", LastLine() == HINT, LastLine())
check("with a blank line before it", tip.lines[#tip.lines - 1] == " ", tip.lines[#tip.lines - 1])
check("the row stays lit", row.hoverEdge:IsShown())

Leave(spot)
check("off the icon the edge goes", not EdgeShown(spot))
Enter(row)
check("on the rest of the row the hover has no Price History line", not Has(HINT))
Leave(row)

Click(spot)
check("a click opens Price History on the item", #opened == 1 and opened[1][1] == 1001)
check("by the row's link, so a suffix opens as itself", opened[1] and opened[1][2] == LINK)
check("the click picks the row", PostPanel.picked == 1001 and PostPanel.pickedLink == LINK)
Click(spot)
check("a second click keeps it picked", PostPanel.picked == 1001 and #opened == 2)

keys.shift = true
Click(spot)
keys.shift = false
check("Shift-click stays the row's (links or searches)", #shifted == 1 and shifted[1] == 1001 and #opened == 2)
keys.ctrl = true
Click(spot)
keys.ctrl = false
check("Ctrl-click stays the row's (tries it on)", #tried == 1 and #opened == 2)
Click(spot, "RightButton")
check("right-click stays the row's (Keep on This Character)", #kept == 1 and #opened == 2)

-- Without the Prices tab there is nothing to open, and no spot.
local prices = ns.PricesUI
ns.PricesUI = nil
spot:Follow()
check("no Prices tab, no spot", not spot:IsShown())
ns.PricesUI = prices
spot:Follow()

--------------------------------------------------------------------------------
print("Buy")
--------------------------------------------------------------------------------

local shopping = PostPanel.shoppingList
shopping:SetHeight(400)
PostPanel.CanSearch = function() return true end
shopping:SetData({ { itemID = 1003, shortfall = 4, needed = 4, have = 0 } })
local buyRow = shopping.rows[1]
local buySpot = buyRow and buyRow.priceSpot
check("a Buy row has the icon spot", buySpot ~= nil and buySpot:IsShown())
check("it reaches to where the name starts", buySpot and Width(buySpot) == 25, buySpot and Width(buySpot))

Enter(buyRow)
check("on the row the hover says a click searches", Has(SEARCH))
Leave(buyRow)
Enter(buySpot)
check("on the icon it does not", not Has(SEARCH))
check("and its last line is the Price History one", LastLine() == HINT, LastLine())
check("the icon has its gold edge", EdgeShown(buySpot))
Leave(buySpot)

local before = #opened
Click(buySpot)
check("a click opens Price History on the material", #opened == before + 1 and opened[#opened][1] == 1003)

-- A group's bar on the crate list has no item, so no spot.
PostPanel.grouped = true
shopping:SetData({ { kind = "group", group = "queue", label = "Craft Queue:", total = 0 } })
check("a group's bar has no spot", not buyRow.priceSpot:IsShown())
PostPanel.grouped = nil

--------------------------------------------------------------------------------
print("Lists")
--------------------------------------------------------------------------------

local Lists, View = ns.ShoppingLists, ns.ShoppingListsView
local index = Lists:Make("Potions")
Lists:Add(index, 1004, 20)
PostPanel:SetView("lists")
View.open = index
if View.list then View.list:SetHeight(600) end
View:Refresh(true)

local itemRow, listRow
for _, each in ipairs(View.list and View.list.rows or {}) do
    if each.data and each.data.kind == "item" and each.data.itemID == 1004 then itemRow = each end
    if each.data and each.data.kind == "list" then listRow = each end
end
local listSpot = itemRow and itemRow.priceSpot
check("a list's item row has the icon spot", listSpot ~= nil and listSpot:IsShown())
check("it reaches to where the name starts", listSpot and Width(listSpot) == 40, listSpot and Width(listSpot))
check("a list's own row has none", listRow ~= nil and not listRow.priceSpot:IsShown())
if listSpot then
    Enter(listSpot)
    check("its hover ends with the Price History line", LastLine() == HINT, LastLine())
    Leave(listSpot)
    before = #opened
    Click(listSpot)
    check("a click opens Price History on the item", #opened == before + 1 and opened[#opened][1] == 1004)
end

check("no errors in the game", #game.errors == 0, game.errors[1])

print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(("%d check(s) failed"):format(failed)) end
