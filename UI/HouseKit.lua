-- Blackthornes -- UI/HouseKit.lua
-- Small pieces every Blackthornes window shares (the owner said build
-- them all, 2026-10-29, from the unified look's mockups):
--
--   * View tabs: small tabs that sit on top of a list, one a view
--     (Tradeskills' My Crafts / Your Time, Farmer's This Session / Overall).
--     Unpicked tabs are dark gold metal with a gold label; the picked one
--     opens into the list below, dark glass with a bright gold top edge.
--     Each is as wide as its words, so German fits; never wrapped or cut.
--   * Chips: the house filter chip, for "which kinds" on a filter row.
--   * The empty block: the addon's emblem faint, one short line, and a gold
--     button when there is a next step ("Clear Search", "Show All").
--   * Panel gems: the gold fold gem and red close gem for panels that stay
--     up while you play (Farmer's Kills & Loot, Equipment's Upgrade Hunts).
--   * Gem marks (2026-12-21): the bar, ring and padlock drawn on the small
--     round gems, one file a mark (tools/make_gem_marks.py), and the
--     See-Through button's ring and gold half.
--
-- The same file in all five addons (a fix to it belongs in all five). It
-- reads only the shared parts of each addon's Theme (Fill, Border,
-- CreateLabel, Unpack) and sets Widgets.CreateViewTabs, Widgets.CreateEmpty
-- and, where the addon has none of its own, Widgets.CreateChip.

local ADDON, ns = ...

local HouseKit = {}
ns.HouseKit = HouseKit

local EMBLEM = ([[Interface\AddOns\%s\Media\Frame\Emblem.tga]]):format(ADDON)

local function Theme() return ns.Theme end

local function Color(key, alpha)
    local theme = Theme()
    if theme and theme.Unpack then
        local ok, r, g, b, a = pcall(theme.Unpack, key, alpha)
        if ok and r then return r, g, b, a or alpha or 1 end
    end
    return 0.8, 0.65, 0.3, alpha or 1
end

local function Fill(frame, key, alpha, layer)
    local tex = frame:CreateTexture(nil, layer or "BACKGROUND")
    tex:SetAllPoints()
    tex:SetColorTexture(Color(key, alpha))
    return tex
end

local function Label(parent, size, key, justify)
    local theme = Theme()
    if theme and theme.CreateLabel then return theme.CreateLabel(parent, size, key, justify) end
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if justify and label.SetJustifyH then label:SetJustifyH(justify) end
    return label
end

-- How wide `text` is in `label`'s font, measured, never guessed by eye.
local function Measure(label, text)
    label:SetText(text or "")
    local ok, width = pcall(label.GetStringWidth, label)
    if ok and type(width) == "number" and width > 0 then return width end
    return #(text or "") * 6
end
HouseKit.Measure = Measure

--------------------------------------------------------------------------------
-- View tabs
--------------------------------------------------------------------------------

HouseKit.TAB_HEIGHT = 22
HouseKit.TAB_PAD = 12
HouseKit.TAB_GAP = 3

local function PaintTab(tab, picked, hover)
    if picked then
        tab.fill:SetColorTexture(Color("glassActive"))
        tab.top:SetColorTexture(Color("accentHi"))
        tab.top:Show()
        tab.label:SetTextColor(Color("accentHi"))
    else
        tab.fill:SetColorTexture(Color(hover and "glassHover" or "metal", hover and 1 or 0.55))
        tab.top:Hide()
        tab.label:SetTextColor(Color(hover and "accentHi" or "accent"))
    end
end

--- Small tabs for a tab's views. `tabs` is a list of { key, text };
--- `onSelect(key)` runs when one is clicked. Returns the strip, whose
--- :Select(key, silent), :SetTabShown(key, shown), :SetTabText(key, text)
--- and .selected are what callers use.
function HouseKit.CreateViewTabs(parent, tabs, onSelect, opts)
    opts = opts or {}
    local strip = CreateFrame("Frame", nil, parent)
    strip:SetHeight(opts.height or HouseKit.TAB_HEIGHT)
    strip.tabs, strip.byKey, strip.selected = {}, {}, nil

    -- A fine gold line along the bottom, the list's top edge.
    strip.base = strip:CreateTexture(nil, "BORDER")
    strip.base:SetPoint("BOTTOMLEFT")
    strip.base:SetPoint("BOTTOMRIGHT")
    strip.base:SetHeight(1)
    strip.base:SetColorTexture(Color("accent", 0.55))

    local function Layout()
        local x = 0
        for _, tab in ipairs(strip.tabs) do
            if tab.hidden then
                tab:Hide()
            else
                tab:ClearAllPoints()
                tab:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", x, 0)
                tab:SetWidth(tab.wide)
                tab:Show()
                x = x + tab.wide + HouseKit.TAB_GAP
            end
        end
        strip.used = math.max(0, x - HouseKit.TAB_GAP)
        if not opts.width then strip:SetWidth(math.max(strip.used, 1)) end
    end
    strip.Layout = Layout

    for _, spec in ipairs(tabs) do
        local tab = CreateFrame("Button", nil, strip)
        tab:SetHeight(opts.height or HouseKit.TAB_HEIGHT)
        tab.key = spec.key
        tab.fill = Fill(tab, "metal", 0.55)
        local theme = Theme()
        if theme and theme.Border then pcall(theme.Border, tab, "metal", 0.8) end
        tab.top = tab:CreateTexture(nil, "ARTWORK")
        tab.top:SetPoint("TOPLEFT")
        tab.top:SetPoint("TOPRIGHT")
        tab.top:SetHeight(2)
        tab.label = Label(tab, opts.size or "small", "accent", "CENTER")
        tab.label:SetPoint("CENTER", 0, 0)
        if tab.label.SetWordWrap then tab.label:SetWordWrap(false) end
        tab.wide = math.ceil(Measure(tab.label, spec.text) + HouseKit.TAB_PAD * 2)
        tab:SetScript("OnClick", function(self) strip:Select(self.key) end)
        tab:SetScript("OnEnter", function(self) PaintTab(self, strip.selected == self.key, true) end)
        tab:SetScript("OnLeave", function(self) PaintTab(self, strip.selected == self.key, false) end)
        PaintTab(tab, false, false)
        strip.tabs[#strip.tabs + 1] = tab
        strip.byKey[spec.key] = tab
    end
    if opts.width then strip:SetWidth(opts.width) end

    function strip:Select(key, silent)
        if not self.byKey[key] then return end
        local changed = self.selected ~= key
        self.selected = key
        for _, tab in ipairs(self.tabs) do PaintTab(tab, tab.key == key, false) end
        if changed and not silent and onSelect then onSelect(key) end
    end
    function strip:SetTabShown(key, shown)
        local tab = self.byKey[key]
        if not tab then return end
        tab.hidden = not shown
        Layout()
    end
    function strip:SetTabText(key, text)
        local tab = self.byKey[key]
        if not tab then return end
        tab.wide = math.ceil(Measure(tab.label, text) + HouseKit.TAB_PAD * 2)
        Layout()
    end
    function strip:Keys()
        local keys = {}
        for _, tab in ipairs(self.tabs) do keys[#keys + 1] = tab.key end
        return keys
    end

    Layout()
    if opts.selected then strip:Select(opts.selected, true) end
    return strip
end

--------------------------------------------------------------------------------
-- Chips
--------------------------------------------------------------------------------

local function PaintChip(chip, hover)
    local on = chip.selectedOn
    chip.fill:SetColorTexture(Color(on and "glassActive" or (hover and "glassHover" or "glass")))
    chip.under:SetShown(on and true or false)
    chip.label:SetTextColor(Color(on and "accentHi" or (hover and "text" or "muted")))
end

--- A house filter chip, sized to its words. :SetSelected(on) lights it.
function HouseKit.CreateChip(parent, text, onClick, opts)
    opts = opts or {}
    local chip = CreateFrame("Button", nil, parent)
    chip:SetHeight(opts.height or 18)
    chip.fill = Fill(chip, "glass")
    local theme = Theme()
    if theme and theme.Border then pcall(theme.Border, chip, "metal", 0.7) end
    chip.under = chip:CreateTexture(nil, "ARTWORK")
    chip.under:SetPoint("BOTTOMLEFT", 3, 1)
    chip.under:SetPoint("BOTTOMRIGHT", -3, 1)
    chip.under:SetHeight(1)
    chip.under:SetColorTexture(Color("accent"))
    chip.label = Label(chip, "tiny", "muted", "CENTER")
    chip.label:SetPoint("CENTER")
    chip:SetWidth(math.max(34, math.ceil(Measure(chip.label, text) + 16)))
    function chip:SetSelected(on)
        self.selectedOn = on and true or false
        PaintChip(self, false)
    end
    function chip:IsSelected() return self.selectedOn == true end
    function chip:SetText(value)
        self:SetWidth(math.max(34, math.ceil(Measure(self.label, value) + 16)))
    end
    chip:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    chip:SetScript("OnEnter", function(self) PaintChip(self, true) end)
    chip:SetScript("OnLeave", function(self) PaintChip(self, false) end)
    chip:SetSelected(opts.selected)
    return chip
end

--- Lay chips in a row from `anchor`'s right (or `x` in from its left),
--- `gap` apart. Returns the x past the last.
function HouseKit.RowOfChips(chips, anchor, x, gap)
    gap = gap or 4
    x = x or 0
    for _, chip in ipairs(chips) do
        chip:ClearAllPoints()
        chip:SetPoint("LEFT", anchor, "LEFT", x, 0)
        local ok, width = pcall(chip.GetWidth, chip)
        x = x + ((ok and type(width) == "number") and width or 34) + gap
    end
    return x
end

--------------------------------------------------------------------------------
-- The empty block
--------------------------------------------------------------------------------

--- The block an empty list shows: the emblem faint, one line, and an
--- optional gold button. :Set(text, buttonText, onClick) fills it; a nil
--- buttonText hides the button.
function HouseKit.CreateEmpty(parent, opts)
    opts = opts or {}
    local block = CreateFrame("Frame", nil, parent)
    block:SetSize(opts.width or 320, 110)
    block.emblem = block:CreateTexture(nil, "ARTWORK")
    block.emblem:SetSize(44, 44)
    block.emblem:SetPoint("TOP", 0, 0)
    pcall(block.emblem.SetTexture, block.emblem, EMBLEM)
    block.emblem:SetAlpha(0.22)
    block.text = Label(block, "normal", "muted", "CENTER")
    block.text:SetPoint("TOP", block.emblem, "BOTTOM", 0, -8)
    block.text:SetWidth(opts.width or 320)
    if block.text.SetWordWrap then block.text:SetWordWrap(true) end

    local function MakeButton()
        if rawget(block, "button") then return rawget(block, "button") end
        local Widgets = ns.Widgets
        if Widgets and Widgets.CreateButton then
            block.button = Widgets.CreateButton(block, " ", function()
                local run = rawget(block, "onClick")
                if run then run() end
            end, { primary = true, height = 22, width = 120 })
        end
        local button = rawget(block, "button")
        if button then button:SetPoint("TOP", block.text, "BOTTOM", 0, -10) end
        return button
    end

    function block:Set(text, buttonText, onClick)
        self.text:SetText(text or "")
        self.onClick = onClick
        if buttonText then
            local button = MakeButton()
            if button then
                if button.SetText then button:SetText(buttonText) end
                local width = Measure(self.text, buttonText) + 32
                self.text:SetText(text or "")
                if button.SetWidth then button:SetWidth(math.max(110, math.ceil(width))) end
                button:Show()
            end
        elseif rawget(self, "button") then
            rawget(self, "button"):Hide()
        end
    end
    -- The old empty lines answered SetText; so does the block.
    function block:SetText(text) self:Set(text) end
    function block:GetText() return self.text:GetText() end
    return block
end

--------------------------------------------------------------------------------
-- Panel gems
--------------------------------------------------------------------------------

local MEDIA = ([[Interface\AddOns\%s\Media\Frame\]]):format(ADDON)
HouseKit.PANEL_GEM = 16

local function Text(key)
    local L = ns.L
    return L and L[key] or key
end

--------------------------------------------------------------------------------
-- Gem marks
--------------------------------------------------------------------------------

-- Each mark is white and spans the whole gem, drawn on a grid of 24
-- squares with one stroke the close X's weight and round ends, so the game
-- lays it over the gem and tints it: the gem's own ink in the house look,
-- the close X's white in the glass look.

--- Does the client have this file of Media/Frame? Asked once a file; a
--- client that cannot say is taken at its word. A file added since the game
--- started is missing until a full restart, and the caller then draws the
--- mark it drew before.
local known = {}
local tester
function HouseKit.HasArt(name)
    if known[name] ~= nil then return known[name] end
    local found = true
    pcall(function()
        tester = tester or CreateFrame("Frame")
        local texture = tester:CreateTexture()
        if texture:SetTexture(MEDIA .. name) == false then found = false return end
        if type(texture.GetTextureFileID) == "function" then
            local id = texture:GetTextureFileID()
            if id == nil or id == 0 then found = false end
        end
        texture:SetTexture(nil)
    end)
    known[name] = found
    return found
end

--- Mark `button` with Media/Frame/<name> over its whole face, in r, g, b.
--- nil when the client lacks the file.
function HouseKit.Mark(button, name, r, g, b)
    if not HouseKit.HasArt(name) then return nil end
    local mark = button:CreateTexture(nil, "OVERLAY", nil, 2)
    pcall(mark.SetTexture, mark, MEDIA .. name)
    mark:SetAllPoints(button)
    if mark.SetVertexColor then pcall(mark.SetVertexColor, mark, r, g, b, 1) end
    return mark
end

--- Stand a mark on its end: the fold bar turned into the plus's upright.
function HouseKit.Upright(mark)
    if mark then mark:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0) end
    return mark
end

-- The dark ink of the gold gems' marks.
local GEM_INK = { 0.12, 0.08, 0.03 }

--- The See-Through button (Farmer's panels, Tradeskills' Goblin Gold, the
--- Pets shard bar): a dark disc `size` across with a gold `half`. With the
--- ring's art the ring goes over the disc in the close X's white and the
--- half sits inside it, shown only while on (HouseKit.PaintSee). Without
--- it the button keeps its old half, always shown.
---
--- opts.gem (a button that sits beside the gold lock and fold gems: Farmer's
--- panels, Goblin Gold) makes it a gold gem like them in the house look,
--- its ring and half in their dark ink, and lit under the mouse by
--- `round.Light` as theirs are. The glass look draws its own gem and
--- quiets these (Glass.RestyleRound), so they are not made while it is on.
function HouseKit.SeeMark(round, size, opts)
    local gem = type(opts) == "table" and opts.gem and not HouseKit.GlassOn()
        and HouseKit.HasArt("FoldGem") and HouseKit.HasArt("MarkRing")
    local r, g, b = Color("text")
    if gem then r, g, b = GEM_INK[1], GEM_INK[2], GEM_INK[3] end
    local ring = HouseKit.Mark(round, "MarkRing", r, g, b)
    if not ring then return nil end
    round.seeRing = ring
    local half = rawget(round, "half")
    if half then
        half:ClearAllPoints()
        half:SetPoint("RIGHT", round, "CENTER", 0, 0)
        half:SetSize(size * 4.4 / 24, size * 8.8 / 24)
    end
    if gem then
        local glow = round:CreateTexture(nil, "BACKGROUND")
        pcall(glow.SetTexture, glow, MEDIA .. "Glow")
        glow:SetPoint("CENTER")
        glow:SetSize(size * 2.2, size * 2.2)
        if glow.SetVertexColor then pcall(glow.SetVertexColor, glow, Color("accent")) end
        if glow.SetBlendMode then pcall(glow.SetBlendMode, glow, "ADD") end
        local face = round:CreateTexture(nil, "ARTWORK", nil, 3)
        pcall(face.SetTexture, face, MEDIA .. "FoldGem")
        face:SetAllPoints(round)
        local lit = round:CreateTexture(nil, "ARTWORK", nil, 4)
        pcall(lit.SetTexture, lit, MEDIA .. "FoldGem")
        lit:SetAllPoints(round)
        if lit.SetBlendMode then pcall(lit.SetBlendMode, lit, "ADD") end
        -- The half in the ring's own ink reaches under the ring, or a light
        -- line shows between the two.
        if half then
            pcall(half.SetDrawLayer, half, "ARTWORK", 5)
            half:SetSize(size * 5 / 24, size * 10 / 24)
        end
        -- The dark disc stays, unseen under the gem.
        for _, key in ipairs({ "back", "face" }) do
            local part = rawget(round, key)
            if part and part.SetAlpha then part:SetAlpha(0) end
        end
        round.seeGem = { glow = glow, face = face, lit = lit }
        function round.Light(p)
            if rawget(round, "glassGem") then return end
            glow:SetAlpha(0.25 + 0.55 * p)
            lit:SetAlpha(0.45 * p)
        end
        round.Light(0)
    end
    return ring
end

--- Is the glass look on? Asked of UI/GlassLook.lua, which loads after this
--- file; false before it has decided or without it.
function HouseKit.GlassOn()
    local glass = ns.GlassLook
    if type(glass) ~= "table" or type(glass.On) ~= "function" then return false end
    local ok, on = pcall(glass.On)
    return ok and on == true
end

--- Light a See-Through button under the mouse: the gold gem's own light,
--- or the dark disc's rim in gold.
function HouseKit.LightSee(round, on)
    if type(round) ~= "table" then return end
    local light = rawget(round, "Light")
    if rawget(round, "seeGem") and type(light) == "function" then
        light(on and 1 or 0)
        return
    end
    local back = rawget(round, "back")
    if back and back.SetVertexColor then back:SetVertexColor(Color(on and "accent" or "border")) end
end

--- Paint a See-Through button: an empty ring while off, its left half
--- filled in gold while on (on the gold gem, in its dark ink). The old
--- half brightens instead.
function HouseKit.PaintSee(round, on)
    local half = type(round) == "table" and rawget(round, "half")
    if not half then return end
    if rawget(round, "seeRing") then
        half:SetShown(on and true or false)
        if rawget(round, "seeGem") and not rawget(round, "glassGem") then
            half:SetVertexColor(GEM_INK[1], GEM_INK[2], GEM_INK[3], 1)
        else
            half:SetVertexColor(Color("accent"))
        end
        half:SetAlpha(1)
    else
        half:SetVertexColor(Color(on and "accentHi" or "accent"))
        half:SetAlpha(on and 1 or 0.75)
    end
end

--------------------------------------------------------------------------------
-- Small marks: open and shut, more and less, take away, search, better gear
--------------------------------------------------------------------------------

-- One size for the marks that stand where a letter did: the fold bar is 8
-- across in a box of 14.
HouseKit.SMALL_MARK = 14

local function SmallMark(parent, name, at)
    local mark = parent:CreateTexture(nil, "OVERLAY", nil, 2)
    pcall(mark.SetTexture, mark, MEDIA .. name)
    mark:SetSize(HouseKit.SMALL_MARK, HouseKit.SMALL_MARK)
    mark:SetPoint("CENTER", at, "CENTER", 0, 0)
    return mark
end

--- Open and shut, for a heading or row that folds: the bar, and the bar
--- stood on its end across it while folded. A frame that takes no clicks;
--- show, hide and place it like any other. mark:SetFolded(folded) draws the
--- state, mark:SetColor(key) the color (gold to start). nil when the client
--- lacks the art, and the caller keeps the mark it had.
function HouseKit.FoldMark(parent, colorKey)
    if not HouseKit.HasArt("MarkFold") then return nil end
    local mark = CreateFrame("Frame", nil, parent)
    mark:SetSize(HouseKit.SMALL_MARK, HouseKit.SMALL_MARK)
    mark.bar = SmallMark(mark, "MarkFold", mark)
    mark.stem = HouseKit.Upright(SmallMark(mark, "MarkFold", mark))
    mark.stem:Hide()
    mark.SetFolded = function(self, folded) self.stem:SetShown(folded and true or false) end
    mark.SetColor = function(self, key)
        self.bar:SetVertexColor(Color(key))
        self.stem:SetVertexColor(Color(key))
    end
    mark:SetColor(colorKey or "accent")
    return mark
end

-- The letters a small button used to type, and the pieces each is drawn from.
local SIGNS = {
    ["+"] = { bar = true, stem = true }, ["-"] = { bar = true },
    ["x"] = { cross = true }, ["X"] = { cross = true },
}

--- Draw a "+", "-" or "x" that `label` (on `parent`) says in our own marks,
--- in the label's place and color. The label stays: it still holds the spot
--- and takes the color, and any other word it is given shows as before.
function HouseKit.Sign(parent, label, text)
    if not SIGNS[text] or type(label) ~= "table" or rawget(label, "signs") then return end
    if not (HouseKit.HasArt("MarkFold") and HouseKit.HasArt("MarkClose")) then return end
    local signs, tint = {}, { 1, 1, 1, 1 }
    label.signs = signs
    local setText, getText, setColor = label.SetText, label.GetText, label.SetTextColor
    local said

    label.SetText = function(self, value, ...)
        local want = SIGNS[value] or {}
        said = SIGNS[value] and value or nil
        for _, part in ipairs({ "bar", "stem", "cross" }) do
            if want[part] and not signs[part] then
                signs[part] = SmallMark(parent, part == "cross" and "MarkClose" or "MarkFold", self)
                if part == "stem" then HouseKit.Upright(signs[part]) end
                signs[part]:SetVertexColor(tint[1], tint[2], tint[3], tint[4])
            end
            if signs[part] then signs[part]:SetShown(want[part] and true or false) end
        end
        -- A space, not nothing: an empty label has no size to stand a mark on.
        return setText(self, SIGNS[value] and " " or value, ...)
    end
    -- Read back, it still says the sign it was given.
    label.GetText = function(self) return said or getText(self) end
    label.SetTextColor = function(self, r, g, b, a)
        tint[1], tint[2], tint[3], tint[4] = r, g, b, a or 1
        for _, mark in pairs(signs) do mark:SetVertexColor(r, g, b, a or 1) end
        return setColor(self, r, g, b, a)
    end

    if type(label.GetTextColor) == "function" then
        local ok, r, g, b, a = pcall(label.GetTextColor, label)
        if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then
            tint[1], tint[2], tint[3], tint[4] = r, g, b, type(a) == "number" and a or 1
        end
    end
    label:SetText(text)
end

--- A search box's magnifying glass on `texture`; the game's on a client
--- that lacks ours.
function HouseKit.SearchArt(texture)
    if HouseKit.HasArt("MarkSearch") then
        texture:SetTexture(MEDIA .. "MarkSearch")
    else
        texture:SetTexture([[Interface\Common\UI-Searchbox-Icon]])
    end
end

--- Better gear, on an item's icon: the gain arrow in a dark edge, tinted
--- `colorKey`. false when the client lacks it, and the caller keeps the
--- game's green arrow.
function HouseKit.UpgradeBadge(texture, colorKey)
    if not HouseKit.HasArt("UpgradeBadge") then return false end
    texture:SetTexture(MEDIA .. "UpgradeBadge")
    texture:SetVertexColor(Color(colorKey))
    return true
end

local function GemButton(parent, art, glowKey, size)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    local glow = button:CreateTexture(nil, "BACKGROUND")
    pcall(glow.SetTexture, glow, MEDIA .. "Glow")
    glow:SetPoint("CENTER")
    glow:SetSize(size * 2.2, size * 2.2)
    if glow.SetVertexColor then pcall(glow.SetVertexColor, glow, Color(glowKey)) end
    if glow.SetBlendMode then pcall(glow.SetBlendMode, glow, "ADD") end
    local gem = button:CreateTexture(nil, "ARTWORK")
    pcall(gem.SetTexture, gem, MEDIA .. art)
    gem:SetAllPoints(button)
    local lit = button:CreateTexture(nil, "ARTWORK", nil, 1)
    pcall(lit.SetTexture, lit, MEDIA .. art)
    lit:SetAllPoints(button)
    if lit.SetBlendMode then pcall(lit.SetBlendMode, lit, "ADD") end
    local function Light(p)
        glow:SetAlpha(0.25 + 0.55 * p)
        lit:SetAlpha(0.45 * p)
    end
    Light(0)
    button.Light = Light
    button.glow = glow
    return button
end

--- A panel's fold gem and close gem, the house pair, for panels that stay up
--- while you play (they are not dressed windows, so FoldWindow:Add can't
--- take them). opts: onFold(folded), onClose, size, round. Returns
--- { fold, close } with :SetFolded(on). The close gem sits at the header's
--- right, the fold gem left of it.
---
--- opts.round folds the whole panel into a round button instead
--- (UI/FoldWindow.lua): { frame = the panel, key, title, pill, line,
--- onToggle }, as FoldWindow:Join takes them. onFold is then not called.
function HouseKit.CreatePanelGems(header, opts)
    opts = opts or {}
    local size = opts.size or HouseKit.PANEL_GEM
    local gems = { folded = false }

    local close = GemButton(header, "CloseGem", "loss", size)
    close:SetPoint("RIGHT", header, "RIGHT", -5, 0)
    gems.close = close

    local fold = GemButton(header, "FoldGem", "accent", size)
    fold:SetPoint("RIGHT", close, "LEFT", -4, 0)
    local function Bar(w, h)
        local bar = fold:CreateTexture(nil, "OVERLAY", nil, 2)
        bar:SetColorTexture(0.12, 0.08, 0.03, 1)
        bar:SetSize(w, h)
        bar:SetPoint("CENTER", 0, 0)
        return bar
    end
    -- The bar with round ends; folded, a plus of two.
    local across = HouseKit.Mark(fold, "MarkFold", 0.12, 0.08, 0.03)
    if across then
        fold.across = across
        fold.down = HouseKit.Upright(HouseKit.Mark(fold, "MarkFold", 0.12, 0.08, 0.03))
    else
        fold.across = Bar(math.floor(size * 0.55), 2)
        fold.down = Bar(2, math.floor(size * 0.55))
    end
    fold.down:Hide()
    gems.fold = fold

    local function Tip(button, text)
        if not GameTooltip then return end
        GameTooltip:SetOwner(button, "ANCHOR_TOP")
        GameTooltip:SetText(text, 1, 1, 1)
        GameTooltip:Show()
    end
    local function Hover(button, on, text)
        if ns.Motion and type(ns.Motion.Blend) == "function" then
            ns.Motion:Blend(button, "hover", on and 1 or 0, on and 0.12 or 0.18, button.Light)
        else
            button.Light(on and 1 or 0)
        end
        if on then Tip(button, text()) elseif GameTooltip then GameTooltip:Hide() end
    end
    local round = opts.round
    local FoldWindow = ns.FoldWindow
    if type(round) == "table" and round.frame and FoldWindow and FoldWindow.Join then
        FoldWindow:Join(round.frame, round)
    else
        round = nil
    end
    fold:SetScript("OnEnter", function(self)
        Hover(self, true, function()
            return (gems.folded and not round) and Text("Expand this window") or Text("Collapse this window")
        end)
    end)
    fold:SetScript("OnLeave", function(self) Hover(self, false) end)
    fold:SetScript("OnClick", function()
        if round then
            if GameTooltip then GameTooltip:Hide() end
            FoldWindow:Fold(round.frame)
            return
        end
        gems:SetFolded(not gems.folded)
        if opts.onFold then opts.onFold(gems.folded) end
    end)
    close:SetScript("OnEnter", function(self) Hover(self, true, function() return Text("Close") end) end)
    close:SetScript("OnLeave", function(self) Hover(self, false) end)
    close:SetScript("OnClick", function() if opts.onClose then opts.onClose() end end)

    function gems:SetFolded(on)
        self.folded = on and true or false
        if self.folded then self.fold.down:Show() else self.fold.down:Hide() end
    end
    return gems
end

-- Hung on Widgets, so each addon calls them the way it calls the rest.
local Widgets = ns.Widgets
if Widgets then
    Widgets.CreateViewTabs = Widgets.CreateViewTabs or HouseKit.CreateViewTabs
    Widgets.CreateEmpty = Widgets.CreateEmpty or HouseKit.CreateEmpty
    Widgets.CreateChip = Widgets.CreateChip or HouseKit.CreateChip
    Widgets.CreatePanelGems = Widgets.CreatePanelGems or HouseKit.CreatePanelGems
end

return HouseKit
