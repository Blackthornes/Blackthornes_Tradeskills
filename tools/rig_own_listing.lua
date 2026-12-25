-- Two crafts and their prices, for the suites about what a sale lists at.

local rig = {}
local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end

-- Core/Util.lua builds a worker frame at load time; it only has to exist.
CreateFrame = function()
    local frame = {}
    for _, name in ipairs({ "SetScript", "Show", "Hide", "SetPoint", "SetSize" }) do
        frame[name] = function() end
    end
    return frame
end
time = time or os.time

--------------------------------------------------------------------------------
-- The world this test describes
--------------------------------------------------------------------------------

local POTION = 3928         -- a commodity: sells by the unit, takes copper
local BELT   = 7357         -- an item auction: whole silver only

-- What a merchant CHARGES for a reagent. Nothing is sold by one here, so the
-- reagent prices below are the auction house's alone.
ns.Vendor = { GetUnitPrice = function() return nil end }

-- Commodity status: true, false, or nil for never held and never searched.
rig.commodityStatus = {}

ns.Posting = { GetCachedUnitDeposit = function() return nil end }

local priceTable = {}

rig.ns, rig.POTION, rig.BELT, rig.priceTable = ns, POTION, BELT, priceTable
return rig
