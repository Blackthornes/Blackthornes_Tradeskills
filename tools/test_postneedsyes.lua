-- A listing the game wants a second yes for still goes up (a player's
-- report, 2026-11-29): List, then List It, said "listing 1x ..." and three
-- seconds later "did not appear in your auctions", every time, while the
-- same item sold fine from the game's own Sell tab.
--
-- C_AuctionHouse.PostItem and PostCommodity return needsConfirmation. On
-- true the game has listed nothing yet: it waits for ConfirmPostItem (or
-- ConfirmPostCommodity) with the same arguments. The game's Sell tab asks
-- in a pop-up and sends it from there; that pop-up knows nothing of a
-- listing an addon sent, so ours waited forever.
--
-- What must hold:
--   1. An item listing the game answers true to is confirmed in the same
--      click, with the very arguments it was sent with, and goes up.
--   2. The same for a stack sold as a commodity.
--   3. A listing the game answers false to is never confirmed: it is up.
--   4. A client with no confirm call still lists as before.

local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return false end
local said = {}
ns.Print = function(text) said[#said + 1] = text end
ns.Warn = ns.Print
ns.PrintRaw, ns.Debug = function() end, function() end

--------------------------------------------------------------------------------
-- A clock and timers
--------------------------------------------------------------------------------

local clock = 100
GetTime = function() return clock end
time = time or os.time

local timers = {}
C_Timer = {
    After = function(delay, fn) timers[#timers + 1] = { at = clock + delay, fn = fn } end,
    NewTicker = function(every, fn)
        local ticker = { cancelled = false }
        function ticker:Cancel() self.cancelled = true end
        local function Tick()
            if ticker.cancelled then return end
            fn()
            if not ticker.cancelled then timers[#timers + 1] = { at = clock + every, fn = Tick } end
        end
        timers[#timers + 1] = { at = clock + every, fn = Tick }
        return ticker
    end,
}

--- Run every timer due up to `target`, in the order they come due.
local function RunUntil(target)
    while true do
        local nextIndex, nextAt
        for i = 1, #timers do
            local timer = timers[i]
            if timer and timer.at <= target and (not nextAt or timer.at < nextAt) then
                nextIndex, nextAt = i, timer.at
            end
        end
        if not nextIndex then break end
        local timer = timers[nextIndex]
        timers[nextIndex] = false
        clock = timer.at
        timer.fn()
    end
    clock = target
end

--------------------------------------------------------------------------------
-- A player with bags, and an auction house that shows what it was sent only
-- once we say so
--------------------------------------------------------------------------------

local bags = {}
maxStacks = {}

C_Item = {
    GetItemInfo = function(itemID)
        return "item", nil, 2, 1, 1, "Consumable", "", maxStacks[itemID] or 20
    end,
}

C_Container = {
    GetContainerItemLink = function() return nil end,
    GetContainerNumSlots = function(bag) return bags[bag] and #bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local entry = bags[bag] and bags[bag][slot]
        if not entry then return nil end
        return { itemID = entry.itemID, stackCount = entry.stackCount, isLocked = false }
    end,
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

-- The auction house, as the game's own notes describe it: a listing it
-- wants a yes for (needsYes) is held until the confirm call repeats it.
local sent, confirmed, listed, queries = {}, {}, {}, 0
local needsYes = {}
local commodities = {}

local function ItemAt(location)
    local entry = bags[location.bag] and bags[location.bag][location.slot]
    return entry and entry.itemID
end

local function Same(a, b)
    for index = 1, 5 do
        if a[index] ~= b[index] then return false end
    end
    return true
end

local function Send(kind, ...)
    local call = { kind = kind, ... }
    sent[#sent + 1] = call
    local itemID = ItemAt(call[1])
    if needsYes[itemID] then
        call.waiting = true
        return true
    end
    listed[#listed + 1] = { itemID = itemID }
    return false
end

local function Confirm(kind, ...)
    local call = { kind = kind, ... }
    confirmed[#confirmed + 1] = call
    for _, earlier in ipairs(sent) do
        if earlier.waiting and earlier.kind == kind and Same(earlier, call) then
            earlier.waiting = nil
            listed[#listed + 1] = { itemID = ItemAt(call[1]) }
            return
        end
    end
end

C_AuctionHouse = {
    PostItem = function(...) return Send("item", ...) end,
    PostCommodity = function(...) return Send("commodity", ...) end,
    ConfirmPostItem = function(...) Confirm("item", ...) end,
    ConfirmPostCommodity = function(...) Confirm("commodity", ...) end,
    GetNumOwnedAuctions = function() return #listed end,
    GetOwnedAuctionInfo = function(index)
        local entry = listed[index]
        if not entry then return nil end
        return { itemKey = { itemID = entry.itemID }, quantity = 1, status = 0 }
    end,
    QueryOwnedAuctions = function() queries = queries + 1 end,
}



ns.db = {}
ns.Config = {
    Get = function(_, k)
        if k == "undercutCopper" then return 1 end
        if k == "staleAfterSeconds" then return 48 * 3600 end
        if k == "postDuration" then return 2 end
        return nil
    end,
    GetPriceTable = function() return {} end,
    GetRealmKey = function() return "TestRealm" end,
}
ns.Scanner = { isAuctionHouseOpen = true, isScanning = false, IsCommodity = function(_, itemID) return commodities[itemID] == true end }
ns.Prices = { GetValue = function() return 1000 end }
ns.Inventory = {
    GetCarriedBags = function() return { 0 } end,
    GetBagCount = function(_, itemID)
        local total = 0
        for _, entry in ipairs(bags[0] or {}) do
            if entry.itemID == itemID then total = total + entry.stackCount end
        end
        return total
    end,
    GetOwnedCount = function() return 0 end,
}
ns.Recipes = { GetAccountWide = function() return {} end, GetAny = function() return nil end }
ns.Queue = { GetShoppingList = function() return {} end, GetAll = function() return {} end }
ns.Cost = { FindRecipeForItem = function() return nil end }
ns.Cost.FindAnyRecipeForItem = ns.Cost.FindRecipeForItem


assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
ns.Util.HasFunction = function(path)
    return path == "C_AuctionHouse.GetNumOwnedAuctions"
        or path == "C_AuctionHouse.GetOwnedAuctionInfo"
        or path == "C_AuctionHouse.QueryOwnedAuctions"
end
ns.Util.GetItemLabel = function(i) return "item" .. tostring(i) end
ns.Util.FormatMoney = function(c) return tostring(c) end

-- The real request queue, so its spacing and allowance are the ones played.
assert(loadfile(lfs_cwd .. "/Core/AHQueue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Posting.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Auctions.lua"))("Blackthornes_TS", ns)

local Posting, Auctions = ns.Posting, ns.Auctions

local failures = 0
local function check(label, got, expected)
    local ok = got == expected
    if not ok then failures = failures + 1 end
    print(("  %-58s %-8s %s"):format(label, tostring(got), ok and "ok" or
        ("FAILED, expected " .. tostring(expected))))
end

local function Said(pattern)
    for _, text in ipairs(said) do
        if tostring(text):find(pattern) then return true end
    end
    return false
end

local function Listed(itemID)
    local count = 0
    for _, entry in ipairs(listed) do
        if entry.itemID == itemID then count = count + 1 end
    end
    return count
end

local PAGE, CLOTH, BAG = 2740, 2589, 4496
maxStacks[PAGE], maxStacks[BAG] = 1, 1
commodities[CLOTH] = true
bags = { [0] = {
    { itemID = PAGE, stackCount = 1 },
    { itemID = CLOTH, stackCount = 20 },
    { itemID = BAG, stackCount = 1 },
} }
Auctions:ReadOwned()

print("")
print("a page the game wants a yes for")

needsYes[PAGE] = true
check("the click lists it", Posting:Post(PAGE, 1, 695), true)
check("one listing was sent", #sent, 1)
check("and confirmed in the same click", #confirmed, 1)
check("with what it was sent with", confirmed[1] and Same(sent[1], confirmed[1]) or false, true)
check("as buyout only", confirmed[1] and confirmed[1][4] == nil and confirmed[1][5] == 695 or false, true)
RunUntil(clock + 40)
check("it is in your auctions", Listed(PAGE), 1)
check("said as listed", Said("^listed item" .. PAGE), true)
check("never called missing", Said("did not appear"), false)
check("the auction house is not blamed", Said("refusing listings"), false)

print("")
print("a stack of cloth the game wants a yes for")

needsYes[CLOTH] = true
said = {}
check("the click lists it", Posting:Post(CLOTH, 20, 1000), true)
check("confirmed as a commodity", confirmed[2] and confirmed[2].kind, "commodity")
check("with what it was sent with", confirmed[2] and Same(sent[2], confirmed[2]) or false, true)
RunUntil(clock + 40)
check("it is in your auctions", Listed(CLOTH), 1)
check("never called missing", Said("did not appear"), false)

print("")
print("a bag the game takes at once")

said = {}
check("the click lists it", Posting:Post(BAG, 1, 300), true)
check("one more was sent", #sent, 3)
check("nothing more was confirmed", #confirmed, 2)
RunUntil(clock + 40)
check("it is in your auctions once", Listed(BAG), 1)

print("")
print("a client with no confirm call")

C_AuctionHouse.ConfirmPostItem = nil
needsYes[PAGE] = nil
bags[0][1] = { itemID = PAGE, stackCount = 1 }
said = {}
check("the click still lists", Posting:Post(PAGE, 1, 700), true)
RunUntil(clock + 40)
check("nothing raised", Said("refused the listing"), false)

Posting.pending, Posting.others = nil, nil
C_AuctionHouse, C_Timer, C_Item, C_Container, ItemLocation, maxStacks = nil, nil, nil, nil, nil, nil

print("")
if failures > 0 then
    error(("FAIL -- %d check(s) failed"):format(failures))
end

print("PASS -- a listing the game wants a yes for is confirmed and goes up")
