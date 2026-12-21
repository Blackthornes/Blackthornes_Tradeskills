-- Blackthornes -- UI/OneSettings.lua
-- One Settings window for every Blackthornes addon (the owner said build
-- it, 2026-12-04, from the one-settings mockups). Three columns in the
-- house look, at one fixed size:
--
--   1. All Addons, then each Blackthornes addon that is loaded, with the
--      owner's emblem turning slowly in the empty space under them.
--   2. The picked addon's pages.
--   3. That page's rows, with the hand-drawn scroll bar. "Find a Setting"
--      sits in the title row and lists every row that matches.
--
-- There is no shared core addon. Every copy signs up in one global table,
-- `_G.BlackthornesOneSettings`, as it loads, and every addon joins with
-- its pages. The window is built once, by the copy with the highest
-- FILE_VERSION (the first loaded on a tie), with that addon's frame,
-- buttons and words. A page's rows are built by the addon that owns them,
-- with its own widgets, translations and saved values, the first time the
-- page shows. Every control reads its value again each time its page shows.
--
-- The same file in all five addons (a fix to it belongs in all five).
--
--   ns.OneSettings:Join(key, entry)      an addon joins (see JOIN below)
--   ns.OneSettings:Open(addonKey, page)  open the window on a page
--   ns.OneSettings:Toggle()
--
-- JOIN: entry = {
--   name      the addon's name in the left column ("Farmer")
--   order     its place in the left column
--   icon      its icon texture
--   db        function() -> its saved table, nil until loaded
--   get       function(choice) -> its value (optional; else db[choice])
--   write     function(choice, value): a shared choice written its own way,
--             quietly (the function it gave UI/SharedChoices.lua)
--   set       function(choice, value): windowScale, oneWindow, combine and
--             resetWindows, written its own way (optional)
--   restore   function(): its own Set Default (optional), on a row named
--             restoreLabel ("Farmer Settings:") with restoreHover;
--             restoreReloads true reloads the screen after it
--   parts     { tooltips = fn(kit), sounds = fn(kit), sharing = fn(kit) }:
--             its section on those All Addons pages (optional)
--   pages     { { key, text }, ... } its own pages (optional; until it has
--             them, `open` shows its own Settings)
--   page      function(pageKey, kit): builds one of its pages
--   open      function(pageKey): its own Settings (optional)
-- }
--
-- The All Addons rows set every addon at once: the look choices go through
-- UI/SharedChoices.lua as before; the rest are each addon's own write, in
-- turn. No saved key changes name, and nothing changes until the player
-- picks something.
--
-- FILE_VERSION 4 (2026-12-05): "Use TomTom:" became "Arrow:", a pick of
-- Blackthornes and whichever of TomTom and Polestar are installed (hidden
-- when neither is), saved as `arrowBy` (Logic/Polestar.lua).
--
-- FILE_VERSION 5 (2026-12-17): Window Style picks Glass, Gold Frame or
-- Game (UI/GlassLook.lua), and Colors shows only with Gold Frame.
-- FILE_VERSION 6 (2026-12-17): in the glass look the columns sit on the
-- window's glass parted by cut lines, a picked row is a gold edge and gold
-- words, and the scroll bar is a thin quiet line.
-- FILE_VERSION 7 (2026-12-17, the approved glass mockups): each column is a
-- well of its own, darker than the window; a picked row has a warm gold
-- fill; a small B sits before "Settings".
-- FILE_VERSION 8 (2026-12-18): Reload buttons and a Set Default that
-- reloads run the game's own /reload through the glass file's secure button
-- (Glass.ReloadOn); the game blocks ReloadUI from addon code.
-- FILE_VERSION 9 (2026-12-21): What's New: Open only opens; a second click
-- left the window up instead of closing it.

local ADDON, ns = ...

local L = ns.L or setmetatable({}, { __index = function(_, key) return key end })

local FILE_VERSION = 9

local OneSettings = {}
ns.OneSettings = OneSettings
OneSettings.FILE_VERSION = FILE_VERSION

-- The window, in its own units (the mockup's sizes).
OneSettings.WIDTH = 940
OneSettings.HEIGHT = 580
local TITLE_HEIGHT = 38
local EDGE = 10
local ADDONS_WIDTH = 176
local PAGES_WIDTH = 172
local COLUMN_GAP = 8
local ITEM_HEIGHT = 30
local ROW_HEIGHT = 28
local SECTION_HEIGHT = 34
local ROW_PAD = 14
local CONTROL_PAD = 26
local BAR_WIDTH = 6
local WHEEL_STEP = 56
-- The emblem in the left column, and one full turn of its ring.
local EMBLEM_SIZE = 112
-- The small B before the window's name in the glass look.
local MARK_SIZE = 16
OneSettings.TURN_SECONDS = 50

-- The All Addons pages, in order. A page with nothing on it is left out.
OneSettings.ALL_PAGES = {
    { key = "visual", text = L["Visual Styles"] },
    { key = "panels", text = L["Panels"] },
    { key = "arrows", text = L["Arrows"] },
    { key = "tooltips", text = L["Tooltips"] },
    { key = "sounds", text = L["Sounds"] },
    { key = "sharing", text = L["Sharing"] },
    { key = "whatsnew", text = L["What's New"] },
    { key = "about", text = L["About"] },
}

-- Choices set in one place for every addon: only the first addon that
-- joined writes them (the one window, the one minimap button and the window
-- spots are kept for all of them already).
OneSettings.ONCE = { oneWindow = true, combine = true, resetWindows = true }

local hub = rawget(_G, "BlackthornesOneSettings")
if type(hub) ~= "table" then
    hub = {}
    _G.BlackthornesOneSettings = hub
end
hub.copies = hub.copies or {}
hub.entries = hub.entries or {}
hub.copies[#hub.copies + 1] = { version = FILE_VERSION, api = OneSettings, ns = ns, addon = ADDON }
OneSettings.hub = hub

--- The copy that builds the window: the highest FILE_VERSION, the first
--- loaded on a tie.
function OneSettings.Drawer()
    local best
    for _, copy in ipairs(hub.copies) do
        if not best or (copy.version or 0) > (best.version or 0) then best = copy end
    end
    return best
end

local function IsDrawer()
    local best = OneSettings.Drawer()
    return best ~= nil and best.api == OneSettings
end

--- Every addon that joined, in left column order.
function OneSettings.Entries()
    local list = {}
    for _, entry in pairs(hub.entries) do list[#list + 1] = entry end
    table.sort(list, function(a, b)
        if (a.order or 99) ~= (b.order or 99) then return (a.order or 99) < (b.order or 99) end
        return tostring(a.key) < tostring(b.key)
    end)
    return list
end

--- This addon joins: its pages, its parts of the All Addons pages and how
--- it writes the choices they share.
function OneSettings:Join(key, entry)
    if type(key) ~= "string" or type(entry) ~= "table" then return end
    entry.key = key
    entry.copy = OneSettings
    hub.entries[key] = entry
end

--------------------------------------------------------------------------------
-- Small helpers
--------------------------------------------------------------------------------

local function Number(value)
    if type(value) == "number" and value == value then return value end
    return nil
end

--- How wide `text` is drawn at `size`; Tradeskills measures by size with
--- MeasureText, the others with TextWidth.
local function Measure(size, text)
    local Theme = ns.Theme
    text = tostring(text or "")
    if Theme and type(Theme.MeasureText) == "function" then
        local ok, width = pcall(Theme.MeasureText, size, text)
        if ok and Number(width) then return width end
    end
    if Theme and type(Theme.TextWidth) == "function" then
        local ok, width = pcall(Theme.TextWidth, size, text)
        if ok and Number(width) then return width end
    end
    return #text * 6
end
OneSettings.Measure = Measure

local function SaveOf(entry)
    if type(entry.db) ~= "function" then return nil end
    local ok, db = pcall(entry.db)
    if ok and type(db) == "table" then return db end
    return nil
end

--- A plain colored rectangle.
local function Fill(frame, key, alpha, layer, sublevel)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel)
    texture:SetAllPoints(frame)
    texture:SetColorTexture(ns.Theme.Unpack(key, alpha))
    return texture
end

--- A 1 px line along one side of `frame`.
local function Line(frame, side, key, alpha, layer)
    local line = frame:CreateTexture(nil, layer or "BORDER")
    line:SetColorTexture(ns.Theme.Unpack(key, alpha))
    if side == "BOTTOM" or side == "TOP" then
        line:SetPoint(side .. "LEFT")
        line:SetPoint(side .. "RIGHT")
        line:SetHeight(1)
    else
        line:SetPoint("TOP" .. side)
        line:SetPoint("BOTTOM" .. side)
        line:SetWidth(1)
    end
    return line
end

--- True while the glass look is on (UI/GlassLook.lua).
local function Glassy()
    local Glass = ns.GlassLook
    return Glass and type(Glass.On) == "function" and Glass.On() == true or false
end

--- A column well: the dark glass with a 1 px edge. In the glass look each
--- column is a well of its own, sunk darker than the window's glass, with
--- the window's glass showing in the gap between them (FILE_VERSION 7).
local function Well(parent)
    local well = CreateFrame("Frame", nil, parent)
    if Glassy() then
        Fill(well, "wellDeep")
        return well
    end
    Fill(well, "glassAlt")
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do Line(well, side, "border", 1, "BORDER") end
    return well
end

--- The one-sentence hover a row shows: its name in gold, then the words.
local function ShowHover(owner, title, words)
    if not (GameTooltip and words and words ~= "") then return end
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    GameTooltip:SetText(title or "", ns.Theme.Unpack("accent"))
    GameTooltip:AddLine(words, 1, 1, 1, true)
    GameTooltip:Show()
end

local function HideHover(owner)
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

--------------------------------------------------------------------------------
-- The kit: what a page's rows are built with. Made by the copy of the addon
-- that owns the page, so its own widgets and words are used.
--------------------------------------------------------------------------------

local Kit = {}
Kit.__index = Kit

--- A kit that lays rows down `content`, `width` wide.
function OneSettings.NewKit(content, width, where)
    return setmetatable({
        content = content, width = width, y = 0, rows = {}, syncs = {},
        stripe = 0, where = where or "", ns = ns,
    }, Kit)
end

--- Room above the next row.
function Kit:Space(height)
    self.y = self.y + (height or 8)
end

--- A gold heading over the rows that follow.
function Kit:Section(text)
    local section = CreateFrame("Frame", nil, self.content)
    section:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -self.y)
    section:SetSize(self.width, SECTION_HEIGHT)
    local heading = ns.Theme.CreateLabel(section, "normal", "heading")
    heading:SetPoint("BOTTOMLEFT", ROW_PAD - 2, 7)
    heading:SetPoint("RIGHT", -ROW_PAD, 0)
    heading:SetJustifyH("LEFT")
    heading:SetText(text)
    section.heading = heading
    self.y = self.y + SECTION_HEIGHT
    self.stripe = 0
    self.section = text
    return section
end

local function PaintRow(row)
    local over = row.over
    row.hoverFill:SetShown(over)
    row.edge:SetShown(over)
end

--- Keep the row lit while the mouse is over it or a control on it: its
--- controls take the mouse, so it checks until the mouse leaves the row.
local function LightRow(row)
    row.over = true
    PaintRow(row)
    ShowHover(row, row.labelText, row.hover)
    row:SetScript("OnUpdate", function(self)
        local ok, over = pcall(self.IsMouseOver, self)
        if ok and over then return end
        self:SetScript("OnUpdate", nil)
        self.over = false
        PaintRow(self)
        HideHover(self)
    end)
end

--- One setting: its name on the left, its control on the right, on dark
--- glass in turn with a 1 px line under it. `hover` is one sentence, or nil.
function Kit:Row(label, hover)
    local row = CreateFrame("Frame", nil, self.content)
    row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -self.y)
    row:SetSize(self.width, ROW_HEIGHT)
    self.stripe = self.stripe + 1
    Fill(row, self.stripe % 2 == 1 and "glass" or "glassAlt")
    Line(row, "BOTTOM", "border", 0.6)
    row.hoverFill = Fill(row, "glassHover", 1, "BACKGROUND", 1)
    row.edge = Line(row, "LEFT", "accent", 1, "ARTWORK")
    row.edge:SetWidth(2)
    PaintRow(row)

    local text = ns.Theme.CreateLabel(row, "small", "text")
    text:SetPoint("LEFT", ROW_PAD, 0)
    text:SetJustifyH("LEFT")
    text:SetText(label)
    row.label = text
    row.labelText = label
    row.hover = hover

    row:EnableMouse(true)
    row:SetScript("OnEnter", LightRow)
    -- A click on the row flips its switch (Widgets.CreateSwitch joins the
    -- row it is made on), so the switch is easy to hit.
    row.flipsSwitch = true
    row:SetScript("OnMouseUp", function(self, button)
        local switch = rawget(self, "rowSwitch")
        local click = switch and button ~= "RightButton" and switch:GetScript("OnClick")
        if click then click(switch, "LeftButton") end
    end)

    self.y = self.y + ROW_HEIGHT
    self.rows[#self.rows + 1] = { frame = row, label = label, section = self.section, top = self.y - ROW_HEIGHT }
    return row
end

--- Put `control` at the row's right end, and leave the name the room left.
function Kit:Place(row, control, gap)
    control:ClearAllPoints()
    control:SetPoint("RIGHT", row, "RIGHT", -(gap or CONTROL_PAD), 0)
    local ok, width = pcall(control.GetWidth, control)
    width = ok and Number(width) or 120
    row.label:SetPoint("RIGHT", row, "RIGHT", -(CONTROL_PAD + width + 10), 0)
    row.label:SetWordWrap(true)
    row.control = control
    return control
end

--- Run `fn` each time the page shows, to read the saved value again.
function Kit:OnSync(fn)
    self.syncs[#self.syncs + 1] = fn
end

function Kit:Sync()
    for _, fn in ipairs(self.syncs) do pcall(fn) end
end

--- A switch row. get() -> on; set(on).
function Kit:Switch(label, hover, get, set)
    local Widgets = ns.Widgets
    local row = self:Row(label, hover)
    local make = Widgets.CreateSwitch or Widgets.CreateCheckbox
    local switch = make(row, nil, function(checked) set(checked and true or false) end, false)
    self:Place(row, switch)
    self:OnSync(function() switch:SetChecked(get() and true or false) end)
    return row, switch
end

--- A choice row: a pick bar for two to four short words, else a drop-down.
--- choices = { { text, value }, ... }; get() -> value; set(value).
function Kit:Pick(label, hover, choices, get, set, opts)
    local Widgets = ns.Widgets
    local row = self:Row(label, hover)
    local widest = 0
    for _, choice in ipairs(choices) do widest = math.max(widest, Measure("small", choice.text)) end
    local options = { maxWidth = (opts and opts.maxWidth) or 300, width = math.max(140, math.ceil(widest) + 34) }
    local control = (Widgets.CreatePickDropdown or Widgets.CreateDropdown)(row, choices, function(value)
        set(value)
    end, options)
    self:Place(row, control)
    -- What a click on a choice does, for code that picks one by value.
    control.choose = function(value)
        control:SetValue(value)
        set(value)
    end
    self:OnSync(function() control:SetValue(get()) end)
    return row, control
end

--- A button row; the button says what it does.
function Kit:Button(label, hover, text, onClick)
    local Widgets = ns.Widgets
    local row = self:Row(label, hover)
    local width = math.max(90, math.ceil(Measure("small", text)) + 28)
    local button = Widgets.CreateButton(row, text, onClick, { width = width, height = 20 })
    self:Place(row, button)
    return row, button
end

--- How long the red Confirm waits for the second click, in seconds.
OneSettings.CONFIRM_WAIT = 4

--- A button that says Confirm on the first click and runs `onConfirm` on a
--- second click within CONFIRM_WAIT seconds.
function Kit:Confirm(label, hover, text, onConfirm, reloads)
    local Widgets = ns.Widgets
    local Glass = reloads and ns.GlassLook or nil
    local row = self:Row(label, hover)
    local width = math.max(90, math.ceil(math.max(Measure("small", text), Measure("small", L["Confirm"]))) + 28)
    local button
    local armed = 0
    local function Disarm()
        armed = 0
        if button.SetText then button:SetText(text) end
        if button.SetConfirming then button:SetConfirming(false) end
        if Glass and Glass.Unplace then Glass.Unplace(button) end
    end
    -- The second click when it reloads: the game's own /reload, laid over
    -- the button once armed (the game blocks ReloadUI from addon code).
    local function Confirmed()
        Disarm()
        onConfirm()
        if Glass and Glass.Reload then Glass.Reload() end
    end
    button = Widgets.CreateButton(row, text, function()
        local now = (GetTime and GetTime()) or 0
        if armed > 0 and now - armed <= OneSettings.CONFIRM_WAIT then
            Confirmed()
            return
        end
        armed = now
        if button.SetText then button:SetText(L["Confirm"]) end
        if button.SetConfirming then button:SetConfirming(true) end
        if Glass and Glass.PlaceReload then Glass.PlaceReload(button, Confirmed) end
        if C_Timer and C_Timer.After then
            C_Timer.After(OneSettings.CONFIRM_WAIT, function()
                if armed == now then Disarm() end
            end)
        end
    end, { width = width, height = 20 })
    if Glass and Glass.ReloadOn then
        Glass.ReloadOn(button, Confirmed, { ready = function() return armed > 0 end })
    end
    self:Place(row, button)
    return row, button
end

--- A number row: the house stepper where the addon has one, else a
--- drop-down of its steps. opts = { min, max, step, format }.
function Kit:Stepper(label, hover, opts, get, set)
    local Widgets = ns.Widgets
    if not Widgets.CreateStepper then
        local choices = {}
        for value = opts.min, opts.max, opts.step do
            choices[#choices + 1] = { text = opts.format and opts.format(value) or tostring(value), value = value }
        end
        return self:Pick(label, hover, choices, get, set, { maxWidth = 1 })
    end
    local row = self:Row(label, hover)
    local stepper = Widgets.CreateStepper(row, {
        min = opts.min, max = opts.max, step = opts.step, exact = true,
        format = opts.format, value = get(),
        onChange = function(value) set(value) end,
    })
    self:Place(row, stepper)
    self:OnSync(function() stepper:SetValue(get(), true) end)
    return row, stepper
end

--- A typing row: a box at the right end. Enter keeps what was typed.
--- get() -> text; set(text).
function Kit:Box(label, hover, placeholder, get, set)
    local Widgets = ns.Widgets
    local row = self:Row(label, hover)
    local box = Widgets.CreateSearchBox(row, placeholder or "", nil, function(text) set(text or "") end, { plain = true })
    box:SetSize(240, 20)
    self:Place(row, box)
    self:OnSync(function()
        if box.SetText and not (box.HasFocus and box:HasFocus()) then pcall(box.SetText, box, get() or "") end
    end)
    return row, box
end

--- A line of muted words that says how something stands (what came in
--- from sharing, and when), read again each time the page shows.
function Kit:Note(get)
    local holder = CreateFrame("Frame", nil, self.content)
    holder:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -self.y)
    holder:SetSize(self.width, ROW_HEIGHT)
    local text = ns.Theme.CreateLabel(holder, "small", "muted")
    text:SetPoint("LEFT", ROW_PAD, 0)
    text:SetPoint("RIGHT", -CONTROL_PAD, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    self.y = self.y + ROW_HEIGHT
    self:OnSync(function() text:SetText(get() or "") end)
    return holder, text
end

--- Something drawn its own way (the About page): `frame` is placed and
--- `height` kept for it.
function Kit:Custom(frame, height)
    frame:SetParent(self.content)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", self.content, "TOPLEFT", ROW_PAD, -self.y)
    self.y = self.y + (height or 0)
    return frame
end

--- A Reload button left of a row's control, shown only while `needed()`.
function Kit:Reload(row, needed)
    local Widgets = ns.Widgets
    -- The game blocks ReloadUI from addon code: the glass file lays the
    -- game's own /reload over the button (Glass.ReloadOn).
    local Glass = ns.GlassLook
    local button = Widgets.CreateButton(row, L["Reload"], function()
        if Glass and Glass.Reload then Glass.Reload() end
    end, { width = math.max(60, math.ceil(Measure("small", L["Reload"])) + 24), height = 20 })
    if Glass and Glass.ReloadOn then Glass.ReloadOn(button) end
    button:SetPoint("RIGHT", row.control, "LEFT", -8, 0)
    button:Hide()
    local function Check()
        local ok, on = pcall(needed)
        button:SetShown(ok and on == true)
    end
    self:OnSync(Check)
    return button, Check
end

--------------------------------------------------------------------------------
-- The All Addons pages (built by the copy that draws the window)
--------------------------------------------------------------------------------

--- Every addon writes `choice` its own way, quietly. `once` writes it in
--- the first addon only.
function OneSettings.WriteAll(choice, value, field)
    for _, entry in ipairs(OneSettings.Entries()) do
        local fn = entry[field or "write"]
        if type(fn) == "function" then
            pcall(fn, choice, value)
            if OneSettings.ONCE[choice] then return end
        end
    end
end

--- What the addons' saves say for `choice`, from the first that knows.
function OneSettings.Read(choice, fallback)
    for _, entry in ipairs(OneSettings.Entries()) do
        if type(entry.get) == "function" then
            local ok, value = pcall(entry.get, choice)
            if ok and value ~= nil then return value end
        else
            local db = SaveOf(entry)
            if db and db[choice] ~= nil then return db[choice] end
        end
    end
    return fallback
end

local function Shared() return ns.SharedChoices end

--- Look and window rows.
local function BuildVisual(kit)
    local Theme = ns.Theme
    local Look = ns.BlizzardLook

    local Glass = ns.GlassLook
    local hasGlass = Glass and type(Glass.Wanted) == "function"
    local function Wanted()
        if hasGlass then return Glass.Wanted() end
        return Look and Look.Wanted and Look.Wanted() or OneSettings.Read("windowStyle", "titanforged")
    end
    local styles = {}
    if hasGlass then styles[#styles + 1] = { text = L["Glass"], value = "glass" } end
    styles[#styles + 1] = { text = hasGlass and L["Gold Frame"] or L["Blackthornes"], value = "titanforged" }
    styles[#styles + 1] = { text = L["Game"], value = "blizzard" }
    local _, style = kit:Pick(L["Window Style:"], nil, styles, Wanted, function(value)
        OneSettings.WriteAll("windowStyle", value)
        -- A pick here answers the one-time card about the glass look.
        if hasGlass and type(Glass.Answered) == "function" then
            Glass.Answered(value == "glass" and "tried" or "kept")
        end
        kit:Sync()
    end)
    local styleRow = kit.rows[#kit.rows].frame
    kit:Reload(styleRow, function()
        if hasGlass and type(Glass.Drawn) == "function" then return Wanted() ~= Glass.Drawn() end
        local drawn = Look and Look.Style and Look.Style() or "titanforged"
        return OneSettings.Read("windowStyle", "titanforged") ~= drawn
    end)

    local S = Shared()
    if S and S.LOOKS then
        local fontNames = { house = L["Blackthornes"], game = L["Game"], clear = L["Plain"] }
        local choices = {}
        for _, value in ipairs(S.LOOKS.font) do choices[#choices + 1] = { text = fontNames[value] or value, value = value } end
        kit:Pick(L["Font:"], L["Plain is easiest to read and has Russian letters."], choices,
            function() return S:Look("font") end,
            function(value) S:SetLook("font", value) kit:Sync() end)
        kit:Reload(kit.rows[#kit.rows].frame, function() return S:NeedsReload("font") end)
    end

    local sizes = { "normal", "large", "larger" }
    local sizeNames = { normal = L["Normal"], large = L["Large"], larger = L["Larger"] }
    local sizeChoices = {}
    for _, value in ipairs(sizes) do sizeChoices[#sizeChoices + 1] = { text = sizeNames[value], value = value } end
    kit:Pick(L["Text Size:"], nil, sizeChoices,
        function() return OneSettings.Read("textSize", "normal") end,
        function(value) OneSettings.WriteAll("textSize", value) kit:Sync() end)
    kit:Reload(kit.rows[#kit.rows].frame, function()
        local steps = Theme.TEXT_STEPS or {}
        local step = Theme.TextStep and Theme.TextStep() or 0
        return (steps[OneSettings.Read("textSize", "normal")] or 0) ~= step
    end)

    if S and S.LOOKS then
        local colorNames = { warm = L["Warm"], darker = L["Dark"], blue = L["Blue"] }
        local choices = {}
        for _, value in ipairs(S.LOOKS.colors) do choices[#choices + 1] = { text = colorNames[value] or value, value = value } end
        local colorsRow = kit:Pick(L["Colors:"], nil, choices,
            function() return S:Look("colors") end,
            function(value) S:SetLook("colors", value) kit:Sync() end)
        kit:Reload(kit.rows[#kit.rows].frame, function() return S:NeedsReload("colors") end)
        -- Colors belong to Gold Frame: the row shows only while it is picked.
        -- It is the page's last row, so nothing below it moves.
        if hasGlass then
            kit:OnSync(function() colorsRow:SetShown(Wanted() == "titanforged") end)
        end
    end
    return style
end

local function Percent(value) return tostring(value) .. "%" end

local MOTION = { "full", "subtle", "off" }

--- The windows, and the Set Default buttons.
local function BuildPanels(kit)
    kit:Section(L["Windows"])
    local Window = ns.SharedWindow
    if Window and Window.On then
        kit:Switch(L["All Addons in One Window:"], nil,
            function() return Window.On() end,
            function(on) OneSettings.WriteAll("oneWindow", on, "set") end)
    end
    local Minimap = ns.SharedMinimap
    if Minimap and Minimap.Combined then
        kit:Switch(L["One Minimap Button:"], nil,
            function() return Minimap.Combined() end,
            function(on)
                if Minimap.SetCombined then Minimap.SetCombined(on) end
            end)
    end
    local Widgets = ns.Widgets
    kit:Stepper(L["Window Size:"], nil, {
        min = Widgets.SIZE_MIN or 70, max = Widgets.SIZE_MAX or 150, step = 10, format = Percent,
    }, function() return Number(OneSettings.Read("windowScale", 100)) or 100 end,
    function(value) OneSettings.WriteAll("windowScale", value, "set") end)

    local S = Shared()
    if S and S.LOOKS then
        kit:Pick(L["Folded Windows:"], nil, {
            { text = L["Round Button"], value = "round" },
            { text = L["Small Bar"], value = "bar" },
        }, function() return S:Look("fold") end, function(value) S:SetLook("fold", value) end)
    end

    local motionNames = { full = L["Full"], subtle = L["Less"], off = L["Off"] }
    local choices = {}
    for _, value in ipairs(MOTION) do choices[#choices + 1] = { text = motionNames[value], value = value } end
    kit:Pick(L["Motion:"], nil, choices,
        function() return ns.Motion and ns.Motion.Level and ns.Motion.Level() or "full" end,
        function(value) OneSettings.WriteAll("effects", value) end)

    kit:Section(L["Reset"])
    kit:Button(L["Window Locations:"], L["Puts every window back where it started. Your settings stay."],
        L["Set Default"], function() OneSettings.WriteAll("resetWindows", true, "set") end)
    for _, entry in ipairs(OneSettings.Entries()) do
        if type(entry.restore) == "function" then
            local words = entry.restoreHover
            kit:Confirm(entry.restoreLabel or entry.name, words, L["Set Default"], function() entry.restore() end, entry.restoreReloads)
        end
    end
end

local ARROW_ROWS = {
    { "arrowRoute", L["Lead Me There:"], L["Step by step, across zones and the sea."] },
    { "arrowTeleports", L["Use Teleports:"] },
    { "arrowDanger", L["Walk Around Danger:"] },
    { "arrowTrail", L["Trail on Minimap:"] },
    { "arrowCorpse", L["Lead Me to My Body:"] },
}

local function TomTomThere()
    local tomtom = rawget(_G, "TomTom")
    return type(tomtom) == "table" and type(tomtom.AddWaypoint) == "function"
end

local function PolestarThere()
    local link = rawget(ns, "Polestar")
    if not (type(link) == "table" and type(link.Installed) == "function") then return false end
    local ok, there = pcall(link.Installed)
    return ok and there == true
end

--- Blackthornes and whichever other arrows are installed, or nil when
--- there is nothing to pick.
local function ArrowChoices()
    local tomtom, polestar = TomTomThere(), PolestarThere()
    if not (tomtom or polestar) then return nil end
    local choices = { { text = L["Blackthornes"], value = "ours" } }
    if tomtom then choices[#choices + 1] = { text = "TomTom", value = "tomtom" } end
    if polestar then choices[#choices + 1] = { text = "Polestar", value = "polestar" } end
    return choices
end

--- The arrow in use: the pick when it is installed, else the old rule
--- (TomTom unless "Use TomTom" was unticked).
local function ArrowBy()
    local by = OneSettings.Read("arrowBy")
    if by == "ours" then return "ours" end
    if by == "polestar" and PolestarThere() then return "polestar" end
    if by == "tomtom" then return TomTomThere() and "tomtom" or "ours" end
    if OneSettings.Read("useTomTom", true) ~= false and TomTomThere() then return "tomtom" end
    return "ours"
end

--- The rows every arrow follows.
local function BuildArrows(kit)
    kit:Section(L["Every Arrow"])
    local choices = ArrowChoices()
    if choices then
        kit:Pick(L["Arrow:"], nil, choices, ArrowBy,
            function(value) OneSettings.WriteAll("arrowBy", value) end)
    end
    for _, spec in ipairs(ARROW_ROWS) do
        local choice = spec[1]
        kit:Switch(spec[2], spec[3],
            function() return OneSettings.Read(choice, true) ~= false end,
            function(on) OneSettings.WriteAll(choice, on) end)
    end
    kit:Pick(L["Arrow Size:"], nil, {
        { text = "50%", value = 50 }, { text = "75%", value = 75 }, { text = "100%", value = 100 },
    }, function() return Number(OneSettings.Read("arrowSize", 100)) or 100 end,
    function(value) OneSettings.WriteAll("arrowSize", value) end)
end

--- Each addon's own section on a page that gathers them (Tooltips, Sounds,
--- Sharing), built by that addon.
local function BuildParts(kit, part)
    local any = false
    for _, entry in ipairs(OneSettings.Entries()) do
        local fn = type(entry.parts) == "table" and entry.parts[part]
        if type(fn) == "function" then
            local own = entry.copy and entry.copy.NewKit and entry.copy.NewKit(kit.content, kit.width, kit.where) or kit
            own.y, own.rows, own.syncs = kit.y, kit.rows, kit.syncs
            own:Section(entry.name)
            local ok, problem = pcall(fn, own)
            if not ok and ns.Debug then ns.Debug("settings part:", tostring(problem)) end
            kit.y = own.y
            any = true
        end
    end
    return any
end

local function BuildSounds(kit)
    kit:Space(8)
    kit:Switch(L["Mute All Sounds:"], nil,
        function() return ns.Muted and ns.Muted() or false end,
        function(on)
            local S = Shared()
            if S and S.SetMute then S:SetMute(on) end
            OneSettings.WriteAll("muteSounds", on)
        end)
    BuildParts(kit, "sounds")
end

--- What's New: the window that lists every addon's notes, and when it comes
--- up by itself.
local function WhatsNewModule()
    local found = rawget(ns, "WhatsNew")
    if found then return found end
    for _, module in ipairs(rawget(ns, "moduleOrder") or {}) do
        if module.name == "WhatsNew" then return module end
    end
    return nil
end

local function BuildWhatsNew(kit)
    kit:Space(8)
    kit:Button(L["What's New:"], nil, L["Open"], function()
        local whatsNew = WhatsNewModule()
        if not (whatsNew and whatsNew.Toggle) then return end
        -- Toggle closes a window that shows; this button only opens.
        local ok, shown = pcall(function()
            local owner = whatsNew.Owner and whatsNew.Owner()
            return owner and owner.frame and owner.frame:IsShown()
        end)
        if ok and shown then return end
        whatsNew:Toggle()
    end)
    local words = { motion = L["Show With Motion"], show = L["Show"], off = L["Off"] }
    kit:Pick(L["After Updates:"], nil, {
        { text = words.motion, value = "motion" },
        { text = words.show, value = "show" },
        { text = words.off, value = "off" },
    }, function()
        local whatsNew = WhatsNewModule()
        if not whatsNew then return "motion" end
        local okOn, on = pcall(whatsNew.IsOn, whatsNew)
        if okOn and on == false then return "off" end
        local okMotion, motion = pcall(whatsNew.IsMotionOn, whatsNew)
        if okMotion and motion == false then return "show" end
        return "motion"
    end, function(value)
        local whatsNew = WhatsNewModule()
        if not whatsNew then return end
        pcall(whatsNew.SetOn, whatsNew, value ~= "off")
        if value ~= "off" then pcall(whatsNew.SetMotionOn, whatsNew, value == "motion") end
    end)
    -- One chat line, once, naming the Blackthornes addons the player does
    -- not have (Core/SisterNote.lua); off here is off in all of them.
    local Sisters = rawget(ns, "SisterNote")
    if Sisters and Sisters.IsOn and Sisters.SetOn then
        kit:Switch(L["Sister Addons:"], L["Says once in chat which Blackthornes addons you don't have."],
            function() return Sisters:IsOn() end, function(on) Sisters:SetOn(on) end)
    end
end

local function BuildAbout(kit)
    local About = rawget(ns, "About")
    if not (About and About.Info) then return end
    local width = kit.width - ROW_PAD * 2
    kit:Space(10)
    if About.Note then
        local ok, note = pcall(About.Note, About, kit.content, width)
        if ok and note then kit:Custom(note, (Number(note.fixedHeight) or 0) + 12) end
    end
    local ok, info = pcall(About.Info, About, kit.content, width)
    if ok and info then kit:Custom(info, (Number(info.fixedHeight) or 0) + 12) end
end

-- What builds each All Addons page.
OneSettings.ALL_BUILDERS = {
    visual = BuildVisual,
    panels = BuildPanels,
    arrows = BuildArrows,
    tooltips = function(kit) return BuildParts(kit, "tooltips") end,
    sounds = BuildSounds,
    sharing = function(kit) return BuildParts(kit, "sharing") end,
    whatsnew = BuildWhatsNew,
    about = BuildAbout,
}

--- True when an All Addons page has something on it.
local function AllPageHas(key)
    if key == "tooltips" or key == "sharing" then
        for _, entry in ipairs(OneSettings.Entries()) do
            if type(entry.parts) == "table" and type(entry.parts[key]) == "function" then return true end
        end
        return false
    end
    return true
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------

local Window = {}
OneSettings.Window = Window

--- The pages of the addon picked in the left column.
local function PagesOf(addonKey)
    if addonKey == "all" then
        local list = {}
        for _, def in ipairs(OneSettings.ALL_PAGES) do
            if AllPageHas(def.key) then list[#list + 1] = { key = def.key, text = def.text } end
        end
        return list
    end
    local entry = hub.entries[addonKey]
    if not entry then return {} end
    if type(entry.pages) == "table" and #entry.pages > 0 then return entry.pages end
    return { { key = "open", text = L["Settings"] } }
end

--- A list item in the left or middle column: dark glass, lit gold under
--- the mouse, the picked one with a bright gold left edge.
local function Item(parent, width, onClick)
    local item = CreateFrame("Button", nil, parent)
    item:SetSize(width, ITEM_HEIGHT)
    item.fill = Fill(item, "glassAlt")
    item.hoverFill = Fill(item, "glassHover", 1, "BACKGROUND", 1)
    item.activeFill = Fill(item, "glassActive", 1, "BACKGROUND", 2)
    Line(item, "BOTTOM", "border", 0.6)
    item.edge = Line(item, "LEFT", "accentHi", 1, "ARTWORK")
    item.edge:SetWidth(3)
    item.text = ns.Theme.CreateLabel(item, "small", "text")
    item.text:SetPoint("LEFT", 12, 0)
    item.text:SetPoint("RIGHT", -8, 0)
    item.text:SetJustifyH("LEFT")
    item.text:SetWordWrap(true)
    -- In the glass look a row is a shade lighter than its well, and a
    -- picked row is a warm gold fill with its gold edge and gold words.
    if Glassy() then
        item.fill:SetColorTexture(ns.Theme.Unpack("glassHover", 0.7))
    end

    function item:Paint()
        local picked, over = self.picked, self.over
        self.activeFill:SetShown(picked)
        self.hoverFill:SetShown(over and not picked)
        self.edge:SetShown(picked or over)
        self.edge:SetVertexColor(1, 1, 1, picked and 1 or 0.6)
        local pickedKey = Glassy() and "accentHi" or "heading"
        self.text:SetTextColor(ns.Theme.Unpack(picked and pickedKey or (over and "accentHi" or "text")))
    end
    item:SetScript("OnEnter", function(self) self.over = true self:Paint() end)
    item:SetScript("OnLeave", function(self) self.over = false self:Paint() end)
    item:SetScript("OnClick", function(self) onClick(self) end)
    item:Paint()
    return item
end

--- The emblem: a dark disc, the thorn ring that turns, and the B over it.
local function BuildEmblem(parent)
    local base = ([[Interface\AddOns\%s\Media\OneSettings\]]):format(ADDON or "")
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(EMBLEM_SIZE, EMBLEM_SIZE + 22)

    local disc = holder:CreateTexture(nil, "ARTWORK", nil, 0)
    disc:SetTexture(base .. "Disc")
    disc:SetSize(EMBLEM_SIZE, EMBLEM_SIZE)
    disc:SetPoint("TOP")

    local ring = holder:CreateTexture(nil, "ARTWORK", nil, 1)
    ring:SetTexture(base .. "Ring")
    ring:SetSize(EMBLEM_SIZE - 8, EMBLEM_SIZE - 8)
    ring:SetPoint("CENTER", disc, "CENTER")

    local center = holder:CreateTexture(nil, "ARTWORK", nil, 2)
    center:SetTexture(base .. "Center")
    center:SetSize(EMBLEM_SIZE - 8, EMBLEM_SIZE - 8)
    center:SetPoint("CENTER", disc, "CENTER")

    local name = ns.Theme.CreateLabel(holder, "small", "accent", "CENTER")
    name:SetPoint("TOP", disc, "BOTTOM", 0, -4)
    name:SetText(L["Blackthornes"])
    name:SetAlpha(0.75)

    holder.ring, holder.center, holder.disc = ring, center, disc

    -- One full turn about every TURN_SECONDS, by the game's own animation,
    -- played only while the window shows and Motion is Full.
    local ok, group = pcall(ring.CreateAnimationGroup, ring)
    if ok and group then
        local okSpin, spin = pcall(group.CreateAnimation, group, "Rotation")
        if okSpin and spin then
            pcall(spin.SetDegrees, spin, -360)
            pcall(spin.SetDuration, spin, OneSettings.TURN_SECONDS)
            pcall(spin.SetOrigin, spin, "CENTER", 0, 0)
            pcall(group.SetLooping, group, "REPEAT")
            holder.spin = group
        end
    end

    function holder:Turn(on)
        local group = rawget(self, "spin")
        if not group then return end
        if on then
            if not (group.IsPlaying and group:IsPlaying()) then pcall(group.Play, group) end
        else
            pcall(group.Stop, group)
        end
    end
    return holder
end

--- True when the emblem may turn: Motion on Full.
function OneSettings.MayTurn()
    local level = ns.Motion and ns.Motion.Level and ns.Motion.Level() or "full"
    return level == "full"
end

--- The scrolled right column and its hand-drawn bar.
local function BuildScroll(parent)
    local view = CreateFrame("ScrollFrame", nil, parent)
    view:SetPoint("TOPLEFT", 1, -1)
    view:SetPoint("BOTTOMRIGHT", -(BAR_WIDTH + 6), 1)
    local child = CreateFrame("Frame", nil, view)
    child:SetSize(10, 10)
    view:SetScrollChild(child)
    view:EnableMouseWheel(true)

    local track = CreateFrame("Frame", nil, parent)
    track:SetPoint("TOPRIGHT", -4, -8)
    track:SetPoint("BOTTOMRIGHT", -4, 8)
    track:SetWidth(BAR_WIDTH)
    -- In the glass look the bar is a thin quiet line with no groove.
    local glass = Glassy()
    if not glass then
        Fill(track, "glassAlt")
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do Line(track, side, "border") end
    end

    local thumb = CreateFrame("Frame", nil, track)
    thumb:SetWidth(BAR_WIDTH)
    thumb:SetPoint("TOP", track, "TOP", 0, 0)
    thumb:SetHeight(40)
    if glass then
        local bar = thumb:CreateTexture(nil, "ARTWORK")
        bar:SetPoint("TOP", thumb, "TOP", 0, 0)
        bar:SetPoint("BOTTOM", thumb, "BOTTOM", 0, 0)
        bar:SetWidth(3)
        bar:SetColorTexture(ns.Theme.Unpack("muted", 0.55))
    else
        Fill(thumb, "accent", 0.7)
        Line(thumb, "TOP", "accentHi", 1, "ARTWORK")
    end
    thumb:EnableMouse(true)

    local scroll = { view = view, child = child, track = track, thumb = thumb, offset = 0, height = 0 }

    function scroll:ViewHeight()
        local ok, height = pcall(view.GetHeight, view)
        return ok and Number(height) or (OneSettings.HEIGHT - TITLE_HEIGHT - EDGE)
    end

    function scroll:Range()
        return math.max(0, self.height - self:ViewHeight())
    end

    function scroll:Place()
        local range = self:Range()
        self.track:SetShown(range > 0)
        if range <= 0 then return end
        local ok, length = pcall(track.GetHeight, track)
        length = ok and Number(length) or self:ViewHeight()
        local size = math.max(24, length * self:ViewHeight() / math.max(1, self.height))
        thumb:SetHeight(size)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -((length - size) * self.offset / range))
    end

    function scroll:To(offset)
        self.offset = math.max(0, math.min(self:Range(), Number(offset) or 0))
        pcall(view.SetVerticalScroll, view, self.offset)
        self:Place()
    end

    function scroll:SetHeight(height)
        self.height = height
        child:SetHeight(math.max(1, height))
        self:To(0)
    end

    view:SetScript("OnMouseWheel", function(_, delta) scroll:To(scroll.offset - delta * WHEEL_STEP) end)

    -- Dragging the thumb follows the cursor, only while held.
    thumb:SetScript("OnMouseDown", function()
        local _, startY = GetCursorPosition()
        local startOffset = scroll.offset
        local scale = (parent.GetEffectiveScale and parent:GetEffectiveScale()) or 1
        thumb:SetScript("OnUpdate", function()
            local _, y = GetCursorPosition()
            local ok, length = pcall(track.GetHeight, track)
            length = ok and Number(length) or 1
            local room = math.max(1, length - thumb:GetHeight())
            scroll:To(startOffset + (startY - y) / scale * scroll:Range() / room)
        end)
    end)
    thumb:SetScript("OnMouseUp", function() thumb:SetScript("OnUpdate", nil) end)
    return scroll
end

--- Build the window, once, in the copy that draws it.
function Window:Build()
    if self.frame then return self.frame end
    local Theme, Widgets = ns.Theme, ns.Widgets

    local frame = CreateFrame("Frame", "BlackthornesOneSettingsFrame", UIParent)
    frame:SetWidth(OneSettings.WIDTH)
    frame:SetHeight(OneSettings.HEIGHT)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    Theme.Fill(frame, "panel")

    if ns.Titanforged then
        -- The house frame: the gold rim and the red close gem, the name in
        -- plain gold words inside the top left corner (no title plate).
        self.trim = ns.Titanforged:Dress(frame, { title = L["Settings"], close = function() Window:Hide() end })
    elseif Theme.Border then
        Theme.Border(frame, "borderLit")
    end
    -- In the glass look a small B, the emblem's own, sits before the name.
    local plate = self.trim and rawget(self.trim, "plate")
    local Glass = ns.GlassLook
    if Glassy() and plate and Glass and Glass.NAME_X then
        local mark = self.trim:CreateTexture(nil, "ARTWORK")
        mark:SetTexture(([[Interface\AddOns\%s\Media\OneSettings\Center]]):format(ADDON or ""))
        mark:SetTexCoord(60 / 256, 197 / 256, 60 / 256, 197 / 256)
        mark:SetSize(MARK_SIZE, MARK_SIZE)
        mark:SetPoint("CENTER", self.trim, "TOPLEFT", Glass.NAME_X + MARK_SIZE / 2, Glass.NAME_Y - 7)
        self.mark = mark
        plate:ClearAllPoints()
        plate:SetPoint("TOPLEFT", self.trim, "TOPLEFT", Glass.NAME_X + MARK_SIZE + 6, Glass.NAME_Y)
    end
    if not (self.trim and rawget(self.trim, "plate")) then
        local title = Theme.CreateLabel(frame, "normal", "accentHi")
        title:SetPoint("TOPLEFT", 16, -12)
        title:SetText(L["Settings"])
        self.title = title
    end
    -- The minimize gem left of the close gem, as on every other window.
    if ns.FoldWindow and ns.FoldWindow.Add then
        pcall(ns.FoldWindow.Add, ns.FoldWindow, frame, { key = "OneSettings" })
    end

    frame:SetScript("OnDragStart", function(f) f:StartMoving() end)
    frame:SetScript("OnDragStop", function(f) f:StopMovingOrSizing() end)
    if ns.SharedWindow and ns.SharedWindow.KeepSpot then pcall(ns.SharedWindow.KeepSpot, frame, "oneSettings") end
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "BlackthornesOneSettingsFrame") end

    -- Find a Setting, in the title row.
    local find = Widgets.CreateSearchBox(frame, L["Find a Setting"], function(text) Window:Search(text) end)
    find:SetSize(210, 20)
    find:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -70, -9)
    self.find = find

    local top = -TITLE_HEIGHT
    local addons = Well(frame)
    addons:SetPoint("TOPLEFT", EDGE, top)
    addons:SetPoint("BOTTOMLEFT", EDGE, EDGE)
    addons:SetWidth(ADDONS_WIDTH)
    self.addonsWell = addons

    local pages = Well(frame)
    pages:SetPoint("TOPLEFT", addons, "TOPRIGHT", COLUMN_GAP, 0)
    pages:SetPoint("BOTTOMLEFT", addons, "BOTTOMRIGHT", COLUMN_GAP, 0)
    pages:SetWidth(PAGES_WIDTH)
    self.pagesWell = pages

    local rows = Well(frame)
    rows:SetPoint("TOPLEFT", pages, "TOPRIGHT", COLUMN_GAP, 0)
    rows:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -EDGE, EDGE)
    self.rowsWell = rows
    self.rowsWidth = OneSettings.WIDTH - EDGE * 2 - ADDONS_WIDTH - PAGES_WIDTH - COLUMN_GAP * 2 - BAR_WIDTH - 8

    self.scroll = BuildScroll(rows)

    self.emblem = BuildEmblem(addons)
    self.emblem:SetPoint("BOTTOM", addons, "BOTTOM", 0, 14)

    self.addonItems = {}
    self.pageItems = {}
    self.contents = {}

    frame:SetScript("OnShow", function() Window:OnShown() end)
    frame:SetScript("OnHide", function() if Window.emblem then Window.emblem:Turn(false) end end)

    self.frame = frame
    frame:Hide()
    return frame
end

--- Lay the left column out: All Addons, then every addon loaded.
function Window:FillAddons()
    local list = { { key = "all", text = L["All Addons"], icon = ns.SharedWindow and ns.SharedWindow.GEAR_ICON } }
    for _, entry in ipairs(OneSettings.Entries()) do
        list[#list + 1] = { key = entry.key, text = entry.name, icon = entry.icon }
    end
    for index, def in ipairs(list) do
        local item = self.addonItems[index]
        if not item then
            item = Item(self.addonsWell, ADDONS_WIDTH - 2, function(clicked) Window:PickAddon(clicked.key) end)
            item.icon = item:CreateTexture(nil, "ARTWORK")
            item.icon:SetSize(18, 18)
            item.icon:SetPoint("LEFT", 10, 0)
            item.text:SetPoint("LEFT", 36, 0)
            self.addonItems[index] = item
        end
        item.key = def.key
        item.text:SetText(def.text)
        if def.icon then item.icon:SetTexture(def.icon) end
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", self.addonsWell, "TOPLEFT", 1, -1 - (index - 1) * ITEM_HEIGHT)
        item:Show()
    end
    for index = #list + 1, #self.addonItems do self.addonItems[index]:Hide() end
end

--- Lay the middle column out: the picked addon's pages.
function Window:FillPages()
    local list = PagesOf(self.addon)
    for index, def in ipairs(list) do
        local item = self.pageItems[index]
        if not item then
            item = Item(self.pagesWell, PAGES_WIDTH - 2, function(clicked) Window:PickPage(clicked.key) end)
            self.pageItems[index] = item
        end
        item.key = def.key
        item.text:SetText(def.text)
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", self.pagesWell, "TOPLEFT", 1, -1 - (index - 1) * ITEM_HEIGHT)
        item:Show()
    end
    for index = #list + 1, #self.pageItems do self.pageItems[index]:Hide() end
    return list
end

local function PaintItems(items, key)
    for _, item in ipairs(items) do
        item.picked = item:IsShown() and item.key == key
        item:Paint()
    end
end

--- The content frame of one page, built the first time it is asked for.
function Window:Content(addonKey, pageKey)
    local id = addonKey .. ":" .. pageKey
    local kept = self.contents[id]
    if kept then return kept end

    local content = CreateFrame("Frame", nil, self.scroll.child)
    content:SetPoint("TOPLEFT", self.scroll.child, "TOPLEFT", 0, 0)
    content:SetWidth(self.rowsWidth)
    content:Hide()

    local entry = hub.entries[addonKey]
    local where
    if addonKey == "all" then
        where = L["All Addons"]
    else
        where = entry and entry.name or addonKey
    end
    local copy = (addonKey ~= "all" and entry and entry.copy) or OneSettings
    local kit = copy.NewKit(content, self.rowsWidth, where)
    kit.pageText = pageKey

    local ok, problem = pcall(function()
        if addonKey == "all" then
            local build = OneSettings.ALL_BUILDERS[pageKey]
            if build then build(kit) end
        elseif pageKey == "open" then
            kit:Space(8)
            kit:Button(entry.restoreLabel or entry.name, nil, L["Open"], function()
                Window:Hide()
                if entry.open then entry.open() end
            end)
        elseif entry and type(entry.page) == "function" then
            entry.page(pageKey, kit)
        end
    end)
    if not ok and ns.Debug then ns.Debug("settings page:", tostring(problem)) end

    kit:Space(10)
    content:SetHeight(math.max(1, kit.y))
    kept = { content = content, kit = kit, addon = addonKey, page = pageKey }
    self.contents[id] = kept
    return kept
end

--- Show one page in the right column.
function Window:ShowPage(addonKey, pageKey)
    if self.shown then self.shown.content:Hide() end
    if self.results then self.results:Hide() end
    local page = self:Content(addonKey, pageKey)
    page.kit:Sync()
    page.content:Show()
    self.shown = page
    self.scroll.child:SetWidth(self.rowsWidth)
    self.scroll:SetHeight(page.kit.y)
    return page
end

function Window:PickAddon(addonKey)
    self.addon = addonKey
    PaintItems(self.addonItems, addonKey)
    local list = self:FillPages()
    local saved = self.lastPage and self.lastPage[addonKey]
    local pick = list[1] and list[1].key
    for _, def in ipairs(list) do
        if def.key == saved then pick = saved end
    end
    if pick then self:PickPage(pick) end
end

function Window:PickPage(pageKey)
    self.lastPage = self.lastPage or {}
    self.lastPage[self.addon] = pageKey
    self.page = pageKey
    PaintItems(self.pageItems, pageKey)
    self:ShowPage(self.addon, pageKey)
end

function Window:OnShown()
    if self.emblem then self.emblem:Turn(OneSettings.MayTurn()) end
end

function Window:Open(addonKey, pageKey)
    self:Build()
    self:FillAddons()
    if addonKey ~= "all" and not hub.entries[addonKey or ""] then addonKey = "all" end
    self.addon = addonKey or self.addon or "all"
    PaintItems(self.addonItems, self.addon)
    local list = self:FillPages()
    if pageKey then
        self.lastPage = self.lastPage or {}
        self.lastPage[self.addon] = pageKey
    end
    -- Shown before the page is drawn: a list that skips a hidden window
    -- (Butler's) was left empty on the first open (FILE_VERSION 3).
    self.frame:Show()
    if self.frame.Raise then self.frame:Raise() end
    self:PickAddon(self.addon)
    if self.find and self.find.SetText then pcall(self.find.SetText, self.find, "") end
    return list
end

function Window:Hide()
    if self.frame then self.frame:Hide() end
end

--------------------------------------------------------------------------------
-- Find a Setting
--------------------------------------------------------------------------------

--- Every page of every addon, built so its rows can be found.
function Window:AllPages()
    local list = {}
    local addons = { "all" }
    for _, entry in ipairs(OneSettings.Entries()) do addons[#addons + 1] = entry.key end
    for _, addonKey in ipairs(addons) do
        for _, def in ipairs(PagesOf(addonKey)) do
            list[#list + 1] = { addon = addonKey, page = def.key, text = def.text, content = self:Content(addonKey, def.key) }
        end
    end
    return list
end

local function Plain(text)
    text = tostring(text or ""):lower()
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

--- The rows whose name has the words typed: { addon, page, where, label }.
function Window:Find(text)
    local found = {}
    local wanted = Plain(text):gsub("^%s+", ""):gsub("%s+$", "")
    if wanted == "" then return found end
    for _, page in ipairs(self:AllPages()) do
        for _, row in ipairs(page.content.kit.rows) do
            local words = Plain(row.label) .. " " .. Plain(row.section)
            if words:find(wanted, 1, true) then
                found[#found + 1] = {
                    addon = page.addon, page = page.page, label = row.label, row = row,
                    where = (page.content.kit.where or "") .. ", " .. tostring(page.text or ""),
                }
            end
        end
    end
    return found
end

--- The results list in the right column, one row a setting; a click opens
--- its page with the row in view.
function Window:Search(text)
    if not self.frame then return end
    local found = self:Find(text)
    if Plain(text):match("^%s*$") then
        if self.results then self.results:Hide() end
        if self.shown then
            self.shown.content:Show()
            self.scroll:SetHeight(self.shown.kit.y)
        end
        return found
    end
    if self.shown then self.shown.content:Hide() end
    local results = self.results
    if not results then
        results = CreateFrame("Frame", nil, self.scroll.child)
        results:SetPoint("TOPLEFT", self.scroll.child, "TOPLEFT", 0, 0)
        results:SetWidth(self.rowsWidth)
        results.rows = {}
        self.results = results
    end
    results:Show()
    local kit = OneSettings.NewKit(results, self.rowsWidth)
    for _, old in ipairs(results.rows) do old:Hide() end
    results.rows = {}
    kit:Space(6)
    if #found == 0 then
        kit:Row(L["Nothing found."], nil)
    end
    for _, hit in ipairs(found) do
        local row = kit:Row(hit.label, nil)
        local where = ns.Theme.CreateLabel(row, "small", "muted")
        where:SetPoint("RIGHT", row, "RIGHT", -CONTROL_PAD, 0)
        where:SetText(hit.where)
        row:SetScript("OnMouseUp", function()
            if self.find and self.find.SetText then pcall(self.find.SetText, self.find, "") end
            if self.find and self.find.ClearFocus then pcall(self.find.ClearFocus, self.find) end
            self.addon = hit.addon
            PaintItems(self.addonItems, hit.addon)
            self:FillPages()
            self:PickPage(hit.page)
            self.scroll:To(hit.row.top - ROW_HEIGHT)
        end)
    end
    for _, entry in ipairs(kit.rows) do results.rows[#results.rows + 1] = entry.frame end
    results:SetHeight(math.max(1, kit.y))
    self.scroll:SetHeight(kit.y)
    return found
end

--------------------------------------------------------------------------------
-- Opening it, from any addon
--------------------------------------------------------------------------------

--- Open the window on `addonKey`'s `pageKey` (both optional), in the copy
--- that draws it.
function OneSettings:Open(addonKey, pageKey)
    local drawer = OneSettings.Drawer()
    local api = drawer and drawer.api or OneSettings
    if api ~= OneSettings and api.Open then return api:Open(addonKey, pageKey) end
    return Window:Open(addonKey, pageKey)
end

function OneSettings:Toggle(addonKey, pageKey)
    local drawer = OneSettings.Drawer()
    local api = drawer and drawer.api or OneSettings
    if api ~= OneSettings and api.Toggle then return api:Toggle(addonKey, pageKey) end
    if Window.frame and Window.frame:IsShown() then
        Window:Hide()
        return false
    end
    Window:Open(addonKey, pageKey)
    return true
end

--- Read every row on the page showing again, after a setting changed
--- somewhere else (a slash command, a window's own button).
function OneSettings:Refresh()
    local drawer = OneSettings.Drawer()
    local api = drawer and drawer.api or OneSettings
    if api ~= OneSettings and api.Refresh then return api:Refresh() end
    local shown = Window.shown
    if Window.frame and Window.frame:IsShown() and shown and shown.kit then shown.kit:Sync() end
end

--- The window, when the copy that draws it is this one and it is built.
function OneSettings:Frame()
    if not IsDrawer() then
        local drawer = OneSettings.Drawer()
        return drawer and drawer.api and drawer.api.Window and drawer.api.Window.frame or nil
    end
    return Window.frame
end

function OneSettings:IsShown()
    local frame = self:Frame()
    return frame ~= nil and frame:IsShown() == true
end

function OneSettings:Hide()
    local drawer = OneSettings.Drawer()
    local api = drawer and drawer.api or OneSettings
    if api.Window then api.Window:Hide() end
end

return OneSettings
