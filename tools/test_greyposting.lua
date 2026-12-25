-- Grey (poor quality) items only ever go to a vendor, so no list of things
-- to post offers one: not the Sell list, not List all, not the Post tab's
-- whole bag. A player saw greys Butler called vendor only on the Sell list.

local rig = dofile(lfs_cwd .. "/tools/rig_posting.lua")
local ns, Posting, LineFor = rig.ns, rig.Posting, rig.LineFor
local bindTypes = {}
local qualities = {}

C_Container = {
    GetContainerNumSlots = function(bag) return rig.bags[bag] and #rig.bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local entry = rig.bags[bag] and rig.bags[bag][slot]
        if not entry then return nil end
        return {
            itemID = entry.itemID,
            stackCount = entry.stackCount,
            quality = entry.quality,
        }
    end,
}

-- The client's own item data, in the order C_Item.GetItemInfo returns it.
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

--------------------------------------------------------------------------------

local check = Suite.Same

local GREY, WHITE, GREY_NO_SLOT = 4582, 2318, 4584

rig.prices = { [GREY] = { market = 300 }, [WHITE] = { market = 40 }, [GREY_NO_SLOT] = { market = 99 } }
rig.commodities = { [GREY] = true, [WHITE] = true, [GREY_NO_SLOT] = true }
-- The bag slot says nothing for this one, so the client's item info must.
qualities = { [GREY_NO_SLOT] = 0 }
rig.bags = {
    [0] = {
        { itemID = GREY, stackCount = 4, quality = 0 },
        { itemID = WHITE, stackCount = 9, quality = 1 },
        { itemID = GREY_NO_SLOT, stackCount = 2 },
    },
}

print("")
print("greys are never offered to post")

for _, opts in ipairs({
    { label = "Sell list", opts = { includeAll = true } },
    { label = "Post tab", opts = { includeAll = true, includeUnpriced = true } },
    { label = "drawer with held rows", opts = { includeAll = true, showHeld = true } },
}) do
    local lines = Posting:GetPostable(opts.opts)
    check(opts.label .. ": a white item is offered", LineFor(lines, WHITE) ~= nil, true)
    check(opts.label .. ": a grey is not", LineFor(lines, GREY), nil)
    check(opts.label .. ": nor a grey known by its info", LineFor(lines, GREY_NO_SLOT), nil)
end

do
    local lines = Posting:GetPostable({ includeAll = true })
    local nextLine = Posting:GetNextPostable({ includeAll = true }, lines)
    check("List all picks the white item", nextLine and nextLine.itemID, WHITE)
end
