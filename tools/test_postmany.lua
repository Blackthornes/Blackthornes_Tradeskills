-- Several copies of an item that does not stack, in one listing click.
--
-- An item that cannot stack and has no random suffix lists every copy at once
-- (one auction each); a stackable item auction still lists one slot. A batch that comes
-- back with only one listed turns this off for the session.

local rig = dofile(lfs_cwd .. "/tools/rig_bags.lua")
local ns, Posting = rig.ns, rig.Posting
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

maxStacks = {}
C_Item = {
    GetItemInfo = function(itemID)
        return "item", nil, 2, 1, 1, "Consumable", "", maxStacks[itemID] or 20
    end,
}

C_Container = {
    GetContainerItemLink = function(bag, slot)
        local entry = rig.bags[bag] and rig.bags[bag][slot]
        return entry and entry.link or nil
    end,
    GetContainerNumSlots = function(bag) return rig.bags[bag] and #rig.bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local entry = rig.bags[bag] and rig.bags[bag][slot]
        if not entry then return nil end
        return { itemID = entry.itemID, stackCount = entry.stackCount, isLocked = false, hyperlink = entry.link }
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
}

--------------------------------------------------------------------------------

local check = Suite.Same

--- The one postable line for an item, from a real GetPostable run.
local function LineFor(itemID)
    for _, line in ipairs(Posting:GetPostable({ includeAll = true })) do
        if line.itemID == itemID then return line end
    end
end

local LINEN, OIL, BAND, POTION = 2589, 20748, 7955, 929

local function Reset()
    Posting.chosenQuantity = {}
    Posting.manyRefused = {}
    rig.commodities = { [LINEN] = true }
    maxStacks = { [LINEN] = 200, [OIL] = 1, [BAND] = 1, [POTION] = 5 }
    rig.prices = { [LINEN] = { market = 40 }, [OIL] = { market = 30000 },
        [BAND] = { market = 4000 }, [POTION] = { market = 1000 } }
    rig.bags = {
        [0] = {
            { itemID = OIL, stackCount = 1 },
            { itemID = OIL, stackCount = 1 },
            { itemID = OIL, stackCount = 1 },
            { itemID = POTION, stackCount = 5 },
            { itemID = POTION, stackCount = 3 },
            { itemID = BAND, stackCount = 1, link = "|cff1eff00|Hitem:7955::::::763:::::|h[Lead Band of the Wolf]|h|r" },
            { itemID = BAND, stackCount = 1, link = "|cff1eff00|Hitem:7955::::::763:::::|h[Lead Band of the Wolf]|h|r" },
        },
    }
end

print("")
print("what can go up together")

Reset()
check("every Mana Oil in one click", LineFor(OIL).maxQuantity, 3)
check("and all of them unless told otherwise", LineFor(OIL).postQuantity, 3)
check("a stackable item auction still lists one slot", LineFor(POTION).maxQuantity, 5)
check("a commodity is untouched", LineFor(LINEN), nil)

check("the link names a suffix", ns.Util.LinkSuffix(rig.bags[0][6].link) ~= nil, true)
check("random suffix gear goes one at a time", LineFor(BAND).maxQuantity, 1)
check("the line knows the copy's bag, for its card", LineFor(BAND).bag, 0)
check("and its slot", LineFor(BAND).slot, 6)

print("")
print("when the auction house takes only one")

Reset()
Posting.pending = { itemID = OIL, quantity = 3, many = true, postedBefore = 0, idsBefore = {} }
Posting:ResolvePending(3, true)
check("all three listed: keeps listing together", Posting.manyRefused[OIL] == true, false)

Posting.pending = { itemID = OIL, quantity = 3, many = true, postedBefore = 0, idsBefore = {} }
Posting:ResolvePending(1, true)
check("one of three: back to one at a time", Posting.manyRefused[OIL] == true, true)
check("so the oils go up one per click", LineFor(OIL).maxQuantity, 1)

Reset()
Posting.pending = { itemID = OIL, quantity = 3, many = true, postedBefore = 0, idsBefore = {} }
Posting:ResolvePending(0, false)
check("none listed: back to one at a time", Posting.manyRefused[OIL] == true, true)

Reset()
Posting.pending = { itemID = OIL, quantity = 1, many = false, postedBefore = 0, idsBefore = {} }
Posting:ResolvePending(0, false)
check("a single listing failing changes nothing", Posting.manyRefused[OIL] == true, false)

print("")
print("one doubtful reading does not turn it off")

Reset()
Posting.pending = { itemID = OIL, quantity = 3, many = true, postedBefore = 0, idsBefore = {} }
Posting:ResolvePending(1, true)
rig.bags[0][6].link, rig.bags[0][7].link = nil, nil
check("another item still lists together", LineFor(BAND).maxQuantity, 2)

Reset()
-- The first listing of a visit, measured against last visit's count: two
-- sold since, so a full batch of three reads as one more than before.
Posting.pending = { itemID = OIL, quantity = 3, many = true, postedBefore = 5, idsBefore = nil }
Posting:ResolvePending(6, false)
check("first check of a visit: nothing concluded", Posting.manyRefused[OIL] == true, false)
check("so the oils still go up together", LineFor(OIL).maxQuantity, 3)

print("")
print("item info not loaded yet")

Reset()
-- An item never asked about before, so nothing is remembered for it.
local WIZARD_OIL = 20749
rig.prices[WIZARD_OIL] = { market = 30000 }
table.insert(rig.bags[0], { itemID = WIZARD_OIL, stackCount = 1 })
table.insert(rig.bags[0], { itemID = WIZARD_OIL, stackCount = 1 })
local realInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(itemID)
    if itemID == WIZARD_OIL then return nil end
    return realInfo(itemID)
end
C_Item.GetItemMaxStackSizeByID = function(itemID) return itemID == WIZARD_OIL and 1 or nil end
check("the client's stack size call still says one", LineFor(WIZARD_OIL).maxQuantity, 2)
C_Item.GetItemInfo, C_Item.GetItemMaxStackSizeByID = realInfo, nil

-- Every suite shares one Lua state; leave no item lookup behind for the next.
C_Item, maxStacks = nil, nil
