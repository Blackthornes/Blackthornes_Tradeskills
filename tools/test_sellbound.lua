-- One soulbound copy hides only itself on the Sell list.
--
-- The owner's report (2026-11-27): six Mageweave Reagent Bags he made were
-- in his bags, and none showed on Sell. One of them was soulbound. The list
-- read the first copy in the bags, the auction house said that copy can't be
-- sold, and the whole item dropped off. The free copies should show, count
-- without the bound one, and list from a free slot.

local rig = dofile(lfs_cwd .. "/tools/rig_posting.lua")
local ns, Posting, LineFor = rig.ns, rig.Posting, rig.LineFor
local vendorPaid = {}

C_Container = {
    GetContainerNumSlots = function(bag) return rig.bags[bag] and #rig.bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local entry = rig.bags[bag] and rig.bags[bag][slot]
        if not entry then return nil end
        return {
            itemID = entry.itemID,
            stackCount = entry.stackCount,
            isLocked = entry.isLocked and true or false,
            quality = entry.quality,
            isBound = entry.isBound and true or false,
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
            1,                              -- quality
            1, 1, "Trade Goods", "Cloth",   -- ilvl, minLevel, type, subType
            20,                             -- maxStack
            "", "",                         -- equipLoc, texture
            0,                              -- sellPrice
            0, 0,                           -- classID, subclassID
            0                               -- bindType
    end,
}

-- The auction house refuses a soulbound copy and counts every copy of the
-- item as postable, as the client does when it can't tell them apart.
C_AuctionHouse = {
    IsSellItemValid = function(location)
        local entry = rig.bags[location.bag] and rig.bags[location.bag][location.slot]
        return entry ~= nil and not entry.isBound
    end,
}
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

ns.Recipes = { GetAccountWide = function() return rig.recipes end }

ns.Vendor = { GetPaid = function(_, id) return vendorPaid[id] end }

--------------------------------------------------------------------------------

local check = Suite.Same

local BAG, CLOTH = 254035, 4338

rig.prices = { [BAG] = { market = 25999 }, [CLOTH] = { market = 40 } }
rig.commodities = { [BAG] = false, [CLOTH] = true }
rig.bags = {
    [0] = {
        { itemID = BAG, stackCount = 1, quality = 1, isBound = true },
        { itemID = CLOTH, stackCount = 20, quality = 1 },
    },
    [1] = {
        { itemID = BAG, stackCount = 1, quality = 1 },
        { itemID = BAG, stackCount = 1, quality = 1 },
        { itemID = BAG, stackCount = 1, quality = 1 },
    },
}

print("")
print("a soulbound copy hides only itself")

do
    local lines = Posting:GetPostable({ includeAll = true, showHeld = true, showNoted = true })
    local line = LineFor(lines, BAG)
    check("the free bags show on Sell", line ~= nil, true)
    check("the bound one is not counted", line and line.count, 3)
    check("it lists from a free copy, not the bound one", line and line.bag, 1)
    check("the cloth still shows", LineFor(lines, CLOTH) ~= nil, true)
end

do
    rig.bags[1] = {}
    local lines = Posting:GetPostable({ includeAll = true, showHeld = true, showNoted = true })
    check("only the bound one left: it stays off", LineFor(lines, BAG), nil)
end

print("")

-- The suites share one Lua state: leave no auction house for the next one.
C_AuctionHouse = nil
