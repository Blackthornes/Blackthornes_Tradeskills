-- The page-by-page scan that "stopped answering" at page 8, and the quick
-- full scan cooldown nobody had started.
--
-- Reported 2026-09-26: the quick full scan said to wait 13 minutes with no
-- scan for hours, then the page-by-page scan gave up at page 8
-- with the progress bar stuck at 40%.
--
--  * The no-answer timer was armed once, on the first query, and never again.
--    Paging is paced at eight requests in fifteen seconds, so a healthy sweep
--    reached page 8 just as that one timer ran out.
--  * When it did run out it cleared the flags and nothing else: the pages read
--    were thrown away and the progress bar was never hidden.
--  * The quick scan's cooldown was stamped when the scan was queued, so one
--    that waited behind posting and gave up, or was cancelled by closing the
--    auction house, still started a fifteen minute wait.

local rig = dofile(lfs_cwd .. "/tools/rig_scan.lua")
local ns, priceTable, sendNext, ui = rig.ns, rig.priceTable, rig.sendNext, rig.ui
local Prices, Scanner, addPage = rig.Prices, rig.Scanner, rig.addPage
local printed = {}
ns.Print = function(msg) printed[#printed + 1] = msg end
ns.PrintRaw, ns.Debug = function() end, function() end
local function giveUpNext()
    local req = table.remove(rig.queue, 1)
    assert(req, "nothing was waiting to give up")
    if req.onGiveUp then req.onGiveUp() end
end
ns.UI = {
    SetScanProgress = function(_, f) ui.progress = f end,
    OnScanComplete = function() ui.completes = ui.completes + 1 ui.progress = nil end,
}
local function live()
    local out = {}
    for _, t in ipairs(rig.timers) do if not t.cancelled and not t.fired then out[#out + 1] = t end end
    return out
end
local function fire(t) t.fired = true t.fn() end

local check = Suite.Check

print("\npage-by-page scan and the quick scan cooldown")

--------------------------------------------------------------------------------
-- A healthy sweep past page 8 is not declared dead
--------------------------------------------------------------------------------

Scanner:StartBrowseScan()
sendNext() -- the first query

for page = 1, 8 do
    addPage(page)
    Scanner:OnBrowseResults()
    sendNext() -- the next page is asked for when the budget allows
end

local waiting = live()
check("only one no-answer timer is running after 8 pages", #waiting == 1)
check("and it is the one for the page just asked for, not the first query",
    waiting[1] == rig.timers[#rig.timers])
check("the first query's timer was stopped when its page arrived", rig.timers[1].cancelled == true)
check("the sweep is still going", Scanner.isBrowsing == true and #rig.warnings == 0)

-- The sweep finishes normally.
addPage(9)
rig.full = true
Scanner:OnBrowseResults()
check("a sweep that finishes clears the progress bar", ui.completes == 1 and not Scanner.isScanning)
check("and records all nine pages", Prices:Get(10901) ~= nil and Prices:Get(10101) ~= nil)
check("and leaves no timer behind", #live() == 0)

--------------------------------------------------------------------------------
-- A page that really never answers ends the scan cleanly
--------------------------------------------------------------------------------

for k in pairs(priceTable) do priceTable[k] = nil end
rig.browseResults, rig.full, rig.timers, rig.warnings, rig.queue = {}, false, {}, {}, {}
ui.completes = 0

Scanner:StartBrowseScan()
sendNext()
for page = 1, 3 do
    addPage(page)
    Scanner:OnBrowseResults()
    sendNext()
end
check("the progress bar moved", ui.progress ~= nil)

fire(live()[1]) -- page 4 never comes

check("the scan says it stopped", #rig.warnings == 1)
check("the scan is no longer running", not Scanner.isScanning and not Scanner.isBrowsing)
check("the progress bar is cleared and the Scan button given back", ui.completes == 1)
check("the pages that were read are kept", Prices:Get(10301) ~= nil and Prices:Get(10101) ~= nil)

--------------------------------------------------------------------------------
-- A sweep reads past 40 pages, to the end of the auction house
--------------------------------------------------------------------------------

-- The owner said build it (2026-12-06): a page-by-page scan stopped at 40
-- pages, about 2,000 rows, and everything on later pages kept the price of
-- the scan before. Crafts showed a profit on those old prices.
for k in pairs(priceTable) do priceTable[k] = nil end
rig.browseResults, rig.full, rig.timers, rig.warnings, rig.queue, printed = {}, false, {}, {}, {}, {}
ui.completes = 0
ns.db.lastFullScanByRealm = nil
ns.db.lastFullScan = nil
ns.db.lastCappedScanByRealm = nil
-- The last whole scan saw 5,000 items: about 100 pages.
ns.db.sweepSeenByRealm = { TestRealm = 5000 }

Scanner:StartBrowseScan()
sendNext()
for page = 1, 60 do
    addPage(page)
    if page == 60 then rig.full = true end
    Scanner:OnBrowseResults()
    if page == 30 then
        check("the bar is still filling at page 30 of about 100",
            ui.progress and ui.progress > 0.25 and ui.progress < 0.35)
    end
    if page < 60 then sendNext() end
end

check("the sweep ran to the last page", not Scanner.isScanning and #rig.queue == 0 and ui.completes == 1)
check("page 60 is priced", Prices:Get(16001) ~= nil)
check("it is a full scan", Prices:GetLastFullScan() ~= nil)
check("chat says the scan is complete", (printed[#printed] or ""):find("scan complete", 1, true) ~= nil)
check("and it is not remembered as stopped at the limit", ns.db.lastCappedScanByRealm == nil)
ns.db.sweepSeenByRealm = nil

--------------------------------------------------------------------------------
-- Leaving the auction house midway keeps the pages read
--------------------------------------------------------------------------------

-- A sweep of the whole auction house takes minutes. Walking away used to
-- throw every page away.
for k in pairs(priceTable) do priceTable[k] = nil end
rig.browseResults, rig.full, rig.timers, rig.warnings, rig.queue, printed = {}, false, {}, {}, {}, {}
ui.completes = 0
ns.db.lastFullScanByRealm = nil

Scanner:StartBrowseScan()
sendNext()
for page = 1, 3 do
    addPage(page)
    Scanner:OnBrowseResults()
    sendNext()
end
Scanner:AUCTION_HOUSE_CLOSED()
Scanner.isAuctionHouseOpen = true

check("the three pages read are priced", Prices:Get(10301) ~= nil and Prices:Get(10101) ~= nil)
check("the scan is over", not Scanner.isScanning and not Scanner.isBrowsing and ui.completes == 1)
check("it is not a full scan", Prices:GetLastFullScan() == nil)
check("chat says it stopped early", (printed[#printed] or ""):find("stopped early", 1, true) ~= nil)

--------------------------------------------------------------------------------
-- Rows the game hands over with a page are not read again
--------------------------------------------------------------------------------

-- The results grow with every page. Reading all of them again for each
-- page is thousands of rows a page late in a long sweep.
for k in pairs(priceTable) do priceTable[k] = nil end
rig.browseResults, rig.full, rig.timers, rig.warnings, rig.queue, printed = {}, false, {}, {}, {}, {}
ui.completes = 0
local reads = 0
local readAll = C_AuctionHouse.GetBrowseResults
C_AuctionHouse.GetBrowseResults = function() reads = reads + 1 return readAll() end

Scanner:StartBrowseScan()
sendNext()
addPage(1)
Scanner:OnBrowseResults("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
sendNext()
for page = 2, 5 do
    local added = {}
    for i = 1, 50 do
        added[i] = { itemKey = { itemID = 10000 + page * 100 + i }, minPrice = 100 + i, totalQuantity = 5 }
    end
    if page == 5 then rig.full = true end
    Scanner:OnBrowseResults("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", added)
    if page < 5 then sendNext() end
end
C_AuctionHouse.GetBrowseResults = readAll

check("the whole list was read once, for the first page", reads == 1)
check("every page is priced", Prices:Get(10101) ~= nil and Prices:Get(10550) ~= nil)
check("and the sweep finished as a full scan", ui.completes == 1 and Prices:GetLastFullScan() ~= nil)

--------------------------------------------------------------------------------
-- A sweep stopped at the page limit is not a full scan
--------------------------------------------------------------------------------

-- The limit is now only a stop for a sweep that never says it is whole.
-- Stamped as a full scan, it hid the deals on the pages it never reached:
-- they looked older than the scan.
for k in pairs(priceTable) do priceTable[k] = nil end
rig.browseResults, rig.full, rig.timers, rig.warnings, rig.queue, printed = {}, false, {}, {}, {}, {}
ui.completes = 0
ns.db.lastFullScanByRealm = nil
ns.db.lastFullScan = nil

local LIMIT = Scanner.MAX_BROWSE_PAGES
check("the limit is far past 40 pages", type(LIMIT) == "number" and LIMIT >= 300)
Scanner:StartBrowseScan()
sendNext()
for page = 1, LIMIT do
    addPage(page)
    Scanner:OnBrowseResults()
    if page < LIMIT then sendNext() end
end

check("paging stops at the limit", not Scanner.isScanning and #rig.queue == 0 and ui.completes == 1)
check("the pages read are kept", Prices:Get(14001) ~= nil)
check("it is not stamped as a full scan", Prices:GetLastFullScan() == nil)
local said = printed[#printed] or ""
check("chat says it stopped at the page limit", said:find("page limit", 1, true) ~= nil)
check("and not that the scan is complete", said:find("scan complete", 1, true) == nil)
check("but it is remembered, so the automatic scan does not repeat it at once",
    ns.db.lastCappedScanByRealm and ns.db.lastCappedScanByRealm.TestRealm ~= nil)
local lastScan, wasCapped = Prices:GetLastScan()
check("it counts as the last scan for the header and the deal lists",
    lastScan == ns.db.lastCappedScanByRealm.TestRealm and wasCapped == true)

-- One the game says is whole on its last page is still a full scan.
rig.browseResults, rig.full, rig.queue, printed = {}, false, {}, {}
Scanner:StartBrowseScan()
sendNext()
addPage(1)
rig.full = true
Scanner:OnBrowseResults()
check("a sweep that reaches the end is stamped", Prices:GetLastFullScan() ~= nil)

--------------------------------------------------------------------------------
-- The quick scan cooldown starts only when the scan is really sent
--------------------------------------------------------------------------------

rig.queue, ui.completes = {}, 0
ns.db.lastReplicateRequest = nil

Scanner:StartFullScan()
check("queuing the quick scan does not start its cooldown", ns.db.lastReplicateRequest == nil)

giveUpNext() -- it waited behind posting and gave up
check("a quick scan that was never sent leaves no cooldown", Scanner:GetSnapshotCooldown() == nil)

Scanner:StartFullScan()
Scanner:CancelScan() -- the auction house was closed while it waited
check("a quick scan cancelled before sending leaves no cooldown", Scanner:GetSnapshotCooldown() == nil)

Scanner:StartFullScan()
sendNext()
check("a quick scan actually sent starts the cooldown",
    rig.replicateSent == 1 and Scanner:GetSnapshotCooldown() ~= nil)
