-- A list's Search All that showed nothing until the auction house was
-- opened again (a player's report, 2026-12-12, still seen 2026-12-13).
-- Walked in the whole addon (tools/fullgame.lua) with a fake auction house
-- that answers a little later, takes one request at a time and can be told
-- to stay busy, drop a request or let another addon search.
--
-- The search was sent once and never looked at again:
--   1. It waited 8 seconds for its turn, then was let go with a chat line.
--      The quick scan's answer takes longer than that, and so does the
--      10 second pause after the game drops a request.
--   2. A request the game dropped was never sent again.
--   3. Another search sent before its answer came took the one set of
--      results, and nothing asked again.
-- Now it waits ShoppingLists.SEARCH_WAIT for its turn, and until its answer
-- comes it is sent again (ShoppingLists.SEND_AGAIN_MOST times at most) when
-- the game drops a request, another search goes out first, or nothing
-- answers for ShoppingLists.ANSWER_WAIT. A search that goes out more than
-- ShoppingLists.RACED_WITHIN after it is the player's own and stays.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, ok, got)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %s", label, ok and "ok" or ("WRONG" .. (got ~= nil and (", got " .. tostring(got)) or ""))))
end

local LIST = { 1250, 1251, 1252 }

--- A game at the auction house with a list of three items.
local function Visit()
    local db, items, slots = Full.Save({ recipes = 20, items = 300 })
    -- Scanned a moment ago, so no scan starts by itself.
    db.lastFullScanByRealm["Test Realm-Horde"] = 1796300000 + 1000
    db.lastReplicateRequest = 1796300000 + 1000
    local game = Full.New({ db = db, items = items, slots = slots })
    local env, ns = game.env, game.ns
    assert(#game.loadFailed == 0, game.loadFailed[1])

    local ah = { ready = true, sent = {}, answer = 0.4, shown = nil, chat = {} }
    game.ah = ah
    local function Key(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end
    local function Row(id) return { itemKey = Key(id), minPrice = 100 + id, totalQuantity = 9 } end
    --- One request down the shared channel: what it is, and the rows it
    --- brings. `ah.lose` swallows the next one without a word.
    local function Send(what, rows)
        ah.sent[#ah.sent + 1] = what
        if ah.lose then ah.lose = nil; return end
        ah.ready = false
        env.C_Timer.After(ah.answer, function()
            ah.ready = true
            ah.rows, ah.shown = rows, what
            game:Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
            game:Fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
        end)
    end
    env.C_AuctionHouse = {
        IsThrottledMessageSystemReady = function() return ah.ready and not ah.busy end,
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
        GetItemKeyInfo = function(key) return { itemID = key.itemID, itemName = "Thing", isCommodity = false } end,
    }
    env.DEFAULT_CHAT_FRAME.AddMessage = function(_, text) ah.chat[#ah.chat + 1] = tostring(text) end

    game:Login(2)
    local Lists, View = ns.ShoppingLists, ns.ShoppingListsView
    local index = Lists:Make("Potions")
    for _, id in ipairs(LIST) do Lists:Add(index, id, 5) end

    env.AuctionHouseFrame = game.Stub({ _shown = true, _name = "AuctionHouseFrame" })
    game:Fire("AUCTION_HOUSE_SHOW")
    game:Frames(120, 0.05)
    ah.sent = {}

    function game:Wait(seconds) game:Frames(math.floor(seconds * 20 + 0.5), 0.05) end
    --- The click on the open list's Search All.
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
    function game:Searches()
        local count = 0
        for _, what in ipairs(ah.sent) do
            if what == "items 1250 1251 1252" then count = count + 1 end
        end
        return count
    end
    function game:Said(words)
        for _, line in ipairs(ah.chat) do
            if line:find(words, 1, true) then return true end
        end
        return false
    end
    return game, ns, ah
end

local OURS = "items 1250 1251 1252"

print("1. An auction house with nothing in the way")
do
    local game, ns, ah = Visit()
    game:SearchAll()
    game:Wait(2)
    check("the search goes out once", game:Searches() == 1, game:Searches())
    check("the Buy tab shows the list", ah.shown == OURS, ah.shown)
    game:Wait(30)
    check("an answered search is not sent again", game:Searches() == 1, game:Searches())
    check("nothing is waited for any more", ns.ShoppingLists.awaiting == nil)
end

print("2. The auction house stays busy for 12 seconds after the click")
do
    local game, _, ah = Visit()
    ah.busy = true
    game:SearchAll()
    game:Wait(12)
    check("nothing has gone out yet", game:Searches() == 0, game:Searches())
    check("the search was not let go", not game:Said("that search was not sent"))
    ah.busy = false
    game:Wait(3)
    check("it goes out once the auction house is free", game:Searches() == 1, game:Searches())
    check("the Buy tab shows the list", ah.shown == OURS, ah.shown)
end

print("3. The game dropped a request just before the click")
do
    local game, _, ah = Visit()
    game:Fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    game:Wait(1)
    game:SearchAll()
    game:Wait(13)
    check("the search goes out after the pause", game:Searches() == 1, game:Searches())
    check("the Buy tab shows the list", ah.shown == OURS, ah.shown)
    check("the search was not let go", not game:Said("that search was not sent"))
end

print("4. The game drops the search itself")
do
    local game, _, ah = Visit()
    ah.lose = true
    game:SearchAll()
    game:Wait(0.5)
    check("it went out and nothing came back", game:Searches() == 1 and ah.shown == nil, ah.shown)
    game:Fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    game:Wait(13)
    check("it is sent again after the pause", game:Searches() == 2, game:Searches())
    check("the Buy tab shows the list", ah.shown == OURS, ah.shown)
end

print("5. The search goes missing without a word")
do
    local game, ns, ah = Visit()
    ah.lose = true
    game:SearchAll()
    game:Wait(ns.ShoppingLists.ANSWER_WAIT + 3)
    check("it is sent again", game:Searches() == 2, game:Searches())
    check("the Buy tab shows the list", ah.shown == OURS, ah.shown)
end

print("6. Another addon searches before the answer comes")
do
    local game, _, ah = Visit()
    ah.answer = 1
    game:SearchAll()
    game:Wait(0.2)
    check("ours is out", game:Searches() == 1, game:Searches())
    -- The other addon's search answers after ours and takes the results.
    ah.ready = true
    game.env.C_AuctionHouse.SendBrowseQuery({ searchString = "" })
    game:Wait(1.5)
    check("the other search took the results", ah.sent[2] == "browse ", ah.sent[2])
    game:Wait(6)
    check("ours is sent again", game:Searches() == 2, game:Searches())
    check("the Buy tab shows the list", ah.shown == OURS, ah.shown)
    game:Wait(30)
    check("and then left alone", game:Searches() == 2, game:Searches())
end

print("7. A search of the player's own after the answer stays")
do
    local game, _, ah = Visit()
    game:SearchAll()
    game:Wait(3)
    check("the list is on show", ah.shown == OURS, ah.shown)
    game.env.C_AuctionHouse.SendBrowseQuery({ searchString = "linen" })
    game:Wait(30)
    check("the player's search is not replaced", ah.shown == "browse linen" and game:Searches() == 1, ah.shown)
end

print("7b. A search of the player's own while ours is still unanswered stays")
do
    local game, _, ah = Visit()
    ah.lose = true
    game:SearchAll()
    game:Wait(3)
    check("ours went missing", game:Searches() == 1 and ah.shown == nil, ah.shown)
    ah.ready = true
    game.env.C_AuctionHouse.SendBrowseQuery({ searchString = "linen" })
    game:Wait(30)
    check("the player's search is not replaced", ah.shown == "browse linen" and game:Searches() == 1, ah.shown)
end

print("8. An auction house that never answers")
do
    local game, ns, ah = Visit()
    local most = ns.ShoppingLists.SEND_AGAIN_MOST
    local real = game.env.C_AuctionHouse.SearchForItemKeys
    game.env.C_AuctionHouse.SearchForItemKeys = function(keys) ah.lose = true; return real(keys) end
    game:SearchAll()
    game:Wait(120)
    check("it is sent again only so often", game:Searches() == 1 + most, game:Searches())
    check("nothing is waited for any more", ns.ShoppingLists.awaiting == nil)
end

print("9. Leaving the auction house")
do
    local game, ns, ah = Visit()
    ah.lose = true
    game:SearchAll()
    game:Wait(0.5)
    game:Fire("AUCTION_HOUSE_CLOSED")
    game:Wait(30)
    check("nothing is sent with the auction house shut", game:Searches() == 1, game:Searches())
    check("nothing is waited for any more", ns.ShoppingLists.awaiting == nil)
end

print("10. Sent again the way it was first sent")
do
    local game, ns, ah = Visit()
    -- Another addon of ours listens for the search by wrapping SearchMany.
    local Lists, heard = ns.ShoppingLists, 0
    local real = Lists.SearchMany
    Lists.SearchMany = function(...) heard = heard + 1; return real(...) end
    ah.lose = true
    game:SearchAll()
    game:Wait(ns.ShoppingLists.ANSWER_WAIT + 3)
    check("the listener hears the second search too", heard == 2 and game:Searches() == 2, heard)
    check("the list's search is still the one on show", Lists.lastSearch ~= nil and Lists.lastSearch.owner ~= nil)
end

print("11. One item's Search waits its turn the same")
do
    local game, ns, ah = Visit()
    game:Fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    game:Wait(1)
    local asked
    game:Do(function() asked = ns.UI:SearchAuctionHouse(1250, 5) end)
    game:Wait(13)
    check("the search goes out after the pause", asked == true and ah.sent[1] == "browse Thing 250", ah.sent[1])
    check("the search was not let go", not game:Said("that search was not sent"))
end

-- A bug pass (2026-12-14): a list's search sent again went through the
-- queue under the same name as a row's search, so it took the place of the
-- player's newer click, which was let go with "that search was not sent".
local function RowSearches(ah)
    local count = 0
    for _, what in ipairs(ah.sent) do if what == "browse Thing 250" then count = count + 1 end end
    return count
end

print("12. A row's search clicked while the list's search waits for its answer")
do
    local game, ns, ah = Visit()
    ah.answer = 3
    game:SearchAll()
    game:Wait(1)
    game:Do(function() ns.UI:SearchAuctionHouse(1250, 5) end)
    game:Wait(0.2)
    game:Fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    game:Wait(20)
    check("the player's row search goes out", RowSearches(ah) == 1, RowSearches(ah))
    check("the results show what was clicked last", ah.shown == "browse Thing 250", ah.shown)
    check("the click was not let go", not game:Said("that search was not sent"))
    check("the list's search is not sent again", game:Searches() == 1, game:Searches())
end

print("12b. The same, with the list's answer slow")
do
    local game, ns, ah = Visit()
    ah.answer = 8
    game:SearchAll()
    game:Wait(2)
    game:Do(function() ns.UI:SearchAuctionHouse(1250, 5) end)
    game:Wait(20)
    -- Its answer takes 8 seconds here, past ShoppingLists.ANSWER_WAIT, so
    -- it is asked once more, as a list's search is, and only once.
    check("the player's row search goes out, then once more", RowSearches(ah) == 2, RowSearches(ah))
    check("the results show what was clicked last", ah.shown == "browse Thing 250", ah.shown)
end

-- A bug pass (2026-12-14): one item's search (a row's Search, an Alt-click)
-- was sent once and never looked at again, so a request the game dropped
-- showed nothing, as a list's Search All did before.
print("13. One item's search the game drops without a word")
do
    local game, ns, ah = Visit()
    ah.lose = true
    game:Do(function() ns.UI:SearchAuctionHouse(1250, 5) end)
    game:Wait(ns.ShoppingLists.ANSWER_WAIT + 3)
    check("it is sent again", RowSearches(ah) == 2, RowSearches(ah))
    check("the results show it", ah.shown == "browse Thing 250", ah.shown)
    game:Wait(30)
    check("answered, it is not sent again", RowSearches(ah) == 2, RowSearches(ah))
end

print("14. One item's search the game says it dropped")
do
    local game, ns, ah = Visit()
    ah.answer = 3
    game:Do(function() ns.UI:SearchAuctionHouse(1250, 5) end)
    game:Wait(0.2)
    ah.lose = true
    game:Fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    game:Wait(20)
    check("it is sent again", RowSearches(ah) >= 2, RowSearches(ah))
    check("the results show it", ah.shown == "browse Thing 250", ah.shown)
end

print("15. One item's search lost every time is sent again at most twice")
do
    local game, ns, ah = Visit()
    ah.lose = true
    game:Do(function() ns.UI:SearchAuctionHouse(1250, 5) end)
    for _ = 1, 40 * 20 do ah.lose = true; game:Frames(1, 0.05) end
    check("three sends in all", RowSearches(ah) == 1 + ns.ShoppingLists.SEND_AGAIN_MOST, RowSearches(ah))
end

print("16. The player's own next search is not undone")
do
    local game, ns, ah = Visit()
    ah.answer = 3
    game:Do(function() ns.UI:SearchAuctionHouse(1250, 5) end)
    game:Wait(2.5)
    game:Do(function() ns.UI:SearchAuctionHouse(1251, 5) end)
    game:Wait(20)
    check("the first row is not searched again", RowSearches(ah) == 1, RowSearches(ah))
    check("the results show the newer click", ah.shown == "browse Thing 251", ah.shown)
end

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then error(failed .. " check(s) failed") end
