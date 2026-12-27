-- Choosing how many of a stack to list.
--
-- The sell list used to post whole stacks and offer no way to say otherwise:
-- twenty Linen Cloth went up as one listing of twenty or not at all. That is
-- rarely what a seller wants, and it is not undoable once the auction is up.
--
-- The rule that matters here is that the ceiling and the choice are two
-- different numbers. The ceiling is what the auction house will accept in one
-- go -- everything in the bags for a commodity, one slot's worth for gear.
-- The choice is what the player asked for, and it is clamped against the
-- ceiling on the way out, never stored clamped: bags change, and a stack that
-- grows should not stay pinned to the size it happened to be when the number
-- was typed.

local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

--------------------------------------------------------------------------------
-- A player with bags
--------------------------------------------------------------------------------

-- bags[bag][slot] = { itemID, stackCount }
local bags = {}
local commodities = {}
local prices = {}

C_Container = {
    GetContainerNumSlots = function(bag) return bags[bag] and #bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local entry = bags[bag] and bags[bag][slot]
        if not entry then return nil end
        return { itemID = entry.itemID, stackCount = entry.stackCount, isLocked = false }
    end,
}

-- MakeLocation only needs something that answers IsValid.
ItemLocation = {
    CreateFromBagAndSlot = function(_, bag, slot)
        return { bag = bag, slot = slot, IsValid = function() return true end }
    end,
}

-- Core/Util.lua builds a worker frame at load time. Nothing here drives it.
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
    -- The containers the character carries, reagent bag last. Posting walks
    -- whatever this returns rather than keeping a range of its own, which is
    -- how a reagent bag came to be invisible to the sell list.
    GetCarriedBags = function() return { 0, 1, 2, 3, 4, 5 } end,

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

ns.Recipes = { GetAccountWide = function() return {} end }
ns.Queue = { GetShoppingList = function() return {} end }

-- Nothing here is craftable, so the profit side stays out of the way and the
-- prices are whatever the price table says.
ns.Cost = { FindRecipeForItem = function() return nil end }
ns.Cost.FindAnyRecipeForItem = ns.Cost.FindRecipeForItem

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Posting.lua"))("Blackthornes_TS", ns)

local Posting = ns.Posting

--------------------------------------------------------------------------------

local check = Suite.Same

--- The one postable line for an item, from a real GetPostable run.
local function LineFor(itemID)
    for _, line in ipairs(Posting:GetPostable({ includeAll = true })) do
        if line.itemID == itemID then return line end
    end
end

local LINEN, SWORD = 2589, 7955

local function Reset()
    Posting.chosenQuantity = {}
    commodities = { [LINEN] = true }
    prices = { [LINEN] = { market = 40 }, [SWORD] = { market = 5000 } }

    -- Linen across two slots, because a commodity lists from every bag at once
    -- and a single-slot reading would be the bug this guards.
    bags = {
        [0] = {
            { itemID = LINEN, stackCount = 20 },
            { itemID = LINEN, stackCount = 12 },
            { itemID = SWORD, stackCount = 1 },
        },
    }
end

print("")
print("what a ceiling is")

Reset()

do
    local line = LineFor(LINEN)
    check("a commodity may list every one in the bags", line.maxQuantity, 32)
    check("and does so until told otherwise", line.postQuantity, 32)
end

do
    local line = LineFor(SWORD)
    check("an item auction is capped at one slot", line.maxQuantity, 1)
    check("and lists that", line.postQuantity, 1)
end

print("")
print("asking for fewer")

Reset()
Posting:SetChosenQuantity(LINEN, 5)

do
    local line = LineFor(LINEN)
    check("the amount asked for is what lists", line.postQuantity, 5)
    check("the ceiling is unchanged", line.maxQuantity, 32)
    check("the value follows the amount", line.postTotal, 5 * 40)
    check("what is in the bags is still reported", line.count, 32)
    check("and what it is all worth", line.total, 32 * 40)
end

print("")
print("asking for more than there is")

Reset()
Posting:SetChosenQuantity(LINEN, 100)

check("clamped to what can go up", LineFor(LINEN).postQuantity, 32)

-- Remembered unclamped on purpose: craft more and the number asked for is
-- still the number meant. Clamping on the way in would quietly forget it.
bags[0][1].stackCount = 90
check("and the full amount comes back once it can", LineFor(LINEN).postQuantity, 100)

print("")
print("asking for everything")

Reset()
Posting:ApplyQuantity(LineFor(LINEN), 32)

check("listing the lot is not a choice to remember", Posting.chosenQuantity[LINEN], nil)

-- The point of forgetting it: a later, larger stack lists in full rather than
-- staying pinned at today's 32.
bags[0][1].stackCount = 50
check("so a bigger stack lists in full", LineFor(LINEN).postQuantity, 62)

print("")
print("changing a line in place")

Reset()

do
    -- The panel edits the line it already has rather than rebuilding the list,
    -- which would scroll it back to the top mid-edit.
    local line = LineFor(LINEN)
    local applied = Posting:ApplyQuantity(line, 8)

    check("it reports what it actually applied", applied, 8)
    check("the line lists that many", line.postQuantity, 8)
    check("and is worth that many", line.postTotal, 8 * 40)
    check("a later read agrees", LineFor(LINEN).postQuantity, 8)
end

do
    local line = LineFor(LINEN)
    check("nonsense leaves the choice alone", Posting:ApplyQuantity(line, "twelve"), 8)
    check("zero is not a listing", Posting:ApplyQuantity(line, 0), 1)
    check("nor is a negative one", Posting:ApplyQuantity(line, -5), 1)
    check("halves round down to whole items", Posting:ApplyQuantity(line, 7.9), 7)
end

print("")
print("forgetting a choice")

Reset()
Posting:SetChosenQuantity(LINEN, 4)
check("chosen", LineFor(LINEN).postQuantity, 4)

Posting:ClearChosenQuantity(LINEN)
check("cleared, so back to everything", LineFor(LINEN).postQuantity, 32)

print("")
print("one item's choice is its own")

Reset()
Posting:SetChosenQuantity(LINEN, 3)
check("the item chosen lists fewer", LineFor(LINEN).postQuantity, 3)
check("another item is untouched", LineFor(SWORD).postQuantity, 1)

print("")
print("stock kept in a reagent bag")

Reset()

-- Everything in the reagent bag and nothing loose, which is how the bug was
-- reported: the counts said none, and the sell list offered nothing to sell.
bags = {
    [5] = {
        { itemID = LINEN, stackCount = 20 },
        { itemID = LINEN, stackCount = 12 },
    },
}

do
    local line = LineFor(LINEN)
    check("the reagent bag is offered for sale",  line ~= nil, true)
    check("with everything in it",                line and line.maxQuantity, 32)
end

print("")
print("bags and reagent bag together")

Reset()
bags[5] = { { itemID = LINEN, stackCount = 8 } }

check("both are counted", LineFor(LINEN).maxQuantity, 40)

print("")
print("crafted stock a queued craft needs")

-- Linen is made by one of the account's recipes here, and a queued craft
-- needs 3 of it. Only those 3 are held back: holding back all 32 kept a
-- stack off Post Crafted for the sake of one queued bag.
Reset()
ns.Recipes.GetAccountWide = function() return { [100] = { recipeID = 100, outputItemID = LINEN } } end
ns.Profit.Analyse = function() return nil end
ns.Profit.UnitCostForSale = function() return nil end
ns.Queue.GetReservedItems = function() return { [LINEN] = 3 } end

do
    local line = LineFor(LINEN)
    check("the rest of a crafted stack still lists", line and line.maxQuantity, 29)
end

ns.Queue.GetReservedItems = function() return { [LINEN] = 40 } end
check("a stack the queue needs all of is kept", LineFor(LINEN), nil)

--------------------------------------------------------------------------------
-- List This Many: the number a row starts at
--------------------------------------------------------------------------------

print("")
print("List This Many")

ns.Queue.GetReservedItems = nil
ns.Recipes.GetAccountWide = function() return {} end
local GetSetting, amount = ns.Config.Get, nil
ns.Config.Get = function(self, key)
    if key == "listAmount" then return amount end
    return GetSetting(self, key)
end
-- As the counter hears both windows (Posting's own listings and the ones
-- Blackthornes UI's Sell form makes).
assert(loadfile(lfs_cwd .. "/UI/SaleTotal.lua"))("Blackthornes_TS", ns)
local function Listed(itemID, count) ns.SaleTotal:NoteListed(itemID, count, 40) end
local function Next()
    local line = Posting:GetNextPostable({ includeAll = true })
    return line and line.itemID
end
local function Fresh(number)
    Reset()
    Posting:ForgetChecks()
    amount = number
end

Fresh(0)
check("0 lists all of them", LineFor(LINEN).postQuantity, 32)
Listed(LINEN, 32)
Listed(SWORD, 1)
check("and never sends List Next past an item", Next(), SWORD)

Fresh(2)
check("a row starts at the number", LineFor(LINEN).postQuantity, 2)
check("its worth is for that many", LineFor(LINEN).postTotal, 2 * LineFor(LINEN).unitPrice)
check("never more than can go up", LineFor(SWORD).postQuantity, 1)

-- Typing the lot is a choice now, or the row would fall back to 2.
Posting:ApplyQuantity(LineFor(LINEN), 32)
check("all of them typed on the row stays all", LineFor(LINEN).postQuantity, 32)
bags[0][3] = { itemID = LINEN, stackCount = 10 }
check("and still all when more come in", LineFor(LINEN).postQuantity, 42)

Fresh(2)
Posting:ApplyQuantity(LineFor(LINEN), 5)
check("another number on the row wins", LineFor(LINEN).postQuantity, 5)
Posting:ApplyQuantity(LineFor(LINEN), 1)
check("a smaller one too", LineFor(LINEN).postQuantity, 1)

-- Blackthornes UI's Sell form (Read/Tradeskills.lua, KeepQuantity) sends
-- the item alone.
Fresh(2)
Posting:ClearChosenQuantity(LINEN)
check("all of them typed in the other window's form stays all", LineFor(LINEN).postQuantity, 32)

-- Holding no more than the number is not a wish for all of them later.
Fresh(2)
bags = { [0] = { { itemID = LINEN, stackCount = 2 } } }
Posting:ApplyQuantity(LineFor(LINEN), 2)
bags[0][1].stackCount = 12
check("2 of 2 is still 2 after more come in", LineFor(LINEN).postQuantity, 2)

-- List Next puts the number up once and goes on.
Fresh(2)
prices[LINEN].market = 9000
bags = { [0] = { { itemID = LINEN, stackCount = 10 }, { itemID = SWORD, stackCount = 1 },
    { itemID = SWORD, stackCount = 1 }, { itemID = SWORD, stackCount = 1 } } }
check("List Next starts with the linen", Next(), LINEN)
check("two items to list", (Posting:GetSummary({ includeAll = true })), 2)
Listed(LINEN, 2)
bags[0][1].stackCount = 8
check("2 up, so it goes on to the next item", Next(), SWORD)
check("and counts one item less", (Posting:GetSummary({ includeAll = true })), 1)
check("the row stays, for its own List button", LineFor(LINEN).postQuantity, 2)
Listed(SWORD, 1)
check("gear goes up one at a time until 2 are up", Next(), SWORD)
Listed(SWORD, 1)
check("then nothing is left for List Next", Next(), nil)
Posting:ApplyQuantity(LineFor(LINEN), 8)
check("asking for all of one brings it back", Next(), LINEN)
Posting:ForgetChecks()
Posting.chosenQuantity = {}
check("the next visit starts over", Next(), LINEN)
Listed(LINEN, 2)
amount = 0
check("back to all, it lists the rest", Next(), LINEN)

-- A new number typed after its listing went up is a new ask.
Fresh(2)
bags = { [0] = { { itemID = LINEN, stackCount = 10 } } }
Listed(LINEN, 5)
Posting:ApplyQuantity(LineFor(LINEN), 3)
check("3 typed after 5 went up lists 3 more", Next(), LINEN)
Listed(LINEN, 3)
Posting:ApplyQuantity(LineFor(LINEN), 3)
check("the same 3 again is no new ask", Next(), nil)

-- Listed but not confirmed yet, with Fast Listing off: the same 2 would
-- go up twice.
Fresh(2)
bags = { [0] = { { itemID = LINEN, stackCount = 10 } } }
Posting.pending = { itemID = LINEN }
local waiting, settling = Posting:GetNextPostable({ includeAll = true })
check("one still being confirmed waits", waiting, nil)
check("and List Next can say so", settling, true)
Posting.pending = nil

-- Potential Sale Total stays put as things are listed.
local function Left() return (ns.SaleTotal.Left(Posting:GetPostable({ includeAll = true }))) end
check("the total counts the 2 to list", Left(), 2 * LineFor(LINEN).unitPrice)
Listed(LINEN, 2)
check("and none of the rest once they are up", Left(), 0)

-- Only the rest of the number, when part of it is up already.
Fresh(5)
bags = { [0] = { { itemID = LINEN, stackCount = 10 } } }
Listed(LINEN, 3)
check("3 of 5 are up, so 2 are left to list", LineFor(LINEN).postQuantity, 2)
check("and List Next still offers them", Next(), LINEN)
Posting:ApplyQuantity(LineFor(LINEN), 5)
check("5 typed on that row lists 5", LineFor(LINEN).postQuantity, 5)

-- The other window hands over a typed number after its listing counted.
Fresh(2)
bags = { [0] = { { itemID = LINEN, stackCount = 10 } } }
Listed(LINEN, 5)
Posting:SetChosenQuantity(LINEN, 5)
check("a number handed over late does not list twice", Next(), nil)

-- The read back never answered: counted, so the same 2 don't go up twice.
Fresh(2)
bags = { [0] = { { itemID = LINEN, stackCount = 10 } } }
Posting.pending = { itemID = LINEN, quantity = 2, unitPrice = 40, isCommodity = true, startedAt = 0 }
Posting:ResolvePending(nil)
Posting.pending = nil
check("a listing nothing is known about is counted", Next(), nil)

-- The auction house closed before the read back settled.
for _, posted in ipairs({ 1, false }) do
    Fresh(2)
    bags = { [0] = { { itemID = LINEN, stackCount = 8 } } }
    Posting.pending = { itemID = LINEN, quantity = 2, unitPrice = 40, isCommodity = true, startedAt = 0 }
    Posting:ForgetChecks()
    Posting:ResolvePending(posted or nil, posted and true)
    Posting.pending = nil
    check("last visit's listing does not count in the next one", Next(), LINEN)
end
