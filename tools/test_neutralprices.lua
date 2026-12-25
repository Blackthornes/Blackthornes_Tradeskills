-- Goblin auction house prices kept apart (the owner, 2026-12-08, no new tooltip line).
--
-- What must hold:
--   1. A scan at a goblin (neutral) auction house never changes your side's
--      price, its scan stamps or its price graph.
--   2. While the goblin house is open, its own price is the one read; an
--      item it has no scan of reads your side's price.
--   3. Once the house closes, your side's prices are read again.
--   4. Sharing (guild, realm, your other account, price codes) reads your
--      side's prices even at a goblin house.
--   5. A goblin auctioneer seen outside the auction house changes nothing.
--
-- Every suite shares one Lua state: whatever this file replaces, it puts back.

local check = Suite.Check

local function Source(path)
    local handle = assert(io.open(lfs_cwd .. "/" .. path, "r"))
    local text = handle:read("*a")
    handle:close()
    return text
end

local saved = {
    UnitExists = UnitExists, UnitFactionGroup = UnitFactionGroup,
}
time = time or os.time

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.Util = {
    FormatMoney = function(c) return tostring(c) end,
    GetItemLabel = function(i) return "item" .. tostring(i) end,
}
ns.NewModule = function(name) local m = { RegisterEvent = function() end }; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.db = { prices = {} }
ns.Scanner = { isAuctionHouseOpen = false }

local graph = {}
ns.PriceHistory = {
    Note = function(_, itemID) graph[#graph + 1] = itemID end,
    NoteListed = function() end,
}

-- The real Config price functions, lifted from Core/Config.lua (the whole
-- file needs the game to load).
local Config = { GetRealmKey = function() return "Realm-Horde" end, Get = function() return nil end }
ns.Config = Config
do
    local src = Source("Core/Config.lua")
    local first = src:find("function Config:GetHomePriceTable%(%)")
    local last = select(2, src:find("function Config:GetPriceTable%(%).-\nend\n"))
    check("Config has the price table functions", first and last and last > first)
    local chunk = "local Config, ns = ...\n" .. src:sub(first, last)
    assert(loadstring(chunk))(Config, ns)
end

assert(loadfile(lfs_cwd .. "/Data/Auctions.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
local Prices, Auctions = ns.Prices, ns.Auctions

local npcSide
UnitExists = function(unit) return unit == "npc" and npcSide ~= nil end
UnitFactionGroup = function(unit) if unit == "npc" then return npcSide end return "Horde" end

local function Visit(side)
    Auctions:OnHouseClosed()
    npcSide = side
    ns.Scanner.isAuctionHouseOpen = true
end
local function Leave()
    Auctions:OnHouseClosed()
    npcSide = nil
    ns.Scanner.isAuctionHouseOpen = false
end

print("\ngoblin auction house prices")

local HERB, ORE = 13466, 2771

-- Your side's house first.
Visit("Horde")
check("your side's auctioneer is not the goblin house", Prices:AtNeutralHouse() == false)
Prices:Record(HERB, 1800, 1700, 20, 1000)
Prices:Record(ORE, 500, 480, 10, 1000)
Prices:SetLastFullScan(1000)
Leave()
check("your side's price is saved", Prices:GetScanValue(HERB, "market") == 1800)
local graphed = #graph
check("and its price graph noted", graphed == 2)

-- Then the goblins.
Visit("Neutral")
check("a goblin auctioneer is the neutral house", Prices:AtNeutralHouse() == true)
Prices:Record(HERB, 2400, 2300, 6, 2000)
Prices:SetLastFullScan(2000)
check("the goblin price is read while there", Prices:GetScanValue(HERB, "market") == 2400)
check("an item with no goblin scan reads your side's price", Prices:GetScanValue(ORE, "market") == 500)
check("Get reads it the same way", Prices:Get(ORE) and Prices:Get(ORE).market == 500)
check("the goblin scan's stamp is the goblin house's", Prices:GetLastFullScan() == 2000)
check("sharing reads your side's price there", Prices:GetHomeTable()[HERB].market == 1800)
-- The parts that say how old a price is, or whether to trust it, read the
-- same record the price came from.
local realTime = time
time = function() return 2100 end
check("the age is that of your side's scan it reads", Prices:GetAge(ORE) == 1100)
check("so it is not called old for having no goblin scan", Prices:IsStale(ORE) == Prices:IsStale(HERB))
check("a price seen through a link reads the same record", Prices:GetValue(ORE, "market") == 480
    or Prices:GetValue(ORE, "market") == 500)
time = realTime
check("the goblin scan stays off the price graph", #graph == graphed)
check("the goblin price is saved apart", ns.db.neutralPrices["Realm-Horde"][HERB].market == 2400)
check("and never holds your side's item", ns.db.neutralPrices["Realm-Horde"][ORE] == nil)
Leave()

check("back home, your side's price is untouched", Prices:GetScanValue(HERB, "market") == 1800)
check("and so is its scan stamp", Prices:GetLastFullScan() == 1000)

-- A goblin auctioneer met outside the auction house changes nothing.
npcSide = "Neutral"
check("a goblin in town is not the goblin house", Prices:AtNeutralHouse() == false
    and Prices:GetScanValue(HERB, "market") == 1800)
npcSide = nil

-- Sharing reads your side's prices.
for _, path in ipairs({ "Logic/GuildPrices.lua", "Logic/AccountLink.lua", "Logic/PriceTransfer.lua" }) do
    local src = Source(path)
    check(path .. " shares your side's prices", src:find("GetHomeTable", 1, true) ~= nil)
end

UnitExists, UnitFactionGroup = saved.UnitExists, saved.UnitFactionGroup
