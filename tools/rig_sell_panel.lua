-- The parts the Sell panel is drawn with.

local rig = {}
local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.Debug, ns.Warn = function() end, function() end
rig.printed = {}
ns.Print = function(text) rig.printed[#rig.printed + 1] = text end
ns.RegisterEvent = function() return true end

local function Stub(fields)
    local frame = fields or {}
    frame.GetParent = frame.GetParent or function() return Stub() end
    frame.IsVisible = frame.IsVisible or function() return true end
    return setmetatable(frame, { __index = function(self, key)
        local noop = function() end
        rawset(self, key, noop)
        return noop
    end })
end

-- A button that remembers its label, whether it shows and is enabled, and
-- runs its click.
local function Button(text, onClick)
    return Stub({
        text = text, shown = true, enabled = true, onClick = onClick,
        label = Stub(),
        SetText = function(self, value) self.text = value end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, on) self.shown = on and true or false end,
        IsShown = function(self) return self.shown end,
        SetEnabledState = function(self, on) self.enabled = on and true or false end,
        Click = function(self) self.onClick() end,
    })
end

local function Shower()
    return Stub({
        shown = true,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, on) self.shown = on and true or false end,
        IsShown = function(self) return self.shown end,
    })
end

CreateFrame = function() return Stub() end
C_Timer = { After = function() end, NewTicker = function() return Stub() end }

local settings = {}
ns.Config = { Get = function(_, key) return settings[key] end, Set = function(_, k, v) settings[k] = v end }

rig.ns, rig.Stub, rig.Button, rig.Shower, rig.settings = ns, Stub, Button, Shower, settings
return rig
