-- The mouse wheel and a folded drawer (a bug pass, 2026-12-14).


local GLOBALS = { "CreateFrame", "UIParent", "GetTime", "InCombatLockdown",
    "SetOverrideBindingClick", "ClearOverrideBindings", "GetBindingAction" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

local named = {}
local function Frame(name)
    local frame = { scripts = {}, hooks = {} }
    function frame:SetScript(which, fn) self.scripts[which] = fn end
    function frame:HookScript(which, fn) self.hooks[which] = fn end
    for _, method in ipairs({ "SetSize", "SetAlpha", "EnableMouse", "RegisterForClicks" }) do
        frame[method] = noop
    end
    if name then named[name] = frame end
    return frame
end
CreateFrame = function(_, name) return Frame(name) end
UIParent = {}

local clock = 100
GetTime = function() return clock end
local fighting = false
InCombatLockdown = function() return fighting end

local bindings = {}
SetOverrideBindingClick = function(_, _, key, button) bindings[key] = button end
ClearOverrideBindings = function() bindings = {} end
-- What the game would really do with a key: another addon can take it.
local stolen = {}
GetBindingAction = function(key)
    if stolen[key] then return stolen[key] end
    if bindings[key] then return "CLICK " .. bindings[key] .. ":LeftButton" end
    return ""
end

local handlers = {}
local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterEvent = function(_, event, fn) handlers[event] = fn; return true end
local settings = {}
ns.Config = { Get = function(_, k) return settings[k] end, Set = function(_, k, v) settings[k] = v end }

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

assert(loadfile(lfs_cwd .. "/UI/AuctionWheel.lua"))("Blackthornes_TS", ns)
local Wheel = ns.AuctionWheel

local drawer = Frame()
Wheel:Watch(drawer)
local function Look() clock = clock + 1; Wheel:Update() end

settings.mouseWheelListing = true
shown = true; drawer.hooks.OnShow()
assert(bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "open on Sell: the wheel lists")

-- Folded, the drawer is its header only: no rows show what a turn would
-- list, and a turn meant to zoom the camera listed the next stack.
folded = true
Look()
assert(next(bindings) == nil, "folded, the wheel is the player's again")
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(listed == 0, "folded, a turn lists nothing")

folded = false
Look()
assert(bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "opened again, the wheel lists again")

-- The same on Snipe: folded, wheel up never buys.
ns.PostPanel.view = "snipe"
settings.snipeWheel, settings.snipeTab = true, true
Look()
assert(bindings.MOUSEWHEELUP, "Snipe open: the wheel buys")
folded = true
Look()
assert(next(bindings) == nil, "Snipe folded: the wheel is the player's")
named[Wheel.LIST_BUTTON].scripts.OnClick(nil, "LeftButton", true)
assert(bought == 0, "folded, a turn buys nothing")

-- Faded under Blackthornes UI's auction house, the drawer still does the
-- wheel's job for that window's Sell tab, folded or not.
ns.PostPanel.view = "sell"
alpha = 0
Look()
assert(bindings.MOUSEWHEELUP == Wheel.LIST_BUTTON, "faded under another window, the wheel still lists")

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print("test_auctionwheel_folded: all passed")
