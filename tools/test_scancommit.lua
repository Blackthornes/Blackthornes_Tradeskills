-- A finished quick scan writes its prices a few items a frame.
--
-- Once every row was read, every item was summed up and recorded in one
-- frame, thousands at once, and the game froze for a moment as the scan
-- finished. Scanner:ReadReplicateResults now records them through a second
-- pass of the frame worker. What must hold:
--   1. Partway through, the scan still counts as reading, the bar is full,
--      and nothing has been told it finished.
--   2. At the end every price is there, the full scan is stamped, and the
--      finish is told once.
--   3. The prices are the very ones the all-at-once way writes.
--   4. Stopped partway (the auction house shut), the rest is written at
--      once and it is still a whole scan, with nothing left to read again.

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
Suite.Keep({ "CreateFrame", "GetTime", "time", "C_Timer", "C_Item", "C_AuctionHouse" })

local rig = dofile(lfs_cwd .. "/tools/rig_scan_commit.lua")
local ns, priceTables, Prices, Scanner = rig.ns, rig.priceTables, rig.Prices, rig.Scanner
local Count = rig.Count

local LINEN, WOOL, BAR, SWORD = 2589, 2592, 2840, 9999

-- Cloth and bars stack to 20 here, a sword to 1. The stack size is the
-- eighth thing the game says about an item.
local stackSizes = { [LINEN] = 20, [WOOL] = 20, [BAR] = 20, [SWORD] = 1 }
C_Item = {
    GetItemInfo = function(itemID)
        local stack = stackSizes[itemID]
        if not stack then return nil end
        return "item", "link", 1, 1, 1, "Trade Goods", "Cloth", stack
    end,
}

-- The snapshot's rows: how many, the buyout of the whole row, the item. No
-- GetItemCommodityStatus, so only what is on record says what a commodity is.
local rows = {}
C_AuctionHouse = {
    GetReplicateItemInfo = function(index)
        local row = rows[index + 1]
        if not row then return nil end
        return "x", 0, row[1], 1, true, 1, "", 0, 0, row[2], 0, false, nil,
            "Rival", "Rival-TestRealm", 0, row[3], true
    end,
}

local SNAPSHOT = {
    { 100, 10000, WOOL }, { 40, 4000, WOOL },
    { 5, 200, LINEN }, { 200, 8000, LINEN },
    { 20, 3000, BAR }, { 1, 5000, SWORD }, { 1, 7000, SWORD },
}

local function Begin(snapshot)
    rows = snapshot
    rig.workers, rig.finished, rig.noted = {}, {}, nil
    Scanner.isScanning = true
    Scanner.scanStartedWall = time()
    Scanner:ReadReplicateResults(#rows)
end

local check = Suite.Check

print("")
print("a few items a frame")

Begin(SNAPSHOT)
check("the read starts one pass of the worker", #rig.workers == 1)
rig.workers[1]:Step(#SNAPSHOT)
check("every row read, no price is written in that frame", Count(Prices:GetTable()) == 0)
check("a second pass was started to write them", #rig.workers == 2 and rig.workers[2]:IsRunning())
check("the scan still counts as reading", Scanner.isReading == true and Scanner.isScanning == true)
check("the bar stays full", Scanner:GetProgress() == 1)
check("nothing is told it finished yet", #rig.finished == 0)

rig.workers[2]:Step(2)
check("two items are written after one step of two", Count(Prices:GetTable()) == 2)
check("and it is still reading", Scanner.isReading == true and #rig.finished == 0)
check("no full scan is stamped yet", Prices:GetLastFullScan() == nil)

rig.workers[2]:Step(10)
check("stepped to the end, all four items have a price", Count(Prices:GetTable()) == 4)
check("the scan is over", Scanner.isReading == false and Scanner.isScanning == false)
check("the full scan is stamped", Prices:GetLastFullScan() == time())
check("the finish is told once, with the count", #rig.finished == 1 and rig.finished[1].items == 4)
check("every item is marked as just scanned", rig.noted ~= nil and rig.noted.whole == true and rig.noted.items[WOOL] ~= nil)
check("the bar is let go", Scanner:GetProgress() == nil)
check("the listings read are let go", Scanner.worker == nil)
check("a commodity is marked as priced by its row", Prices:Get(WOOL).rowPriceFixed == true)

print("")
print("the same prices as all at once")

local stepped = priceTables[rig.realm]
rig.realm = "OtherRealm-Alliance"
ns.db.commodity = {}
-- Hidden from the scanner, so it takes the all-at-once way (KeepRead), and
-- handed back only while CommitScan runs, which needs it.
local commitOne, commitScan = Prices.CommitOne, Prices.CommitScan
Prices.CommitOne = nil
Prices.CommitScan = function(self, ...)
    self.CommitOne = commitOne
    local recorded = commitScan(self, ...)
    self.CommitOne = nil
    return recorded
end
Begin(SNAPSHOT)
rig.workers[1]:Step(#SNAPSHOT)
Prices.CommitOne, Prices.CommitScan = commitOne, commitScan
check("without the second pass it is written at once", #rig.workers == 1 and Count(Prices:GetTable()) == 4)

local atOnce = priceTables[rig.realm]
local same = true
for itemID, record in pairs(atOnce) do
    local other = stepped[itemID]
    for _, field in ipairs({ "market", "min", "rivalMin", "ownMin", "quantity", "seen", "scans", "rowPriceFixed" }) do
        if not other or other[field] ~= record[field] then
            same = false
            print(("    %s differs for %d: %s and %s"):format(field, itemID,
                tostring(other and other[field]), tostring(record[field])))
        end
    end
    local ladderA, ladderB = record.ladder or {}, other and other.ladder or {}
    if table.concat(ladderA, ",") ~= table.concat(ladderB, ",") then same = false end
end
check("every item's price is the same both ways", same)

print("")
print("the auction house shuts partway")

rig.realm = "ThirdRealm-Alliance"
ns.db.commodity = {}
Begin(SNAPSHOT)
rig.workers[1]:Step(#SNAPSHOT)
rig.workers[2]:Step(1)
check("one item written when it shuts", Count(Prices:GetTable()) == 1)
Scanner.isAuctionHouseOpen = true
Scanner:AUCTION_HOUSE_CLOSED()
check("the rest is written at once", Count(Prices:GetTable()) == 4)
check("it is still a whole scan", Prices:GetLastFullScan() == time() and #rig.finished == 1 and rig.finished[1].items == 4)
check("the scan is over", Scanner.isReading == false and Scanner.isScanning == false)
check("nothing is left to read on the next visit", Scanner.replicateUnread == nil)
rig.workers[2]:Step(10)
check("the stopped pass writes nothing more", #rig.finished == 1)
check("the listings read are let go", Scanner.worker == nil)

Begin(SNAPSHOT)
rig.workers[1]:Step(3)
Scanner:CancelScan()
check("stopped while reading, they are let go too", Scanner.worker == nil and Scanner.isReading == false)
