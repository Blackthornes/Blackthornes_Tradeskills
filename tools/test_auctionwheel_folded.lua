-- The mouse wheel and a folded drawer (a bug pass, 2026-12-14).

local rig = dofile(lfs_cwd .. "/tools/rig_auction_wheel.lua")
local named, ns, settings = rig.named, rig.ns, rig.settings
local Wheel, drawer = rig.Wheel, rig.drawer

local shown, folded, alpha = false, false, 1
local listed, bought = 0, 0
ns.PostPanel = {
    view = "sell",
    frame = { IsVisible = function() return shown end, GetAlpha = function() return alpha end },
    list = { WheelPass = function() end },
    IsShown = function() return shown end,
    IsCollapsed = function() return folded end,
    ListNext = function() listed = listed + 1 end,
}
ns.Snipe = { BuyNext = function() bought = bought + 1 end }
ns.MyAuctions = { CancelNext = function() end }
Wheel:Watch(drawer)
local function Look() rig.clock = rig.clock + 1; Wheel:Update() end

settings.mouseWheelListing = true
shown = true; drawer.hooks.OnShow()
assert(rig.bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "open on Sell: the wheel lists")

-- Folded, the drawer is its header only: no rows show what a turn would
-- list, and a turn meant to zoom the camera listed the next stack.
folded = true
Look()
assert(next(rig.bindings) == nil, "folded, the wheel is the player's again")
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(listed == 0, "folded, a turn lists nothing")

folded = false
Look()
assert(rig.bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "opened again, the wheel lists again")

-- The same on Snipe: folded, wheel up never buys.
ns.PostPanel.view = "snipe"
settings.snipeWheel, settings.snipeTab = true, true
Look()
assert(rig.bindings.MOUSEWHEELUP, "Snipe open: the wheel buys")
folded = true
Look()
assert(next(rig.bindings) == nil, "Snipe folded: the wheel is the player's")
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(bought == 0, "folded, a turn buys nothing")

-- Faded under Blackthornes UI's auction house, the drawer still does the
-- wheel's job for that window's Sell tab, folded or not.
ns.PostPanel.view = "sell"
alpha = 0
Look()
assert(rig.bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "faded under another window, the wheel still lists")

print("test_auctionwheel_folded: all passed")
