-- Another addon's quick full scan.
--
-- The quick full scan can be asked for about once every fifteen minutes,
-- and another addon asking first uses that up. Tradeskills asked anyway,
-- heard nothing, and only gave way to the page-by-page scan half a minute
-- later (2026-10-20). Now it notices the other request and goes straight
-- to pages, saying so.

local rig = dofile(lfs_cwd .. "/tools/rig_quick_scan.lua")
local ns, priceTable, sendNext, SWORD = rig.ns, rig.priceTable, rig.sendNext, rig.SWORD
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
local warnings = {}
ns.PrintRaw, ns.Debug = function() end, function() end
ns.Warn = function(msg) warnings[#warnings + 1] = msg end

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

local ui = { completes = 0, progress = nil }
ns.UI = {
    SetScanProgress = function(_, f) ui.progress = f end,
    OnScanComplete = function() ui.completes = ui.completes + 1 ui.progress = nil end,
}

time = os.time
local function live()
    local out = {}
    for _, t in ipairs(rig.timers) do if not t.cancelled and not t.fired then out[#out + 1] = t end end
    return out
end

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
ns.Util.GetMaxStackSize = function() return 20 end
Scanner.IsCommodity = function() return false end
Scanner.GetCommodityStatus = function() return false end

local check = Suite.Check
local function said(text)
    for _, line in ipairs(rig.printed) do if line:find(text, 1, true) then return true end end
    return false
end

Scanner:OnEnable()
hooksecurefunc = savedHook

print("\nanother addon's quick full scan")

-- Our own quick scan is not taken for another addon's.
Scanner:StartFullScan()
sendNext()
check("our own quick scan was sent", rig.replicateSent == 1)
check("and is not counted as another addon's", not ns.db.lastReplicateByOther)
rig.replicateCount = #rig.rows
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("and is read", Prices:Get(SWORD) ~= nil and not Scanner.isScanning)

-- Another addon asks.
for k in pairs(priceTable) do priceTable[k] = nil end
rig.timers, rig.queue, rig.printed, rig.replicateCount = {}, {}, {}, 0
ns.db.lastReplicateRequest, ns.db.lastReplicateAnswered = nil, nil
C_AuctionHouse.ReplicateItems()
check("another addon's request is noticed", ns.db.lastReplicateByOther == true)
check("and starts the cooldown", Scanner:GetSnapshotCooldown() ~= nil)

local before = rig.replicateSent
Scanner:StartFullScan()
check("chat says what happened",
    said("Another addon just did a full scan, so doing a page by page scan instead."))
check("no quick scan of our own is asked for", rig.replicateSent == before and #rig.queue == 1)
check("the page-by-page scan waits its turn", Scanner.browseQueued == true)
sendNext()
check("and runs", Scanner.isBrowsing == true)
local quickWait = false
for _, t in ipairs(live()) do if t.seconds >= 20 then quickWait = true end end
check("with no half-minute wait for an answer", not quickWait)

-- With Auctionator loaded, chat says how to get the quick scan back.
Scanner:StopBrowse()
Scanner.isScanning = false
rig.timers, rig.queue, rig.printed = {}, {}, {}
Auctionator = {}
Scanner:StartFullScan()
Auctionator = nil
check("with Auctionator loaded, chat says to turn off its scan",
    said("Turn off Auctionator's scan when the auction house opens to get the quick scan back."))
check("and still scans page by page", Scanner.browseQueued == true)
sendNext()

-- Its answer is still left alone.
rig.replicateCount = #rig.rows
Scanner:StopBrowse()
Scanner.isScanning = false
Scanner:REPLICATE_ITEM_LIST_UPDATE()
check("another addon's answer is left alone", Prices:Get(SWORD) == nil)

-- Once the cooldown is ours again, the old line comes back.
rig.timers, rig.queue, rig.printed = {}, {}, {}
ns.db.lastReplicateRequest = time() - 20 * 60
Scanner:StartFullScan()
sendNext()
check("after the cooldown our quick scan goes again", rig.replicateSent == before + 1)
check("and the flag is cleared", not ns.db.lastReplicateByOther)
