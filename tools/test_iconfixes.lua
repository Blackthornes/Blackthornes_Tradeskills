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
--   5. Open and shut is the bar, with the same bar across it while shut. A
--      typed +, - or x, the search glass and the better gear arrow wear
--      our own marks. Without the art, each keeps the mark it had.
--   6. So does the Snipe Settings heading.

local NAMES = { "CreateFrame", "UIParent", "CreateColor", "GameTooltip", "C_AddOns", "IsAddOnLoaded",
    "GetAddOnEnableState", "UnitName" }
local saved = {}
for _, name in ipairs(NAMES) do saved[name] = rawget(_G, name) end

local check = Suite.Check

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
-- The small triangle fills its picture's width, so a part of it is a cut
-- triangle (the sort arrow, 2026-12-29).
for _, path in ipairs({ "UI/Widgets.lua", "UI/SnipeView.lua", "UI/Tab_Profit.lua", "UI/Tab_Queue.lua",
    "UI/Theme.lua" }) do
    local whole, uses = true, false
    for line in io.lines(lfs_cwd .. "/" .. path) do
        if line:find("SortArrow", 1, true) then uses = true end
        local coords = line:match("[aA]rrow:SetTexCoord(%b())") or line:match("tex:SetTexCoord(%b())")
        if coords and coords:find("%.") then whole = false end
    end
    check(path .. " draws the small triangle whole", uses and whole)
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

-- 4b. The fold gem on the sell list and the craft pane (UI/Collapse.lua)
--     follows the Window Style, as every other window's does.
print("")
print("the side panels' fold gem")
do
    local function Panel(glass)
        local ns = Fresh(glass)
        ns.HouseKit.HasArt = function() return true end
        local panel = Window()
        panel.titan = Region(panel)
        panel.titan.glass = glass or nil
        panel.titan.closeButton = Region(panel.titan)
        panel.titan.closeButton:SetSize(26, 26)
        local folded = 0
        ns.FoldWindow.Fold = function() folded = folded + 1 return true end
        local gem = ns.Collapse.Attach(panel, { key = "foldTest", header = Region(panel),
            title = Region(panel), body = Region(panel) })
        return ns, panel, gem, function() return folded end
    end
    local function GoldFace(gem)
        for _, region in ipairs(gem.regions) do
            if Art(region, "FoldGem") and region:IsShown() and region:GetAlpha() > 0 then return true end
        end
        return false
    end

    local _, _, gold = Panel(false)
    check("in the gold look it is the gold gem", GoldFace(gold) and not rawget(gold, "glassGem"))

    local ns, panel, gem, folded = Panel(true)
    check("in the glass look it is a glass gem", rawget(gem, "glassGem") and not GoldFace(gem))
    check("as big as the other glass gems", gem:GetWidth() == ns.GlassLook.GEM)
    check("beside the close gem", gem.point and gem.point[2] == panel.titan.closeButton)
    check("its bar in the glass mark's white", Same(gem.gemGlyph.across.vc, { ns.GlassLook.Color("gemMark") }))
    local rest = gem.disc.vc and gem.disc.vc[4]
    gem:GetScript("OnEnter")(gem)
    check("it lights under the mouse", rest and gem.disc.vc[4] > rest)
    gem:GetScript("OnLeave")(gem)
    check("and goes back after", gem.disc.vc[4] == rest)
    check("its hover still says what it does", gem.tooltipText == "Collapse this window")
    gem:GetScript("OnClick")(gem)
    check("a click still folds the panel", folded() == 1)
end

-- 5. The small marks where a letter or one of the game's marks stood: open
--    and shut, plus and minus, the X, search, better gear and a picked line.
do
    for _, name in ipairs({ "MarkClose", "MarkSearch", "MarkCheck", "UpgradeBadge" }) do
        local w, h = Size(name)
        check(name .. " is drawn, 64 across", w == 64 and h == 64)
    end
    check("the small triangle has its up twin", Size("SortArrowUp") ~= nil and Size("SortArrowUp") == Size("SortArrow"))
    local ns = Fresh(false)
    local Kit = ns.HouseKit
    local gold, grey = Color(ns, "accent"), Color(ns, "muted")

    Kit.HasArt = function() return true end
    local mark = Kit.FoldMark(Window())
    check("open, only the bar shows", Art(mark.bar, "MarkFold") and mark.bar:IsShown() ~= false
        and not mark.stem:IsShown())
    mark:SetFolded(true)
    check("shut, the same bar stands across it", mark.stem:IsShown() and Art(mark.stem, "MarkFold")
        and #(mark.stem.coord or {}) == 8)
    mark:SetFolded(nil)
    check("open again, it is gone", not mark.stem:IsShown())
    check("gold, 14 across", Same(mark.bar.vc, gold) and Same(mark.stem.vc, gold) and mark:GetWidth() == 14
        and mark.bar:GetWidth() == 14)
    mark:SetColor("muted")
    check("or the color it is given", Same(mark.bar.vc, grey) and Same(mark.stem.vc, grey))

    -- A label that types a plus, a minus or an x.
    local function Label()
        local label = { said = nil }
        function label:SetText(value) self.said = value end
        function label:GetText() return self.said end
        function label:SetTextColor(r, g, b) self.color = { r, g, b } end
        function label:GetTextColor() return 0.1, 0.2, 0.3, 1 end
        return label
    end
    local function Signs(label)
        local out = {}
        for _, part in ipairs({ "bar", "stem", "cross" }) do
            local sign = label.signs and label.signs[part]
            if sign and sign:IsShown() ~= false then out[#out + 1] = part end
        end
        return table.concat(out, " ")
    end
    local label = Label()
    label:SetText("+")
    Kit.Sign(Window(), label, "+")
    check("a typed + is drawn", label.said == " " and Signs(label) == "bar stem")
    check("and the label still says + when asked", label:GetText() == "+")
    check("in the label's own color", Same(label.signs.bar.vc, { 0.1, 0.2, 0.3 }))
    check("in the label's place", label.signs.bar.point[1] == "CENTER" and label.signs.bar.point[2] == label)
    label:SetText("-")
    check("then a -", label.said == " " and Signs(label) == "bar")
    label:SetText("x")
    check("then an x", Signs(label) == "cross" and Art(label.signs.cross, "MarkClose"))
    label:SetText("Buy")
    check("any other word shows as before", label.said == "Buy" and label:GetText() == "Buy" and Signs(label) == "")
    label:SetText("+")
    label:SetTextColor(1, 0.5, 0)
    check("a new color colors the mark too", Same(label.color, { 1, 0.5, 0 })
        and Same(label.signs.bar.vc, label.color) and Same(label.signs.stem.vc, label.color))
    local word = Label()
    word:SetText("Buy")
    Kit.Sign(Window(), word, "Buy")
    check("a button with a word is left alone", word.signs == nil and word.said == "Buy")

    local glass, badge = Window():CreateTexture(), Window():CreateTexture()
    Kit.SearchArt(glass)
    check("the search box has our magnifying glass", Art(glass, "MarkSearch"))
    check("better gear has our arrow in its color", Kit.UpgradeBadge(badge, "accent") and Art(badge, "UpgradeBadge")
        and Same(badge.vc, gold))

    -- A client not restarted since the art came.
    Kit.HasArt = function() return false end
    check("without the art, no open and shut mark", Kit.FoldMark(Window()) == nil)
    local typed = Label()
    typed:SetText("+")
    Kit.Sign(Window(), typed, "+")
    check("a + stays typed", typed.signs == nil and typed.said == "+")
    Kit.SearchArt(glass)
    check("the game's magnifying glass stays", (glass:GetTexture() or ""):find("Searchbox", 1, true) ~= nil)
    check("and better gear says so", Kit.UpgradeBadge(badge, "accent") == false)
end

-- 6. The Snipe Settings heading.
do
    local ns = Fresh(false)
    ns.NewModule = function(name) local m = {} ns[name] = m return m end
    ns.Util = {}
    ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })
    assert(loadfile(lfs_cwd .. "/UI/SnipeView.lua"))("Blackthornes_TS", ns)
    local View = ns.SnipeView
    local said
    for _, has in ipairs({ true, false }) do
        ns.HouseKit.HasArt = function() return has end
        local head = View:BuildHead(Window(), Window())
        head.text.SetText = function(_, value) said = value end
        ns.Config:Set("snipeStripOpen", true)
        View:DrawHead()
        if has then
            check("open, the bar before the words", said == "Snipe Settings" and Art(head.mark.bar, "MarkFold")
                and not head.mark.stem:IsShown())
            check("the words start past the mark", head.text.point[4] >= head.mark.point[4] + 7)
        else
            check("without the art, a typed - as before", said == "- Snipe Settings" and head.text.point[4] == 8)
        end
        ns.Config:Set("snipeStripOpen", false)
        View:DrawHead()
        check(has and "shut, the bar across it" or "and a typed +",
            has and head.mark.stem:IsShown() or said == "+ Snipe Settings")
    end
end

for _, name in ipairs(NAMES) do _G[name] = saved[name] end
