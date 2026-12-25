-- A scrolling panel is as tall as what shows in it (Widgets.CreateScrollFrame,
-- FitContent). A hidden label still counted, so the favor crate panel
-- scrolled past its last line into blank space.

local ns = {}
ns.Theme = {
    Fill = function() return { SetColorTexture = function() end, SetAlpha = function() end } end,
    Unpack = function() return 0, 0, 0, 1 end,
    FONT = "font",
    sizes = { small = 10, normal = 12, tiny = 9 },
    TextWidth = function() return 40 end,
}

local Frame
function Frame()
    local frame = { scripts = {}, text = "", strata = "MEDIUM", shown = false }
    frame.SetScript = function(self, name, fn) self.scripts[name] = fn end
    frame.GetScript = function(self, name) return self.scripts[name] end
    frame.SetText = function(self, text) self.text = text end
    frame.GetText = function(self) return self.text end
    frame.SetFrameStrata = function(self, s) self.strata = s end
    frame.GetFrameStrata = function(self) return self.strata end
    frame.SetParent = function(self, p) self.parent = p end
    frame.GetParent = function(self) return self.parent end
    frame.GetEffectiveScale = function() return 1 end
    frame.Show = function(self) self.shown = true end
    frame.Hide = function(self) self.shown = false end
    frame.IsShown = function(self) return self.shown end
    frame.GetWidth = function() return 100 end
    frame.GetHeight = function() return 20 end
    frame.GetStringWidth = function() return 40 end
    frame.CreateTexture = function() return Frame() end
    frame.CreateFontString = function() return Frame() end
    -- Only a method (a capital first letter) is a do-nothing stand-in.
    return setmetatable(frame, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return function() end end
    end })
end

CreateFrame = function() return Frame() end
UIParent = Frame()
-- Any other look call hands back a plain piece and does nothing else.
setmetatable(ns.Theme, { __index = function() return function() return Frame() end end })

assert(loadfile(lfs_cwd .. "/UI/Widgets.lua"))("Blackthornes_TS", ns)
local Widgets = ns.Widgets

local check = Suite.Same


local Piece
function Piece(bottom, shown)
    return { GetBottom = function() return bottom end, IsShown = function() return shown end }
end

print("")
print("a scrolling panel fits what shows")
local scroll = Widgets.CreateScrollFrame(Frame())
local content = scroll.content
local height
content.GetTop = function() return 500 end
content.SetHeight = function(_, h) height = h end
content.GetChildren = function() return Piece(420, true), Piece(100, false) end
local note = Piece(300, false)
content.GetRegions = function() return Piece(400, true), note end
scroll:FitContent(10)
check("a hidden label leaves no room", height, 110)
note.IsShown = function() return true end
scroll:FitContent(10)
check("shown, it does", height, 210)
