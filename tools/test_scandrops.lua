-- A page-by-page scan and the crafts it left at old prices (players'
-- reports, 2026-12-19 to 2026-12-22): after a full scan the Profit tab
-- still counted yesterday's prices, scan after scan, until the item was
-- searched and its listings opened by hand.
--
-- Walked in the whole addon (tools/fullgame.lua). A page shows an item's
-- cheapest listing and nothing else, so one far under the usual price is
-- held back until a search reads the listings (Prices.BrowseLow). Only
-- eight items were searched after a scan, in any order, and one that never
-- got its turn was let go, so with prices falling everywhere the crafts
-- kept their old prices for good.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(("  %-66s %s"):format(label, ok and "ok" or
        ("WRONG, got " .. tostring(got) .. ", wanted " .. tostring(want))))
end

local RECIPES, ITEMS = 12, 200

local function Visit(recipes, items, change)
    local db, items, slots = Full.Save({ recipes = recipes or RECIPES, items = items or ITEMS })
    if change then change(db) end
    local now = 1796300000 + 1000
    db.lastFullScanByRealm["Test Realm-Horde"] = now
    db.lastReplicateRequest = now
    local game = Full.New({ db = db, items = items, slots = slots })
    assert(#game.loadFailed == 0, game.loadFailed[1])
    local env = game.env
    local ah = { ready = true, books = {}, searched = {} }
    game.ah = ah
    env.C_AuctionHouse = {
        IsThrottledMessageSystemReady = function() return ah.ready and not ah.busy end,
        MakeItemKey = function(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end,
        SendSearchQuery = function(key)
            ah.searched[#ah.searched + 1] = key.itemID
            ah.ready = false
            env.C_Timer.After(0.3, function()
                ah.ready = true
                game:Fire("ITEM_SEARCH_RESULTS_UPDATED", key)
            end)
        end,
        GetNumItemSearchResults = function(key) return #(ah.books[key.itemID] or {}) end,
        GetItemSearchResultInfo = function(key, i) return ah.books[key.itemID][i] end,
        HasFullItemSearchResults = function() return true end,
        GetBrowseResults = function() return ah.rows or {} end,
        HasFullBrowseResults = function() return true end,
        QueryOwnedAuctions = function() end,
        GetNumOwnedAuctions = function() return 0 end,
        GetItemKeyInfo = function(key) return { itemID = key.itemID, itemName = "Thing", isCommodity = false } end,
    }
    game:Login(2)
    env.AuctionHouseFrame = game.Stub({ _shown = true, _name = "AuctionHouseFrame" })
    game:Fire("AUCTION_HOUSE_SHOW")
    game:Frames(120, 0.05)
    game.ns.Config:Set("undercutCopper", 0)
    ah.searched = {}
    function game:Wait(seconds) game:Frames(math.floor(seconds * 5 + 0.5), 0.2) end
    function game:Row(itemID, price, own)
        return { itemKey = { itemID = itemID }, minPrice = price, totalQuantity = 9, containsOwnerItem = own or false }
    end
    --- Everyone's listings of an item: { price, price, ... }, "own" first
    --- when the first is the player's.
    function game:Book(itemID, prices, own)
        local book = {}
        for i, price in ipairs(prices) do
            book[i] = { auctionID = i, buyoutAmount = price, quantity = 1, containsOwnerItem = own and i == 1 or false }
        end
        ah.books[itemID] = book
    end
    function game:Sweep(rows)
        self.ns.Scanner.scanStartedWall = env.time()
        self.ns.Scanner.isBrowsing = true
        self.ns.Scanner:CommitBrowseResults(rows, { ended = true, whole = true })
    end
    return game
end

local function Crafts(game)
    local wanted = {}
    for _, recipe in pairs(game.ns.Recipes:GetAll()) do
        wanted[recipe.outputItemID] = true
        wanted[recipe.reagents[1].itemID] = true
    end
    return wanted
end

--- Every price in the house falls to a fifth, really.
local function Crash(game)
    local rows = {}
    for index = 1, ITEMS do
        local itemID = 1000 + index
        local price = math.floor((180 + index * 7) / 5)
        rows[index] = game:Row(itemID, price)
        game:Book(itemID, { price, price, price + 1, price + 2 })
    end
    return rows
end

local function Wrong(game)
    local wrong = 0
    for itemID in pairs(Crafts(game)) do
        local want = math.floor((180 + (itemID - 1000) * 7) / 5)
        if game.ns.Prices:GetValue(itemID, "lowest") ~= want then wrong = wrong + 1 end
    end
    return wrong
end

print("\nprices fall to a fifth, then a page-by-page scan")
do
    local game = Visit()
    local rows = Crash(game)
    game:Sweep(rows)
    check("held until searched: every craft item is at its old price", Wrong(game), RECIPES * 2)
    game:Wait(110)
    check("two minutes later every craft's prices are today's", Wrong(game), 0)
    local analysis = game.ns.Profit:Analyse(50001, nil, "auction")
    check("the made item sells at today's price", analysis.unitRevenue, math.floor((180 + (ITEMS - 1) * 7) / 5))
    check("its material costs today's price", analysis.totalCost, math.floor(187 / 5))
    check("the rest of the auction house is not all searched", #game.ah.searched <= RECIPES * 2 + 8, true)
end

print("\none stray cheap listing")
do
    local game = Visit()
    game:Book(1001, { 20, 187, 188, 190 })
    game:Sweep({ game:Row(1001, 20) })
    game:Wait(10)
    check("the search leaves it out, as before", game.ns.Prices:GetValue(1001, "lowest"), 187)
end

print("\nthe auction house is busy for a while")
do
    local game = Visit()
    local rows = Crash(game)
    game.ah.busy = true
    game:Sweep(rows)
    game:Wait(30)
    game.ah.busy = false
    game:Wait(110)
    check("nothing is let go: every price is today's", Wrong(game), 0)
end

print("\nthe player searches something in the middle of it")
do
    local game = Visit()
    local rows = Crash(game)
    game:Sweep(rows)
    game:Wait(1)
    game.ns.Scanner:ScanItem(1100, function() end)
    game:Wait(115)
    check("the item pushed aside is searched again", Wrong(game), 0)
end

print("\nmore crafts than one scan's searches")
do
    local many = 45
    local game = Visit(many)
    local rows = Crash(game)
    game:Sweep(rows)
    game:Wait(230)
    local first = Wrong(game)
    check("some are left after the first scan", first > 0, true)
    game:Sweep(rows)
    game:Wait(130)
    check("the next scan gets the rest", Wrong(game), 0)
    game.ah.searched = {}
    game:Sweep(rows)
    game:Wait(30)
    check("a drop a search has seen is not held again", #game.ah.searched <= 8, true)
end

print("\nmore listings of your own than one scan's searches")
do
    local game = Visit(45)
    local ns = game.ns
    local rows = Crash(game)
    -- Every made item but the last few is listed by the player alone, and so
    -- are most materials.
    local mine, left = {}, 0
    for itemID in pairs(Crafts(game)) do
        if left < 64 then mine[itemID], left = true, left + 1 end
    end
    for index, row in ipairs(rows) do
        local itemID = row.itemKey.itemID
        if mine[itemID] then
            rows[index] = game:Row(itemID, 200 + index * 7, true)
            game:Book(itemID, { 200 + index * 7 }, true)
            ns.Prices:Get(itemID).rivalMin = nil
        end
    end
    ns.Auctions.GetOwnMinPrice = function(_, itemID) return mine[itemID] and 200 + (itemID - 1000) * 7 or nil end
    local function Old()
        local old = 0
        for itemID in pairs(Crafts(game)) do
            if not mine[itemID] and ns.Prices:GetValue(itemID, "lowest") ~= math.floor((180 + (itemID - 1000) * 7) / 5) then
                old = old + 1
            end
        end
        return old
    end
    for _ = 1, 2 do game:Sweep(rows); game:Wait(230) end
    check("your own do not take every turn", Old(), 0)
end

print("\nthe player's own price check in the middle of it")
do
    local game = Visit()
    game:Sweep(Crash(game))
    local slowest = 0
    for _ = 1, 8 do
        game:Wait(2.6)
        local answered
        game.ns.Scanner:ScanItem(1100, function(_, _, _, _, _, _, status) answered = status end)
        game.ns.Scanner.recentItemScans[1100] = nil
        local waited = 0
        while not answered and waited < 10 do game:Wait(0.2); waited = waited + 0.2 end
        slowest = math.max(slowest, waited)
    end
    check("it is answered before its five seconds are up", slowest < 5, true)
end

print("\na bank character, with the crafts on another")
do
    local game = Visit(nil, nil, function(db)
        local cook = db.characters["Player-1-00000001"]
        db.characters["Player-1-00000002"] = { guid = "Player-1-00000002", name = "Cook", realm = "Test Realm",
            faction = "Horde", recipes = cook.recipes, professions = cook.professions,
            professionLines = cook.professionLines, inventory = {} }
        cook.recipes, cook.professions, cook.professionLines = {}, {}, {}
    end)
    local rows = Crash(game)
    game:Sweep(rows)
    game:Wait(110)
    local wrong = 0
    for index = 1, RECIPES do
        if game.ns.Prices:GetValue(1000 + index, "lowest") ~= math.floor((180 + index * 7) / 5) then wrong = wrong + 1 end
    end
    check("their materials are searched too", wrong, 0)
end

print("\nbuying, and Check Places, go first")
do
    local game = Visit()
    local rows = Crash(game)
    game.ns.AHBuys:OnStartCommodities(1100, 5)
    game:Sweep(rows)
    game:Wait(10)
    check("nothing is searched while a price waits to be confirmed", #game.ah.searched, 0)
    game:Wait(15)
    check("then it goes on", #game.ah.searched > 0, true)
    game.ns.MyAuctions.checking = { {} }
    game:Wait(3)
    local before = #game.ah.searched
    game:Wait(10)
    -- The one already waiting its turn still goes out.
    check("nor while Check Places runs", #game.ah.searched <= before + 1, true)
    game.ns.MyAuctions.checking = nil
    game:Wait(115)
    check("and every price still gets there", Wrong(game), 0)
end

print("\nyour listing is the cheapest, and the next seller's price is old")
do
    local game = Visit()
    local made = game.ns.Recipes:GetAll()[50001].outputItemID
    game.ns.Auctions.GetOwnMinPrice = function(_, itemID) if itemID == made then return 1000 end end
    -- The next seller was at 1566 and is at 1100 now.
    game:Book(made, { 1000, 1100, 1200 }, true)
    game:Sweep({ game:Row(made, 1000, true) })
    game:Wait(10)
    check("a search reads the next seller's price", game.ns.Prices:GetValue(made, "rival"), 1100)
    game.ah.searched = {}
    game:Wait(30)
    game:Sweep({ game:Row(made, 1000, true) })
    game:Wait(10)
    check("read minutes ago, it is not searched again", #game.ah.searched, 0)
end

print("\nthe Profit tab is up")
do
    local game = Visit()
    local ns = game.ns
    local redraws = 0
    ns.UI.activeTab = "profit"
    ns.UI.RefreshActiveTabOverFrames = function() redraws = redraws + 1 end
    game:Book(1001, { 40, 40, 41 })
    game:Sweep({ game:Row(1001, 40) })
    redraws = 0
    game:Wait(15)
    check("the prices searched after the scan redraw it", redraws > 0, true)
    redraws = 0
    ns.Scanner:RedrawAfterLearn(10)
    game:Book(1002, { 77, 78 })
    game:Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 1002, itemLevel = 0, itemSuffix = 0 })
    game:Wait(3)
    check("so does a search the player made, without waiting for the rest", redraws, 1)
    ns.UI.activeTab = "deals"
    redraws = 0
    ns.UI.RefreshActiveTab = function() redraws = redraws + 1 end
    game:Sweep(Crash(game))
    game:Wait(40)
    check("another tab is not worked out for each answer", redraws <= 5, true)
end

print("\na second scan while the first one's list waits its turn")
do
    local game = Visit()
    local ns = game.ns
    local queue = ns.AHQueue
    local full = queue.RecentSendCount
    queue.RecentSendCount = function() return 99 end
    ns.Scanner:FollowUpOwned({ 1001 })
    ns.Scanner:FollowUpOwned({ 1002 })
    local asked = {}
    ns.Scanner.ScanItem = function(_, itemID, callback) asked[#asked + 1] = { itemID, callback } return true end
    queue.RecentSendCount = full
    game:Wait(3)
    check("one list goes on, not two", #asked, 1)
    asked[1][2](1002, nil, nil, nil, nil, nil, "unavailable")
    game:Wait(3)
    check("and its last item is asked for again", asked[2] and asked[2][1], 1002)
end

print("\nan item the game can't look up")
do
    local game = Visit()
    local make = game.env.C_AuctionHouse.MakeItemKey
    game.env.C_AuctionHouse.MakeItemKey = function(id) if id ~= 1001 then return make(id) end end
    game.ns.Scanner:FollowUpOwned({ 1001, 1002 })
    game:Wait(10)
    check("the rest of the list is still searched", game.ah.searched[1], 1002)
end

print("\na click on the very item being searched after a scan")
do
    local game = Visit()
    local ns = game.ns
    game:Book(1001, { 40, 40, 41 })
    ns.Scanner:FollowUpOwned({ 1001 })
    for _ = 1, 50 do
        if #game.ah.searched > 0 then break end
        game:Frames(1, 0.02)
    end
    local status
    ns.Scanner:ScanItem(1001, function(_, _, _, _, _, _, answer) status = answer end)
    check("is not answered before the search is", status, nil)
    game:Wait(5)
    check("and gets a real answer", status, "fresh")
end

print(("\n%d passed, %d failed"):format(passed, failed))
assert(failed == 0, "scan drops checks failed")
