-- A goblin auction house scan cut short keeps its rows apart (a bug pass,
-- 2026-12-10).
--
-- Closing the auction house stops a scan and keeps the rows read so far
-- (tools/test_quickscanstopped.lua). By then the house counted as shut, so
-- a goblin house's rows were written into your side's prices, and its scan
-- stamp with them. The first visit to a goblin house starts that scan by
-- itself, so closing early was easy. What must hold:
--   1. A goblin quick scan stopped while it reads, or while it writes its
--      prices, keeps them as the goblin house's. Your side's are untouched.
--   2. A goblin page-by-page scan walked away from does the same.
--   3. Your side's scan stopped the same way still keeps them as yours.
--   4. Once the house has shut, your side's prices are read again.
--   5. A goblin quick scan answered after you walked away is never read as
--      your side's on the next visit there.
--
-- Every suite shares one Lua state: whatever this file replaces, it puts back.

local GLOBALS = { "CreateFrame", "GetTime", "time", "C_Timer", "C_Item", "C_AuctionHouse",
    "UnitExists", "UnitFactionGroup" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end
local function Blank()
    return setmetatable({}, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end

CreateFrame = function() return Blank() end
GetTime = function() return 1000 end
local clock = 100000
time = function() return clock end
C_Timer = {
    After = noop,
    NewTimer = function() return { Cancel = noop } end,
    NewTicker = function() return { Cancel = noop } end,
}

local IRON, COPPER, SILVER = 2772, 2770, 2775
local stackSizes = { [IRON] = 20, [COPPER] = 20, [SILVER] = 20 }
C_Item = {
    GetItemInfo = function(itemID)
        local stack = stackSizes[itemID]
        if not stack then return nil end
        return "item", "link", 1, 1, 1, "Trade Goods", "Metal", stack
    end,
}

local rows = {}
C_AuctionHouse = {
    GetReplicateItemInfo = function(index)
        local row = rows[index + 1]
        if not row then return nil end
        return "x", 0, row[1], 1, true, 1, "", 0, 0, row[2], 0, false, nil,
            "Rival", "Rival-TestRealm", 0, row[3], true
    end,
    GetNumReplicateItems = function() return #rows end,
    ReplicateItems = function() end,
    SendBrowseQuery = function() end,
}

local npcSide
UnitExists = function(unit) return unit == "npc" and npcSide ~= nil end
UnitFactionGroup = function(unit) if unit == "npc" then return npcSide end return "Horde" end

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = noop
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop
ns.db = { prices = {}, commodity = { [IRON] = true, [COPPER] = true, [SILVER] = true } }
ns.Posting = { NoteScanned = noop }
ns.UI = { OnScanComplete = noop }
-- Each request goes out at once, as the queue does when nothing waits.
ns.AHQueue = {
    PRIORITY = { scan = 1 },
    Request = function(_, request) request.send() end,
    Cancel = noop,
    PlayerIsSelling = function() return false end,
}
ns.Compat = { Get = function() return { auction = { hasReplicate = true, hasBrowseQuery = true } } end }

-- The real Config price functions, lifted from Core/Config.lua (the whole
-- file needs the game to load), as tools/test_neutralprices.lua does.
local REALM = "Realm-Horde"
local Config = { GetRealmKey = function() return REALM end, Get = function() return nil end }
ns.Config = Config
do
    local handle = assert(io.open(lfs_cwd .. "/Core/Config.lua", "r"))
    local src = handle:read("*a")
    handle:close()
    local first = src:find("function Config:GetHomePriceTable%(%)")
    local last = select(2, src:find("function Config:GetPriceTable%(%).-\nend\n"))
    assert(first and last and last > first, "Config has the price table functions")
    assert(loadstring("local Config, ns = ...\n" .. src:sub(first, last)))(Config, ns)
end

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Auctions.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Scanner.lua"))("Blackthornes_TS", ns)
local Prices, Scanner, Auctions = ns.Prices, ns.Scanner, ns.Auctions

-- Workers that stop after so many items, in the order they are made (the
-- read, then the write), and are cancelled the way closing the auction
-- house cancels them (Scanner:CancelScan).
local limits = {}
ns.Util.NewWorker = function(opts)
    local stopAfter = table.remove(limits, 1)
    local running, at = false, 0
    local w = {}
    function w:IsRunning() return running end
    function w:GetProgress() return 0 end
    function w:Cancel()
        running = false
        if opts.onCancel then opts.onCancel({ index = at }) end
    end
    function w:Start(items)
        running = true
        for i, item in ipairs(items) do
            if stopAfter and i > stopAfter then return end
            at = i
            opts.onItem(item)
        end
        running = false
        if opts.onDone then opts.onDone() end
    end
    return w
end
-- Every item written by a worker, so the write can be stopped partway.
local commitAtOnce = Scanner.COMMIT_AT_ONCE
Scanner.COMMIT_AT_ONCE = 0

-- The house a scan was sent at (Scanner:HouseNow, from this fix on).
local function HouseNow()
    if Scanner.HouseNow then return Scanner:HouseNow() end
    return nil
end

local passed, failed = 0, 0
local function check(label, condition)
    if condition then
        passed = passed + 1
        print(("  ok    %s"):format(label))
    else
        failed = failed + 1
        print(("  FAIL  %s"):format(label))
    end
end

local function Open(side)
    npcSide = side
    Scanner:AUCTION_HOUSE_SHOW()
end
local function Close()
    Scanner:AUCTION_HOUSE_CLOSED()
    Auctions:OnHouseClosed()
    npcSide = nil
end

local function Home(itemID)
    local record = Prices:GetHomeTable()[itemID]
    return record and record.min
end
local function Goblin(itemID)
    local all = ns.db.neutralPrices
    local record = all and all[REALM] and all[REALM][itemID]
    return record and record.min
end

-- A quick scan sent, answered and read, stopped by closing the house after
-- `readRows` rows read and `writeItems` items written (nil: no stop).
local function QuickScan(readRows, writeItems)
    limits = { readRows or false, writeItems or false }
    for i = 1, 2 do if limits[i] == false then limits[i] = nil end end
    Scanner.isScanning = true
    Scanner.scanStartedAt = 990
    Scanner.scanStartedWall = clock
    Scanner.replicateHouse = HouseNow()
    Scanner.scanHouse = Scanner.replicateHouse
    Scanner:ReadReplicateResults(#rows)
end

-- Your side's prices first.
Open("Horde")
Prices:Record(IRON, 500, 500, 30, 90000)
Prices:Record(COPPER, 300, 300, 30, 90000)
Prices:Record(SILVER, 900, 900, 12, 90000)
Close()

print("")
print("the first visit to a goblin house, closed while its scan reads")
Open("Neutral")
check("the goblin house is the one open", Prices:AtNeutralHouse() == true)
-- Three seconds in, the scan the empty goblin prices start by themselves.
rows = { { 10, 99990, IRON }, { 20, 99980, COPPER }, { 5, 4000, SILVER } }
limits = { 2 }
Scanner:ConsiderAutoScan()
check("a quick scan was asked for", Scanner.awaitingReplicate == true)
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("and is being read", Scanner.isReading == true)
Close()
check("your side's price is untouched", Home(IRON) == 500)
check("so is the other row's", Home(COPPER) == 300)
check("the goblin house keeps what was read", Goblin(IRON) == 9999 and Goblin(COPPER) == 4999)
check("and nothing it never reached", Goblin(SILVER) == nil)
check("your side's prices are read again", Prices:AtNeutralHouse() == false
    and Prices:GetScanValue(IRON, "min") == 500)

print("")
print("a goblin quick scan stopped while it writes its prices")
ns.db.neutralPrices = nil
clock = clock + 3600
Open("Neutral")
QuickScan(nil, 1)
Close()
check("your side's prices are untouched", Home(IRON) == 500 and Home(COPPER) == 300 and Home(SILVER) == 900)
check("the goblin house keeps every row", Goblin(IRON) == 9999 and Goblin(COPPER) == 4999 and Goblin(SILVER) == 800)
check("the full scan stamp is the goblin house's",
    ns.db.lastFullScanByRealm and ns.db.lastFullScanByRealm[REALM .. "#neutral"] == clock)
check("never your side's", ns.db.lastFullScanByRealm[REALM] == nil)

print("")
print("a goblin page-by-page scan walked away from")
ns.db.neutralPrices = nil
Open("Neutral")
-- The quick scan was used minutes ago, so the Scan button goes page by page.
ns.db.lastReplicateRequest = clock - 60
Scanner:StartFullScan()
check("the page-by-page scan went out", Scanner.isBrowsing == true)
Scanner.browseLast = { { itemKey = { itemID = COPPER }, minPrice = 77777, totalQuantity = 3 } }
Close()
check("your side's price is untouched", Home(COPPER) == 300)
check("the goblin house keeps the page", Goblin(COPPER) == 77777)

print("")
print("your side's quick scan stopped the same way")
Open("Horde")
rows = { { 10, 6000, IRON } }
QuickScan(nil, 0)
Close()
check("is kept as your side's", Home(IRON) == 600)

print("")
print("a goblin quick scan answered after walking away")
ns.db.neutralPrices = nil
Open("Neutral")
Scanner.awaitingReplicate = true
Scanner.replicateHouse = HouseNow()
Scanner.scanHouse = Scanner.replicateHouse
ns.db.lastReplicateRequest = clock
Close()
rows = { { 10, 55550, IRON } }
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("waits for the next visit", Scanner.replicateUnread == true)
Open("Horde")
local read = Scanner:ReadWaitingSnapshot()
check("is not read at your side's house", read == false and Home(IRON) == 600)
check("nor kept waiting", not Scanner.replicateUnread and not Scanner.awaitingReplicate)
Close()

print("")
print("one answered at your side's house")
Open("Neutral")
Scanner.awaitingReplicate = true
Scanner.replicateHouse = HouseNow()
Scanner.scanHouse = Scanner.replicateHouse
Close()
Open("Horde")
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("is not read there", not Scanner.isReading and Home(IRON) == 600)
check("nor listened for again", not Scanner.awaitingReplicate and not Scanner.stoppedWaiting)
Close()

print("")
print("one answered back at the goblin house")
Open("Neutral")
Scanner.awaitingReplicate = true
Scanner.replicateHouse = HouseNow()
Scanner.scanHouse = Scanner.replicateHouse
ns.db.lastReplicateRequest = clock
Close()
Scanner:REPLICATE_ITEM_LIST_UPDATE()
Open("Neutral")
limits = {}
check("is read there", Scanner:ReadWaitingSnapshot() == true)
check("as the goblin house's", Goblin(IRON) == 5555 and Home(IRON) == 600)
Close()

Scanner.COMMIT_AT_ONCE = commitAtOnce
for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
print(("%d passed, %d failed"):format(passed, failed))
assert(failed == 0, "goblin auction house scan checks failed")
