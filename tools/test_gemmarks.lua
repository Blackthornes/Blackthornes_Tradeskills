-- The gem marks (2026-12-21): one family on every small round gem, drawn
-- by tools/make_gem_marks.py on a grid of 24 squares across the gem. The
-- same checks as the other four addons' tools/test_gemmarks.lua, on this
-- repo's own fake client (Tradeskills has no tools/testenv.lua).
--
-- What must hold:
--   1. With the art: the fold gem's bar is MarkFold over the whole gem, in
--      the gem's dark ink, and a folded gem shows a plus, the same file
--      stood on its end. That holds for a panel's gems, a window's fold
--      gem and the side panels' gem (UI/Collapse.lua).
--   2. Goblin Gold's See-Through button: a ring over the disc, empty while
--      off and with its left half filled while on: in the house look a
--      gold gem with both in its dark ink; in glass the half is gold
--      (accent, not accentHi).
--   3. A client not restarted since the art came keeps today's marks: a
--      plain bar and the half that brightens.
--   4. In glass every grey gem's mark is the close X's white, a smoky dark
--      disc lies just under each grey gem and not under the red one, and
--      the See-Through ring keeps the house ring with the half inside it.

local NAMES = { "CreateFrame", "UIParent", "CreateColor", "GameTooltip", "C_AddOns", "IsAddOnLoaded",
    "GetAddOnEnableState", "UnitName" }
local saved = {}
for _, name in ipairs(NAMES) do saved[name] = rawget(_G, name) end

local passed, failed = 0, 0
local function check(label, ok)
    ok = ok and true or false
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %s", label, ok and "ok" or "WRONG"))
end

-- A frame or texture that keeps what is set on it. Reads of a field nobody
-- set are nil; any other method does nothing.
local function Region(parent)
    local r = { shown = true, parent = parent, scripts = {}, alpha = 1, w = 0, h = 0, regions = {} }
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:SetShown(on) self.shown = on and true or false end
    function r:IsShown() return self.shown end
    function r:SetAlpha(a) self.alpha = a end
    function r:GetAlpha() return self.alpha end
    function r:SetSize(w, h) self.w, self.h = w, h end
    function r:SetWidth(w) self.w = w end
    function r:SetHeight(h) self.h = h end
    function r:GetWidth() return self.w end
    function r:GetHeight() return self.h end
    function r:GetSize() return self.w, self.h end
    function r:GetParent() return self.parent end
    function r:SetScript(name, fn) self.scripts[name] = fn end
    function r:GetScript(name) return self.scripts[name] end
    function r:HookScript(name, fn)
        local before = self.scripts[name]
        self.scripts[name] = function(...) if before then before(...) end return fn(...) end
    end
    function r:CreateTexture(_, layer, _, sub)
        local t = Region(self)
        t.layer, t.sub = layer, sub
        self.regions[#self.regions + 1] = t
        return t
    end
    function r:CreateFontString() return Region(self) end
    function r:GetRegions() return unpack(self.regions) end
    function r:GetDrawLayer() return self.layer, self.sub end
    function r:SetDrawLayer(layer, sub) self.layer, self.sub = layer, sub end
    function r:SetTexture(path) self.texture, self.color = path, nil return true end
    function r:GetTexture() return self.texture end
    function r:GetTextureFileID() return self.texture and 1 or nil end
    function r:SetColorTexture(red, g, b, a) self.texture, self.color = nil, { red, g, b, a } end
    function r:SetVertexColor(red, g, b, a) self.vc = { red, g, b, a or 1 } end
    function r:GetVertexColor() return unpack(self.vc or { 1, 1, 1, 1 }) end
    function r:SetTexCoord(...) self.coord = { ... } end
    function r:SetAllPoints(to) self.all = to or true end
    function r:GetFrameLevel() return 1 end
    return setmetatable(r, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return function() end end
    end })
end

local function Fresh(glass)
    _G.CreateFrame = function(_, _, parent) return Region(parent) end
    _G.UIParent = Region()
    _G.GameTooltip = Region()
    _G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    _G.UnitName = function() return "Tester" end
    _G.IsAddOnLoaded, _G.GetAddOnEnableState = nil, nil
    _G.C_AddOns = {
        IsAddOnLoaded = function(name) return glass and name == "Blackthornes_UI" end,
        GetAddOnEnableState = function(name) return (glass and name == "Blackthornes_UI") and 2 or 0 end,
        IsAddOnLoadable = function(name) return glass and name == "Blackthornes_UI" end,
    }
    local settings = { windowStyle = "titanforged" }
    local ns = {}
    ns.Config = {
        Get = function(_, key) return settings[key] end,
        Set = function(_, key, value) settings[key] = value end,
    }
    for _, path in ipairs({ "/UI/Theme.lua", "/UI/BlizzardLook.lua", "/UI/Widgets.lua", "/UI/Titanforged.lua",
        "/UI/HouseKit.lua", "/UI/GlassLook.lua", "/UI/FoldWindow.lua", "/UI/Collapse.lua", "/UI/GoldGoal.lua" }) do
        assert(loadfile(lfs_cwd .. path))("Blackthornes_TS", ns)
    end
    ns.db = {}
    return ns
end

local function Art(texture, name)
    local path = texture and texture:GetTexture()
    return type(path) == "string" and path:sub(-#name - 1) == "\\" .. name
end

local function Same(a, b)
    if not (a and b) then return false end
    for i = 1, 3 do
        if math.abs(a[i] - b[i]) > 1e-6 then return false end
    end
    return true
end

local function Color(ns, key)
    local r, g, b = ns.Theme.Unpack(key)
    return { r, g, b }
end

local function Window()
    local frame = Region(UIParent)
    frame:SetSize(400, 300)
    return frame
end

--- Goblin Gold's round button with a painter that turns it on or off
--- through GoldGoalUI:PaintRound.
local function Round(ns)
    local Gold = ns.GoldGoalUI
    local round = Gold.MakeRound(Window())
    return round, function(value)
        local level, kept = Gold.SeeThroughLevel, Gold.round
        Gold.SeeThroughLevel = function() return value and 2 or 0 end
        Gold.round = round
        Gold:PaintRound()
        Gold.SeeThroughLevel, Gold.round = level, kept
    end
end

--- A side panel with its fold gem on a dressed trim (UI/Collapse.lua).
local function SidePanel(ns)
    local panel = Window()
    panel.titan = Region(panel)
    return ns.Collapse.Attach(panel, { key = "gemMarksTest", header = Region(panel), title = Region(panel),
        body = Region(panel) })
end

print("")
print("with the art, in the house look")
do
    local ns = Fresh(false)
    ns.HouseKit.HasArt = function() return true end

    local gems = ns.Widgets.CreatePanelGems(Window(), {})
    local across, down = gems.fold.across, gems.fold.down
    check("the panel fold gem's bar is the round-ended art", Art(across, "MarkFold") and across.all == gems.fold)
    check("in the gem's dark ink", across.vc and across.vc[1] < 0.2 and across.vc[3] < 0.1)
    check("folded, a plus of the same bar stood on its end", Art(down, "MarkFold") and down.coord ~= nil
        and #down.coord == 8)
    gems:SetFolded(true)
    check("the plus shows while folded", down:IsShown() == true)

    local frame = Window()
    ns.Titanforged:Dress(frame, { title = "Window", close = function() end })
    local fold = ns.FoldWindow:Add(frame, { key = "GemMarks" })
    local bar = fold and fold.glyph and fold.glyph.across
    check("a window's fold gem has the round-ended bar", Art(bar, "MarkFold") and bar.all == fold)

    local side = SidePanel(ns)
    local glyph = side and rawget(side, "gemGlyph")
    check("the side panels' gem has the round-ended bar", glyph and Art(glyph.across, "MarkFold")
        and glyph.across.all == side)
    check("and the same plus", glyph and Art(glyph.down, "MarkFold") and glyph.down.coord ~= nil)

    -- In the house look it is a gold gem like the house's other gems, its
    -- ring and half in their dark ink (2026-12-21).
    local INK = { 0.12, 0.08, 0.03 }
    local round, Paint = Round(ns)
    check("Goblin Gold's See-Through button is a gold gem", rawget(round, "seeGem") ~= nil)
    check("the See-Through button has its ring", Art(round.seeRing, "MarkRing")
        and Same(round.seeRing.vc, INK))
    Paint(true)
    check("on, the left half is filled", round.half:IsShown() == true)
    check("in the gem's dark ink", Same(round.half.vc, INK))
    Paint(false)
    check("off, the ring is empty", round.half:IsShown() == false)
    -- In the ring's own ink it reaches under the ring, so no light line
    -- shows between the two.
    check("the half fills the ring", math.abs(round.half.w - 14 * 5 / 24) < 1e-6)
end

print("")
print("not restarted since the art came")
do
    local ns = Fresh(false)
    ns.HouseKit.HasArt = function() return false end
    local gems = ns.Widgets.CreatePanelGems(Window(), {})
    check("without the art, the plain bar", gems.fold.across.color ~= nil and gems.fold.across.texture == nil)
    local side = SidePanel(ns)
    local glyph = side and rawget(side, "gemGlyph")
    check("the side panels' gem keeps its plain bar", glyph and glyph.across.color ~= nil)
    local round, Paint = Round(ns)
    Paint(false)
    check("without the art, no ring and the half dims while off", rawget(round, "seeRing") == nil
        and round.half:GetAlpha() < 1)
end

print("")
print("in glass")
do
    local ns = Fresh(true)
    local Glass = ns.GlassLook
    check("glass is on", Glass.On() == true)
    ns.HouseKit.HasArt = function() return true end
    local hasArt = Glass.HasArt
    Glass.HasArt = function() return true end
    local white = { Glass.Color("gemMark") }

    local gems = ns.Widgets.CreatePanelGems(Window(), {})
    local fold, close = gems.fold, gems.close
    check("a grey gem's bar is the close X's white", Same(fold.across.vc, white))
    local backing = rawget(fold, "glassBacking")
    check("a smoky dark disc lies under the grey gem", backing ~= nil and Art(backing, "disc"))
    local r, _, _, a = backing:GetVertexColor()
    check("dark, about half see-through", r < 0.05 and math.abs(a - 0.45) < 1e-6)
    check("under the gem's own disc", backing.layer == "ARTWORK" and backing.sub < fold.disc.sub)
    check("none under the red close gem", rawget(close, "glassBacking") == nil)

    local round, Paint = Round(ns)
    if rawget(round, "glassGem") then
        Paint(true)
        check("the glass See-Through button keeps the house ring", Art(round.seeRing, "MarkRing")
            and rawget(round, "seeMark") == nil)
        check("in the close X's white, over the gem", Same(round.seeRing.vc, white) and round.seeRing.layer == "OVERLAY")
        check("the gold half fills it to its inside edge", math.abs(round.half.w - Glass.GEM * 4.4 / 24) < 1e-6
            and round.half:IsShown() == true and round.half.layer == "OVERLAY" and round.half.sub < round.seeRing.sub)
        Paint(false)
        check("off, the glass ring is empty", round.half:IsShown() == false)
    else
        check("Goblin Gold's round button is a glass gem", false)
    end
    Glass.HasArt = hasArt
end

for _, name in ipairs(NAMES) do _G[name] = saved[name] end

print("")
print(string.format("gem marks: %d passed, %d failed", passed, failed))
if failed > 0 then error("gem marks: " .. failed .. " failed") end
