-- The parts a page is drawn with, each one remembering what it was told.

local rig = {}
local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.Debug, ns.Warn = function() end, function() end
ns.RegisterEvent = function() return true end

--------------------------------------------------------------------------------
-- A widget layer that only remembers what was written to it
--------------------------------------------------------------------------------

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

local function Shown(fields)
    fields = fields or {}
    fields.shown = true
    fields.SetShown = function(self, value) self.shown = value and true or false end
    fields.Show = function(self) self.shown = true end
    fields.Hide = function(self) self.shown = false end
    return Stub(fields)
end

local labels = {}
local function Label()
    local label
    label = Shown({
        text = "",
        SetText = function(self, value) self.text = tostring(value) end,
        GetText = function(self) return self.text end,
        SetTextColor = function(self, a) self.color = a end,
    })
    labels[#labels + 1] = label
    return label
end

--- Some label now showing text that matches, or nil.
local function Showing(pattern)
    for _, label in ipairs(labels) do
        if label.shown and label.text:find(pattern) then return label.text end
    end
end

CreateFrame = function() return Stub() end
C_Timer = { After = function() end }
GameTooltip = Stub()

rig.checkboxes, rig.dropdown, rig.buttons, rig.pages = {}, nil, {}, nil

local lists = {}
ns.Config = { Get = function() return 0 end }
ns.Scanner = { isAuctionHouseOpen = false }

rig.ns, rig.printed, rig.Stub, rig.Shown, rig.Label = ns, printed, Stub, Shown, Label
rig.Showing, rig.lists = Showing, lists
return rig
