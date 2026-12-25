-- Snipe with My Lists: an item you now have enough of.
--
-- Bought or looted enough of an item while Snipe runs, and it was only
-- taken off the pool: the pass already laid out went on asking for it, and
-- its answers still put it up as a deal. The place in the pass also went
-- back to the start whenever it was past the shorter pool. What must hold:
--   1. The rest of the pass leaves the item out and goes on from its place.
--   2. An answer already on its way does not show it as a find.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.Util = { HasFunction = function() return true end }
ns.Print = function() end
ns.Notice = { Show = function() end }
ns.RegisterEvent = function() return true end
ns.db = {}
local settings = { snipeCap = 100000000, snipePct = 70, snipeWatch = "lists", snipeSound = false }
ns.Config = { Get = function(_, k) return settings[k] end }

Suite.Keep({ "C_Timer", "GetTime", "AuctionHouseFrame", "C_AuctionHouse", "C_Item" })
local clock, timers = 1000, {}
GetTime = function() return clock end
C_Timer = { After = function(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn } end }
AuctionHouseFrame = nil
local function Pass(seconds)
    local stop = clock + seconds
    for _ = 1, 100 do
        table.sort(timers, function(a, b) return a.at < b.at end)
        if not timers[1] or timers[1].at > stop then break end
        local due = table.remove(timers, 1)
        clock = math.max(clock, due.at)
        due.fn()
    end
    clock = stop
end

assert(loadfile(lfs_cwd .. "/Logic/Snipe.lua"))("Blackthornes_TS", ns)
local Snipe, check = ns.Snipe, Suite.Same
Snipe.noReady = true

local COUNT = Snipe.BATCH_MOST * 2 + 10
local owned = {}
ns.Inventory = { GetOwnedCount = function(_, id) return owned[id] or 0 end }
ns.Prices = { GetValue = function() return 1000 end }
ns.ShoppingLists = { version = 1 }
C_Item = { GetItemInfoInstant = function() return nil end }
Snipe.ListItems = function()
    local items, order = {}, {}
    for id = 1, COUNT do items[id] = { id = id, want = 5, own = 100 } order[id] = id end
    return items, order
end

local requests = {}
ns.AHQueue = {
    BUDGET_MAX = 8, PRIORITY = { urgent = 10, scan = 90 },
    RecentSendCount = function() return 0 end,
    Request = function(_, r) requests[r.key] = r; return true end,
    Cancel = function(_, key) requests[key] = nil; return true end,
}
local asked, rows = {}, {}
C_AuctionHouse = {
    MakeItemKey = function(id) return { itemID = id } end,
    SearchForItemKeys = function(keys)
        asked = {}
        for _, k in ipairs(keys) do asked[#asked + 1] = k.itemID end
    end,
    GetBrowseResults = function() return rows end,
    HasFullBrowseResults = function() return true end,
}
local function Send()
    for _ = 1, 20 do
        local request = requests.snipe
        requests.snipe = nil
        if request and request.send() then return true end
        Pass(1)
    end
end
local function Answer(price)
    rows = {}
    for _, id in ipairs(asked) do
        rows[#rows + 1] = { itemKey = { itemID = id }, minPrice = price, totalQuantity = 50 }
    end
    Snipe:OnBrowseResults()
end

Snipe:Start()
local times, met, late = {}, nil, nil
assert(Send(), "the first search goes out")
for _, id in ipairs(asked) do times[id] = (times[id] or 0) + 1 end
-- Two items of this pass still to come, and one just asked about.
late = asked[1]
local soFar = {}
for _, id in ipairs(asked) do soFar[id] = true end
for id = 1, COUNT do if not soFar[id] then met = id break end end
assert(met, "the pass has more to ask about")
owned[met], owned[late] = 5, 5
Answer(50)
local shown = {}
for _, find in ipairs(Snipe:Finds()) do shown[find.itemID] = true end
check("an item you got enough of since is not a find", shown[late], nil)
check("the others are", shown[asked[2]], true)

for _ = 1, 10 do
    if not Send() then break end
    local again = false
    for _, id in ipairs(asked) do
        if times[id] then again = true end
    end
    if again then break end
    for _, id in ipairs(asked) do times[id] = (times[id] or 0) + 1 end
    Answer(500)
end
check("the rest of the pass leaves it out", times[met], nil)
local checked = 0
for _ in pairs(times) do checked = checked + 1 end
check("and everything else came up once before a new pass", checked, COUNT - 1)
Snipe:Stop()
