-- "[Item] cannot be auctioned" on a green the game's own Sell tab lists fine
-- (a player's report, 2026-11-30). Posting:Post took a short "no" from
-- GetSellInfo as a refusal, said so, and passed the item over. Two short
-- "no"s are only the last listing still going up:
--   1. Every copy is locked: a batch of greens that don't stack locks them
--      all while it goes up.
--   2. A free copy is there, but the game says it can't be sold while the
--      auction house is busy (a listing still being confirmed, or a yes for
--      the same item a moment ago).
-- Both say "Still listing the last one" and keep the item, but only while a
-- listing of ours truly is going up (2026-12-02, cases 2b and 2c). A free copy
-- the game says no to with nothing going up is listed anyway, and the read
-- back says whether it went up. A soulbound copy says "cannot be auctioned".

-- The suites share one Lua state: put back every global this one sets.
local NAMES = { "sellValid", "maxStacks", "C_Item", "C_Container", "ItemLocation",
    "CreateFrame", "C_AuctionHouse", "GetTime", "C_Timer", "time",
    "GetCursorInfo", "AuctionHouseMultisellProgressFrame" }
local before = {}
for _, name in ipairs(NAMES) do before[name] = _G[name] end
local function PutBack()
    for _, name in ipairs(NAMES) do _G[name] = before[name] end
end

sellValid = true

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
        return { itemID = entry.itemID, stackCount = entry.stackCount, isLocked = entry.locked == true, isBound = entry.bound == true }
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

-- What the auction house has been sent, and what it shows when read.
local sent, listed, queries = {}, {}, 0
C_AuctionHouse = {
    -- The auction house shows a listing as soon as it is sent.
    PostItem = function(location)
        sent[#sent + 1] = location
        local entry = bags[location.bag] and bags[location.bag][location.slot]
        if entry then listed[#listed + 1] = { itemID = entry.itemID } end
    end,
    GetNumOwnedAuctions = function() return #listed end,
    GetOwnedAuctionInfo = function(index)
        local entry = listed[index]
        if not entry then return nil end
        return { itemKey = { itemID = entry.itemID }, quantity = 1, status = 0 }
    end,
    QueryOwnedAuctions = function() queries = queries + 1 end,
    -- What the game says about a copy; sellValid is set by each case.
    IsSellItemValid = function() return sellValid end,
    IsThrottledMessageSystemReady = function() return true end,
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
ns.Scanner = { isAuctionHouseOpen = true, isScanning = false, IsCommodity = function() return false end }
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
        or path == "C_AuctionHouse.IsSellItemValid"
        or path == "C_AuctionHouse.IsThrottledMessageSystemReady"
end
ns.Util.GetItemLabel = function(i) return "item" .. tostring(i) end
ns.Util.FormatMoney = function(c) return tostring(c) end

-- The real request queue, so its spacing and allowance are the ones played.
assert(loadfile(lfs_cwd .. "/Core/AHQueue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Posting.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Auctions.lua"))("Blackthornes_TS", ns)

local Posting = ns.Posting

local failures = 0
local function check(label, got, expected)
    local ok = got == expected
    if not ok then failures = failures + 1 end
    print(("  %-58s %-8s %s"):format(label, tostring(got), ok and "ok" or
        ("FAILED, expected " .. tostring(expected))))
end

local function Said(pattern)
    for _, text in ipairs(said) do
        if tostring(text):find(pattern, 1, true) then return true end
    end
    return false
end

local GREEN = 2001
maxStacks[GREEN] = 1

local function Fresh(entries, valid)
    for k in pairs(said) do said[k] = nil end
    bags = { [0] = entries }
    sellValid = valid
    Posting.passedOver = nil
    Posting.pending, Posting.others = nil, nil
    Posting:ForgetSellInfo()
    clock = clock + 60
end

print("")
print("1. every copy locked while a batch goes up")
Fresh({ { itemID = GREEN, stackCount = 1, locked = true },
        { itemID = GREEN, stackCount = 1, locked = true } }, true)
Posting.pending = { itemID = GREEN, startedAt = clock - 1 }
check("listing refused", Posting:Post(GREEN, 1, 5000, true), false)
check("says still listing", Said("Still listing the last one"), true)
check("does not say cannot be auctioned", Said("cannot be auctioned"), false)
check("item kept on the list", Posting:IsPassedOver(GREEN), false)

print("")
print("2a. the game says no while another listing is being confirmed")
Fresh({ { itemID = GREEN, stackCount = 1 } }, false)
Posting.pending = { itemID = 3001, startedAt = clock }
check("listing refused", Posting:Post(GREEN, 1, 5000, true), false)
check("says still listing", Said("Still listing the last one"), true)
check("does not say cannot be auctioned", Said("cannot be auctioned"), false)
check("item kept on the list", Posting:IsPassedOver(GREEN), false)

-- A player's report, 2026-12-02: "Still listing the last one" on the first
-- click of a visit, and on every click for one random suffix green, while
-- other items listed fine. The Sell list asks the game about each row every
-- time it draws, so a yes from a moment ago was always there, and any no at
-- the click read as "still listing" with nothing going up.
print("")
print("2b. the Sell list saw a yes a moment ago, the game says no at the click")
Fresh({ { itemID = GREEN, stackCount = 1 } }, true)
check("the Sell list's answer is yes", Posting:GetSellInfo(GREEN, { bag = 0, slot = 1 }, true), true)
sellValid = false
local sentBefore = #sent
for try = 1, 6 do
    clock = clock + 1
    Posting:GetSellInfo(GREEN, { bag = 0, slot = 1 }, true)
end
sellValid = true
Posting:GetSellInfo(GREEN, { bag = 0, slot = 1 }, true)
sellValid = false
check("nothing going up", Posting.pending == nil, true)
check("listing sent", Posting:Post(GREEN, 1, 5000, true), true)
check("does not say still listing", Said("Still listing"), false)
check("the game was asked to list it", #sent, sentBefore + 1)

print("")
print("2c. a stalled listing does not hold every click back")
Fresh({ { itemID = GREEN, stackCount = 1 } }, false)
Posting.pending = { itemID = 3001, startedAt = clock - 30 }
check("listing sent", Posting:Post(GREEN, 1, 5000, true), true)
check("does not say still listing", Said("Still listing"), false)

-- a player's report, Discord 2026-12-03: "is in use right now. Put it back in your
-- bags" on greens sitting in the bags, every click. A copy can be locked
-- with nothing of ours going up and nothing on the cursor: the game's own
-- Sell slot locks the copy put in it (C_Item.LockItem), and a right-click
-- in the bags with the auction house open puts it there. The game's own
-- Sell tab lists from that locked copy, so a lock alone never stops ours.
print("")
print("2d. locked with nothing of ours going up, not on the cursor")
Fresh({ { itemID = GREEN, stackCount = 1, locked = true } }, true)
local sentBefore2d = #sent
check("listing sent", Posting:Post(GREEN, 1, 5000, true), true)
check("does not say it is in use", Said("is in use right now"), false)
check("does not say still listing", Said("Still listing"), false)
check("listed from the locked copy", #sent == sentBefore2d + 1 and sent[#sent].slot == 1, true)
check("item kept on the list", Posting:IsPassedOver(GREEN), false)

print("")
print("2e. on the cursor with nothing of ours going up")
Fresh({ { itemID = GREEN, stackCount = 1, locked = true } }, true)
GetCursorInfo = function() return "item", GREEN end
local sentBefore2e = #sent
check("listing refused", Posting:Post(GREEN, 1, 5000, true), false)
check("says it is in use", Said("is in use right now"), true)
check("nothing sent", #sent, sentBefore2e)
check("item kept on the list", Posting:IsPassedOver(GREEN), false)
GetCursorInfo = nil

print("")
print("2f. the game's own Sell tab is listing several")
Fresh({ { itemID = GREEN, stackCount = 1, locked = true } }, true)
AuctionHouseMultisellProgressFrame = { IsShown = function() return true end }
local sentBefore2f = #sent
check("listing refused", Posting:Post(GREEN, 1, 5000, true), false)
check("says it is in use", Said("is in use right now"), true)
check("nothing sent", #sent, sentBefore2f)
AuctionHouseMultisellProgressFrame = nil

print("")
print("3. a no from an idle auction house on a free copy still lists")
Fresh({ { itemID = GREEN, stackCount = 1 } }, false)
check("listing sent", Posting:Post(GREEN, 1, 5000, true), true)
check("does not say cannot be auctioned", Said("cannot be auctioned"), false)
check("item kept on the list", Posting:IsPassedOver(GREEN), false)

Fresh({ { itemID = GREEN, stackCount = 1, bound = true } }, true)
check("soulbound copy refused", Posting:Post(GREEN, 1, 5000, true), false)
check("soulbound says cannot be auctioned", Said("cannot be auctioned"), true)
check("soulbound does not say still listing", Said("Still listing"), false)
check("soulbound passed over", Posting:IsPassedOver(GREEN), true)

PutBack()

print("")
if failures > 0 then
    error(("FAIL -- %d check(s) failed"):format(failures))
end
print("PASS -- a short no while the last listing goes up keeps the item")
