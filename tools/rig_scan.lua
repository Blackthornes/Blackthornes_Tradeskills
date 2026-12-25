-- An auction house scan whose requests and timers are run by hand.

local rig = {}
local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
rig.warnings = {}
ns.Warn = function(msg) rig.warnings[#rig.warnings + 1] = msg end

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

local settings = {}
local priceTable = {}
ns.Config = {
    Get = function(_, k) return settings[k] end,
    GetPriceTable = function() return priceTable end,
    GetRealmKey = function() return "TestRealm" end,
}
ns.Compat = { Get = function() return { auction = { hasReplicate = true, hasBrowseQuery = true } } end }
ns.db = {}
ns.Auctions = { GetOwnMinPrice = function() return nil end }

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

local ui = { completes = 0, progress = nil }

time = os.time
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

assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Scanner.lua"))("Blackthornes_TS", ns)

local Prices, Scanner = ns.Prices, ns.Scanner
Scanner.isAuctionHouseOpen = true

local function addPage(n)
    for i = 1, 50 do
        local id = 10000 + n * 100 + i
        rig.browseResults[#rig.browseResults + 1] = { itemKey = { itemID = id }, minPrice = 100 + i, totalQuantity = 5 }
    end
end

rig.ns, rig.priceTable, rig.sendNext, rig.ui, rig.Prices = ns, priceTable, sendNext, ui, Prices
rig.Scanner, rig.addPage = Scanner, addPage
return rig
