-- The fake game two suites share (test_uifit.lua, test_onesettings.lua):
-- frames that remember where they were put, words that measure as wide as
-- they are long, and a clock (`game.clock`). Its globals are put back when
-- the suite ends.

Suite.Keep({ "CreateFrame", "UIParent", "CreateColor", "GameTooltip", "Minimap", "GetTime",
    "time", "C_Timer", "UISpecialFrames", "tinsert" })

local function noop() end

--- The words a label draws, without colour codes.
local function Plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

--- Characters, not bytes: the dot between professions is two bytes.
local function Length(text)
    return #(Plain(text):gsub("[\128-\191]", ""))
end

-- Frames, textures and font strings in one. Words are half their font size
-- wide per character. GetStringWidth stops at a fixed-width label's width,
-- as a retail client's can; GetUnboundedStringWidth measures all of it.
local function Region(parent, frameType)
    local level = type(parent) == "table" and rawget(parent, "frameLevel") or 0
    local region = { frameType = frameType, parent = parent, shown = true, alpha = 1,
        width = 0, height = 0, points = {}, scripts = {}, events = {}, children = {},
        textures = {}, strings = {}, fontSize = 12, wrap = false, frameLevel = level + 1 }

    region.Show = function(self)
        local was = self.shown
        self.shown = true
        if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    region.Hide = function(self)
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
        -- As the game does: a box hidden, or inside something hidden, lets
        -- go of the keyboard, and that runs its OnEditFocusLost.
        if was then
            local function Drop(frame)
                if rawget(frame, "focus") then frame:ClearFocus() end
                for _, child in ipairs(rawget(frame, "children") or {}) do Drop(child) end
            end
            Drop(self)
        end
    end
    region.SetShown = function(self, on) if on then self:Show() else self:Hide() end end
    region.IsShown = function(self) return self.shown end
    region.IsVisible = function(self) return self.shown end
    region.SetAlpha = function(self, a) self.alpha = a end
    region.GetAlpha = function(self) return self.alpha end
    region.SetWidth = function(self, w) self.width = w end
    region.SetHeight = function(self, h) self.height = h end
    region.GetWidth = function(self) return self.width end
    region.GetHeight = function(self) return self.height end
    region.SetSize = function(self, w, h) self.width, self.height = w, h end
    region.SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a or 1 } end
    region.SetGradient = function(self, orientation, from, to) self.gradient = { orientation, from, to } end
    region.SetTexture = function(self, path) self.texture = path end
    region.SetTextColor = function(self, r, g, b, a) self.textColor = { r, g, b, a } end
    region.SetFont = function(self, _, size) self.fontSize = size end
    region.SetText = function(self, text) self.text = text end
    region.GetText = function(self) return self.text end
    region.SetWordWrap = function(self, on) self.wrap = on and true or false end
    region.GetUnboundedStringWidth = function(self) return Length(self.text) * self.fontSize / 2 end
    region.GetStringWidth = function(self)
        local width = self:GetUnboundedStringWidth()
        if self.width > 0 and width > self.width then return self.width end
        return width
    end
    region.GetStringHeight = function(self)
        local width = self:GetUnboundedStringWidth()
        if width == 0 then return 0 end
        local lines = (self.wrap and self.width > 0) and math.ceil(width / self.width) or 1
        return lines * (self.fontSize + 2)
    end
    region.SetScript = function(self, name, fn) self.scripts[name] = fn end
    region.GetScript = function(self, name) return self.scripts[name] end
    region.HookScript = function(self, name, fn)
        local old = self.scripts[name]
        self.scripts[name] = function(...)
            if old then old(...) end
            fn(...)
        end
    end

    -- As the game does: the short forms fill in the parent and the same
    -- point, and setting a point the region already has moves that one.
    region.SetPoint = function(self, point, a, b, c, d)
        local relativeTo, relativePoint, x, y
        if a == nil or type(a) == "number" then
            relativeTo, relativePoint, x, y = self.parent, point, a or 0, b or 0
        elseif type(b) == "string" then
            relativeTo, relativePoint, x, y = a, b, c or 0, d or 0
        else
            relativeTo, relativePoint, x, y = a, point, b or 0, c or 0
        end

        local anchor = { point, relativeTo, relativePoint, x, y }
        for index, existing in ipairs(self.points) do
            if existing[1] == point then
                self.points[index] = anchor
                return
            end
        end
        self.points[#self.points + 1] = anchor
    end
    region.ClearAllPoints = function(self) self.points = {} end
    region.GetNumPoints = function(self) return #self.points end
    region.GetPoint = function(self, index)
        local p = self.points[index or 1]
        if not p then return nil end
        return p[1], p[2], p[3], p[4], p[5]
    end

    region.IsMouseOver = function(self) return self.mouseOver == true end
    region.RegisterEvent = function(self, event) self.events[event] = true end
    region.UnregisterEvent = function(self, event) self.events[event] = nil end
    region.CreateTexture = function(self)
        local texture = Region(self, "Texture")
        self.textures[#self.textures + 1] = texture
        return texture
    end
    region.CreateFontString = function(self)
        local label = Region(self, "FontString")
        self.strings[#self.strings + 1] = label
        return label
    end
    region.GetParent = function(self) return self.parent end
    region.GetFrameLevel = function(self) return self.frameLevel end
    region.SetFrameLevel = function(self, value) self.frameLevel = value end
    region.GetEffectiveScale = function() return 1 end
    region.GetTop = function(self) return rawget(self, "top") end
    region.GetBottom = function(self) return rawget(self, "bottom") end
    region.GetChildren = function(self) return unpack(self.children) end

    -- Sliders: a value kept inside its range, and a change reported.
    region.GetMinMaxValues = function(self) return self.min or 0, self.max or 0 end
    region.SetMinMaxValues = function(self, lo, hi)
        self.min, self.max = lo, hi
        if self.value then self:SetValue(self.value) end
    end
    region.GetValue = function(self) return self.value or 0 end
    region.SetValue = function(self, v)
        if type(self.min) == "number" and v < self.min then v = self.min end
        if type(self.max) == "number" and v > self.max then v = self.max end
        local changed = v ~= self.value
        self.value = v
        if changed and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end
    end
    region.SetThumbTexture = function(self, thumb) self.thumb = thumb end

    -- Scroll frames.
    region.GetVerticalScroll = function(self) return self.verticalScroll or 0 end
    region.SetVerticalScroll = function(self, value) self.verticalScroll = value end
    region.GetVerticalScrollRange = function(self) return self.scrollRange or 0 end

    -- Edit boxes keep the keyboard the game's way: only SetFocus and
    -- ClearFocus change it, and losing it runs OnEditFocusLost.
    region.SetFocus = function(self) self.focus = true end
    region.HasFocus = function(self) return self.focus == true end
    region.ClearFocus = function(self)
        if not self.focus then return end
        self.focus = false
        if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
    end

    -- Any other method does nothing. Fields read as nil, as on a real frame.
    return setmetatable(region, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return noop end
    end })
end

CreateFrame = function(frameType, _, parent)
    local frame = Region(parent, frameType)
    if type(parent) == "table" and rawget(parent, "children") then
        parent.children[#parent.children + 1] = frame
    end
    return frame
end
UIParent = Region()
UIParent.top = 768
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end

GameTooltip = Region()
GameTooltip.shown = false
GameTooltip.lines = {}
GameTooltip.SetOwner = function(self, owner) self.owner, self.lines = owner, {} end
GameTooltip.IsOwned = function(self, frame) return self.owner == frame end
GameTooltip.SetText = function(self, text) self.text, self.lines = text, { text } end
GameTooltip.AddLine = function(self, text) self.lines[#self.lines + 1] = text end
GameTooltip.AddDoubleLine = function(self, left, right) self.lines[#self.lines + 1] = left .. " " .. right end
GameTooltip.NumLines = function(self) return #self.lines end
GameTooltip.Show = function(self) self.shown = true end
GameTooltip.Hide = function(self) self.shown, self.owner = false, nil end

Minimap = Region()
Minimap.width = 140

local game = { noop = noop, Plain = Plain, Region = Region, NOW = 1000000, clock = 5000 }
time = function() return game.NOW end
GetTime = function() return game.clock end
C_Timer = { After = noop, NewTicker = function() return { Cancel = noop } end }
UISpecialFrames = {}
tinsert = table.insert

return game
