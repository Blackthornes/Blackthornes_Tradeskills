-- Blackthornes -- UI/GlassLook.lua
-- The glass look: Blackthornes UI's smoked glass with a gold accent (the
-- owner, 2026-12-10, step two of the Blackthornes UI design).
--
-- FILE_VERSION 10 (2026-12-17): Glass is a Window Style of its own, the
-- default for a new save, with or without Blackthornes UI. Window Style is
-- Glass, Gold Frame ("titanforged", the house frame) or Game ("blizzard").
-- A saved Gold Frame or Game pick is never changed; Gold Frame with
-- Blackthornes UI loaded still draws glass, as before, until the player
-- keeps their look. A player with an old pick sees a one-time card ("A New
-- Look": Try Glass or Keep My Look), from whichever addon gets there first;
-- the answer is kept in every addon's `lookChoices.glass` (ask, kept,
-- tried). The art ships in each addon's Media/Glass, Blackthornes UI's
-- copies the fallback. The colors are Blackthornes UI's neutral smoke. View
-- tabs and top tabs are words with a gold line under the open one (a
-- quiet strip: `opts.quiet`), a check box is a switch named first, coins
-- are pictures (Glass.Money), a short panel may ask for smaller gems
-- (`opts.smallGems`), and a window may show its short name in the corner
-- where its emblem was (`opts.cornerName`, `opts.cornerAt`).
--
-- FILE_VERSION 11 (2026-12-17): tabs hung below a window can sit inside
-- its glass (Glass.TabsInside): the body reaches down over the tab row and
-- the tabs turn to words with a short gold line under the open one. A
-- window may show its name beside its emblem (`opts.nameBeside`).
--
-- FILE_VERSION 12 (2026-12-17, the owner's pick): windows wear Blackthornes
-- UI's own frame, a thin gold rim with the corners cut on the slant (new
-- art `cut_fill` and `cut_edge` in Media/Glass), and a thin gold edge while
-- See-Through fades the glass. The one-time card asks every save from
-- before Glass once; Keep My Look keeps glass for a player who sees it.
--
-- FILE_VERSION 13 (2026-12-17): a window inside the one window wears no
-- gold rim of its own (its trim put out of sight puts the rim out too), the
-- size grip sits inside the bottom right corner (Glass.TuckGrip), and the
-- shadow reaches into the corners cut on the slant, where it left a pale
-- square.
--
-- FILE_VERSION 14 (2026-12-17): the gold line under an open tab is as wide
-- as its words (Glass.LineUnder, Glass.ShortLine), a pick bar's picked
-- choice has a thin gold line along its foot (Glass.MarkPicked), the
-- emblem beside a window's name is smaller and level with it, and a
-- column sunk into a window has its own darker fill (`wellDeep`), and a
-- size grip in the corner keeps only its dots (its faint top line showed as
-- a dash); words at a window's foot keep clear of it (Glass.GripRoom).
--
-- FILE_VERSION 15 (2026-12-18): the game blocks ReloadUI from addon code,
-- even from a click. A Reload button reloads through a secure button that
-- runs the game's own /reload, laid over it while the mouse is on it
-- (Glass.ReloadOn). Where that can't be, the player is told to type /reload.
--
-- FILE_VERSION 16 (2026-12-18): a check box's name is measured by its own
-- label too (Glass.CheckboxSwitch), at the Text Size picked, so at Larger
-- text the groove never starts on its words. Words with no label yet are
-- measured through SharedWidth: Tradeskills' Theme.TextWidth takes a
-- label, not a size and words.
--
-- FILE_VERSION 17 (2026-12-18, the owner's pick): easier to read. Solid
-- glass is a darker smoke, grey words and red numbers are lighter, every
-- other row is a clearer stripe, and the picked row's gold fill is softer
-- (its gold edge marks it). The row under the mouse is one near-solid
-- shade (`glassHover`, `rowHover`), whether a list paints it in place of
-- the row's stripe or lays it on top, and its gold wash is half as strong
-- (Glass.HOVER_WASH). Item names in poor grey, rare blue and epic purple
-- take a lighter shade on our own labels (Glass.LiftLabel: color codes,
-- Forever's named link colors and the game's colors set on a label), and
-- so do grey words written with a color code. Icon rings, game tooltips
-- and chat keep the game's colors. Every word passes 4.5 to 1 against
-- what is behind it (tools/test_glassread.lua).
--
-- FILE_VERSION 18 (2026-12-19, the owner's pick): easier to see. Every
-- glass word has a soft shadow 1 unit down and right (Glass.Shade; gold
-- words and the window's name a little stronger), words an addon makes its
-- own way take it through Glass.ShadeWords. The glass has three steps: a
-- list or well sinks a step (Glass.Sink, every Recess and scroll list:
-- darker, a soft shadow inside its top edge, its stripe, hover and picked
-- row a step darker too, Glass.SinkRows, and its well ends with its last
-- row, Glass.FitWell), a filter row or a row of headings rises a step
-- (Glass.Raise: a light line along its top, and a tab strip's line right
-- above it is put out, Glass.TidyRules). The top's light fades in a short
-- way (Glass.BODY_FADE), light gathers along the gold rim and meets on a
-- slant at each corner. Every word stays at or above its FILE_VERSION 17
-- contrast; the picked row stands out from its neighbours as before.
--
-- FILE_VERSION 19 (2026-12-21, the owner's pick): one family of gem marks.
-- Every mark on a grey gem (the fold bar, Farmer's padlock, the swap
-- arrows) is the close X's white (`gemMark`). The fold bar and the
-- padlock are drawn by the house code over the whole gem on a grid of 24
-- squares (HouseKit.Mark), so they grow with the gem; the swap arrows keep
-- the size SharedWindow draws them. A smoky dark disc lies just under each grey gem
-- (`foldBacking`), so its mark reads over a bright world. The See-Through
-- button is an empty ring while off and the same ring with its left half
-- in `accent` gold while on (the house button's `seeRing` and `half`);
-- a button from before the ring's art keeps the thin ring. The red close
-- gem is as it was.
--
-- FILE_VERSION 20 (2026-12-21): the padlock is painted again once its gem
-- takes the glass size, so it takes the drawing made for that size (no
-- keyhole on a small gem). A See-Through button the house look drew
-- as a gold gem (`seeGem`) has that gem quieted, as its dark disc is.
--
-- FILE_VERSION 21 (2026-12-25): coloring a label or painting a button makes
-- no function or table of its own to throw away, since a redraw does
-- hundreds of them. The same colors and words as before.
--
-- Picked, the look:
--   * lays glass colors over the palette: dark see-through smoked glass,
--     near-white values, grey-blue second words and one gold accent; colors
--     here carry their own alpha, which Theme.Unpack folds into the alpha a
--     caller asks for, so panels let the world show through;
--   * frames windows (Titanforged:Dress) in cut-cornered glass with a thin
--     gold rim, a faint sheen at the top, a soft shadow, the window's name
--     in gold words inside its top left corner and small round gems;
--   * paints buttons (Theme.PaintPlate) as Bronze Plate in glass, the
--     owner's pick for every button (2026-12-04): a solid dark face with
--     gold words, the main one bronze, never solid gold (the owner,
--     2026-12-10); square, in a thin gold edge, with a bevel lit from
--     above (the new look, 2026-12-15); and puts out the house glows,
--     bevels and headers' gold light;
--   * draws switches as a groove with a diamond knob, grey at the left
--     when off, gold at the right with the groove lit gold up to it when
--     on (the new look, 2026-12-15);
--   * keeps windows and panels on their own below Blackthornes UI's bar
--     while the bar sits along the screen's top (Glass.KeepBelowBar),
--     through the game's clamp to the screen, and follows it when the
--     player moves it (a protected window in a fight once the fight ends);
--   * gives a window or panel on its own a glass body, and turns the house
--     gems (panel gems, close gems, fold and swap gems) into glass gems;
--   * keeps a hanging tab strip's picked tab as solid as the tabs beside it,
--     with a gold tint (the house paints it see-through).
--
-- The gems sit inside the window's top right corner, where the house frame
-- has them on its rim. A window with a button or tab up there asks
-- Glass.GemRoom(frame) how far in from its right edge to start it.
--
-- The values are Blackthornes UI's own (its UI/Theme.lua, from the mockups'
-- src/glass.py). The art is Blackthornes UI's too, copied into this addon's
-- Media/Glass. A piece of art the client cannot find leaves square corners
-- or no shadow, never a blank.
--
-- It is read once, the first time it is asked after the saved settings are
-- in, as the Blizzard window style is. The same file is in all five addons; a fix to it belongs in
-- all five.

local ADDON, ns = ...

local Glass = {}
ns.GlassLook = Glass

Glass.FILE_VERSION = 21
Glass.ADDON = "Blackthornes_UI"
-- The art ships in each addon (Media/Glass), so glass needs no other
-- addon. Blackthornes UI's own copies are the fallback.
Glass.OWN_MEDIA = ([[Interface\AddOns\%s\Media\Glass\]]):format(ADDON or "")
Glass.UI_MEDIA = [[Interface\AddOns\Blackthornes_UI\Media\]]
Glass.MEDIA = Glass.OWN_MEDIA

local Theme = ns.Theme

--------------------------------------------------------------------------------
-- Colors
--------------------------------------------------------------------------------

local function Rgb(r, g, b, a) return { r / 255, g / 255, b / 255, a or 1 } end
local function White(a) return { 1, 1, 1, a } end
local function Black(a) return { 0, 0, 0, a } end
local function Gold(a) return { 230 / 255, 188 / 255, 92 / 255, a } end

-- A see-through tint for the palette: `base` at alpha `a` over the glass
-- body. Some house code takes only a key's red, green and blue and paints
-- them solid; white at 6% would then turn solid white. So the color is
-- mixed toward the body's middle and the alpha raised to match: over the
-- body it looks the same, and painted solid it is a dark grey, not white.
local MID = { 15 / 255, 16 / 255, 18 / 255 }
local function Tint(base, a)
    local f = math.min(1, a * 3)
    local mix = {}
    for i = 1, 3 do mix[i] = MID[i] + (base[i] - MID[i]) * f end
    mix[4] = f > 0 and a / f or 0
    return mix
end

-- Hook `fn` on `frame`'s `script`, and again each time the frame's own
-- SetScript sets that script (which drops every hook on it).
local function KeepHook(frame, script, fn)
    if type(frame) ~= "table" or type(frame.HookScript) ~= "function" then return end
    pcall(frame.HookScript, frame, script, fn)
    local hook = rawget(_G, "hooksecurefunc")
    if type(hook) == "function" then
        pcall(hook, frame, "SetScript", function(self, name)
            if name == script then pcall(self.HookScript, self, script, fn) end
        end)
    end
end

-- The glass look's own colors, as Blackthornes UI names them.
Glass.COLORS = {
    bodyTop = Rgb(40, 42, 45),
    bodyMid = Rgb(15, 16, 18),
    bodyBottom = Rgb(12, 13, 15),
    -- The gold rim round a window (FILE_VERSION 12), brightest at the top.
    rimTop = Rgb(246, 218, 146, 0.95),
    rimUpper = Rgb(214, 172, 86, 0.70),
    rimMid = Rgb(160, 124, 58, 0.50),
    rimBottom = Rgb(96, 74, 34, 0.60),
    rimDark = Black(0.70),
    topLight = White(0.25),
    bodyAlpha = 0.88,
    bodyMidAlpha = 0.86,
    bigAlpha = 0.97,
    bigMidAlpha = 0.96,
    edge = White(0.13),
    edgeInner = White(0.12),
    edgeDark = Black(0.35),
    sheen = White(0.055),
    shadow = Black(0.55),
    accent = Rgb(230, 188, 92),
    accentHi = Rgb(255, 226, 160),
    ink = Rgb(28, 21, 5),
    text = Rgb(244, 240, 232),
    muted = Rgb(190, 183, 170),
    buttonText = Rgb(232, 236, 239),
    buttonTop = White(0.09),
    buttonBottom = White(0.03),
    buttonEdge = White(0.16),
    -- Bronze Plate in glass (the new look, 2026-12-15): a solid dark metal
    -- face, so the gold words read over a see-through panel too, in a thin
    -- gold edge with a bevel lit from above; the main one bronze. Under
    -- the mouse the face and edge light a step; held, a plain face sinks.
    plateTop = Rgb(58, 59, 62, 0.97),
    plateBottom = Rgb(27, 28, 30, 0.97),
    plateLitTop = Rgb(70, 71, 74, 0.97),
    plateLitBottom = Rgb(34, 35, 37, 0.97),
    plateDownTop = Rgb(20, 20, 22, 0.98),
    plateDownBottom = Rgb(34, 34, 36, 0.98),
    bronzeTop = Rgb(138, 102, 51),
    bronzeBottom = Rgb(58, 42, 20),
    bronzeLitTop = Rgb(154, 116, 64),
    bronzeLitBottom = Rgb(70, 50, 26),
    plateEdge = Gold(0.38),
    plateEdgeLit = Rgb(240, 204, 118, 0.75),
    bronzeEdge = Rgb(240, 204, 118, 0.85),
    bronzeEdgeLit = Rgb(255, 226, 160),
    bevelLight = White(0.13),
    bevelDark = Black(0.55),
    bronzeShine = Rgb(255, 230, 170, 0.55),
    -- Switches: a groove, gold filled up to the knob when on.
    groove = White(0.13),
    grooveShade = Black(0.6),
    grooveLight = White(0.10),
    switchFillFrom = Rgb(166, 128, 56, 0.55),
    switchFillTo = Rgb(242, 212, 140, 0.95),
    -- A calm red close gem with no edge of its own; gold under the mouse.
    -- With Blackthornes UI's gem_light art each gem is a disc in its rim's
    -- color with the light in its body over it, a dark ring round the red
    -- one and a light inside the top, as Blackthornes UI's own gems.
    closeFill = Rgb(168, 62, 54, 0.92),
    closeRim = Rgb(142, 51, 41),
    closeLight = Rgb(194, 88, 76),
    closeEdge = Rgb(168, 62, 54, 0),
    closeOutline = Black(0.55),
    closeShine = Rgb(255, 220, 200, 0.25),
    foldFill = White(0.06),
    foldRim = White(0.03),
    foldLight = White(0.07),
    foldEdge = White(0.2),
    foldShine = White(0.10),
    gemMark = Rgb(238, 241, 244),
    -- FILE_VERSION 19. The smoky dark disc just under a grey gem.
    foldBacking = Rgb(8, 7, 6, 0.45),
    -- FILE_VERSION 18. Where the light at the glass's top has faded, so
    -- the bands where the words sit stay even.
    bodyUpper = Rgb(17, 18, 21),
    -- Light caught along the gold rim, strongest at the top.
    rimGlow = Rgb(246, 218, 146, 0.16),
    rimGlowSide = Rgb(246, 218, 146, 0.07),
    rimGlowFoot = Rgb(246, 218, 146, 0.05),
    -- Three steps of glass: a list sunk a step darker, with a soft shadow
    -- inside its top edge and a faint light along its foot; raised parts a
    -- step lighter, with a light line along the top and a dark one along
    -- the foot.
    sunk = Black(0.27),
    sunkShade = Black(0.5),
    sunkShadow = Black(0.5),
    sunkLip = White(0.06),
    raised = White(0.036),
    raisedLight = White(0.16),
    raisedShade = Black(0.50),
    -- Rows inside a sunk list: the stripe, the row under the mouse and the
    -- picked row a step darker too, so the words on them read better.
    sunkAlt = Tint({ 1, 1, 1 }, 0.066),
    sunkHover = Rgb(38, 39, 41, 0.95),
    sunkActive = Tint({ 230 / 255, 188 / 255, 92 / 255 }, 0.12),
    -- A thin light along the picked row's top, brightest by its gold edge.
    pickedTop = Rgb(255, 226, 160, 0.45),
    pickedTopEnd = Rgb(255, 226, 160, 0.10),
}
local C = Glass.COLORS
local WHITE, BLACK, GOLD = { 1, 1, 1 }, { 0, 0, 0 }, { 230 / 255, 188 / 255, 92 / 255 }

-- Laid over the house palette (keys this addon's Theme.colors has). The
-- fourth number is the color's own alpha.
Glass.PALETTE = {
    window = Rgb(15, 16, 18, 0.96),
    panel = Rgb(17, 18, 20, 0.92),
    header = Tint(WHITE, 0.035),
    row = Tint(WHITE, 0),
    rowAlt = Tint(WHITE, 0.06),
    -- Under the mouse: one near-solid shade (FILE_VERSION 17), the same
    -- grey whether a list paints it in place of the row's stripe or lays
    -- it over the row. A see-through tint as light as the stripe would
    -- vanish in the first kind.
    rowHover = Rgb(43, 44, 46, 0.95),
    rowActive = Tint(GOLD, 0.11),
    glass = Tint(WHITE, 0),
    glassAlt = Tint(WHITE, 0.06),
    glassHover = Rgb(43, 44, 46, 0.95),
    glassActive = Tint(GOLD, 0.12),
    border = Tint(WHITE, 0.12),
    borderLit = Tint(WHITE, 0.16),
    accent = Rgb(230, 188, 92),
    accentHi = Rgb(255, 226, 160),
    gilt = Rgb(255, 226, 160),
    ink = Rgb(28, 21, 5),
    well = Tint(BLACK, 0.2),
    -- A column sunk into a window (the Settings window's columns).
    wellDeep = Tint(BLACK, 0.45),
    metal = Tint(WHITE, 0.18),
    plateTop = C.plateTop,
    plateBottom = C.plateBottom,
    plateShadow = Black(1),
    bronzeTop = C.bronzeTop,
    bronzeBottom = C.bronzeBottom,
    bronzeLitTop = C.bronzeLitTop,
    bronzeLitBottom = C.bronzeLitBottom,
    heading = Rgb(230, 188, 92),
    text = Rgb(244, 240, 232),
    muted = Rgb(190, 183, 170),
    mutedSeeThrough = Rgb(206, 199, 186),
    dim = Rgb(164, 158, 147),
    good = Rgb(85, 224, 143),
    profit = Rgb(85, 224, 143),
    loss = Rgb(255, 124, 110),
}

-- How strong the gold wash from a row's left edge is under the mouse, in
-- glass (FILE_VERSION 17; the house look keeps 0.10).
Glass.HOVER_WASH = 0.05

-- Words that sit up off the glass (FILE_VERSION 18): a soft dark shadow
-- under every glass word, 1 unit down and right as the game's own fonts
-- carry, a little stronger under gold words and the window's name.
Glass.WORD_SHADOW = 0.6
Glass.WORD_SHADOW_GOLD = 0.7
Glass.GOLD_WORDS = { heading = true, accent = true, accentHi = true, gilt = true }

-- Item names in our own windows, glass only (FILE_VERSION 17): poor grey,
-- rare blue and epic purple are hard to read on dark smoke, so each takes a
-- lighter shade. The other qualities, the other looks and the game's own
-- tooltips keep the game's colors.
Glass.QUALITY = {
    [0] = Rgb(168, 168, 168),
    [3] = Rgb(85, 164, 255),
    [4] = Rgb(196, 136, 255),
}
-- The same three as the game writes them in an item link's color code.
Glass.QUALITY_CODE = { ["9d9d9d"] = "a8a8a8", ["0070dd"] = "55a4ff", ["a335ee"] = "c488ff" }
-- Grey words written into a line with a color code (the addons' muted
-- greys and the dim grey) take the glass look's lighter muted and dim.
Glass.GREY_CODE = { ["9b927c"] = "beb7aa", ["857c68"] = "beb7aa", ["7a715e"] = "a49e93" }

-- Sizes, in game units: Blackthornes UI's mockup pixels at 4K over its
-- PIXELS_PER_UNIT (2.456).
local function S(px) return px / 2.456 end
Glass.RADIUS = S(10)
-- How far a window's corners are cut on the slant (FILE_VERSION 12).
Glass.CUT = S(16)
Glass.SHEEN = S(120)
-- How far the top's light reaches before the even bands (FILE_VERSION 18),
-- and how far the light along the rim reaches in.
Glass.BODY_FADE = S(130)
Glass.RIM_GLOW = S(24)
Glass.RIM_GLOW_SIDE = S(36)
Glass.RIM_GLOW_FOOT = S(28)
-- The soft shadow inside a sunk list's top edge (about 10 pixels at 4K).
Glass.SUNK_SHADOW = S(13)
-- A rule this close above a raised band stands for its light top line.
Glass.RULE_NEAR = 10
Glass.SHADOW_SIGMA = S(30)
Glass.SHADOW_DROP = S(22)
Glass.GEM = S(40)
-- A short panel's gems, as a part of Glass.GEM.
Glass.SMALL_GEM = 0.78
-- How much of the close gem's width its X is drawn: Blackthornes UI's
-- close_x picture then spans 46% of the gem (its CLOSE_MARK).
Glass.CLOSE_MARK = 0.66
-- The space between two gems, as the mockups' (their rings lie just outside them).
Glass.GEM_GAP = S(16)
-- The close gem's middle, in from the right edge: the house frame's gems take
-- the same room, so a title bar laid out beside them still fits.
Glass.GEM_X = 12
-- The emblem beside a window's name: no taller than the name's line and a
-- half, so the name leads (FILE_VERSION 14; it was 26).
Glass.EMBLEM = 20
-- How strong the gold edge shows while See-Through fades the rest.
Glass.SEE_EDGE = 0.8
Glass.EMBLEM_X = 24
Glass.NAME_X = 14
Glass.NAME_Y = -11
-- The gems' middle, down from the window's top.
Glass.GEM_Y = Glass.NAME_Y - 5
-- Between a button laid beside the gems and the first gem (mockup 11's Scan
-- button beside its gems).
Glass.BESIDE_GAP = 8

--------------------------------------------------------------------------------
-- Is it on?
--------------------------------------------------------------------------------

local function Call(api, method, ...)
    if type(api) ~= "table" or type(api[method]) ~= "function" then return false, nil end
    return pcall(api[method], ...)
end

--- Is Blackthornes UI in the game? True once it has loaded, and before that
--- when the game will load it (it is on for this character and loadable):
--- its name sorts after the five addons', so it loads after this one.
function Glass.Loaded()
    local api = rawget(_G, "C_AddOns")
    local ok, loaded = Call(api, "IsAddOnLoaded", Glass.ADDON)
    if not (ok and loaded ~= nil) then
        local old = rawget(_G, "IsAddOnLoaded")
        if type(old) == "function" then ok, loaded = pcall(old, Glass.ADDON) end
    end
    if ok and loaded == true then return true end

    local who
    pcall(function() who = UnitName("player") end)
    local done, state = Call(api, "GetAddOnEnableState", Glass.ADDON, who)
    if not (done and type(state) == "number") then
        local old = rawget(_G, "GetAddOnEnableState")
        if type(old) == "function" then done, state = pcall(old, who, Glass.ADDON) end
    end
    if not (done and type(state) == "number" and state > 0) then return false end

    local can, loadable = Call(api, "IsAddOnLoadable", Glass.ADDON)
    if can and loadable == false then return false end
    local lod, onDemand = Call(api, "IsAddOnLoadOnDemand", Glass.ADDON)
    if lod and onDemand == true then return false end
    return true
end

local decided

--- The Window Style saved in this addon: Tradeskills keeps it through
--- Config, the other four in their flat saved table. nil before the save
--- is in.
function Glass.Saved()
    if ns.Config and type(ns.Config.Get) == "function" then
        local ok, value = pcall(ns.Config.Get, ns.Config, "windowStyle")
        if ok and value ~= nil then return value end
    end
    if type(ns.db) == "table" then return rawget(ns.db, "windowStyle") end
end

--- The one-time card's answer, kept in the shared look choices (every
--- addon's `lookChoices.glass`): "ask" until it is answered, then "kept"
--- or "tried". Picking a Window Style in Settings answers it too.
function Glass.Answer()
    local Shared = ns.SharedChoices
    if Shared and type(Shared.Look) == "function" and Shared.LOOKS and Shared.LOOKS.glass then
        local ok, value = pcall(Shared.Look, Shared, "glass")
        if ok and value then return value end
    end
    return "ask"
end

--- The Window Style the player wants now: "glass", "titanforged" (Gold
--- Frame) or "blizzard" (Game). Glass is the default for a new save; a
--- saved Gold Frame or Game pick is never changed. Gold Frame with
--- Blackthornes UI loaded drew glass before Glass was a pick of its own,
--- so it still does until the player keeps their look.
function Glass.Wanted()
    local saved = Glass.Saved()
    if saved == "blizzard" then return "blizzard" end
    if saved == "titanforged" then
        if Glass.Answer() ~= "kept" and Glass.Loaded() then return "glass" end
        return "titanforged"
    end
    return "glass"
end

--- Is the glass look on? Read once, after the saved settings are in, so
--- what is drawn never mixes the two looks.
function Glass.On()
    if decided ~= nil then return decided end
    if not ns.db then return false end
    local Look = ns.BlizzardLook
    local blizzard = false
    if Look and type(Look.On) == "function" then
        local ok, on = pcall(Look.On)
        blizzard = ok and on == true
    end
    decided = (not blizzard) and Glass.Wanted() == "glass" or false
    if decided then
        Glass.FindArt()
        Glass.Apply()
        Glass.Late()
    end
    return decided
end

--- The Window Style as drawn this session.
function Glass.Drawn()
    if Glass.On() then return "glass" end
    local Look = ns.BlizzardLook
    if Look and type(Look.On) == "function" then
        local ok, on = pcall(Look.On)
        if ok and on then return "blizzard" end
    end
    return "titanforged"
end

--------------------------------------------------------------------------------
-- Item quality colors (FILE_VERSION 17)
--------------------------------------------------------------------------------

local function Plus(value) return value + 0 end
local function Number(value)
    local ok, n = pcall(Plus, value)
    if ok and type(n) == "number" then return n end
    return nil
end

-- The game's own poor grey, rare blue and epic purple, to know them by
-- their color alone (the game's table, and these numbers too).
local GAME_QUALITY = {
    [0] = { 0.62, 0.62, 0.62 },
    [3] = { 0.00, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 },
}

--- An item name's color for `quality`: the lighter shade in the glass look
--- for poor, rare and epic, else r, g, b as given. Safe with any value.
function Glass.QualityColor(quality, r, g, b)
    if Glass.On() then
        local lift = Glass.QUALITY[Number(quality) or -1]
        if lift then return lift[1], lift[2], lift[3] end
    end
    return r, g, b
end

local abs = math.abs
local function Near(nr, ng, nb, cr, cg, cb)
    return cr and cg and cb and abs(nr - cr) < 0.02 and abs(ng - cg) < 0.02 and abs(nb - cb) < 0.02
end

--- r, g, b as an item name is drawn, for code that has only the game's
--- color: the lighter shade in the glass look when it is the game's poor,
--- rare or epic color, else r, g, b as given.
function Glass.LiftColor(r, g, b)
    if not Glass.On() then return r, g, b end
    local nr, ng, nb = Number(r), Number(g), Number(b)
    if not (nr and ng and nb) then return r, g, b end
    local game = rawget(_G, "ITEM_QUALITY_COLORS")
    for quality, own in pairs(GAME_QUALITY) do
        local color = type(game) == "table" and game[quality]
        local known = type(color) == "table" and Near(nr, ng, nb, Number(color.r), Number(color.g), Number(color.b))
        if known or Near(nr, ng, nb, own[1], own[2], own[3]) then
            local lift = Glass.QUALITY[quality]
            return lift[1], lift[2], lift[3]
        end
    end
    return r, g, b
end

--- Words with item links or color codes in them, for our own windows:
--- the game's poor, rare and epic color codes and our grey codes turn to
--- the lighter shades in the glass look. Forever's links name their color
--- (`|cnIQ3:`) in place of a code; those three take the lighter codes too.
--- Anything else comes back as it was.
local function LiftCode(alpha, code)
    code = code:lower()
    local new = Glass.QUALITY_CODE[code] or Glass.GREY_CODE[code]
    if new then return "|c" .. alpha .. new end
end

-- The game's codes for the qualities a link can name.
local NAMED = { ["0"] = "9d9d9d", ["3"] = "0070dd", ["4"] = "a335ee" }
local function LiftNamed(quality)
    local game = NAMED[quality]
    if game then return "|cff" .. Glass.QUALITY_CODE[game] end
end

-- Most words hold no color code. Compared in here, so a secret value raises
-- inside the pcall and is lifted the long way.
local function NoCode(text) return string.find(text, "|c", 1, true) == nil end

function Glass.LiftText(text)
    if type(text) ~= "string" or not Glass.On() then return text end
    local readable, plain = pcall(NoCode, text)
    if readable and plain then return text end
    local ok, lifted = pcall(string.gsub, text, "|c(%x%x)(%x%x%x%x%x%x)", LiftCode)
    if not (ok and type(lifted) == "string") then return text end
    local named, out = pcall(string.gsub, lifted, "|cnIQ(%d):", LiftNamed)
    if named and type(out) == "string" then return out end
    return lifted
end

local function NotSame(a, b) return a ~= b end
local function Differs(a, b)
    local ok, differs = pcall(NotSame, a, b)
    return ok and differs
end

local function IsLifted(now, given) return now == Glass.LiftText(given) end
local function SameColor(r, g, b, given)
    return abs(r - given[4]) < 0.005 and abs(g - given[5]) < 0.005 and abs(b - given[6]) < 0.005
end

--- A label of ours whose words lift item colors as they are set
--- (Glass.LiftText), and whose color lifts when it is the game's poor,
--- rare or epic (Glass.LiftColor). Every label made through
--- Theme.CreateLabel in glass is one; game tooltips and chat are not ours
--- and keep the game's colors. GetText and GetTextColor answer with what
--- was given, so code that reads a label and sets it again never sees a
--- changed color.
function Glass.LiftLabel(label)
    if type(label) ~= "table" or rawget(label, "glassLift") then return label end
    local set, get = label.SetText, label.GetText
    if type(set) ~= "function" then return label end
    label.glassLift = true
    label.SetText = function(self, text, ...)
        local shown = Glass.LiftText(text)
        rawset(self, "glassGiven", Differs(shown, text) and text or nil)
        return set(self, shown, ...)
    end
    if type(get) == "function" then
        label.GetText = function(self, ...)
            local now = get(self, ...)
            local given = rawget(self, "glassGiven")
            if given == nil then return now end
            local ok, same = pcall(IsLifted, now, given)
            if ok and same then return given end
            return now
        end
    end
    local setColor, getColor = label.SetTextColor, label.GetTextColor
    if type(setColor) == "function" then
        label.SetTextColor = function(self, r, g, b, ...)
            local lr, lg, lb = Glass.LiftColor(r, g, b)
            local lifted = Differs(lr, r) or Differs(lg, g) or Differs(lb, b)
            rawset(self, "glassGivenColor", lifted and { r, g, b, lr, lg, lb } or nil)
            return setColor(self, lr, lg, lb, ...)
        end
        if type(getColor) == "function" then
            label.GetTextColor = function(self, ...)
                local r, g, b, a = getColor(self, ...)
                local given = rawget(self, "glassGivenColor")
                if not given then return r, g, b, a end
                local ok, same = pcall(SameColor, r, g, b, given)
                if ok and same then return given[1], given[2], given[3], a end
                return r, g, b, a
            end
        end
    end
    return label
end

--- A soft dark shadow under a glass word (FILE_VERSION 18): 1 unit down
--- and right, black at Glass.WORD_SHADOW, stronger under gold words.
function Glass.Shade(label, colorKey, strength)
    if type(label) ~= "table" then return label end
    local a = strength or (Glass.GOLD_WORDS[colorKey] and Glass.WORD_SHADOW_GOLD or Glass.WORD_SHADOW)
    pcall(label.SetShadowColor, label, 0, 0, 0, a)
    pcall(label.SetShadowOffset, label, 1, -1)
    return label
end

--- The same shadow on words an addon makes its own way (an edit box, a
--- hint in an empty box), only while the glass look is on.
function Glass.ShadeWords(label, colorKey)
    if not Glass.On() then return label end
    return Glass.Shade(label, colorKey)
end

-- Read as the saved settings arrive, before any window is built, so every
-- color drawn is the look's. The addon's own loader and the Blizzard
-- style's watcher run first: they registered for the event before this
-- file loaded.
do
    local ok, watcher = pcall(CreateFrame, "Frame")
    if ok and watcher and watcher.RegisterEvent then
        pcall(watcher.RegisterEvent, watcher, "ADDON_LOADED")
        watcher:SetScript("OnEvent", function(self, _, name)
            if name ~= ADDON then return end
            Glass.On()
            pcall(self.UnregisterEvent, self, "ADDON_LOADED")
        end)
    end
end

--- For tests: forget the decision.
function Glass.Reset()
    decided = nil
    Glass.MEDIA = Glass.OWN_MEDIA
end

--------------------------------------------------------------------------------
-- Small helpers
--------------------------------------------------------------------------------

local function Color(key)
    local color = type(key) == "table" and key or C[key]
    if type(color) ~= "table" then return 1, 1, 1, 1 end
    return color[1], color[2], color[3], color[4] or 1
end
Glass.Color = Color

local function MakeColor(r, g, b, a)
    local maker = rawget(_G, "CreateColor")
    if type(maker) == "function" then return maker(r, g, b, a) end
    return { r = r, g = g, b = b, a = a }
end

--- A vertical gradient from `top` to `bottom` (colors or Glass.COLORS keys).
local function Vertical(texture, top, bottom, topAlpha, bottomAlpha)
    local tr, tg, tb, ta = Color(top)
    local br, bg, bb, ba = Color(bottom)
    ta, ba = topAlpha or ta, bottomAlpha or ba
    texture:SetColorTexture(1, 1, 1, 1)
    local ok = type(texture.SetGradient) == "function"
        and pcall(texture.SetGradient, texture, "VERTICAL", MakeColor(br, bg, bb, ba), MakeColor(tr, tg, tb, ta))
    if not ok then texture:SetColorTexture((tr + br) / 2, (tg + bg) / 2, (tb + bb) / 2, (ta + ba) / 2) end
    return texture
end
Glass.Vertical = Vertical

local function Fill(texture, key, alpha)
    local r, g, b, a = Color(key)
    texture:SetColorTexture(r, g, b, alpha or a)
    return texture
end

--- One screen pixel in the region's units, so a 1 pixel line stays sharp.
function Glass.Pixel(region)
    local ok, _, height = pcall(function() return GetPhysicalScreenSize() end)
    if not ok or type(height) ~= "number" or height <= 0 then return 1 end
    local scale
    if type(region) == "table" and type(region.GetEffectiveScale) == "function" then
        local done, value = pcall(region.GetEffectiveScale, region)
        if done then scale = value end
    end
    if type(scale) ~= "number" or scale <= 0 then
        local done, value = pcall(function() return UIParent:GetEffectiveScale() end)
        scale = done and value or 1
    end
    if type(scale) ~= "number" or scale <= 0 then return 1 end
    return 768 / height / scale
end

-- Does the client have this file? Asked once per file; a client that
-- cannot say is taken at its word.
local known = {}
local tester
function Glass.HasArt(name)
    local path = Glass.MEDIA .. name
    if known[path] ~= nil then return known[path] end
    local found = true
    pcall(function()
        tester = tester or CreateFrame("Frame")
        local texture = tester:CreateTexture()
        if texture:SetTexture(path) == false then found = false return end
        if type(texture.GetTextureFileID) == "function" then
            local id = texture:GetTextureFileID()
            if id == nil or id == 0 then found = false end
        end
        texture:SetTexture(nil)
    end)
    known[path] = found
    return found
end

--- Read the art from this addon's own Media/Glass, or from Blackthornes
--- UI's folder when this copy lacks it and Blackthornes UI is there.
function Glass.FindArt()
    Glass.MEDIA = Glass.OWN_MEDIA
    if Glass.HasArt("disc") then return Glass.MEDIA end
    if Glass.Loaded() then Glass.MEDIA = Glass.UI_MEDIA end
    return Glass.MEDIA
end

--- A coin as a picture in a line of words: "gold", "silver" or "copper".
function Glass.Coin(kind)
    return "|T" .. Glass.MEDIA .. "coin_" .. kind .. ":0:0:2:0|t"
end

--- Copper as "1[g] 20[s] 5[c]": white numbers, each followed by its coin's
--- picture. nil for nothing.
function Glass.Money(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then return nil end
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. Glass.Coin("gold") end
    if silver > 0 then parts[#parts + 1] = silver .. Glass.Coin("silver") end
    if rest > 0 then parts[#parts + 1] = rest .. Glass.Coin("copper") end
    return "|cffffffff" .. table.concat(parts, " ") .. "|r"
end

--- Put a piece of the house look out for good: the house code shows and
--- fades these again (hover, a tab picked), so it is hidden and kept hidden.
local function Stay() end
local function Quiet(texture)
    if not (type(texture) == "table" and type(texture.SetAlpha) == "function") then return end
    texture:SetAlpha(0)
    if type(texture.Hide) == "function" then texture:Hide() end
    texture.SetAlpha = Stay
    texture.Show = Stay
    texture.SetShown = Stay
end
Glass.Quiet = Quiet

local function Regions(frame)
    local list = {}
    if type(frame) == "table" and type(frame.GetRegions) == "function" then
        local ok = pcall(function() list = { frame:GetRegions() } end)
        if not ok then list = {} end
    end
    return list
end

--------------------------------------------------------------------------------
-- The palette
--------------------------------------------------------------------------------

--- Lay the glass colors over the palette, in place, so tables other files
--- kept see them too. Runs once.
function Glass.Apply()
    Theme = Theme or ns.Theme
    if not Theme or Glass.applied then return end
    Glass.applied = true

    local colors = Theme.colors
    if type(colors) == "table" then
        -- Colors (Warm, Darker or Blue) belong to the house look.
        local Shared = ns.SharedChoices
        if Shared and type(Shared.recolored) == "table" then Shared.recolored[colors] = true end
        local done = {}
        for key, value in pairs(Glass.PALETTE) do
            local color = colors[key]
            if type(color) == "table" then
                if done[color] then
                    color = {}
                    colors[key] = color
                end
                color[1], color[2], color[3], color[4] = value[1], value[2], value[3], value[4]
                done[color] = true
            elseif color == nil then
                -- A color only the glass look has (`wellDeep`).
                colors[key] = { value[1], value[2], value[3], value[4] }
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Rounded glass
--------------------------------------------------------------------------------

-- Each corner: point, x and y signs, and the part of the corner art it shows
-- (the art is a quarter circle in its top left).
local CORNERS = {
    { "TOPLEFT", 1, -1, 0, 1, 0, 1 },
    { "TOPRIGHT", -1, -1, 1, 0, 0, 1 },
    { "BOTTOMLEFT", 1, 1, 0, 1, 1, 0 },
    { "BOTTOMRIGHT", -1, 1, 1, 0, 1, 0 },
}

--- A glass body on `frame`, as Blackthornes UI draws its own windows: a
--- thin gold rim, a dark line inside it, then the smoked glass shaded from
--- top to foot, all with the corners cut on the slant (the owner's pick,
--- FILE_VERSION 12). Square where the art is missing.
---
--- Every piece is put down by a paint function that takes how much of the
--- body shows (1 whole, 0.15 at See-Through's Most). The game ignores
--- SetAlpha on a shaded texture (one with SetGradient): it keeps drawing
--- whole. So body:SetAlpha paints each piece again at that strength rather
--- than setting its alpha, and the whole body fades. While it is faded a
--- thin gold line (`seeEdges`) keeps the panel's edge against the world.
function Glass.Body(frame, opts)
    opts = opts or {}
    local px = Glass.Pixel(frame)
    local cutArt = Glass.HasArt("cut_fill")
    local cut = cutArt and (opts.cut or Glass.CUT) or 0
    local rim = 2 * px
    local alpha = opts.alpha or C.bigAlpha
    local midAlpha = opts.midAlpha or C.bigMidAlpha
    local body = { corners = {}, edges = {}, seeEdges = {}, pieces = {}, radius = cut, cut = cut,
        paints = {}, shown = 1 }

    local function Tex(lay, sublevel) return frame:CreateTexture(nil, lay, nil, sublevel) end
    -- Keep how a piece is painted, and paint it whole now.
    local function Paint(tex, paint)
        body.paints[#body.paints + 1] = function(k) paint(tex, k) end
        body.pieces[#body.pieces + 1] = tex
        paint(tex, 1)
        return tex
    end
    local function Flat(key, a)
        return function(tex, k)
            local r, g, b, ca = Color(key)
            tex:SetColorTexture(r, g, b, (a or ca) * k)
        end
    end
    local function Tint(key, a)
        return function(tex, k)
            local r, g, b, ca = Color(key)
            tex:SetVertexColor(r, g, b, (a or ca) * k)
        end
    end
    local function Shade(top, bottom, ta, ba)
        return function(tex, k)
            local _, _, _, a1 = Color(top)
            local _, _, _, a2 = Color(bottom)
            Vertical(tex, top, bottom, (ta or a1) * k, (ba or a2) * k)
        end
    end

    -- A shape `inset` in from the frame with its corners cut `c` on the
    -- slant: its top color, then the bands down it ({ key, alpha } under
    -- the top, at the middle and at the foot). Held by anchors alone, so
    -- it fits any size with no work on a resize. Returns its pieces.
    local function Shape(inset, c, sub, topKey, topA, fadeKey, fadeA, midKey, midA, footKey, footA, fadeH)
        local got = { corners = {} }
        for i, corner in ipairs(CORNERS) do
            local tex = Tex("BACKGROUND", sub)
            tex:SetSize(math.max(c, 0.01), math.max(c, 0.01))
            tex:SetPoint(corner[1], frame, corner[1], corner[2] * inset, corner[3] * inset)
            tex:SetTexture(Glass.MEDIA .. "cut_fill")
            tex:SetTexCoord(corner[4], corner[5], corner[6], corner[7])
            got.corners[i] = Paint(tex, i <= 2 and Tint(topKey, topA) or Tint(footKey, footA))
            if c <= 0 then tex:Hide() end
        end
        local top = Tex("BACKGROUND", sub)
        top:SetPoint("TOPLEFT", frame, "TOPLEFT", inset + c, -inset)
        top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(inset + c), -inset)
        top:SetHeight(math.max(c, 0.01))
        Paint(top, Flat(topKey, topA))
        if c <= 0 then top:Hide() end
        local foot = Tex("BACKGROUND", sub)
        foot:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset + c, inset)
        foot:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(inset + c), inset)
        foot:SetHeight(math.max(c, 0.01))
        Paint(foot, Flat(footKey, footA))
        if c <= 0 then foot:Hide() end
        fadeH = fadeH or 0
        local fade = Tex("BACKGROUND", sub)
        fade:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -(inset + c))
        fade:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -inset, -(inset + c))
        fade:SetHeight(math.max(fadeH, 0.01))
        Paint(fade, Shade(topKey, fadeKey, topA, fadeA))
        if fadeH <= 0 then fade:Hide() end
        local upper = Tex("BACKGROUND", sub)
        upper:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -(inset + c + fadeH))
        upper:SetPoint("BOTTOMRIGHT", frame, "RIGHT", -inset, 0)
        Paint(upper, Shade(fadeKey, midKey, fadeA, midA))
        local lower = Tex("BACKGROUND", sub)
        lower:SetPoint("TOPLEFT", frame, "LEFT", inset, 0)
        lower:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset + c)
        Paint(lower, Shade(midKey, footKey, midA, footA))
        got.upper, got.lower, got.fade = upper, lower, fade
        return got
    end

    -- The gold rim, brightest at the top.
    local rimShape = Shape(0, cut, -8, "rimTop", nil, "rimUpper", nil, "rimMid", nil, "rimBottom", nil, S(24))
    for _, tex in ipairs(body.pieces) do body.edges[#body.edges + 1] = tex end
    -- The rim and the dark line inside it, put out while the window sits
    -- inside the one window (body:SetHosted), so its rim is not doubled.
    body.rimPieces = {}
    for _, tex in ipairs(body.pieces) do body.rimPieces[#body.rimPieces + 1] = tex end
    -- The See-Through edge: a thin gold line round the whole panel, put
    -- out while the glass is whole and shown while it is faded.
    local function SeeEdge(tex, paint)
        body.seeEdges[#body.seeEdges + 1] = tex
        body.pieces[#body.pieces + 1] = tex
        paint(tex)
        tex:SetAlpha(0)
    end
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
        { "TOPLEFT", "BOTTOMLEFT", "v" }, { "TOPRIGHT", "BOTTOMRIGHT", "v" } }) do
        local edge = Tex("BORDER", -6)
        if side[3] == "h" then
            edge:SetPoint(side[1], frame, side[1], cut, 0)
            edge:SetPoint(side[2], frame, side[2], -cut, 0)
            edge:SetHeight(px)
        else
            edge:SetPoint(side[1], frame, side[1], 0, -cut)
            edge:SetPoint(side[2], frame, side[2], 0, cut)
            edge:SetWidth(px)
        end
        SeeEdge(edge, function(tex)
            local r, g, b, a = Color("rimUpper")
            tex:SetColorTexture(r, g, b, a * Glass.SEE_EDGE)
        end)
    end
    if cut > 0 and Glass.HasArt("cut_edge") then
        for _, corner in ipairs(CORNERS) do
            local slant = Tex("BORDER", -6)
            slant:SetSize(cut, cut)
            slant:SetPoint(corner[1], frame, corner[1], 0, 0)
            slant:SetTexture(Glass.MEDIA .. "cut_edge")
            slant:SetTexCoord(corner[4], corner[5], corner[6], corner[7])
            SeeEdge(slant, function(tex)
                local r, g, b, a = Color("rimUpper")
                tex:SetVertexColor(r, g, b, a * Glass.SEE_EDGE)
            end)
        end
    end
    -- A dark line inside the rim, then the glass.
    local before = #body.pieces
    Shape(rim, math.max(0, cut - rim / 2), -7, "rimDark", nil, "rimDark", nil, "rimDark", nil, "rimDark", nil)
    for i = before + 1, #body.pieces do body.rimPieces[#body.rimPieces + 1] = body.pieces[i] end
    local glass = Shape(2 * rim, math.max(0, cut - rim), -6, "bodyTop", alpha,
        "bodyUpper", alpha, "bodyMid", midAlpha, "bodyBottom", alpha, Glass.BODY_FADE)
    body.corners, body.upper, body.lower, body.fade = glass.corners, glass.upper, glass.lower, glass.fade
    -- The top's light fades over Glass.BODY_FADE, never more than a
    -- fifth of the glass, so a short panel shades as it does today.
    if glass.fade and glass.upper then
        local inset = 2 * rim
        glass.upper:ClearAllPoints()
        glass.upper:SetPoint("TOPLEFT", glass.fade, "BOTTOMLEFT")
        glass.upper:SetPoint("BOTTOMRIGHT", frame, "RIGHT", -inset, 0)
        local function Fade()
            local h = (frame:GetHeight() or 0) - 2 * inset
            glass.fade:SetHeight(math.max(0.01, math.min(Glass.BODY_FADE, h / 5)))
        end
        Fade()
        KeepHook(frame, "OnSizeChanged", Fade)
    end
    body.rim = rimShape

    -- A light line just inside the top of the glass, and a little sheen
    -- under it, fading to nothing.
    local topLight = Tex("BACKGROUND", -3)
    topLight:SetPoint("TOPLEFT", frame, "TOPLEFT", 2 * rim + cut, -2 * rim)
    topLight:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(2 * rim + cut), -2 * rim)
    topLight:SetHeight(rim)
    body.inner = Paint(topLight, Flat("topLight"))
    local sheen = Tex("BACKGROUND", -4)
    sheen:SetPoint("TOPLEFT", frame, "TOPLEFT", 2 * rim + cut, -2 * rim)
    sheen:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(2 * rim + cut), -2 * rim)
    sheen:SetHeight(Glass.SHEEN)
    local _, _, _, sheenAlpha = Color("sheen")
    body.sheen = Paint(sheen, Shade("sheen", "sheen", sheenAlpha, 0))

    -- Light caught in the glass along its gold rim (FILE_VERSION 18),
    -- strongest at the top, gone a little way in. At each corner the light
    -- of the two sides meets on a slant from the corner cut, as two beveled
    -- edges meet, so no corner is left dark and none is lit twice.
    do
        local inset, c = 2 * rim, math.max(0, cut - rim)
        local W = Glass.RIM_GLOW_SIDE
        -- A ramp across a piece: from `lo` at its left (or foot) to `hi` at
        -- its right (or top), as parts of the color's own alpha.
        local function Ramp(key, across, lo, hi, art)
            return function(tex, k)
                local r, g, b, a = Color(key)
                if not art then tex:SetColorTexture(1, 1, 1, 1) end
                local ok = type(tex.SetGradient) == "function" and pcall(tex.SetGradient, tex,
                    across and "HORIZONTAL" or "VERTICAL", MakeColor(r, g, b, a * lo * k), MakeColor(r, g, b, a * hi * k))
                if not ok then
                    if art then
                        tex:SetVertexColor(r, g, b, a * (lo + hi) / 2 * k)
                    else
                        tex:SetColorTexture(r, g, b, a * (lo + hi) / 2 * k)
                    end
                end
            end
        end
        local OPPOSITE = { TOPLEFT = "BOTTOMRIGHT", TOPRIGHT = "BOTTOMLEFT",
            BOTTOMLEFT = "TOPRIGHT", BOTTOMRIGHT = "TOPLEFT" }
        -- A piece at a corner, from (u0, v0) to (u1, v1) in from the glass's
        -- corner: u along the top or foot, v down or up the side.
        local function Piece(corner, u0, v0, u1, v1, paint, coords)
            if u1 - u0 <= 0.01 or v1 - v0 <= 0.01 then return nil end
            local tex = Tex("BACKGROUND", -5)
            local point, sx, sy = corner[1], corner[2], corner[3]
            tex:SetPoint(point, frame, point, sx * (inset + u0), sy * (inset + v0))
            tex:SetPoint(OPPOSITE[point], frame, point, sx * (inset + u1), sy * (inset + v1))
            if coords then
                tex:SetTexture(Glass.MEDIA .. "cut_fill")
                tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
            end
            return Paint(tex, paint)
        end
        local pieces = {}
        local function Keep(tex) if tex then pieces[#pieces + 1] = tex end end
        local mitre = cutArt and c > 0
        for _, corner in ipairs(CORNERS) do
            local top = corner[3] < 0
            local key = top and "rimGlow" or "rimGlowFoot"
            local H = top and Glass.RIM_GLOW or Glass.RIM_GLOW_FOOT
            local left = corner[2] > 0
            -- The side's light: full at u = 0, gone at u = W; on the screen
            -- its left is u = 0 at a left corner, the far end at a right one.
            local function Side(u0, u1, art)
                local a0, a1 = 1 - u0 / W, 1 - u1 / W
                if left then return Ramp("rimGlowSide", true, a0, a1, art) end
                return Ramp("rimGlowSide", true, a1, a0, art)
            end
            -- The top's or foot's light: full at v = 0, gone at v = H; the
            -- screen's foot is v = 0 at a foot corner, the far end at a top.
            local function Edge(v0, v1, art)
                local a0, a1 = 1 - v0 / H, 1 - v1 / H
                if top then return Ramp(key, false, a1, a0, art) end
                return Ramp(key, false, a0, a1, art)
            end
            local l, r, t, b = corner[4], corner[5], corner[6], corner[7]
            if mitre then
                -- Where the slant from the corner cut to (W, H) leaves the cut.
                local us, vs = c * W / (W + H), c * H / (W + H)
                -- The two bits of the cut corner, each lit by its own side.
                Keep(Piece(corner, 0, vs, us, c, Side(0, us, true), { l, r, t, b }))
                Keep(Piece(corner, us, 0, c, vs, Edge(0, vs, true), { l, r, t, b }))
                -- Beside them, a side's light and a top's or foot's light.
                Keep(Piece(corner, 0, c, us, H, Side(0, us)))
                Keep(Piece(corner, c, 0, W, vs, Edge(0, vs)))
                -- The square where they meet, cut on the slant: the side's
                -- half on the side, the top's or foot's half along it.
                Keep(Piece(corner, us, vs, W, H, Side(us, W, true), { r, l, t, b }))
                Keep(Piece(corner, us, vs, W, H, Edge(vs, H, true), { l, r, b, t }))
            else
                -- No cut art: square corners, each side's light to the corner.
                Keep(Piece(corner, 0, 0, W, H, Side(0, W)))
            end
        end
        -- The straight runs between the corners.
        local run = Tex("BACKGROUND", -5)
        run:SetPoint("TOPLEFT", frame, "TOPLEFT", inset + W, -inset)
        run:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(inset + W), -inset)
        run:SetHeight(Glass.RIM_GLOW)
        Keep(Paint(run, Shade("rimGlow", "rimGlow", nil, 0)))
        local foot = Tex("BACKGROUND", -5)
        foot:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset + W, inset)
        foot:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(inset + W), inset)
        foot:SetHeight(Glass.RIM_GLOW_FOOT)
        Keep(Paint(foot, Shade("rimGlowFoot", "rimGlowFoot", 0, nil)))
        for _, side in ipairs({ { "LEFT", 1, Ramp("rimGlowSide", true, 1, 0) },
            { "RIGHT", -1, Ramp("rimGlowSide", true, 0, 1) } }) do
            local tex = Tex("BACKGROUND", -5)
            tex:SetPoint("TOP" .. side[1], frame, "TOP" .. side[1], side[2] * inset, -(inset + Glass.RIM_GLOW))
            tex:SetPoint("BOTTOM" .. side[1], frame, "BOTTOM" .. side[1], side[2] * inset, inset + Glass.RIM_GLOW_FOOT)
            tex:SetWidth(W)
            Keep(Paint(tex, side[3]))
        end
        body.rimGlow = pieces
        -- Inside the one window the rim is put out, and its light with it.
        for _, tex in ipairs(pieces) do body.rimPieces[#body.rimPieces + 1] = tex end
    end

    function body:Each(fn)
        for _, tex in ipairs(self.pieces) do fn(tex) end
    end
    local rimPiece = {}
    for _, tex in ipairs(body.rimPieces) do rimPiece[tex] = true end
    body.visible = true
    function body:SetShown(shown)
        self.visible = shown and true or false
        self:Each(function(tex) tex:SetShown(shown and not (self.hosted and rimPiece[tex])) end)
        if self.shadow then self.shadow:SetShown(shown) end
    end
    --- Inside the one window (its trim put out of sight) the window wears
    --- no gold rim of its own: the one window's rim is round it already.
    function body:SetHosted(hosted)
        self.hosted = hosted and true or false
        for _, tex in ipairs(self.rimPieces) do tex:SetShown(self.visible and not self.hosted) end
    end
    --- How much of the body shows, 0 to 1: every piece painted again at
    --- that strength, the shadow with it. Faded, the gold See-Through edge
    --- shows; whole, it is put out.
    function body:SetAlpha(value)
        value = math.max(0, math.min(1, tonumber(value) or 1))
        self.shown = value
        for _, paint in ipairs(self.paints) do paint(value) end
        local edge = (value > 0 and value < 0.99) and 1 or 0
        for _, tex in ipairs(self.seeEdges) do tex:SetAlpha(edge) end
        if self.shadow then self.shadow:SetAlpha(value) end
    end
    function body:GetAlpha() return self.shown end
    return body
end

--- A window or panel that stands on its own on the screen (not a piece
--- inside another window): its flat fill becomes a glass body.
function Glass.OnItsOwn(frame)
    if type(frame) ~= "table" or type(frame.GetParent) ~= "function" then return false end
    local ok, parent = pcall(frame.GetParent, frame)
    if not ok then return false end
    return parent == nil or parent == rawget(_G, "UIParent")
end

--- The flat fill under a glass body keeps its place in the house code, so
--- a panel that fades its glass (Kills & Loot's See-Through) still can: the
--- fill paints nothing, and its alpha and shown state go to the body.
function Glass.Follow(texture, body)
    if type(texture) ~= "table" or type(body) ~= "table" or rawget(texture, "glassFollow") then return end
    texture.glassFollow = body
    local setColor, setAlpha = texture.SetColorTexture, texture.SetAlpha
    local show, hide, setShown = texture.Show, texture.Hide, texture.SetShown
    pcall(setColor, texture, 0, 0, 0, 0)
    texture.SetColorTexture = function(self) return setColor(self, 0, 0, 0, 0) end
    texture.SetGradient = function() end
    texture.SetAlpha = function(self, value)
        setAlpha(self, value)
        body:SetAlpha(value)
    end
    texture.Show = function(self) show(self); body:SetShown(true) end
    texture.Hide = function(self) hide(self); body:SetShown(false) end
    texture.SetShown = function(self, shown) setShown(self, shown); body:SetShown(shown and true or false) end
end

--- A soft shadow round `frame`, drawn behind it and never under it, so the
--- world seen through the glass is not darkened. Blackthornes UI's blurred
--- box art, cut into cells anchored to the frame's edges.
function Glass.Shadow(frame, sigma, drop)
    if not Glass.HasArt("shadow_corner") then return nil end
    sigma = sigma or Glass.SHADOW_SIGMA / 2
    drop = drop or Glass.SHADOW_DROP
    local reach = 2 * sigma
    local r, g, b, a = Color("shadow")
    local pieces = {}

    local function U(inside)
        inside = math.max(-reach, math.min(reach, inside))
        return (inside / sigma + 2) / 4
    end
    local across = {
        { "LEFT", -reach, "LEFT", 0, -reach, 0, false },
        { "LEFT", 0, "LEFT", reach, 0, reach, true },
        { "LEFT", reach, "RIGHT", -reach, reach, reach, true },
        { "RIGHT", -reach, "RIGHT", 0, reach, 0, true },
        { "RIGHT", 0, "RIGHT", reach, 0, -reach, false },
    }
    local tall = {
        { "TOP", reach - drop, "TOP", 0, -reach, -drop, false },
        { "TOP", 0, "TOP", -drop, -drop, 0, true },
        { "TOP", -drop, "TOP", -drop - reach, 0, reach, true },
        { "TOP", -drop - reach, "BOTTOM", reach - drop, reach, reach, true },
        { "BOTTOM", reach - drop, "BOTTOM", 0, reach, drop, true },
        { "BOTTOM", 0, "BOTTOM", -drop, drop, 0, false },
        { "BOTTOM", -drop, "BOTTOM", -drop - reach, 0, -reach, false },
    }
    for _, x in ipairs(across) do
        for _, y in ipairs(tall) do
            local under = x[7] and y[7]
            local width = (x[3] == x[1]) and (x[4] - x[2]) or nil
            local height = (y[3] == y[1]) and (y[2] - y[4]) or nil
            if not under and (width == nil or width > 0) and (height == nil or height > 0) then
                local tex = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
                tex:SetTexture(Glass.MEDIA .. "shadow_corner")
                tex:SetPoint("TOPLEFT", frame, y[1] .. x[1], x[2], y[2])
                tex:SetPoint("BOTTOMRIGHT", frame, y[3] .. x[3], x[4], y[4])
                tex:SetTexCoord(U(x[5]), U(x[6]), U(y[5]), U(y[6]))
                tex:SetVertexColor(r, g, b, a)
                pieces[#pieces + 1] = tex
            end
        end
    end
    -- The cut corners (FILE_VERSION 13). The cells under the frame are left
    -- out, and with them the small corner the glass leaves cut on the
    -- slant, which showed as a pale square in the shadow. Each corner gets
    -- the shadow back outside the slant: the corner art turned round, in
    -- the shadow's strength at that spot.
    local body = rawget(frame, "glassBody")
    local cut = type(body) == "table" and tonumber(body.cut) or 0
    if cut > 0 and Glass.HasArt("cut_fill") then
        local function G(inside)
            inside = math.max(-reach, math.min(reach, inside))
            return Glass.Phi(inside / sigma)
        end
        for i, corner in ipairs(CORNERS) do
            local tex = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
            tex:SetSize(cut, cut)
            tex:SetPoint(corner[1], frame, corner[1], 0, 0)
            tex:SetTexture(Glass.MEDIA .. "cut_fill")
            tex:SetTexCoord(corner[5], corner[4], corner[7], corner[6])
            -- Taken at the middle of the cut-off corner: a third of the cut
            -- in from each edge, the shadow's box `drop` lower.
            local down = i <= 2 and (cut / 3 - drop) or (cut / 3 + drop)
            tex.glassStrength = G(cut / 3) * G(down)
            tex:SetVertexColor(r, g, b, a * tex.glassStrength)
            pieces[#pieces + 1] = tex
        end
    end

    function pieces:SetShown(shown)
        for _, tex in ipairs(self) do tex:SetShown(shown) end
    end
    -- Its tint put down again at `value` of its strength (a texture's own
    -- alpha may not multiply its tint's in game).
    function pieces:SetAlpha(value)
        value = math.max(0, math.min(1, tonumber(value) or 1))
        for _, tex in ipairs(self) do
            tex:SetVertexColor(r, g, b, a * (rawget(tex, "glassStrength") or 1) * value)
        end
    end
    return pieces
end

--- The normal curve's share below `t` blur widths (an approximation good
--- to a millionth), as the shadow art is drawn.
function Glass.Phi(t)
    local x = math.abs(t) / math.sqrt(2)
    local k = 1 / (1 + 0.3275911 * x)
    local erf = 1 - (((((1.061405429 * k - 1.453152027) * k) + 1.421413741) * k - 0.284496736) * k
        + 0.254829592) * k * math.exp(-x * x)
    return t >= 0 and (1 + erf) / 2 or (1 - erf) / 2
end

--------------------------------------------------------------------------------
-- Gems
--------------------------------------------------------------------------------

--- A small round glass gem on `button`: the red close gem (a bold white X)
--- or a grey one (fold, swap) whose own mark stays, over a smoky dark disc
--- a pixel wider. Under the mouse it brightens, and the close gem takes a
--- gold edge. Returns the button with .Light.
function Glass.Gem(button, kind, size)
    size = type(size) == "number" and size > 0 and size or Glass.GEM
    button:SetSize(size, size)
    local round = Glass.HasArt("disc") and Glass.HasArt("ring")
    local close = kind == "close"
    -- Lit as Blackthornes UI's gems: a disc in the rim's color with the
    -- light in its body over it. An older Blackthornes UI has no such art:
    -- the disc is then one flat color.
    local lit = round and Glass.HasArt("gem_light") and Glass.HasArt("gem_shine")
    local fillKey = lit and (close and "closeRim" or "foldRim") or (close and "closeFill" or "foldFill")
    local edgeKey = close and "closeEdge" or "foldEdge"

    local disc = button:CreateTexture(nil, "ARTWORK", nil, 3)
    disc:SetAllPoints(button)
    local ring = button:CreateTexture(nil, "ARTWORK", nil, 5)
    ring:SetAllPoints(button)
    if round then
        disc:SetTexture(Glass.MEDIA .. "disc")
        ring:SetTexture(Glass.MEDIA .. "ring")
    end
    local inner
    if lit and not close then
        -- A glass gem's ring lies outside it, two pixels wide, as the red
        -- gem's dark ring does: the ring's art twice, a pixel apart.
        inner = button:CreateTexture(nil, "ARTWORK", nil, 5)
        inner:SetTexture(Glass.MEDIA .. "ring")
        local px = Glass.Pixel(button)
        ring:ClearAllPoints()
        ring:SetPoint("TOPLEFT", button, "TOPLEFT", -2 * px, 2 * px)
        ring:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2 * px, -2 * px)
        inner:SetPoint("TOPLEFT", button, "TOPLEFT", -px, px)
        inner:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", px, -px)
        button.glassInnerRing = inner
    end
    if round and not close then
        local backing = button:CreateTexture(nil, "ARTWORK", nil, 1)
        local px = Glass.Pixel(button)
        backing:SetPoint("TOPLEFT", button, "TOPLEFT", -px, px)
        backing:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", px, -px)
        backing:SetTexture(Glass.MEDIA .. "disc")
        backing:SetVertexColor(Color("foldBacking"))
        button.glassBacking = backing
    end
    if lit then
        local light = button:CreateTexture(nil, "ARTWORK", nil, 4)
        light:SetAllPoints(button)
        light:SetTexture(Glass.MEDIA .. "gem_light")
        light:SetVertexColor(Color(close and "closeLight" or "foldLight"))
        local shine = button:CreateTexture(nil, "ARTWORK", nil, 6)
        shine:SetAllPoints(button)
        shine:SetTexture(Glass.MEDIA .. "gem_shine")
        shine:SetVertexColor(Color(close and "closeShine" or "foldShine"))
        button.glassLight, button.glassShine = light, shine
        if close then
            -- A thin dark ring round the red gem, two pixels out.
            local out = 2 * Glass.Pixel(button)
            local outline = button:CreateTexture(nil, "ARTWORK", nil, 2)
            outline:SetPoint("TOPLEFT", button, "TOPLEFT", -out, out)
            outline:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", out, -out)
            outline:SetTexture(Glass.MEDIA .. "disc")
            outline:SetVertexColor(Color("closeOutline"))
            button.glassOutline = outline
        end
    end
    local function Paint(p)
        local r, g, b, a = Color(fillKey)
        -- The lit red gem keeps its body; only its edge turns gold.
        local lift = (close and lit) and 0 or close and 0.15 or 0.08
        if round then
            disc:SetVertexColor(r, g, b, math.min(1, a + lift * p))
            if close and p > 0 then
                local gr, gg, gb = Color("accentHi")
                ring:SetVertexColor(gr, gg, gb, math.min(1, p))
            else
                ring:SetVertexColor(Color(edgeKey))
            end
            if inner then inner:SetVertexColor(Color(edgeKey)) end
        else
            disc:SetColorTexture(r, g, b, math.min(1, a + lift * p))
            ring:SetColorTexture(0, 0, 0, 0)
        end
    end
    Paint(0)

    if close then
        local cross = button:CreateTexture(nil, "OVERLAY", nil, 3)
        cross:SetPoint("CENTER")
        if Glass.HasArt("close_x") then
            cross:SetSize(size * Glass.CLOSE_MARK, size * Glass.CLOSE_MARK)
            cross:SetTexture(Glass.MEDIA .. "close_x")
            cross:SetVertexColor(Color("gemMark"))
        elseif Glass.HasArt("cross") then
            -- A Blackthornes UI from before close_x: its thinner X, drawn
            -- big enough to span about as much of the gem.
            cross:SetSize(size * 1.05, size * 1.05)
            cross:SetTexture(Glass.MEDIA .. "cross")
            cross:SetVertexColor(Color("gemMark"))
        else
            cross:SetColorTexture(Color("gemMark"))
            cross:SetSize(size * 0.4, Glass.Pixel(button) * 2)
        end
        button.cross = cross
    end

    button.disc, button.ring, button.PaintGlass = disc, ring, Paint
    button.Light = Paint
    return button
end

--- Turn a house gem the fold or swap code drew into a glass one: its glow
--- and metal go out, its mark stays, in the close X's white, on a grey
--- glass disc.
function Glass.RestyleGem(button, beside, kind, size)
    if type(button) ~= "table" or rawget(button, "glassGem") then return button end
    button.glassGem = true
    for _, region in ipairs(Regions(button)) do
        local layer = type(region.GetDrawLayer) == "function" and region:GetDrawLayer()
        if layer == "OVERLAY" then
            if type(region.SetColorTexture) == "function" and type(region.GetTexture) == "function"
                and not region:GetTexture() then
                region:SetColorTexture(Color("gemMark"))
            elseif type(region.SetVertexColor) == "function" then
                region:SetVertexColor(Color("gemMark"))
            end
        else
            Quiet(region)
        end
    end
    Glass.Gem(button, kind or "fold", size)
    -- The house code lights its own gem art under the mouse; light the glass.
    if type(button.HookScript) == "function" then
        pcall(button.HookScript, button, "OnEnter", function(self) self.PaintGlass(1) end)
        pcall(button.HookScript, button, "OnLeave", function(self) self.PaintGlass(0) end)
    end
    if beside then
        button:ClearAllPoints()
        local width
        pcall(function() width = beside:GetWidth() end)
        if type(width) ~= "number" then width = Glass.GEM end
        button:SetPoint("CENTER", beside, "CENTER", -(width / 2 + Glass.GEM / 2 + Glass.GEM_GAP), 0)
    end
    return button
end

--- Turn a round See-Through button (Farmer's SeeThrough.Round, Tradeskills'
--- GoldGoalUI.MakeRound) into a glass gem beside the others: a grey glass
--- disc with the house button's ring (`seeRing`) on it in the close X's
--- white, empty while off and with its left half gold while see-through
--- (the house code shows the half, HouseKit.PaintSee). A button from
--- before the ring's art gets a thin ring with the gold half inside it, as
--- before. Under the mouse the disc lights, as the fold gem's does.
function Glass.RestyleRound(button)
    if type(button) ~= "table" or rawget(button, "glassGem") then return button end
    if not (Glass.HasArt("disc") and Glass.HasArt("ring")) then return button end
    button.glassGem = true
    Quiet(rawget(button, "back"))
    Quiet(rawget(button, "face"))
    -- The house look's gold gem, when the button was made with it.
    local house = rawget(button, "seeGem")
    if type(house) == "table" then
        Quiet(house.glow)
        Quiet(house.face)
        Quiet(house.lit)
    end
    Glass.Gem(button, "fold")
    local ring = rawget(button, "seeRing")
    local size = Glass.GEM * 0.5
    local radius = size / 2
    if ring then
        -- Drawn over the whole gem, the ring grows with it; the half fills
        -- it to its inside edge (tools/make_gem_marks.py).
        ring:SetVertexColor(Color("gemMark"))
        pcall(ring.SetDrawLayer, ring, "OVERLAY", 2)
        radius = Glass.GEM * 4.4 / 24
    else
        local mark = button:CreateTexture(nil, "OVERLAY", nil, 2)
        mark:SetPoint("CENTER")
        mark:SetSize(size, size)
        mark:SetTexture(Glass.MEDIA .. "ring")
        mark:SetVertexColor(Color("gemMark"))
        button.seeMark = mark
    end
    local half = rawget(button, "half")
    if half then
        half:ClearAllPoints()
        half:SetPoint("RIGHT", button, "CENTER", 0, 0)
        half:SetSize(radius, radius * 2)
        half:SetTexture(Glass.MEDIA .. "disc")
        half:SetTexCoord(0, 0.5, 0, 1)
        pcall(half.SetDrawLayer, half, "OVERLAY", ring and 1 or 3)
    end
    if type(button.HookScript) == "function" then
        pcall(button.HookScript, button, "OnEnter", function(self) self.PaintGlass(1) end)
        pcall(button.HookScript, button, "OnLeave", function(self) self.PaintGlass(0) end)
    end
    return button
end

--------------------------------------------------------------------------------
-- Picked
--------------------------------------------------------------------------------

--- The choice picked on a pick bar or a set of view tabs: a gold tint,
--- brighter at the top, with near-white words (mockup 10's Farm and Loot).
--- Greyed, the tint is faint.
function Glass.PaintPicked(fill, label, greyed)
    if fill then
        fill:Show()
        local r, g, b = Color("accent")
        local top, bottom = greyed and 0.08 or 0.20, greyed and 0.03 or 0.08
        Vertical(fill, { r, g, b, top }, { r, g, b, bottom })
    end
    if label then label:SetTextColor(Color(greyed and "muted" or "accentHi")) end
end

--- A short gold line along the foot of a pick bar's picked choice, as
--- under an open tab (FILE_VERSION 14). Every other choice's line is put
--- away, and so is the picked one's while the bar is greyed out.
function Glass.MarkPicked(bar)
    if type(bar) ~= "table" or type(rawget(bar, "segments")) ~= "table" then return end
    local greyed = rawget(bar, "greyed")
    local picked = rawget(bar, "picked")
    for _, segment in ipairs(bar.segments) do
        local line = rawget(segment, "glassUnder")
        local on = Glass.On() and not greyed and picked ~= nil and segment.value == picked
            and segment:IsShown()
        if on and not line then
            line = segment:CreateTexture(nil, "ARTWORK")
            line:SetPoint("BOTTOMLEFT", segment, "BOTTOMLEFT", 0, 0)
            line:SetPoint("BOTTOMRIGHT", segment, "BOTTOMRIGHT", 0, 0)
            line:SetHeight(1)
            line:SetColorTexture(Color("accent"))
            segment.glassUnder = line
        end
        if line then line:SetShown(on and true or false) end
    end
end

--------------------------------------------------------------------------------
-- Three steps of glass (FILE_VERSION 18)
--------------------------------------------------------------------------------

-- The nearest window body round `frame`, so a See-Through fade dims a sunk
-- or raised part with the glass it sits in, and the frame it belongs to.
local function BodyOf(frame)
    local p, depth = frame, 0
    while type(p) == "table" and depth < 16 do
        local body = rawget(p, "glassBody")
        if type(body) == "table" and type(body.paints) == "table" then return body, p end
        if type(p.GetParent) ~= "function" then return nil end
        p = p:GetParent()
        depth = depth + 1
    end
end

--- Paint a part's pieces now and again whenever the body round it fades.
function Glass.Follow2(frame, paints)
    for _, paint in ipairs(paints) do paint(1) end
    local function Join()
        if rawget(frame, "glassJoined") then return end
        local body = BodyOf(frame)
        if not body then return end
        frame.glassJoined = true
        for _, paint in ipairs(paints) do
            body.paints[#body.paints + 1] = paint
            paint(body.shown or 1)
        end
    end
    Join()
    if not rawget(frame, "glassJoined") and type(frame.HookScript) == "function" then
        pcall(frame.HookScript, frame, "OnShow", Join)
    end
end

local function Line(frame, anchor, side, key, sublevel)
    local px = Glass.Pixel(frame)
    local tex = frame:CreateTexture(nil, "BACKGROUND", nil, sublevel or 7)
    tex:SetPoint(side .. "LEFT", anchor, side .. "LEFT")
    tex:SetPoint(side .. "RIGHT", anchor, side .. "RIGHT")
    tex:SetHeight(px)
    pcall(tex.SetSnapToPixelGrid, tex, true)
    pcall(tex.SetTexelSnappingBias, tex, 0)
    return function(k)
        local r, g, b, a = Color(key)
        tex:SetColorTexture(r, g, b, a * k)
    end, tex
end

local function Area(frame, opts, sublevel, host)
    local l, r, t, b = opts.left or 0, opts.right or 0, opts.top or 0, opts.bottom or 0
    local fill = (host or frame):CreateTexture(nil, "BACKGROUND", nil, sublevel)
    fill:SetPoint("TOPLEFT", frame, "TOPLEFT", -l, t)
    if opts.height then
        fill:SetPoint("TOPRIGHT", frame, "TOPRIGHT", r, t)
        fill:SetHeight(opts.height)
    elseif type(opts.to) == "table" then
        -- Down to the top of another frame (a band right on a list).
        fill:SetPoint("BOTTOMRIGHT", opts.to, "TOPRIGHT", r, 0)
    else
        fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", r, -b)
    end
    return fill
end

-- Tab strips along a window's top (their hairline is `base`), so a raised
-- band right under one takes the hairline's place.
Glass.strips = setmetatable({}, { __mode = "k" })
Glass.bands = setmetatable({}, { __mode = "k" })

--- A part sunk a step into the glass (a list, a well): darker, a soft
--- shadow inside its top edge and a faint light along its foot, as light
--- from above falls into it. opts.left, .right, .top, .bottom reach past
--- the frame's edges; opts.fill = false keeps the frame's own fill and
--- opts.lip = false leaves the light off its foot. opts.host draws the
--- pieces on that frame (the list's parent), under words the parent shows
--- over the list (a "working it out" line), shown while the list is.
--- Once per frame, and never inside a part already sunk.
function Glass.Sink(frame, opts)
    if not Glass.On() or type(frame) ~= "table" or rawget(frame, "glassSunk") then return end
    local p, depth = type(frame.GetParent) == "function" and frame:GetParent() or nil, 0
    while type(p) == "table" and depth < 16 do
        if rawget(p, "glassSunk") then return end
        p = type(p.GetParent) == "function" and p:GetParent() or nil
        depth = depth + 1
    end
    frame.glassSunk = true
    opts = opts or {}
    local host = type(opts.host) == "table" and opts.host or frame
    local area = Area(frame, opts, -8, host)
    frame.glassWell = area
    frame.glassWellPad = { opts.right or 0, opts.bottom or 0 }
    local paints = {}
    if opts.fill ~= false then
        paints[#paints + 1] = function(k)
            local r, g, b, a = Color("sunk")
            area:SetColorTexture(r, g, b, a * k)
        end
    else
        area:SetColorTexture(0, 0, 0, 0)
    end
    local pieces = { area }
    local paint, piece = Line(host, area, "TOP", "sunkShade")
    paints[#paints + 1], pieces[#pieces + 1] = paint, piece
    -- A list's well ends at its last row, whose own line marks its foot.
    if opts.lip ~= false then
        paint, piece = Line(host, area, "BOTTOM", "sunkLip")
        paints[#paints + 1], pieces[#pieces + 1] = paint, piece
    end
    -- The soft shadow inside the top edge, fading out downward.
    local shadow = host:CreateTexture(nil, "BACKGROUND", nil, 6)
    pieces[#pieces + 1] = shadow
    shadow:SetPoint("TOPLEFT", area, "TOPLEFT")
    shadow:SetPoint("TOPRIGHT", area, "TOPRIGHT")
    shadow:SetHeight(Glass.SUNK_SHADOW)
    paints[#paints + 1] = function(k)
        local _, _, _, a = Color("sunkShadow")
        Vertical(shadow, "sunkShadow", "sunkShadow", a * k, 0)
    end
    -- A frame with its own edge: the top edge in shadow, so it reads sunk.
    local edges = rawget(frame, "borderTextures")
    if type(edges) == "table" and type(edges[1]) == "table" then
        local top = edges[1]
        paints[#paints + 1] = function(k)
            local r, g, b, a = Color("sunkShade")
            top:SetColorTexture(r, g, b, a * k)
        end
    end
    -- Drawn on another frame: shown only while the list is, which its own
    -- Show, Hide and SetShown say even while its parent is hidden. Moved to
    -- another parent, the pieces go with it, or onto the list itself on a
    -- window's own glass; if they can't move, they go out until they can.
    if host ~= frame then
        local away = false
        local function Shown()
            local on = not away and type(frame.IsShown) == "function" and frame:IsShown() and true or false
            for _, tex in ipairs(pieces) do tex:SetShown(on) end
        end
        local function Moved()
            local parent = type(frame.GetParent) == "function" and frame:GetParent() or nil
            local to = type(parent) == "table" and not rawget(parent, "glassBody") and parent or frame
            if to ~= host then
                local moved = true
                for _, tex in ipairs(pieces) do
                    moved = moved and type(tex.SetParent) == "function" and pcall(tex.SetParent, tex, to)
                end
                if not moved then
                    for _, tex in ipairs(pieces) do
                        if type(tex.SetParent) == "function" then pcall(tex.SetParent, tex, host) end
                    end
                end
                away = not moved
                if moved then host = to end
            else
                away = false
            end
            Shown()
        end
        local hook = rawget(_G, "hooksecurefunc")
        if type(hook) == "function" then
            for _, method in ipairs({ "Show", "Hide", "SetShown" }) do pcall(hook, frame, method, Shown) end
            pcall(hook, frame, "SetParent", Moved)
        end
        KeepHook(frame, "OnShow", Shown)
        KeepHook(frame, "OnHide", Shown)
        Shown()
    end
    Glass.Follow2(frame, paints)
    return area
end

--- A part raised a step off the glass (a filter row, column headings, a
--- tab row): lighter, a light line along its top and a dark one along its
--- foot. opts as Glass.Sink, plus opts.height for a band along the top of
--- `frame` only, opts.to for a band down to the top of that frame (and as
--- wide as it), and opts.sublevel to sit over a sunk part's own fill. Where
--- a rule already sits along its top (a sunk well's edge), it draws no
--- light line of its own; a tab strip's hairline right above it is put out,
--- and its light line takes that place. opts.foot = false draws no dark
--- line along its foot (a band right on a sunk list, whose top edge is the
--- line there), and opts.rules lists lines the band stands in for, which
--- are put out.
function Glass.Raise(frame, opts)
    if not Glass.On() or type(frame) ~= "table" or rawget(frame, "glassRaised") then return end
    frame.glassRaised = true
    opts = opts or {}
    local sub = opts.sublevel or -8
    local area = Area(frame, opts, sub)
    local paints = { function(k)
        local r, g, b, a = Color("raised")
        area:SetColorTexture(r, g, b, a * k)
    end }
    local pieces = { area }
    if not (opts.line == false or rawget(frame, "glassSunk")) then
        paints[#paints + 1], pieces[#pieces + 1] = Line(frame, area, "TOP", "raisedLight", math.min(7, sub + 1))
    end
    if opts.foot ~= false then
        paints[#paints + 1], pieces[#pieces + 1] = Line(frame, area, "BOTTOM", "raisedShade", math.min(7, sub + 1))
    end
    frame.glassBandPieces = pieces
    -- A rule the band stands in for (the line under a row of headings):
    -- put out, so one line shows there, not three.
    for _, rule in ipairs(type(opts.rules) == "table" and opts.rules or {}) do
        if type(rule) == "table" and type(rule.SetAlpha) == "function" then rule:SetAlpha(0) end
    end
    Glass.Follow2(frame, paints)
    Glass.bands[frame] = area
    Glass.TidyRules()
    Glass.TidySoon()
    for _, script in ipairs({ "OnSizeChanged", "OnShow", "OnHide" }) do
        KeepHook(frame, script, Glass.TidyRules)
    end
    return area
end

--- Show or put out a raised band (a filter row that wrapped onto lines
--- beside a pane keeps its words on the flat glass, so no band crosses
--- the pane). The tab strip's line above comes back while it is out.
function Glass.RaiseShown(frame, shown)
    local pieces = type(frame) == "table" and rawget(frame, "glassBandPieces")
    if type(pieces) ~= "table" then return end
    shown = shown and true or false
    if rawget(frame, "glassBandShown") == shown then return end
    frame.glassBandShown = shown
    for _, piece in ipairs(pieces) do piece:SetShown(shown) end
    Glass.TidyRules()
end

--- A list's filter row and its column headings on raised bands, the
--- headings' band right on the list under them, whose top edge is then the
--- one line there (`rule`, the line under the headings, is put out).
--- `tight` when the headings sit right under the filter row, so the two
--- bands keep a thin gap.
function Glass.Bands(toolbar, headings, list, rule, tight)
    if toolbar then Glass.Raise(toolbar, { top = 5, bottom = tight and 3 or 5 }) end
    if headings and list then
        Glass.Raise(headings, { top = tight and 1 or 5, to = list, foot = false, rules = { rule } })
    end
end

--- Once more on the next frame, when both a band and the strip over it
--- have their places (they are often made in the same frame).
function Glass.TidySoon()
    local timer = rawget(_G, "C_Timer")
    if type(timer) == "table" and type(timer.After) == "function" then pcall(timer.After, 0, Glass.TidyRules) end
end

--- A tab strip's hairline is put out while a raised band shows right under
--- it (within Glass.RULE_NEAR), and back when none does, so the band's own
--- light line is the one line there. Runs when a band or a strip is laid
--- out, shown or hidden.
-- Whether `band` shows wherever `strip` does: every frame from the band up
-- to one the strip also sits in is shown.
local function ShowsWith(band, strip)
    local over, p, depth = {}, strip, 0
    while type(p) == "table" and depth < 16 and not over[p] do
        over[p] = true
        p = type(p.GetParent) == "function" and p:GetParent() or nil
        depth = depth + 1
    end
    p, depth = band, 0
    while type(p) == "table" and depth < 16 and not over[p] do
        if type(p.IsShown) == "function" and not p:IsShown() then return false end
        p = type(p.GetParent) == "function" and p:GetParent() or nil
        depth = depth + 1
    end
    return true
end

function Glass.TidyRules()
    for strip in pairs(Glass.strips) do
        local base = rawget(strip, "base")
        if type(base) == "table" and type(base.GetBottom) == "function" then
            local got, b, bl, br = pcall(function() return base:GetBottom(), base:GetLeft(), base:GetRight() end)
            local near = false
            for band, area in pairs(Glass.bands) do
                local ok, top, left, right = pcall(function()
                    return area:GetTop(), area:GetLeft(), area:GetRight()
                end)
                if got and ok and b and bl and br and top and left and right
                    and rawget(band, "glassBandShown") ~= false and ShowsWith(band, strip)
                    and b >= top - 1 and b - top <= Glass.RULE_NEAR and bl < right and br > left then
                    near = true
                end
            end
            base:SetAlpha(near and 0 or 1)
        end
    end
end

--- The picked row's thin light along its top, brightest by its gold edge.
function Glass.PickTop(row, shown)
    if not Glass.On() or type(row) ~= "table" then return end
    local line = rawget(row, "glassPickTop")
    if not line then
        if not shown then return end
        line = row:CreateTexture(nil, "ARTWORK", nil, 6)
        line:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        line:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
        line:SetHeight(Glass.Pixel(row))
        local r, g, b, a = Color("pickedTop")
        local r2, g2, b2, a2 = Color("pickedTopEnd")
        line:SetColorTexture(1, 1, 1, 1)
        local ok = type(line.SetGradient) == "function" and pcall(line.SetGradient, line, "HORIZONTAL",
            MakeColor(r, g, b, a), MakeColor(r2, g2, b2, a2))
        if not ok then line:SetColorTexture(r, g, b, (a + a2) / 2) end
        row.glassPickTop = line
    end
    line:SetShown(shown and true or false)
end

--- Rows inside a sunk list: the stripe, the row under the mouse and the
--- picked row take their own a step darker shade (`sunkAlt`, `sunkHover`,
--- `sunkActive`). Painted again only when a row's band changed.
local SUNK_BAND = { glassAlt = "sunkAlt", glassActive = "sunkActive" }
function Glass.SinkRows(list)
    if not Glass.On() or not rawget(list, "glassSunk") then return end
    local colors = Theme and Theme.colors
    if type(colors) ~= "table" then return end
    for _, row in ipairs(rawget(list, "rows") or {}) do
        local paint, bg = rawget(row, "bandPaint"), rawget(row, "background")
        local key = "glass"
        for band, sunk in pairs(SUNK_BAND) do
            if paint ~= nil and paint == colors[band] then key = sunk end
        end
        if type(bg) == "table" and key ~= "glass" and rawget(row, "glassSunkBand") ~= paint then
            local r, g, b, a = Color(key)
            bg:SetColorTexture(r, g, b, a)
            row.glassSunkBand = paint
        elseif key == "glass" then
            row.glassSunkBand = nil
        end
        local lit = rawget(row, "highlight")
        if type(lit) == "table" and not rawget(row, "glassSunkHover") then
            local r, g, b, a = Color("sunkHover")
            lit:SetColorTexture(r, g, b, a)
            row.glassSunkHover = true
        end
    end
end

--------------------------------------------------------------------------------
-- The window frame
--------------------------------------------------------------------------------

--- The window's name, in plain gold words inside its top left corner. Kept
--- as `trim.plate` (with `.label` and `:SetTitle`), as the house frame does.
local function Plate(trim, title, unseen)
    local plate = CreateFrame("Frame", nil, trim)
    plate:SetPoint("TOPLEFT", trim, "TOPLEFT", Glass.NAME_X, Glass.NAME_Y)
    plate:SetSize(1, 1)
    if unseen then plate:Hide() end

    local label = Theme.CreateLabel(plate, "normal", "accent", "LEFT")
    label:SetPoint("TOPLEFT", plate, "TOPLEFT", 0, 0)
    pcall(label.SetWordWrap, label, false)
    Glass.Shade(label, "accent", Glass.WORD_SHADOW_GOLD)
    plate.label = label

    function plate:SetTitle(text)
        text = text or ""
        local size = Theme.sizes and Theme.sizes.normal or 12
        pcall(label.SetFont, label, Theme.Font(), size + 1, "")
        label:SetText(text)
        local room
        pcall(function()
            local close = rawget(trim, "closeButton")
            room = trim:GetParent():GetWidth() - Glass.NAME_X - (close and Glass.GEM * 2 or Glass.NAME_X)
        end)
        local ok, width = pcall(label.GetStringWidth, label)
        if room and room > 0 and ok and type(width) == "number" and width > room then
            pcall(label.SetFont, label, Theme.Font(), Theme.sizes and Theme.sizes.small or 11, "")
        end
    end

    plate:SetTitle(title)
    return plate
end

local function CloseGem(trim, onClick)
    local close = CreateFrame("Button", nil, trim)
    Glass.Gem(close, "close")
    close:SetPoint("CENTER", trim, "TOPRIGHT", -Glass.GEM_X, Glass.GEM_Y)
    local L = ns.L or setmetatable({}, { __index = function(_, key) return key end })
    close:SetScript("OnEnter", function(self)
        self.PaintGlass(1)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L["Close"], 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    close:SetScript("OnLeave", function(self)
        self.PaintGlass(0)
        if GameTooltip then GameTooltip:Hide() end
    end)
    close:SetScript("OnClick", function() if onClick then onClick() end end)
    return close
end

--- Frame `frame` in glass: the same options and the same trim as
--- Titanforged:Dress, so a window built for one wears the other.
function Glass.Dress(frame, opts)
    opts = opts or {}

    -- The window's own flat fill gives way to the glass body (made already
    -- when the fill was, for a window on its own; see Glass.Follow).
    for _, region in ipairs(Regions(frame)) do
        -- A window on its own filled with "panel" (the one Settings window)
        -- gives way too, so its gold rim shows (FILE_VERSION 12).
        local key = rawget(region, "glassKey")
        if (key == "window" or (key == "panel" and Glass.OnItsOwn(frame)))
            and not rawget(region, "glassFollow") then Quiet(region) end
    end
    frame.glassBody = rawget(frame, "glassBody") or Glass.Body(frame)
    frame.glassShadow = rawget(frame, "glassShadow") or Glass.Shadow(frame)

    local trim = CreateFrame("Frame", nil, frame)
    trim:SetAllPoints(frame)
    local ok, level = pcall(frame.GetFrameLevel, frame)
    if ok and type(level) == "number" then trim:SetFrameLevel(level + (opts.level or 20)) end
    pcall(trim.EnableMouse, trim, false)
    trim.corners = {}
    trim.glass = true

    if opts.close then trim.closeButton = CloseGem(trim, opts.close) end
    -- No portrait: where a window wore one, its own contents start beside
    -- that corner, so the name stays unseen, as the house frame keeps it,
    -- and the addon's emblem sits there small instead. A window that leaves
    -- room for it (`opts.cornerName`, its short name, and `opts.cornerAt`,
    -- { x, y } from its top left) shows that name there instead.
    local corner = opts.portrait and type(opts.cornerName) == "string" and opts.cornerName or nil
    if corner then
        trim.plate = Plate(trim, corner, opts.unnamed)
        local at = type(opts.cornerAt) == "table" and opts.cornerAt or {}
        trim.plate:ClearAllPoints()
        trim.plate:SetPoint("TOPLEFT", trim, "TOPLEFT", at[1] or Glass.NAME_X, at[2] or Glass.NAME_Y)
        trim.cornerName = true
    elseif opts.title and opts.portrait and opts.nameBeside then
        -- A window that asks for it (`opts.nameBeside`) keeps the emblem
        -- and shows its name in gold just right of it (FILE_VERSION 11).
        trim.plate = Plate(trim, opts.title, opts.unnamed)
        trim.plate:ClearAllPoints()
        trim.plate:SetPoint("TOPLEFT", trim, "TOPLEFT", Glass.EMBLEM_X + Glass.EMBLEM / 2 + 8, Glass.NAME_Y)
    elseif opts.title then
        trim.plate = Plate(trim, opts.title, opts.portrait or opts.unnamed)
    end
    if opts.portrait and not corner then
        local media = ns.Titanforged and ns.Titanforged.MEDIA
            or ([[Interface\AddOns\%s\Media\Frame\]]):format(ADDON)
        local emblem = trim:CreateTexture(nil, "ARTWORK")
        emblem:SetSize(Glass.EMBLEM, Glass.EMBLEM)
        emblem:SetPoint("CENTER", trim, "TOPLEFT", Glass.EMBLEM_X, Glass.GEM_Y)
        emblem:SetTexture(media .. "Emblem")
        trim.emblem = emblem
    end

    frame.titan = trim
    Glass.KeepBelowBar(frame)

    -- Each addon puts its window's trim out of sight while the window sits
    -- inside the one window; its gold rim goes with it (FILE_VERSION 13).
    local body = rawget(frame, "glassBody")
    if type(body) == "table" and type(body.SetHosted) == "function" then
        local show, hide, setShown = trim.Show, trim.Hide, trim.SetShown
        trim.Show = function(self, ...)
            body:SetHosted(false)
            Glass.GripOver(frame, true)
            return show(self, ...)
        end
        trim.Hide = function(self, ...)
            body:SetHosted(true)
            Glass.GripOver(frame)
            return hide(self, ...)
        end
        trim.SetShown = function(self, shown, ...)
            body:SetHosted(not shown)
            Glass.GripOver(frame, shown)
            return setShown(self, shown, ...)
        end
    end
    -- The size grip, made after the frame, sits inside its bottom right
    -- corner: found the first time the window shows.
    if type(frame.HookScript) == "function" then
        pcall(frame.HookScript, frame, "OnShow", function(self) Glass.TuckGrip(self) end)
    end
    return trim
end

--------------------------------------------------------------------------------
-- The size grip inside the corner (FILE_VERSION 13)
--------------------------------------------------------------------------------

-- The house hangs a window's size grip under its bottom right corner (or
-- beside it), on the house frame's wide rim. Glass has a thin rim with the
-- corner cut on the slant, so there the grip sat out in the world. In glass
-- it sits inside the corner, its dots clear of the slant, with no box.
Glass.GRIP_IN = 3
Glass.GRIP_MOST = 24
Glass.GRIP_LEVEL = 200

--- How far in from a window's right edge words at its foot keep clear of
--- the grip tucked into the corner: the grip, its inset and a gap. 0 while
--- the look is off.
function Glass.GripRoom()
    if not Glass.On() then return 0 end
    local Widgets = ns.Widgets
    local size = Widgets and tonumber(Widgets.SIZE_GRIP) or 16
    return Glass.GRIP_IN + size + 6
end

--- The grip hung off `frame`'s bottom right corner: a small child frame
--- held by one point to that corner. Nil when there is none.
function Glass.FindGrip(frame)
    if type(frame) ~= "table" or type(frame.GetChildren) ~= "function" then return nil end
    local ok, kids = pcall(function() return { frame:GetChildren() } end)
    for _, kid in ipairs(ok and kids or {}) do
        local fine, found = pcall(function()
            if kid:GetNumPoints() ~= 1 then return false end
            local point, relative, relativePoint = kid:GetPoint(1)
            if relative ~= frame or relativePoint ~= "BOTTOMRIGHT" then return false end
            if point ~= "TOPRIGHT" and point ~= "BOTTOMLEFT" then return false end
            return kid:GetWidth() <= Glass.GRIP_MOST and kid:GetHeight() <= Glass.GRIP_MOST
        end)
        if fine and found then return kid end
    end
    return nil
end

--- A window put inside the one window may sit in a higher strata than the
--- one window itself, over its corner: the one window's grip goes over it,
--- and back to the one window's own strata when the page leaves (`left`).
Glass.ONE_WINDOW = "BlackthornesOneWindow"
function Glass.GripOver(page, left)
    local one = rawget(_G, Glass.ONE_WINDOW)
    local grip = type(one) == "table" and rawget(one, "glassGrip") or nil
    if type(grip) ~= "table" or one == page then return end
    local over = left and one or page
    pcall(function()
        grip:SetFrameStrata(over:GetFrameStrata())
        grip:SetFrameLevel(over:GetFrameLevel() + Glass.GRIP_LEVEL)
    end)
end

--- Put `frame`'s size grip inside its bottom right corner (below the tabs
--- when they sit inside the glass), and keep it there when the house sets
--- it again.
function Glass.TuckGrip(frame, grip)
    if not Glass.On() or type(frame) ~= "table" then return nil end
    grip = grip or rawget(frame, "glassGrip") or Glass.FindGrip(frame)
    if type(grip) ~= "table" then return nil end
    local function Place(self, setPoint)
        local hang = tonumber(rawget(frame, "glassTabsInside")) or 0
        pcall(self.ClearAllPoints, self)
        return setPoint(self, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -Glass.GRIP_IN, Glass.GRIP_IN - hang)
    end
    if not rawget(grip, "glassTucked") then
        grip.glassTucked = true
        frame.glassGrip = grip
        local setPoint = grip.SetPoint
        grip.glassSetPoint = setPoint
        grip.SetPoint = function(self, point, relative, ...)
            if relative == frame then return Place(self, setPoint) end
            return setPoint(self, point, relative, ...)
        end
        -- Above the pages a window holds (the one window's addon pages
        -- reach into its corner), its dots on the glass with no box.
        pcall(function() grip:SetFrameLevel(frame:GetFrameLevel() + Glass.GRIP_LEVEL) end)
        -- Only the dots stay: the box's fill, edges and the faint line of
        -- light along its top (Theme.TopSheen) read as a dash beside them.
        for _, region in ipairs(Regions(grip)) do
            local ok, layer = pcall(region.GetDrawLayer, region)
            local box = ok and (layer == "BACKGROUND" or layer == "BORDER")
            if (box or rawget(region, "glassKey")) and not rawget(region, "glassFollow") then pcall(region.Hide, region) end
        end
        for _, edge in ipairs(rawget(grip, "borderTextures") or {}) do pcall(edge.Hide, edge) end
    end
    Place(grip, grip.glassSetPoint)
    return grip
end

--- How far a glass window's pieces reach past its edges: none.
function Glass.Reach()
    return 0, 0, 0, 0
end

--- How far in from `frame`'s right edge a button laid beside its glass gems
--- starts: the close gem, the fold and swap gems left of it, and a gap.
--- Line it up with the gems at Glass.GEM_Y. 0 when the frame wears no glass
--- gems (the look is off, or the frame has no close gem).
function Glass.GemRoom(frame)
    if type(frame) ~= "table" or not Glass.On() then return 0 end
    local trim = rawget(frame, "titan")
    if type(trim) ~= "table" or not rawget(trim, "glass") then return 0 end
    if type(rawget(trim, "closeButton")) ~= "table" then return 0 end
    local room = Glass.GEM_X + Glass.GEM / 2
    local fold = rawget(frame, "blackthornesFold")
    fold = type(fold) == "table" and rawget(fold, "button") or nil
    -- Either gem can be missing, so each is asked by name.
    if type(fold) == "table" then room = room + Glass.GEM_GAP + Glass.GEM end
    if type(rawget(frame, "blackthornesSwap")) == "table" then
        room = room + Glass.GEM_GAP + Glass.GEM
    end
    return room + Glass.BESIDE_GAP
end

--------------------------------------------------------------------------------
-- Below Blackthornes UI's bar
--------------------------------------------------------------------------------

-- The bar along the top of the screen is Blackthornes UI's frame by this
-- name (its UI/Bar.lua). A window or panel on its own keeps below it: the
-- game's clamp to the screen counts the bar as off the screen, so a card
-- placed beside a short panel, or a window dragged up, stops under the bar
-- (the owner, 2026-12-10: the Your Run card sat over it). The bar is read
-- each time such a frame shows, and nothing moves while the bar is hidden.
--
-- The player can unlock the bar and leave it anywhere (Blackthornes UI's
-- Unlock Bar, 2026-12-14). Only a bar whose top is at the screen's top
-- counts: one left lower down holds nothing under it. The bar is heard each
-- time it is set in a new place (its SetPoint: a drag ends with one), so
-- the windows follow it.
Glass.BAR = "BlackthornesUIBar"
Glass.BAR_GAP = 4
-- How far under the screen's top the bar's top may sit and still count.
Glass.BAR_TOP_SLACK = 2

--- How far down from the screen's top the bar reaches, its gap below
--- included, in `frame`'s own units (UIParent's without one). 0 while the
--- bar is hidden or missing, or left away from the screen's top.
function Glass.BarDrop(frame)
    local bar = rawget(_G, Glass.BAR)
    local parent = rawget(_G, "UIParent")
    if type(bar) ~= "table" or type(parent) ~= "table" then return 0 end
    local function Scale(object)
        local ok, scale = pcall(object.GetEffectiveScale, object)
        if ok and type(scale) == "number" and scale > 0 then return scale end
        return nil
    end
    local ok, drop = pcall(function()
        if not bar:IsShown() then return 0 end
        local topScale = Scale(parent) or 1
        local barScale = Scale(bar) or topScale
        local screenTop = parent:GetTop() * topScale
        local barTop = bar:GetTop()
        if type(barTop) == "number" and barTop * barScale < screenTop - Glass.BAR_TOP_SLACK * topScale then
            return 0
        end
        local scale = type(frame) == "table" and Scale(frame) or topScale
        return (screenTop - bar:GetBottom() * barScale) / scale
    end)
    if not ok or type(drop) ~= "number" or drop ~= drop or drop <= 0 or drop == math.huge then return 0 end
    return drop + Glass.BAR_GAP
end

-- The frames this copy keeps below the bar, so each can be held again when
-- the bar comes, goes or changes size. A panel open at login (Kills & Loot,
-- Goblin Gold) is built and shown before Blackthornes UI builds its bar,
-- because that addon loads after this one: read only as the panel showed,
-- the bar was never counted until the panel was closed and opened again.
local kept = setmetatable({}, { __mode = "k" })

-- Where the bar is now, in a few letters: nothing is set again while it is
-- the same.
local function BarAt()
    local bar = rawget(_G, Glass.BAR)
    if type(bar) ~= "table" then return "none" end
    local function Ask(method)
        local ok, value = pcall(function() return bar[method](bar) end)
        return ok and value or nil
    end
    if not Ask("IsShown") then return "hidden" end
    return tostring(Ask("GetTop")) .. " " .. tostring(Ask("GetBottom")) .. " " .. tostring(Ask("GetEffectiveScale"))
end

-- In a fight the game blocks an addon changing a protected frame: one
-- holding a secure button (Pets' Feed button, Butler's Bags, Farmer's
-- fishing bars). The bar can move in a fight, as Blackthornes UI fits it
-- again when buffs come and go, so such a frame waits for the fight to end
-- and is held then. One that isn't protected follows at once.
local waiting = setmetatable({}, { __mode = "k" })

local function InFight()
    local fn = rawget(_G, "InCombatLockdown")
    if type(fn) ~= "function" then return false end
    local ok, value = pcall(fn)
    return ok and value == true
end

local function Protected(frame)
    if type(frame.IsProtected) ~= "function" then return false end
    local ok, value = pcall(frame.IsProtected, frame)
    return ok and value == true
end

--- May the frame's clamp change now? Not on a protected frame in a fight:
--- it is set once the fight ends.
local function MayChange(frame)
    if InFight() and Protected(frame) then
        waiting[frame] = true
        local watcher = Glass.fightWatcher
        if watcher then pcall(watcher.RegisterEvent, watcher, "PLAYER_REGEN_ENABLED") end
        return false
    end
    waiting[frame] = nil
    return true
end

-- The house's insets and the bar's room, on the frame.
local function Hold(frame, state)
    if not MayChange(frame) then return end
    pcall(state.set, frame, state.l, state.r, state.t + Glass.BarDrop(frame), state.b)
end

--- The fight is over: each frame that waited is held below the bar as it
--- is now.
function Glass.FightOver()
    local watcher = Glass.fightWatcher
    if watcher then pcall(watcher.UnregisterEvent, watcher, "PLAYER_REGEN_ENABLED") end
    local frames = {}
    for frame in pairs(waiting) do frames[#frames + 1] = frame end
    for _, frame in ipairs(frames) do
        waiting[frame] = nil
        local state = rawget(frame, "glassBelowBar")
        if type(state) == "table" then Hold(frame, state) end
    end
end

do
    local ok, watcher = pcall(CreateFrame, "Frame")
    if ok and watcher and watcher.SetScript then
        watcher:SetScript("OnEvent", function() Glass.FightOver() end)
        Glass.fightWatcher = watcher
    end
end

--- The bar showed, hid, changed size or moved: every kept frame is held
--- below where it is now. Nothing is done while the bar is where it was.
function Glass.BarMoved()
    local at = BarAt()
    if at == Glass.barAt then return end
    Glass.barAt = at
    for frame in pairs(kept) do
        local state = rawget(frame, "glassBelowBar")
        if type(state) == "table" then Hold(frame, state) end
    end
end

--- Hears the bar show, hide, change size and move, once it is built. True
--- when it is heard.
function Glass.WatchBar()
    local bar = rawget(_G, Glass.BAR)
    if type(bar) ~= "table" or type(bar.HookScript) ~= "function" then return false end
    if Glass.barWatched == bar then return true end
    Glass.barWatched = bar
    for _, script in ipairs({ "OnShow", "OnHide", "OnSizeChanged" }) do
        pcall(bar.HookScript, bar, script, function() Glass.BarMoved() end)
    end
    -- Set in a new place: read now, and again once the game has laid it out.
    local hook = rawget(_G, "hooksecurefunc")
    if type(hook) == "function" then
        pcall(hook, bar, "SetPoint", function()
            Glass.BarMoved()
            local timer = rawget(_G, "C_Timer")
            if type(timer) == "table" and type(timer.After) == "function" then
                pcall(timer.After, 0, function() Glass.BarMoved() end)
            end
        end)
    end
    return true
end

--- Every addon has logged in, so the bar is built: hear it from here on,
--- and hold the frames that were built before it.
function Glass.BarCame()
    if not Glass.On() then return end
    Glass.WatchBar()
    Glass.BarMoved()
end

do
    local ok, watcher = pcall(CreateFrame, "Frame")
    if ok and watcher and watcher.RegisterEvent then
        pcall(watcher.RegisterEvent, watcher, "PLAYER_ENTERING_WORLD")
        watcher:SetScript("OnEvent", function(self)
            pcall(self.UnregisterEvent, self, "PLAYER_ENTERING_WORLD")
            Glass.BarCame()
        end)
        Glass.barWatcher = watcher
    end
end

--- Keep `frame` below the bar: its clamp to the screen's top edge counts the
--- bar too, now and each time it shows. The house's own clamp insets (a
--- window's rim) still count, set before or after. Only a frame clamped to
--- the screen is held; nothing else about it changes. A protected frame
--- in a fight is held once the fight ends.
---
--- The frame's GetClampRectInsets answers the house's own insets, the ones
--- SetClampRectInsets takes. It answered the game's, the bar's room
--- included, so code that read them and set them back added the bar again:
--- Butler does that each time it comes into the one window and leaves, and
--- after a few visits the window would not go above a third of the way
--- down the screen (the owner, 2026-12-10). What the house asked for is
--- kept on the frame itself, so the five copies of this file share it and
--- a frame two of them keep counts the bar once.
function Glass.KeepBelowBar(frame)
    if type(frame) ~= "table" or type(frame.SetClampRectInsets) ~= "function" then return end
    local state = rawget(frame, "glassBelowBar")
    if type(state) ~= "table" then
        local ok, l, r, t, b = pcall(frame.GetClampRectInsets, frame)
        state = {
            set = frame.SetClampRectInsets,
            l = ok and tonumber(l) or 0, r = ok and tonumber(r) or 0,
            t = ok and tonumber(t) or 0, b = ok and tonumber(b) or 0,
        }
        frame.glassBelowBar = state
        frame.SetClampRectInsets = function(self, left, right, top, bottom)
            state.l, state.r = tonumber(left) or 0, tonumber(right) or 0
            state.t, state.b = tonumber(top) or 0, tonumber(bottom) or 0
            if not MayChange(self) then return end
            return state.set(self, state.l, state.r, state.t + Glass.BarDrop(self), state.b)
        end
        frame.GetClampRectInsets = function()
            return state.l, state.r, state.t, state.b
        end
        if type(frame.HookScript) == "function" then
            pcall(frame.HookScript, frame, "OnShow", function(self) Glass.KeepBelowBar(self) end)
        end
    end
    kept[frame] = true
    Glass.WatchBar()
    Hold(frame, state)
end

--------------------------------------------------------------------------------
-- The house pieces, in glass
--------------------------------------------------------------------------------

local function Hidden(frame, layer)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND")
    texture:SetColorTexture(0, 0, 0, 0)
    texture:Hide()
    return texture
end

local PaintPlate

--- How strong a button that can't be pressed is drawn: its face, edge and
--- words fade together, as Blackthornes UI's buttons (the mockups' 42%).
Glass.DIM = 0.42

--- Whether a button can't be pressed: the house's own mark or the game's.
local function Off(button)
    if type(button) ~= "table" then return false end
    if rawget(button, "disabled") then return true end
    if type(button.IsEnabled) == "function" then
        local ok, enabled = pcall(button.IsEnabled, button)
        if ok and enabled == false then return true end
    end
    return false
end
Glass.Off = Off

--- A shaded face that a panel fades with SetAlpha (See-Through, Panel
--- Style's bare look) is painted again at that strength instead: the game
--- ignores SetAlpha on a shaded texture.
local function FadeByPaint(texture)
    if rawget(texture, "glassFades") then return end
    texture.glassFades = true
    texture.SetAlpha = function(self, value)
        self.glassFade = math.max(0, math.min(1, tonumber(value) or 1))
        local plate = rawget(self, "glassPlate")
        if plate then PaintPlate(self, plate[1], plate[2], plate[3]) end
    end
    texture.GetAlpha = function(self) return rawget(self, "glassFade") or 1 end
end

--- Buttons, Bronze Plate in glass: a solid dark metal face, lighter at the
--- top, and for the main button (or a switch or chip painted "on") bronze;
--- a step lighter under the mouse. Held, a plain face sinks (darker at the
--- top than the foot) and a bronze one goes a step darker. The house paints
--- the edges and the gold words around it; the glass picks the edges'
--- color (Glass.OwnEdges). A face its panel faded keeps that fade, and so
--- does the dark line along the button's foot. A button that can't be
--- pressed keeps its own face (bronze for the main one), faded to DIM.
PaintPlate = function(texture, primary, p, pressed)
    if not texture then return end
    local asked = rawget(texture, "glassAsked")
    if not asked then
        asked = {}
        texture.glassAsked = asked
    end
    asked[1], asked[2], asked[3] = primary, p, pressed
    local off = Off(rawget(texture, "glassButton"))
    if off then primary, p, pressed = rawget(texture, "glassBronze") and true or false, 0, false end
    p = math.max(0, math.min(1, tonumber(p) or 0))
    local tr, tg, tb, ta, br, bg, bb, ba
    if pressed and not primary then
        tr, tg, tb, ta = Color(C.plateDownTop)
        br, bg, bb, ba = Color(C.plateDownBottom)
    else
        tr, tg, tb, ta = Color(primary and C.bronzeTop or C.plateTop)
        br, bg, bb, ba = Color(primary and C.bronzeBottom or C.plateBottom)
        if p > 0 then
            local lr, lg, lb = Color(primary and C.bronzeLitTop or C.plateLitTop)
            local dr, dg, db = Color(primary and C.bronzeLitBottom or C.plateLitBottom)
            tr, tg, tb = tr + (lr - tr) * p, tg + (lg - tg) * p, tb + (lb - tb) * p
            br, bg, bb = br + (dr - br) * p, bg + (dg - bg) * p, bb + (db - bb) * p
        end
        if pressed then
            local keep = 1 - ((Theme and tonumber(Theme.PLATE_PRESSED)) or 0.3)
            tr, tg, tb, br, bg, bb = tr * keep, tg * keep, tb * keep, br * keep, bg * keep, bb * keep
        end
    end
    local fade = (tonumber(rawget(texture, "glassFade")) or 1) * (off and Glass.DIM or 1)
    ta, ba = ta * fade, ba * fade
    local bevel = rawget(texture, "glassBevel")
    if type(bevel) == "table" then
        local r, g, b, a = Color(C.bevelDark)
        bevel:SetColorTexture(r, g, b, a * fade)
    end
    -- The light line inside a button's top fades with it when it can't be
    -- pressed. A panel's own fade already reaches this flat line.
    local owner = rawget(texture, "glassButton")
    local sheen = type(owner) == "table" and rawget(owner, "sheen")
    if type(sheen) == "table" and type(sheen.SetColorTexture) == "function" then
        local r, g, b, a = Color(rawget(texture, "glassBronze") and C.bronzeShine or C.bevelLight)
        sheen:SetColorTexture(r, g, b, a * (off and Glass.DIM or 1))
    end
    texture:SetColorTexture(1, 1, 1, 1)
    local ok = type(texture.SetGradient) == "function"
        and pcall(texture.SetGradient, texture, "VERTICAL", MakeColor(br, bg, bb, ba), MakeColor(tr, tg, tb, ta))
    if not ok then texture:SetColorTexture((tr + br) / 2, (tg + bg) / 2, (tb + bb) / 2, (ta + ba) / 2) end
    texture.plateTop, texture.plateBottom = { tr, tg, tb }, { br, bg, bb }
    texture.plateAlpha = { ta, ba }
    texture.glassPlate = { primary, p, pressed }
    FadeByPaint(texture)
    return ok
end

--- Put the house's own pieces into glass. Each wrapper asks Glass.On() as
--- it runs, so with the look off the house function runs as before.
local function Wrap(owner, name, glass)
    if type(owner) ~= "table" then return end
    local house = owner[name]
    if type(house) ~= "function" then return end
    owner[name] = function(...)
        if Glass.On() then return glass(house, ...) end
        return house(...)
    end
end
Glass.Wrap = Wrap

-- A pick bar marks its picked choice with a gold line (Glass.MarkPicked).
local function MarkedBar(house, ...)
    local bar = house(...)
    if type(bar) ~= "table" or not rawget(bar, "isPickBar") then return bar end
    for _, name in ipairs({ "ShowPick", "SetChoices", "SetEnabled" }) do
        local own = rawget(bar, name)
        if type(own) == "function" then
            bar[name] = function(self, ...)
                local result = own(self, ...)
                Glass.MarkPicked(self)
                return result
            end
        end
    end
    Glass.MarkPicked(bar)
    return bar
end
if ns.Widgets then
    Wrap(ns.Widgets, "CreatePickDropdown", MarkedBar)
    Wrap(ns.Widgets, "CreatePickBar", MarkedBar)
end

if Theme then
    -- Colors with their own alpha: a caller's alpha is multiplied by it.
    local houseUnpack = Theme.Unpack
    if type(houseUnpack) == "function" then
        Theme.Unpack = function(key, alpha)
            local r, g, b, a = houseUnpack(key, alpha)
            if Glass.applied then
                local color = Theme.colors and Theme.colors[key]
                local own = type(color) == "table" and color[4]
                if type(own) == "number" then a = (alpha or 1) * own end
            end
            return r, g, b, a
        end
    end

    -- Item links and color codes in our own words take the lighter poor,
    -- rare and epic shades (FILE_VERSION 17).
    Wrap(Theme, "CreateLabel", function(house, ...)
        local colorKey = select(3, ...)
        return Glass.Shade(Glass.LiftLabel((house(...))), colorKey)
    end)

    -- The window's flat fill is marked, so the glass frame can put it out.
    Wrap(Theme, "Fill", function(house, frame, key, alpha, layer)
        local texture = house(frame, key, alpha, layer)
        if type(texture) == "table" then texture.glassKey = key end
        if Glass.OnItsOwn(frame) then Glass.KeepBelowBar(frame) end
        if key == "window" and type(texture) == "table" and Glass.OnItsOwn(frame)
            and not rawget(frame, "glassBody") then
            frame.glassBody = Glass.Body(frame, {
                alpha = C.bigAlpha * (alpha or 1), midAlpha = C.bigMidAlpha * (alpha or 1),
            })
            frame.glassShadow = Glass.Shadow(frame, S(20), S(10))
            frame.glassBody.shadow = frame.glassShadow
            Glass.Follow(texture, frame.glassBody)
        end
        return texture
    end)

    -- A window's flat edge gives way to the glass body's rounded one.
    Wrap(Theme, "Border", function(house, frame, ...)
        local edges = house(frame, ...)
        if type(frame) == "table" and rawget(frame, "glassBody") then
            for _, edge in ipairs(rawget(frame, "borderTextures") or (type(edges) == "table" and edges) or {}) do
                Quiet(edge)
            end
        end
        return edges
    end)

    Wrap(Theme, "PaintPlate", function(_, texture, primary, p, pressed)
        return PaintPlate(texture, primary, p, pressed)
    end)
    -- The words keep the house's black shadow. The bevel's light line
    -- inside the top: warm on the main button, faint white on the rest.
    Wrap(Theme, "PlateSheen", function(_, sheen, primary)
        if not sheen then return end
        sheen:SetColorTexture(Color(primary and C.bronzeShine or C.bevelLight))
        sheen:Show()
    end)

    -- No glows round windows, buttons and boxes.
    Wrap(Theme, "SetHalo", function(house, frame, _, key)
        return house(frame, 0, key)
    end)
    Wrap(Theme, "HeaderGlow", function(_, frame)
        return Hidden(frame)
    end)
    Wrap(Theme, "Bevel", function(_, frame)
        return Hidden(frame, "BORDER"), Hidden(frame, "BORDER")
    end)
    -- A header: a thin gold line along its foot, no stripe or glow.
    Wrap(Theme, "HouseHeader", function(_, header)
        local line = header:CreateTexture(nil, "BORDER")
        line:SetPoint("BOTTOMLEFT")
        line:SetPoint("BOTTOMRIGHT")
        line:SetHeight(Glass.Pixel(header))
        line:SetColorTexture(Color(Gold(0.30)))
        return Hidden(header, "ARTWORK")
    end)
    -- A sunk panel: the dark input glass in a thin edge, no inner shadow.
    Wrap(Theme, "Recess", function(_, frame)
        if rawget(frame, "background") then frame.background:SetColorTexture(Theme.Unpack("well")) end
        if rawget(frame, "borderTextures") then Theme.SetBorderColor(frame, "border") end
        Glass.Sink(frame, { fill = false })
        return Hidden(frame)
    end)
end

-- The house frame, in glass.
if ns.Titanforged then
    Wrap(ns.Titanforged, "Dress", function(_, _, frame, opts)
        return Glass.Dress(frame, opts)
    end)
    Wrap(ns.Titanforged, "Reach", function(_, trim)
        return Glass.Reach(trim)
    end)
    -- The light round the portrait and the glint along the rim belong to
    -- the house frame.
    -- The close gem other pieces wear on their own (the arrows, the trip card).
    Wrap(ns.Titanforged, "CloseGem", function(house, ...)
        return Glass.RestyleGem(house(...), nil, "close")
    end)
    Wrap(ns.Titanforged, "Opened", function() end)
    Wrap(ns.Titanforged, "StartGlint", function() end)
end

-- A panel's fold and close gems (Kills & Loot and the like): glass gems,
-- the close one red.
if ns.Widgets then
    -- A short panel out in the world may ask for smaller gems
    -- (`opts.smallGems`).
    Wrap(ns.Widgets, "CreatePanelGems", function(house, header, opts, ...)
        local gems = house(header, opts, ...)
        if type(gems) == "table" then
            local size = type(opts) == "table" and opts.smallGems and Glass.GEM * Glass.SMALL_GEM or nil
            Glass.RestyleGem(rawget(gems, "close"), nil, "close", size)
            Glass.RestyleGem(rawget(gems, "fold"), nil, nil, size)
        end
        return gems
    end)
end

--- A hanging tab strip's picked tab. The house paints it with `header`,
--- which in glass is a faint see-through tint made to lie on a window; a
--- hanging tab is out over the world, so the world showed through it. It
--- takes the same solid glass as the tabs at rest, with the pick's gold
--- tint over it, brighter where it joins the window.
function Glass.PaintTabs(strip)
    if type(strip) ~= "table" or type(rawget(strip, "tabs")) ~= "table" then return end
    local picked = rawget(strip, "selected")
    for _, tab in ipairs(strip.tabs) do
        if picked and rawget(tab, "key") == picked then
            local face = rawget(tab, "background")
            if type(face) == "table" then face:SetColorTexture(Theme.Unpack("window")) end
            local lit = rawget(tab, "lit")
            if type(lit) == "table" then
                local r, g, b = Color("accent")
                Vertical(lit, { r, g, b, 0.30 }, { r, g, b, 0.10 })
                lit:Show()
            end
        end
    end
end

-- Tabs: a hanging tab's metal edges turn to the glass edge, and its picked
-- tab stays solid.
if ns.Widgets then
    Wrap(ns.Widgets, "CreateTabStrip", function(house, parent, tabs, onSelect, opts, ...)
        local strip = house(parent, tabs, onSelect, opts, ...)
        if type(strip) == "table" and type(rawget(strip, "tabs")) == "table" then
            for _, tab in ipairs(strip.tabs) do
                local edges = rawget(tab, "edges")
                if type(edges) == "table" then
                    for _, edge in ipairs(edges) do Vertical(edge, "edge", "edge") end
                end
            end
            local select = rawget(strip, "Select")
            if type(opts) == "table" and opts.hanging and type(select) == "function" then
                strip.Select = function(self, ...)
                    local result = select(self, ...)
                    Glass.PaintTabs(self)
                    return result
                end
                Glass.PaintTabs(strip)
            end
        end
        return strip
    end)
end

--- The color of a button's edge in glass: gold at rest, brighter under the
--- mouse (as far as the house's own hover has got), bronze's own round a
--- bronze face, faded on a button that can't be pressed.
function Glass.EdgeColor(button)
    local face = rawget(button, "background")
    local plate = type(face) == "table" and rawget(face, "glassPlate")
    local bronze = type(plate) == "table" and plate[1] and true or false
    local off = Off(button)
    local p = 0
    local motion = ns.Motion
    if not off and type(motion) == "table" and type(motion.Value) == "function" then
        local ok, value = pcall(motion.Value, motion, button, "hover")
        if ok and type(value) == "number" then p = math.max(0, math.min(1, value)) end
    end
    local rest = bronze and C.bronzeEdge or C.plateEdge
    local lit = bronze and C.bronzeEdgeLit or C.plateEdgeLit
    local out = {}
    for i = 1, 4 do out[i] = (rest[i] or 1) + ((lit[i] or 1) - (rest[i] or 1)) * p end
    if off then out[4] = out[4] * Glass.DIM end
    return out
end

--- A button's edges take the glass's color whenever the house paints them.
--- The house still decides when (the mouse, held, disabled); a red edge (a
--- danger button, one waiting for its second click) and an outline a
--- caller drew stay the house's.
function Glass.OwnEdges(button, danger)
    local edges = rawget(button, "borderTextures")
    if danger or type(edges) ~= "table" then return end
    for _, edge in ipairs(edges) do
        if type(edge) == "table" and not rawget(edge, "glassEdge") then
            local paint = edge.SetColorTexture
            if type(paint) == "function" then
                edge.glassEdge = true
                edge.SetColorTexture = function(self, r, g, b, a)
                    if rawget(button, "confirming") or rawget(button, "outline") or not Glass.On() then
                        return paint(self, r, g, b, a)
                    end
                    local c = Glass.EdgeColor(button)
                    return paint(self, c[1], c[2], c[3], c[4])
                end
                edge:SetColorTexture(0, 0, 0, 0)
            end
        end
    end
end

--- A button that can't be pressed keeps its gold words, faded with its
--- face and edge (the house greys them). A danger button's words and
--- those of one waiting for its second click stay the house's.
function Glass.DimWords(button, primary, danger)
    local label = rawget(button, "label")
    if danger or type(label) ~= "table" or rawget(label, "glassDim") then return end
    local paint = label.SetTextColor
    if type(paint) ~= "function" then return end
    label.glassDim = true
    -- The words' own color until the house paints them again: read back
    -- where the game can, else the house's gold.
    label.glassGold = primary and "accentHi" or "accent"
    if type(label.GetTextColor) == "function" then
        local ok, r, g, b, a = pcall(label.GetTextColor, label)
        if ok and type(r) == "number" then label.glassAsked = { r, g, b, a } end
    end
    label.SetTextColor = function(self, r, g, b, a)
        self.glassAsked = { r, g, b, a }
        if Glass.On() and Off(button) and not rawget(button, "confirming") then
            local wr, wg, wb, wa = Color(primary and "accentHi" or "accent")
            return paint(self, wr, wg, wb, (wa or 1) * Glass.DIM)
        end
        return paint(self, r, g, b, a)
    end
end

--- Paint a button's face, edge and words again, as the house last asked,
--- after the game turned it on or off.
function Glass.Repaint(button)
    if type(button) ~= "table" or not Glass.On() then return end
    local face = rawget(button, "background")
    local asked = type(face) == "table" and rawget(face, "glassAsked")
    if asked then PaintPlate(face, asked[1], asked[2], asked[3]) end
    if not (rawget(button, "confirming") or rawget(button, "outline")) then
        for _, edge in ipairs(rawget(button, "borderTextures") or {}) do
            if type(edge) == "table" and rawget(edge, "glassEdge") then edge:SetColorTexture(0, 0, 0, 0) end
        end
    end
    local label = rawget(button, "label")
    if type(label) == "table" and rawget(label, "glassDim") then
        local said = rawget(label, "glassAsked") or { Color(rawget(label, "glassGold")) }
        label:SetTextColor(said[1], said[2], said[3], said[4])
    end
end

-- Buttons: square Bronze Plate with a bevel lit from above, in a thin gold
-- edge (the new look, 2026-12-15). A button with a face of its own (over
-- the game world) stays as the house drew it.
if ns.Widgets then
    Wrap(ns.Widgets, "CreateButton", function(house, parent, text, onClick, opts, ...)
        local button = house(parent, text, onClick, opts, ...)
        if type(button) ~= "table" then return button end
        opts = type(opts) == "table" and opts or {}
        if opts.baseColor or rawget(button, "baseColor") then return button end
        local face = rawget(button, "background")
        if type(face) == "table" and type(button.CreateTexture) == "function" then
            face.glassButton = button
            face.glassBronze = opts.primary and true or false
            local bevel = button:CreateTexture(nil, "BORDER")
            bevel:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 1, 1)
            bevel:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
            bevel:SetHeight(1)
            face.glassBevel = bevel
            button.glassBevel = bevel
            local plate = rawget(face, "glassPlate")
            if type(plate) == "table" then
                PaintPlate(face, plate[1], plate[2], plate[3])
            else
                local r, g, b, a = Color(C.bevelDark)
                bevel:SetColorTexture(r, g, b, a)
            end
        end
        Glass.OwnEdges(button, opts.danger)
        Glass.DimWords(button, opts.primary, opts.danger)
        -- The game's own Disable and Enable leave the house's paint as it
        -- was: paint the face, edge and words again.
        if type(button.HookScript) == "function" then
            pcall(button.HookScript, button, "OnDisable", Glass.Repaint)
            pcall(button.HookScript, button, "OnEnable", Glass.Repaint)
        end
        return button
    end)
end

-- Switches: a groove with a diamond knob (Blackthornes UI's art), grey at
-- the left when off, gold at the right with the groove lit gold up to the
-- knob when on (the new look, 2026-12-15). The house still moves the knob
-- and says when it changes; the pill and round knob are put out. Without
-- the knob art (an older Blackthornes UI) the house switch stays.
function Glass.Switch(switch)
    if type(switch) ~= "table" or rawget(switch, "glassSwitch") then return end
    local track, knob = rawget(switch, "box"), rawget(switch, "knob")
    if type(track) ~= "table" or type(knob) ~= "table" then return end
    if not (Glass.HasArt("knob_on") and Glass.HasArt("knob_off")) then return end
    switch.glassSwitch = true
    for _, region in ipairs(Regions(track)) do
        if region ~= knob then Quiet(region) end
    end
    local height = (type(track.GetHeight) == "function" and track:GetHeight()) or 18
    local width = (type(track.GetWidth) == "function" and track:GetWidth()) or 36
    if not (type(height) == "number" and height > 0) then height = 18 end
    if not (type(width) == "number" and width > 0) then width = 36 end

    -- Blackthornes UI's proportions: the groove a third of the switch's
    -- height, the gold in it a fifth, the diamond's art four thirds.
    -- The groove has a shade fading down inside its top and a faint lip
    -- under it.
    local grooveHeight = height / 3
    local groove = track:CreateTexture(nil, "BACKGROUND", nil, 1)
    groove:SetPoint("LEFT", track, "LEFT", 0, 0)
    groove:SetPoint("RIGHT", track, "RIGHT", 0, 0)
    groove:SetHeight(grooveHeight)
    Fill(groove, "groove")
    local shade = track:CreateTexture(nil, "BACKGROUND", nil, 2)
    shade:SetPoint("TOPLEFT", groove, "TOPLEFT")
    shade:SetPoint("TOPRIGHT", groove, "TOPRIGHT")
    shade:SetHeight(height / 10)
    Vertical(shade, "grooveShade", "grooveShade", nil, 0)
    local lip = track:CreateTexture(nil, "BACKGROUND", nil, 2)
    lip:SetPoint("TOPLEFT", groove, "BOTTOMLEFT")
    lip:SetPoint("TOPRIGHT", groove, "BOTTOMRIGHT")
    lip:SetHeight(1)
    Fill(lip, "grooveLight")

    -- The gold up to the knob's middle, while on.
    local fill = track:CreateTexture(nil, "BORDER", nil, 1)
    fill:SetPoint("LEFT", track, "LEFT", 0, 0)
    fill:SetPoint("RIGHT", knob, "CENTER", 0, 0)
    fill:SetHeight(height / 5)
    -- Painted again at a fade: the game ignores SetAlpha on a shaded texture.
    local function PaintFill(fade)
        local fr, fg, fb, fa = Color(C.switchFillFrom)
        local tr, tg, tb, ta = Color(C.switchFillTo)
        fill:SetColorTexture(1, 1, 1, 1)
        if not (type(fill.SetGradient) == "function" and pcall(fill.SetGradient, fill, "HORIZONTAL",
            MakeColor(fr, fg, fb, fa * fade), MakeColor(tr, tg, tb, ta * fade))) then
            fill:SetColorTexture(tr, tg, tb, ta * fade)
        end
    end
    PaintFill(1)
    switch.glassGroove, switch.glassFill = groove, fill

    -- The knob: the diamond, its art four thirds the track's height,
    -- centred where the house's round knob was. Its colors are in the art; the house's tint
    -- keeps only its fade (a switch that can't be used).
    local houseKnob = (type(knob.GetWidth) == "function" and knob:GetWidth()) or 12
    if not (type(houseKnob) == "number" and houseKnob > 0) then houseKnob = 12 end
    local place, tint = knob.SetPoint, knob.SetVertexColor
    knob.SetPoint = function(self, point, relativeTo, relativePoint, x, y)
        if point == "LEFT" and type(x) == "number" then
            return place(self, "CENTER", relativeTo, relativePoint, x + houseKnob / 2, y or 0)
        end
        return place(self, point, relativeTo, relativePoint, x, y)
    end
    knob.SetVertexColor = function(self, _, _, _, a)
        local on = rawget(switch, "checked") and true or false
        self:SetTexture(Glass.MEDIA .. (on and "knob_on" or "knob_off"))
        fill:SetShown(on)
        PaintFill(type(a) == "number" and a or 1)
        local hover = 0
        local motion = ns.Motion
        if type(motion) == "table" and type(motion.Value) == "function" and not rawget(switch, "disabled") then
            local ok, value = pcall(motion.Value, motion, switch, "hover")
            if ok and type(value) == "number" then hover = math.max(0, math.min(1, value)) end
        end
        local gr, gg, gb, ga = Color(C.groove)
        groove:SetColorTexture(gr, gg, gb, ga + 0.07 * hover)
        return tint(self, 1, 1, 1, type(a) == "number" and a or 1)
    end
    knob:SetSize(height * 4 / 3, height * 4 / 3)
    if type(knob.GetPoint) == "function" then
        local ok, point, relativeTo, relativePoint, x, y = pcall(knob.GetPoint, knob, 1)
        if ok and point then
            knob:ClearAllPoints()
            knob:SetPoint(point, relativeTo, relativePoint, x, y)
        end
    end
    knob:SetVertexColor(1, 1, 1, rawget(switch, "disabled") and 0.45 or 1)
end

if ns.Widgets then
    Wrap(ns.Widgets, "CreateSwitch", function(house, ...)
        local switch = house(...)
        Glass.Switch(switch)
        return switch
    end)
end

--------------------------------------------------------------------------------
-- Words for tabs, and switches for check boxes (FILE_VERSION 10)
--------------------------------------------------------------------------------

--- How far the gold line under an open tab reaches past its words, each side.
Glass.TAB_LINE_PAD = 2

--- The width of the gold line under `tab`: its words and a little more,
--- never wider than `most` (the tab). Words not yet measured get `most`.
function Glass.LineUnder(tab, most)
    most = tonumber(most) or 0
    local label = type(tab) == "table" and rawget(tab, "label") or nil
    local ok, width = false, nil
    if type(label) == "table" and type(label.GetStringWidth) == "function" then
        ok, width = pcall(label.GetStringWidth, label)
    end
    width = ok and tonumber(width) or 0
    if width <= 0 then return math.max(1, most) end
    width = math.ceil(width) + Glass.TAB_LINE_PAD * 2
    if most > 0 then width = math.min(width, most) end
    return math.max(1, width)
end

--- The gliding gold line of a tab strip (Widgets.CreateTabStrip) kept
--- under the words of the tab it heads for, not the tab's whole width
--- (FILE_VERSION 14).
function Glass.ShortLine(strip)
    local line = type(strip) == "table" and rawget(strip, "line") or nil
    if type(line) ~= "table" or rawget(line, "glassShort") then return line end
    line.glassShort = true
    -- The strip slides its line from where it was to the tab picked, each
    -- frame setting a point on that tab and then a width. The gap taken off
    -- each side is blended from the gap it showed to the new tab's, as far
    -- as the slide has gone, so the line never jumps when a slide starts.
    local setWidth, setPoint = line.SetWidth, line.SetPoint
    local to, fromInset, fromX, fromWidth = nil, 0, nil, nil
    local shown, lastX, lastWidth = 0, nil, nil
    local held -- the point last asked for: { point, relative, relativePoint, x, y }

    local function InsetOf(tab)
        local span = tonumber(rawget(tab, "span")) or 0
        if span <= 0 then return 0 end
        return math.max(0, (span - Glass.LineUnder(tab, span)) / 2)
    end
    -- How far the slide has gone, from the line's left (x, the tab's own
    -- frame) or, when the left does not move, its width.
    local function Progress(x, width)
        local left, span = tonumber(rawget(to, "left")), tonumber(rawget(to, "span"))
        if left and fromX and x and math.abs(left - fromX) > 1e-6 then
            return math.max(0, math.min(1, (x + left - fromX) / (left - fromX)))
        end
        if span and fromWidth and width and math.abs(span - fromWidth) > 1e-6 then
            return math.max(0, math.min(1, (width - fromWidth) / (span - fromWidth)))
        end
        return 1
    end
    local function Inset(x, width)
        if not to then return 0 end
        return fromInset + (InsetOf(to) - fromInset) * Progress(x, width)
    end

    line.SetPoint = function(self, point, relative, relativePoint, x, y)
        if not (type(relative) == "table" and rawget(relative, "label")) then
            held = nil
            return setPoint(self, point, relative, relativePoint, x, y)
        end
        if relative ~= to then
            -- A new slide: it starts from the line as it was last shown.
            fromInset, fromX, fromWidth = to and shown or InsetOf(relative), lastX, lastWidth
            to = relative
        end
        x = x or 0
        held = { point, relative, relativePoint, x, y or 0 }
        shown = Inset(x, nil)
        lastX = x + (tonumber(rawget(relative, "left")) or 0)
        return setPoint(self, point, relative, relativePoint, x + shown, y or 0)
    end
    line.SetWidth = function(self, width)
        width = width or 0
        if held then
            shown = Inset(held[4], width)
            setPoint(self, held[1], held[2], held[3], held[4] + shown, held[5])
        end
        lastWidth = width
        return setWidth(self, math.max(1, width - 2 * shown))
    end
    return line
end

--- A view tab in glass: plain words, with a short gold line under the open
--- one. A quiet strip (`opts.quiet`) draws the line thinner and dimmer and
--- keeps the open tab's words white, for a row of small picks.
function Glass.PaintViewTab(tab, picked, hover)
    if type(tab) ~= "table" then return end
    local strip = type(tab.GetParent) == "function" and tab:GetParent() or nil
    local quiet = type(strip) == "table" and rawget(strip, "glassQuiet") and true or false
    local top = rawget(tab, "top")
    if type(top) == "table" then
        local r, g, b = Color("accent")
        top:ClearAllPoints()
        top:SetPoint("BOTTOM", tab, "BOTTOM", 0, 0)
        top:SetWidth(Glass.LineUnder(tab, tab:GetWidth()))
        top:SetHeight(quiet and 1 or 2)
        top:SetColorTexture(r, g, b, quiet and 0.6 or 1)
        if picked then top:Show() else top:Hide() end
    end
    local label = rawget(tab, "label")
    if type(label) == "table" then
        local key = picked and (quiet and "text" or "accentHi") or (hover and "text" or "muted")
        label:SetTextColor(Color(key))
    end
end

--- A list's well ends with its rows: under the last row drawn only whole
--- empty row places, so no thin strip of well shows under the last row.
--- Moved only when that changed.
function Glass.FitWell(list, rowHeight)
    local area, pad = rawget(list, "glassWell"), rawget(list, "glassWellPad")
    if type(area) ~= "table" or type(pad) ~= "table" then return end
    local ok, height = pcall(list.GetHeight, list)
    if not ok or type(height) ~= "number" or height <= 0 then return end
    height = math.floor(height + 0.5)
    local bottom = 0
    for _, row in ipairs(rawget(list, "rows") or {}) do
        local y = rawget(row, "placedY")
        local shown = type(row.IsShown) == "function" and row:IsShown()
        if type(y) == "number" and shown then
            local done, h = pcall(row.GetHeight, row)
            if done and type(h) == "number" then bottom = math.max(bottom, y + h) end
        end
    end
    local gap = math.max(0, height - bottom)
    if type(rowHeight) == "number" and rowHeight >= 1 then gap = gap % rowHeight end
    if rawget(list, "glassWellGap") ~= gap then
        list.glassWellGap = gap
        area:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", pad[1], gap - pad[2])
    end
end

if ns.Widgets then
    Wrap(ns.Widgets, "CreateScrollList", function(house, parent, opts, ...)
        local list = house(parent, opts, ...)
        if type(list) ~= "table" then return list end
        -- Drawn on the parent, under the words it shows over an empty list
        -- (not on a window's own glass, which would cover it).
        local host = type(parent) == "table" and not rawget(parent, "glassBody") and parent or nil
        local sink = { lip = false, host = host }
        for key, value in pairs(type(opts) == "table" and type(opts.glassSink) == "table" and opts.glassSink or {}) do
            sink[key] = value
        end
        Glass.Sink(list, sink)
        local rowHeight
        if type(ns.Widgets.RowHeight) == "function" then
            local ok, value = pcall(ns.Widgets.RowHeight, type(opts) == "table" and opts.rowHeight or 22)
            if ok then rowHeight = value end
        end
        local refresh = rawget(list, "Refresh")
        if type(refresh) == "function" then
            list.Refresh = function(self, ...)
                local result = refresh(self, ...)
                Glass.SinkRows(self)
                for _, row in ipairs(rawget(self, "rows") or {}) do
                    Glass.PickTop(row, rawget(row, "selected") and row:IsShown())
                end
                Glass.FitWell(self, rowHeight)
                return result
            end
        end
        return list
    end)
end

if ns.Widgets and ns.Widgets.CreateViewTabs then
    Wrap(ns.Widgets, "CreateViewTabs", function(house, parent, tabs, onSelect, opts, ...)
        local strip = house(parent, tabs, onSelect, opts, ...)
        if type(strip) ~= "table" or type(rawget(strip, "tabs")) ~= "table" then return strip end
        strip.glassQuiet = type(opts) == "table" and opts.quiet and true or false
        Glass.strips[strip] = true
        Glass.TidyRules()
        Glass.TidySoon()
        if type(strip.HookScript) == "function" then
            pcall(strip.HookScript, strip, "OnSizeChanged", Glass.TidyRules)
        end
        local base = rawget(strip, "base")
        if type(base) == "table" then base:SetColorTexture(Color(Tint(WHITE, 0.08))) end
        for _, tab in ipairs(strip.tabs) do
            Quiet(rawget(tab, "fill"))
            for _, edge in ipairs(rawget(tab, "borderTextures") or {}) do Quiet(edge) end
            if type(tab.SetScript) == "function" then
                tab:SetScript("OnEnter", function(self) Glass.PaintViewTab(self, strip.selected == self.key, true) end)
                tab:SetScript("OnLeave", function(self) Glass.PaintViewTab(self, strip.selected == self.key, false) end)
            end
            Glass.PaintViewTab(tab, strip.selected == tab.key, false)
        end
        local select = rawget(strip, "Select")
        if type(select) == "function" then
            strip.Select = function(self, ...)
                local result = select(self, ...)
                for _, tab in ipairs(self.tabs) do Glass.PaintViewTab(tab, self.selected == tab.key, false) end
                return result
            end
        end
        return strip
    end)
end

--- A tab strip along a window's top in glass: words on the glass, the
--- open one in light gold over the strip's gliding gold line, with no
--- face, wash or glow.
function Glass.FlatTabs(strip)
    if type(strip) ~= "table" or type(rawget(strip, "tabs")) ~= "table" then return end
    Quiet(rawget(strip, "lineGlow"))
    local fresh = type(rawget(strip, "line")) == "table" and not rawget(strip.line, "glassShort")
    local line = Glass.ShortLine(strip)
    if type(line) == "table" then line:SetColorTexture(Color("accent")) end
    -- A line already under a tab moves in under its words.
    local picked = rawget(strip, "selected")
    if fresh and picked and type(strip.Select) == "function" then
        strip.selected = false
        strip.lineX, strip.lineWidth = false, false
        strip:Select(picked)
    end
    for _, tab in ipairs(strip.tabs) do
        Quiet(rawget(tab, "background"))
        Quiet(rawget(tab, "lit"))
        local label = rawget(tab, "label")
        if type(label) == "table" and rawget(strip, "selected") == rawget(tab, "key") then
            label:SetTextColor(Color("accentHi"))
        end
    end
end

if ns.Widgets then
    Wrap(ns.Widgets, "CreateTabStrip", function(house, parent, tabs, onSelect, opts, ...)
        local strip = house(parent, tabs, onSelect, opts, ...)
        if type(opts) == "table" and opts.hanging then return strip end
        if type(strip) ~= "table" then return strip end
        Glass.FlatTabs(strip)
        local select = rawget(strip, "Select")
        if type(select) == "function" then
            strip.Select = function(self, ...)
                local result = select(self, ...)
                Glass.FlatTabs(self)
                return result
            end
        end
        return strip
    end)
end

-- Words a check box carried that a switch says by itself.
local function SaysItself(text)
    local L = ns.L
    if type(text) ~= "string" or text == "" then return true end
    if type(L) ~= "table" then return text == "On" or text == "Show" end
    return text == L["On"] or text == L["Show"]
end

--- A label as it reads before a switch: "Name:", in the client's way
--- ("Nom :" in French).
function Glass.SwitchLabel(text)
    if type(text) ~= "string" or text == "" then return "" end
    if text:find("[:：]%s*$") then return text end
    local L = ns.L
    local form = type(L) == "table" and L["%s:"] or "%s:"
    if type(form) ~= "string" or not form:find("%%s") then form = "%s:" end
    return form:format(text)
end

--- How wide `words` are at a label size by the addon's shared measure, or
--- 0. Tradeskills' Theme.TextWidth takes a label, so there it is
--- Theme.MeasureText; the other addons take a size and words.
local function SharedWidth(size, words)
    local theme = Theme or ns.Theme
    if type(theme) ~= "table" then return 0 end
    local ok, width = pcall(theme.MeasureText or theme.TextWidth, size, words)
    return ok and tonumber(width) or 0
end

--- How wide a label draws `words`: its own measure, at the Text Size picked
--- now, or the addon's shared one when that is wider. A shared measure made
--- before the save was read keeps Normal's size.
local function WordsWidth(label, words)
    local own = 0
    for _, method in ipairs({ "GetUnboundedStringWidth", "GetStringWidth" }) do
        local measure = label[method]
        if own == 0 and type(measure) == "function" then
            local ok, width = pcall(measure, label)
            if ok and type(width) == "number" and width > 0 then own = width end
        end
    end
    return math.max(own, SharedWidth("small", words))
end

--- A check box in glass is a switch: its name first with a ":" after it,
--- then the groove and diamond. It takes the box's calls (SetChecked,
--- GetChecked, SetDisabled, .checked, .label, onToggle(checked)). A name
--- that says only "On" or "Show" is left off; the words before it name the
--- setting. `room`, when given, is the widest the name and switch may be:
--- the name wraps to fit.
function Glass.CheckboxSwitch(parent, text, onToggle, initial, room)
    local Widgets = ns.Widgets
    local switch = Widgets.CreateSwitch(parent, nil, onToggle, initial)
    if type(switch) ~= "table" then return switch end
    local track = rawget(switch, "box")
    local trackWidth = Widgets.SWITCH_WIDTH or 36
    local words = SaysItself(text) and "" or Glass.SwitchLabel(text)
    local label = Theme.CreateLabel(switch, "small", "text")
    label:SetPoint("LEFT", switch, "LEFT", 0, 0)
    label:SetJustifyH("LEFT")
    label:SetText(words)
    switch.label = label
    local width = 0
    if words ~= "" then
        width = math.ceil(WordsWidth(label, words))
        if type(room) == "number" and room > trackWidth + 40 and width + 8 + trackWidth > room then
            width = room - 8 - trackWidth
            label:SetWidth(width)
            pcall(label.SetWordWrap, label, true)
        end
        width = width + 8
    end
    if type(track) == "table" then
        track:ClearAllPoints()
        track:SetPoint("LEFT", switch, "LEFT", width, 0)
    end
    switch:SetWidth(width + trackWidth)

    local function Paint(hover)
        local key = rawget(switch, "disabled") and "dim" or (hover and "accent" or "text")
        -- The look's own colors: "dim" is a Theme key, not a glass one.
        if type(Theme.Unpack) == "function" then
            label:SetTextColor(Theme.Unpack(key))
        else
            label:SetTextColor(Color(key))
        end
    end
    local disable = switch.SetDisabled
    function switch:SetDisabled(disabled)
        disable(self, disabled)
        Paint(false)
    end
    if type(switch.HookScript) == "function" then
        pcall(switch.HookScript, switch, "OnEnter", function() Paint(not rawget(switch, "disabled")) end)
        pcall(switch.HookScript, switch, "OnLeave", function() Paint(false) end)
    end
    Paint(false)
    switch.glassCheckbox = true
    return switch
end

if ns.Widgets and ns.Widgets.CreateSwitch then
    Wrap(ns.Widgets, "CreateCheckbox", function(_, parent, text, onToggle, initial, room)
        return Glass.CheckboxSwitch(parent, text, onToggle, initial, room)
    end)
end

--- Pieces that load after this file, put into glass as the look turns on.
function Glass.Late()
    if Glass.late then return end
    Glass.late = true
    local Shared = ns.SharedWindow
    if Shared then
        Wrap(Shared, "AddSwap", function(house, frame, ...)
            local button = house(frame, ...)
            local trim = type(frame) == "table" and rawget(frame, "titan")
            if button and type(trim) == "table" and rawget(trim, "glass") then
                local beside
                pcall(function() beside = select(2, button:GetPoint(1)) end)
                Glass.RestyleGem(button, type(beside) == "table" and beside ~= trim and beside or nil)
            end
            return button
        end)
    end
    -- Farmer's lock gem on its panels.
    if type(ns.PanelLock) == "table" then
        Wrap(ns.PanelLock, "Gem", function(house, ...)
            local button = Glass.RestyleGem(house(...))
            -- Its size changed: the padlock takes the drawing for that size.
            if type(ns.PanelLock.Paint) == "function" then pcall(ns.PanelLock.Paint, button) end
            return button
        end)
    end
    -- The round See-Through button on the panels used out in the world:
    -- Farmer's Kills & Loot, Zone Board and Grind to 60, Tradeskills'
    -- Goblin Gold.
    if type(ns.SeeThrough) == "table" then
        Wrap(ns.SeeThrough, "Round", function(house, ...)
            return Glass.RestyleRound(house(...))
        end)
    end
    if type(ns.GoldGoalUI) == "table" then
        Wrap(ns.GoldGoalUI, "MakeRound", function(house, ...)
            return Glass.RestyleRound(house(...))
        end)
    end
end

--------------------------------------------------------------------------------
-- The one-time card (FILE_VERSION 10)
--------------------------------------------------------------------------------

-- Glass became the default Window Style on 2026-12-17. A player who already
-- had a look keeps it and is told once, by whichever addon gets there
-- first: "A New Look", with Try Glass (sets Glass everywhere and reloads)
-- and Keep My Look. The close gem keeps the look too. The answer is kept
-- in every addon's shared look choices (`lookChoices.glass`), so no addon
-- asks again.

Glass.CARD_WIDTH = 330
Glass.CARD_WAIT = 6

local function Words(key)
    local L = ns.L
    return type(L) == "table" and L[key] or key
end

local function Board()
    local Shared = ns.SharedChoices
    return Shared and type(Shared.board) == "table" and Shared.board or nil
end

--- Should the card show now? For every save from before Glass (one that
--- holds Gold Frame or Game), even one that already draws glass with
--- Blackthornes UI, before anyone answered it, once a session across the
--- addons (the owner's pick, FILE_VERSION 12). A new save starts on Glass
--- and never sees it.
function Glass.CardNeeded()
    if not ns.db then return false end
    local Shared = ns.SharedChoices
    if not (Shared and type(Shared.LOOKS) == "table" and Shared.LOOKS.glass) then return false end
    if Glass.Answer() ~= "ask" then return false end
    local saved = Glass.Saved()
    if saved ~= "titanforged" and saved ~= "blizzard" then return false end
    local board = Board()
    if board and board.glassCard then return false end
    return true
end

--- The player answered: "kept" or "tried", for every addon at once.
function Glass.Answered(answer)
    local Shared = ns.SharedChoices
    if Shared and type(Shared.SetLook) == "function" then pcall(Shared.SetLook, Shared, "glass", answer) end
end

--- Set Window Style to `style` in every Blackthornes addon loaded.
function Glass.SetStyle(style)
    local One = ns.OneSettings
    if One and type(One.WriteAll) == "function" then
        One.WriteAll("windowStyle", style)
    elseif type(ns.db) == "table" then
        ns.db.windowStyle = style
    end
    local Shared = ns.SharedChoices
    if Shared and type(Shared.Changed) == "function" and not (One and One.WriteAll) then
        pcall(Shared.Changed, Shared, "windowStyle", style)
    end
end

--------------------------------------------------------------------------------
-- Reload from a click (FILE_VERSION 15)
--------------------------------------------------------------------------------
-- The game blocks ReloadUI from addon code, even from a click. So a Reload
-- button gets a secure button laid over it while the mouse is on it, out of
-- a fight. Its click runs the button's own work first (PreClick), then the
-- game's own /reload, as a macro would. The secure button is a child of
-- UIParent placed by numbers, never anchored to the house button, so the
-- house window never turns protected. A fight starting puts it away.
-- Glass.Reload() is what a Reload button's own click calls: inside the
-- secure click it does nothing, because /reload follows; anywhere else it
-- tells the player to type /reload.

Glass.RELOAD_WAIT = 2

local function Fighting()
    local fight = false
    pcall(function() fight = InCombatLockdown() and true or false end)
    return fight
end

--- Tell the player to type /reload.
function Glass.SayReload()
    local line = Words("Type /reload to finish.")
    if type(ns.Print) == "function" and pcall(ns.Print, line) then return end
    local chat = rawget(_G, "DEFAULT_CHAT_FRAME")
    if type(chat) == "table" and chat.AddMessage then pcall(chat.AddMessage, chat, line) end
end

--- A Reload button's own click: the /reload line, unless the secure click
--- that reloads is running it.
function Glass.Reload()
    if Glass.reloading then return end
    Glass.SayReload()
end

local function Forward(target, script)
    local ok, fn = pcall(target.GetScript, target, script)
    if not (ok and type(fn) == "function") then return end
    Glass.forwarding = true
    pcall(fn, target)
    Glass.forwarding = false
end

local function ShowTip(owner, tip)
    local tooltip = rawget(_G, "GameTooltip")
    if not (tip and tooltip) then return end
    pcall(tooltip.SetOwner, tooltip, owner, "ANCHOR_BOTTOM")
    pcall(tooltip.SetText, tooltip, tip, 1, 1, 1, 1, true)
    pcall(tooltip.Show, tooltip)
end

local function HideTip(tip)
    local tooltip = rawget(_G, "GameTooltip")
    if tip and tooltip then pcall(tooltip.Hide, tooltip) end
end

--- Put the secure button away, out of a fight. With `target`, only when it
--- lies over that one.
function Glass.Unplace(target)
    local secure = Glass.reloader
    -- Never inside its own click: the /reload runs after PreClick.
    if not secure or Glass.reloading or Fighting() then return end
    if target and secure.target ~= target then return end
    secure.target, secure.before, secure.tip = nil, nil, nil
    pcall(secure.Hide, secure)
end

-- The one secure button, made the first time it is needed, out of a fight.
local function Reloader()
    if Glass.reloader then return Glass.reloader end
    if Fighting() then return nil end
    local parent = rawget(_G, "UIParent")
    local ok, secure = pcall(CreateFrame, "Button", nil, parent, "SecureActionButtonTemplate")
    if not (ok and type(secure) == "table" and secure.SetAttribute) then return nil end
    local set = pcall(function()
        secure:Hide()
        secure:SetFrameStrata("FULLSCREEN_DIALOG")
        secure:SetFrameLevel(100)
        secure:RegisterForClicks("LeftButtonUp")
        secure:SetAttribute("useOnKeyDown", false)
        secure:SetAttribute("type", "macro")
        secure:SetAttribute("macrotext", "/reload")
    end)
    if not set then return nil end
    secure:SetScript("PreClick", function(self)
        local before, target = self.before, self.target
        Glass.reloading = true
        if type(before) == "function" then pcall(before) end
        Glass.reloading = false
        -- Still here a moment later: the screen did not reload.
        local timer = rawget(_G, "C_Timer")
        if type(timer) == "table" and type(timer.After) == "function" then
            timer.After(Glass.RELOAD_WAIT, function()
                Glass.Unplace(target)
                Glass.SayReload()
            end)
        end
    end)
    secure:SetScript("OnEnter", function(self)
        local target = self.target
        if not target then return end
        Forward(target, "OnEnter")
        ShowTip(target, self.tip)
    end)
    secure:SetScript("OnLeave", function(self)
        local target, tip = self.target, self.tip
        Glass.Unplace()
        if target then Forward(target, "OnLeave") end
        HideTip(tip)
    end)
    secure:SetScript("OnMouseDown", function(self) if self.target then Forward(self.target, "OnMouseDown") end end)
    secure:SetScript("OnMouseUp", function(self) if self.target then Forward(self.target, "OnMouseUp") end end)
    -- The house button scrolled away, hid or left the mouse: put it away.
    secure:SetScript("OnUpdate", function(self)
        local target = self.target
        local here = false
        if target then
            pcall(function() here = target:IsVisible() and target:IsMouseOver() and true or false end)
        end
        if not here then
            local tip = self.tip
            Glass.Unplace()
            HideTip(tip)
        end
    end)
    pcall(secure.RegisterEvent, secure, "PLAYER_REGEN_DISABLED")
    secure:SetScript("OnEvent", function() Glass.Unplace() end)
    Glass.reloader = secure
    return secure
end

--- Lay the secure button over `target` now, out of a fight. `before` runs
--- first on its click. Returns true when laid.
function Glass.PlaceReload(target, before, tip)
    if type(target) ~= "table" or Fighting() then return false end
    local secure = Reloader()
    if not secure then return false end
    local ok = pcall(function()
        local left, bottom, width, height = target:GetRect()
        if not (left and bottom and width and height) then error("no rect") end
        local parent = rawget(_G, "UIParent")
        local scale = target:GetEffectiveScale() / parent:GetEffectiveScale()
        secure:ClearAllPoints()
        secure:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", left * scale, bottom * scale)
        secure:SetSize(width * scale, height * scale)
        secure.target, secure.before, secure.tip = target, before, tip
        secure:Show()
    end)
    return ok
end

--- Make `button` reload the screen: the mouse on it lays the secure button
--- over it. opts: tip (one line shown on hover), ready (a function; when it
--- answers false nothing is laid). The button's own click should do its
--- work and then call Glass.Reload(), for a click the secure button missed.
function Glass.ReloadOn(button, before, opts)
    opts = opts or {}
    if type(button) ~= "table" or type(button.HookScript) ~= "function" then return end
    pcall(button.HookScript, button, "OnEnter", function(self)
        if Glass.forwarding then return end
        ShowTip(self, opts.tip)
        if opts.ready and not opts.ready() then return end
        Glass.PlaceReload(self, before, opts.tip)
    end)
    pcall(button.HookScript, button, "OnLeave", function()
        if Glass.forwarding then return end
        HideTip(opts.tip)
    end)
end

--- Try Glass: Glass in every addon, and a reload so it is drawn.
function Glass.TryGlass()
    Glass.Answered("tried")
    Glass.SetStyle("glass")
    if Glass.card then Glass.card:Hide() end
    Glass.Reload()
end

--- Keep My Look (or the close gem). A player who already sees glass (Gold
--- Frame with Blackthornes UI) keeps glass: it is saved as their pick, so
--- the answer changes nothing they see.
function Glass.KeepLook()
    if Glass.On() then Glass.SetStyle("glass") end
    Glass.Answered("kept")
    if Glass.card then Glass.card:Hide() end
end

--- Build and show the card. Returns it.
function Glass.ShowCard()
    local board = Board()
    if board then board.glassCard = true end
    if Glass.card then
        Glass.card:Show()
        return Glass.card
    end
    Theme = Theme or ns.Theme
    local Widgets = ns.Widgets
    if not (Theme and Widgets and type(Widgets.CreateButton) == "function") then return nil end
    if not Glass.On() then Glass.FindArt() end

    local card = CreateFrame("Frame", nil, UIParent)
    card:SetFrameStrata("DIALOG")
    card:SetPoint("TOP", UIParent, "TOP", 0, -160)
    card:SetWidth(Glass.CARD_WIDTH)
    pcall(card.EnableMouse, card, true)
    pcall(card.SetClampedToScreen, card, true)
    card.glassBody = Glass.Body(card)
    card.glassShadow = Glass.Shadow(card)

    local title = Theme.CreateLabel(card, "normal", "accent", "LEFT")
    title:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -12)
    Glass.Shade(title, "accent", Glass.WORD_SHADOW_GOLD)
    title:SetText(Words("A New Look"))
    card.title = title

    local close = CreateFrame("Button", nil, card)
    Glass.Gem(close, "close")
    close:SetPoint("CENTER", card, "TOPRIGHT", -Glass.GEM_X - 2, Glass.NAME_Y - 6)
    close:SetScript("OnEnter", function(self) self.PaintGlass(1) end)
    close:SetScript("OnLeave", function(self) self.PaintGlass(0) end)
    close:SetScript("OnClick", Glass.KeepLook)
    card.close = close

    local line = Theme.CreateLabel(card, "normal", "text", "LEFT")
    line:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -40)
    line:SetWidth(Glass.CARD_WIDTH - 28)
    pcall(line.SetWordWrap, line, true)
    line:SetText(Words("Blackthornes windows have a new glass look. We kept the look you picked."))
    card.line = line

    -- Buttons as wide as their longest words need, never under 120, set
    -- to the right as in the picked card.
    local width = 120
    for _, words in ipairs({ Words("Keep My Look"), Words("Try Glass") }) do
        width = math.max(width, math.ceil(SharedWidth("small", words)) + 36)
    end
    width = math.min(width, math.floor((Glass.CARD_WIDTH - 28 - 10) / 2))
    local keep = Widgets.CreateButton(card, Words("Keep My Look"), Glass.KeepLook, { width = width, height = 24 })
    keep:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -14, 14)
    local try = Widgets.CreateButton(card, Words("Try Glass"), Glass.TryGlass, { width = width, height = 24, primary = true })
    try:SetPoint("RIGHT", keep, "LEFT", -10, 0)
    Glass.ReloadOn(try, Glass.TryGlass, { tip = Words("This reloads your screen.") })
    card.keep, card.try = keep, try

    local height = 40 + 40 + 14 + 24 + 14
    pcall(function()
        local words = line:GetStringHeight()
        if type(words) == "number" and words > 0 then height = 40 + words + 16 + 24 + 14 end
    end)
    card:SetHeight(math.ceil(height))
    Glass.card = card
    card:Show()
    return card
end

--- Show the card a little after the world loads, out of a fight, if it is
--- still needed then.
function Glass.WatchCard()
    if Glass.cardWatcher then return end
    local ok, watcher = pcall(CreateFrame, "Frame")
    if not (ok and watcher and watcher.RegisterEvent) then return end
    Glass.cardWatcher = watcher
    local function Try()
        if not Glass.CardNeeded() then return end
        local fight = false
        pcall(function() fight = InCombatLockdown() and true or false end)
        if fight then
            pcall(watcher.RegisterEvent, watcher, "PLAYER_REGEN_ENABLED")
            return
        end
        Glass.ShowCard()
    end
    Glass.TryCard = Try
    pcall(watcher.RegisterEvent, watcher, "PLAYER_ENTERING_WORLD")
    watcher:SetScript("OnEvent", function(self, event)
        pcall(self.UnregisterEvent, self, event)
        if event == "PLAYER_REGEN_ENABLED" then return Try() end
        local after = rawget(_G, "C_Timer")
        if type(after) == "table" and type(after.After) == "function" then
            after.After(Glass.CARD_WAIT, Try)
        else
            Try()
        end
    end)
end
Glass.WatchCard()

-- The fold gem, in glass.
if ns.FoldWindow then
    Wrap(ns.FoldWindow, "Add", function(house, self, frame, opts)
        local button = house(self, frame, opts)
        local trim = type(frame) == "table" and rawget(frame, "titan")
        if button and type(trim) == "table" and rawget(trim, "glass") then
            Glass.RestyleGem(button, rawget(trim, "closeButton"))
        end
        return button
    end)
end

--------------------------------------------------------------------------------
-- Window tabs inside the glass (FILE_VERSION 11)
--------------------------------------------------------------------------------

-- A point of `tex` held to `frame`'s foot moves `hang` further down.
local function Lower(tex, frame, hang)
    if type(tex) ~= "table" or type(tex.GetNumPoints) ~= "function" then return end
    local ok, count = pcall(tex.GetNumPoints, tex)
    if not ok or type(count) ~= "number" or count == 0 then return end
    local points, moved = {}, false
    for index = 1, count do
        local point, relative, relativePoint, x, y = tex:GetPoint(index)
        if relative == frame and type(relativePoint) == "string" and relativePoint:find("BOTTOM") then
            y = (y or 0) - hang
            moved = true
        end
        points[index] = { point, relative, relativePoint, x or 0, y or 0 }
    end
    if not moved then return end
    tex:ClearAllPoints()
    for _, at in ipairs(points) do tex:SetPoint(at[1], at[2], at[3], at[4], at[5]) end
end

--- Tabs hung below a window drawn inside its glass: the body and its shadow
--- reach `hang` further down over the tab row, the tabs turn to words on
--- the glass (no face, edge or glow, and the open one no taller), and a
--- line cut into the glass parts the window's contents from the tabs. The
--- gold line under the open tab is short, under its words.
function Glass.TabsInside(frame, strip, hang)
    if not Glass.On() or type(frame) ~= "table" or type(strip) ~= "table" then return end
    if rawget(strip, "glassInside") then return end
    strip.glassInside = true
    hang = tonumber(hang) or 28

    -- The body reaches down once, however many tab rows share the place.
    if not rawget(frame, "glassTabsInside") then
        frame.glassTabsInside = hang
        local body = rawget(frame, "glassBody")
        if type(body) == "table" and type(body.Each) == "function" then
            body:Each(function(tex) Lower(tex, frame, hang) end)
        end
        local shadow = rawget(frame, "glassShadow")
        if type(shadow) == "table" then
            for _, tex in ipairs(shadow) do Lower(tex, frame, hang) end
        end
        local cut = frame:CreateTexture(nil, "ARTWORK")
        cut:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 1)
        cut:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -12, 1)
        cut:SetHeight(1)
        cut:SetColorTexture(0, 0, 0, 0.6)
        local light = frame:CreateTexture(nil, "ARTWORK")
        light:SetPoint("TOPLEFT", cut, "BOTTOMLEFT")
        light:SetPoint("TOPRIGHT", cut, "BOTTOMRIGHT")
        light:SetHeight(1)
        light:SetColorTexture(1, 0.96, 0.88, 0.07) -- house-ok: the etched light, as Blackthornes UI draws it
        frame.glassTabCut = cut
        if rawget(frame, "glassGrip") then Glass.TuckGrip(frame) end
    end

    for _, tab in ipairs(rawget(strip, "tabs") or {}) do
        for _, key in ipairs({ "background", "lit", "hover" }) do Quiet(rawget(tab, key)) end
        for _, edge in ipairs(rawget(tab, "edges") or {}) do Quiet(edge) end
        for _, halo in pairs(rawget(tab, "haloTextures") or {}) do Quiet(halo) end
        -- The open tab stays in the row, the same height as the rest.
        local height = type(tab.GetHeight) == "function" and tab:GetHeight() or 26
        local setHeight, setPoint = tab.SetHeight, tab.SetPoint
        if type(setHeight) == "function" then
            tab.SetHeight = function(self) return setHeight(self, height) end
        end
        if type(setPoint) == "function" then
            tab.SetPoint = function(self, point, relative, relativePoint, x, y)
                if relative == strip then y = 0 end
                return setPoint(self, point, relative, relativePoint, x, y)
            end
        end
    end

    Quiet(rawget(strip, "lineGlow"))
    local line = rawget(strip, "line")
    if type(line) == "table" and not rawget(line, "glassShort") then
        Glass.ShortLine(strip)
        Vertical(line, { 1, 0.91, 0.66, 1 }, { 0.79, 0.63, 0.29, 1 })
    end
    local picked = rawget(strip, "selected")
    if picked and type(strip.Select) == "function" then
        strip.selected = false
        strip.lineX, strip.lineWidth = false, false
        strip:Select(picked)
    end

    return strip
end

return Glass
