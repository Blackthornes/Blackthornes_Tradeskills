-- The quick full scan that always gave way to the page-by-page one.
--
-- Reported 2026-10-03: a quick scan started, then the page-by-page scan took
-- over a few seconds later, though the last scan was hours old.
--
--  * The wait for the snapshot was six seconds. As the auction house filled
--    up the server took longer than that to build it, so every quick scan
--    timed out.
--  * The answer that came after was thrown away because the page-by-page
--    scan had started, so it never counted as answered either.

local rig = dofile(lfs_cwd .. "/tools/rig_quick_scan.lua")
local ns, priceTable, sendNext, SWORD = rig.ns, rig.priceTable, rig.sendNext, rig.SWORD
local AXE = rig.AXE
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end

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
time = os.time
local function live()
    local out = {}
    for _, t in ipairs(rig.timers) do if not t.cancelled and not t.fired then out[#out + 1] = t end end
    return out
end
local function fire(t) t.fired = true t.fn() end

assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Scanner.lua"))("Blackthornes_TS", ns)

local Prices, Scanner = ns.Prices, ns.Scanner
Scanner.isAuctionHouseOpen = true

ns.Util.NewWorker = function(opts)
    return { Start = function(_, items)
        for _, item in ipairs(items) do opts.onItem(item) end
        if opts.onDone then opts.onDone() end
    end, IsRunning = function() return false end }
end
ns.Util.UnitPriceFromStack = function(_, total) return total end

local check = Suite.Check
local function said(text)
    for _, line in ipairs(rig.printed) do if line:find(text, 1, true) then return true end end
    return false
end

print("\na quick full scan that is slow to answer")

-- The wait is long enough for a big auction house

Scanner:StartFullScan()
sendNext()
check("the quick scan was sent", rig.replicateSent == 1)
local wait = live()[1]
check("it waits longer than six seconds before giving up", wait and wait.seconds >= 20)

-- It answers inside the wait.
rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("the answer is read", Prices:Get(SWORD) ~= nil and Prices:Get(AXE) ~= nil)
check("no page-by-page scan started", not Scanner.isBrowsing and not Scanner.browseQueued and #rig.queue == 0)
check("the wait was stopped", wait.cancelled == true)
check("it counts as answered", ns.db.lastReplicateAnswered ~= nil)
check("and the scan is finished", not Scanner.isScanning and not Scanner.isReading)

-- An answer after the wait still takes over from the page-by-page scan

for k in pairs(priceTable) do priceTable[k] = nil end
rig.timers, rig.queue, rig.printed, rig.replicateCount = {}, {}, {}, 0
ns.db.lastReplicateRequest, ns.db.lastReplicateAnswered = nil, nil

Scanner:StartFullScan()
sendNext()
fire(live()[1]) -- no answer in time
check("the page-by-page scan waits its turn", Scanner.browseQueued == true)
sendNext() -- its first page goes out
check("and is running", Scanner.isBrowsing == true)

rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("the late answer is read", Prices:Get(SWORD) ~= nil)
check("chat says so", said("answered after all"))
check("the page-by-page scan is stopped", not Scanner.isBrowsing and not Scanner.browseQueued)
check("and leaves nothing waiting or timing", #rig.queue == 0 and #live() == 0)
check("it counts as answered", ns.db.lastReplicateAnswered ~= nil)

-- The first page of the stopped sweep landing afterwards is not paged on.
rig.browseResults = { { itemKey = { itemID = 123 }, minPrice = 10, totalQuantity = 1 } }
Scanner:OnBrowseResults()
check("a page landing after the stop asks for no more", #rig.queue == 0 and not Scanner.isBrowsing)

-- An answer after the page-by-page scan finished is still read

for k in pairs(priceTable) do priceTable[k] = nil end
rig.timers, rig.queue, rig.printed, rig.replicateCount, rig.browseResults, rig.full = {}, {}, {}, 0, {}, false
ns.db.lastReplicateRequest, ns.db.lastReplicateAnswered = nil, nil

Scanner:StartFullScan()
sendNext()
fire(live()[1])
sendNext()
rig.browseResults = { { itemKey = { itemID = 123 }, minPrice = 10, totalQuantity = 1 } }
rig.full = true
Scanner:OnBrowseResults()
check("the page-by-page scan finished", not Scanner.isScanning)

rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("the snapshot arriving later is read", Prices:Get(SWORD) ~= nil)
check("and the scan is finished again", not Scanner.isScanning and not Scanner.isReading)

-- A second answer to the same request is not read twice.
for k in pairs(priceTable) do priceTable[k] = nil end
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("one request is read once", Prices:Get(SWORD) == nil)

-- Somebody else's quick scan, or one after the auction house closed

Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("an answer the addon did not ask for is left alone", Prices:Get(SWORD) == nil and not Scanner.isScanning)

ns.db.lastReplicateRequest = nil
Scanner:StartFullScan()
sendNext()
Scanner:CancelScan()
Scanner:REPLICATE_ITEM_LIST_UPDATE()
-- The game counted the scan when it was sent, so its answer is kept
-- (tools/test_quickscanwaiting.lua).
check("an answer after the scan was cancelled is still read", Prices:Get(SWORD) ~= nil and not Scanner.isScanning)
