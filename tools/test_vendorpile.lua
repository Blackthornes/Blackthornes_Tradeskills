-- An item a vendor pays more for than the auction house would after its cut
-- is left off the Sell list and counted for the vendor, not shown as a loss.
-- A price the player typed this session still lists.

local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

--------------------------------------------------------------------------------
-- A player with bags
--------------------------------------------------------------------------------

-- bags[bag][slot] = { itemID, stackCount, isLocked }
local bags = {}
local commodities = {}
local prices = {}
local bindTypes = {}
local reserved = {}
local recipes = {}
local qualities = {}
local vendorPaid = {}

C_Container = {
    GetContainerNumSlots = function(bag) return bags[bag] and #bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local entry = bags[bag] and bags[bag][slot]
        if not entry then return nil end
        return {
            itemID = entry.itemID,
            stackCount = entry.stackCount,
            isLocked = entry.isLocked and true or false,
            quality = entry.quality,
        }
    end,
}

-- The client's own item data, in the order C_Item.GetItemInfo returns it.
-- bindType is the fourteenth, which is the one under test here; the vendor
-- price is deliberately zero so no loss floor muddies these rows.
C_Item = {
    GetItemInfo = function(itemID)
        return ("item%d"):format(itemID),  -- name
            nil,                            -- link
            qualities[itemID] or 1,         -- quality
            1, 1, "Trade Goods", "Cloth",   -- ilvl, minLevel, type, subType
            20,                             -- maxStack
            "", "",                         -- equipLoc, texture
            0,                              -- sellPrice
            0, 0,                           -- classID, subclassID
            bindTypes[itemID] or 0          -- bindType
    end,
    RequestLoadItemDataByID = function() end,
}

ItemLocation = {
    CreateFromBagAndSlot = function(_, bag, slot)
        return { bag = bag, slot = slot, IsValid = function() return true end }
    end,
}

CreateFrame = function()
    local frame = {}
    for _, name in ipairs({ "SetScript", "Show", "Hide", "SetPoint", "SetSize" }) do
        frame[name] = function() end
    end
    return frame
end

GetTime = function() return os.clock() end
time = time or os.time

ns.db = {}
ns.Config = {
    Get = function(_, k)
        if k == "undercutCopper" then return 1 end
        if k == "staleAfterSeconds" then return 48 * 3600 end
        if k == "postDuration" then return 2 end
        if k == "allowPostingAtALoss" then return false end
        return nil
    end,
    GetPriceTable = function() return {} end,
}

ns.Scanner = {
    isAuctionHouseOpen = false,
    IsCommodity = function(_, itemID) return commodities[itemID] == true end,
}

ns.Prices = {
    GetValue = function(_, itemID, key)
        local entry = prices[itemID]
        return entry and entry[key] or nil
    end,
}

ns.Inventory = {
    GetCarriedBags = function() return { 0, 1, 2, 3, 4, 5 } end,

    -- Locked slots still hold stock: the count is what is there, and whether
    -- any of it can be listed right now is a separate question.
    GetBagCount = function(_, itemID)
        local total = 0
        for _, slots in pairs(bags) do
            for _, entry in ipairs(slots) do
                if entry.itemID == itemID then total = total + entry.stackCount end
            end
        end
        return total
    end,
}

ns.Recipes = { GetAccountWide = function() return recipes end }

ns.Queue = {
    GetShoppingList = function()
        local list = {}
        for itemID in pairs(reserved) do list[#list + 1] = { itemID = itemID } end
        return list
    end,
}

ns.Vendor = { GetPaid = function(_, id) return vendorPaid[id] end }
ns.Cost = { FindRecipeForItem = function() return nil end }
ns.Cost.FindAnyRecipeForItem = ns.Cost.FindRecipeForItem

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Posting.lua"))("Blackthornes_TS", ns)

local Posting = ns.Posting

-- What a craft cost is not what this file is about, and the real Analyse wants
-- a whole recipe tree to answer. A flat figure keeps the crafted rows honest
-- without dragging costing into a test about which rows appear at all.
ns.Profit.Analyse = function(_, recipeID)
    return recipeID and { costPerUnit = 1 } or nil
end

--------------------------------------------------------------------------------

local failures = 0

local function check(label, got, expected)
    local ok = got == expected
    if not ok then failures = failures + 1 end
    print(("  %-52s %-8s %s"):format(label, tostring(got), ok and "ok" or
        ("FAILED, expected " .. tostring(expected))))
end

local SCRAPS, LEATHER, TYPED = 2934, 2318, 2589

local function LineFor(lines, itemID)
    for _, line in ipairs(lines) do
        if line.itemID == itemID then return line end
    end
end

-- Scraps: 12c at auction is 11.4c after the cut, a vendor pays 15c.
-- Leather: 45c at auction, a vendor pays 10c. Typed: vendor pays more, but
-- the player set a price this session.
prices = { [SCRAPS] = { market = 13 }, [LEATHER] = { market = 46 }, [TYPED] = { market = 13 } }
commodities = { [SCRAPS] = true, [LEATHER] = true, [TYPED] = true }
vendorPaid = { [SCRAPS] = 15, [LEATHER] = 10, [TYPED] = 15 }
bags = {
    [0] = {
        { itemID = SCRAPS, stackCount = 13, quality = 1 },
        { itemID = LEATHER, stackCount = 9, quality = 1 },
        { itemID = TYPED, stackCount = 4, quality = 1 },
    },
}
Posting.chosenPrice = { [TYPED] = 20 }

print("")
print("what a vendor pays more for goes to the vendor")

do
    local lines, toVendor = Posting:GetPostable({ includeAll = true, showHeld = true })
    check("leather the auction house pays well for is offered", LineFor(lines, LEATHER) ~= nil, true)
    check("scraps a vendor pays more for are not", LineFor(lines, SCRAPS), nil)
    check("a price the player typed still lists", LineFor(lines, TYPED) ~= nil, true)
    check("and one is counted for the vendor", toVendor, 1)
    check("List all never picks the scraps",
        (Posting:GetNextPostable({ includeAll = true }, lines) or {}).itemID ~= SCRAPS, true)
end

do
    check("equal pay goes to the vendor", Posting.VendorPaysMore(1, 10, 10), true)
    check("no vendor price never does", Posting.VendorPaysMore(1, 10, nil), false)
    check("no auction price never does", Posting.VendorPaysMore(1, nil, 10), false)
end

-- Only the auction house cut counts. A deposit a listing might lose never
-- sends an item to the vendor (a player's report, 2026-11-16).
do
    local Profit = ns.Profit
    local oldEach, oldLost = Profit.LostDepositEach, Profit.LostListings
    Profit.LostDepositEach = function() return 5 end
    Profit.LostListings = function() return 0 end
    -- 100 after the 5% cut is 95
    check("a win under one deposit still lists", Posting.VendorPaysMore(1, 100, 92), false)
    check("a vendor under the cut price never wins", Posting.VendorPaysMore(1, 100, 94), false)
    check("a vendor at the cut price wins", Posting.VendorPaysMore(1, 100, 95), true)
    Profit.LostDepositEach = function() return 100 end
    check("a big deposit changes nothing", Posting.VendorPaysMore(1, 100, 94), false)
    -- the report's own numbers: 300c market, 227c vendor, a 1s deposit
    check("Simple Britches: 300c is 185c after the cut and the risk",
        Profit:NetAfterRisk(1, 300), 185)
    check("so the auction house's 285c beats a 227c vendor", Posting.VendorPaysMore(1, 300, 227), false)
    Profit.LostDepositEach, Profit.LostListings = oldEach, oldLost
end

-- A share each left from the old 1 silver floor sends nothing to the vendor
-- either (a player's sell list, 2026-11-13).
do
    local Profit = ns.Profit
    local oldLost, oldDeposits = Profit.LostListings, ns.db.deposits
    Profit.LostListings = function() return 0 end
    local before = Posting.FLOOR_ENDED - 5000
    local duration = Posting:DurationFor(9100)
    ns.db.deposits = { [9100] = { unit = 100 / 11, quantity = 11, least = 100,
        leastQuantity = 11, leastAt = before, duration = duration, at = before } }
    check("a stale 1s floor share sends nothing to the vendor",
        Posting.VendorPaysMore(9100, 12, 4), false)
    Profit.LostListings, ns.db.deposits = oldLost, oldDeposits
end

-- "Ignore Deposit:" (a player asked, 2026-11-14): ticked, no deposit is
-- counted, so profit sees only the auction house cut.
do
    local Profit = ns.Profit
    local oldGet, oldLost = ns.Config.Get, Profit.LostListings
    local ignore = false
    ns.Config.Get = function(self, k)
        if k == "ignoreDeposit" then return ignore end
        return oldGet(self, k)
    end
    Profit.LostListings = function() return 1 end
    check("off, a deposit is counted", Profit.LostDepositEach(1) > 0, true)
    ignore = true
    check("ticked, no deposit is counted", Profit.LostDepositEach(1), 0)
    check("ticked, a listing nets only the cut", Profit:NetFromListing(1, 300), 285)
    Profit.LostListings = function() return 0 end
    check("ticked, no risk is taken off either", Profit:NetAfterRisk(1, 300), 285)
    check("ticked, a 3c win over the vendor still lists", Posting.VendorPaysMore(1, 100, 92), false)
    ns.Config.Get, Profit.LostListings = oldGet, oldLost
end

-- A player's report (2026-11-16): "A vendor pays more" showed while a known
-- disenchant value beat the vendor. Breaking it pays more, so no vendor.
do
    local oldDE = ns.Disenchant
    local deValue = 662
    ns.Disenchant = { GetValue = function() return deValue end }
    check("a disenchant worth more than the vendor keeps it off the vendor",
        Posting.VendorPaysMore(1, 600, 659), false)
    deValue = 50
    check("a disenchant worth less still lets the vendor win",
        Posting.VendorPaysMore(1, 100, 96), true)
    deValue = nil
    check("no disenchant value changes nothing", Posting.VendorPaysMore(1, 100, 96), true)
    ns.Disenchant = { GetValue = function() error("boom") end }
    check("a disenchant error changes nothing", Posting.VendorPaysMore(1, 100, 96), true)
    ns.Disenchant = oldDE
end

-- A player's report (2026-11-17): one Wool Cloth listing at about 34c made
-- the Sell list say "A vendor pays more: 33c each" while its usual price was
-- 1s 33c, and Butler said to wait for a better price. It waits instead.
do
    local WOOL = 2592
    prices[WOOL] = { market = 133, rival = 35 }
    commodities[WOOL] = true
    vendorPaid[WOOL] = 33
    bags[0][#bags[0] + 1] = { itemID = WOOL, stackCount = 29, quality = 1 }
    local lines, toVendor = Posting:GetPostable({ includeAll = true, showHeld = true })
    local line = LineFor(lines, WOOL)
    check("wool is not sent to the vendor", toVendor, 1)
    check("its row stays on the list", line ~= nil, true)
    check("saying it waits, with both prices", line and line.held,
        "Waiting, vendor pays " .. ns.Util.FormatMoney(33, { noColor = true })
        .. ", auction usually " .. ns.Util.FormatMoney(133, { noColor = true }))
    check("a short form for a narrow row", line and line.heldShort, "Waiting, it usually sells for more")
    check("told it is the usual-price rule", line and line.heldBy, "usual")
    -- Show Waiting unticked hides it too, not only Butler's waits
    -- (a player's report, 2026-12-02).
    check("marked as waiting, for Show Waiting", line and line.waiting, true)
    check("List all never picks it",
        (Posting:GetNextPostable({ includeAll = true }, lines) or {}).itemID ~= WOOL, true)
    check("a usual price over the vendor pays more", Posting.UsuallyPaysMore(WOOL, 33), true)
    check("a usual price under it does not", Posting.UsuallyPaysMore(SCRAPS, 15), false)
    bags[0][#bags[0]] = nil
    prices[WOOL] = nil
end

-- A player asked (2026-11-28): "Vendor Price For:" picks the colors the
-- vendor check counts for. A green belt a vendor pays more for gets the
-- vendor note while Green is ticked, and lists at its auction price once
-- Green is unticked. Grey has no box. The vendor floor follows it too.
do
    local BELT = 15520
    prices[BELT] = { market = 20 }
    vendorPaid[BELT] = 40
    qualities[BELT] = 2
    -- Priced like the rows above: this fake auction house prices stacks.
    commodities[BELT] = true
    bags[0][#bags[0] + 1] = { itemID = BELT, stackCount = 1, quality = 2 }
    local oldGet = ns.Config.Get
    local picked = nil
    ns.Config.Get = function(self, k)
        if k == "vendorPriceFor" then return picked end
        return oldGet(self, k)
    end
    local function BeltLine()
        local lines = Posting:GetPostable({ includeAll = true, showHeld = true, showNoted = true })
        return LineFor(lines, BELT)
    end

    local line = BeltLine()
    check("no choice saved: the belt gets the vendor note",
        line and line.held, "A vendor pays more: 40c each.")
    check("no choice saved: the vendor floor holds", (Posting:GetPriceFloor(BELT)), 40)

    picked = "1234"
    line = BeltLine()
    check("Green ticked: the belt gets the vendor note",
        line and line.held, "A vendor pays more: 40c each.")

    picked = "1"
    line = BeltLine()
    check("Green unticked: the belt lists", line ~= nil, true)
    check("with no vendor note", line and line.held, nil)
    check("not as a loss", line and line.atALoss, false)
    check("and the vendor floor stands aside", Posting:GetPriceFloor(BELT, true), nil)
    check("List all can pick it",
        (Posting:GetNextPostable({ includeAll = true }, Posting:GetPostable({ includeAll = true })) or {}).itemID ~= nil, true)
    check("a white still gets the vendor check", Posting.VendorPriceFor(SCRAPS), true)

    picked = ""
    qualities[BELT] = 0
    check("grey always counts, every box unticked", Posting.VendorPriceFor(BELT), true)
    qualities[BELT] = 4
    check("purple follows its box", Posting.VendorPriceFor(BELT), false)
    picked = "4"
    qualities[BELT] = 5
    check("legendary follows Purple", Posting.VendorPriceFor(BELT), true)

    ns.Config.Get = oldGet
    bags[0][#bags[0]] = nil
    prices[BELT], vendorPaid[BELT], qualities[BELT], commodities[BELT] = nil, nil, nil, nil
end

print("")

if failures > 0 then
    error(("%d check(s) failed"):format(failures), 0)
end

print("PASS -- the vendor gets what it pays more for")
print("")
