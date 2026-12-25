-- "Keep on Hand:" on the game's profession window (2026-12-05): shown for
-- a recipe that makes an item, on the Track Recipe line, filled from the
-- saved number; typing saves; an enchant or a closed window hides it.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
local events = {}
ns.RegisterEvent = function(_, event, fn) events[event] = fn end

local saved = {}
for _, key in ipairs({ "CreateFrame", "C_Timer", "ProfessionsFrame", "TradeSkillFrame", "hooksecurefunc" }) do
    saved[key] = _G[key]
end

local function Frame(parent)
    local frame = { parent = parent, shown = true, points = {}, width = 0, scripts = {} }
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    function frame:IsVisible() return self.shown and (not self.parent or self.parent.IsVisible == nil or self.parent:IsVisible()) end
    function frame:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function frame:ClearAllPoints() self.points = {} end
    function frame:SetWidth(w) self.width = w end
    function frame:SetHeight() end
    function frame:GetParent() return self.parent end
    function frame:GetLeft() return self.left end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    return frame
end

CreateFrame = function(_, _, parent) return Frame(parent) end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function settle()
    local run = timers
    timers = {}
    for _, fn in ipairs(run) do fn() end
end
hooksecurefunc = function() end
ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

ns.Theme = { CreateLabel = function(parent)
    local label = Frame(parent)
    function label:SetText(text) self.text = text end
    return label
end }
ns.Widgets = { CreateNumberBox = function(parent, opts)
    local box = Frame(parent)
    box.editBox = { focus = false, HasFocus = function(self) return self.focus end }
    -- As the real box: losing the cursor saves what was typed.
    function box.editBox:ClearFocus()
        if not self.focus then return end
        self.focus = false
        box:SetValue(self.typed)
    end
    function box:SetValue(value, silent)
        self.value = value
        if not silent then opts.onChange(value) end
    end
    return box
end }

local form = Frame(nil)
form.left = 100
form.Init = function() end
local track = Frame(form)
track.left = 400
form.TrackRecipeCheckbox = track
ProfessionsFrame = { CraftingPage = { SchematicForm = form } }
TradeSkillFrame = nil

local pick = 100
ns.EnchantWindow = { GamePick = function() return pick end }
local recipes = { [100] = { outputItemID = 1000 }, [200] = { outputItemID = 2000 }, [300] = {} }
ns.Recipes = { GetAny = function(_, id) return recipes[id] end }
local keeps = { [1000] = 3 }
ns.KeepOnHand = { MOST = 999,
    Get = function(_, id) return keeps[id] end,
    Set = function(_, id, value) keeps[id] = value end }

assert(loadfile(lfs_cwd .. "/UI/EnchantWindow.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/KeepOnHandBox.lua"))("Blackthornes_TS", ns)
local Box = ns.KeepOnHandBox
Box:OnEnable()

local check = Suite.Check

events.TRADE_SKILL_SHOW()
settle()
check("shown on the recipe pane", Box.frame and Box.frame.shown and Box.frame.parent == form)
check("labelled Keep on Hand:", Box.label.text == "Keep on Hand:")
check("on the Track Recipe line, at the pane's left", Box.frame.points[1][2] == track
    and Box.frame.points[1][4] == 100 + 20 - 400)
check("filled with the saved number", Box.box.value == 3)

pick = 200
Box:Refresh()
check("another recipe: its own number (none)", Box.box.value == nil and Box.frame.shown)
Box.box:SetValue(4)
check("typing saves for the picked item", keeps[2000] == 4)
Box:Refresh()
check("the number stays after a look", Box.box.value == 4)

-- Typing a number, then clicking another recipe with the cursor still in
-- the box: the number is the first item's, and the box shows the second's.
Box.box.editBox.focus, Box.box.editBox.typed = true, 7
Box:Refresh()
check("a look while typing leaves the box alone", Box.box.editBox.focus and Box.box.value == 4)
pick = 100
Box:Refresh()
check("typed, then another recipe: saved for the first", keeps[2000] == 7)
check("and the second keeps its own number", keeps[1000] == 3 and Box.box.value == 3)

pick = 300
Box:Refresh()
check("a recipe that makes nothing hides it", not Box.frame.shown)

pick = 100
Box:Refresh()
events.TRADE_SKILL_CLOSE()
check("closing the window hides it", not Box.frame.shown)

-- The Settings switch: off hides the box.
local on = true
ns.KeepOnHand.Enabled = function() return on end
pick = 100
events.TRADE_SKILL_SHOW()
settle()
check("on: shown", Box.frame.shown)
on = false
Box:Refresh()
check("switched off: hidden", not Box.frame.shown)

CreateFrame, C_Timer, ProfessionsFrame, TradeSkillFrame, hooksecurefunc =
    saved.CreateFrame, saved.C_Timer, saved.ProfessionsFrame, saved.TradeSkillFrame, saved.hooksecurefunc
