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

local rig = dofile(lfs_cwd .. "/tools/rig_posting_wait.lua")
local ns = rig.ns
C_Timer = {
    After = function(delay, fn) rig.timers[#rig.timers + 1] = { at = rig.clock + delay, fn = fn } end,
    NewTicker = function(every, fn)
        local ticker = { cancelled = false }
        function ticker:Cancel() self.cancelled = true end
        local function Tick()
            if ticker.cancelled then return end
            fn()
            if not ticker.cancelled then rig.timers[#rig.timers + 1] = { at = rig.clock + every, fn = Tick } end
        end
        rig.timers[#rig.timers + 1] = { at = rig.clock + every, fn = Tick }
        return ticker
    end,
}

C_Container = {
    GetContainerItemLink = function() return nil end,
    GetContainerNumSlots = function(bag) return rig.bags[bag] and #rig.bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local entry = rig.bags[bag] and rig.bags[bag][slot]
        if not entry then return nil end
        return { itemID = entry.itemID, stackCount = entry.stackCount, isLocked = entry.locked == true, isBound = entry.bound == true }
    end,
}

-- What the auction house has been sent, and what it shows when read.
local sent, listed, queries = {}, {}, 0
C_AuctionHouse = {
    -- The auction house shows a listing as soon as it is sent.
    PostItem = function(location)
        sent[#sent + 1] = location
        local entry = rig.bags[location.bag] and rig.bags[location.bag][location.slot]
        if entry then listed[#listed + 1] = { itemID = entry.itemID } end
    end,
    GetNumOwnedAuctions = function() return #listed end,
    GetOwnedAuctionInfo = function(index)
        local entry = listed[index]
        if not entry then return nil end
        return { itemKey = { itemID = entry.itemID }, quantity = 1, status = 0 }
    end,
    -- What the game says about a copy; sellValid is set by each case.
    IsSellItemValid = function() return sellValid end,
    IsThrottledMessageSystemReady = function() return true end,
}
ns.Scanner = { isAuctionHouseOpen = true, isScanning = false, IsCommodity = function() return false end }
ns.Util.HasFunction = function(path)
    return path == "C_AuctionHouse.GetNumOwnedAuctions"
        or path == "C_AuctionHouse.GetOwnedAuctionInfo"
        or path == "C_AuctionHouse.QueryOwnedAuctions"
        or path == "C_AuctionHouse.IsSellItemValid"
        or path == "C_AuctionHouse.IsThrottledMessageSystemReady"
end

-- The real request queue, so its spacing and allowance are the ones played.
assert(loadfile(lfs_cwd .. "/Core/AHQueue.lua"))("Blackthornes_TS", ns)

local Posting = ns.Posting

local check = Suite.Same

local function Said(pattern)
    for _, text in ipairs(rig.said) do
        if tostring(text):find(pattern, 1, true) then return true end
    end
    return false
end

local GREEN = 2001
maxStacks[GREEN] = 1

local function Fresh(entries, valid)
    for k in pairs(rig.said) do rig.said[k] = nil end
    rig.bags = { [0] = entries }
    sellValid = valid
    Posting.passedOver = nil
    Posting.pending, Posting.others = nil, nil
    Posting:ForgetSellInfo()
    rig.clock = rig.clock + 60
end

print("")
print("1. every copy locked while a batch goes up")
Fresh({ { itemID = GREEN, stackCount = 1, locked = true },
        { itemID = GREEN, stackCount = 1, locked = true } }, true)
Posting.pending = { itemID = GREEN, startedAt = rig.clock - 1 }
check("listing refused", Posting:Post(GREEN, 1, 5000, true), false)
check("says still listing", Said("Still listing the last one"), true)
check("does not say cannot be auctioned", Said("cannot be auctioned"), false)
check("item kept on the list", Posting:IsPassedOver(GREEN), false)

print("")
print("2a. the game says no while another listing is being confirmed")
Fresh({ { itemID = GREEN, stackCount = 1 } }, false)
Posting.pending = { itemID = 3001, startedAt = rig.clock }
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
    rig.clock = rig.clock + 1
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
Posting.pending = { itemID = 3001, startedAt = rig.clock - 30 }
check("listing sent", Posting:Post(GREEN, 1, 5000, true), true)
check("does not say still listing", Said("Still listing"), false)

-- A player's report, 2026-12-03: every click refused as in use,
-- for greens sitting in the bags. A copy can be locked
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
