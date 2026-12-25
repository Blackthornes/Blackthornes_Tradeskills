-- The auction house asks for less: the same answers as before, for fewer
-- questions. Counts, never times.

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(("  %s  %-62s %s"):format(ok and "ok  " or "FAIL", label,
        ok and "" or ("got " .. tostring(got) .. ", want " .. tostring(want))))
end

local GLOBALS = { "C_Container", "C_Item", "C_AuctionHouse", "C_Timer", "ItemLocation", "CreateFrame",
    "GetTime", "time", "hooksecurefunc", "AuctionHouseFrame" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end
local function Load(ns, file) return assert(loadfile(lfs_cwd .. "/" .. file))("Blackthornes_TS", ns) end
local function NewSpace()
    local ns = { db = {}, COLORS = setmetatable({}, { __index = function() return "ffffffff" end }) }
    ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
    ns.RegisterCommand, ns.Print, ns.Debug, ns.Warn, ns.PrintRaw = noop, noop, noop, noop, noop
    ns.RegisterEvent = function() return true end
    return ns
end

local function Stub(fields)
    return setmetatable(fields or {}, { __index = function(self, key)
        if type(key) ~= "string" or not key:match("^%u") then return nil end
        rawset(self, key, noop)
        return noop
    end })
end
CreateFrame = function() return Stub() end
local clock = 1000
GetTime = function() return clock end
time = function() return 1800000000 + clock end
C_Timer = { After = noop, NewTicker = function() return Stub() end }

--------------------------------------------------------------------------------
print("")
print("a vendor pays more")

local bagReads = 0
local bags = { [0] = { { itemID = 11, stackCount = 5 }, { itemID = 12, stackCount = 1 }, { itemID = 13, stackCount = 2 } } }
C_Container = {
    GetContainerNumSlots = function(bag) return bags[bag] and #bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot) bagReads = bagReads + 1; return bags[bag] and bags[bag][slot] end,
}
C_Item = { GetItemInfo = function(id) return "item" .. id, nil, 1, 1, 1, "", "", 20, "", "", 0, 0, 0, 0 end,
    RequestLoadItemDataByID = noop }
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot)
    return { bag = bag, slot = slot, IsValid = function() return true end }
end }

do
    local ns = NewSpace()
    ns.Config = { Get = function(_, key) if key == "auctionCut" then return 0.05 end end, GetPriceTable = function() return {} end }
    ns.Scanner = { isAuctionHouseOpen = true, IsCommodity = function() return false end }
    ns.Prices, ns.Inventory = { GetValue = noop }, { GetCarriedBags = function() return { 0 } end, GetBagCount = function() return 1 end }
    Load(ns, "Core/Util.lua") Load(ns, "Logic/Posting.lua")
    local Posting = ns.Posting
    local worth, asked = {}, 0
    ns.Disenchant = { GetValue = function(_, id) asked = asked + 1; return worth[id] end }

    -- Every mix against the rule said the long way round.
    local wrong = 0
    for _, price in ipairs({ 1, 50, 94, 95, 96, 100, 105, 106, 500 }) do
        for _, de in ipairs({ false, 50, 100, 101, 400 }) do
            worth[1] = de or nil
            local want = not (de and de > 100) and price * 0.95 <= 100
            if Posting.VendorPaysMore(1, price, 100) ~= want then wrong = wrong + 1 end
        end
    end
    check("the same answer for every mix of prices", wrong, 0)

    asked = 0
    Posting.VendorPaysMore(1, 500, 100)
    check("the disenchant worth is not asked when the auction house wins", asked, 0)
    Posting.VendorPaysMore(1, 50, 100)
    check("and is when the vendor would", asked, 1)

    print("")
    print("the deposit, from the slot in hand")
    local calls = {}
    C_AuctionHouse = { CalculateItemDeposit = function(where, _, quantity)
        calls[#calls + 1] = where.bag .. ":" .. where.slot
        return 7 * quantity
    end }
    local walked = Posting:GetDeposit(13, 2)
    ns.db.deposits, bagReads = nil, 0
    local inHand = Posting:GetDeposit(13, 2, { bag = 0, slot = 3 })
    check("the same deposit", inHand, walked)
    check("asked of the same slot", calls[2], calls[1])
    check("with no bag read", bagReads, 0)
end

do
    local ns = NewSpace()
    ns.Config = { Get = noop }
    Load(ns, "Core/Util.lua") Load(ns, "Data/Scanner.lua")
    local Scanner, asked = ns.Scanner, 0
    ns.db.commodity = { [11] = false }
    C_AuctionHouse = { GetItemCommodityStatus = function(where)
        asked = asked + 1
        return where.slot == 1 and 2 or 1
    end }
    Scanner:LearnFromSlot(11, 0, 1)
    check("an item already known is not asked about", asked, 0)
    check("and keeps its answer", ns.db.commodity[11], false)
    Scanner:LearnFromSlot(12, 0, 2)
    check("a new one is, once", asked, 1)
    check("and is known after", ns.db.commodity[12] ~= nil, true)
end

--------------------------------------------------------------------------------
print("")
print("one pass over the costs")
do
    local ns = NewSpace()
    ns.Config = { Get = noop }
    Load(ns, "Core/Util.lua") Load(ns, "Logic/Cost.lua")
    local Cost, real, worked = ns.Cost, nil, 0
    real = Cost.GetCraftCost
    Cost.GetCraftCost = function(self, id, depth, ...)
        if depth then worked = worked + 1; return { total = id * 10 } end
        return real(self, id, depth, ...)
    end
    local a, b = Cost:InOnePass(function(x, y)
        local one, two = Cost:GetCraftCost(5), Cost:GetCraftCost(5)
        check("both askers get one cost", one, two)
        return x + y, one.total
    end, 1, 2)
    check("what the pass gives back comes through", a, 3)
    check("the second of it too", b, 50)
    check("the cost was worked out once", worked, 1)
    check("and is let go with the pass", Cost.passCosts, nil)
    local ok, err = pcall(Cost.InOnePass, Cost, function() error("boom", 0) end)
    check("an error goes on up", not ok and err, "boom")
    check("and leaves nothing kept", Cost.passCosts, nil)
end

--------------------------------------------------------------------------------
print("")
print("linked accounts")
do
    local ns = NewSpace()
    local names, reads = "", 0
    ns.Config = { Get = function(_, key) if key == "linkNames" then return names end end }
    ns.Comm = { NameKey = function(name) reads = reads + 1; return name ~= "" and name:lower() or nil end }
    Load(ns, "Core/Util.lua") Load(ns, "Logic/AccountLink.lua")
    local Link = ns.AccountLink
    check("no names: off", Link:PricesOn(), false)
    names = "Ana, Bo"
    check("names typed: on at once", Link:PricesOn(), true)
    reads = 0
    for _ = 1, 50 do Link:PricesOn() end
    check("asked again, the names are not gone through", reads, 0)
    names = " , "
    check("no real name left: off at once", Link:PricesOn(), false)
    names = nil
    check("nothing saved: off", Link:PricesOn(), false)
end

--------------------------------------------------------------------------------
print("")
print("the drawer while it is faded")
do
    local ns = NewSpace()
    hooksecurefunc = function(owner, name, fn)
        local old = owner[name]
        owner[name] = function(...) old(...); fn(...) end
    end
    ns.Theme = Stub({ sizes = {} }) ns.Widgets = Stub()
    ns.Config = { Get = noop, Set = noop }
    ns.Posting = Stub()
    Load(ns, "Core/Util.lua") Load(ns, "UI/PostPanel.lua")
    local Panel, drawn = ns.PostPanel, 0
    Panel.Redock = noop
    local alpha = 1
    Panel.frame = Stub({ IsShown = function() return true end, GetAlpha = function() return alpha end,
        SetAlpha = function(_, a) alpha = a end })
    -- The first thing a drawing does past the checks.
    ns.SaleTotal = { SetShown = function() drawn = drawn + 1; error("far enough", 0) end }
    local function Draw() drawn = 0; pcall(Panel.Refresh, Panel); return drawn end

    Panel:WatchFade(Panel.frame)
    Panel.view = "buy"
    check("in sight on Buy it draws", Draw(), 1)
    Panel.frame:SetAlpha(0)
    check("faded on Buy it does not", Draw(), 0)
    drawn = 0
    pcall(Panel.frame.SetAlpha, Panel.frame, 0)
    check("nor when it is faded again", drawn, 0)
    pcall(Panel.frame.SetAlpha, Panel.frame, 1)
    check("back in sight it draws at once", drawn, 1)
    drawn = 0
    pcall(Panel.frame.SetAlpha, Panel.frame, 1)
    check("and once", drawn, 1 - 1)
    Panel.view = "sell"
    pcall(Panel.frame.SetAlpha, Panel.frame, 0)
    check("Sell is drawn faded too: the other window reads it", Draw(), 1)
end

--------------------------------------------------------------------------------
print("")
print("Snipe's list")
do
    local ns = NewSpace()
    ns.Theme, ns.Widgets = {}, {}
    local finds, ranked = {}, 0
    ns.Snipe = {
        Finds = function() return finds end,
        Deal = function(price, worth) ranked = ranked + 1; return math.floor((1 - price / worth) * 100 + 0.5) end,
        Watch = function() return "deals" end,
    }
    ns.Util = { FormatMoney = tostring, GetItemLabel = function(id) return "n" .. (id * 7 % 10) end }
    Load(ns, "UI/SnipeView.lua")
    local View = ns.SnipeView
    for id = 1, 200 do finds[id] = { itemID = id, price = (id * 37) % 91 + 1, worth = 100 } end

    -- The order, said the long way round.
    local function Right(rows, key, down)
        if #rows ~= #finds then return false end
        local function Rank(f)
            if key == "price" then return f.price elseif key == "average" then return f.worth
            elseif key == "name" then return "n" .. (f.itemID * 7 % 10) end
            return math.floor((1 - f.price / f.worth) * 100 + 0.5)
        end
        for i = 2, #rows do
            local x, y = Rank(rows[i - 1]), Rank(rows[i])
            if x == y then
                if rows[i - 1].itemID >= rows[i].itemID then return false end
            elseif down and x < y or not down and x > y then
                return false
            end
        end
        return true
    end

    for _, key in ipairs({ "deal", "price", "average", "name" }) do
        for _, down in ipairs({ true, false }) do
            View.sortKey, View.sortDown = key, down
            check("in order by " .. key .. (down and ", biggest first" or ""), Right(View:FreshOrder(), key, down), true)
        end
    end

    View.sortKey, View.sortDown = "deal", true
    ranked = 0
    local first = View:FreshOrder()
    check("each find is ranked once a sort", ranked, 200)
    check("nothing moved: the same order again", View:FreshOrder(), first)
    finds[150].price = 1
    local moved = View:FreshOrder()
    check("a price changed in place sorts it again", moved ~= first and Right(moved, "deal", true), true)
    local copy = {}
    for i, find in ipairs(finds) do copy[i] = find end
    finds = copy
    check("a new list of the same finds need not", View:FreshOrder(), moved)
    finds[201] = { itemID = 201, price = 1, worth = 1000 }
    check("a new find is on top", View:FreshOrder()[1], finds[201])
    table.remove(finds, 201)
    check("and gone when it goes", View:FreshOrder()[1] ~= nil and Right(View:FreshOrder(), "deal", true), true)
    finds[3] = { itemID = 3, price = 100, worth = 100 }
    check("one swapped for another is seen", Right(View:FreshOrder(), "deal", true), true)
end

do
    local ns = NewSpace()
    local settings = { snipeCap = 1000000, snipePct = 70, snipeWatch = "deals", snipeSound = false }
    ns.Config = { Get = function(_, key) return settings[key] end }
    local timers = {}
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    AuctionHouseFrame = nil
    local worth = {}
    for id = 1, 700 do worth[id] = 1000000 + (id * 31) % 97 end
    ns.Prices = { GetTable = function() return worth end, GetValue = function(_, id) return worth[id] end,
        Get = function(_, id) return { quantity = id % 3, seen = 5000, min = worth[id], rivalMin = worth[id] } end,
        GetLastScan = function() return 5000 end }
    C_Item = { GetItemInfoInstant = noop, GetItemQualityByID = function() return 2 end }
    Load(ns, "Core/Util.lua") Load(ns, "Logic/Snipe.lua")
    local Snipe = ns.Snipe

    local list = Snipe.OrderPool({ { id = 4, worth = 5 }, { id = 2, worth = 5, listed = true }, { id = 1, worth = 5, listed = true },
        { id = 3, worth = 9 }, { id = 5, worth = 7, listed = true } })
    local ids = {}
    for i, row in ipairs(list) do ids[i] = row.id end
    check("the pool: listed first, dearest first, then by number", table.concat(ids, ","), "5,1,2,3,4")

    local started = 0
    local function Frame() local now = timers; timers = {}; for _, fn in ipairs(now) do fn() end end
    Snipe.running = true
    Snipe:BuildPool(function() started = started + 1 end)
    for _ = 1, 2 do Frame() end
    check("a big pool's searching waits a frame past its last slice", started, 0)
    Frame()
    check("then starts, once", started, 1)
    Snipe:BuildPool(function() started = started + 1 end)
    for _ = 1, 2 do Frame() end
    Snipe.running = false
    Frame()
    check("stopped in between, it never starts", started, 1)
end

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(failed .. " auction house check(s) failed") end
