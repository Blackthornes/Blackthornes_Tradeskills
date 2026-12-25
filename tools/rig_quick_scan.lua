-- An auction house whose requests and timers are run by hand, for the suites
-- about the quick scan.

local rig = {}
local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
rig.printed = {}
ns.Print = function(msg) rig.printed[#rig.printed + 1] = msg end

local settings = {}
local priceTable = {}
ns.Config = {
    Get = function(_, k) return settings[k] end,
    GetPriceTable = function() return priceTable end,
    GetRealmKey = function() return "TestRealm" end,
}
ns.Compat = { Get = function() return { auction = { hasReplicate = true, hasBrowseQuery = true } } end }
ns.db = {}

-- A queue that holds requests until the test says the budget lets one go,
-- which is what the real one does eight times in any fifteen seconds.
rig.queue = {}
ns.AHQueue = {
    PRIORITY = { urgent = 10, normal = 50, scan = 90 },
    Request = function(_, req) rig.queue[#rig.queue + 1] = req return true end,
    Cancel = function(_, key)
        for i = #rig.queue, 1, -1 do if rig.queue[i].key == key then table.remove(rig.queue, i) end end
    end,
}
local function sendNext()
    local req = table.remove(rig.queue, 1)
    assert(req, "nothing was waiting to be sent")
    return req.send()
end
GetTime = function() return 1000 end

-- Timers are kept so the test can run one out. A cancelled one never fires.
rig.timers = {}
C_Timer = {
    NewTimer = function(seconds, fn)
        local t = { seconds = seconds, fn = fn }
        t.Cancel = function() t.cancelled = true end
        rig.timers[#rig.timers + 1] = t
        return t
    end,
    After = function() end,
}

Enum = { ItemCommodityStatus = { Commodity = 2 }, BagIndex = {} }
UnitName = function() return "Tester" end
GetRealmName = function() return "TestRealm" end

rig.browseResults, rig.full = {}, false
rig.replicateSent = 0
C_AuctionHouse = {
    GetBrowseResults = function() return rig.browseResults end,
    HasFullBrowseResults = function() return rig.full end,
    RequestMoreBrowseResults = function() return true end,
    SendBrowseQuery = function() return true end,
    ReplicateItems = function() rig.replicateSent = rig.replicateSent + 1 end,
}

local SWORD, AXE = 9999, 9998
rig.rows = { { 1, 5000, SWORD }, { 1, 7000, AXE } }
rig.replicateCount = 0
C_AuctionHouse.GetNumReplicateItems = function() return rig.replicateCount end
C_AuctionHouse.GetReplicateItemInfo = function(index)
    local row = rig.rows[index + 1]
    if not row then return nil end
    return "x", 0, row[1], 1, true, 1, "", 0, 0, row[2], 0, false, nil,
        "Rival", "Rival-TestRealm", 0, row[3], true
end

rig.ns, rig.settings, rig.priceTable, rig.sendNext = ns, settings, priceTable, sendNext
rig.SWORD, rig.AXE = SWORD, AXE
return rig
