-- "Show Percent of Value:" on Blizzard's auction house (UI/PercentOfValue.lua).
--
-- Acts out the player's steps against a fake auction house: open it with
-- the switch off (no numbers), tick it, search (browse rows get numbers in
-- the right colours, an item with no value gets none), scroll (a reused row
-- shows its new item's number), pick a commodity and an item (each price and
-- listing gets its own), hover a number, untick (all go away). Checks that
-- nothing is written into Blizzard's tables and that a burst of updates is
-- one pass.

local saved = {
  CreateFrame = CreateFrame, hooksecurefunc = hooksecurefunc, C_Timer = C_Timer,
  GameTooltip = GameTooltip, AuctionHouseFrame = AuctionHouseFrame, C_Item = C_Item,
}

-- Item 3300 is grey: priced at vendor only, so no number.
C_Item = { GetItemInfo = function(id) return "item", nil, id == 3300 and 0 or 1 end }

local check = Suite.Same

--------------------------------------------------------------------------------
-- The fake client
--------------------------------------------------------------------------------

local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function RunTimers()
  local due = timers
  timers = {}
  for _, fn in ipairs(due) do fn() end
  return #due
end

hooksecurefunc = function(t, method, hook)
  local original = t[method]
  t[method] = function(...)
    local a, b = original(...)
    hook(...)
    return a, b
  end
end

local function Region()
  local r = { shown = true, points = {} }
  function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
  function r:ClearAllPoints() self.points = {} end
  function r:SetSize() end
  function r:SetWidth() end
  function r:Show() self.shown = true end
  function r:Hide() self.shown = false end
  function r:IsVisible() return self.shown end
  return r
end

CreateFrame = function(_, _, parent)
  local f = Region()
  f.parent, f.scripts = parent, {}
  function f:CreateFontString()
    local fs = Region()
    function fs:SetText(t) self.value = t end
    function fs:GetText() return self.value end
    function fs:SetJustifyH(h) self.justifyH = h end
    function fs:GetStringWidth() return 26 end
    return fs
  end
  function f:EnableMouse(on) self.mouse = on end
  function f:SetMouseClickEnabled(on) self.clicks = on end
  function f:SetScript(name, fn) self.scripts[name] = fn end
  return f
end

local tip = {}
GameTooltip = {
  SetOwner = function(_, owner) tip = { owner = owner } end,
  AddDoubleLine = function(_, left, right) tip.left, tip.right = left, right end,
  Show = function() tip.shown = true end,
  Hide = function() tip.shown = false end,
}

-- A Blizzard row: a price cell holding a MoneyDisplay, and its rowData.
-- `room` is how far the coins sit from the cell's right edge.
local function Row(room)
  local row = Region()
  local cell = Region()
  cell.MoneyDisplay = Region()
  function cell:GetLeft() return 10 end
  function cell:GetRight() return 150 end
  function cell.MoneyDisplay:GetRight() return 150 - room end
  row.cells = { cell, Region() }
  return row
end

-- As the game draws a price cell (seen 2026-12-09): the MoneyDisplay
-- frame spans the whole cell, its left at the cell's left, and the coins
-- sit at its right end, each in its own part. Gold is hidden for a price
-- under a gold.
local function GameRow()
  local row = Row(2)
  local money = row.cells[1].MoneyDisplay
  function money:GetLeft() return 10 end
  local function Part(left, right, shown)
    local part = Region()
    part.shown = shown
    function part:GetLeft() return left end
    function part:GetRight() return right end
    return part
  end
  money.GoldDisplay = Part(60, 80, false)
  money.SilverDisplay = Part(105, 120, true)
  money.CopperDisplay = Part(124, 146, true)
  return row
end

local function List(rows)
  local list = Region()
  list.ScrollBox = Region()
  list.updates = 0
  function list.ScrollBox:GetFrames() return rows end
  function list.ScrollBox:Update() list.updates = list.updates + 1 end
  function list:RefreshScrollFrame() self.ScrollBox:Update() end
  function list:HookScript() end
  return list
end

local browseRows = { Row(60), Row(60), Row(60), Row(60) }
local commodityRows = { GameRow(), GameRow() }
local itemRows = { Row(60) }
local browse, commodity, item = List(browseRows), List(commodityRows), List(itemRows)
AuctionHouseFrame = {
  BrowseResultsFrame = { ItemList = browse },
  CommoditiesBuyFrame = { ItemList = commodity },
  ItemBuyFrame = { ItemList = item },
}

-- What Blizzard's tables hold before any pass, to see nothing was added.
local function Keys(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

--------------------------------------------------------------------------------
-- The addon
--------------------------------------------------------------------------------

local settings = {}
local ns = {
  RegisterEvent = function() end,
  COLORS = { profit = "ff4fd18b", loss = "ffe5604f" },
  Config = {
    Get = function(_, key) return settings[key] end,
    Set = function(_, key, value) settings[key] = value end,
  },
  Util = {
    FormatMoney = function(c) return c .. "c" end,
    UnitPriceFromStack = function(_, buyout, quantity) return math.floor(buyout / (quantity or 1)) end,
  },
}
local modules = {}
ns.NewModule = function(name) local m = {} modules[name] = m ns[name] = m return m end

-- Auction Values: Copper Bar 980c, Copper Ore 635c, Copper Rod 144c,
-- Rough Copper Bomb none.
local values = { [3300] = 50, [2840] = 980, [2770] = 635, [6217] = 144 }
ns.ItemTooltip = { AuctionValue = function(_, itemID) return values[itemID], {} end }

assert(loadfile(lfs_cwd .. "/UI/PercentOfValue.lua"))("Blackthornes_TS", ns)
local P = ns.PercentOfValue

-- The numbers themselves.
check("74%", P.Percent(725, 980), 74)
check("no value, no number", P.Percent(725, nil), nil)
check("green under 90", P.ColorKey(89), "profit")
check("white at 90", P.ColorKey(90), nil)
check("white at 110", P.ColorKey(110), nil)
check("red over 110", P.ColorKey(111), "loss")
check("coloured text", P.Text(74), "|cff4fd18b74%|r")
check("white text", P.Text(104), "104%")

-- The number frame made on each row (the module keeps them itself).
local made = {}
local realCreate = CreateFrame
CreateFrame = function(kind, name, parent)
  local f = realCreate(kind, name, parent)
  made[parent] = f
  return f
end
local function Shown(row)
  local f = made[row]
  return f and f.shown and f.text:GetText() or nil
end

-- Browse results: Copper Rod 190c, Rough Copper Bomb 400c, Copper Ore 610c,
-- Copper Bar 725c.
browseRows[1].rowData = { itemKey = { itemID = 6217 }, minPrice = 190 }
browseRows[2].rowData = { itemKey = { itemID = 4360 }, minPrice = 400 }
browseRows[3].rowData = { itemKey = { itemID = 2770 }, minPrice = 610 }
browseRows[4].rowData = { itemKey = { itemID = 2840 }, minPrice = 725 }

local rowKeys = Keys(browseRows[1])

-- Open with the switch off: hooked, but nothing drawn.
P:Hook()
browse:RefreshScrollFrame()
check("off: no pass asked", RunTimers(), 0)
check("off: no number", Shown(browseRows[1]), nil)

-- Tick it.
P:SetOn(true)
check("saved on", settings.percentOfValue, true)
RunTimers()
check("rod is dear", Shown(browseRows[1]), "|cffe5604f132%|r")
check("bomb has no value", Shown(browseRows[2]), nil)
check("ore is about right", Shown(browseRows[3]), "96%")
check("bar is cheap", Shown(browseRows[4]), "|cff4fd18b74%|r")
check("nothing written on Blizzard's row", Keys(browseRows[1]), rowKeys)
check("on the row", made[browseRows[4]].parent, browseRows[4])
check("click goes to the row", made[browseRows[4]].clicks, false)
check("hover is its own", made[browseRows[4]].mouse, true)
-- Room right of the coins: it sits there, as the mockup has it.
check("right of the coins", made[browseRows[4]].points[1][3], "RIGHT")

-- A burst of updates is one pass.
browse.ScrollBox:Update()
browse.ScrollBox:Update()
browse:RefreshScrollFrame()
check("one pass for a burst", RunTimers(), 1)

-- Hover the bar's number.
made[browseRows[4]].scripts.OnEnter(made[browseRows[4]])
check("hover names the value", tip.left, "Auction Value:")
check("hover gives the coins", tip.right, "980c")
made[browseRows[4]].scripts.OnLeave(made[browseRows[4]])
check("hover gone", tip.shown, false)

-- Scroll: Blizzard reuses the first row for the bomb, the bar's row for ore.
browseRows[1].rowData = { itemKey = { itemID = 4360 }, minPrice = 400 }
browseRows[4].rowData = { itemKey = { itemID = 2770 }, minPrice = 700 }
browse.ScrollBox:Update()
RunTimers()
check("reused row loses its number", Shown(browseRows[1]), nil)
check("reused row shows its new item", Shown(browseRows[4]), "110%")

-- Pick Copper Bar: every price level gets its own number. Room left of
-- these coins, so it sits at the price column's left edge.
commodityRows[1].rowData = { itemID = 2840, unitPrice = 725, quantity = 40 }
commodityRows[2].rowData = { itemID = 2840, unitPrice = 1100, quantity = 200 }
commodity:RefreshScrollFrame()
RunTimers()
check("first level", Shown(commodityRows[1]), "|cff4fd18b74%|r")
check("dear level", Shown(commodityRows[2]), "|cffe5604f112%|r")
-- Lined up at the price column's left edge (the owner, 2026-12-19), the
-- same spot on every row, inside the cell so it never goes out of sight.
check("left edge of the column", made[commodityRows[1]].points[1][1], "LEFT")
check("against the cell", made[commodityRows[1]].points[1][2], commodityRows[1].cells[1])
check("against the cell's left", made[commodityRows[1]].points[1][3], "LEFT")
check("text lines up on the left", made[commodityRows[1]].text.justifyH, "LEFT")
check("same spot on the next row", made[commodityRows[2]].points[1][2], commodityRows[2].cells[1])

-- The buy window (the owner's screenshot, 2026-12-11): the price cell is
-- wider than its column and reaches under the next one, so the space past
-- the coins is not the cell's own. The number must stay inside the price
-- column, left of the coins, and never sit over the next column.
do
  local row = GameRow()
  local cell, next = row.cells[1], row.cells[2]
  function cell:GetRight() return 190 end
  function next:GetLeft() return 150 end
  function next:GetRight() return 220 end
  local label = P:LabelFor(row)
  label.text:SetText("74%")
  local spot = P.Place(label, cell, cell.MoneyDisplay, row)
  check("buy window: not over the next column", spot, "left")
  check("buy window: at the column's left edge", label.points[1][2], cell)
  -- And the row's own right edge holds too, with no next column.
  local row2 = GameRow()
  local cell2 = row2.cells[1]
  row2.cells[2] = nil
  function cell2:GetRight() return 190 end
  function row2:GetRight() return 150 end
  local label2 = P:LabelFor(row2)
  label2.text:SetText("74%")
  check("buy window: inside the row", P.Place(label2, cell2, cell2.MoneyDisplay, row2), "left")
  -- Coins that fill the column from its left edge leave no room there: the
  -- number goes right of the coins instead, never over them.
  local row3 = GameRow()
  local cell3 = row3.cells[1]
  row3.cells[2] = nil
  function cell3:GetRight() return 200 end
  function row3:GetRight() return 200 end
  function cell3.MoneyDisplay.SilverDisplay:GetLeft() return 20 end
  local label3 = P:LabelFor(row3)
  label3.text:SetText("74%")
  check("no room on the left: right of the coins", P.Place(label3, cell3, cell3.MoneyDisplay, row3), "right")
end

-- An item listing: a stack of 5 for 3000c is 600c each, 94% of 635c.
itemRows[1].rowData = { itemKey = { itemID = 2770 }, buyoutAmount = 3000, quantity = 5 }
item:RefreshScrollFrame()
RunTimers()
check("listing per item", Shown(itemRows[1]), "94%")
-- A bid-only listing has no buyout: no number.
itemRows[1].rowData = { itemKey = { itemID = 2770 }, bidAmount = 3000, quantity = 1 }
item:RefreshScrollFrame()
RunTimers()
check("bid only, no number", Shown(itemRows[1]), nil)

-- A random suffix is judged by its own price, not the one every suffix of the
-- item shares: a browse row by its key's suffix, a listing with no link the
-- same (the owner's screenshot, 2026-12-28).
do
  local plain = ns.ItemTooltip.AuctionValue
  local bySuffix = { ["14455"] = 14201, ["14306"] = 3504 }
  ns.ItemTooltip.AuctionValue = function(self, itemID, link)
    local suffix = type(link) == "string" and link:match("^item:15513:0:0:0:0:0:(%d+)$")
    if suffix then return bySuffix[suffix], {} end
    if itemID == 15513 then return 3390, {} end
    return plain(self, itemID, link)
  end
  local kept = { browseRows[1].rowData, browseRows[2].rowData, browseRows[3].rowData }
  browseRows[1].rowData = { itemKey = { itemID = 15513, itemSuffix = 14455 }, minPrice = 9758 }
  browseRows[2].rowData = { itemKey = { itemID = 15513, itemSuffix = 14306 }, minPrice = 2070 }
  browseRows[3].rowData = { itemKey = { itemID = 15513, itemSuffix = 0 }, minPrice = 3390 }
  itemRows[1].rowData = { itemKey = { itemID = 15513, itemSuffix = 14455 }, buyoutAmount = 14201, quantity = 1 }
  browse:RefreshScrollFrame()
  RunTimers()
  check("of the Monkey by its own price", Shown(browseRows[1]), "|cff4fd18b69%|r")
  check("of the Wolf by its own", Shown(browseRows[2]), "|cff4fd18b59%|r")
  check("a plain copy by the item's", Shown(browseRows[3]), "100%")
  check("a listing with no link by its key's suffix", Shown(itemRows[1]), "100%")
  for i = 1, 3 do browseRows[i].rowData = kept[i] end
  ns.ItemTooltip.AuctionValue = plain
end

-- A grey item in the results: no number, though it has a scan price.
browseRows[3].rowData = { itemKey = { itemID = 3300 }, minPrice = 40 }
browse:RefreshScrollFrame()
RunTimers()
check("grey item, no number", Shown(browseRows[3]), nil)

-- A row the client hands back data that raises on touch: no number, no error.
browseRows[3].rowData = setmetatable({}, { __index = function() error("secret") end })
browse:RefreshScrollFrame()
RunTimers()
check("raising data, no number", Shown(browseRows[3]), nil)

-- Untick: every number goes away.
P:SetOn(false)
RunTimers()
check("off again", settings.percentOfValue, false)
check("browse number gone", Shown(browseRows[4]), nil)
check("commodity number gone", Shown(commodityRows[1]), nil)

-- Hidden auction house: off or on, a hidden list draws nothing.
P:SetOn(true)
browse.shown = false
RunTimers()
check("hidden list, no number", Shown(browseRows[4]), nil)

-- Before the auction UI exists: nothing to hook.
AuctionHouseFrame = nil
check("no auction house", P:Hook(), false)

for key, value in pairs(saved) do _G[key] = value end
