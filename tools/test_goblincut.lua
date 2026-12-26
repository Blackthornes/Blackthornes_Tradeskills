-- The goblin auction house's cut (a player's report, 2026-12-26).
--
-- The goblin houses keep 15% of a sale, and every profit sum took off 5%.
-- What must hold:
--   1. With a goblin house open, the profit, the price that breaks even, the
--      net of a listing, the vendor pick and the sum card take off 15%.
--   2. At your own side's house, or with none open, they take off 5%.
--   3. A cut the player typed in Settings counts at both, and the setting
--      itself is never written.
--   4. Lists kept from before are worked out again when a goblin house opens
--      and when it closes.
--   5. A sale is counted at the cut of the house it was listed at.
--   6. No file reads the setting past Util.AuctionCut.

Suite.Keep({ "CreateFrame", "GetTime", "time", "C_Item", "C_Timer", "UnitExists", "UnitFactionGroup", "date" })

local rig = dofile(lfs_cwd .. "/tools/rig_profit_ways.lua")
local BELT, LINEN, RECIPE, settings = rig.BELT, rig.LINEN, rig.RECIPE, rig.settings
local ns, Profit, Prices = rig.ns, rig.Profit, rig.ns.Prices
local check = Suite.Same

local function Source(path)
    local handle = assert(io.open(lfs_cwd .. "/" .. path, "r"))
    local text = handle:read("*a")
    handle:close()
    return text
end

-- The real Config price functions, as tools/test_neutralprices.lua lifts them.
ns.db = { prices = {} }
ns.Config.GetRealmKey = function() return "Realm-Horde" end
do
    local src = Source("Core/Config.lua")
    local first = src:find("function Config:GetHomePriceTable%(%)")
    local last = select(2, src:find("function Config:GetPriceTable%(%).-\nend\n"))
    assert(loadstring("local Config, ns = ...\n" .. src:sub(first, last)))(ns.Config, ns)
end

-- The real auctions module, opened and closed by the game's own events.
local handlers = {}
ns.RegisterEvent = function(_, event, fn) handlers[event] = fn return true end
C_Timer = { After = function() end }
date = function() return "2026-12-26" end
assert(loadfile(lfs_cwd .. "/Data/Auctions.lua"))("Blackthornes_TS", ns)
ns.Auctions.GetRoom = function() return nil, 0, 0, 0, 0, 0 end
ns.Auctions:OnEnable()
assert(loadfile(lfs_cwd .. "/Logic/AuctionTracker.lua"))("Blackthornes_TS", ns)

local npcSide
UnitExists = function(unit) return unit == "npc" and npcSide ~= nil end
UnitFactionGroup = function(unit) if unit == "npc" then return npcSide end return "Horde" end

local function Open(side)
    npcSide = side
    ns.Scanner.isAuctionHouseOpen = true
    handlers.AUCTION_HOUSE_SHOW(ns.Auctions, "AUCTION_HOUSE_SHOW")
end
local function Close()
    npcSide = nil
    ns.Scanner.isAuctionHouseOpen = false
    handlers.AUCTION_HOUSE_CLOSED(ns.Auctions, "AUCTION_HOUSE_CLOSED")
end

Prices:Record(LINEN, 10, 10, 500, time(), 10, nil)
Prices:Record(BELT, 1000, 1000, 40, time(), 1000, nil)

-- The share taken off the belt's sale, as a whole percent.
local function Percent()
    local a = Profit:Analyse(RECIPE, nil, "auction")
    return math.floor(a.cut / a.revenue * 100 + 0.5), a
end
local function Net() return math.floor(Profit:NetFromListing(LINEN, 1000) + 0.5) end
local function CutNote(analysis)
    for _, line in ipairs(Profit:Sum(analysis).lines) do
        if line.label == "Auction Cut" then return line.note end
    end
end

print("")
print("with no auction house open, and at your own side's")
settings.expectedRelists = 1
check("5% with none open", (Percent()), 5)
local least = Profit:LeastProfitablePrice(BELT, 100)
Open("Horde")
check("5% at your own side's", (Percent()), 5)
check("a 10s listing brings in 9s 50c", Net(), 950)
local before = Prices.changes
Close()
check("and closing it moves nothing", Prices.changes, before)

print("")
print("at a goblin auction house")
Open("Neutral")
check("the lists are worked out again", Prices.changes > before, true)
local percent, analysis = Percent()
check("15% comes off the sale", percent, 15)
check("the profit is what is left", math.floor(analysis.profit + 0.5),
    math.floor(analysis.revenue * 0.85 - analysis.totalCost - analysis.deposit + 0.5))
check("the sum card says 15%", CutNote(analysis), "15% of the sale")
check("a 10s listing brings in 8s 50c", Net(), 850)
check("Butler is handed the same share", math.floor((Profit.RiskOf(LINEN)) * 100 + 0.5), 85)
check("the least price that pays is higher", Profit:LeastProfitablePrice(BELT, 100) > least, true)
check("the setting is not written", settings.auctionCut, 0.05)
before = Prices.changes
Close()
check("closing it works the lists out again", Prices.changes > before, true)
check("and 5% comes off once more", (Percent()), 5)

-- A goblin auctioneer whose side reads as nothing at all.
UnitFactionGroup = function() return nil end
Open("Neutral")
check("no side at all is a goblin too", (Percent()), 15)
Close()

print("")
print("a cut the player typed")
settings.auctionCut = 0.1
UnitFactionGroup = function(unit) if unit == "npc" then return npcSide end return "Horde" end
check("counts with no house open", (Percent()), 10)
Open("Neutral")
check("and at the goblins'", (Percent()), 10)
check("and stays as typed", settings.auctionCut, 0.1)
settings.auctionCut = 0
check("none at all is a cut typed too", (Percent()), 0)
settings.auctionCut = 0.05
Close()

print("")
print("a sale, heard away from the auction house")
local listings = {}
ns.Auctions.GetListings = function() return listings end
local function SaleOf(house)
    listings = { { itemID = BELT, unit = 1000, quantity = 1, ends = time() + 60, who = "Me", house = house } }
    ns.AuctionTracker:OnRead()
    local _, net = ns.AuctionTracker:Sold("item " .. BELT, BELT)
    return net
end
check("listed at the goblins' it brings in 8s 50c", SaleOf("neutral"), 850)
check("listed at home it brings in 9s 50c", SaleOf(nil), 950)
Open("Neutral")
check("a home listing is home's cut even at the goblins'", SaleOf("home"), 950)
Close()

print("")
print("every sum asks the one function")
for _, path in ipairs({ "Logic/AuctionTracker.lua", "Logic/CraftedCost.lua", "Logic/Disenchant.lua",
    "Logic/DisenchantLedger.lua", "Logic/LevelUp.lua", "Logic/Posting.lua", "Logic/Profit.lua",
    "Logic/Snipe.lua", "UI/PostPanel.lua", "UI/Tab_Deals.lua", "UI/Tab_Disenchanting.lua" }) do
    local src = Source(path)
    check(path .. " asks Util.AuctionCut", src:find("Util.AuctionCut(", 1, true) ~= nil, true)
    check(path .. " never reads the setting", src:find('"auctionCut"', 1, true), nil)
end
