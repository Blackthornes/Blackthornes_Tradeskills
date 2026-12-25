-- A finished page-by-page scan writes its prices a few items a frame.
--
-- When the last page landed, every item of the sweep was recorded in one
-- frame, and the game hitched as the scan finished. Scanner:
-- CommitBrowseResults now records a long sweep through the frame worker.
-- What must hold:
--   1. A short sweep is still recorded at once.
--   2. A long one: partway through, the scan still counts as running and
--      nothing has been told it finished.
--   3. At the end every price is there, the full scan is stamped, and the
--      finish is told once.
--   4. The prices are the very ones the all-at-once way writes.
--   5. Stopped partway, the rest is written at once.

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
Suite.Keep({ "CreateFrame", "GetTime", "time", "C_Timer", "C_Item", "C_AuctionHouse" })

local rig = dofile(lfs_cwd .. "/tools/rig_scan_commit.lua")
local priceTables, Prices, Scanner, Count = rig.priceTables, rig.Prices, rig.Scanner, rig.Count

local function Sweep(count)
    local results = {}
    for i = 1, count do
        results[i] = { itemKey = { itemID = 50000 + i }, minPrice = 100 + i, totalQuantity = i }
    end
    return results
end

local function Begin(count, opts)
    rig.workers, rig.finished, rig.noted = {}, {}, nil
    Scanner.isScanning, Scanner.isBrowsing = true, true
    Scanner.scanStartedWall = time()
    Scanner:CommitBrowseResults(Sweep(count), opts or { ended = true })
end

local check = Suite.Check

print("")
print("a short sweep, at once")

Begin(Scanner.COMMIT_AT_ONCE)
check("no pass of the worker is started", #rig.workers == 0)
check("every item has a price", Count(Prices:GetTable()) == Scanner.COMMIT_AT_ONCE)
check("the scan is over and told once", Scanner.isScanning == false and #rig.finished == 1)

print("")
print("a long sweep, a few items a frame")

local LONG = Scanner.COMMIT_AT_ONCE + 150
rig.realm = "LongRealm-Alliance"
Begin(LONG)
check("one pass of the worker is started", #rig.workers == 1 and rig.workers[1]:IsRunning())
check("no price is written in that frame", Count(Prices:GetTable()) == 0)
check("the scan still counts as running", Scanner.isScanning == true and Scanner.isBrowsing == false)
check("nothing is told it finished yet", #rig.finished == 0 and rig.noted == nil)
check("no full scan is stamped yet", Prices:GetLastFullScan() == nil)

rig.workers[1]:Step(40)
check("forty items are written after a step of forty", Count(Prices:GetTable()) == 40)
check("and it is still running", Scanner.isScanning == true and #rig.finished == 0)

rig.workers[1]:Step(LONG)
check("stepped to the end, every item has a price", Count(Prices:GetTable()) == LONG)
check("the scan is over", Scanner.isScanning == false and Scanner.committing == nil)
check("the full scan is stamped", Prices:GetLastFullScan() == time())
check("the finish is told once, with the count", #rig.finished == 1 and rig.finished[1].items == LONG)
check("every item is marked as just scanned", rig.noted ~= nil and rig.noted.items[50001] == true)

print("")
print("the same prices as all at once")

local stepped = priceTables[rig.realm]
rig.realm = "OnceRealm-Alliance"
local limit = Scanner.COMMIT_AT_ONCE
Scanner.COMMIT_AT_ONCE = LONG
Begin(LONG)
Scanner.COMMIT_AT_ONCE = limit
check("written at once", #rig.workers == 0 and Count(Prices:GetTable()) == LONG)
local same = true
for itemID, record in pairs(priceTables[rig.realm]) do
    local other = stepped[itemID]
    for _, field in ipairs({ "market", "min", "rivalMin", "ownMin", "quantity", "seen", "scans" }) do
        if not other or other[field] ~= record[field] then same = false end
    end
end
check("every item's price is the same both ways", same)

print("")
print("stopped partway")

rig.realm = "StopRealm-Alliance"
Begin(LONG)
rig.workers[1]:Step(10)
check("ten items written when it stops", Count(Prices:GetTable()) == 10)
Scanner:CancelScan()
check("the rest is written at once", Count(Prices:GetTable()) == LONG)
check("the finish is told once", #rig.finished == 1 and rig.finished[1].items == LONG)
check("the scan is over", Scanner.isScanning == false and Scanner.committing == nil)
rig.workers[1]:Step(10)
check("the stopped pass writes nothing more", #rig.finished == 1)
