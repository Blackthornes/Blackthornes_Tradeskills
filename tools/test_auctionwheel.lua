-- The mouse wheel at the auction house (2026-10-16).
--
-- What must hold:
--   1. Off unless ticked: nothing is bound, whatever the drawer does.
--   2. Ticked, the wheel is bound only while the drawer shows, and given
--      back when it goes.
--   3. The tab picks the job: on Sell either turn lists, on Auctions
--      either turn cancels the next undercut, other tabs leave the wheel be.
--   4. A flick (notches close together) does one thing, not several.
--   5. In a fight the bindings wait for the fight to end.
--   6. A press and its release do one thing.
--   7. Something else binding the wheel later doesn't take it for good: it
--      is taken back on the next look (drawer tick, binding change, ...).
--   8. A drawer shown inside a hidden window doesn't hold the wheel.
--   9. While the wheel is ours, drawer lists with nothing more to show let
--      the turn through; when it goes back they take it again.

local rig = dofile(lfs_cwd .. "/tools/rig_auction_wheel.lua")
local named, stolen = rig.named, rig.stolen
local handlers, ns, settings, Wheel = rig.handlers, rig.ns, rig.settings, rig.Wheel
local drawer = rig.drawer

local shown = false
local visible = true
local listed, cancelled = 0, 0
local passed, passedAlways = nil, nil
ns.PostPanel = {
    view = "sell",
    frame = { IsVisible = function() return shown and visible end },
    list = { WheelPass = function(_, on, always) passed = on; passedAlways = always end },
    IsShown = function() return shown end,
    ListNext = function() listed = listed + 1 end,
}
ns.MyAuctions = { CancelNext = function() cancelled = cancelled + 1 end }
local function Show() shown = true; drawer.hooks.OnShow() end
local function Hide() shown = false; drawer.hooks.OnHide() end
Wheel:Watch(drawer)

-- 1. Off unless ticked.
Show()
assert(next(rig.bindings) == nil, "nothing is bound while the setting is off")
Hide()

-- 2. Ticked: bound only while the drawer shows.
settings.mouseWheelListing = true
Wheel:Update()
assert(next(rig.bindings) == nil, "nothing is bound away from the auction house")
Show()
assert(rig.bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "wheel up is bound to the list button")
assert(rig.bindings.MOUSEWHEELDOWN == Wheel.CANCEL_BUTTON, "wheel down is bound to the cancel button")

-- 3. The tab showing picks the job, through the named buttons a binding
-- clicks. On Sell either turn lists; nothing cancels there.
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(listed == 1, "wheel up lists the next stack on Sell")
rig.clock = rig.clock + 1
named[Wheel.CANCEL_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(listed == 2 and cancelled == 0, "wheel down lists on Sell too, and never cancels there")
listed = 1
-- On Auctions either turn cancels the next undercut one; nothing lists.
ns.PostPanel.view = "auctions"
rig.clock = rig.clock + 1
named[Wheel.CANCEL_BUTTON].scripts.OnClick(nil, "LeftButton", true)
rig.clock = rig.clock + 1
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(cancelled == 2 and listed == 1, "on Auctions both turns cancel and nothing lists")
-- On a tab with no wheel job, the wheel is the player's.
ns.PostPanel.view = "buy"
Wheel:Update()
assert(next(rig.bindings) == nil, "the wheel isn't taken on Buy")
rig.clock = rig.clock + 1
assert(Wheel:List() == false and listed == 1, "nothing lists from Buy")
ns.PostPanel.view = "sell"
Wheel:Update()
assert(rig.bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "taken again back on Sell")

-- 6. The release of the same press does nothing more.
rig.clock = rig.clock + 1
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", false)
assert(listed == 2, "a press and its release list once")

-- 4. A flick: notches close together do one thing.
rig.clock = rig.clock + 1
for _ = 1, 5 do
    named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
    rig.clock = rig.clock + 0.05
end
assert(listed == 3, "a flick lists one stack, got " .. listed)

rig.clock = rig.clock + 1
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(listed == 4, "Sell lists again")

-- 2. The drawer goes: the wheel is given back, and a stray click does nothing.
Hide()
assert(next(rig.bindings) == nil, "the wheel is given back when the drawer goes")
rig.clock = rig.clock + 1
assert(Wheel:List() == false and listed == 4, "nothing lists away from the auction house")

-- Unticked while open: given back at once.
Show()
assert(rig.bindings.MOUSEWHEELUP, "bound again on the next visit")
settings.mouseWheelListing = false
Wheel:Update()
assert(next(rig.bindings) == nil, "unticking gives the wheel back")
settings.mouseWheelListing = true
Hide()

-- 5. In a fight the change waits for the fight to end.
rig.fighting = true
Show()
assert(next(rig.bindings) == nil, "bindings wait out a fight")
rig.fighting = false
handlers.PLAYER_REGEN_ENABLED()
assert(rig.bindings.MOUSEWHEELUP, "bound once the fight ends")
Hide()

-- 7. Another addon binds the wheel after we did: taken back on the next look.
Show()
assert(rig.bindings.MOUSEWHEELUP and Wheel:Holds(), "ours to start")
stolen.MOUSEWHEELUP = "CAMERAZOOMIN"
assert(not Wheel:Holds(), "the game would send wheel up elsewhere now")
local setAgain = 0
local realSet = SetOverrideBindingClick
SetOverrideBindingClick = function(...) setAgain = setAgain + 1; realSet(...) end
drawer.hooks.OnUpdate(drawer, 0.4)
assert(setAgain == 0, "no look before CHECK_EVERY")
-- The other addon lets go, but ours must be the newest again.
stolen.MOUSEWHEELUP = nil
rig.bindings = {}
drawer.hooks.OnUpdate(drawer, 0.7)
assert(setAgain == 2 and rig.bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "the drawer's tick takes the wheel back")
-- Held: a tick binds nothing again.
drawer.hooks.OnUpdate(drawer, 2)
assert(setAgain == 2, "a tick leaves a held wheel alone")
-- A binding change taking it is noticed at once.
rig.bindings = {}
handlers.UPDATE_BINDINGS()
assert(rig.bindings.MOUSEWHEELDOWN == Wheel.CANCEL_BUTTON, "a binding change takes it back")
-- In a fight it waits, then comes back.
rig.bindings = {}
rig.fighting = true
drawer.hooks.OnUpdate(drawer, 2)
assert(next(rig.bindings) == nil and Wheel.waiting, "a fight makes it wait")
rig.fighting = false
handlers.PLAYER_REGEN_ENABLED()
assert(rig.bindings.MOUSEWHEELUP, "taken back after the fight")
SetOverrideBindingClick = realSet

-- 9. Lists let a turn through only while the wheel is ours.
assert(passed == true, "drawer lists let the wheel through while it is ours")
assert(passedAlways == true, "a long list too, so a turn over it never scrolls")
-- A list built after the wheel was taken is told on the next look.
local late
ns.SnipeView = { list = { WheelPass = function(_, on, always) late = on and always end } }
drawer.hooks.OnUpdate(drawer, 2)
assert(late == true, "a list built later lets the wheel through too")
ns.SnipeView = nil

-- 10. Snipe: wheel up buys, every time. A notch down does nothing and never
-- eats the notch up that follows it.
local bought = 0
ns.Snipe = { BuyNext = function() bought = bought + 1 end }
settings.snipeWheel, settings.snipeTab = true, true
ns.PostPanel.view = "snipe"
Wheel:Update()
assert(rig.bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "the wheel is ours on Snipe")
rig.clock = rig.clock + 1
named[Wheel.CANCEL_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(bought == 0, "wheel down buys nothing on Snipe")
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(bought == 1, "wheel up right after a notch down still buys")
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(bought == 1, "a flick still buys once")
rig.clock = rig.clock + 1
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(bought == 2, "and the next turn buys again")
-- With Mouse Wheel unticked Snipe's own switch still holds the wheel.
settings.mouseWheelListing = false
Wheel:Update()
assert(rig.bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "Snipe keeps the wheel on its own switch")
settings.mouseWheelListing = true
ns.PostPanel.view = "sell"
ns.Snipe = nil
Wheel:Update()

-- 8. The drawer still "shown" but its window hidden: the wheel goes back.
visible = false
drawer.hooks.OnHide()
assert(next(rig.bindings) == nil, "a drawer out of sight gives the wheel back")
assert(passed == false, "lists take the wheel again once it is given back")
visible = true
drawer.hooks.OnShow()
assert(rig.bindings.MOUSEWHEELUP, "seen again, bound again")
Hide()

-- 9. The auction house opens before the drawer shows, and the drawer's own
-- OnUpdate never runs: our own frame's look still takes the wheel.
assert(next(rig.bindings) == nil, "nothing bound while the drawer is closed")
handlers.AUCTION_HOUSE_SHOW()
assert(next(rig.bindings) == nil, "drawer not up yet, nothing bound")
assert(Wheel.owner.scripts.OnUpdate, "our own look runs while the auction house is open")
shown = true -- shown without its OnShow hook reaching us
Wheel.owner.scripts.OnUpdate(nil, Wheel.CHECK_EVERY)
assert(rig.bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "our own look took the wheel")
-- 10. Opened again while it thinks it still holds the wheel: bound fresh.
local sets = 0
local plainSet = SetOverrideBindingClick
SetOverrideBindingClick = function(...) sets = sets + 1; return plainSet(...) end
handlers.AUCTION_HOUSE_SHOW()
assert(sets == 2 and rig.bindings.MOUSEWHEELUP, "a new visit binds the wheel fresh")
SetOverrideBindingClick = plainSet
shown = false
handlers.AUCTION_HOUSE_CLOSED()
assert(Wheel.owner.scripts.OnUpdate == nil, "the look stops when the auction house closes")
assert(next(rig.bindings) == nil, "and the wheel goes back")

print("test_auctionwheel: all passed")
