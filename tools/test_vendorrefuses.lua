-- A vendor that won't buy an item at all (2026-12-13).
--
-- A player's report: the Deals tab showed Blinding Powder with a vendor
-- value, so the player bought it off the auction house to sell. The vendor
-- said "The merchant doesn't want that item." The item data has a sell
-- price, and nothing listened for the vendor saying no.
--
-- What this pins down:
--   * Blinding Powder ships at 0, so it is no vendor flip;
--   * an item right-clicked at a merchant and refused is saved at 0, and
--     the Deals tab drops it (dragged onto the merchant too);
--   * the refusal is only taken at a merchant, for an item it can name;
--   * a real sale later puts its price back;
--   * the refusal names only the item offered: the one right-clicked (read
--     when the button went down) or sold by the addon, never what the mouse
--     rests on when the answer comes (a bug pass, 2026-12-14: a refusal
--     after the mouse moved, or during Sell Marked's run, saved the item
--     under the mouse at 0 for good).

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
local handlers = {}
ns.RegisterEvent = function(owner, event, fn) handlers[event] = function(...) return fn(owner, event, ...) end end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

local GLOBALS = { "C_Item", "GetTime", "C_TooltipInfo", "C_Container", "GetCursorInfo", "GetMouseFoci",
                  "GetMouseFocus", "ERR_VENDOR_DOESNT_BUY", "GetNumBuybackItems", "GetBuybackItemInfo",
                  "GetBuybackItemLink", "C_Timer" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

GetTime = function() return 100 end
time = time or os.time
ERR_VENDOR_DOESNT_BUY = "The merchant doesn't want that item."
C_Timer = { After = function() end, NewTimer = function() return {} end }

local POWDER, HERB, DUST, CLOTH, WOOL, ORE = 5530, 9000, 9001, 9002, 9003, 9004

-- itemID -> quality, item info sell price, class
local items = {
    [POWDER] = { 1, 500, 0 },
    [HERB] = { 1, 500, 7 },
    [DUST] = { 1, 500, 7 },
    [CLOTH] = { 1, 500, 7 },
    [WOOL] = { 1, 500, 7 },
    [ORE] = { 1, 500, 7 },
}

C_Item = {
    GetItemInfo = function(itemID)
        local item = items[itemID]
        if not item then return nil end
        return "item" .. itemID, nil, item[1], 10, 1, "Type", "Sub", 20, "", 1, item[2], item[3], 1, 2
    end,
    GetItemInfoInstant = function(itemID) return itemID end,
    IsItemDataCachedByID = function() return true end,
    RequestLoadItemDataByID = function() end,
}
C_TooltipInfo = {
    GetItemByID = function(itemID)
        return { lines = { { type = 0, leftText = "item" .. itemID }, { type = 11, price = items[itemID][2] } } }
    end,
}

-- Bags: bag 0 slot 1 holds the herb, slot 2 the dust. The mouse rests on
-- a bag button, or on something else.
local bags = { [0] = { [1] = HERB, [2] = DUST, [3] = WOOL, [4] = ORE } }
C_Container = { GetContainerItemID = function(bag, slot) return bags[bag] and bags[bag][slot] end }
local mouse
local function BagButton(bag, slot)
    return { GetBagID = function() return bag end, GetID = function() return slot end }
end
GetMouseFoci = function() return { mouse } end
GetMouseFocus = nil
local cursor
GetCursorInfo = function() if cursor then return "item", cursor end end

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)

local records = {
    [POWDER] = { rivalMin = 100, quantity = 5 },
    [HERB] = { rivalMin = 100, quantity = 5 },
    [DUST] = { rivalMin = 100, quantity = 5 },
    [CLOTH] = { rivalMin = 100, quantity = 5 },
    [WOOL] = { rivalMin = 100, quantity = 5 },
    [ORE] = { rivalMin = 100, quantity = 5 },
}
ns.Config = { Get = function() return 0 end, GetCharacterKey = function() return "Tester-Realm" end }
ns.Prices = {
    GetTable = function() return records end,
    GetValue = function() return nil end,
    GetAge = function() return 600 end,
    IsStale = function() return false end,
    Count = function() return 6 end,
}
ns.Cost = { InvalidateIndex = function() end }
ns.db = { characters = {} }

assert(loadfile(lfs_cwd .. "/Data/VendorPrices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Vendor.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Disenchant.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/VendorFlips.lua"))("Blackthornes_TS", ns)

local Vendor, VendorFlips = ns.Vendor, ns.VendorFlips
Vendor:OnEnable()

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local function Find(itemID)
    for _, row in ipairs(VendorFlips:GetAuctionRows()) do
        if row.itemID == itemID then return row end
    end
end

local function Refuse() handlers.UI_ERROR_MESSAGE(3, ERR_VENDOR_DOESNT_BUY) end
-- The player's right-click on the slot under the mouse.
local function RightClick() if handlers.GLOBAL_MOUSE_DOWN then handlers.GLOBAL_MOUSE_DOWN("RightButton") end end

print("\nBlinding Powder ships at what a vendor pays: nothing")

check("paid 0, reported", Vendor:GetPaid(POWDER) == 0 and select(2, Vendor:GetPaid(POWDER)) == "reported")
check("the Deals tab reads 0", ns.Disenchant:GetSellPrice(POWDER) == 0)
check("the shared vendor price has none", ns.Util.GetVendorSellPrice(POWDER) == nil)
check("so it is no vendor flip", Find(POWDER) == nil)

print("\na vendor that refuses an item teaches that it pays nothing")

check("the herb starts as a 4s flip", Find(HERB) and Find(HERB).gain == 400)

-- Not at a merchant: the same error line is not about selling.
mouse = BagButton(0, 1)
RightClick()
Refuse()
check("away from a merchant nothing is learned", Vendor:GetPaid(HERB) == nil)

handlers.MERCHANT_SHOW()
handlers.UI_ERROR_MESSAGE(3, "Something else went wrong.")
check("another error teaches nothing", Vendor:GetPaid(HERB) == nil)
RightClick()
Refuse()
check("the herb right-clicked is saved at 0", Vendor:GetPaid(HERB) == 0 and ns.db.vendorPaid[HERB].pay == 0)
check("the Deals tab drops it", Find(HERB) == nil)
check("the shared vendor price has none", ns.Util.GetVendorSellPrice(HERB) == nil)

print("\nonly an item it can name")

local function Learned()
    local count = 0
    for _ in pairs(ns.db.vendorPaid) do count = count + 1 end
    return count
end
local before = Learned()

mouse = { GetName = function() return "WorldFrame" end }
Refuse()
check("the mouse off the bags teaches nothing", Learned() == before)
mouse = BagButton(0, 9)
RightClick()
Refuse()
check("an empty slot teaches nothing", Learned() == before)

print("\nonly the item offered, never what the mouse rests on later")

local now = 100
GetTime = function() return now end

-- Right-click the wool, then move the mouse onto the dust before the
-- vendor's answer comes.
mouse = BagButton(0, 3)
RightClick()
mouse = BagButton(0, 2)
now = now + 0.4
Refuse()
check("the wool right-clicked is saved at 0", Vendor:GetPaid(WOOL) == 0)
check("the dust under the mouse is not", Vendor:GetPaid(DUST) == nil)

-- No click at all: a sale the player didn't make with the mouse (another
-- addon's sell run, or a refusal long after the click) names nothing.
before = Learned()
now = now + 10
Refuse()
check("a refusal long after the click teaches nothing", Learned() == before)
check("the dust still has its price", Vendor:GetPaid(DUST) == nil and ns.Util.GetVendorSellPrice(DUST) == 500)

-- Sell Marked sells from addon code while the mouse rests on a bag slot.
Vendor:NoteOffered(0, 4, ORE)
now = now + 0.3
Refuse()
check("the ore Sell Marked offered is saved at 0", Vendor:GetPaid(ORE) == 0)
check("the dust under the mouse is still not", Vendor:GetPaid(DUST) == nil)

print("\nan item dragged onto the merchant")

mouse = nil
cursor = CLOTH
Refuse()
cursor = nil
check("the item on the cursor is saved at 0", Vendor:GetPaid(CLOTH) == 0)
check("and dropped from the Deals tab", Find(CLOTH) == nil)

print("\na real sale puts its price back")

GetNumBuybackItems = function() return 1 end
GetBuybackItemInfo = function() return "item", 1, 300, 1, -1, true end
GetBuybackItemLink = function() return ("|Hitem:%d::::|h[x]|h"):format(HERB) end
check("the sale is read", Vendor:ReadBuyback() == 1)
check("the herb pays 3s again", Vendor:GetPaid(HERB) == 300 and select(2, Vendor:GetPaid(HERB)) == "sold")
check("and is a flip again", Find(HERB) and Find(HERB).gain == 200)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print(("\n%d checks passed"):format(checks))
