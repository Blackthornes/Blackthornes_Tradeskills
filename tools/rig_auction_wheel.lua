-- The auction house and the drawer, for the suites about the mouse wheel.

local rig = {}
Suite.Keep({ "CreateFrame", "UIParent", "GetTime", "InCombatLockdown",
    "SetOverrideBindingClick", "ClearOverrideBindings", "GetBindingAction" })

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

rig.clock = 100
GetTime = function() return rig.clock end
rig.fighting = false
InCombatLockdown = function() return rig.fighting end

rig.bindings = {}
SetOverrideBindingClick = function(_, _, key, button) rig.bindings[key] = button end
ClearOverrideBindings = function() rig.bindings = {} end
-- What the game would really do with a key: another addon can take it.
local stolen = {}
GetBindingAction = function(key)
    if stolen[key] then return stolen[key] end
    if rig.bindings[key] then return "CLICK " .. rig.bindings[key] .. ":LeftButton" end
    return ""
end

local handlers = {}
local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterEvent = function(_, event, fn) handlers[event] = fn; return true end

local settings = {}
ns.Config = { Get = function(_, k) return settings[k] end, Set = function(_, k, v) settings[k] = v end }

assert(loadfile(lfs_cwd .. "/UI/AuctionWheel.lua"))("Blackthornes_TS", ns)
local Wheel = ns.AuctionWheel

local drawer = Frame()

rig.named, rig.stolen = named, stolen
rig.handlers, rig.ns, rig.settings, rig.Wheel, rig.drawer = handlers, ns, settings, Wheel, drawer
return rig
