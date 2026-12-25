-- The auto scan's quick scan (the owner, 2026-10-28).
--
-- Auto Scan used to scan only when prices were two days old. Now, once a
-- visit, it asks for one quiet quick scan when the last scan is over fifteen
-- minutes old: never in a fight, never while the quick scan is cooling down,
-- and never page by page when it does not answer.

local rig = dofile(lfs_cwd .. "/tools/rig_quick_scan.lua")
local ns, settings, sendNext, SWORD, AXE = rig.ns, rig.settings, rig.sendNext, rig.SWORD, rig.AXE
ns.PrintRaw, ns.Debug = function() end, function() end
ns.Warn = function() end

ns.Util = {
    Comma = function(n) return tostring(n) end,
    FormatAge = function() return "" end,
    FormatAgeAgo = function() return "just now" end,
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

-- hooksecurefunc on a table: run the hook after the original. Put back
-- after OnEnable, since the suites share one Lua.
local savedHook = hooksecurefunc
hooksecurefunc = function(t, method, hook)
    local original = t[method]
    t[method] = function(...)
        local a, b, c = original(...)
        hook(...)
        return a, b, c
    end
end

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
Scanner.IsCommodity = function() return false end

local check = Suite.Check
local function said(text)
    for _, line in ipairs(rig.printed) do if line:find(text, 1, true) then return true end end
    return false
end

Scanner:OnEnable()
hooksecurefunc = savedHook

local lastScan, count = nil, 0
Prices.GetLastScan = function() return lastScan end
Prices.Count = function() return count end
ns.AHQueue.PlayerIsSelling = function() return false end
local fighting = false
local savedCombat = InCombatLockdown
InCombatLockdown = function() return fighting end
settings.autoScan = true

local function reset()
    rig.timers, rig.queue, rig.printed = {}, {}, {}
    Scanner.isScanning, Scanner.scanQueued, Scanner.browseQueued = false, false, false
    Scanner.isBrowsing, Scanner.awaitingReplicate, Scanner.quickOnly = false, false, false
    ns.db.lastReplicateRequest, ns.db.lastReplicateByOther = nil, nil
    rig.replicateCount = 0
    Scanner:AUCTION_HOUSE_SHOW()
end

print("\nthe auto scan's quick scan")

reset()
count, lastScan = 50, time() - 5 * 60
Scanner:ConsiderAutoScan()
check("a scan five minutes ago: nothing starts", #rig.queue == 0 and not Scanner.scanQueued)

reset()
count, lastScan = 50, time() - 20 * 60
local before = rig.replicateSent
Scanner:ConsiderAutoScan()
check("twenty minutes ago: a quick scan waits its turn", #rig.queue == 1 and Scanner.quickOnly == true)
check("and nothing is said in chat", #rig.printed == 0)
sendNext()
check("it is sent", rig.replicateSent == before + 1)
rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("and read", Prices:Get(SWORD) ~= nil and not Scanner.isScanning)
check("still quiet", #rig.printed == 0)

-- Once a visit, whatever happened.
local queued = #rig.queue
Scanner:ConsiderAutoScan()
check("not again on the same visit", #rig.queue == queued and not Scanner.scanQueued)

-- The quick scan cooling down: nothing, and no page-by-page sweep.
reset()
ns.db.lastReplicateRequest = time() - 60
Scanner:ConsiderAutoScan()
check("cooling down: nothing starts", #rig.queue == 0 and not Scanner.browseQueued)
check("nothing said", #rig.printed == 0)

-- No answer: it stands down quietly, still listening for a late one.
reset()
Scanner:ConsiderAutoScan()
sendNext()
local waits = live()
check("it waits for an answer", #waits == 1)
fire(waits[1])
check("no answer: no page-by-page sweep", not Scanner.isBrowsing and not Scanner.browseQueued)
check("the scan ends", not Scanner.isScanning)
check("nothing said", #rig.printed == 0)
check("a late answer is still listened for", Scanner.awaitingReplicate == true)
rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("and read when it comes", not Scanner.awaitingReplicate and not Scanner.isScanning)

-- An empty answer: the same.
reset()
Scanner:ConsiderAutoScan()
sendNext()
rig.replicateCount = 0
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("an empty answer: no sweep", not Scanner.isBrowsing and not Scanner.browseQueued and #rig.printed == 0)

-- An empty answer is not the end: the game can send the event with no rows
-- before the real ones. Taking it for the answer ended the auto scan a few
-- seconds in, said nothing, and threw away the rows that came after, with
-- the quick scan used up for fifteen minutes (a player's report, 2026-12-02).
check("an empty answer: still listening", Scanner.awaitingReplicate == true)
check("and still waiting its wait out", Scanner.isScanning == true and #live() == 1)
rig.replicateCount = #rig.rows
ns.db.lastReplicateAnswered = nil
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("the real rows after it are read", not Scanner.awaitingReplicate and not Scanner.isScanning
    and ns.db.lastReplicateAnswered ~= nil)
check("quietly", #rig.printed == 0)
check("and the wait is put away", #live() == 0)

-- Empty, and nothing after it: the wait runs out and it stands down quietly,
-- still listening.
reset()
Scanner:ConsiderAutoScan()
sendNext()
rig.replicateCount = 0
Scanner:REPLICATE_ITEM_LIST_UPDATE()
fire(live()[1])
check("empty then silence: the scan ends quietly", not Scanner.isScanning and #rig.printed == 0
    and not Scanner.browseQueued)
check("still listening for real rows", Scanner.awaitingReplicate == true)

-- The Scan button's quick scan coming back empty goes page by page at once,
-- and real rows after it still take over.
reset()
count, lastScan = 50, time() - 20 * 60
Scanner:StartFullScan()
sendNext()
rig.replicateCount = 0
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("the Scan button's empty answer: page by page", Scanner.browseQueued == true
    and said("came back empty"))
check("still listening behind it", Scanner.awaitingReplicate == true)
rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("real rows take over from the sweep", said("answered after all")
    and not Scanner.browseQueued and not Scanner.awaitingReplicate)

-- In a fight it waits.
reset()
fighting = true
Scanner:ConsiderAutoScan()
check("in a fight: nothing starts", #rig.queue == 0)
fighting = false

-- Turned off: nothing.
reset()
settings.autoScan = false
Scanner:ConsiderAutoScan()
check("Auto Scan off: nothing", #rig.queue == 0)
settings.autoScan = true

-- No prices at all: the full scan as before, page by page if it must.
reset()
count, lastScan = 0, nil
ns.db.lastReplicateRequest = time() - 60
Scanner:ConsiderAutoScan()
check("no prices: it scans anyway, page by page", Scanner.browseQueued == true)
check("and says so", said("no price data, so scanning automatically"))

-- The Scan button still says what it does.
reset()
count, lastScan = 50, time() - 20 * 60
Scanner:StartFullScan()
check("the Scan button still talks", said("asking for a quick full scan..."))
check("and is not quick only", Scanner.quickOnly == false)

-- The quick scan reads its own rows and leaves the game's search results
-- alone, so a list's search goes out while it runs.
print("\na list's Search All during the quiet quick scan")
ns.L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })
assert(loadfile(lfs_cwd .. "/Logic/ShoppingLists.lua"))("Blackthornes_TS", ns)
local Lists = ns.ShoppingLists
local savedHas = ns.Util.HasFunction
ns.Util.HasFunction = function(path)
    return path == "C_AuctionHouse.SearchForItemKeys" or path == "C_AuctionHouse.MakeItemKey"
        or savedHas(path)
end
local keysSent
C_AuctionHouse.MakeItemKey = function(itemID) return { itemID = itemID } end
C_AuctionHouse.SearchForItemKeys = function(keys) keysSent = keys end
local function listSearch() return Lists:SearchMany({ SWORD, AXE }, nil, 1) end
local function lastQueued(key)
    for i = #rig.queue, 1, -1 do if rig.queue[i].key == key then return rig.queue[i] end end
end

reset()
count, lastScan = 50, time() - 20 * 60
Scanner:ConsiderAutoScan()
sendNext()
check("the quick scan is out", Scanner.isScanning == true and Scanner.quickOnly == true)
local ok, why = listSearch()
check("Search All is not refused", ok == true and why == nil)
keysSent = nil
local search = lastQueued("ui-search")
check("its search goes out", search ~= nil and search.send() == true and keysSent and #keysSent == 2)
rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("the quick scan still reads its rows", Prices:Get(AXE) ~= nil and not Scanner.isScanning)

-- Waiting its turn in the queue: the same.
reset()
Scanner:ConsiderAutoScan()
check("the quick scan waits its turn", Scanner.scanQueued == true)
check("Search All goes out before it", (listSearch()))

-- The Scan button's quick scan can turn into a page-by-page sweep, which
-- the search would cut short: still refused.
reset()
Scanner:StartFullScan()
sendNext()
check("the Scan button's quick scan: refused", select(2, listSearch()) ~= nil and not listSearch())
reset()
Scanner:StartBrowseScan()
sendNext()
check("a page-by-page sweep: refused", not listSearch())
Scanner.isBrowsing, Scanner.isScanning = false, false
ns.Util.HasFunction = savedHas

InCombatLockdown = savedCombat
