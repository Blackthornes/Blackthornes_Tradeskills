-- A quick full scan stopped before its answer came still gets read.
--
-- A player's report (2026-11-22): the quick full scan often stopped halfway,
-- saved no prices and still used up its 15 minute wait.
-- The game counts a quick scan when it is sent. Stopping one while
-- it waited for its answer (Cancel, or shutting the auction house, and the
-- auto scan sends one by itself on the way in) threw the answer away, so
-- the wait was spent for no prices. Shutting the auction house while the
-- rows were read kept only the ones read so far.
--
--  * A stopped scan's answer is read when it comes, quietly.
--  * An answer that comes with the auction house shut, and rows cut short
--    by shutting it, are read on the way back in, within five minutes.

local rig = dofile(lfs_cwd .. "/tools/rig_quick_scan.lua")
local ns, priceTable, sendNext, SWORD = rig.ns, rig.priceTable, rig.sendNext, rig.SWORD
local AXE = rig.AXE
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.PrintRaw, ns.Debug = function() end, function() end

ns.Util = {
    Clamp = function(v, l, h) return math.max(l, math.min(h, v)) end,
    Count = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end,
    Comma = function(n) return tostring(n) end,
    FormatMoney = function(c) return tostring(c) end,
    FormatAge = function() return "" end,
    FormatAgeAgo = function() return "just now" end,
    GetItemLabel = function(i) return "item" .. tostring(i) end,
    HasFunction = function(path)
        return path == "C_AuctionHouse.SendBrowseQuery"
            or path == "C_AuctionHouse.HasFullBrowseResults"
    end,
    WhenAuctionReady = function(action) action() end,
}
ns.Auctions = { GetOwnMinPrice = function() return nil end }

local now = 100000
time = function() return now end

assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Scanner.lua"))("Blackthornes_TS", ns)

local Prices, Scanner = ns.Prices, ns.Scanner
Scanner.isAuctionHouseOpen = true

-- A worker that reads `stopAfter` rows and then waits, the way a read
-- spread over frames is still going when the auction house shuts.
local stopAfter
ns.Util.NewWorker = function(opts)
    local running = false
    local w = {}
    function w:IsRunning() return running end
    function w:Cancel()
        if not running then return end
        running = false
        if opts.onCancel then opts.onCancel() end
    end
    function w:Start(items)
        running = true
        for i, item in ipairs(items) do
            if stopAfter and i > stopAfter then return end
            opts.onItem(item)
        end
        running = false
        if opts.onDone then opts.onDone() end
    end
    return w
end
ns.Util.UnitPriceFromStack = function(_, total) return total end
ns.Util.GetMaxStackSize = function() return 20 end
Scanner.IsCommodity = function() return false end
Scanner.GetCommodityStatus = function() return false end

local check = Suite.Check
local function wipe() for k in pairs(priceTable) do priceTable[k] = nil end end
local function fresh()
    wipe()
    for i = #rig.queue, 1, -1 do rig.queue[i] = nil end
    for i = #rig.printed, 1, -1 do rig.printed[i] = nil end
    now = now + 3600
    ns.db.lastReplicateRequest = nil
    Scanner.replicateUnread, Scanner.stoppedWaiting, Scanner.awaitingReplicate = nil, nil, false
    Scanner.isAuctionHouseOpen = true
    stopAfter = nil
    rig.replicateCount = 0
end

print("\na quick full scan stopped while it waited for its answer")

--------------------------------------------------------------------------------
-- Cancel, then the answer comes
--------------------------------------------------------------------------------

fresh()
Scanner:StartFullScan()
sendNext()
check("the quick scan was sent and the wait began", rig.replicateSent == 1 and Scanner:GetSnapshotCooldown() ~= nil)
Scanner:CancelScan()
check("Cancel stops the scan", not Scanner.isScanning)

for i = #rig.printed, 1, -1 do rig.printed[i] = nil end
rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("its answer is still read", Prices:Get(SWORD) ~= nil and Prices:Get(AXE) ~= nil)
check("as a full scan", Prices:GetLastScan() == now)
check("without a word in chat", #rig.printed == 0)
check("no page-by-page scan started", not Scanner.isBrowsing and not Scanner.browseQueued and #rig.queue == 0)
check("and the scan is over", not Scanner.isScanning and not Scanner.isReading)

wipe()
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("a second answer nobody asked for is left alone", Prices:Get(SWORD) == nil)

-- A stopped scan that comes back empty starts nothing.
fresh()
Scanner:StartFullScan()
sendNext()
Scanner:CancelScan()
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("an empty answer to a stopped scan starts no page-by-page scan",
    not Scanner.isScanning and not Scanner.browseQueued and #rig.queue == 0)

--------------------------------------------------------------------------------
-- The auction house shuts while it waits
--------------------------------------------------------------------------------

print("\nthe auction house shut before the answer came")

fresh()
Scanner:StartFullScan()
sendNext()
Scanner:AUCTION_HOUSE_CLOSED()
rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("nothing is read with the auction house shut", Prices:Get(SWORD) == nil and not Scanner.isReading)

now = now + 60
Scanner:AUCTION_HOUSE_SHOW()
check("opening it again reads the answer", Scanner:ReadWaitingSnapshot() == true)
check("every row", Prices:Get(SWORD) ~= nil and Prices:Get(AXE) ~= nil)
check("and it is not read twice", Scanner:ReadWaitingSnapshot() == false)

-- Back too late: the rows are old news.
fresh()
Scanner:StartFullScan()
sendNext()
Scanner:AUCTION_HOUSE_CLOSED()
rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
now = now + Scanner.REREAD_WITHIN + 1
Scanner:AUCTION_HOUSE_SHOW()
check("after five minutes the old rows are left alone",
    Scanner:ReadWaitingSnapshot() == false and Prices:Get(SWORD) == nil)

--------------------------------------------------------------------------------
-- The auction house shuts while the rows are read
--------------------------------------------------------------------------------

print("\nthe auction house shut while the rows were read")

fresh()
Scanner:StartFullScan()
sendNext()
rig.replicateCount = #rig.rows
stopAfter = 1
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("the read is under way", Scanner.isReading == true)
Scanner:AUCTION_HOUSE_CLOSED()
check("the row read so far is kept", Prices:Get(SWORD) ~= nil and Prices:Get(AXE) == nil)
check("it is not a full scan yet", Prices:GetLastScan() ~= now)

stopAfter = nil
now = now + 30
Scanner:AUCTION_HOUSE_SHOW()
check("opening it again reads the rest", Scanner:ReadWaitingSnapshot() == true and Prices:Get(AXE) ~= nil)
check("now it is a full scan", Prices:GetLastScan() == now)

-- The game no longer hands the rows out.
fresh()
Scanner:StartFullScan()
sendNext()
rig.replicateCount = #rig.rows
stopAfter = 1
Scanner:REPLICATE_ITEM_LIST_UPDATE()
Scanner:AUCTION_HOUSE_CLOSED()
stopAfter = nil
local lastScan = Prices:GetLastScan()
local keep = rig.rows
rig.rows = {}
now = now + 30
Scanner:AUCTION_HOUSE_SHOW()
Scanner:ReadWaitingSnapshot()
rig.rows = keep
check("rows the game will not hand out again stamp no scan",
    Prices:GetLastScan() == lastScan and not Scanner.isScanning and not Scanner.isReading)

-- A scan read to its end leaves nothing to read again.
fresh()
Scanner:StartFullScan()
sendNext()
rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
Scanner:AUCTION_HOUSE_CLOSED()
Scanner:AUCTION_HOUSE_SHOW()
check("a finished scan is not read again", Scanner:ReadWaitingSnapshot() == false)
