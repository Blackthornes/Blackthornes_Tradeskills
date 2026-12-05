-- The Buy Materials button going missing at a vendor (players' reports,
-- 2026-12-04), walked in the whole addon (tools/fullgame.lua).
--
-- With Blackthornes Butler loaded the button hides when nothing here is to
-- be bought. It hid the same way when the vendor did sell a material the
-- queue needs and the addon held it back, so the button looked broken:
--
--   1. "AH for Vendor Items:" on and the auction house cheaper: the button
--      was gone. Now it stays and buys the material here when clicked,
--      never greyed (the owner, 2026-12-04), and its hover says the
--      auction house is cheaper. A material this vendor is the place for
--      is offered first, by itself.
--   2. A vendor selling nothing the queue needs still hides it with Butler.
--   3. A vendor's list that had not come in 0.2 s after it opened was read
--      empty and never again, so the button was gone for the visit. Now it
--      is read again until the list is there.
--   4. The same for an item whose link the game had not loaded yet.
--   5. An error while the prices just read were being put on screen stopped
--      the button from ever being put up. Now it comes up anyway.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-62s %-8s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

-- Craft 50 uses one Thing 50 (item 1050), which is not in the bags. The
-- last scan saw 25 of it on the auction house from 5s 30c, going at 5s 50c.
local RECIPE, THREAD = 50050, 1050

--- A game with Butler loaded and three of the craft queued, at a vendor
--- that sells what `shop` lists: { { id, price }, ... }.
local function NewGame(shop)
    local db, items, slots = Full.Save({ recipes = 120, items = 600 })
    local game = Full.New({ db = db, items = items, slots = slots })
    local env = game.env
    game.shop = shop
    -- How many frames of the visit the list, or a link, takes to come in.
    game.listLate, game.linkLate, game.visitFrames = 0, 0, 0
    env.GetMerchantNumItems = function()
        if game.visitFrames < game.listLate then return 0 end
        return #game.shop
    end
    env.C_MerchantFrame = { GetItemInfo = function(index)
        local sold = game.shop[index]
        if not sold or game.visitFrames < game.listLate then return nil end
        return { name = "Thing", price = sold[2], stackCount = 1, numAvailable = -1,
            hasExtendedCost = false }
    end }
    env.GetMerchantItemLink = function(index)
        local sold = game.shop[index]
        if not sold or game.visitFrames < game.linkLate then return nil end
        return "|cffffffff|Hitem:" .. sold[1] .. "::::::::|h[Thing]|h|r"
    end
    env.BuyMerchantItem = function() end
    env.BlackthornesButler, env.BlackthornesButlerDB = {}, {}
    game:Login()
    game:Do(function() game.ns.Queue:Add(RECIPE, 3) end)

    --- Open the vendor and let `seconds` pass, a frame every 0.05 s.
    function game:Visit(seconds)
        game.visitFrames = 0
        game:Fire("MERCHANT_SHOW")
        for _ = 1, math.floor(seconds * 20) do
            game.visitFrames = game.visitFrames + 1
            game:Frame(0.05)
        end
    end
    function game:Leave()
        game:Fire("MERCHANT_CLOSED")
        game:Frames(4, 0.05)
    end
    function game:Shown()
        local button = game.ns.UI.merchantButton
        return button ~= nil and button:IsShown() == true
    end
    function game:Words()
        local button = game.ns.UI.merchantButton
        return button and button.label and button.label:GetText()
    end
    return game
end

print("== 1. Cheaper at the auction house, with Butler loaded")
do
    local game = NewGame({ { THREAD, 600 } })
    local ns = game.ns
    game:Visit(1)
    check("the vendor is the place to buy: the button offers it", game:Shown(), true)
    check("reading Buy Materials", game:Words(), "Buy Materials")
    game:Leave()

    game:Do(function() ns.Config:Set("vendorItemsOnAuction", true) end)
    local bought = {}
    game.env.BuyMerchantItem = function(index, count) bought[#bought + 1] = { index, count } end
    game:Visit(1)
    local lines, total, cheaper = ns.Vendor:GetNeeded()
    check("with AH for Vendor Items on, it is cheaper at the auction house", cheaper, 1)
    check("and is still offered here", #lines, 1)
    check("marked as cheaper there", lines[1] and lines[1].cheaperAtAuction, true)
    check("at the vendor's price for three", total, 1800)
    check("the button stays", game:Shown(), true)
    check("reading Buy Materials", game:Words(), "Buy Materials")
    check("it can be clicked", ns.UI.merchantButton.disabled == true, false)
    local hover = tostring(ns.UI.merchantButton.tooltipText)
    check("its hover says the auction house is cheaper",
        hover:find("1 material is cheaper at the auction house.", 1, true) ~= nil, true)
    game:Do(function() ns.UI.merchantButton:GetScript("OnClick")(ns.UI.merchantButton) end)
    game:Frames(10, 0.05)
    check("a click buys it here", bought[1] and bought[1][1], 1)
    game:Leave()

    -- A second material this vendor is the place for: only that is offered.
    game.shop = { { THREAD, 600 }, { 1051, 100 } }
    game:Do(function() ns.Queue:Add(50051, 2) end)
    game:Visit(1)
    lines, total, cheaper = ns.Vendor:GetNeeded()
    check("with a material this vendor is the place for, one is offered", #lines, 1)
    check("that one", lines[1] and lines[1].itemID, 1051)
    check("the other still counted as cheaper at the auction house", cheaper, 1)
    game:Leave()
    check("gone once the vendor shuts", game:Shown(), false)
    check("no error on the way", #game.errors, 0)
    if game.errors[1] then print("  " .. tostring(game.errors[1])) end
end

print("== 2. A vendor with nothing the queue needs, with Butler loaded")
do
    local game = NewGame({ { 1500, 600 } })
    game:Visit(1)
    check("the button hides", game:Shown(), false)
    check("no error on the way", #game.errors, 0)
end

print("== 3. The vendor's list comes in late")
do
    local game = NewGame({ { THREAD, 600 } })
    -- Nothing to read for the first second of the visit.
    game.listLate = 20
    game:Visit(0.5)
    check("nothing read yet: no button", game:Shown(), false)
    game:Visit(4)
    check("the list came in: the button offers to buy", game:Shown(), true)
    check("reading Buy Materials", game:Words(), "Buy Materials")
    game:Leave()

    -- A vendor that never has anything is not read forever.
    game.listLate = 100000
    local reads = 0
    local count = game.env.GetMerchantNumItems
    game.env.GetMerchantNumItems = function() reads = reads + 1 return count() end
    game:Visit(30)
    check("an empty vendor is read a few times, then left alone", reads <= 6, true)
    game:Leave()
    check("no error on the way", #game.errors, 0)
end

print("== 4. An item's link comes in late")
do
    local game = NewGame({ { THREAD, 600 } })
    game.linkLate = 20
    game:Visit(0.5)
    check("the item could not be told yet: no button", game:Shown(), false)
    game:Visit(4)
    check("the link came in: the button offers to buy", game:Shown(), true)
    game:Leave()

    -- A later read must not start once the vendor has shut.
    game.linkLate = 100000
    game:Visit(0.5)
    game:Leave()
    game.linkLate = 0
    game:Frames(100, 0.05)
    check("nothing is read after the vendor shut", game.ns.Vendor.merchantItems, nil)
    check("and no button comes up", game:Shown(), false)
    check("no error on the way", #game.errors, 0)
end

print("== 5. An error while the new prices are put on screen")
do
    local game = NewGame({ { THREAD, 600 } })
    local ns = game.ns
    ns.UI.RefreshActiveTab = function() error("a tab failed to draw") end
    game:Visit(1)
    check("the button still comes up", game:Shown(), true)
    check("reading Buy Materials", game:Words(), "Buy Materials")
end

print("")
print(("merchant missing: %d passed, %d failed"):format(passed, failed))
if failed > 0 then error(failed .. " merchant missing check(s) failed", 0) end
