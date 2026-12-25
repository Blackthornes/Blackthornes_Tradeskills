-- A price of the player's own on Ready to sell (UI/PriceEditor.lua).
--
-- Asked 2026-10-08: a player wanted to sell under market value to get rid of
-- a bad buy: see the suggested 7s 21c, change it to 6s and see 6 x 6s = 36s,
-- or type 40s for the lot and have it split per unit. The price lasts the
-- session, the guard against a fifth of market stands aside for it, the vendor
-- floor does not, and nothing saved changes unless asked.

local rig = dofile(lfs_cwd .. "/tools/rig_bags.lua")
local ns, Posting = rig.ns, rig.Posting
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

C_Container = {
    GetContainerNumSlots = function(bag) return rig.bags[bag] and #rig.bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local entry = rig.bags[bag] and rig.bags[bag][slot]
        if not entry then return nil end
        return { itemID = entry.itemID, stackCount = entry.stackCount, isLocked = false }
    end,
}

GetTime = function() return os.clock() end

ns.Scanner = {
    isAuctionHouseOpen = false,
    IsCommodity = function(_, itemID) return rig.commodities[itemID] == true end,
}

ns.Prices = {
    GetValue = function(_, itemID, key)
        local entry = rig.prices[itemID]
        return entry and entry[key] or nil
    end,
    GetScanValue = function(_, itemID, key) return ns.Prices:GetValue(itemID, key) end,
    GetTable = function() return rig.prices end,
    LowestListed = function(record) return record.rivalMin end,
}

local vendor = {}
ns.Util.GetVendorSellPrice = function(itemID) return vendor[itemID] end

local check = Suite.Same

local function LineFor(itemID)
    for _, line in ipairs(Posting:GetPostable({ includeAll = true })) do
        if line.itemID == itemID then return line end
    end
end

local CLOTH, SWORD = 4306, 7955

local function Reset()
    Posting.chosenQuantity = {}
    Posting.chosenPrice = {}
    rig.commodities = { [CLOTH] = true }
    -- 7s 21c each: the player's example.
    rig.prices = { [CLOTH] = { market = 721 }, [SWORD] = { market = 50000 } }
    vendor = { [CLOTH] = 100, [SWORD] = 500 }
    rig.bags = {
        [0] = {
            { itemID = CLOTH, stackCount = 6 },
            { itemID = SWORD, stackCount = 1 },
        },
    }
end

print("")
print("the sums")

check("6s each stays 6s on a commodity", Posting:NormalisePrice(600, true), 600)
check("6s 50c on gear keeps its copper", Posting:NormalisePrice(650, false), 650)
check("6s 50.7c on gear rounds down to the copper", Posting:NormalisePrice(650.7, false), 650)
check("50c on gear is lifted to the one silver floor", Posting:NormalisePrice(50, false), 100)
ns.Util.wholeSilverOnly = true
check("after a copper price failed, 6s 50c on gear is 6s", Posting:NormalisePrice(650, false), 600)
ns.Util.wholeSilverOnly = false
check("nothing typed is no price", Posting:NormalisePrice(0, true), nil)
check("40s over 6 is 6s 66c each", Posting:PriceFromTotal(4000, 6, true), 666)
check("36s over 6 is 6s each", Posting:PriceFromTotal(3600, 6, true), 600)
check("a total over nothing is no price", Posting:PriceFromTotal(4000, 0, true), nil)

print("")
print("setting a price")

Reset()
do
    local line = LineFor(CLOTH)
    local suggested = line.unitPrice
    check("the suggestion is on the line", line.suggestedPrice, suggested)

    Posting:ApplyPrice(line, 600)
    check("the line lists at 6s", line.unitPrice, 600)
    check("and says it is the player's", line.priceBasis, "chosen")
    check("6 x 6s = 36s", line.postTotal, 3600)
    check("the suggestion is kept beside it", line.suggestedPrice, suggested)
    check("remembered for the item", Posting:GetChosenPrice(CLOTH), 600)

    local again = LineFor(CLOTH)
    check("the next redraw lists at it too", again.unitPrice, 600)
    check("still marked as the player's", again.priceBasis, "chosen")
    check("with the suggestion beside it", again.suggestedPrice, suggested)

    Posting:ApplyQuantity(again, 4)
    check("fewer of them: the total follows", again.postTotal, 2400)

    Posting:ApplyPrice(again, nil)
    check("Use suggested goes back to it", again.unitPrice, suggested)
    check("and forgets the price", Posting:GetChosenPrice(CLOTH), nil)
    check("with the suggested reason back", again.priceBasis == "chosen", false)
end

print("")
print("guards")

Reset()
check("a fifth of market is guarded normally", Posting:GetPriceFloor(SWORD), 10000)
check("but not for a price typed by hand", Posting:GetPriceFloor(SWORD, true), 500)
check("the vendor floor still holds by hand", Posting:RefusesEarly(SWORD, 400, true), true)
check("a dump at 20s goes through by hand", Posting:RefusesEarly(SWORD, 2000, true), false)
check("the same 20s is refused when not typed", Posting:RefusesEarly(SWORD, 2000), true)

-- A scan that only saw far dearer listings keeps market high; others listing
-- near the price in a recent scan lower the floor to a fifth of theirs.
rig.prices[SWORD].rivalMin, rig.prices[SWORD].seen = 5500, time() - 300
check("a recent cheap listing lowers the floor", Posting:GetPriceFloor(SWORD), 1100)
check("so 55s goes through", Posting:RefusesEarly(SWORD, 5500), false)
check("a 1c slip is still refused", Posting:RefusesEarly(SWORD, 1), true)
rig.prices[SWORD].seen = time() - 3 * 86400
check("an old scan's listing does not count", Posting:GetPriceFloor(SWORD), 10000)
rig.prices[SWORD].rivalMin = 90000
rig.prices[SWORD].seen = time() - 300
check("a dearer listing never raises it", Posting:GetPriceFloor(SWORD), 10000)
Reset()

do
    local line = LineFor(CLOTH)
    Posting:ApplyPrice(line, 50)
    check("under what a vendor pays is a loss", line.atALoss, true)
    check("and says why", line.lossReason, "vendor")
    Posting:ApplyPrice(line, 600)
    check("6s is not", line.atALoss, false)
end

print("")
print("listing")

Reset()
do
    local confirmed
    Posting.CanPost = function() return true end
    Posting.Confirm = function(_, itemID, quantity, price, check)
        confirmed = { itemID = itemID, quantity = quantity, price = price, byHand = check and check.byHand }
    end

    Posting:SetChosenPrice(CLOTH, 600)
    Posting:Request(CLOTH, 6, 721)
    check("the player's price is what is asked about", confirmed and confirmed.price, 600)
    check("marked as typed by hand", confirmed and confirmed.byHand, true)

    Posting:SetChosenPrice(CLOTH, nil)
    confirmed = nil
    Posting:Request(CLOTH, 6, 721)
    check("without one, the suggested price as before", confirmed and confirmed.price, 721)
    check("not by hand", confirmed and confirmed.byHand, false)
end

print("")
print("the editor's notes")

ns.Theme = {}
ns.Widgets = {}
ns.Profit.NetFromListing = function(_, _, price) return price * 0.95 end
assert(loadfile(lfs_cwd .. "/UI/PriceEditor.lua"))("Blackthornes_TS", ns)

Reset()
do
    local line = LineFor(CLOTH)
    local notes, refused = ns.PriceEditor.Notes(line, 600, 6)
    local text = {}
    for _, note in ipairs(notes) do text[#text + 1] = note[1] end
    text = table.concat(text, " | ")
    check("6s is not refused", refused, false)
    check("says how far under market", text:find("17% under market", 1, true) ~= nil, true)
    check("says what comes back after the cut", text:find("You get about", 1, true) ~= nil, true)

    notes, refused = ns.PriceEditor.Notes(line, 50, 6)
    check("under the vendor price is refused", refused, true)
    check("first note is the refusal", notes[1][2], "loss")

    notes, refused = ns.PriceEditor.Notes(line, nil, 6)
    check("no price yet cannot be listed", refused, true)
end

print("")
print("when cheaper, wait")

Reset()
do
    local realPrice = Posting.GetPostPrice
    Posting.GetPostPrice = function(self, itemID, link)
        if itemID == CLOTH then return 900, "floor", "the least you set", false, true end
        return realPrice(self, itemID, link)
    end

    local held
    for _, line in ipairs(Posting:GetPostable({ includeAll = true, showHeld = true })) do
        if line.itemID == CLOTH then held = line end
    end
    check("the row still shows on the drawer", held ~= nil, true)
    check("dimmed, saying why", held and held.held, "Waiting, others are selling for less")
    check("left out of what List all takes", LineFor(CLOTH), nil)
    check("other items list as before", LineFor(SWORD) ~= nil, true)
    check("a plain true still gives the short words", held and held.heldBy, "cheaper")

    -- The cheapest rival's price comes with it, and the row says both.
    Posting.GetPostPrice = function(self, itemID, link)
        if itemID == CLOTH then return 900, "floor", "the least you set", false, 700 end
        return realPrice(self, itemID, link)
    end
    held = nil
    for _, line in ipairs(Posting:GetPostable({ includeAll = true, showHeld = true })) do
        if line.itemID == CLOTH then held = line end
    end
    check("says the cheapest listing and the least set", held and held.held,
        "Waiting, cheapest listing " .. ns.Util.FormatMoney(700, { noColor = true })
        .. ", your least is " .. ns.Util.FormatMoney(900, { noColor = true }))
    check("keeps a short form", held and held.heldShort, "Waiting, others are selling for less")
    Posting:SetChosenPrice(CLOTH, 950)
    local chosen = LineFor(CLOTH)
    check("a price typed by hand lists it anyway", chosen and chosen.unitPrice, 950)
    Posting:SetChosenPrice(CLOTH, nil)

    Posting.GetPostPrice = realPrice
end
