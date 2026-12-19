-- The glass look (UI/GlassLook.lua), outside WoW. The same checks as the
-- other four addons' tools/test_glasslook.lua, on this repo's own fake client.
--
-- What must hold:
--   1. Without Blackthornes UI nothing changes: the palette is the house's,
--      colors keep the alpha a caller asks for, windows wear the house frame
--      and buttons the house plate.
--   2. With Blackthornes UI loaded, or on and loadable (it loads after this
--      addon), the palette turns to glass, colors carry their own alpha,
--      windows wear the glass frame with a close gem that closes, and
--      buttons paint as glass.
--   3. Blackthornes UI turned off, not loadable or missing: no glass.
--   4. The player's pick of the Blizzard window style wins over glass.
--   5. The choice is read once.
--   6. See-Through fades the whole glass body and button faces, not only
--      the rim. The game ignores SetAlpha on a shaded texture (one with
--      SetGradient), so a fade must paint each piece again.
--   7. Buttons are Bronze Plate in glass, never solid gold: square, in a
--      thin gold edge, with a bevel lit from above; switches a groove with
--      a diamond knob (the new look, 2026-12-15).
--   8. Windows and panels on their own keep below Blackthornes UI's bar.
--      The insets a window reads back are the house's own, so reading
--      them and setting them back never takes the bar twice. A bar the
--      player unlocked and left lower down holds nothing under it, and
--      windows follow the bar each time it is set in a new place. In a
--      fight a protected window is left as it is until the fight ends.
--   9. A hanging tab strip's picked tab is as solid as the tabs at rest,
--      with a gold tint (it was see-through over the world).
--  10. Glass.GemRoom says how far in a button beside the gems starts,
--      clear of all three.
--  11. Glass words carry a soft shadow. Lists sink a step and filter rows
--      and headings rise one, fading with See-Through; none of it is made
--      with the glass look off. A tab strip's line is out while a band
--      shows right under it, and back when the band hides (FILE_VERSION 18).

local ns

local saved = {}
for _, name in ipairs({ "CreateFrame", "UIParent", "CreateColor", "GameTooltip", "C_AddOns",
    "IsAddOnLoaded", "GetAddOnEnableState", "UnitName", "BlackthornesUIBar", "BlackthornesOneWindow" }) do saved[name] = rawget(_G, name) end

-- Art the pretend client lacks.
local missing = {}


-- Whether this client can desaturate a texture (SetDesaturated's answer).
local desaturates = false

local function Region(parent)
    local region = { shown = true, parent = parent, scripts = {}, points = {}, alpha = 1,
        width = 0, height = 0, events = {}, children = {} }

    region.Show = function(self)
        local was = self.shown
        self.shown = true
        if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    region.Hide = function(self)
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    region.SetShown = function(self, on) if on then self:Show() else self:Hide() end end
    region.IsShown = function(self) return self.shown end
    region.IsVisible = function(self) return self.shown end
    region.SetAlpha = function(self, a) self.alpha = a end
    region.GetAlpha = function(self) return self.alpha end
    region.SetWidth = function(self, w)
        self.width = w
        if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, w, self.height) end
    end
    region.SetHeight = function(self, h) self.height = h end
    region.GetWidth = function(self) return self.width end
    region.GetHeight = function(self) return self.height end
    region.SetSize = function(self, w, h)
        self.width, self.height = w, h
        if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, w, h) end
    end
    region.SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a or 1 } end
    region.SetGradient = function(self, orientation, from, to)
        self.gradient = { orientation, from, to }
    end
    region.SetTextColor = function(self, r, g, b, a) self.textColor = { r, g, b, a } end
    region.GetTextColor = function(self) return unpack(self.textColor or { 1, 1, 1, 1 }) end
    region.SetText = function(self, text) self.text = text end
    region.GetText = function(self) return self.text end
    region.GetStringWidth = function(self) return #(self.text or "") * 6 end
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
    region.regions = {}
    region.CreateTexture = function(self, _, layer)
        local texture = Region(self)
        texture.layer = layer
        self.regions[#self.regions + 1] = texture
        return texture
    end
    region.GetRegions = function(self) return unpack(self.regions) end
    region.GetTextureFileID = function(self)
        if self.texture == nil or missing[self.texture] then return nil end
        return 1
    end
    region.SetVertexColor = function(self, r, g, b, a) self.vertex = { r, g, b, a } end
    region.SetDesaturated = function(self, on) self.desaturated = on return desaturates end
    region.CreateFontString = function(self) return Region(self) end
    region.GetParent = function(self) return self.parent end
    region.GetChildren = function(self) return unpack(self.children) end
    region.GetMinMaxValues = function(self) return self.min or 0, self.max or 0 end
    region.SetMinMaxValues = function(self, lo, hi) self.min, self.max = lo, hi end
    region.GetValue = function(self) return self.value or 0 end
    region.SetValue = function(self, v) self.value = v end
    region.SetTexture = function(self, path) self.texture = path end
    region.SetTexCoord = function(self, ...) self.coords = { ... } end
    region.SetRotation = function(self, radians) self.rotation = radians end
    region.SetBlendMode = function(self, mode) self.blend = mode end
    region.SetFrameLevel = function(self, level) self.level = level end
    region.GetFrameLevel = function(self) return self.level or 1 end
    region.GetDrawLayer = function(self) return self.layer end

    -- Any other method does nothing. Fields read as nil, as on a real frame,
    -- so a button no one disabled is not taken for a disabled one.
    return setmetatable(region, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return function() end end
    end })
end

-- Frames remember their children, so a test can find the ones a widget keeps
-- to itself (a menu's entries).
local templates = {}
CreateFrame = function(_, _, parent, template)
    local frame = Region(parent)
    frame.template = template
    templates[#templates + 1] = template
    if type(parent) == "table" and rawget(parent, "children") then
        parent.children[#parent.children + 1] = frame
    end
    return frame
end
UIParent = Region()
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
GameTooltip = Region()




--- Load the look's files with Blackthornes UI in the state given:
--- "loaded", "enabled" (on, loads later), "unloadable", "off" or "missing".
local function Fresh(state, settings)
    _G.UnitName = function() return "Tester" end
    _G.IsAddOnLoaded = nil
    _G.GetAddOnEnableState = nil
    _G.C_AddOns = {
        IsAddOnLoaded = function(name) return name == "Blackthornes_UI" and state == "loaded" end,
        GetAddOnEnableState = function(name)
            if name ~= "Blackthornes_UI" then return 0 end
            if state == "loaded" or state == "enabled" or state == "unloadable" then return 2 end
            return 0
        end,
        IsAddOnLoadable = function(name)
            if name ~= "Blackthornes_UI" then return false end
            return state ~= "unloadable" and state ~= "missing"
        end,
    }
    ns = {}
    settings = settings or {}
    -- An old save: Gold Frame. A new save draws Glass (checked below,
    -- "Glass as the default").
    if settings.windowStyle == nil then settings.windowStyle = "titanforged" end
    ns.Config = {
        Get = function(_, key) return settings[key] end,
        Set = function(_, key, value) settings[key] = value end,
    }
    for _, path in ipairs({ "/UI/Theme.lua", "/UI/BlizzardLook.lua", "/UI/Widgets.lua", "/UI/Titanforged.lua",
        "/UI/HouseKit.lua", "/UI/GlassLook.lua" }) do
        local chunk = assert(loadfile(lfs_cwd .. path))
        chunk("Blackthornes_TS", ns)
    end
    ns.db = {}
    return ns
end

local passed, failed = 0, 0
local function check(label, ok)
    ok = ok and true or false
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %s", label, ok and "ok" or "WRONG"))
end

local function Window()
    local window = Region()
    window:SetSize(400, 300)
    return window
end

print("")
print("without Blackthornes UI")
do
    Fresh("missing")
    local Glass, Theme = ns.GlassLook, ns.Theme
    check("the file loads", Glass ~= nil)
    check("no glass", Glass.On() == false)
    check("the window color is the house's", Theme.colors.window[4] == nil)
    local _, _, _, a = Theme.Unpack("glassAlt", 0.5)
    check("a caller's alpha stays", a == 0.5)
    local _, _, _, full = Theme.Unpack("window")
    check("no alpha asked is whole", full == 1)
    local trim = ns.Titanforged:Dress(Window(), { title = "Window", close = function() end })
    check("the house frame", type(trim) == "table" and not rawget(trim, "glass"))
    local houseSwitch = ns.Widgets.CreateSwitch(Window(), "Test:", function() end, false)
    check("the house switch", rawget(houseSwitch, "glassSwitch") == nil)
    local houseButton = ns.Widgets.CreateButton(Window(), "Go", function() end)
    check("the house button", rawget(houseButton, "glassBevel") == nil)
    local face = Region()
    Theme.PaintPlate(face, false, 0, false)
    check("buttons wear the house plate", face.plateTop == nil or face.plateTop[1] < 0.5)
end

print("")
print("with Blackthornes UI loaded")
do
    Fresh("loaded")
    local Glass, Theme = ns.GlassLook, ns.Theme
    check("glass with Blackthornes UI loaded", Glass.On() == true)
    check("the window is see-through glass", Theme.colors.window[4] == 0.96)
    local rr, rg, rb, a = Theme.Unpack("glassAlt", 1)
    check("a row's own alpha counts", a > 0 and a < 0.5)
    check("a row painted solid is dark, not white", rr < 0.25 and rg < 0.25 and rb < 0.25)
    local hr = Theme.Unpack("rowHover")
    check("a hover painted solid is dark, not white", hr < 0.3)
    local _, _, _, half = Theme.Unpack("panel", 0.5)
    check("a caller's alpha is folded in", math.abs(half - 0.46) < 1e-6)
    local r, g, b, t = Theme.Unpack("text")
    check("values are a warm near white", r > 0.9 and g > 0.88 and b > 0.85 and r >= b and t == 1)
    local closed = false
    local frame = Window()
    local trim = ns.Titanforged:Dress(frame, { title = "Window", close = function() closed = true end })
    check("the glass frame", type(trim) == "table" and rawget(trim, "glass") == true)
    check("the frame keeps its trim", rawget(frame, "titan") == trim)
    check("a name in the corner", trim.plate and trim.plate.label ~= nil)
    local close = trim.closeButton
    check("a close gem", close ~= nil)
    if close then close:GetScript("OnClick")(close) end
    check("the close gem closes", closed)
    -- The close gem (the owner's pick, 2026-12-10): a bold X on a calm red,
    -- no edge at rest, a gold edge under the mouse.
    do
        local G = ns.GlassLook
        -- A button and textures that keep what is set on them, the same in
        -- every addon's fake game.
        local function Keeper()
            return setmetatable({}, { __index = function() return function() end end })
        end
        local function Texture()
            local t = Keeper()
            function t:SetTexture(path) self._tex = path end
            function t:GetTexture() return self._tex end
            function t:SetSize(w, h) self._w, self._h = w, h end
            function t:GetWidth() return self._w end
            function t:SetVertexColor(r, g, b2, a2) self._vc = { r, g, b2, a2 == nil and 1 or a2 } end
            function t:GetVertexColor() return unpack(self._vc or { 1, 1, 1, 1 }) end
            return t
        end
        local function Gem(art)
            local button = Keeper()
            function button:SetSize(w, h) self._w, self._h = w, h end
            function button:GetWidth() return self._w end
            function button:CreateTexture() return Texture() end
            local had = G.HasArt
            G.HasArt = art
            G.Gem(button, "close")
            G.HasArt = had
            return button
        end
        local gem = Gem(function() return true end)
        local tex = gem.cross:GetTexture()
        check("the close gem's X is the bold one", type(tex) == "string" and tex:find("close_x") ~= nil, tex)
        local share = gem.cross:GetWidth() / gem:GetWidth()
        check("drawn two thirds of the gem's width", math.abs(share - 0.66) < 0.01, share)
        local fr, fg, _, fa = gem.disc:GetVertexColor()
        check("a dark red at its rim", math.abs(fr - 142 / 255) < 0.01 and math.abs(fg - 51 / 255) < 0.01
            and fa > 0.9, fr)
        local lr, lg = gem.glassLight:GetVertexColor()
        check("lit a calm red in its body", gem.glassLight:GetTexture():find("gem_light") ~= nil
            and math.abs(lr - 194 / 255) < 0.01 and math.abs(lg - 88 / 255) < 0.01, lr)
        check("a light inside its top", gem.glassShine:GetTexture():find("gem_shine") ~= nil)
        check("a thin dark ring round it", gem.glassOutline:GetTexture():find("disc") ~= nil
            and select(4, gem.glassOutline:GetVertexColor()) > 0.5)
        check("no edge of its own", select(4, gem.ring:GetVertexColor()) == 0)
        gem.PaintGlass(1)
        local er, eg, eb, ea = gem.ring:GetVertexColor()
        check("a gold edge under the mouse", ea == 1 and er > eb and math.abs(eg - 226 / 255) < 0.01, eg)
        gem.PaintGlass(0)
        check("and none after", select(4, gem.ring:GetVertexColor()) == 0)
        local old = Gem(function(name) return name ~= "close_x" end)
        local oldTex = old.cross:GetTexture()
        local oldShare = old.cross:GetWidth() / old:GetWidth()
        check("an older Blackthornes UI: its thin X, drawn bigger", type(oldTex) == "string"
            and oldTex:find("cross") ~= nil and math.abs(oldShare - 1.05) < 0.01, oldShare)
        local fold = Region()
        do
            local had = G.HasArt
            G.HasArt = function() return true end
            G.Gem(fold, "fold")
            G.HasArt = had
        end
        local ringOut = fold.ring.points[1] and fold.ring.points[1][4]
        local innerOut = fold.glassInnerRing and fold.glassInnerRing.points[1][4]
        check("a glass gem's ring lies outside it, two pixels wide", ringOut and innerOut
            and ringOut < innerOut and innerOut < 0, ringOut)
        local flat = Gem(function(name) return name ~= "gem_light" end)
        local flatRed = flat.disc:GetVertexColor()
        check("without the light's art, one calm red", math.abs(flatRed - 168 / 255) < 0.01
            and rawget(flat, "glassLight") == nil and rawget(flat, "glassOutline") == nil, flatRed)
    end
    check("reaches nowhere past its edges", select(1, ns.Titanforged.Reach(trim)) == 0)
    local slim = ns.Titanforged:Dress(Window(), { title = "Window", slim = true, portrait = true })
    check("a slim window is glass too", rawget(slim, "glass") == true)
    local beside = ns.Titanforged:Dress(Window(), { title = "Window", slim = true, portrait = true, nameBeside = true })
    local besideX = beside.plate and select(4, beside.plate:GetPoint(1))
    check("a window that asks shows its name beside the emblem", beside.emblem ~= nil and beside.plate ~= nil
        and beside.plate:IsShown() and type(besideX) == "number" and besideX > ns.GlassLook.EMBLEM_X, besideX)
    -- Bronze Plate in glass: solid dark faces, the main one bronze, never
    -- the solid gold the owner turned down (2026-12-10).
    local plain, on, held = Region(), Region(), Region()
    Theme.PaintPlate(plain, false, 0, false)
    Theme.PaintPlate(on, true, 0, false)
    Theme.PaintPlate(held, true, 0, true)
    check("a plain button is a solid smoked glass face", plain.plateTop and plain.plateTop[1] < 0.3
        and plain.plateAlpha[1] >= 0.9 and plain.plateAlpha[2] >= 0.9)
    check("lighter at the top", plain.plateTop and plain.plateTop[1] > plain.plateBottom[1])
    check("a switch that is on is bronze", on.plateTop and on.plateTop[1] > on.plateTop[3]
        and on.plateTop[1] < 0.6 and on.plateAlpha[1] >= 0.9)
    check("held, a step darker", held.plateTop and held.plateTop[1] < on.plateTop[1])
    local main = ns.Widgets.CreateButton(Window(), "Go", function() end, { primary = true })
    local face = main and main.background
    check("the main button is bronze, never solid gold", face and not rawget(face, "glassMain")
        and face.plateTop and face.plateTop[1] < 0.6 and face.plateTop[1] > face.plateTop[3])
    local _, _, _, shadow = Theme.Unpack("plateShadow")
    check("the words keep their black shadow", shadow == 1)

    -- Square Bronze Plate with a bevel lit from above, in a thin gold edge,
    -- and switches as a groove with a diamond knob (the new look,
    -- 2026-12-15).
    local Glass = ns.GlassLook
    local lit, down = Region(), Region()
    Theme.PaintPlate(lit, false, 1, false)
    Theme.PaintPlate(down, false, 0, true)
    check("under the mouse a plain face lightens a step", lit.plateTop[1] > plain.plateTop[1])
    check("held, a plain face sinks: darker at the top", down.plateTop[1] < down.plateBottom[1])
    local button = ns.Widgets.CreateButton(Window(), "Go", function() end)
    local edge = button.borderTextures and button.borderTextures[2] and button.borderTextures[2].color
    check("a button's edge is thin gold", edge and math.abs(edge[1] - 230 / 255) < 0.01
        and math.abs(edge[4] - 0.38) < 0.01)
    local topEdge = button.borderTextures[1].color
    check("all round, the top too", topEdge and math.abs(topEdge[4] - 0.38) < 0.01)
    local bevel = rawget(button, "glassBevel")
    check("a dark line along its foot", bevel and bevel.color and bevel.color[1] == 0 and bevel.color[4] > 0.5)
    check("and a light one inside its top", button.sheen and button.sheen.color and button.sheen.color[1] == 1
        and button.sheen.shown)
    local value = ns.Motion.Value
    ns.Motion.Value = function() return 1 end
    local hot = Glass.EdgeColor(button)
    ns.Motion.Value = value
    check("under the mouse the edge brightens", hot[4] > 0.7)
    button.disabled = true
    local off = Glass.EdgeColor(button)
    button.disabled = nil
    check("faded on a button that can't be pressed", off[4] < 0.2)
    -- A button that can't be pressed fades its face, edge and gold words
    -- together, as Blackthornes UI's own; the house would grey the words.
    local dim = ns.Widgets.CreateButton(Window(), "Post", function() end, { primary = true })
    dim:SetEnabledState(false)
    local words = dim.label.textColor
    check("dimmed, the words stay gold, faded", words and math.abs(words[1] - 1) < 0.01
        and math.abs(words[2] - 226 / 255) < 0.01 and math.abs(words[4] - Glass.DIM) < 0.01)
    check("the main face stays bronze, faded", dim.background.plateTop
        and dim.background.plateTop[1] > dim.background.plateTop[3]
        and math.abs(dim.background.plateAlpha[1] - Glass.DIM) < 0.01)
    check("and so does its edge", math.abs(dim.borderTextures[2].color[4] - 0.85 * Glass.DIM) < 0.01)
    check("and the light line inside its top", dim.sheen.color
        and math.abs(dim.sheen.color[4] - 0.55 * Glass.DIM) < 0.01)
    dim:SetEnabledState(true)
    check("pressable again, all at full strength", dim.label.textColor[4] ~= Glass.DIM
        and dim.background.plateAlpha[1] > 0.9 and math.abs(dim.sheen.color[4] - 0.55) < 0.01)
    -- The game's own Disable leaves the house's paint: the glass paints again.
    local game = ns.Widgets.CreateButton(Window(), "Go", function() end)
    game.IsEnabled = function() return false end
    game.scripts.OnDisable(game)
    check("the game's Disable fades it too", math.abs(game.background.plateAlpha[1] - 0.97 * Glass.DIM) < 0.01
        and math.abs(game.label.textColor[4] - Glass.DIM) < 0.01)
    game.IsEnabled = function() return true end
    game.scripts.OnEnable(game)
    check("and Enable brings it back", game.background.plateAlpha[1] > 0.9
        and (game.label.textColor[4] or 1) > 0.9)
    local mainEdge = main.borderTextures[3].color
    check("the main button wears bronze's own edge", mainEdge and mainEdge[4] > 0.8)
    local danger = ns.Widgets.CreateButton(Window(), "Ignore", function() end, { danger = true })
    local red = danger.borderTextures[2].color
    check("a danger button keeps its red edge", red and red[1] > red[2] + 0.2)
    local switch = ns.Widgets.CreateSwitch(Window(), "Test:", function() end, false)
    check("a switch is a groove with a diamond knob", rawget(switch, "glassSwitch") == true
        and type(switch.knob.texture) == "string" and switch.knob.texture:find("knob_off") ~= nil)
    local pill = 0
    for _, region in ipairs(switch.box.regions) do
        if region ~= switch.knob and region ~= switch.glassGroove and region ~= switch.glassFill
            and region.shown and region.alpha ~= 0 and region.texture then
            pill = pill + 1
        end
    end
    check("its round pill is out", pill == 0)
    check("no gold in the groove while off", not switch.glassFill.shown)
    switch:SetChecked(true)
    check("on, the knob turns gold", switch.knob.texture:find("knob_on") ~= nil)
    check("and the groove lights up to it", switch.glassFill.shown == true)
    local point, _, _, x = switch.knob:GetPoint(1)
    check("the knob sits where the round one was, centred", point == "CENTER"
        and x == 3 + (ns.Widgets.SWITCH_WIDTH - 12 - 6) + 6)
    check("its colors are the art's", switch.knob.vertex and switch.knob.vertex[1] == 1)
    -- Blackthornes UI's proportions: groove a third of the height, the gold
    -- in it a fifth, the diamond's art four thirds.
    local tall = switch.box.height
    check("the groove a third of the switch's height", math.abs(switch.glassGroove.height - tall / 3) < 0.01)
    check("the gold in it a fifth", math.abs(switch.glassFill.height - tall / 5) < 0.01)
    check("the diamond's art four thirds", math.abs(switch.knob.width - tall * 4 / 3) < 0.01)
end

print("")
print("below Blackthornes UI's bar")
do
    Fresh("loaded")
    local Glass, Theme = ns.GlassLook, ns.Theme
    check("glass for the bar checks", Glass.On() == true)
    local getTop = UIParent.GetTop
    UIParent.GetTop = function() return 768 end
    local bar = Region()
    bar.GetBottom = function() return 768 - 31 end
    _G.BlackthornesUIBar = bar
    check("the bar reaches 31 down, with its gap", Glass.BarDrop() == 31 + Glass.BAR_GAP)

    local function Clamped(frame)
        frame.SetClampRectInsets = function(self, l, r, t, b) self.clamp = { l, r, t, b } end
        frame.GetClampRectInsets = function(self)
            local c = rawget(self, "clamp") or { 0, 0, 0, 0 }
            return c[1], c[2], c[3], c[4]
        end
        return frame
    end
    local frame = Clamped(Window())
    Theme.Fill(frame, "window", 0.94)
    check("a window on its own keeps below the bar", frame.clamp and frame.clamp[3] == 31 + Glass.BAR_GAP)
    frame:SetClampRectInsets(-2, 2, 6, -2)
    check("the house's own insets still count", frame.clamp[1] == -2
        and frame.clamp[3] == 6 + 31 + Glass.BAR_GAP and frame.clamp[4] == -2)
    bar:Hide()
    frame:GetScript("OnShow")(frame)
    check("the bar hidden: only the house's insets", frame.clamp[3] == 6)
    bar:Show()
    local inside = Clamped(Region(frame))
    Theme.Fill(inside, "panel")
    check("a piece inside a window is left alone", rawget(inside, "clamp") == nil)
    _G.BlackthornesUIBar = nil
    UIParent.GetTop = getTop
end

print("")
print("the insets a window reads back are the house's own")
-- Butler reads the one window's insets, sets them with its tabs' reach and
-- puts them back as it leaves. Each read gave the bar's room as if the
-- house had asked for it, so every visit to Butler pushed the window's
-- highest spot one bar further down the screen (2026-12-10).
do
    Fresh("loaded")
    local Glass, Theme = ns.GlassLook, ns.Theme
    local getTop = UIParent.GetTop
    UIParent.GetTop = function() return 768 end
    local bar = Region()
    bar.GetBottom = function() return 768 - 31 end
    _G.BlackthornesUIBar = bar
    local drop = 31 + Glass.BAR_GAP

    local function Clamped(frame)
        frame.SetClampRectInsets = function(self, l, r, t, b) self.clamp = { l, r, t, b } end
        frame.GetClampRectInsets = function(self)
            local c = rawget(self, "clamp") or { 0, 0, 0, 0 }
            return c[1], c[2], c[3], c[4]
        end
        return frame
    end
    local frame = Clamped(Window())
    Theme.Fill(frame, "window")
    frame:SetClampRectInsets(0, 0, 0, 0)
    local _, _, top = frame:GetClampRectInsets()
    check("the insets read back are the house's own", top == 0)
    for _ = 1, 7 do
        local l, r, t, b = frame:GetClampRectInsets()
        frame:SetClampRectInsets(l, r, t, -32)
        frame:SetClampRectInsets(l, r, t, b)
    end
    check("read and set back 7 times, the window still goes up to the bar", frame.clamp[3] == drop)
    check("and its bottom inset is back", frame.clamp[4] == 0)

    -- Two of the five keep the same window: the bar counts once.
    Fresh("loaded")
    UIParent.GetTop = function() return 768 end
    ns.GlassLook.KeepBelowBar(frame)
    frame:SetClampRectInsets(0, 0, 0, 0)
    frame:GetScript("OnShow")(frame)
    check("kept by two addons, the bar counts once", frame.clamp[3] == drop)
    _G.BlackthornesUIBar = nil
    UIParent.GetTop = getTop
end

print("")
print("a panel built before the bar")
-- A panel open at login (Goblin Gold) is built and shown before Blackthornes
-- UI builds its bar: that addon loads after this one. The bar was read only
-- as a frame showed, so it was never counted for such a panel until it was
-- closed and opened again. It is read again once the world comes in, and
-- each time the bar shows, hides or changes size.
do
    Fresh("loaded")
    local Glass, Theme = ns.GlassLook, ns.Theme
    local getTop = UIParent.GetTop
    UIParent.GetTop = function() return 768 end
    _G.BlackthornesUIBar = nil
    local drop = 31 + Glass.BAR_GAP

    local function Clamped(frame)
        frame.sets = 0
        frame.SetClampRectInsets = function(self, l, r, t, b)
            self.clamp = { l, r, t, b }
            self.sets = self.sets + 1
        end
        frame.GetClampRectInsets = function(self)
            local c = rawget(self, "clamp") or { 0, 0, 0, 0 }
            return c[1], c[2], c[3], c[4]
        end
        return frame
    end
    local panel = Clamped(Window())
    Theme.Fill(panel, "window")
    panel:SetClampRectInsets(0, 0, 6, 0)
    check("no bar yet: only the house's insets", panel.clamp[3] == 6)

    -- Blackthornes UI logs in and builds its bar; then the world comes in.
    local bar = Region()
    bar.GetBottom = function() return 768 - 31 end
    _G.BlackthornesUIBar = bar
    local watcher = Glass.barWatcher
    local heard = watcher and watcher:GetScript("OnEvent")
    check("the look waits for the world to come in", heard ~= nil)
    if heard then heard(watcher, "PLAYER_ENTERING_WORLD") end
    check("the bar built after the panel: held below it", panel.clamp[3] == 6 + drop)

    -- The bar hidden (Show the Bar: off, or no room) and shown again.
    bar:Hide()
    check("the bar hidden: only the house's insets again", panel.clamp[3] == 6)
    bar:Show()
    check("the bar shown again: held below it again", panel.clamp[3] == 6 + drop)

    -- A taller bar.
    bar.GetBottom = function() return 768 - 40 end
    bar:GetScript("OnSizeChanged")(bar)
    check("a taller bar: held below its new foot", panel.clamp[3] == 6 + 40 + Glass.BAR_GAP)

    -- The bar where it was: nothing is set again.
    local sets = panel.sets
    bar:GetScript("OnSizeChanged")(bar)
    bar:GetScript("OnShow")(bar)
    check("the bar where it was: nothing set again", panel.sets == sets)

    -- A panel built later is held at once, and follows the bar too.
    local later = Clamped(Window())
    Theme.Fill(later, "window")
    check("a panel built later is held below the bar", later.clamp and later.clamp[3] == 40 + Glass.BAR_GAP)
    bar:Hide()
    check("and lets go with the bar", later.clamp[3] == 0 and panel.clamp[3] == 6)

    -- Without Blackthornes UI the bar is not listened to.
    Fresh("missing")
    local other = Region()
    other.GetBottom = function() return 768 - 31 end
    _G.BlackthornesUIBar = other
    watcher = ns.GlassLook.barWatcher
    heard = watcher and watcher:GetScript("OnEvent")
    if heard then heard(watcher, "PLAYER_ENTERING_WORLD") end
    check("no glass: the bar is not listened to", other:GetScript("OnShow") == nil
        and other:GetScript("OnHide") == nil)
    _G.BlackthornesUIBar = nil
    UIParent.GetTop = getTop
end

print("")
print("the bar moved (Unlock Bar)")
-- Blackthornes UI's Unlock Bar (2026-12-14): the player can drag the bar
-- anywhere. A bar left lower down holds no window under it, and the
-- windows follow the bar each time it is set in a new place (a drag ends
-- with SetPoint and fires no OnSizeChanged).
do
    Fresh("loaded")
    local Glass, Theme = ns.GlassLook, ns.Theme
    local getTop = UIParent.GetTop
    UIParent.GetTop = function() return 768 end
    local hook = rawget(_G, "hooksecurefunc")
    -- As the game's: runs after the method, on that one frame.
    _G.hooksecurefunc = function(object, method, fn)
        local real = object[method]
        object[method] = function(...)
            real(...)
            fn(...)
        end
    end
    local bar = Region()
    bar.top = 768
    bar.GetTop = function(self) return self.top end
    bar.GetBottom = function(self) return self.top - 31 end
    _G.BlackthornesUIBar = bar
    local drop = 31 + Glass.BAR_GAP
    check("a bar along the top counts", Glass.BarDrop() == drop)

    local panel = Window()
    panel.SetClampRectInsets = function(self, l, r, t, b) self.clamp = { l, r, t, b } end
    panel.GetClampRectInsets = function(self)
        local c = rawget(self, "clamp") or { 0, 0, 0, 0 }
        return c[1], c[2], c[3], c[4]
    end
    Theme.Fill(panel, "window")
    panel:SetClampRectInsets(0, 0, 6, 0)
    check("a window is held below the bar", panel.clamp[3] == 6 + drop)

    -- Dragged down the screen and let go.
    bar.top = 400
    bar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 300, -368)
    check("a bar left lower down doesn't count", Glass.BarDrop() == 0)
    check("the window follows: it may go up to the top again", panel.clamp[3] == 6)

    -- Let go a hair under the top, it still counts.
    bar.top = 767
    bar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 300, -1)
    check("a bar a hair under the top still counts", panel.clamp[3] == 6 + 32 + Glass.BAR_GAP)

    -- Bar Location: Set Default puts it back along the top.
    bar.top = 768
    bar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
    check("back along the top, the window is held below it again", panel.clamp[3] == 6 + drop)
    _G.hooksecurefunc = hook
    _G.BlackthornesUIBar = nil
    UIParent.GetTop = getTop
end

print("")
print("in a fight")
-- In a fight (2026-12-15). A window holding a secure button (Pets' Feed
-- button, Butler's Bags, Farmer's fishing bars) is protected, and the game
-- blocks an addon changing it in a fight. The bar can move in a fight
-- (Blackthornes UI fits it again as buffs come and go), and held each kept
-- window at once. A protected window now waits for the fight to end; one
-- that isn't follows the bar at once.
do
    Fresh("loaded")
    local Glass, Theme = ns.GlassLook, ns.Theme
    local getTop = UIParent.GetTop
    UIParent.GetTop = function() return 768 end
    local bar = Region()
    bar.GetBottom = function() return 768 - 31 end
    _G.BlackthornesUIBar = bar
    local drop = 31 + Glass.BAR_GAP
    local fighting = false
    local lockdown = rawget(_G, "InCombatLockdown")
    _G.InCombatLockdown = function() return fighting end

    -- As the game's: a protected frame refuses a change in a fight.
    local function Kept(protected)
        local frame = Window()
        frame.blocked = 0
        frame.IsProtected = function() return protected end
        frame.SetClampRectInsets = function(self, l, r, t, b)
            if protected and fighting then
                self.blocked = self.blocked + 1
                return
            end
            self.clamp = { l, r, t, b }
        end
        frame.GetClampRectInsets = function(self)
            local c = rawget(self, "clamp") or { 0, 0, 0, 0 }
            return c[1], c[2], c[3], c[4]
        end
        Theme.Fill(frame, "window")
        return frame
    end
    local secure, plain = Kept(true), Kept(false)
    Glass.BarMoved()
    check("out of a fight both keep below the bar", secure.clamp[3] == drop and plain.clamp[3] == drop)

    -- A fight starts; the bar hides.
    fighting = true
    bar.shown = false
    Glass.BarMoved()
    check("in a fight a protected window is not changed", secure.blocked == 0)
    check("in a fight a plain window follows the bar at once", plain.clamp[3] == 0)
    secure:GetScript("OnShow")(secure)   -- shown by a secure click in the fight
    check("shown in a fight, a protected window is not changed", secure.blocked == 0)
    secure:SetClampRectInsets(0, 0, 6, 0)   -- the house sets its own insets
    check("the house's insets in a fight wait too", secure.blocked == 0)
    check("and read back as the house set them", select(3, secure:GetClampRectInsets()) == 6)

    -- The fight ends: the protected window is held where the bar is now.
    fighting = false
    local watcher = Glass.fightWatcher
    check("a watcher hears the fight end", watcher and watcher.events.PLAYER_REGEN_ENABLED == true)
    if watcher then watcher:GetScript("OnEvent")(watcher, "PLAYER_REGEN_ENABLED") end
    check("after the fight the protected window follows the bar", secure.clamp[3] == 6)
    check("the watcher stops listening once nothing waits", watcher and not watcher.events.PLAYER_REGEN_ENABLED)

    -- Out of a fight a protected window follows at once.
    bar.shown = true
    Glass.BarMoved()
    check("out of a fight a protected window follows at once", secure.clamp[3] == 6 + drop)

    _G.InCombatLockdown = lockdown
    _G.BlackthornesUIBar = nil
    UIParent.GetTop = getTop
end

print("")
print("loading later, off, not loadable, missing")
do
    Fresh("enabled")
    check("glass when Blackthornes UI loads later", ns.GlassLook.On() == true)
    for _, state in ipairs({ "off", "unloadable", "missing" }) do
        Fresh(state)
        check("no glass when Blackthornes UI is " .. state, ns.GlassLook.On() == false)
    end
end

print("")
print("the Blizzard window style wins")
do
    Fresh("loaded", { windowStyle = "blizzard" })
    check("the Blizzard style wins", ns.GlassLook.On() == false)
    check("its palette is not glass", ns.Theme.colors.window[4] == nil)
end

print("")
print("read once")
do
    Fresh("missing")
    check("house first", ns.GlassLook.On() == false)
    _G.C_AddOns.IsAddOnLoaded = function(name) return name == "Blackthornes_UI" end
    check("still house after it loads", ns.GlassLook.On() == false)
    check("palette untouched", ns.Theme.colors.window[4] == nil)
end

print("")
print("see-through fades the whole body, as the game draws it")
do
    Fresh("loaded")
    local Glass, Theme = ns.GlassLook, ns.Theme
    -- A texture that draws as the game does: its own alpha counts only
    -- while it has no gradient.
    local function GameTexture(parent)
        local tex = Region(parent)
        tex.SetColorTexture = function(self, _, _, _, a) self.shade, self.paint = nil, a or 1 end
        tex.SetTexture = function(self, path) self.texture, self.shade, self.paint = path, nil, 1 end
        tex.SetGradient = function(self, _, low, high) self.shade = math.max(low.a or 1, high.a or 1) end
        tex.SetVertexColor = function(self, _, _, _, a) self.tint = a or 1 end
        tex.Shows = function(self)
            local own = self.shade and 1 or (self.alpha or 1)
            return own * (self.shade or self.paint or 1) * (self.tint or 1)
        end
        return tex
    end
    local hasArt = Glass.HasArt
    Glass.HasArt = function() return true end
    local made = {}
    local frame = Window()
    frame.CreateTexture = function(self)
        local tex = GameTexture(self)
        made[#made + 1] = tex
        return tex
    end
    local back = Theme.Fill(frame, "window", 0.88)
    Glass.HasArt = hasArt
    local body = rawget(frame, "glassBody")
    check("a window on its own wears a glass body", body ~= nil and body.upper ~= nil)
    local base = {}
    for i, tex in ipairs(made) do base[i] = tex:Shows() end
    local see = {}
    for _, tex in ipairs(body.seeEdges) do see[tex] = true end
    local function Worst(want)
        local worst = 0
        for i, tex in ipairs(made) do
            if not see[tex] then worst = math.max(worst, math.abs(tex:Shows() - base[i] * want)) end
        end
        return worst
    end
    local function EdgeShows()
        local least, most = 1, 0
        for _, tex in ipairs(body.seeEdges) do
            least, most = math.min(least, tex:Shows()), math.max(most, tex:Shows())
        end
        return least, most
    end
    check("the gold rim and its See-Through edge are there", #body.edges > 0 and #body.seeEdges >= 4)
    local _, wholeMost = EdgeShows()
    check("whole, the See-Through edge is put out", wholeMost == 0)
    back:SetAlpha(0.15)
    check("at Most every piece fades, the shaded middle too", Worst(0.15) < 1e-6)
    local least = EdgeShows()
    check("faded, a thin gold edge keeps the panel's outline", least > 0.4)
    back:SetAlpha(1)
    local _, again = EdgeShows()
    check("solid again, whole", Worst(1) < 1e-6 and again == 0)

    local face = GameTexture()
    Theme.PaintPlate(face, false, 0, false)
    local plain = face:Shows()
    Theme.PaintPlate(face, false, 1, false)
    local lit = face:Shows()
    Theme.PaintPlate(face, false, 0, false)
    face:SetAlpha(0.2)
    check("a button face fades", math.abs(face:Shows() - plain * 0.2) < 1e-6)
    Theme.PaintPlate(face, false, 1, false)
    check("a face lit under the mouse keeps its fade", math.abs(face:Shows() - lit * 0.2) < 1e-6)
    face:SetAlpha(1)
    check("a face comes back whole", math.abs(face:Shows() - lit) < 1e-6)
end

print("")
print("the picked hanging tab")
do
    local function Strip()
        return ns.Widgets.CreateTabStrip(Window(),
            { { key = "a", text = "A" }, { key = "b", text = "B" } }, nil, { width = 300, hanging = true })
    end
    Fresh("loaded")
    local strip = Strip()
    strip:Select("a")
    local picked, rest = strip.tabs[1], strip.tabs[2]
    local alpha, restAlpha = picked.background.color[4], rest.background.color[4]
    check("the picked tab is as solid as the tab at rest", alpha >= restAlpha and alpha >= 0.9)
    local shade = picked.lit.gradient
    check("with a gold tint over it", picked.lit:IsShown() and shade ~= nil
        and shade[3].r > 0.85 and shade[3].b < 0.5 and shade[3].a > 0 and shade[3].a < 0.5)
    strip:Select("b")
    check("the next tab picked is solid too", strip.tabs[2].background.color[4] >= 0.9)

    Fresh("missing")
    local plain = Strip()
    plain:Select("a")
    local hr, hg, hb, ha = ns.Theme.Unpack("header")
    local face = plain.tabs[1].background.color
    check("without glass the house paints it as before",
        face[1] == hr and face[2] == hg and face[3] == hb and face[4] == ha)
end

print("")
print("room beside the gems")
do
    Fresh("loaded")
    local Glass = ns.GlassLook
    local frame = Window()
    check("no frame, no room", Glass.GemRoom(nil) == 0 and Glass.GemRoom(frame) == 0)
    ns.Titanforged:Dress(frame, { title = "Window", close = function() end })
    local one = Glass.GEM_X + Glass.GEM / 2
    check("clear of the close gem", math.abs(Glass.GemRoom(frame) - (one + Glass.BESIDE_GAP)) < 1e-6)
    frame.blackthornesSwap = Region(frame)
    check("clear of the swap gem with no fold gem",
        Glass.GemRoom(frame) >= one + Glass.GEM_GAP + Glass.GEM + 4)
    frame.blackthornesFold = { button = Region(frame) }
    local three = one + 2 * (Glass.GEM_GAP + Glass.GEM)
    check("clear of all three gems", Glass.GemRoom(frame) >= three + 4)
    check("in line with them", Glass.GEM_Y == Glass.NAME_Y - 5)

    Fresh("missing")
    local plain = Window()
    ns.Titanforged:Dress(plain, { title = "Window", close = function() end })
    check("without glass the gems sit on the rim: no room", ns.GlassLook.GemRoom(plain) == 0)
end

print("")
print("the round See-Through button")
do
    -- Goblin Gold's round button (the owner, 2026-12-10), as
    -- GoldGoalUI.MakeRound draws it, turns into a glass gem.
    Fresh("loaded")
    ns.GoldGoalUI = { MakeRound = function(parent)
        local round = CreateFrame("Button", nil, parent)
        round.back = round:CreateTexture(nil, "ARTWORK")
        round.face = round:CreateTexture(nil, "ARTWORK", nil, 1)
        round.half = round:CreateTexture(nil, "ARTWORK", nil, 2)
        return round
    end }
    local Glass = ns.GlassLook
    check("glass with Blackthornes UI loaded", Glass.On() == true)
    local round = ns.GoldGoalUI.MakeRound(Window())
    check("Goblin Gold's round button is a glass gem", rawget(round, "glassGem") == true
        and round.disc ~= nil and round.ring ~= nil)
    check("the gems' size", round:GetWidth() == Glass.GEM)
    check("the house disc goes out", round.back:GetAlpha() == 0 and round.face:GetAlpha() == 0)
    check("a small ring round its middle", round.seeMark ~= nil)
    check("the gold half kept", round.half:IsShown() and round.half:GetAlpha() ~= 0)

    Fresh("missing")
    ns.GoldGoalUI = { MakeRound = function(parent)
        local plain = CreateFrame("Button", nil, parent)
        plain.back = plain:CreateTexture(nil, "ARTWORK")
        return plain
    end }
    ns.GlassLook.On()
    local plain = ns.GoldGoalUI.MakeRound(Window())
    check("without glass the house button stays", not rawget(plain, "glassGem"))
end

print("")
print("Glass as the default (2026-12-17)")
do
    Fresh("missing", { windowStyle = "glass" })
    check("a new save draws glass without Blackthornes UI", ns.GlassLook.On() == true)
    check("Theme.Glass says so", ns.Theme.Glass() == true)
    local file = io.open(lfs_cwd .. "/Core/Config.lua", "r")
    local text = file and file:read("*a") or ""
    if file then file:close() end
    check("a new save's Window Style is glass", text:find('windowStyle = "glass"', 1, true) ~= nil)
    Fresh("missing", { windowStyle = "titanforged" })
    check("a saved Gold Frame pick keeps the gold frame", ns.GlassLook.On() == false)
    check("and Theme.Glass says no", ns.Theme.Glass() == false)
    Fresh("loaded", { windowStyle = "blizzard" })
    check("a saved Game pick keeps the game's style", ns.GlassLook.On() == false)
end

print("")
print("the one-time card asks every old save once (FILE_VERSION 12)")
do
    local function Card(state, style, answer)
        Fresh(state, { windowStyle = style })
        local looks = { glass = answer }
        ns.SharedChoices = {
            LOOKS = { glass = true }, board = {},
            Look = function(_, kind) return looks[kind] end,
            SetLook = function(_, kind, value) looks[kind] = value end,
        }
        return ns.GlassLook, looks
    end
    local Glass = Card("missing", "glass")
    check("a new save never sees the card", Glass.CardNeeded() == false)
    Glass = Card("missing", "titanforged")
    check("an old Gold Frame save sees it", Glass.CardNeeded() == true)
    Glass = Card("missing", "blizzard")
    check("an old Game save sees it", Glass.CardNeeded() == true)
    Glass = Card("loaded", "titanforged")
    check("an old save already in glass with Blackthornes UI sees it too", Glass.On() == true and Glass.CardNeeded() == true)
    local looks
    Glass, looks = Card("loaded", "titanforged")
    Glass.On()
    Glass.KeepLook()
    check("Keep My Look keeps glass for a player who sees it", ns.db.windowStyle == "glass" and looks.glass == "kept")
    Glass, looks = Card("missing", "titanforged")
    Glass.On()
    Glass.KeepLook()
    check("and keeps the gold frame for one who sees that", ns.db.windowStyle == nil and looks.glass == "kept")
    check("answered, it is never asked again", Glass.CardNeeded() == false)
    Glass = Card("missing", "titanforged", "kept")
    check("an answer from another addon holds here", Glass.CardNeeded() == false)
    Glass = Card("missing", "titanforged")
    ns.SharedChoices.board.glassCard = true
    check("once a session across the addons", Glass.CardNeeded() == false)
end

print("")
print("window tabs inside the glass (FILE_VERSION 11)")
do
    Fresh("missing", { windowStyle = "glass" })
    local Glass, Widgets = ns.GlassLook, ns.Widgets
    check("the shared file is version 16 or newer", Glass.FILE_VERSION >= 16)
    local window = Window()
    ns.Titanforged:Dress(window, { title = "Window", close = function() end })
    local body = rawget(window, "glassBody")
    check("the window has a glass body", type(body) == "table")
    -- The body's pieces held to the window's foot, and how far down.
    local function Feet()
        local list = {}
        body:Each(function(tex)
            for index = 1, tex:GetNumPoints() do
                local _, relative, relativePoint, _, y = tex:GetPoint(index)
                if relative == window and relativePoint:find("BOTTOM") then list[#list + 1] = y end
            end
        end)
        return list
    end
    local before = Feet()
    local strip = Widgets.CreateTabStrip(window, {
        { key = "a", text = "One" }, { key = "b", text = "Two" },
    }, function() end, { width = 300, hanging = true })
    strip:SetPoint("TOPLEFT", window, "BOTTOMLEFT", 34, 0)
    strip:Select("a")
    Glass.TabsInside(window, strip, 28)
    local after = Feet()
    local lowered = #before > 0 and #before == #after
    for index, y in ipairs(before) do
        if math.abs((after[index] or 0) - (y - 28)) > 1e-6 then lowered = false end
    end
    check("the body reaches 28 further down", lowered)
    Glass.TabsInside(window, strip, 28)
    local again = Feet()
    check("asked twice, it reaches down once", again[1] == after[1])
    strip:Select("b")
    local open = strip.tabs[2]
    local _, _, _, _, y = open:GetPoint(1)
    check("the open tab stays in the row", y == 0)
    check("its face is put out", open.background.alpha == 0 or open.background.shown == false)
    check("a cut line parts the contents from the tabs", rawget(window, "glassTabCut") ~= nil)

    Fresh("missing", { windowStyle = "titanforged" })
    local plain = Window()
    ns.Titanforged:Dress(plain, { title = "Window", close = function() end })
    local houseStrip = ns.Widgets.CreateTabStrip(plain, { { key = "a", text = "One" } }, function() end,
        { width = 300, hanging = true })
    ns.GlassLook.TabsInside(plain, houseStrip, 28)
    check("without glass nothing changes", rawget(houseStrip, "glassInside") == nil)
end

print("")
print("tab lines under the words, picked choices, the grip's dash (FILE_VERSION 14)")
do
    Fresh("missing", { windowStyle = "glass" })
    local Glass, Widgets = ns.GlassLook, ns.Widgets
    local window = Window()
    ns.Titanforged:Dress(window, { title = "Window", close = function() end })

    -- A hanging strip inside the glass: the line as wide as the words.
    local strip = Widgets.CreateTabStrip(window, {
        { key = "a", text = "One" }, { key = "b", text = "Disenchanting" },
    }, function() end, { width = 400, hanging = true })
    Glass.TabsInside(window, strip, 28)
    strip:Select("b")
    if ns.Motion and ns.Motion.FinishAll then pcall(ns.Motion.FinishAll, ns.Motion) end
    local tab = strip.tabs[2]
    local words = tab.label:GetStringWidth()
    local line = strip.line
    local _, _, _, x = line:GetPoint(1)
    check("the open tab's line is as wide as its words", math.abs(line:GetWidth() - (words + 2 * Glass.TAB_LINE_PAD)) < 1)
    check("and centred under them", math.abs((x or 0) - (tab.span - line:GetWidth()) / 2) < 1)
    check("never wider than the tab", Glass.LineUnder(tab, 10) == 10)

    -- A slide to another tab starts where the line was shown: the first
    -- frame (the old tab's place and width, on the new tab) does not jump.
    local shownWidth = line:GetWidth()
    local _, _, _, shownX = line:GetPoint(1)
    local shownLeft = tab.left + shownX
    local first = strip.tabs[1]
    line:ClearAllPoints()
    line:SetPoint("BOTTOMLEFT", first, "BOTTOMLEFT", tab.left - first.left, 0)
    line:SetWidth(tab.span)
    local _, _, _, startX = line:GetPoint(1)
    check("a slide starts with the width shown", math.abs(line:GetWidth() - shownWidth) < 0.5)
    check("and where it was shown", math.abs(first.left + startX - shownLeft) < 0.5)
    line:ClearAllPoints()
    line:SetPoint("BOTTOMLEFT", first, "BOTTOMLEFT", 0, 0)
    line:SetWidth(first.span)
    check("and ends under the new tab's words",
        math.abs(line:GetWidth() - (first.label:GetStringWidth() + 2 * Glass.TAB_LINE_PAD)) < 1)

    -- A top strip (not hanging) shortens its line too.
    local top = Widgets.CreateTabStrip(window, {
        { key = "a", text = "Profit" }, { key = "b", text = "Queue" },
    }, function() end, { width = 400 })
    top:Select("a")
    if ns.Motion and ns.Motion.FinishAll then pcall(ns.Motion.FinishAll, ns.Motion) end
    check("a top strip's line is as wide as its words",
        math.abs(top.line:GetWidth() - (top.tabs[1].label:GetStringWidth() + 2 * Glass.TAB_LINE_PAD)) < 1)

    -- A pick bar: a gold line under the picked choice only.
    local bar = Widgets.CreatePickDropdown(window, {
        { text = "Glass", value = "glass" }, { text = "Gold Frame", value = "gold" },
    }, function() end)
    local function Lines()
        local on = {}
        for index, segment in ipairs(bar.segments) do
            local under = rawget(segment, "glassUnder")
            if under and under.shown then on[#on + 1] = index end
        end
        return on
    end
    if rawget(bar, "isPickBar") then
        bar:SetValue("glass")
        local on = Lines()
        check("the picked choice has a gold line under it", #on == 1 and on[1] == 1)
        bar:SetValue("gold")
        on = Lines()
        check("picking another moves the line", #on == 1 and on[1] == 2)
        bar:SetEnabled(false)
        check("greyed out, no line shows", #Lines() == 0)
        bar:SetEnabled(true)
        bar:SetValue("nothing")
        check("a value no choice has shows no line", #Lines() == 0)
    else
        check("the pick bar fits (test set up)", false)
    end

    -- A pick bar of numbers (CreatePickBar) is marked the same way.
    local numbers = Widgets.CreatePickBar(window, { min = 1, max = 3, value = 2 })
    if rawget(numbers, "isPickBar") then
        local marked
        for _, segment in ipairs(numbers.segments) do
            local under = rawget(segment, "glassUnder")
            if under and under.shown then marked = segment.value end
        end
        check("a pick bar of numbers marks its pick too", marked == 2, marked)
    else
        check("the number bar fits (test set up)", false)
    end

    -- The grip keeps its dots only: its faint top line went with the box.
    local grip = CreateFrame("Button", nil, window)
    grip:SetSize(20, 20)
    grip:SetPoint("TOPRIGHT", window, "BOTTOMRIGHT", -6, -3)
    ns.Theme.Fill(grip, "panel")
    ns.Theme.Border(grip, "borderLit")
    local sheen = grip:CreateTexture(nil, "BORDER")
    sheen:SetColorTexture(1, 1, 1, 0.05)
    local dot = grip:CreateTexture(nil, "ARTWORK")
    window:Hide()
    window:Show()
    check("the grip's faint top line is put out", sheen.shown == false)
    check("its dots stay", dot.shown == true)
    check("words at the foot keep clear of it", Glass.GripRoom() >= Glass.GRIP_IN + 20)

    -- The emblem beside a name is no taller than about a line and a half.
    check("the emblem is small beside the name", Glass.EMBLEM <= 20)

    Fresh("missing", { windowStyle = "titanforged" })
    local plainBar = ns.Widgets.CreatePickDropdown(Window(), {
        { text = "A", value = "a" }, { text = "B", value = "b" },
    }, function() end)
    if rawget(plainBar, "isPickBar") then plainBar:SetValue("a") end
    local any = false
    for _, segment in ipairs(rawget(plainBar, "segments") or {}) do
        if rawget(segment, "glassUnder") then any = true end
    end
    check("without glass a pick bar gets no line", not any)
    check("and nothing keeps clear of a grip", ns.GlassLook.GripRoom() == 0)
end

print("")
print("the gold rim inside the one window, the grip, the cut corners (FILE_VERSION 13)")
do
    Fresh("missing", { windowStyle = "glass" })
    local Glass = ns.GlassLook
    local window = Window()
    local trim = ns.Titanforged:Dress(window, { title = "Window", close = function() end })
    local body = rawget(window, "glassBody")
    local function Shown(list)
        local on, off = 0, 0
        for _, tex in ipairs(list) do if tex.shown then on = on + 1 else off = off + 1 end end
        return on, off
    end
    local rimOn = select(1, Shown(body.rimPieces))
    check("the window wears a gold rim", rimOn > 0)
    -- Each addon's Bare puts the trim out of sight inside the one window.
    trim:SetShown(false)
    check("inside the one window its own rim is put out", select(1, Shown(body.rimPieces)) == 0)
    check("its glass stays", body.upper.shown and body.lower.shown)
    body:SetShown(true)
    check("shown again, the rim stays out", select(1, Shown(body.rimPieces)) == 0)
    trim:SetShown(true)
    check("on its own again, the rim is back", select(1, Shown(body.rimPieces)) >= rimOn)
    trim:Hide()
    check("a plain Hide puts it out too", select(1, Shown(body.rimPieces)) == 0)
    trim:Show()
    body:SetShown(false)
    check("a hidden body keeps its rim hidden", select(1, Shown(body.rimPieces)) == 0)
    body:SetShown(true)

    -- The shadow reaches into the four cut corners.
    local corners = {}
    for _, tex in ipairs(rawget(window, "glassShadow") or {}) do
        if tostring(tex.texture or ""):find("cut_fill") then corners[#corners + 1] = tex end
    end
    check("the shadow fills the four cut corners", #corners == 4)
    local top, foot = corners[1] and corners[1].glassStrength, corners[4] and corners[4].glassStrength
    check("in the shadow's strength there, weaker at the top", top and foot and top > 0 and top < foot and foot < 1)
    local coords = corners[1] and corners[1].coords or {}
    check("the corner art turned round, outside the slant", coords[1] == 1 and coords[2] == 0
        and coords[3] == 1 and coords[4] == 0)
    rawget(window, "glassShadow"):SetAlpha(0.5)
    check("it fades with the shadow, keeping its strength",
        math.abs(corners[1].vertex[4] / corners[4].vertex[4] - top / foot) < 1e-6)

    -- The size grip, made after the frame, hung under its corner.
    local grip = CreateFrame("Button", nil, window)
    grip:SetSize(16, 16)
    grip:SetPoint("TOPRIGHT", window, "BOTTOMRIGHT", -6, -3)
    ns.Theme.Fill(grip, "panel")
    ns.Theme.Border(grip, "borderLit")
    window:Hide()
    window:Show()
    local point, relative, relativePoint, x, y = grip:GetPoint(1)
    check("the grip sits inside the bottom right corner", grip:GetNumPoints() == 1 and point == "BOTTOMRIGHT"
        and relative == window and relativePoint == "BOTTOMRIGHT" and x < 0 and y > 0)
    check("its dots clear of the slant", 2 * (Glass.GRIP_IN + 3) > Glass.CUT + 2)
    local boxed = false
    for _, region in ipairs(grip.regions) do if rawget(region, "glassKey") and region.shown then boxed = true end end
    for _, edge in ipairs(rawget(grip, "borderTextures") or {}) do if edge.shown then boxed = true end end
    check("with no box round it", not boxed)
    grip:ClearAllPoints()
    grip:SetPoint("TOPRIGHT", window, "BOTTOMRIGHT", -6, -3)
    point, relative, relativePoint, x, y = grip:GetPoint(1)
    check("set again by the house, it stays inside", point == "BOTTOMRIGHT" and y > 0)
    local strip = ns.Widgets.CreateTabStrip(window, { { key = "a", text = "One" } }, function() end,
        { width = 300, hanging = true })
    Glass.TabsInside(window, strip, 28)
    _, _, _, _, y = grip:GetPoint(1)
    check("with the tabs inside the glass, it sits below them", math.abs(y - (Glass.GRIP_IN - 28)) < 1e-6)

    -- A page put inside the one window in a higher strata: the one window's
    -- grip goes over it.
    local one = Window()
    _G.BlackthornesOneWindow = one
    ns.Titanforged:Dress(one, { title = "Blackthornes", close = function() end })
    local oneGrip = CreateFrame("Button", nil, one)
    oneGrip:SetSize(16, 16)
    oneGrip:SetPoint("TOPRIGHT", one, "BOTTOMRIGHT", -6, -3)
    one:Hide()
    one:Show()
    local page = Window()
    page.GetFrameStrata = function() return "DIALOG" end
    page.GetFrameLevel = function() return 40 end
    local pageTrim = ns.Titanforged:Dress(page, { title = "Page", close = function() end })
    local strata
    oneGrip.SetFrameStrata = function(_, value) strata = value end
    pageTrim:SetShown(false)
    check("the one window's grip sits over a page inside it", strata == "DIALOG" and oneGrip.level > 40)
    one.GetFrameStrata = function() return "HIGH" end
    pageTrim:SetShown(true)
    check("and back to the one window's strata when the page leaves", strata == "HIGH" and oneGrip.level < 40 + 200)
    _G.BlackthornesOneWindow = nil

    Fresh("missing", { windowStyle = "titanforged" })
    local plain = Window()
    ns.Titanforged:Dress(plain, { title = "Window", close = function() end })
    local houseGrip = CreateFrame("Button", nil, plain)
    houseGrip:SetSize(16, 16)
    houseGrip:SetPoint("TOPRIGHT", plain, "BOTTOMRIGHT", -6, -3)
    plain:Hide()
    plain:Show()
    point = houseGrip:GetPoint(1)
    check("the gold frame keeps its grip under the corner", point == "TOPRIGHT")
end

print("")
print("side panes sit on the glass (Tradeskills)")
do
    local function Panes(style)
        Fresh("missing", { windowStyle = style })
        local Theme = ns.Theme
        local window = Window()
        local pane = Theme.CreatePanel(window, "window")
        local stripe = Theme.AccentStripe(pane, 2, 0.6)
        local row = Region(window)
        local mark = Theme.AccentStripe(row, 3)
        local popup = Theme.CreatePanel(UIParent, "window", "metal")
        local menu = Theme.CreatePanel(window, "panel", "borderLit")
        return pane, stripe, mark, popup, menu
    end
    local function Hidden(tex) return tex.shown == false end
    local pane, stripe, mark, popup, menu = Panes("glass")
    check("a side pane has no fill in glass", Hidden(pane.background))
    check("and no edge", pane.borderTextures and Hidden(pane.borderTextures[1]))
    check("its gold stripe is a dark cut line", stripe.color and stripe.color[1] == 0 and stripe.color[4] > 0.5)
    check("a row's gold mark keeps its gold", mark.color and mark.color[1] > 0.5)
    check("a pop-up on its own keeps its fill", not Hidden(popup.background))
    check("a menu keeps its fill", not Hidden(menu.background))
    local housePane, houseStripe = Panes("titanforged")
    check("the gold frame keeps its pane box", not Hidden(housePane.background))
    check("and its gold stripe", houseStripe.color and houseStripe.color[1] > 0.5)
end

print("")
print("a check box in glass: its groove starts after its name")
do
    -- The shared measure takes a size and words in the other addons; here
    -- it takes a label, so the name was measured as nothing and the groove
    -- sat on it. The name's own label measures it now.
    Fresh("loaded")
    local box = ns.GlassLook.CheckboxSwitch(Window(), "Show Finished", nil, true)
    local words = box.label:GetStringWidth()
    local at
    for _, anchor in ipairs(box.box.points or {}) do
        if anchor[1] == "LEFT" then at = anchor[4] end
    end
    check("the groove starts after the check box's name", type(at) == "number" and words > 0 and at >= words)
end

print("")
print("the one-time card's buttons grow for long words")
do
    -- Measured as nothing here before, they stayed 120 wide whatever the
    -- language.
    Fresh("loaded")
    local words = { ["Keep My Look"] = "Оставить мой вид", ["Try Glass"] = "Попробовать стекло" }
    ns.L = setmetatable({}, { __index = function(_, key) return words[key] or key end })
    local card = ns.GlassLook.ShowCard()
    local width = card and card.keep and card.keep:GetWidth()
    check("the card's buttons are wider than 120 for long words", type(width) == "number" and width > 120)
    if card then card:Hide() end
end

print("")
print("word shadows, lit layers and the rim light (FILE_VERSION 18)")
do
    -- Labels that keep the shadow they are given.
    local function Labels(parent)
        parent.CreateFontString = function(self)
            local label = Region(self)
            label.SetShadowColor = function(s, r, g, b, a) s.shadow = { r, g, b, a } end
            label.SetShadowOffset = function(s, x, y) s.offset = { x, y } end
            return label
        end
        return parent
    end
    Fresh("loaded")
    local Glass, Theme = ns.GlassLook, ns.Theme
    check("the shared file is version 18 or newer", Glass.FILE_VERSION >= 18)
    local window = Labels(Window())
    local label = Theme.CreateLabel(window, "normal", "text")
    check("a glass word has a soft shadow down and right",
        label.shadow and label.shadow[4] == Glass.WORD_SHADOW and label.offset
        and label.offset[1] == 1 and label.offset[2] == -1)
    local gold = Theme.CreateLabel(window, "normal", "accent")
    check("gold words have a firmer one", gold.shadow and gold.shadow[4] == Glass.WORD_SHADOW_GOLD)
    local edit = Labels(Window()):CreateFontString()
    Glass.ShadeWords(edit)
    check("words made their own way take it too", edit.shadow and edit.shadow[4] == Glass.WORD_SHADOW)

    local hasArt = Glass.HasArt
    Glass.HasArt = function() return true end
    local frame = Window()
    local back = Theme.Fill(frame, "window", 0.88)
    Glass.HasArt = hasArt
    local body = rawget(frame, "glassBody")
    check("the rim light is there, corners and runs", body and type(body.rimGlow) == "table" and #body.rimGlow > 8)

    local list = Region(frame)
    list:SetSize(300, 200)
    local well = Glass.Sink(list, { lip = false })
    check("a list sinks into the glass", well ~= nil and rawget(list, "glassWell") == well)
    check("its well is darker", well and well.color and well.color[1] == 0 and well.color[4] > 0.1)
    check("a list inside it does not sink twice", Glass.Sink(Region(list)) == nil)
    local headings = Region(frame)
    local rule = Region(headings)
    local band = Glass.Raise(headings, { to = list, foot = false, rules = { rule } })
    check("headings sit on a raised band", band ~= nil and band.color and band.color[1] == 1)
    check("the rule under the headings is put out", rule.alpha == 0)
    check("a band right on a list has no dark line of its own",
        #(rawget(headings, "glassBandPieces") or {}) == 2)
    back:SetAlpha(0.15)
    check("See-Through fades the well and the band with the glass",
        well.color and math.abs(well.color[4] - Glass.COLORS.sunk[4] * 0.15) < 1e-6
        and band.color and math.abs(band.color[4] - Glass.COLORS.raised[4] * 0.15) < 1e-6)
    back:SetAlpha(1)

    -- The well ends at the last row shown: no part row of shade under it.
    local rows = {}
    for i = 1, 3 do
        local row = Region(list)
        row:SetHeight(22)
        row.placedY = (i - 1) * 22
        rows[i] = row
    end
    list.rows = rows
    list:SetHeight(100)
    Glass.FitWell(list, 22)
    local foot
    for _, p in ipairs(well.points) do if p[1] == "BOTTOMRIGHT" then foot = p[5] end end
    check("the well ends at the last row shown", foot == (100 - 66) % 22, foot)

    -- A tab strip's line goes out while a band shows right under it.
    local strip = Region(frame)
    local base = Region(strip)
    strip.base = base
    base.GetBottom = function() return 250 end
    base.GetLeft = function() return 0 end
    base.GetRight = function() return 400 end
    local filters = Region(frame)
    local filterBand = Glass.Raise(filters, { height = 22 })
    filterBand.GetTop = function() return 250 end
    filterBand.GetLeft = function() return 10 end
    filterBand.GetRight = function() return 390 end
    Glass.strips[strip] = true
    Glass.TidyRules()
    check("the tab line is out while a band shows under it", base.alpha == 0)
    Glass.RaiseShown(filters, false)
    check("and back when the band is put out", base.alpha == 1)
    Glass.RaiseShown(filters, true)
    filters:Hide()
    check("and back when the band hides", base.alpha == 1)
    filters:Show()
    check("and out again when it shows", base.alpha == 0)
    Glass.strips[strip] = nil

    -- A list's well drawn on its parent, under words the parent shows over
    -- the list (the "working it out" line), there only while the list is.
    local page = Region(frame)
    local inner = Region(page)
    local under = Glass.Sink(inner, { host = page })
    check("a list's well can be drawn on its parent", under ~= nil and under.parent == page)
    inner:Hide()
    check("and goes with the list", under.shown == false)
    inner:Show()
    check("and comes back with it", under.shown == true)

    -- Found in review (FILE_VERSION 18): inside the one window the rim is
    -- put out, and its light must go with it.
    body:SetHosted(true)
    local lit = 0
    for _, tex in ipairs(body.rimGlow) do if tex.shown ~= false then lit = lit + 1 end end
    check("inside the one window the rim light goes out with the rim", lit == 0)
    body:SetHosted(false)

    -- A window's own SetScript drops hooks on it; the top fade and a band's
    -- tab line must still follow its size.
    local hook = rawget(_G, "hooksecurefunc")
    _G.hooksecurefunc = function(object, method, fn)
        local real = object[method]
        object[method] = function(...)
            local a, b, c = real(...)
            fn(...)
            return a, b, c
        end
    end
    local tall = Window()
    tall:SetSize(400, 600)
    Theme.Fill(tall, "window", 0.88)
    local fade = rawget(tall, "glassBody").fade
    tall:SetScript("OnSizeChanged", function() end)
    tall:SetSize(400, 60)
    check("a short window's top fade fits it after its own size script", fade and fade.height < 20,
        fade and fade.height)

    -- A list's well on its parent goes with the list's own Hide, even while
    -- the parent is hidden (no OnHide then), and moves with the list.
    local holder = Region(frame)
    local moving = Region(holder)
    moving.SetParent = function(self, p) self.parent = p end
    local placed = {}
    local function Keeps(host)
        host.CreateTexture = function(self, _, layer)
            local tex = Region(self)
            tex.layer = layer
            tex.SetParent = function(t, p) t.parent = p end
            placed[#placed + 1] = tex
            return tex
        end
        return host
    end
    Keeps(holder)
    local held = Glass.Sink(moving, { host = holder })
    moving.scripts = {}
    moving:Hide()
    check("hidden while its parent is hidden, the well goes too", held and held.shown == false)
    moving:Show()
    local other = Region(frame)
    moving:SetParent(other)
    check("moved to another frame, the well goes with it", held and held.parent == other and held.shown ~= false)
    local glassy = Region(frame)
    glassy.glassBody = { paints = {} }
    moving:SetParent(glassy)
    check("moved onto a window's own glass, the well sits on the list itself",
        held and held.parent == moving and held.shown ~= false)
    moving:SetParent(other)
    check("moved back off the glass, the well comes back under the words",
        held and held.parent == other and held.shown ~= false)
    _G.hooksecurefunc = hook

    Fresh("missing")
    Glass, Theme = ns.GlassLook, ns.Theme
    local plain = Theme.CreateLabel(Labels(Window()), "normal", "text")
    check("without glass a word keeps the house's shadow", plain.shadow == nil)
    local loose = Labels(Window()):CreateFontString()
    Glass.ShadeWords(loose)
    check("and words made their own way too", loose.shadow == nil)
    local flat = Region(Window())
    check("without glass nothing sinks or rises",
        Glass.Sink(flat) == nil and Glass.Raise(flat) == nil
        and rawget(flat, "glassWell") == nil)
end

if ns.Motion and ns.Motion.FinishAll then ns.Motion:FinishAll() end
for key in pairs(saved) do _G[key] = saved[key] end

print("")
print(string.format("%d passed, %d failed", passed, failed))
assert(failed == 0, "glass look tests failed")
