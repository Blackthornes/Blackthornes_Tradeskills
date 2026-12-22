-- A piece of gear is priced at what its listing costs, whatever count the
-- auction house gives with it.
--
-- The bug (a player's report, 2026-12-22): a belt whose cheapest listing was
-- 84s was offered at 1s after a price check. A row that carries a count of
-- 85 or more, for an item whose stack size the client has not loaded, gave
-- exactly that: 84s divided by the count is under a silver, and a silver is
-- the least an item auction takes.
--
-- Walked in the whole addon (tools/fullgame.lua): Tradeskills checks the
-- price, reads a search somebody else made (the auction house window of
-- Blackthornes UI, or the game's own), and reads a quick scan.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, got, expected)
    local ok = got == expected
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(("  %-62s %s"):format(label, ok and "ok" or
        ("WRONG, got " .. tostring(got) .. ", expected " .. tostring(expected))))
end

local BELT, KNIFE, CLOTH, KNOWN_BELT = 910001, 910002, 910003, 910004
local ARMOR, WEAPON, TRADE, THROWN = 4, 2, 7, 16

local function NewGame(loaded)
    local db, items, slots = Full.Save({ recipes = 5, items = 30 })
    items[BELT] = { name = "Belt", class = ARMOR, stack = 1, equip = "INVTYPE_WAIST" }
    items[KNIFE] = { name = "Throwing Knife", class = WEAPON, subclass = THROWN, stack = 200, equip = "INVTYPE_THROWN" }
    items[CLOTH] = { name = "Cloth", class = TRADE, stack = 20 }
    items[KNOWN_BELT] = { name = "Known Belt", class = ARMOR, stack = 1, equip = "INVTYPE_WAIST" }
    slots[1] = { itemID = BELT, stackCount = 1 }
    local game = Full.New({ db = db, items = items, slots = slots })
    assert(#game.loadFailed == 0, game.loadFailed[1])

    -- Not loaded yet: GetItemInfo has nothing, while the item's kind is
    -- still answered, as the client does.
    local env = game.env
    local Info, Instant = env.C_Item.GetItemInfo, env.C_Item.GetItemInfoInstant
    env.C_Item.GetItemInfo = function(item)
        if not loaded and (item == BELT or item == KNIFE or item == CLOTH) then return nil end
        return Info(item)
    end
    env.C_Item.GetItemInfoInstant = function(item)
        local id, a, b, equip, icon, class = Instant(item)
        local held = items[item]
        return id, a, b, equip, icon, class, held and held.subclass or 0
    end

    game.listings = {}
    local AH = env.C_AuctionHouse
    AH.MakeItemKey = function(itemID) return { itemID = itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end
    AH.GetNumItemSearchResults = function(key) return #(game.listings[key.itemID] or {}) end
    AH.GetItemSearchResultInfo = function(key, i) return (game.listings[key.itemID] or {})[i] end
    AH.HasFullItemSearchResults = function() return true end
    AH.SendSearchQuery = function(key) game.asked = key end

    game:Login(2)
    env.AuctionHouseFrame = game.Stub({ _shown = true, _name = "AuctionHouseFrame" })
    game:Fire("AUCTION_HOUSE_SHOW")
    game:Frames(20, 0.05)
    game.ns.Config:Set("undercutCopper", 0)
    return game
end

local function Row(buyout, quantity)
    return { auctionID = 1, buyoutAmount = buyout, quantity = quantity, containsOwnerItem = false }
end

-- The two ways a listing is read: our own price check, and a search made in
-- an auction house window.
local function Checked(game, itemID, rows)
    game.listings[itemID] = rows
    local Scanner = game.ns.Scanner
    Scanner.pendingItem = { itemID = itemID, itemKey = { itemID = itemID }, recentKey = itemID }
    Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = itemID })
    return (game.ns.Posting:GetPostPrice(itemID))
end

local function Searched(game, itemID, rows)
    game.listings[itemID] = rows
    game.ns.Scanner.pendingItem = nil
    game.ns.Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = itemID, itemLevel = 23, itemSuffix = 0 })
    return (game.ns.Posting:GetPostPrice(itemID))
end

print("\na belt at 84s, in a row that says 120, stack size not loaded")
check("a price check offers it at 84s", Checked(NewGame(false), BELT, { Row(8400, 120) }), 8400)
check("so does a search in an auction house window", Searched(NewGame(false), BELT, { Row(8400, 120) }), 8400)
check("and a count of 84, which is 1s to the copper", Checked(NewGame(false), BELT, { Row(8400, 84) }), 8400)
check("a small count is no stack either", Checked(NewGame(false), BELT, { Row(8400, 2) }), 8400)
check("the stack size loaded, still 84s", Checked(NewGame(true), BELT, { Row(8400, 120) }), 8400)

print("\nreal stacks still divide")
check("20 cloth for 20s is 1s each", Checked(NewGame(true), CLOTH, { Row(2000, 20) }), 100)
check("also while its stack size is not loaded", Checked(NewGame(false), CLOTH, { Row(4000, 20) }), 200)
check("thrown weapons stack", Checked(NewGame(false), KNIFE, { Row(40000, 200) }), 200)

print("\na quick scan")
local function Scanned(loaded, itemID, buyout, count)
    local game = NewGame(loaded)
    game.env.C_AuctionHouse.GetReplicateItemInfo = function()
        return "x", 1, count, 1, true, 1, "", 1, 0, buyout, 0, nil, nil, "Seller", "Seller", 0, itemID, true
    end
    game.ns.Scanner:ReadReplicateResults(1)
    game:Frames(60, 0.05)
    local record = game.ns.Prices:Get(itemID)
    return record and record.rivalMin, game
end
check("a belt not loaded keeps its whole price", (Scanned(false, BELT, 8400, 120)), 8400)
check("so does one the client knows", (Scanned(true, KNOWN_BELT, 8400, 120)), 8400)
do
    -- A scan's price counts as checked, so the Sell list's row says so. The
    -- list is what both auction house windows read.
    local _, game = Scanned(true, BELT, 8400, 120)
    game.ns.Posting.GetSellInfo = function() return true, 1 end
    local line
    for _, row in ipairs(game.ns.Posting:GetPostable({ includeAll = true })) do
        if row.itemID == BELT then line = row end
    end
    check("the Sell list calls that price checked", game.ns.Posting:IsCheckedForRow(BELT), true)
    check("and offers the belt at 84s", line and line.unitPrice, 8400)
end
check("cloth over a stack is still priced by the piece", (Scanned(true, CLOTH, 4000, 40)), 100)

print("\nquick buy on the Disenchanting tab")
local function Offered(itemID, buyout, quantity, most)
    local game = NewGame(true)
    game.listings[itemID] = { Row(buyout, quantity) }
    local Q = game.ns.DisenchantQuickBuy
    Q.current = { itemID = itemID, key = { itemID = itemID }, most = most, tried = {}, listings = {},
        phase = "asking", sent = true, bought = 0, spent = 0 }
    Q:Read()
    local listing = Q:Next()
    return listing and listing.total
end
check("an 84s belt is not offered under a 10s limit", Offered(BELT, 8400, 120, 1000), nil)
check("it is when the limit allows the whole 84s", Offered(BELT, 8400, 120, 8400), 8400)
check("a stack is still held to the limit by the piece", Offered(CLOTH, 2000, 20, 100), 2000)

print("\npercent of value on the game's own rows")
local function RowPrice(itemID, buyout, quantity)
    local row = { itemKey = { itemID = itemID }, buyoutAmount = buyout, quantity = quantity }
    return (NewGame(true).ns.PercentOfValue.PriceOf("item", row))
end
check("a belt's percent is worked out from 84s", RowPrice(BELT, 8400, 120), 8400)
check("a stack's from the price of one", RowPrice(CLOTH, 2000, 20), 100)

print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
