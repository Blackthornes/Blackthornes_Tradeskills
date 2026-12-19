-- The glass look is easy to read (UI/GlassLook.lua FILE_VERSION 18), outside
-- WoW. The first part is the same file in all five addons; the part after
-- "This addon's own" is each addon's.
--
-- What must hold:
--   1. Every kind of word in glass (text, muted, dim, the red and green
--      numbers, gold headings and the lighter poor, rare and epic item
--      names) is 4.5 to 1 or more against each place it sits, as drawn:
--      the body near a list's top, the lighter stripe, the row under the
--      mouse with its gold wash, the picked row with its gold glow, and a
--      fill painted at 0.95 of a see-through key (the Enchant strip); and
--      the same inside a sunk list and on a raised band (FILE_VERSION 18).
--   2. The row under the mouse still shows on the lighter stripe, and the
--      picked row's gold edge stands out from its fill. In a sunk list the
--      stripe holds 1.14 to 1 and the picked row 1.2 to 1 against both its
--      neighbours.
--   3. In glass, poor, rare and epic item names take the lighter shade on
--      labels made through Theme.CreateLabel: by the game's color set on
--      the label, in a color code and in Forever's named link colors
--      (|cnIQ3:). Icon rings keep the game's colors. With glass off
--      nothing changes.

local GLOBALS = { "ITEM_QUALITY_COLORS" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = rawget(_G, key) or false end

local passed, failed = 0, 0
local function check(label, ok, detail)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %s", label, ok and "ok" or ("WRONG " .. tostring(detail or ""))))
end

local function Load(path, ns)
    assert(loadfile(lfs_cwd .. path))("Blackthornes_Test", ns)
end

local ns = {}
Load("/UI/GlassLook.lua", ns)
Load("/UI/ItemLook.lua", ns)
local Glass = ns.GlassLook
local C, P = Glass.COLORS, Glass.PALETTE
local glassOn = true
Glass.On = function() return glassOn end

-- Colors as the game draws them: `top` at `alpha` over `under`.
local function Over(top, alpha, under)
    return {
        under[1] + (top[1] - under[1]) * alpha,
        under[2] + (top[2] - under[2]) * alpha,
        under[3] + (top[3] - under[3]) * alpha,
    }
end

local function Lin(c)
    if c <= 0.04045 then return c / 12.92 end
    return ((c + 0.055) / 1.055) ^ 2.4
end
local function Luma(c) return 0.2126 * Lin(c[1]) + 0.7152 * Lin(c[2]) + 0.0722 * Lin(c[3]) end
local function Ratio(a, b)
    local la, lb = Luma(a), Luma(b)
    if la < lb then la, lb = lb, la end
    return (la + 0.05) / (lb + 0.05)
end
local function Rgb(r, g, b) return { r / 255, g / 255, b / 255 } end

print("")
print("every word passes 4.5 to 1 where it sits")
do
    -- The body near a list's top: 15% of the way from its middle to its
    -- lighter top, over a mid grey world. With the picked row's fill and
    -- glow on it this comes to the color measured behind the names of a
    -- picked top row in the test game (#3B3524, listed below too).
    local world = { 0.5, 0.5, 0.5 }
    local mid = {}
    for i = 1, 3 do mid[i] = C.bodyMid[i] + (C.bodyTop[i] - C.bodyMid[i]) * 0.15 end
    local body = Over(mid, C.bigMidAlpha, world)
    local stripe = Over(P.glassAlt, P.glassAlt[4], body)
    local hover = Over(P.glassHover, P.glassHover[4], stripe)
    local washed = Over(P.accent, Glass.HOVER_WASH, hover)
    local picked = Over(P.glassActive, P.glassActive[4], body)
    local glow = Over(P.accent, 0.08, picked)
    local enchant = Over(P.glassAlt, P.glassAlt[4] * 0.95, body)
    local places = {
        { "the body", body },
        { "the lighter stripe", stripe },
        { "the row under the mouse, at its gold wash", washed },
        { "the picked row, at its gold glow", glow },
        -- Measured behind the names of a picked top row in the test game.
        { "the picked top row as measured", Rgb(0x3B, 0x35, 0x24) },
        { "a fill at 0.95 of the stripe (the Enchant strip)", enchant },
    }
    local words = {
        { "text", P.text }, { "muted", P.muted }, { "dim", P.dim },
        { "loss", P.loss }, { "profit", P.profit }, { "heading", P.heading },
        { "poor item names", Glass.QUALITY[0] }, { "rare item names", Glass.QUALITY[3] },
        { "epic item names", Glass.QUALITY[4] },
    }
    for _, word in ipairs(words) do
        local worst, where = math.huge, nil
        for _, place in ipairs(places) do
            local ratio = Ratio(word[2], place[2])
            if ratio < worst then worst, where = ratio, place[1] end
        end
        check(("%s: %.2f at worst (%s)"):format(word[1], worst, where), worst >= 4.5, worst)
    end

    check("the row under the mouse shows on the lighter stripe", Ratio(hover, stripe) >= 1.05,
        Ratio(hover, stripe))
    check("the stripe stands apart from the body", Ratio(stripe, body) >= 1.1, Ratio(stripe, body))
    check("the picked row's gold edge stands out from its fill", Ratio(P.accentHi, glow) >= 3, Ratio(P.accentHi, glow))
    check("the hover is one near-solid shade", P.glassHover[4] >= 0.9 and P.rowHover[4] >= 0.9)

    -- A sunk list (FILE_VERSION 18): its rows sit a step darker, under the
    -- soft shadow inside its top edge; a raised band over the body is a
    -- step lighter.
    local well = Over(C.sunk, C.sunk[4], body)
    local shaded = Over(C.sunkShadow, C.sunkShadow[4] * 0.5, well)
    local wellStripe = Over(C.sunkAlt, C.sunkAlt[4], well)
    local wellHover = Over(C.sunkHover, C.sunkHover[4], wellStripe)
    local wellWashed = Over(P.accent, Glass.HOVER_WASH, wellHover)
    local wellPicked = Over(P.accent, 0.08, Over(C.sunkActive, C.sunkActive[4], well))
    local band = Over(C.raised, C.raised[4], body)
    local sunkPlaces = {
        { "a sunk list", well },
        { "a sunk list's top, under half its shadow", shaded },
        { "a sunk list's lighter stripe", wellStripe },
        { "a sunk list's row under the mouse", wellWashed },
        { "a sunk list's picked row", wellPicked },
        { "a raised band", band },
    }
    for _, word in ipairs(words) do
        local worst, where = math.huge, nil
        for _, place in ipairs(sunkPlaces) do
            local ratio = Ratio(word[2], place[2])
            if ratio < worst then worst, where = ratio, place[1] end
        end
        check(("%s in a sunk list or on a band: %.2f at worst (%s)"):format(word[1], worst, where),
            worst >= 4.5, worst)
    end
    check("a sunk list's stripe stands apart from its rows", Ratio(wellStripe, well) >= 1.14,
        Ratio(wellStripe, well))
    check("a sunk list's row under the mouse shows on its stripe", Ratio(wellHover, wellStripe) >= 1.05,
        Ratio(wellHover, wellStripe))
    local nearest = math.min(Ratio(wellPicked, well), Ratio(wellPicked, wellStripe))
    check(("a sunk list's picked row stands apart from both neighbours: %.3f"):format(nearest),
        nearest >= 1.2, nearest)
    check("a sunk list's picked row's gold edge stands out", Ratio(P.accentHi, wellPicked) >= 3,
        Ratio(P.accentHi, wellPicked))
    check("a sunk list is darker than the body, a band lighter",
        Luma(well) < Luma(body) and Luma(band) > Luma(body))
end

print("")
print("lighter poor, rare and epic names in glass")
do
    _G.ITEM_QUALITY_COLORS = {
        [0] = { r = 0.62, g = 0.62, b = 0.62 }, [1] = { r = 1, g = 1, b = 1 },
        [2] = { r = 0.12, g = 1, b = 0 }, [3] = { r = 0, g = 0.44, b = 0.87 },
        [4] = { r = 0.64, g = 0.21, b = 0.93 },
    }
    glassOn = true
    local r, g, b = Glass.QualityColor(3, 0, 0.44, 0.87)
    check("rare takes the lighter blue", math.abs(r - 85 / 255) < 1e-6 and math.abs(b - 1) < 1e-6)
    r, g, b = Glass.QualityColor(2, 0.12, 1, 0)
    check("green keeps the game's", r == 0.12 and g == 1 and b == 0)
    r = Glass.QualityColor(nil, 0.3, 0.3, 0.3)
    check("no quality keeps what it was given", r == 0.3)
    r, g, b = Glass.LiftColor(0.64, 0.21, 0.93)
    check("the game's purple alone is known and lifted", math.abs(r - 196 / 255) < 1e-6)
    local real = _G.ITEM_QUALITY_COLORS
    _G.ITEM_QUALITY_COLORS = { [3] = { r = 1, g = 1, b = 1 } }
    r = Glass.LiftColor(0, 0.44, 0.87)
    check("the game's blue is known even when the game's table says otherwise", math.abs(r - 85 / 255) < 1e-6, r)
    _G.ITEM_QUALITY_COLORS = real
    r = ns.ItemLook.Color(3)
    check("icon rings keep the game's blue", r == 0, r)
    -- Links in Forever's shape: the color by name (|cnIQ3:), an empty old
    -- suffix field, the suffix a bonus ID; and links with a color code.
    local link = "|cnIQ3:|Hitem:15012::::::::18:1485:::1:12722|h[Blue Thing]|h|r and "
        .. "|cnIQ4:|Hitem:19019::::::::60:::::|h[Purple]|h|r |cnIQ2:|Hitem:2589::::::::12:::::|h[Green]|h|r "
        .. "|cnIQ0:|Hitem:3300::::::::12:::::|h[Junk]|h|r "
        .. "|cff0070dd|Hitem:15012::::::::18:1485:::1:12722|h[Blue Code]|h|r |cff1eff00green|r"
    local lifted = Glass.LiftText(link)
    check("a link that names rare is lifted", lifted:find("|cff55a4ff|Hitem:15012", 1, true) ~= nil, lifted)
    check("a link that names epic is lifted", lifted:find("|cffc488ff|Hitem:19019", 1, true) ~= nil, lifted)
    check("a link that names poor is lifted", lifted:find("|cffa8a8a8|Hitem:3300", 1, true) ~= nil, lifted)
    check("a link that names green stays", lifted:find("|cnIQ2:|Hitem:2589", 1, true) ~= nil, lifted)
    check("a link with the rare code is lifted", lifted:find("|cff55a4ff|Hitem:15012::::::::18:1485:::1:12722|h[Blue Code]", 1, true) ~= nil, lifted)
    check("a green code stays", lifted:find("|cff1eff00green", 1, true) ~= nil, lifted)
    check("words with no code come back as they were", Glass.LiftText("Plain") == "Plain")
    check("a number comes back as it was", Glass.LiftText(12) == 12)
    local greys = "Linen Cloth |cff857c68x12|r |cff9b927cfrom a chest|r |cff7a715e/|r"
    local lit = Glass.LiftText(greys)
    check("our muted grey codes take the glass muted", lit:find("|cffbeb7aax12", 1, true) ~= nil
        and lit:find("|cffbeb7aafrom", 1, true) ~= nil, lit)
    check("the dim grey code takes the glass dim", lit:find("|cffa49e93/", 1, true) ~= nil, lit)
    local function Hex(c)
        return ("%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
            math.floor(c[3] * 255 + 0.5))
    end
    check("the grey codes are the palette's muted and dim", Glass.GREY_CODE["857c68"] == Hex(P.muted)
        and Glass.GREY_CODE["9b927c"] == Hex(P.muted) and Glass.GREY_CODE["7a715e"] == Hex(P.dim))

    local label = { SetText = function(self, text) self.text = text end, GetText = function(self) return self.text end }
    Glass.LiftLabel(label)
    label:SetText("|cff9d9d9dJunk|r")
    check("a label made in glass lifts a code set on it", label.text == "|cffa8a8a8Junk|r", label.text)
    check("and GetText answers with the words as given", label:GetText() == "|cff9d9d9dJunk|r", label:GetText())
    label:SetText("Plain")
    check("plain words read back as they were", label:GetText() == "Plain")
    label:SetText("|cff9d9d9dJunk|r")
    label.text = "Changed another way"
    check("words changed another way read back as the label has them", label:GetText() == "Changed another way")

    local function FakeLabel()
        return {
            SetText = function(self, text) self.text = text end, GetText = function(self) return self.text end,
            SetTextColor = function(self, r, g, b, a) self.color = { r, g, b, a } end,
            GetTextColor = function(self) local c = self.color or {} return c[1], c[2], c[3], c[4] end,
        }
    end
    local named = Glass.LiftLabel(FakeLabel())
    named:SetTextColor(0, 0.44, 0.87)
    check("a label given the game's blue shows the lighter blue", math.abs(named.color[1] - 85 / 255) < 1e-6, named.color[1])
    local gr, gg, gb = named:GetTextColor()
    check("and GetTextColor answers the blue it was given", gr == 0 and gg == 0.44 and gb == 0.87, gr)
    named:SetTextColor(0.9, 0.9, 0.9, 1)
    check("any other color is set as given", named.color[1] == 0.9 and named.color[4] == 1)
    check("and reads back as given", (named:GetTextColor()) == 0.9)

    -- Theme.CreateLabel hands out lifted labels in glass only.
    local made = {}
    local tns = { Theme = { CreateLabel = function() local l = FakeLabel() made[#made + 1] = l return l end } }
    local okLoad, why = pcall(Load, "/UI/GlassLook.lua", tns)
    check("the glass file loads over a bare Theme", okLoad, why)
    if okLoad then
        tns.GlassLook.On = function() return glassOn end
        local inGlass = tns.Theme.CreateLabel()
        inGlass:SetText("|cnIQ4:|Hitem:19019::::::::60:::::|h[Purple]|h|r")
        check("a label made in glass lifts a link set on it", inGlass.text:find("|cffc488ff", 1, true) ~= nil, inGlass.text)
        inGlass:SetTextColor(0.64, 0.21, 0.93)
        check("and the game's purple set on it", math.abs(inGlass.color[1] - 196 / 255) < 1e-6, inGlass.color[1])
        glassOn = false
        local plain = tns.Theme.CreateLabel()
        plain:SetText("|cnIQ4:x|r")
        plain:SetTextColor(0.64, 0.21, 0.93)
        check("a label made outside glass is left alone", plain.text == "|cnIQ4:x|r" and plain.color[1] == 0.64)
        glassOn = true
    end

    glassOn = false
    r = Glass.QualityColor(3, 0, 0.44, 0.87)
    check("with glass off rare keeps the game's blue", r == 0)
    check("with glass off a link is not changed", Glass.LiftText(link) == link)
    check("with glass off grey codes are not changed", Glass.LiftText(greys) == greys)
    r = ns.ItemLook.Color(4)
    check("with glass off ItemLook keeps the game's purple", r == 0.64)
    label:SetText("|cff9d9d9dJunk|r")
    check("with glass off a label keeps the code", label.text == "|cff9d9d9dJunk|r", label.text)
    glassOn = true
end

-- This addon's own --------------------------------------------------------------

print("")
print("Tradeskills: the row under the mouse in a list")
do
    for _, key in ipairs({ "CreateFrame", "UIParent", "GameTooltip", "C_Timer", "GetTime" }) do
        if saved[key] == nil then saved[key] = rawget(_G, key) or false end
    end
    local function noop() end
    local function NewFrame()
        local f = { scripts = {}, shown = true, text = "", height = 0, width = 0, alpha = 1, mouse = false }
        setmetatable(f, { __index = function(_, k)
            if type(k) == "string" and k:match("^%u") then return noop end
        end })
        f.SetScript = function(self, n, fn) self.scripts[n] = fn end
        f.GetScript = function(self, n) return self.scripts[n] end
        f.HookScript = function(self, n, fn)
            local old = self.scripts[n]
            self.scripts[n] = function(...) if old then old(...) end fn(...) end
        end
        f.Show = function(self) self.shown = true end
        f.Hide = function(self) self.shown = false end
        f.SetShown = function(self, v) self.shown = v and true or false end
        f.IsShown = function(self) return self.shown end
        f.IsVisible = function(self) return self.shown end
        f.SetAlpha = function(self, a) self.alpha = a end
        f.GetAlpha = function(self) return self.alpha end
        f.SetText = function(self, t) self.text = t end
        f.GetText = function(self) return self.text end
        f.SetHeight = function(self, h) self.height = h end
        f.GetHeight = function(self) return self.height end
        f.SetWidth = function(self, w) self.width = w end
        f.GetWidth = function(self) return self.width end
        f.GetStringWidth = function(self) return #tostring(self.text or "") * 6 end
        f.CreateTexture = function() return NewFrame() end
        f.CreateFontString = function() return NewFrame() end
        f.SetMinMaxValues = function(self, a, b) self.minv, self.maxv = a, b end
        f.GetMinMaxValues = function(self) return self.minv or 0, self.maxv or 0 end
        f.SetValue = function(self, v) self.value = v end
        f.GetValue = function(self) return self.value or 0 end
        f.IsMouseOver = function(self) return self.mouse end
        return f
    end
    _G.CreateFrame = function() return NewFrame() end
    _G.UIParent = NewFrame()
    _G.GameTooltip = NewFrame()
    _G.C_Timer = { After = noop, NewTicker = function() return { Cancel = noop } end }
    _G.GetTime = function() return 1000 end

    local washes = {}
    local glass = true
    local Theme = {
        FONT = "font",
        sizes = { tiny = 10, small = 11, normal = 12, large = 14, title = 16 },
        FitText = function(label, texts) label:SetText(texts[1]); return texts[1] end,
        TextWidth = function() return 40 end,
        Fill = function() return NewFrame() end,
        Unpack = function() return 1, 1, 1, 1 end,
        Border = noop, SetBorderColor = noop, TopSheen = noop, AddGameOutline = noop,
        Halo = noop, SetHalo = noop, HeaderGlow = noop, SetGradientAlpha = noop,
        GlowBand = function() return NewFrame() end,
        AccentStripe = function() return NewFrame() end,
        CreatePanel = function() return NewFrame() end,
        CreateLabel = function() return NewFrame() end,
        CreateDivider = function() return NewFrame() end,
        CreateItemIcon = function() return NewFrame() end,
        SetItemIcon = noop,
        SetRowName = function(label, text) label:SetText(text) end,
        CreateHeading = function() local h = NewFrame(); h.rule = NewFrame(); return h end,
        ProfitColor = function() return 1, 1, 1, 1 end,
        Glass = function() return glass end,
        LightGradient = function(texture, _, key, strength, _, value)
            washes[texture] = { key = key, strength = strength, value = value }
        end,
    }
    local tns = { GlassLook = Glass, Theme = Theme, db = {} }
    tns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
    tns.NewModule = function(name) local m = {}; tns[name] = m; return m end
    tns.RegisterCommand, tns.RegisterEvent = noop, noop
    tns.Print, tns.PrintRaw, tns.Debug, tns.Warn = noop, noop, noop, noop
    tns.Config = { Get = function() return nil end, Set = noop }
    assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", tns)
    assert(loadfile(lfs_cwd .. "/UI/Widgets.lua"))("Blackthornes_TS", tns)
    local Motion = tns.Motion

    local picked
    local list = tns.Widgets.CreateScrollList(NewFrame(), {
        rowHeight = 20,
        isSelected = function(entry) return entry == picked end,
    })
    list.height = 200
    list.GetHeight = function(self) return self.height end
    local data = {}
    for i = 1, 5 do data[i] = { id = i } end
    list:SetData(data)
    local row = list.rows[1]
    check("the first row is drawn", row ~= nil and row.data == data[1])

    -- The mouse comes onto a row that is not picked.
    row.mouse = true
    row.scripts.OnEnter(row)
    if Motion and Motion.FinishAll then Motion:FinishAll() end
    Motion:SetValue(row, "hover", 1)
    row.lightUp(1)
    check("a row under the mouse lights", row.highlight.alpha == 1, row.highlight.alpha)
    check("its gold wash is half as strong in glass", washes[row.hoverWash] and washes[row.hoverWash].strength == 0.05,
        washes[row.hoverWash] and washes[row.hoverWash].strength)

    -- Picked with the mouse still on it: the list draws again.
    picked = data[1]
    list:Refresh()
    check("a row picked under the mouse drops the hover light", row.highlight.alpha == 0, row.highlight.alpha)
    check("and its glow", washes[row.edgeGlow] and washes[row.edgeGlow].value == 0)
    check("and its wash", washes[row.hoverWash] and washes[row.hoverWash].value == 0)

    -- Let go with the mouse still on it: the light comes back.
    picked = nil
    list:Refresh()
    check("let go under the mouse it lights again", row.highlight.alpha == 1, row.highlight.alpha)

    -- The house look keeps its own hover.
    glass = false
    picked = data[1]
    list:Refresh()
    row.lightUp(1)
    check("outside glass a picked row still lights", row.highlight.alpha == 1, row.highlight.alpha)
    check("outside glass the wash keeps 0.10", washes[row.hoverWash].strength == 0.10)
    glass = true

    -- Util's quality colors also feed game tooltips and chat, so they keep
    -- the game's; our labels lift the color as it is set on them.
    local r = tns.Util.GetQualityColor(3)
    check("Util keeps the game's rare blue in glass", r == 0, r)
end

for key, value in pairs(saved) do
    if value == false then _G[key] = nil else _G[key] = value end
end

print("")
print(("%d passed, %d failed"):format(passed, failed))
assert(failed == 0, "easy to read checks failed")
