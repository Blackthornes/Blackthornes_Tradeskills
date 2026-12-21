-- The next marks in the family (2026-12-21), look only: the drop-down's
-- arrow, the swap gem's panes and Goblin Gold's gold See-Through gem. The
-- same checks as the other addons' tools/test_iconfixes.lua, on this repo's
-- own fake client. Open and shut (UI/Collapse.lua and the Characters tab)
-- is in tools/test_uifit.lua.
--
-- What must hold:
--   1. Every new picture is on disk at its size, and every old one is
--      still there under its old name.
--   2. A drop-down's arrow is ChevronDown, 12 across, its middle where the
--      four bars' middle was. Without the art, the four bars as before.
--   3. The swap gem's panes are one picture, the gem's own size, in its
--      middle and in its dark ink, and stay inside the smaller glass gem.
--      Without the art, the thin lines.
--   4. The See-Through gem lights under the mouse as the other gold gems
--      do, keeps its size, and is not made in the glass look.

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
    function r:SetPoint(...) self.point = { ... } end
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


-- 1. The pictures on disk: width and height from the TGA header.
local function Size(name)
    local file = io.open(lfs_cwd .. "/Media/Frame/" .. name .. ".tga", "rb")
    if not file then return nil end
    local head = file:read(18)
    file:close()
    if not head or #head < 18 then return nil end
    return head:byte(13) + head:byte(14) * 256, head:byte(15) + head:byte(16) * 256
end
-- How far a mark reaches from its middle, in the 24 squares it is drawn on:
-- its farthest pixel that is more than half painted.
local function Reach(name)
    local file = io.open(lfs_cwd .. "/Media/Frame/" .. name .. ".tga", "rb")
    if not file then return nil end
    local data = file:read("*a")
    file:close()
    local w, h = data:byte(13) + data:byte(14) * 256, data:byte(15) + data:byte(16) * 256
    local far = 0
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            if data:byte(18 + (y * w + x) * 4 + 4) > 127 then
                local u, v = (x + 0.5) * 24 / w - 12, (y + 0.5) * 24 / h - 12
                far = math.max(far, math.sqrt(u * u + v * v))
            end
        end
    end
    return far
end
print("")
print("the pictures")
for _, name in ipairs({ "ChevronDown", "ChevronRight", "MarkSwapJoin", "MarkSwapSplit",
    "MarkLockShutSmall", "MarkLockOpenSmall", "UpgradeArrow" }) do
    local w, h = Size(name)
    check(name .. " is drawn, 64 across", w == 64 and h == 64)
end
for _, name in ipairs({ "MarkFold", "MarkRing", "MarkLockShut", "MarkLockOpen", "FoldGem", "Glow",
    "SortArrow" }) do
    check(name .. " is still there", Size(name) ~= nil)
end
-- The swap mark is drawn 22 across, and the glass gem under it is only 16.3
-- across: its face ends 8.9 squares from the middle.
for _, name in ipairs({ "MarkSwapJoin", "MarkSwapSplit" }) do
    local reach = Reach(name)
    check(name .. " stays inside the glass gem", reach and reach > 7 and reach <= 8.6)
end

-- 2. The drop-down's arrow.
print("")
print("the drop-down")
local function DropdownArrow(ns)
    local dropdown = ns.Widgets.CreateDropdown(Window(), { { value = 1, text = "One" } }, function() end, {})
    local bars, chevron = {}, nil
    for _, t in ipairs({ dropdown:GetRegions() }) do
        if Art(t, "ChevronDown") then
            chevron = t
        elseif t.h == 1 and t.w and t.w <= 7 and t.w % 2 == 1 and rawget(t, "color") then
            bars[#bars + 1] = t
        end
    end
    return dropdown, chevron, bars
end
do
    local ns = Fresh(false)
    ns.HouseKit.HasArt = function() return true end
    local dropdown, chevron, bars = DropdownArrow(ns)
    check("the arrow is the chevron", chevron ~= nil and #bars == 0)
    check("12 across", chevron and chevron.w == 12 and chevron.h == 12)
    check("its middle where the bars' was", chevron and chevron.point and chevron.point[1] == "CENTER"
        and chevron.point[2] == dropdown and chevron.point[3] == "RIGHT" and chevron.point[4] == -9.5
        and chevron.point[5] == 0)
    check("grey at rest", chevron and Same(chevron.vc, Color(ns, "muted")))
    dropdown:GetScript("OnEnter")(dropdown)
    check("tinted, never painted over, under the mouse", chevron and Art(chevron, "ChevronDown"))

    ns = Fresh(false)
    ns.HouseKit.HasArt = function(name) return name ~= "ChevronDown" end
    local _, none, old = DropdownArrow(ns)
    check("without the art, the four bars as before", none == nil and #old == 4)
end

print("")
print("the swap gem")
-- The swap gem, loaded on its own as its test does.
local function SwapGlyph(hasArt, join)
    local function Object()
        local o = { scripts = {} }
        function o:SetSize(w, h) self.w, self.h = w, h end
        function o:GetWidth() return self.w or 0 end
        function o:SetPoint(...) self.point = { ... } end
        function o:SetTexture(path) self.tex = path end
        function o:SetColorTexture(...) self.color = { ... } end
        function o:SetVertexColor(...) self.vc = { ... } end
        function o:CreateTexture(_, layer, _, sub)
            local t = Object()
            t.layer, t.sub = layer, sub
            return t
        end
        function o:SetScript(name, fn) self.scripts[name] = fn end
        return setmetatable(o, { __index = function() return function() end end })
    end
    local keep = { CreateFrame = _G.CreateFrame, UIParent = _G.UIParent, BlackthornesWindow = _G.BlackthornesWindow }
    _G.CreateFrame = function() return Object() end
    _G.UIParent = Object()
    _G.BlackthornesWindow = nil
    local ns = {
        Theme = { Unpack = function() return 0, 0, 0, 1 end, Fill = function() end, Border = function() end,
            CreateLabel = function() return Object() end },
        HouseKit = { HasArt = function() return hasArt end },
    }
    local chunk = assert(loadfile(lfs_cwd .. "/UI/SharedWindow.lua"))
    chunk("Blackthornes_Test", ns)
    local frame = Object()
    local trim = Object()
    trim.closeButton = Object()
    trim.closeButton:SetSize(26, 26)
    frame.titan = trim
    ns.SharedWindow.Join(ns.SharedWindow, { key = "alpha", order = 1, name = "alpha",
        db = function() return {} end, open = function() end })
    if not join then ns.SharedWindow.Hosts = function() return true end end
    local button = ns.SharedWindow.AddSwap(frame, join and "alpha" or nil)
    for key, value in pairs(keep) do _G[key] = value end
    return button, ns.SharedWindow
end
do
    local button, SW = SwapGlyph(true, true)
    local mark = button and button.glyph and button.glyph[1]
    check("the join gem's panes are one picture", button and #button.glyph == 1
        and type(mark.tex) == "string" and mark.tex:sub(-13) == "\\MarkSwapJoin")
    check("the gem's own size, in its middle", mark and mark.w == SW.SWAP_GEM and mark.h == SW.SWAP_GEM
        and mark.point[1] == "CENTER" and mark.point[2] == button and mark.point[4] == 0 and mark.point[5] == 0)
    check("in the gem's dark ink, laid over it", mark and mark.vc and mark.vc[1] < 0.2 and mark.vc[3] < 0.1
        and mark.layer == "OVERLAY")
    check("the gem keeps its size", button and button.w == SW.SWAP_GEM)
    local split = SwapGlyph(true, false)
    check("the one window's gem has the two windows", split and #split.glyph == 1
        and split.glyph[1].tex:sub(-14) == "\\MarkSwapSplit")
    local old = SwapGlyph(false, true)
    check("without the art, the thin lines as before", old and #old.glyph == 5 and old.glyph[1].color ~= nil)
    check("the file is version 21 or newer", SW.FILE_VERSION >= 21)
end


-- 4. Goblin Gold's See-Through gem.
print("")
print("the See-Through gem")
do
    local ns = Fresh(false)
    ns.HouseKit.HasArt = function() return true end
    local round = ns.GoldGoalUI.MakeRound(Window())
    local gem = rawget(round, "seeGem")
    check("a gold gem with its glow and its light", gem and Art(gem.face, "FoldGem") and Art(gem.lit, "FoldGem")
        and Art(gem.glow, "Glow") and gem.face.all == round)
    check("the dark disc under it is out of sight", round.back:GetAlpha() == 0 and round.face:GetAlpha() == 0)
    check("its light is off at rest", gem and gem.lit:GetAlpha() == 0)
    round:GetScript("OnEnter")(round)
    check("under the mouse it lights", gem and gem.lit:GetAlpha() > 0.4)
    round:GetScript("OnLeave")(round)
    check("and goes back after", gem and gem.lit:GetAlpha() == 0)
    check("the button keeps its size", round:GetWidth() == 14)

    ns = Fresh(true)
    ns.HouseKit.HasArt = function() return true end
    local glassy = ns.GoldGoalUI.MakeRound(Window())
    check("in glass no gold gem is made", rawget(glassy, "seeGem") == nil)
end

for _, name in ipairs(NAMES) do _G[name] = saved[name] end

print("")
print(string.format("icon fixes: %d passed, %d failed", passed, failed))
if failed > 0 then error("icon fixes: " .. failed .. " failed") end
