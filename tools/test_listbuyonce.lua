-- A buy from a list's search is counted once (a bug pass, 2026-12-14).
--
-- 1. A buy from your own list's Search All was counted twice: the list's
--    line already counts a buy on its way to the mail (AHBuys), and the
--    list's results added it again before searching again. Buying 12 of
--    20 dropped the item from the results while 8 were still needed, and
--    a one-item list said "That's everything on the list."
-- 2. What the buy box remembers from a list's search never went down after
--    a buy, for a list the craft queue doesn't hold. Blackthornes UI's
--    Lists tab asks it (BuyQuantity:StillNeeded with WantFor's count), so
--    its Buy tab offered 20 more after all 20 were bought.
--
-- Walked in the whole addon (tools/fullgame.lua) with a fake auction house,
-- as tools/test_searchallwaits.lua does.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, ok, got)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %s", label, ok and "ok" or ("WRONG" .. (got ~= nil and (", got " .. tostring(got)) or ""))))
end

local LIST = { 1250, 1251, 1252 }

local function Visit()
    local db, items, slots = Full.Save({ recipes = 20, items = 300 })
    db.lastFullScanByRealm["Test Realm-Horde"] = 1796300000 + 1000
    db.lastReplicateRequest = 1796300000 + 1000
    local game = Full.New({ db = db, items = items, slots = slots })
    local env, ns = game.env, game.ns
    assert(#game.loadFailed == 0, game.loadFailed[1])

    local ah = { ready = true, sent = {}, answer = 0.4, shown = nil, chat = {} }
    game.ah = ah
    local function Key(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end
    local function Row(id) return { itemKey = Key(id), minPrice = 100 + id, totalQuantity = 99 } end
    local function Send(what, rows)
        ah.sent[#ah.sent + 1] = what
        ah.ready = false
        env.C_Timer.After(ah.answer, function()
            ah.ready = true
            ah.rows, ah.shown = rows, what
            game:Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
            game:Fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
        end)
    end
    env.C_AuctionHouse = {
        IsThrottledMessageSystemReady = function() return ah.ready end,
        MakeItemKey = Key,
        SearchForItemKeys = function(keys)
            local ids, rows = {}, {}
            for index, key in ipairs(keys) do ids[index] = key.itemID; rows[index] = Row(key.itemID) end
            Send("items " .. table.concat(ids, " "), rows)
        end,
        SendBrowseQuery = function(query) Send("browse " .. tostring(query.searchString), { Row(1001) }) end,
        SearchForFavorites = function() Send("favourites", { Row(1002) }) end,
        GetBrowseResults = function() return ah.rows or {} end,
        HasFullBrowseResults = function() return true end,
        QueryOwnedAuctions = function() end,
        GetNumOwnedAuctions = function() return 0 end,
        GetItemKeyInfo = function(key) return { itemID = key.itemID, itemName = "Thing", isCommodity = true } end,
        -- The game's own commodity buy: a quote, then the buy.
        StartCommoditiesPurchase = function(itemID, quantity) ah.quote = { itemID, quantity } end,
        ConfirmCommoditiesPurchase = function(itemID, quantity) ah.buy = { itemID, quantity } end,
    }
    env.DEFAULT_CHAT_FRAME.AddMessage = function(_, text) ah.chat[#ah.chat + 1] = tostring(text) end

    game:Login(2)
    local Lists, View = ns.ShoppingLists, ns.ShoppingListsView
    local index = Lists:Make("Potions")
    for _, id in ipairs(LIST) do Lists:Add(index, id, 20) end

    env.AuctionHouseFrame = game.Stub({ _shown = true, _name = "AuctionHouseFrame" })
    game:Fire("AUCTION_HOUSE_SHOW")
    game:Frames(120, 0.05)
    ah.sent = {}

    function game:Wait(seconds) game:Frames(math.floor(seconds * 20 + 0.5), 0.05) end
    function game:SearchAll()
        View.open = index
        for _, entry in ipairs(View:Entries()) do
            if entry.kind == "list" and entry.key == index then
                game:Do(function() View:SearchList(entry) end)
                return
            end
        end
        error("the list has no row")
    end
    --- The player buys `quantity` of a commodity in the game's own buy
    --- window: Buy Now (the quote), then the game's price, then Confirm.
    function game:BuyCommodity(itemID, quantity)
        local unit = 100 + itemID
        game:Do(function() env.C_AuctionHouse.StartCommoditiesPurchase(itemID, quantity) end)
        game:Fire("COMMODITY_PRICE_UPDATED", unit, unit * quantity)
        game:Do(function() env.C_AuctionHouse.ConfirmCommoditiesPurchase(itemID, quantity) end)
        game:Wait(0.2)
        game.money = game.money - unit * quantity
        game:Fire("COMMODITY_PURCHASE_SUCCEEDED")
        game:Fire("PLAYER_MONEY")
    end
    function game:NeedOf(itemID)
        for _, line in ipairs(Lists:Lines(index)) do
            if line.itemID == itemID then return line.need end
        end
    end
    return game, ns, ah, index
end

print("1. Buy 12 of the 20 your list wants")
do
    local game, ns, ah = Visit()
    game:SearchAll()
    game:Wait(2)
    game:BuyCommodity(1250, 12)
    check("the list needs 8 more", game:NeedOf(1250) == 8, game:NeedOf(1250))
    game:Wait(4)
    local wants = ns.BuyQuantity.wants or {}
    check("the item stays in the list's results", ah.shown == "items 1250 1251 1252", ah.shown)
    check("the buy box is told 8", wants[1250] == 8, wants[1250])
end

print("2. Buy 12 of 20 on a list of one item")
do
    local game, ns, ah = Visit()
    local Lists, View = ns.ShoppingLists, ns.ShoppingListsView
    local one = Lists:Make("One")
    Lists:Add(one, 1260, 20)
    View.open = one
    for _, entry in ipairs(View:Entries()) do
        if entry.kind == "list" and entry.key == one then game:Do(function() View:SearchList(entry) end) end
    end
    game:Wait(2)
    game:BuyCommodity(1260, 12)
    game:Wait(4)
    local said = false
    for _, line in ipairs(ah.chat) do if line:find("everything on the list", 1, true) then said = true end end
    check("it never says the list is done with 8 still needed", not said)
end

print("3. What the buy box remembers goes down with each buy")
do
    local game, ns = Visit()
    local BQ = ns.BuyQuantity
    -- A list's search the craft queue doesn't hold, as Blackthornes UI's
    -- Lists tab sends it: it tells the buy box the counts, nothing more.
    BQ:WantMany({ [1250] = 20, [1251] = 20 })
    game:BuyCommodity(1250, 15)
    local want = BQ:WantFor(1250)
    check("15 bought: 5 still needed", want and BQ:StillNeeded(1250, want.quantity) == 5,
        want and BQ:StillNeeded(1250, want.quantity))
    game:BuyCommodity(1250, 5)
    want = BQ:WantFor(1250)
    check("all 20 bought: none needed", want and BQ:StillNeeded(1250, want.quantity) == 0,
        want and BQ:StillNeeded(1250, want.quantity))
    check("the other item is untouched", BQ:WantFor(1251) and BQ:WantFor(1251).quantity == 20)
    -- One item's search remembers one count.
    BQ:Want(1251, 6)
    game:BuyCommodity(1251, 4)
    check("one item's search: 2 still needed", BQ:WantFor(1251).quantity == 2, BQ:WantFor(1251).quantity)
end

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then error(failed .. " check(s) failed") end
