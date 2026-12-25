-- A steady run of listings keeps going (the wheel, or quick clicks on
-- List Next), from the 2026-11-14 trace: about seven listings went up, then
-- every click said "still confirming the last listing" for three or four
-- seconds, over and over.
--
-- What must hold:
--   1. Twenty different items listed 0.35 seconds apart all go up: no click
--      is refused for listings still being confirmed.
--   2. Reading them back does not wait for the listing to stop: a listing
--      does not hold back the read, and one read settles every listing made
--      before it went out.
--   3. The reads stay few, so the auction house's allowance is not used up.
--   4. Every listing is settled as listed. None is called missing, and none
--      ends in "could not tell".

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

--- Run every timer due up to `target`, in the order they come due.
local function RunUntil(target)
    while true do
        local nextIndex, nextAt
        for i = 1, #rig.timers do
            local timer = rig.timers[i]
            if timer and timer.at <= target and (not nextAt or timer.at < nextAt) then
                nextIndex, nextAt = i, timer.at
            end
        end
        if not nextIndex then break end
        local timer = rig.timers[nextIndex]
        rig.timers[nextIndex] = false
        rig.clock = timer.at
        timer.fn()
    end
    rig.clock = target
end

C_Container = {
    GetContainerItemLink = function() return nil end,
    GetContainerNumSlots = function(bag) return rig.bags[bag] and #rig.bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local entry = rig.bags[bag] and rig.bags[bag][slot]
        if not entry then return nil end
        return { itemID = entry.itemID, stackCount = entry.stackCount, isLocked = false }
    end,
}

-- What the auction house has been sent, and what it shows when read.
local sent, listed, queries = {}, {}, 0
C_AuctionHouse = {
    -- The auction house shows a listing as soon as it is sent.
    PostItem = function(location)
        local entry = rig.bags[location.bag] and rig.bags[location.bag][location.slot]
        if entry then listed[#listed + 1] = { itemID = entry.itemID } end
    end,
    GetNumOwnedAuctions = function() return #listed end,
    GetOwnedAuctionInfo = function(index)
        local entry = listed[index]
        if not entry then return nil end
        return { itemKey = { itemID = entry.itemID }, quantity = 1, status = 0 }
    end,
    QueryOwnedAuctions = function() queries = queries + 1 end,
}
ns.Scanner = { isAuctionHouseOpen = true, isScanning = false, IsCommodity = function() return false end }
ns.Util.HasFunction = function(path)
    return path == "C_AuctionHouse.GetNumOwnedAuctions"
        or path == "C_AuctionHouse.GetOwnedAuctionInfo"
        or path == "C_AuctionHouse.QueryOwnedAuctions"
end

-- The real request queue, so its spacing and allowance are the ones played.
assert(loadfile(lfs_cwd .. "/Core/AHQueue.lua"))("Blackthornes_TS", ns)

local Posting, Auctions = ns.Posting, ns.Auctions

local check = Suite.Same

local function Said(pattern)
    for _, text in ipairs(rig.said) do
        if tostring(text):find(pattern) then return true end
    end
    return false
end

-- Twenty different items, one of each.
local ITEMS = 20
rig.bags = { [0] = {} }
for id = 1, ITEMS do
    maxStacks[1000 + id] = 1
    table.insert(rig.bags[0], { itemID = 1000 + id, stackCount = 1 })
end
Auctions:ReadOwned()

print("")
print("twenty items listed 0.35 seconds apart")

local went, refused, why = 0, 0, nil
for turn = 1, ITEMS do
    local id = 1000 + turn
    local allowed, reason = Posting:CanPost(id)
    if allowed and Posting:Post(id, 1, 1000) then
        went = went + 1
    else
        refused = refused + 1
        why = why or reason
    end
    RunUntil(rig.clock + 0.35)
end

check("every turn listed one", went, ITEMS)
check("none was refused", refused, 0)
check("no reason given", why, nil)
check("a read went out while the listing went on", queries >= 1, true)

RunUntil(rig.clock + 40)
check("every listing settled", #Posting:AllPending(), 0)
check("none called missing", Said("did not appear"), false)
check("none ended in could not tell", Said("could not tell"), false)
local listedSaid = 0
for _, text in ipairs(rig.said) do
    if tostring(text):find("^listed item") then listedSaid = listedSaid + 1 end
end
check("each was reported listed", listedSaid, ITEMS)
check("with only a few reads", queries <= 6, true)

print("")
print("a pile far past that still waits")

for id = 1, Posting.MAX_CONFIRMING do
    Posting.others = Posting.others or {}
    Posting.others[5000 + id] = { itemID = 5000 + id, startedAt = rig.clock }
end
local allowed, reason = Posting:CanPost(1)
check("the cap still holds", allowed, false)
check("and says why", reason, "still confirming the last listing")

Posting.pending, Posting.others = nil, nil
C_AuctionHouse, C_Timer, C_Item, C_Container, ItemLocation, maxStacks = nil, nil, nil, nil, nil, nil
