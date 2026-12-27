-- Blackthornes Tradeskills -- UI/Widgets.lua
-- Reusable controls, built from scratch so the addon looks like one piece of
-- software rather than a pile of Blizzard templates.
--
-- The important one is CreateScrollList: it recycles a fixed handful of row
-- frames regardless of how many rows the data has. With 600+ recipes and
-- thousands of auction items, a frame per row would stutter badly.

local _, ns = ...

-- The family of small marks (tools/make_gem_marks.py).
local MARK_ART = ([[Interface\AddOns\%s\Media\Frame\]]):format(tostring((...) or ""))
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

-- Headings and tab words in Title Case under the glass look (Core/Util.lua).
local Titled = ns.Util and ns.Util.Titled or function(text) return text end

local Widgets = {}
ns.Widgets = Widgets

local Theme = ns.Theme

--------------------------------------------------------------------------------
-- Motion
--
-- Farmer's small tweens, so the two addons move alike: a button easing into
-- its hover colour, a window fading up as it opens with its glow flaring, the
-- gold line under the tabs gliding to the one picked. The "Window effects"
-- setting picks Full, Subtle (no rise, shorter fades) or Off (every tween
-- lands at its end at once).
--
-- One OnUpdate on one small frame, shown only while something is moving, so
-- an idle window costs nothing per frame. A tween that errors is dropped
-- rather than raised: a hover colour must never break a click.
--------------------------------------------------------------------------------

local Motion = {}
ns.Motion = Motion

Motion.tweens = {}

--- "full", "subtle" or "off", from the Window effects setting.
function Motion.Level()
    local level = ns.Config and ns.Config.Get and ns.Config:Get("windowEffects")
    if level == "off" or level == "subtle" then return level end
    return "full"
end

function Motion.EaseOut(p)
    return 1 - (1 - p) ^ 3
end

--- Overshoots a touch and settles, for things that should feel like they
--- landed.
function Motion.EaseOutBack(p)
    local c = 1.4
    return 1 + (c + 1) * (p - 1) ^ 3 + c * (p - 1) ^ 2
end

--- Two colours mixed, `p` of the way from `a` to `b`. Each is a palette key
--- or an { r, g, b, a } list.
function Motion.Mix(a, b, p, alphaA, alphaB)
    local r1, g1, b1, a1
    if type(a) == "table" then r1, g1, b1, a1 = a[1], a[2], a[3], alphaA or a[4] or 1
    else r1, g1, b1, a1 = Theme.Unpack(a, alphaA) end

    local r2, g2, b2, a2
    if type(b) == "table" then r2, g2, b2, a2 = b[1], b[2], b[3], alphaB or b[4] or 1
    else r2, g2, b2, a2 = Theme.Unpack(b, alphaB) end

    return r1 + (r2 - r1) * p, g1 + (g2 - g1) * p, b1 + (b2 - b1) * p, a1 + (a2 - a1) * p
end

function Motion:Driver()
    if self.driver then return self.driver end

    local driver = CreateFrame("Frame", nil, UIParent)
    driver:SetScript("OnUpdate", function(_, elapsed) Motion:Step(elapsed) end)
    driver:Hide()

    self.driver = driver
    return driver
end

local function Finish(tween)
    pcall(tween.apply, 1)
    if tween.done then pcall(tween.done) end
end

--- Run `apply(p)` with p going 0 to 1 over `duration` seconds.
--
-- `owner` and `slot` name the tween: a new one for the same owner and slot
-- replaces the old, so hovering on and off quickly never leaves two fighting.
-- opts: delay (seconds before it starts), done (called at the end), ease
-- (a function of p; EaseOut unless given, false for linear).
function Motion:Run(owner, slot, duration, apply, opts)
    opts = opts or {}

    self:Stop(owner, slot)

    local tween = { owner = owner, slot = slot, duration = duration or 0.2,
        apply = apply, done = opts.done, age = -(opts.delay or 0) }

    local ease = opts.ease
    if ease == nil then ease = Motion.EaseOut end
    tween.ease = ease or nil

    if self.Level() == "off" or tween.duration <= 0 then
        Finish(tween)
        return
    end

    -- Drawn at its start now, so nothing flashes at its end for a frame
    -- before the first step.
    pcall(apply, 0)

    self.tweens[#self.tweens + 1] = tween
    self:Driver():Show()
end

local function Fits(tween, owner, slot)
    return tween and tween.owner == owner and (slot == nil or tween.slot == slot)
end

local function StopIn(tweens, owner, slot, finish)
    for index = #tweens, 1, -1 do
        local tween = tweens[index]
        if Fits(tween, owner, slot) then
            table.remove(tweens, index)
            if finish then Finish(tween) end
        end
    end
end

local function RunningIn(tweens, owner, slot)
    for _, tween in ipairs(tweens) do
        if Fits(tween, owner, slot) then return true end
    end
    return false
end

--- Stop a running tween where it is. `finish` lands it at its end first.
--- One tween's end can stop another that waits its turn in the same step.
function Motion:Stop(owner, slot, finish)
    if self.waiting then StopIn(self.waiting, owner, slot, finish) end
    StopIn(self.tweens, owner, slot, finish)
end

--- Whether a tween is running for this owner (and slot, when given).
function Motion:Running(owner, slot)
    return RunningIn(self.tweens, owner, slot)
        or (self.waiting ~= nil and RunningIn(self.waiting, owner, slot))
end

--- Land every running tween at its end. For the tests, and for effects
--- being turned off mid-animation.
function Motion:FinishAll()
    local tweens, waiting = self.tweens, self.waiting
    self.tweens = {}
    for _, tween in ipairs(tweens) do Finish(tween) end
    while waiting and waiting[1] do Finish(table.remove(waiting, 1)) end
    if self.driver then self.driver:Hide() end
end

function Motion:Step(elapsed)
    elapsed = tonumber(elapsed) or 0

    -- Each leaves `waiting` as its turn comes, so Stop finds the ones to come.
    local live = {}
    local waiting = self.tweens
    self.tweens, self.waiting = live, waiting

    while waiting[1] do
        local tween = table.remove(waiting, 1)
        tween.age = tween.age + elapsed

        if tween.age >= 0 then
            local p = math.min(1, tween.age / tween.duration)
            local eased = tween.ease and tween.ease(p) or p
            local ok = pcall(tween.apply, eased)

            if not ok or p >= 1 then
                if ok and tween.done then pcall(tween.done) end
            else
                live[#live + 1] = tween
            end
        else
            live[#live + 1] = tween
        end
    end

    self.waiting = nil

    -- Tweens started from inside an apply or done landed in `live` already.
    if #self.tweens == 0 and self.driver then self.driver:Hide() end
end

-- Blended values, kept here rather than as fields on the frames so they never
-- collide with a frame's own keys.
Motion.values = setmetatable({}, { __mode = "k" })

--- Where Blend last left `owner`'s `slot`: 0 until it has moved.
function Motion:Value(owner, slot)
    local values = self.values[owner]
    return values and values[slot] or 0
end

function Motion:SetValue(owner, slot, value)
    local values = self.values[owner]
    if not values then
        values = {}
        self.values[owner] = values
    end
    values[slot] = value
end

--- Ease a number kept on `owner` toward `target`, calling `apply(value)` as
--- it goes. Starts from wherever the last one left it, so a hover that is
--- undone halfway turns round smoothly instead of jumping.
function Motion:Blend(owner, slot, target, duration, apply)
    local from = self:Value(owner, slot)
    if from == target and not self:Running(owner, slot) then
        apply(target)
        return
    end

    self:Run(owner, slot, duration, function(p)
        local value = from + (target - from) * p
        self:SetValue(owner, slot, value)
        apply(value)
    end, { ease = false })
end

--- Fade a window up as it opens: from clear, and a few pixels low, with its
--- glow (Theme.Halo) flaring and settling.
--
-- Only the alpha and one point's offset move, so the window's saved spot is
-- never touched: the last step puts back exactly the point it started with.
-- `rise` 0 keeps it still, for a panel docked beside another window.
function Motion:Open(frame, rise)
    if not frame then return end

    -- Opened again before the last opening finished: land that one first,
    -- which puts its point back, or the window would start from the
    -- lowered spot and settle a few pixels further down every time.
    self:Stop(frame, "open", true)

    local rest = frame.haloTextures and frame.haloRest
    if rest then
        self:Run(frame, "halo", 0.7, function(p)
            Theme.SetHalo(frame, rest * 3.2 + (rest - rest * 3.2) * p)
        end)
    end

    local level = self.Level()
    if level == "off" then
        frame:SetAlpha(1)
        return
    end

    rise = level == "full" and (rise or 8) or 0

    local point, relativeTo, relativePoint, x, y = frame:GetPoint(1)
    local canMove = rise ~= 0 and point ~= nil and type(x) == "number" and type(y) == "number"
        and (frame.GetNumPoints == nil or frame:GetNumPoints() == 1)

    self:Run(frame, "open", level == "full" and 0.2 or 0.12, function(p)
        frame:SetAlpha(p)
        if canMove then
            frame:SetPoint(point, relativeTo, relativePoint, x, y - rise * (1 - p))
        end
    end)
end

--- A window's glow at rest again, and the window drawn in full, at once: for
--- a window hidden mid-opening, so it never comes back half faded.
function Motion:Settle(frame)
    if not frame then return end
    self:Stop(frame, "open", true)
    self:Stop(frame, "halo", true)
end

if ns.RegisterCommand then
    ns.RegisterCommand("effects", "how much the windows move: /bts effects [full|subtle|off]", function(args)
        local choice = (args or ""):lower():gsub("%s", "")
        local said = {
            full = "window effects: full. Windows fade up and glow as they open, and buttons ease.",
            subtle = "window effects: subtle. Shorter fades, and nothing rises.",
            off = "window effects off. /bts effects full turns them back on.",
        }

        if not said[choice] then
            ns.Print(("window effects are %s. /bts effects full, subtle or off changes them."):format(
                Motion.Level()))
            return
        end

        ns.Config:Set("windowEffects", choice)
        if choice == "off" then Motion:FinishAll() end
        ns.Print(said[choice])
        if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end
    end)
end

--------------------------------------------------------------------------------
-- Button
--------------------------------------------------------------------------------

function Widgets.CreateButton(parent, text, onClick, opts)
    opts = opts or {}

    local button = CreateFrame("Button", nil, parent)
    button:SetSize(opts.width or 90, opts.height or 22)

    -- Bronze Plate (2026-12-04): every button is a dark metal face, lighter
    -- at the top, in a 1 px edge with gold words. The main button
    -- (opts.primary) wears bronze in a metal edge with a bright top edge
    -- and bright gold words; the rest a plain plate in the border color.
    -- Under the mouse the edge and words brighten; no glow. A danger
    -- button (opts.danger: takes something away, like Ignore) keeps red
    -- words and edge on the dark face.
    -- The Blizzard window style dresses every button in the game's red with
    -- a gold label (UI/BlizzardLook.lua), as before.
    local Look = ns.BlizzardLook
    local blizzard = Look and Look.DressesButtons()
    local primary = opts.primary and not opts.baseColor and true or false

    button.background = Theme.Fill(button, "plateBottom")

    local borderKey = opts.danger and "loss" or primary and "metal" or "border"
    local borderAlpha = opts.danger and 0.7 or nil
    local topKey = opts.danger and "loss" or primary and "accent" or borderKey
    local hotTop = opts.danger and "loss" or primary and "accentHi" or "accent"
    local labelKey = opts.danger and "loss" or primary and "accentHi" or "accent"
    local labelHot = opts.danger and "loss" or "accentHi"
    if blizzard then
        labelKey = opts.danger and "loss" or "gilt"
        labelHot = opts.danger and "loss" or { 1, 0.953, 0.784 }
    end
    Theme.Border(button, borderKey, borderAlpha)
    button.sheen = Theme.TopSheen(button)
    if Theme.PlateSheen then Theme.PlateSheen(button.sheen, primary) end

    -- An explicit resting colour, for buttons that sit over the game world and
    -- need to stay fully opaque rather than picking up the panel palette.
    button.baseColor = opts.baseColor

    --- The face: a color of its own, or the plate.
    local function OwnFace(self)
        local base = rawget(self, "baseColor")
        return type(base) == "table" and base or nil
    end

    local function PaintFace(self, p)
        if Theme.PaintPlate then
            Theme.PaintPlate(self.background, primary and not self.disabled, p,
                rawget(self, "held") and not self.disabled)
        else
            self.background:SetColorTexture(Theme.Unpack("plateTop"))
        end
    end

    local function ApplyBaseColor(self)
        local base = OwnFace(self)
        if base then
            self.background:SetColorTexture(unpack(base))
        else
            PaintFace(self, 0)
        end
    end

    button.ApplyBaseColor = ApplyBaseColor

    button.label = Theme.CreateLabel(button, opts.fontSize or "small",
        labelKey, "CENTER")
    if Theme.PlateLabel then Theme.PlateLabel(button.label) end
    -- Held inside the button, so a label longer than the button ends in
    -- "..." instead of spilling over whatever sits beside it. The little
    -- symbol buttons (+, -, x) stay centred: their insets would leave no
    -- room for the symbol itself.
    -- Narrow buttons ("Set goal", "Queue tab") get thinner insets, or their
    -- labels would be the ones cut short.
    if (opts.width or 90) >= 40 then
        local inset = (opts.width or 90) < 70 and 2 or 4
        button.label:SetPoint("LEFT", inset, 0)
        button.label:SetPoint("RIGHT", -inset, 0)
        button.label:SetWordWrap(false)
    else
        button.label:SetPoint("CENTER")
    end
    button.label:SetText(text)
    -- A "+", "-" or "x" is drawn in our own marks, in the label's place.
    if ns.HouseKit and ns.HouseKit.Sign then ns.HouseKit.Sign(button, button.label, text) end

    function button:SetText(value)
        self.label:SetText(value)
    end

    -- The edge at rest: red while the button waits for its second click.
    local function ApplyBorder(self)
        if self.outline then return end
        if self.disabled then
            Theme.SetBorderColor(self, "border", 0.6)
        elseif self.confirming then
            Theme.SetBorderColor(self, "loss")
        else
            Theme.SetBorderColor(self, borderKey, borderAlpha)
            local edges = rawget(self, "borderTextures")
            if type(edges) == "table" and edges[1] then
                edges[1]:SetColorTexture(Theme.Unpack(topKey, borderAlpha))
            end
        end
    end

    local function ApplyLabelColor(self, p)
        if self.disabled or self.confirming then
            self.label:SetTextColor(Theme.Unpack(self.disabled and "muted" or "loss"))
        else
            self.label:SetTextColor(Motion.Mix(labelKey, labelHot, p or 0))
        end
    end

    --- How lit the button is: 0 at rest, 1 under the mouse. Everything the
    --- mouse changes is drawn from this one number, so easing it eases the
    --- lot, and a state change mid-hover redraws from where the hover is.
    local hotEdge = opts.danger and "loss" or "accent"

    local function Light(self, p)
        if self.disabled then p = 0 end

        local base = OwnFace(self)
        if base then
            local r, g, b, a = base[1], base[2], base[3], base[4] or 1
            local hr, hg, hb = Theme.Unpack("rowHover")
            r, g, b = r + (hr - r) * p, g + (hg - g) * p, b + (hb - b) * p
            -- Held down, the fill sinks a shade toward the window behind it.
            if rawget(self, "held") and not self.disabled then
                local wr, wg, wb = Theme.Unpack("window")
                r, g, b = r + (wr - r) * 0.35, g + (wg - g) * 0.35, b + (wb - b) * 0.35
            end
            self.background:SetColorTexture(r, g, b, a)
        else
            -- Held down, the face drops a step darker, so the press shows in
            -- the button as well as in its label.
            PaintFace(self, p)
        end

        -- An outlined button keeps its own edge colour; drawing over it here
        -- would undo the outline on the first mouseover.
        if not self.outline then
            local edges = rawget(self, "borderTextures")
            if self.disabled or self.confirming or p <= 0 or type(edges) ~= "table" then
                ApplyBorder(self)
            else
                local er, eg, eb, ea = Motion.Mix(borderKey, hotEdge, p, borderAlpha or 1, 1)
                for _, edge in ipairs(edges) do
                    edge:SetColorTexture(er, eg, eb, ea)
                end
                if edges[1] then edges[1]:SetColorTexture(Motion.Mix(topKey, hotTop, p, borderAlpha or 1, 1)) end
            end
        end

        ApplyLabelColor(self, p)
    end

    local HOVER_TIME = 0.12

    function button:SetEnabledState(enabled)
        self.disabled = not enabled
        ApplyLabelColor(self)
        Light(self, Motion:Value(self, "hover"))
    end

    --- Waiting for a second click to confirm ("Really clear?"): red label
    --- and a red edge until it is set back.
    function button:SetConfirming(on)
        self.confirming = on and true or false
        ApplyLabelColor(self)
        Light(self, Motion:Value(self, "hover"))
    end

    button:SetScript("OnEnter", function(self)
        Motion:Blend(self, "hover", 1, HOVER_TIME, function(value) Light(self, value) end)

        -- tooltipText is set at runtime, so a button can explain why it is
        -- currently unavailable rather than just looking dead.
        local text = self.tooltipText or opts.tooltip

        -- A button showing a countdown or "wait" says what it is waiting
        -- for first, since the label alone cannot.
        local wait = self.waitingLabel == true and type(self.waitTip) == "string"
            and L.Format("|c%sWaiting: %s.|r", ns.COLORS.warn, self.waitTip) or nil
        if wait then text = text and (wait .. "\n\n" .. text) or wait end

        -- A button can draw its own tooltip (List Next's preview); the
        -- wait line still goes first.
        if type(rawget(self, "tooltipFunc")) == "function" then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            local ok, drawn = pcall(self.tooltipFunc, self, GameTooltip, wait)
            if ok and drawn then
                GameTooltip:Show()
                return
            end
        end

        if text then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(text, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)

    button:SetScript("OnLeave", function(self)
        Motion:Blend(self, "hover", 0, HOVER_TIME * 1.5, function(value) Light(self, value) end)
        GameTooltip:Hide()
    end)

    -- The label dips a pixel while the button is held, so a click feels
    -- pressed. Every point the label has moves together, and goes back to
    -- exactly where it was.
    button:SetScript("OnMouseDown", function(self)
        if self.disabled or rawget(self, "pressedPoints") then return end

        self.held = true
        Light(self, Motion:Value(self, "hover"))

        local count = self.label.GetNumPoints and self.label:GetNumPoints()
        if type(count) ~= "number" or count < 1 then return end

        local points = {}
        for index = 1, count do
            local point, relativeTo, relativePoint, x, y = self.label:GetPoint(index)
            if not (point and type(x) == "number" and type(y) == "number") then return end
            points[index] = { point, relativeTo, relativePoint, x, y }
        end

        self.pressedPoints = points
        self.label:ClearAllPoints()
        for _, p in ipairs(points) do self.label:SetPoint(p[1], p[2], p[3], p[4], p[5] - 1) end
    end)

    local function Release(self)
        if rawget(self, "held") then
            self.held = nil
            Light(self, Motion:Value(self, "hover"))
        end

        local points = rawget(self, "pressedPoints")
        if not points then return end

        self.pressedPoints = nil
        self.label:ClearAllPoints()
        for _, p in ipairs(points) do self.label:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
    end

    button:SetScript("OnMouseUp", Release)
    if button.HookScript then button:HookScript("OnHide", Release) end

    button:SetScript("OnClick", function(self, mouseButton)
        if self.disabled then return end
        if onClick then onClick(self, mouseButton) end
    end)

    -- The face and edge at rest (the label took its color when made).
    if not OwnFace(button) then PaintFace(button, 0) end
    ApplyBorder(button)
    if blizzard then Look.Button(button) end

    return button
end

--------------------------------------------------------------------------------
-- Item tooltip
--------------------------------------------------------------------------------

--- Start a tooltip for an item row with the game's own tooltip for the item,
--- the one the bags show, so hovering a name inside the addon shows the item
--- itself (2026-09-26). The addon's value lines join it the same way
--- they join any item tooltip. Falls back to the plain name when the game
--- cannot draw the item.
--
-- The caller adds its own lines after this and calls GameTooltip:Show().
function Widgets.ShowItemTooltip(owner, anchor, itemID, fallback, link)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")

    local shown = false
    -- A link shows that very copy, random suffix and all.
    if link and GameTooltip.SetHyperlink then
        shown = pcall(GameTooltip.SetHyperlink, GameTooltip, link)
    end
    if not shown and itemID and GameTooltip.SetItemByID then
        shown = pcall(GameTooltip.SetItemByID, GameTooltip, itemID)
    end

    local ok, count = pcall(GameTooltip.NumLines, GameTooltip)
    if not shown or not ok or (tonumber(count) or 0) == 0 then
        GameTooltip:SetText(fallback or L["item"], 1, 1, 1)
        return false
    end

    -- Drawn by ID, a random suffix copy shows the plain item's name. The
    -- row's own name ("Captain's Breastplate of Magic") goes on top then
    -- (a player's report, 2026-11-23).
    Widgets.TakeFullName(fallback)
    return true
end

--- Put a row's full name on the tooltip's top line, when it is the name
--- shown there with words added after it (a random suffix). A link counts
--- by the name inside it. Anything else leaves the line alone.
function Widgets.TakeFullName(full)
    if type(full) ~= "string" then return false end
    local ok, done = pcall(function()
        full = full:match("|h%[(.-)%]|h") or full
        local line = _G.GameTooltipTextLeft1
        local shown = line and line.GetText and line:GetText()
        if type(shown) ~= "string" or shown == "" or #full <= #shown + 1 then return false end
        if full:sub(1, #shown + 1) ~= shown .. " " then return false end
        -- A count ("Linen Cloth (20)") or a colour code is not a suffix.
        if full:find("[%d%(%[|]", #shown + 1) then return false end
        line:SetText(full)
        return true
    end)
    return ok and done == true
end

--- A row whose whole tooltip is the item's own.
function Widgets.ShowItemOnly(owner, itemID, fallback)
    if not itemID then return end
    Widgets.ShowItemTooltip(owner, "ANCHOR_RIGHT", itemID, fallback)
    GameTooltip:Show()
end

--- Let a material line show its item's own tooltip on hover. The line keeps
--- `itemID` and `itemName`, set each time it is filled; a line with no item
--- (the "and N more" line) shows nothing.
function Widgets.HoverItemLine(line)
    if not line or not line.EnableMouse then return line end
    line:EnableMouse(true)
    line:SetScript("OnEnter", function(self)
        local itemID = rawget(self, "itemID")
        if itemID then Widgets.ShowItemOnly(self, itemID, rawget(self, "itemName")) end
    end)
    line:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return line
end

--------------------------------------------------------------------------------
-- Checkbox
--------------------------------------------------------------------------------

function Widgets.CreateCheckbox(parent, text, onToggle, initial)
    local checkbox = CreateFrame("Button", nil, parent)
    checkbox:SetHeight(18)

    local box = CreateFrame("Frame", nil, checkbox)
    box:SetSize(14, 14)
    box:SetPoint("LEFT")
    -- A small dark well in a gold edge, glowing when ticked (Titanforged).
    Theme.Fill(box, "well")
    Theme.Border(box, "metal")
    if Theme.Halo then Theme.Halo(box, 4, 0) end

    local tick = box:CreateTexture(nil, "OVERLAY")
    tick:SetPoint("CENTER")
    tick:SetSize(8, 8)
    tick:SetColorTexture(Theme.Unpack("accent"))
    checkbox.tick = tick

    local label = Theme.CreateLabel(checkbox, "small", "text")
    label:SetPoint("LEFT", box, "RIGHT", 6, 0)
    label:SetText(text)
    checkbox.label, checkbox.box = label, box

    checkbox:SetWidth(label:GetStringWidth() + 24)
    checkbox.checked = initial and true or false

    local function PaintBox(hovered)
        tick:SetShown(checkbox.checked)
        tick:SetColorTexture(Theme.Unpack(checkbox.checked and "accentHi" or "accent"))
        Theme.SetBorderColor(box, checkbox.checked and "accentHi"
            or hovered and "accent" or "metal")
        if rawget(box, "haloTextures") then
            Theme.SetHalo(box, checkbox.checked and 0.3 or hovered and 0.15 or 0)
        end
    end

    PaintBox(false)

    function checkbox:SetChecked(value)
        self.checked = value and true or false
        PaintBox(false)
    end

    function checkbox:GetChecked()
        return self.checked
    end

    --- New words beside the box, the box widened to fit them.
    function checkbox:SetLabel(words)
        label:SetText(words)
        self:SetWidth(label:GetStringWidth() + 24)
    end

    checkbox:SetScript("OnClick", function(self)
        self:SetChecked(not self.checked)

        -- Ticked by hand, the tick pops in: a little past full size, then
        -- settles. Set from code (a page refreshing) it is simply there.
        if self.checked then
            Motion:Run(tick, "pop", 0.22, function(p)
                local size = math.max(1, 8 * p)
                tick:SetSize(size, size)
            end, { ease = Motion.EaseOutBack })
        end

        if onToggle then onToggle(self.checked) end
    end)

    checkbox:SetScript("OnEnter", function()
        Motion:Blend(checkbox, "hover", 1, 0.12, function(p)
            label:SetTextColor(Motion.Mix("text", "accent", p))
        end)
        PaintBox(true)
    end)
    checkbox:SetScript("OnLeave", function()
        Motion:Blend(checkbox, "hover", 0, 0.18, function(p)
            label:SetTextColor(Motion.Mix("text", "accent", p))
        end)
        PaintBox(false)
    end)

    if ns.BlizzardLook then ns.BlizzardLook.Checkbox(checkbox, box, tick) end

    return checkbox
end

--------------------------------------------------------------------------------
-- Switch, pick bar and toggle chips (Settings, the owner said yes 2026-11-29)
--------------------------------------------------------------------------------

-- The same in all five addons' Widgets.lua; a fix to one belongs in all.
-- The art is the goal arrow's pill and the game's round mask, both already
-- shipped, so no file is added.
local SWITCH_ART = ([[Interface\AddOns\%s\Media\Arrow\]]):format(tostring((...) or ""))
local SWITCH_ROUND = [[Interface\CharacterFrame\TempPortraitAlphaMask]]
local SWITCH_WIDTH, SWITCH_HEIGHT, KNOB = 36, 18, 12

Widgets.SWITCH_WIDTH = SWITCH_WIDTH

--- A pill drawn in three slices, so it stretches to any width and keeps
--- round ends `height` tall.
local function PillSlices(frame, file, layer, sublevel, height)
    local parts = {}
    for index, coords in ipairs({ { 0, 0.25 }, { 0.25, 0.75 }, { 0.75, 1 } }) do
        local texture = frame:CreateTexture(nil, layer, nil, sublevel)
        texture:SetTexture(file)
        pcall(texture.SetTexCoord, texture, coords[1], coords[2], 0, 1)
        parts[index] = texture
    end
    local left, middle, right = parts[1], parts[2], parts[3]
    local cap = math.floor(height / 2)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(cap)
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    right:SetWidth(cap)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    return parts
end

--- How wide a control's own label draws `text`. The label is at the Text
--- Size picked now; a shared measuring label made before the save was read
--- kept Normal's size, so at Larger text a switch came out too narrow and
--- its knob sat on its words.
local function LabelWidth(label, text)
    local width = Theme.TextWidth and Theme.TextWidth(label)
    if type(width) == "number" then return width end
    local ok, measured = pcall(Theme.MeasureText, "small", text)
    return ok and tonumber(measured) or 0
end

local function TintSlices(parts, r, g, b, a)
    for _, texture in ipairs(parts) do texture:SetVertexColor(r, g, b, a or 1) end
end

--- A settings row (SettingsPages' Page:Row, Tradeskills' CreateRow) flips
--- the first switch on it when clicked anywhere, so the switch is easy to
--- hit. Only rows that ask for it (`flipsSwitch`) take one.
local function JoinRow(parent, control)
    if type(parent) == "table" and rawget(parent, "flipsSwitch") and not rawget(parent, "rowSwitch") then
        parent.rowSwitch = control
    end
end

--- An on and off switch: a small pill with a round knob, gold and to the
--- right when on. It takes CreateCheckbox's calls (SetChecked, GetChecked,
--- SetDisabled, .checked, onToggle(checked)), so a row swaps one for the
--- other and nothing else changes. `text` is optional: the setting's own
--- name says what it does, so Settings passes none.
function Widgets.CreateSwitch(parent, text, onToggle, initial)
    local switch = CreateFrame("Button", nil, parent)
    switch:SetHeight(SWITCH_HEIGHT)

    local track = CreateFrame("Frame", nil, switch)
    track:SetSize(SWITCH_WIDTH, SWITCH_HEIGHT)
    track:SetPoint("LEFT")
    local fill = PillSlices(track, SWITCH_ART .. "Pill", "BACKGROUND", 0, SWITCH_HEIGHT)
    local edge = PillSlices(track, SWITCH_ART .. "PillEdge", "BORDER", 0, SWITCH_HEIGHT)

    local knob = track:CreateTexture(nil, "ARTWORK")
    knob:SetTexture(SWITCH_ROUND)
    knob:SetSize(KNOB, KNOB)

    local label
    -- "" still makes the label, for a list that names its rows later.
    if text ~= nil then
        label = Theme.CreateLabel(switch, "small", "text")
        label:SetPoint("LEFT", track, "RIGHT", 6, 0)
        label:SetText(text)
        switch:SetWidth(SWITCH_WIDTH + 6 + math.ceil(LabelWidth(label, text)) + 2)
    else
        switch:SetWidth(SWITCH_WIDTH)
    end

    -- In the glass look the name comes first, then the switch, the way
    -- Blackthornes UI's switches read. The switch's width stays the same.
    if label and Theme.Glass and Theme.Glass() == true then
        label:ClearAllPoints()
        label:SetPoint("LEFT", switch, "LEFT", 0, 0)
        track:ClearAllPoints()
        track:SetPoint("RIGHT", switch, "RIGHT", 0, 0)
    end

    switch.label = label
    switch.box = track
    switch.knob = knob
    switch.isSwitch = true
    switch.checked = initial and true or false
    switch.disabled = false

    local travel = SWITCH_WIDTH - KNOB - 6
    local function PlaceKnob(p)
        knob:ClearAllPoints()
        knob:SetPoint("LEFT", track, "LEFT", 3 + travel * p, 0)
    end

    --- Off: a dark well with a metal edge and a grey knob. On: gold with a
    --- bright edge and a pale gold knob. The mouse lifts the edge to gold.
    local function Paint()
        local hover = switch.disabled and 0 or Motion:Value(switch, "hover")
        local fade = switch.disabled and 0.45 or 1
        if switch.checked then
            TintSlices(fill, Theme.Unpack("accent", fade))
            TintSlices(edge, Theme.Unpack("accentHi", fade))
            knob:SetVertexColor(Theme.Unpack("accentHi", fade))
        else
            TintSlices(fill, Theme.Unpack("well", fade))
            local r, g, b = Motion.Mix("metal", "accent", hover)
            TintSlices(edge, r, g, b, fade)
            knob:SetVertexColor(Theme.Unpack("muted", fade))
        end
        if label then
            label:SetTextColor(Motion.Mix(switch.disabled and "dim" or "text", "accent", hover))
        end
    end

    function switch:SetChecked(value)
        self.checked = value and true or false
        Motion:Stop(self, "knob")
        PlaceKnob(self.checked and 1 or 0)
        Paint()
    end

    function switch:GetChecked()
        return self.checked
    end

    --- Shows its state but ignores clicks, for a setting this client
    --- cannot honour.
    function switch:SetDisabled(disabled)
        self.disabled = disabled and true or false
        Paint()
    end

    switch:SetScript("OnClick", function(self)
        if self.disabled then return end
        self.checked = not self.checked
        Paint()
        -- The knob slides across rather than jumping.
        local from, to = self.checked and 0 or 1, self.checked and 1 or 0
        Motion:Run(self, "knob", 0.16, function(p) PlaceKnob(from + (to - from) * p) end)
        if onToggle then onToggle(self.checked) end
    end)

    switch:SetScript("OnEnter", function(self)
        Motion:Blend(self, "hover", 1, 0.12, Paint)
    end)
    switch:SetScript("OnLeave", function(self)
        Motion:Blend(self, "hover", 0, 0.18, Paint)
    end)

    PlaceKnob(switch.checked and 1 or 0)
    Paint()
    JoinRow(parent, switch)
    return switch
end

--- A chip that turns on and off, for a row that picks several things
--- (Open Butler At: Vendors, Mailboxes, The Bank). Gold when on. It takes
--- CreateCheckbox's calls too; set the chips side by side with
--- Widgets.PlaceChips. With `color` ({ r, g, b }, an item quality's) the
--- chip is dark glass with its words in that color, a gold rim when on and
--- faded when off: colored words were hard to read on gold (2026-11-30).
function Widgets.CreateToggleChip(parent, text, onToggle, initial, color)
    local chip = CreateFrame("Button", nil, parent)
    chip:SetHeight(SWITCH_HEIGHT)

    local fill = PillSlices(chip, SWITCH_ART .. "Pill", "BACKGROUND", 0, SWITCH_HEIGHT)
    local edge = PillSlices(chip, SWITCH_ART .. "PillEdge", "BORDER", 0, SWITCH_HEIGHT)

    local label = Theme.CreateLabel(chip, "small", "text", "CENTER")
    label:SetPoint("CENTER", 0, 0)
    label:SetText(text or "")
    chip:SetWidth(math.ceil(LabelWidth(label, text or "")) + 22)

    chip.label = label
    chip.isSwitch = true
    chip.checked = initial and true or false
    chip.disabled = false

    local function Paint()
        local hover = chip.disabled and 0 or Motion:Value(chip, "hover")
        local fade = chip.disabled and 0.45 or 1
        if color then
            local on = chip.checked and 1 or 0.5
            TintSlices(fill, Theme.Unpack("well", fade))
            if chip.checked then
                TintSlices(edge, Theme.Unpack("accentHi", fade))
            else
                local r, g, b = Motion.Mix("borderLit", "accent", hover)
                TintSlices(edge, r, g, b, fade)
            end
            label:SetTextColor(color[1], color[2], color[3], fade * math.max(on, hover))
        elseif chip.checked then
            TintSlices(fill, Theme.Unpack("accent", fade))
            TintSlices(edge, Theme.Unpack("accentHi", fade))
            label:SetTextColor(Theme.Unpack("ink", fade))
        else
            TintSlices(fill, Theme.Unpack("well", fade))
            local r, g, b = Motion.Mix("borderLit", "accent", hover)
            TintSlices(edge, r, g, b, fade)
            label:SetTextColor(Motion.Mix(chip.disabled and "dim" or "muted", "accent", hover))
        end
    end

    function chip:SetChecked(value)
        self.checked = value and true or false
        Paint()
    end
    function chip:GetChecked() return self.checked end
    function chip:SetDisabled(disabled)
        self.disabled = disabled and true or false
        Paint()
    end

    chip:SetScript("OnClick", function(self)
        if self.disabled then return end
        self:SetChecked(not self.checked)
        if onToggle then onToggle(self.checked) end
    end)
    chip:SetScript("OnEnter", function(self) Motion:Blend(self, "hover", 1, 0.12, Paint) end)
    chip:SetScript("OnLeave", function(self) Motion:Blend(self, "hover", 0, 0.18, Paint) end)

    Paint()
    return chip
end

--- Set chips in a line from `x`, `y` on `parent`, `gap` apart. Given
--- `room`, a chip that would reach past `x + room` starts a new line under
--- the others (the Vendor Price For chips ran into the next column,
--- 2026-11-30). Returns the right edge of the widest line and how many
--- lines the chips took.
function Widgets.PlaceChips(parent, chips, x, y, gap, room)
    gap = gap or 6
    local start, top = x or 0, y or 0
    local left, widest, lines = start, start, 1
    for _, chip in ipairs(chips) do
        local width = chip:GetWidth()
        if room and left > start and left + width > start + room then
            left, lines = start, lines + 1
            top = top - chip:GetHeight() - 4
        end
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", parent, "TOPLEFT", left, top)
        widest = math.max(widest, left + width)
        left = left + width + gap
    end
    return widest, lines
end

-- How wide a pick bar may grow before it stays a drop-down.
Widgets.PICK_BAR_MAX = 150
local PICK_PAD = 8

local function PickWidth(text)
    local ok, width = pcall(Theme.MeasureText, "small", text or "")
    return math.ceil(ok and tonumber(width) or 0) + PICK_PAD * 2
end

--- Whether `words` fit a pick bar: two to four of them, no wider together
--- than `room`.
function Widgets.FitsPickBar(words, room)
    if #words < 2 or #words > 4 then return false end
    local total = 0
    for _, text in ipairs(words) do total = total + PickWidth(text) end
    return total <= (room or Widgets.PICK_BAR_MAX)
end

--- The bar itself: choices side by side, the picked one in gold. `onPick`
--- runs on a click on a choice not already picked. bar:SetChoices(list of
--- { text, value }) lays them out; bar:ShowPick(value) lights one (none
--- when no choice has that value).
local function NewPickBar(parent, onPick)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(20)
    bar.isPickBar = true
    local RealSetWidth = bar.SetWidth
    bar.options = {}
    bar.segments = {}
    bar.background = Theme.Fill(bar, "well")
    Theme.Border(bar, "metal")

    -- What a drop-down showed, for code that reads the pick's words.
    local words = bar:CreateFontString(nil, "OVERLAY")
    if words.SetFontObject and GameFontNormalSmall then pcall(words.SetFontObject, words, GameFontNormalSmall) end
    words:Hide()
    bar.text = words
    bar.label = words

    local function Paint()
        local greyed = rawget(bar, "greyed")
        for _, segment in ipairs(bar.segments) do
            if segment:IsShown() then
                local picked = segment.value == bar.picked
                local hover = greyed and 0 or Motion:Value(segment, "hover")
                segment.fill:SetShown(picked or hover > 0)
                local Glass = ns.GlassLook
                if picked and Glass and Glass.On() then
                    -- The glass look (UI/GlassLook.lua): a gold tint.
                    Glass.PaintPicked(segment.fill, segment.label, greyed)
                elseif picked then
                    segment.fill:SetColorTexture(Theme.Unpack("accent", greyed and 0.45 or 1))
                    segment.label:SetTextColor(Theme.Unpack("ink"))
                else
                    segment.fill:SetColorTexture(Theme.Unpack("accent", 0.15 * hover))
                    segment.label:SetTextColor(Motion.Mix(greyed and "dim" or "muted", "accentHi", hover))
                end
            end
        end
    end
    bar.Paint = Paint

    local function Segment(index)
        local segment = bar.segments[index]
        if segment then return segment end
        segment = CreateFrame("Button", nil, bar)
        segment.fill = segment:CreateTexture(nil, "BACKGROUND", nil, 1)
        segment.fill:SetAllPoints(segment)
        segment.line = segment:CreateTexture(nil, "BORDER")
        segment.line:SetPoint("TOPLEFT")
        segment.line:SetPoint("BOTTOMLEFT")
        segment.line:SetWidth(1)
        segment.line:SetColorTexture(Theme.Unpack("border"))
        segment.label = Theme.CreateLabel(segment, "small", "muted", "CENTER")
        segment.label:SetPoint("CENTER", 0, 0)
        segment:SetScript("OnClick", function(self)
            if rawget(bar, "greyed") or self.value == bar.picked then return end
            onPick(self.value, self.option)
        end)
        segment:SetScript("OnEnter", function(self) Motion:Blend(self, "hover", 1, 0.12, Paint) end)
        segment:SetScript("OnLeave", function(self) Motion:Blend(self, "hover", 0, 0.18, Paint) end)
        bar.segments[index] = segment
        return segment
    end

    function bar:SetChoices(list)
        self.options = list
        local left = 1
        for index, option in ipairs(list) do
            local segment = Segment(index)
            segment.value, segment.option = option.value, option
            segment.label:SetText(option.text)
            local width = PickWidth(option.text)
            segment:ClearAllPoints()
            segment:SetPoint("TOPLEFT", self, "TOPLEFT", left, -1)
            segment:SetSize(width, 18)
            segment.line:SetShown(index > 1)
            segment:Show()
            left = left + width
        end
        for index = #list + 1, #self.segments do self.segments[index]:Hide() end
        self.naturalWidth = left + 1
        RealSetWidth(self, self.naturalWidth)
        Paint()
    end

    function bar:ShowPick(value)
        self.picked = value
        -- A value no choice has shows the drop-down's placeholder (Mixed).
        local text = rawget(self, "placeholder") or ""
        for _, option in ipairs(self.options) do
            if option.value == value then text = option.text end
        end
        words:SetText(text)
        Paint()
    end

    --- As wide as its words; a caller's width (FitStepper, EvenSteppers)
    --- is left alone so the choices never squeeze.
    function bar:SetWidth() end

    --- Greyed out: drawn dim in its place, and a click does nothing.
    function bar:SetEnabled(on)
        self.greyed = not on
        Paint()
    end

    function bar:IsEnabled()
        return not rawget(self, "greyed")
    end

    return bar
end

--- A pick bar for two to four short choices (Off, Shift, Always). It takes
--- CreateChoice's opts (min, max, step, value, format, onChange) and answers
--- its calls (SetValue(value, silent), GetValue(), Pick(value), SetEnabled,
--- IsEnabled, .text, .options), so a row swaps one for the other. More
--- choices, or words wider than `opts.maxWidth` (PICK_BAR_MAX), keep the
--- drop-down.
function Widgets.CreatePickBar(parent, opts)
    opts = opts or {}
    local step = opts.step or 1
    local low = opts.min or 0
    local high = opts.max or 100
    local function Words(value)
        return opts.format and opts.format(value) or tostring(value)
    end

    local list = {}
    for value = low, high, step do list[#list + 1] = Words(value) end
    if not Widgets.FitsPickBar(list, opts.maxWidth) then
        if Widgets.CreateChoice then return Widgets.CreateChoice(parent, opts) end
        local options = {}
        for value = low, high, step do options[#options + 1] = { text = Words(value), value = value } end
        local dropdown = Widgets.CreateDropdown(parent, options, function(value)
            if opts.onChange then opts.onChange(value) end
        end, { width = opts.width })
        dropdown:SetValue(opts.value or low)
        return dropdown
    end

    local function Clamp(value)
        value = low + math.floor((value - low) / step + 0.5) * step
        return math.max(low, math.min(high, value))
    end

    local bar
    bar = NewPickBar(parent, function(value) bar:Pick(value) end)

    function bar:SetValue(value, silent)
        self.value = Clamp(tonumber(value) or low)
        -- The words are read again each time, since some follow the game.
        local choices = {}
        for v = low, high, step do choices[#choices + 1] = { text = Words(v), value = v } end
        self:SetChoices(choices)
        self:ShowPick(self.value)
        if not silent and opts.onChange then opts.onChange(self.value) end
    end

    function bar:GetValue()
        return self.value
    end

    function bar:Pick(value)
        if Clamp(tonumber(value) or low) ~= self.value then self:SetValue(value) end
    end

    bar:SetValue(opts.value or low, true)
    return bar
end

--- A pick bar in a drop-down's place: the same arguments as CreateDropdown
--- (options of { text, value }, onSelect(value, option), opts) and its calls
--- (SetValue(value) without onSelect, GetValue, SetOptions, SetEnabled,
--- IsEnabled, .label, .options, .selected). A value no choice has lights
--- none, as the drop-down showed its placeholder. More than four choices,
--- words too wide, headers or a multi pick keep the drop-down.
function Widgets.CreatePickDropdown(parent, options, onSelect, opts)
    opts = opts or {}
    local list = {}
    local plain = not opts.multi
    for _, option in ipairs(options or {}) do
        if option.header then plain = false end
        list[#list + 1] = option.text
    end
    if not (plain and Widgets.FitsPickBar(list, opts.maxWidth)) then
        return Widgets.CreateDropdown(parent, options, onSelect, opts)
    end

    local bar
    bar = NewPickBar(parent, function(value, option)
        bar:SetValue(value)
        if onSelect then onSelect(value, option) end
    end)
    bar.placeholder = opts.placeholder

    function bar:SetValue(value)
        self.selected = value
        self:ShowPick(value)
    end

    function bar:GetValue()
        return rawget(self, "selected")
    end

    --- New options; the choice stays when it is still one of them.
    function bar:SetOptions(newOptions)
        self:SetChoices(newOptions or {})
        local value = self.options[1] and self.options[1].value
        for _, option in ipairs(self.options) do
            if option.value == self.selected then value = self.selected break end
        end
        self:SetValue(value)
    end

    bar:SetChoices(options)
    bar:SetValue(nil)
    return bar
end

--------------------------------------------------------------------------------
-- Search box
--------------------------------------------------------------------------------

-- One width for the search box on every tab's option bar, so it sits in the
-- same place whichever tab is open.
Widgets.SEARCH_WIDTH = 170

--- onAccept(text) runs on Enter, as the sister addons' box does; with it
--- Escape only lets go of the box. opts.plain drops the magnifier.
function Widgets.CreateSearchBox(parent, placeholder, onChange, onAccept, opts)
    opts = opts or {}
    local inset = opts.plain and 6 or 22
    local container = Theme.CreatePanel(parent, "row")
    container:SetHeight(22)

    -- Sunk into the window, and glowing gold while it has the keyboard
    -- (Titanforged).
    if Theme.Recess then Theme.Recess(container) end
    if Theme.Halo then Theme.Halo(container, 6, 0) end

    -- The magnifying glass, so the box reads as search at a glance, as
    -- Farmer's does. It turns gold while the box has the keyboard.
    local icon = container:CreateTexture(nil, "ARTWORK")
    icon:SetSize(12, 12)
    icon:SetPoint("LEFT", 6, 0)
    if ns.HouseKit and ns.HouseKit.SearchArt then
        ns.HouseKit.SearchArt(icon)
    else
        icon:SetTexture([[Interface\Common\UI-Searchbox-Icon]])
    end
    icon:SetVertexColor(Theme.Unpack("muted"))
    icon:SetShown(not opts.plain)
    container.icon = icon

    local editBox = CreateFrame("EditBox", nil, container)
    editBox:SetPoint("TOPLEFT", inset, 0)
    editBox:SetPoint("BOTTOMRIGHT", -20, 0)
    editBox:SetAutoFocus(false)
    editBox:SetFont(Theme.FONT, Theme.sizes.small, "")
    editBox:SetTextColor(Theme.Unpack("text"))
    if ns.GlassLook and ns.GlassLook.ShadeWords then ns.GlassLook.ShadeWords(editBox) end

    local hint = Theme.CreateLabel(container, "small", "dim")
    hint:SetPoint("LEFT", inset, 0)
    hint:SetText(placeholder or L["Search"])
    container.hint = hint

    --- The narrowest the box goes with its words still inside it.
    function container:LeastWidth()
        local width = Theme.TextWidth and Theme.TextWidth(hint)
        if type(width) ~= "number" then return nil end
        return inset + math.ceil(width) + 8
    end

    -- A target bigger than the letter on it, filling the gap the edit box
    -- leaves at the right, and lit gold under the mouse so it reads as a
    -- button.
    local clear = CreateFrame("Button", nil, container)
    clear:SetSize(18, 18)
    clear:SetPoint("RIGHT", -2, 0)

    local clearLabel = Theme.CreateLabel(clear, "small", "muted", "CENTER")
    clearLabel:SetPoint("CENTER")
    clearLabel:SetText("x")
    if ns.HouseKit and ns.HouseKit.Sign then ns.HouseKit.Sign(clear, clearLabel, "x") end
    clear:Hide()

    local function LightClear(p) clearLabel:SetTextColor(Motion.Mix("muted", "accent", p)) end
    clear:SetScript("OnEnter", function(self) Motion:Blend(self, "hover", 1, 0.1, LightClear) end)
    clear:SetScript("OnLeave", function(self) Motion:Blend(self, "hover", 0, 0.15, LightClear) end)

    -- It hides under the mouse when clicked; it comes back unlit.
    clear:SetScript("OnHide", function(self)
        Motion:Stop(self, "hover")
        Motion:SetValue(self, "hover", 0)
        LightClear(0)
    end)

    local function Update()
        local text = editBox:GetText()
        hint:SetShown(text == "")
        clear:SetShown(text ~= "" and not opts.plain)
        if onChange then onChange(text) end
    end

    -- Gold edge while typing, lit on hover, so it is clear where the keys go.
    -- Both ease in and out; the keyboard's gold wins over the mouse's light.
    local function Paint()
        local hover = Motion:Value(container, "hover")
        local focus = Motion:Value(container, "focus")

        local r1, g1, b1 = Motion.Mix("border", "borderLit", hover)
        local r2, g2, b2 = Theme.Unpack("accent")
        local r, g, b = r1 + (r2 - r1) * focus, g1 + (g2 - g1) * focus, b1 + (b2 - b1) * focus
        for _, edge in ipairs(container.borderTextures or {}) do edge:SetColorTexture(r, g, b, 1) end
        if rawget(container, "haloTextures") then Theme.SetHalo(container, 0.3 * focus) end

        icon:SetVertexColor(Motion.Mix("muted", "accent", math.max(focus, hover * 0.4)))
    end

    local function PaintEdge()
        Motion:Blend(container, "focus", editBox:HasFocus() and 1 or 0, 0.15, Paint)
        Motion:Blend(container, "hover", container:IsMouseOver() and 1 or 0, 0.12, Paint)
    end

    editBox:SetScript("OnEditFocusGained", PaintEdge)
    editBox:SetScript("OnEditFocusLost", PaintEdge)
    container:SetScript("OnEnter", PaintEdge)
    container:SetScript("OnLeave", PaintEdge)
    editBox:SetScript("OnEnter", PaintEdge)
    editBox:SetScript("OnLeave", PaintEdge)
    container:EnableMouse(true)

    editBox:SetScript("OnTextChanged", Update)
    editBox:SetScript("OnEscapePressed", function(self)
        if not onAccept then self:SetText("") end
        self:ClearFocus()
    end)
    editBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if onAccept then onAccept(self:GetText()) end
    end)

    clear:SetScript("OnClick", function()
        editBox:SetText("")
        editBox:ClearFocus()
    end)

    container.editBox = editBox

    function container:GetText() return editBox:GetText() end
    function container:SetText(value) editBox:SetText(value or "") end

    return container
end

--------------------------------------------------------------------------------
-- Number box
--------------------------------------------------------------------------------

--- A small numeric field that validates on focus loss.
--
-- Values are clamped rather than rejected: silently refusing input leaves the
-- player wondering what they typed wrong.
-- @param opts { width, height, background, min, max, decimals,
--   inset = room at each end at Normal text size (5),
--   onChange = function(value) }
function Widgets.CreateNumberBox(parent, opts)
    opts = opts or {}

    local container = Theme.CreatePanel(parent, opts.background or "row")
    container:SetSize(opts.width or 60, opts.height or 22)

    -- The bounds live on the container, not in opts, so a box reused across
    -- the rows of a list can take the limits of whatever it is showing.
    container.min, container.max = opts.min, opts.max

    local editBox = CreateFrame("EditBox", nil, container)
    -- Larger text takes its extra room from the ends of the box: the game
    -- cuts off the first number when the numbers and the typing cursor don't
    -- fit (24 silver read 4).
    local inset = (opts.inset or 5) - (tonumber(Theme.TextStep and Theme.TextStep()) or 0)
    editBox:SetPoint("TOPLEFT", inset, 0)
    editBox:SetPoint("BOTTOMRIGHT", -inset, 0)
    editBox:SetAutoFocus(false)
    editBox:SetJustifyH(opts.justify or "RIGHT")
    editBox:SetFont(Theme.FONT, Theme.sizes.small, "")
    editBox:SetTextColor(Theme.Unpack("text"))
    if ns.GlassLook and ns.GlassLook.ShadeWords then ns.GlassLook.ShadeWords(editBox) end

    local decimals = opts.decimals or 0

    local function Format(value)
        if decimals > 0 then
            return string.format("%." .. decimals .. "f", value)
        end
        return tostring(math.floor(value + 0.5))
    end

    function container:GetValue()
        return tonumber(editBox:GetText())
    end

    --- Change the bounds, clamping what is already in the box to fit them.
    function container:SetLimits(min, max)
        self.min, self.max = min, max
        if self.value then self:SetValue(self.value, true) end
    end

    -- With opts.allowEmpty the box may be left empty, which means "no
    -- number of its own": its value is nil and opts.placeholder shows,
    -- greyed (Keep in stock by profession, 2026-10-13).
    local placeholder
    if opts.allowEmpty then
        placeholder = container:CreateFontString(nil, "OVERLAY")
        placeholder:SetFont(Theme.FONT, Theme.sizes.small, "")
        placeholder:SetTextColor(Theme.Unpack(opts.placeholderColor or "dim"))
        if ns.GlassLook and ns.GlassLook.ShadeWords then ns.GlassLook.ShadeWords(placeholder) end
        placeholder:SetPoint("TOPLEFT", inset, 0)
        placeholder:SetPoint("BOTTOMRIGHT", -inset, 0)
        placeholder:SetJustifyH(opts.justify or "RIGHT")
        placeholder:SetText(opts.placeholder or "")
    end

    local function ShowPlaceholder()
        if not placeholder then return end
        local focused = editBox.HasFocus and editBox:HasFocus()
        placeholder:SetShown(not focused and (editBox:GetText() or "") == "")
    end

    function container:SetPlaceholder(text)
        if placeholder then placeholder:SetText(text or "") end
    end

    function container:SetValue(value, silent)
        if opts.allowEmpty and tonumber(value) == nil then
            local changed = self.value ~= nil
            self.value = nil
            editBox:SetText("")
            ShowPlaceholder()
            if changed and not silent and opts.onChange then opts.onChange(nil) end
            return
        end

        value = tonumber(value) or self.min or 0

        -- A whole-number box stores a whole number. Typing 5.5 used to show
        -- 6 but hand 5.5 to the setting behind it, and a limit of 5.5 then
        -- broke every "%d" that printed it.
        if (opts.decimals or 0) == 0 then value = math.floor(value + 0.5) end

        if self.min and value < self.min then value = self.min end
        if self.max and value > self.max then value = self.max end

        local changed = value ~= self.value
        self.value = value
        editBox:SetText(Format(value))
        ShowPlaceholder()

        -- Only a change is reported. Clicking into a box and away again is
        -- not a decision, and a per-item box that reported its unchanged
        -- default wrote that default down as an override for the item.
        if changed and not silent and opts.onChange then
            opts.onChange(value)
        end
    end

    local function Commit()
        -- ClearFocus fires OnEditFocusLost, which calls back here; without this
        -- guard the change handler runs twice per edit.
        if container.committing then return end
        container.committing = true

        -- Reverting to the last good value beats leaving unparsable text on
        -- screen that looks like it was accepted.
        if opts.allowEmpty and (editBox:GetText() or ""):match("^%s*$") then
            container:SetValue(nil)
        else
            container:SetValue(container:GetValue() or container.value or 0)
        end
        editBox:ClearFocus()
        ShowPlaceholder()

        container.committing = false
    end

    editBox:SetScript("OnEnterPressed", Commit)
    editBox:SetScript("OnEditFocusLost", Commit)
    -- Tab saves like Enter and moves to container.tabNext; Shift-Tab goes to
    -- container.tabPrev. A box with neither just saves and keeps focus out.
    editBox:SetScript("OnTabPressed", function()
        local target = IsShiftKeyDown() and container.tabPrev or container.tabNext
        Commit()
        if target then
            local edit = target.editBox or target
            if edit.SetFocus then edit:SetFocus() end
            if edit.HighlightText then edit:HighlightText() end
        end
    end)
    editBox:SetScript("OnEscapePressed", function(self)
        container:SetValue(container.value, true)
        self:ClearFocus()
        ShowPlaceholder()
    end)
    if placeholder then
        editBox:SetScript("OnEditFocusGained", function() placeholder:Hide() end)
    end

    container:SetScript("OnEnter", function(self) Theme.SetBorderColor(self, "borderLit") end)
    container:SetScript("OnLeave", function(self) Theme.SetBorderColor(self, "border") end)
    container:EnableMouse(true)

    container.editBox = editBox
    return container
end

--------------------------------------------------------------------------------
-- Dropdown
--------------------------------------------------------------------------------

-- Rows a menu shows at once. A longer list (every character, in the bank
-- view's filter) scrolls with the mouse wheel instead of running off the
-- screen.
local MENU_ROWS = 12
local MENU_ROW_HEIGHT = 20

--- An option's words without a "Sort: " or "Show: " lead-in, for a box too
--- narrow for all of them: what is left still names the choice.
local function ShortOptionText(text)
    return type(text) == "string" and text:match("^[^:]+:%s+(.+)$") or text
end

--- Frame strata from lowest to highest, so an opened menu is only ever
--- raised, never lowered.
Widgets.MENU_STRATA_RANK = {
    BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5,
    FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8,
}

--- Minimal dropdown. options is an array of { text, value }.
--
-- An option with `header = true` is a line of dim words that cannot be
-- picked, to split a long menu into groups.
--
-- With `opts.multi`, any number of options can be ticked at once (a player's
-- Sell to menu, 2026-10-07): the value is a set, { [value] = true }, a click
-- ticks or unticks one and leaves the menu open, onSelect gets the new set,
-- and the box shows `opts.summary(set)`, or the ticked options' words.
function Widgets.CreateDropdown(parent, options, onSelect, opts)
    opts = opts or {}
    local multi = opts.multi and true or false

    local dropdown = Theme.CreatePanel(parent, "row")
    dropdown:SetSize(opts.width or 140, 22)
    dropdown:EnableMouse(true)
    Theme.TopSheen(dropdown)

    local label = Theme.CreateLabel(dropdown, "small", "text")
    label:SetPoint("LEFT", 6, 0)
    label:SetPoint("RIGHT", -18, 0)
    dropdown.label = label

    -- The arrow: the family's down chevron (tools/make_gem_marks.py),
    -- drawn where the solid arrow of four bars stood (7 wide, 4 tall, its
    -- middle 9.5 in from the box's right edge). A client not restarted
    -- since that art came keeps the bars.
    local arrow = {}
    local kit = ns.HouseKit
    if kit and kit.HasArt and kit.HasArt("ChevronDown") then
        local chevron = dropdown:CreateTexture(nil, "ARTWORK")
        chevron:SetSize(12, 12)
        chevron:SetPoint("CENTER", dropdown, "RIGHT", -9.5, 0)
        chevron:SetTexture(MARK_ART .. "ChevronDown")
        chevron:SetVertexColor(Theme.Unpack("muted"))
        chevron.isChevron = true
        arrow[1] = chevron
    else
        for row = 0, 3 do
            local bar = dropdown:CreateTexture(nil, "ARTWORK")
            bar:SetSize(7 - row * 2, 1)
            bar:SetPoint("TOPLEFT", dropdown, "RIGHT", -13 + row, 2 - row)
            bar:SetColorTexture(Theme.Unpack("muted"))
            arrow[#arrow + 1] = bar
        end
    end

    local menu = Theme.CreatePanel(parent, "panel", "borderLit")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    -- A box at the foot of a window opens upward (opts.up), so its menu
    -- stays over the window rather than hanging below it.
    if opts.up then
        menu:SetPoint("BOTTOMLEFT", dropdown, "TOPLEFT", 0, 2)
        menu:SetPoint("BOTTOMRIGHT", dropdown, "TOPRIGHT", 0, 2)
    else
        menu:SetPoint("TOPLEFT", dropdown, "BOTTOMLEFT", 0, -2)
        menu:SetPoint("TOPRIGHT", dropdown, "BOTTOMRIGHT", 0, -2)
    end
    menu:Hide()

    -- The first option a long menu is showing, and a slim bar down its right
    -- edge saying how far through the list that is.
    menu.first = 1
    local thumb = menu:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(3)
    thumb:SetColorTexture(Theme.Unpack("borderLit"))
    thumb:Hide()

    dropdown.options = options or {}
    dropdown.selected = multi and {} or nil

    --- Is this option the one picked, or one of those ticked?
    local function IsOn(option)
        if option.header then return false end
        if multi then return dropdown.selected[option.value] == true end
        return option.value == dropdown.selected
    end

    local entries = {}

    local function Rebuild()
        for _, entry in ipairs(entries) do
            entry:Hide()
        end

        local count = #dropdown.options
        local shown = math.min(count, MENU_ROWS)
        local scrolls = count > shown
        menu.first = math.max(1, math.min(menu.first or 1, count - shown + 1))

        -- The room an entry's words have: the menu's width less the entry's
        -- insets, and less the bar when there is one.
        local width = dropdown:GetWidth()
        local room = type(width) == "number" and (width - 18 - (scrolls and 6 or 0)) or nil

        for index, option in ipairs(dropdown.options) do
            local entry = entries[index]

            if not entry then
                entry = CreateFrame("Button", nil, menu)
                entry:SetHeight(MENU_ROW_HEIGHT)
                -- Drawn in full and faded with SetAlpha: made with a colour
                -- alpha of 0, as it was, no hover ever showed.
                entry.highlight = Theme.Fill(entry, "rowHover", nil, "ARTWORK")
                entry.highlight:SetAlpha(0)
                entry.label = Theme.CreateLabel(entry, "small", "text")
                entry.label:SetPoint("LEFT", 8, 0)
                entry.label:SetPoint("RIGHT", -8, 0)
                -- A dim number or word on the right (`option.note`), such as
                -- how many rows the choice keeps.
                entry.note = Theme.CreateLabel(entry, "small", "muted", "RIGHT")
                entry.note:SetPoint("RIGHT", -8, 0)
                entry.note:Hide()

                -- The option picked now wears the gold edge.
                entry.mark = Theme.AccentStripe(entry, 2)
                -- Above the hover, which is near solid in glass.
                entry.mark:SetDrawLayer("ARTWORK", 1)
                entry.mark:Hide()

                local function Light(value) entry.highlight:SetAlpha(value) end
                -- An option may carry a hover of its own (`option.tooltip`).
                entry:SetScript("OnEnter", function(self)
                    Motion:Blend(self, "hover", 1, 0.08, Light)
                    if self.tip and GameTooltip then
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
                        GameTooltip:Show()
                    end
                end)
                entry:SetScript("OnLeave", function(self)
                    Motion:Blend(self, "hover", 0, 0.15, Light)
                    if self.tip and GameTooltip then GameTooltip:Hide() end
                end)

                entries[index] = entry
            end

            -- Only the window of options the menu is showing is placed; an
            -- entry made just now for one outside it starts hidden too.
            local slot = index - menu.first
            if slot >= 0 and slot < shown then
                local y = -4 - slot * MENU_ROW_HEIGHT
                entry:SetPoint("TOPLEFT", 1, y)
                entry:SetPoint("TOPRIGHT", scrolls and -7 or -1, y)
                local note = option.note ~= nil and tostring(option.note) or nil
                entry.note:SetText(note or "")
                entry.note:SetShown(note ~= nil)
                local noteRoom = note and (entry.note:GetStringWidth() or 0) + 8 or 0
                Theme.FitText(entry.label, { option.text, ShortOptionText(option.text) },
                    room and (room - noteRoom) or nil)
                -- A ticked option in a multiple choice menu is lit and an
                -- unticked one dimmed, so it reads as on and off.
                local color = IsOn(option) and "accent" or (option.header or multi) and "dim" or "text"
                entry.label:SetTextColor(Theme.Unpack(color))
                entry.mark:SetShown(IsOn(option))
                entry:EnableMouse(not option.header)
                entry.tip = option.tooltip
                entry:Show()
            else
                entry:Hide()
            end

            entry:SetScript("OnClick", function()
                if option.header then return end

                if multi then
                    local set = {}
                    for value, on in pairs(dropdown.selected) do set[value] = on end
                    set[option.value] = not set[option.value] or nil
                    dropdown:SetValue(set)
                    Rebuild()
                    if onSelect then onSelect(dropdown:GetValue(), option) end
                    return
                end

                dropdown:SetValue(option.value)
                menu:Hide()
                if onSelect then onSelect(option.value, option) end
            end)
        end

        menu:SetHeight(math.max(8, shown * MENU_ROW_HEIGHT + 8))

        thumb:SetShown(scrolls)
        if scrolls then
            local track = shown * MENU_ROW_HEIGHT
            local size = math.max(12, math.floor(track * shown / count))
            local offset = math.floor((track - size) * (menu.first - 1) / (count - shown) + 0.5)
            thumb:SetHeight(size)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPRIGHT", -2, -4 - offset)
        end
    end

    function dropdown:SetOptions(newOptions)
        self.options = newOptions or {}

        if multi then
            self:SetValue(self.selected)
            Rebuild()
            return
        end

        -- Keep the current selection if it still exists, else fall back to
        -- the first option that can be picked.
        local stillValid, first = false, nil
        for _, option in ipairs(self.options) do
            if not option.header then
                if first == nil then first = option end
                if option.value == self.selected then stillValid = true break end
            end
        end

        local value = self.selected
        if not stillValid then value = first and first.value end

        -- The box is drawn every time, not only on a fall back. A first
        -- option with no value ("All professions") matched the nil a new
        -- box starts with, so its name was never drawn and the box stayed
        -- blank until something was picked.
        self:SetValue(value)
        Rebuild()
    end

    function dropdown:SetValue(value)
        if multi then
            local set = {}
            for key, on in pairs(type(value) == "table" and value or {}) do
                if on then set[key] = true end
            end
            self.selected = set

            -- The box says what is ticked, in the tab's words when it has some.
            local text = opts.summary and opts.summary(set)
            if not text then
                local names = {}
                for _, option in ipairs(self.options) do
                    if not option.header and set[option.value] then names[#names + 1] = option.text end
                end
                text = #names > 0 and table.concat(names, ", ") or (opts.placeholder or "")
            end
            local width = self:GetWidth()
            Theme.FitText(label, { text, ShortOptionText(text) },
                type(width) == "number" and (width - 24) or nil)
            return
        end

        self.selected = value

        for _, option in ipairs(self.options) do
            if not option.header and option.value == value then
                -- The whole wording when it fits, else without its "Sort: "
                -- lead-in, rather than cut off with "...".
                local width = self:GetWidth()
                Theme.FitText(label, { option.text, ShortOptionText(option.text) },
                    type(width) == "number" and (width - 24) or nil)
                return
            end
        end

        label:SetText(opts.placeholder or "")
    end

    function dropdown:GetValue()
        if multi then
            local set = {}
            for key in pairs(self.selected) do set[key] = true end
            return set
        end
        return self.selected
    end

    --- Down from the box, or up from it when the screen has room above and
    --- the caller asked for up (opts.up) or there is no room below.
    local function Place()
        local up = false
        pcall(function()
            local scale = dropdown:GetEffectiveScale()
            local need = (menu:GetHeight() + 2) * scale
            local below = dropdown:GetBottom() * scale
            local above = UIParent:GetTop() * UIParent:GetEffectiveScale() - dropdown:GetTop() * scale
            up = above >= need and (opts.up == true or below < need)
        end)

        menu:ClearAllPoints()
        if up then
            menu:SetPoint("BOTTOMLEFT", dropdown, "TOPLEFT", 0, 2)
            menu:SetPoint("BOTTOMRIGHT", dropdown, "TOPRIGHT", 0, 2)
        else
            menu:SetPoint("TOPLEFT", dropdown, "BOTTOMLEFT", 0, -2)
            menu:SetPoint("TOPRIGHT", dropdown, "BOTTOMRIGHT", 0, -2)
        end
    end

    --- Moves the menu onto UIParent, scaled to match the box. A menu left
    --- inside a scrolling list was clipped by it and ran off the window's
    --- foot with its last options out of sight.
    local function Lift()
        pcall(function()
            if not UIParent then return end
            if menu:GetParent() ~= UIParent then menu:SetParent(UIParent) end
            local scale = dropdown:GetEffectiveScale() / UIParent:GetEffectiveScale()
            if type(scale) == "number" and scale > 0 then menu:SetScale(scale) end
            -- Over every window, Rules and Settings included: a menu at
            -- DIALOG opened behind a DIALOG window's rows. Never lowered
            -- below a strata a caller already set.
            local now = menu.GetFrameStrata and menu:GetFrameStrata()
            if (Widgets.MENU_STRATA_RANK[now] or 0) < Widgets.MENU_STRATA_RANK.FULLSCREEN_DIALOG then
                menu:SetFrameStrata("FULLSCREEN_DIALOG")
            end
        end)
    end

    dropdown:SetScript("OnMouseDown", function()
        if menu:IsShown() then
            menu:Hide()
        else
            -- A long menu opens with the choice made in view, near its middle.
            for index, option in ipairs(dropdown.options) do
                if not multi and not option.header and option.value == dropdown.selected then
                    menu.first = index - math.floor(MENU_ROWS / 2)
                    break
                end
            end

            -- The menu opens on UIParent at the box's own size, so a list
            -- that scrolls (Settings' pages) can't cut it off at its edge.
            Lift()
            Rebuild()
            Place()
            menu:Show()
            menu:Raise()
            Motion:Run(menu, "open", 0.12, function(p) menu:SetAlpha(p) end)
        end
    end)

    -- The wheel moves a long menu a row at a time.
    menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", function(_, delta)
        local count = #dropdown.options
        if count <= MENU_ROWS then return end

        local step = (tonumber(delta) or 0) > 0 and -1 or 1
        local first = math.max(1, math.min(count - MENU_ROWS + 1, menu.first + step))
        if first ~= menu.first then
            menu.first = first
            Rebuild()
        end
    end)

    -- A click anywhere else closes the menu, as the game's own menus do. The
    -- event is asked for only while the menu is open, and inside a pcall: a
    -- client that does not know it raises, and then the menu simply stays
    -- open until picked from or clicked shut, as before.
    menu:SetScript("OnShow", function(self)
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
        local ok, top = pcall(dropdown.GetTop, dropdown)
        self.openTop = ok and type(top) == "number" and top or nil
    end)

    -- On UIParent the menu no longer moves out of sight with a list that
    -- scrolls, so it closes once its box has scrolled away.
    menu:SetScript("OnUpdate", function(self)
        if not self.openTop then return end
        local ok, top = pcall(dropdown.GetTop, dropdown)
        if ok and type(top) == "number" and math.abs(top - self.openTop) > 0.5 then
            self:Hide()
        end
    end)
    menu:SetScript("OnHide", function(self)
        pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    menu:SetScript("OnEvent", function(self)
        if self:IsMouseOver() or dropdown:IsMouseOver() then return end
        self:Hide()
    end)

    -- Its tab closing takes the menu with it, or it would be found still
    -- open the next time the tab is shown.
    dropdown:SetScript("OnHide", function() menu:Hide() end)

    --- How lit the box is under the mouse: its edge and its arrow.
    local function Light(p)
        local r, g, b = Motion.Mix("border", "borderLit", p)
        for _, edge in ipairs(dropdown.borderTextures or {}) do edge:SetColorTexture(r, g, b, 1) end
        local ar, ag, ab = Motion.Mix("muted", "accent", p)
        for _, bar in ipairs(arrow) do
            if rawget(bar, "isChevron") then bar:SetVertexColor(ar, ag, ab, 1) else bar:SetColorTexture(ar, ag, ab, 1) end
        end
    end

    dropdown:SetScript("OnEnter", function(self) Motion:Blend(self, "hover", 1, 0.12, Light) end)
    dropdown:SetScript("OnLeave", function(self) Motion:Blend(self, "hover", 0, 0.18, Light) end)

    dropdown.menu = menu
    dropdown:SetOptions(options)

    return dropdown
end

--------------------------------------------------------------------------------
-- Progress bar
--------------------------------------------------------------------------------

function Widgets.CreateProgressBar(parent)
    local bar = Theme.CreatePanel(parent, "panel")
    bar:SetHeight(4)

    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", 1, 1)
    fill:SetColorTexture(Theme.Unpack("accent"))
    fill:SetWidth(1)

    -- A brighter sliver at the leading edge, so the bar reads as moving.
    local tip = bar:CreateTexture(nil, "OVERLAY")
    tip:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
    tip:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
    tip:SetWidth(2)
    tip:SetColorTexture(1, 0.92, 0.65, 0.9)

    -- And a soft gold spark round it, spilling past the bar's edges.
    local spark = bar:CreateTexture(nil, "OVERLAY", nil, 1)
    spark:SetPoint("RIGHT", fill, "RIGHT", 4, 0)
    spark:SetSize(14, 10)
    Theme.SetGradientAlpha(spark, "HORIZONTAL", "accent", 0, 0.55)
    pcall(spark.SetBlendMode, spark, "ADD")
    spark:Hide()

    bar.fill, bar.spark = fill, spark

    local shown = 0

    local function Draw(fraction)
        shown = fraction
        fill:SetWidth(math.max(1, (bar:GetWidth() - 2) * fraction))
        local moving = fraction > 0 and fraction < 1
        tip:SetShown(moving)
        spark:SetShown(moving)
    end

    --- Glide to `fraction` (0 to 1) rather than jump, so a scan's progress
    --- flows. Going back down (a new scan starting) jumps, as does `instant`.
    function bar:SetProgress(fraction, instant)
        fraction = math.max(0, math.min(1, tonumber(fraction) or 0))

        if instant or fraction <= shown or not self:IsVisible() then
            Motion:Stop(self, "fill")
            Draw(fraction)
            return
        end

        local from = shown
        Motion:Run(self, "fill", 0.25, function(p) Draw(from + (fraction - from) * p) end)
    end

    bar:SetProgress(0)
    return bar
end

--------------------------------------------------------------------------------
-- Tab strip
--------------------------------------------------------------------------------

-- Room either side of a tab's name, and the narrowest a tab gets, when the
-- tabs are sized to their names.
local TAB_PAD = 20
local TAB_MIN = 56

--- Widen a fixed-width button to its label when the label is longer (a
--- German one is): never narrower than it was made, never "...". `pad` is
--- the room the label needs round it (12).
function Widgets.GrowToFit(button, pad)
    local label = rawget(button, "label")
    if type(label) ~= "table" or not Theme.TextWidth then return end
    local text = Theme.TextWidth(label)
    local ok, width = pcall(button.GetWidth, button)
    if type(text) == "number" and ok and type(width) == "number" and text + (pad or 12) > width then
        button:SetWidth(math.ceil(text + (pad or 12)))
    end
end

--- Widths for tabs sized to their names: each name measured with room either
--- side, and what is left of `room` shared out, a little each, so a strip of
--- a few tabs does not stretch them wide. Nil when a name cannot be measured,
--- or when they do not all fit `room`.
local function NameWidths(buttons, room)
    local widths, total = {}, 0
    for index, button in ipairs(buttons) do
        local width = Theme.TextWidth(button.label)
        if not width then return nil end
        widths[index] = math.max(TAB_MIN, math.ceil(width) + TAB_PAD)
        total = total + widths[index]
    end

    if room and total > room then return nil end

    local extra = room and math.min(24, math.floor((room - total) / #buttons)) or 0
    for index in ipairs(widths) do widths[index] = widths[index] + extra end
    return widths
end

-- Hanging tabs (opts.hanging): how tall a tab is, and how far the one
-- showing reaches up over the window's rim to join it.
local HANG_HEIGHT = 26
local HANG_JOIN = 5

--- The metal edge round a hanging tab: down both sides and along the foot.
local function HangingEdges(button)
    local Gradient = ns.Titanforged and ns.Titanforged.Gradient
    local metalLo, metal = { 0.357, 0.267, 0.086 }, { 0.690, 0.545, 0.235 }
    local hi = { 0.941, 0.831, 0.541 }

    local function Edge(a, b, width, height)
        local edge = button:CreateTexture(nil, "BORDER", nil, 2)
        edge:SetPoint(a)
        edge:SetPoint(b)
        if width then edge:SetWidth(width) else edge:SetHeight(height) end
        return edge
    end

    local left = Edge("TOPLEFT", "BOTTOMLEFT", 2)
    local right = Edge("TOPRIGHT", "BOTTOMRIGHT", 2)
    local foot = Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
    button.edges = { left, right, foot }

    if Gradient then
        Gradient(left, "VERTICAL", hi, metalLo)
        Gradient(right, "VERTICAL", metal, metalLo)
        Gradient(foot, "HORIZONTAL", metal, hi)
    end
end

--- A row of tabs. Each tab is { key, text, width }; a tab given no width is
--- as wide as its name needs, and opts.width is the room all of them have.
--- opts.hanging hangs them below the strip's top edge, as the game's own
--- windows wear their tabs: anchor the strip's top to the window's bottom.
function Widgets.CreateTabStrip(parent, tabs, onSelect, opts)
    opts = opts or {}
    local hanging = opts.hanging and true or false

    local strip = CreateFrame("Frame", nil, parent)
    strip:SetHeight(28)

    strip.tabs = {}
    strip.selected = nil

    -- In the Blizzard window style a resting tab's name is the game's gold,
    -- and hanging tabs wear the character window's tab art.
    local Look = ns.BlizzardLook
    local blizzard = Look and Look.On()
    local restKey = blizzard and "gilt" or "muted"

    --- How lit a tab is under the mouse, 0 to 1: its wash, its underline
    --- and its label.
    local function Hover(button, p)
        button.hover:SetAlpha(p)
        button.underline:SetAlpha(p)
        if strip.selected ~= button.key then
            button.label:SetTextColor(Motion.Mix(restKey, "text", p))
        end
    end

    for index, tab in ipairs(tabs) do
        local button = CreateFrame("Button", nil, strip)
        button:SetHeight(hanging and HANG_HEIGHT or 28)

        button.background = Theme.Fill(button, "panel")
        button.hover = Theme.Fill(button, "rowHover", 0.45, "BORDER")
        button.hover:SetAlpha(0)

        if hanging then
            HangingEdges(button)
            -- Each tab glows faintly gold when it is the one showing.
            if Theme.Halo then Theme.Halo(button, 6, 0) end
        end

        -- The tab showing sits in a soft gold light rising from its line.
        button.lit = button:CreateTexture(nil, "BORDER", nil, 1)
        button.lit:SetAllPoints(button)
        Theme.SetGradientAlpha(button.lit, "VERTICAL", "accent", hanging and 0.28 or 0.14, 0)
        button.lit:Hide()

        -- Under the mouse, a faint line along the tab's foot echoes the gold
        -- one under the tab showing. It is inset from the tab's edges and
        -- drawn on the tab, below the layer the gold line rides on, so the
        -- gold line passes over it as it slides, and the tab showing never
        -- lights its own.
        button.underline = button:CreateTexture(nil, "ARTWORK")
        button.underline:SetPoint("BOTTOMLEFT", 10, 0)
        button.underline:SetPoint("BOTTOMRIGHT", -10, 0)
        button.underline:SetHeight(1)
        button.underline:SetColorTexture(Theme.Unpack("muted"))
        button.underline:SetAlpha(0)

        -- A step smaller on a narrow tab given its width, so its name stays
        -- inside it. Tabs sized to their names are sized below.
        local labelSize = tab.width and tab.width < 90 and "small" or "normal"
        button.label = Theme.CreateLabel(button, labelSize, restKey, "CENTER")
        button.label:SetPoint("CENTER", 0, 0)
        button.label:SetText(Titled(tab.text))

        if blizzard and hanging then Look.Tab(button) end

        button.key = tab.key
        button.fixedWidth = tab.width
        -- A tab marked right sits flush with the strip's right end (Settings
        -- is always last there, the owner 2026-10-27).
        button.right = tab.right and true or false

        button:SetScript("OnClick", function(self)
            strip:Select(self.key)
            if onSelect then onSelect(self.key) end
        end)

        button:SetScript("OnEnter", function(self)
            if strip.selected == self.key then return end
            Motion:Blend(self, "hover", 1, 0.12, function(p) Hover(self, p) end)
        end)

        button:SetScript("OnLeave", function(self)
            Motion:Blend(self, "hover", 0, 0.18, function(p) Hover(self, p) end)
        end)

        strip.tabs[index] = button
    end

    -- Tabs given no width are as wide as their names, at the full size when
    -- all of them fit opts.width and a step smaller when not. When
    -- a name cannot be measured they share the room equally.
    local sized, room = {}, opts.width
    for _, button in ipairs(strip.tabs) do
        if button.fixedWidth then
            if room then room = room - button.fixedWidth end
        else
            sized[#sized + 1] = button
        end
    end

    local widths = {}
    if #sized > 0 then
        local named = NameWidths(sized, room)
        if not named then
            for _, button in ipairs(sized) do
                button.label:SetFont(Theme.FONT, Theme.sizes.small, "")
            end
            named = NameWidths(sized, room)
        end

        for index, button in ipairs(sized) do
            widths[button] = named and named[index]
                or (room and math.min(96, math.floor(room / #sized)) or 96)
        end
    end

    -- Hanging tabs stand a little apart, so each reads as its own tab.
    local gap = hanging and 3 or 0
    local x = 0
    for _, button in ipairs(strip.tabs) do
        local width = button.fixedWidth or widths[button]
        if hanging then
            button:SetPoint("TOPLEFT", x, 0)
            width = math.max(1, width - gap)
        else
            button:SetPoint("BOTTOMLEFT", x, 0)
        end
        button:SetWidth(width)
        button.left, button.span = x, width
        x = x + width + gap
    end

    -- Tabs marked right move to the far end of the strip, keeping their
    -- order, when the strip has room for them. Again when the window it
    -- hangs from changes width (strip:SetRoom).
    local packed = math.max(x, 1)
    local function PlaceRight(width)
        local full = packed
        if hanging and type(width) == "number" and width > packed then
            local right = width
            for index = #strip.tabs, 1, -1 do
                local button = strip.tabs[index]
                if button.right then
                    right = right - button.span
                    button.left = right
                    right = right - gap
                    full = width
                end
            end
        end
        strip:SetWidth(full)
    end
    PlaceRight(opts.width)
    for _, button in ipairs(strip.tabs) do
        if button.right and hanging then
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", button.left, 0)
        end
    end

    -- One gold line for the whole strip, gliding to the tab picked, with a
    -- soft glow over it: Farmer's tabs do the same. Both ride on a layer of
    -- their own above the tabs. Drawn on the strip itself they sat under
    -- every tab's fill (a frame's children draw over it) and never showed.
    local layer = CreateFrame("Frame", nil, strip)
    layer:SetAllPoints(strip)
    local ok, level = pcall(strip.GetFrameLevel, strip)
    if ok and type(level) == "number" then layer:SetFrameLevel(level + 3) end
    strip.lineLayer = layer

    local line = layer:CreateTexture(nil, "OVERLAY")
    line:SetHeight(2)
    line:SetColorTexture(Theme.Unpack("accent"))
    line:Hide()
    strip.line = line

    local glow = layer:CreateTexture(nil, "ARTWORK")
    glow:SetHeight(7)
    glow:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", -2, 0)
    glow:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT", 2, 0)
    Theme.SetGradientAlpha(glow, "VERTICAL", "accent", 0.32, 0)
    pcall(glow.SetBlendMode, glow, "ADD")
    glow:Hide()
    strip.lineGlow = glow

    -- opts.quiet: a second row of tabs under the first. In the glass look
    -- its line is thinner and dimmer, with no glow, so the first row leads.
    if opts.quiet and Theme.Glass and Theme.Glass() == true then
        line:SetHeight(1)
        line:SetAlpha(0.55)
        glow:SetAlpha(0)
        strip.quiet = true
    end
    if blizzard and hanging then Look.TabStrip(strip) end

    --- Put the line under `button`, sliding there from wherever it is now,
    --- so a tab picked mid-slide turns the line round rather than making it
    --- jump back first.
    local function MarkTab(button)
        local fromX, fromWidth = strip.lineX or button.left, strip.lineWidth or button.span
        local still = fromX == button.left and fromWidth == button.span

        line:Show()
        glow:Show()

        -- Hung from the tab it is heading for, so it lands exactly under it;
        -- only the distance still to go is worked out.
        Motion:Run(line, "slide", still and 0 or 0.22, function(p)
            local x = fromX + (button.left - fromX) * p
            local width = fromWidth + (button.span - fromWidth) * p
            strip.lineX, strip.lineWidth = x, width

            line:ClearAllPoints()
            line:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", x - button.left, 0)
            line:SetWidth(math.max(1, width))
        end)
    end

    --- The strip's room changed (its window grew): the tabs marked right
    --- move to its new right end.
    function strip:SetRoom(width)
        PlaceRight(width)
        local picked = self.selected
        self.selected = false
        self.lineX, self.lineWidth = false, false
        if picked then self:Select(picked) end
    end

    function strip:Select(key)
        self.selected = key

        for _, button in ipairs(self.tabs) do
            local active = button.key == key
            Motion:Stop(button, "hover")
            Motion:SetValue(button, "hover", 0)
            button.hover:SetAlpha(0)
            button.underline:SetAlpha(0)
            button.lit:SetShown(active)
            button.label:SetTextColor(Theme.Unpack(active and (hanging and "accentHi" or "accent") or restKey))
            button.background:SetColorTexture(Theme.Unpack(active and "header" or (hanging and "window" or "panel")))
            if hanging then
                -- The tab showing is taller, reaching up over the window's
                -- rim so it joins the window, and glows.
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", strip, "TOPLEFT", button.left, active and HANG_JOIN or 0)
                button:SetHeight(HANG_HEIGHT + (active and HANG_JOIN or 0))
                if rawget(button, "haloTextures") then Theme.SetHalo(button, active and 0.22 or 0) end
            end
            if active then MarkTab(button) end
            if blizzard then Look.SelectTab(button, active) end
        end
    end

    return strip
end

--------------------------------------------------------------------------------
-- Virtualized scroll list
--------------------------------------------------------------------------------

--- A list that recycles row frames.
--
-- @param opts
--   rowHeight  pixel height of one row
--   createRow  function(row) -- build the row's children once
--   updateRow  function(row, data, index) -- fill a row with data
--   onClick    function(data, index, mouseButton)
--   onEnter / onLeave  function(row, data)
--   clickHint  text, or function(data) giving it: what a click does, the
--              last line, dim, of the row's hover (the house kit, 2026-10-29)
--   menu       function(data) giving { { text, run }, ... }: a right-click
--              opens the house row menu with these, the usual one first
--   isSelected function(data) -- true for the row the detail pane is showing,
--              which is then drawn lit with a gold edge
--- Light a scrollbar's thumb gold while the mouse is over the bar.
function Widgets.LightThumb(bar, thumb)
    -- The Blizzard window style draws the thumb as the game's knob, lit by
    -- tint (UI/BlizzardLook.lua).
    local Look = ns.BlizzardLook
    if Look then Look.Thumb(thumb) end

    bar:EnableMouse(true)
    bar:HookScript("OnEnter", function()
        if not (Look and Look.LightThumb(thumb, true)) then thumb:SetColorTexture(Theme.Unpack("accent")) end
    end)
    bar:HookScript("OnLeave", function()
        if not (Look and Look.LightThumb(thumb, false)) then thumb:SetColorTexture(Theme.Unpack("metal")) end
    end)
end

--- A scroll bar down a list's right edge: a dark track and a thumb that
--- lights gold under the mouse.
---
--- Drawn and dragged by hand, not with the game's Slider: on Forever a
--- vertical Slider runs the wrong way, so dragging the thumb down scrolled
--- the list up (Butler met it 2026-10-13, the Sell list 2026-11-24). Here the
--- thumb sits `value` steps down from the top and follows the cursor while it
--- is held, so down is always down. It answers the Slider's calls
--- (SetMinMaxValues, GetMinMaxValues, SetValue, GetValue), and
--- `bar.onValueChanged(value)` hears each change, from the player or code.
-- @param parent the frame it sits on
-- @param width  pixels wide
function Widgets.CreateScrollbar(parent, width)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetWidth(width)
    bar.min, bar.max, bar.value = 0, 0, 0

    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(bar)
    track:SetColorTexture(Theme.Unpack("panel"))

    local thumb = bar:CreateTexture(nil, "ARTWORK")
    thumb:SetColorTexture(Theme.Unpack("metal"))
    thumb:SetSize(width, 40)
    thumb:SetPoint("TOP", bar, "TOP", 0, 0)
    bar.thumb = thumb
    bar.thumbHeight = 40
    Widgets.LightThumb(bar, thumb)

    --- Pixels the thumb can travel: the bar less the thumb.
    function bar:Room()
        local height = tonumber(self:GetHeight()) or 0
        return math.max(0, height - (self.thumbHeight or 0))
    end

    --- How far down the bar the thumb's top is, in pixels.
    function bar:ThumbTop()
        local span = (self.max or 0) - (self.min or 0)
        if span <= 0 then return 0 end
        return self:Room() * ((self.value or 0) - self.min) / span
    end

    local function Place()
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", bar, "TOP", 0, -bar:ThumbTop())
    end

    function bar:SetThumbHeight(height)
        self.thumbHeight = tonumber(height) or 40
        thumb:SetHeight(self.thumbHeight)
        Place()
    end

    function bar:SetValue(value)
        value = math.floor((tonumber(value) or 0) + 0.5)
        value = math.max(self.min or 0, math.min(self.max or 0, value))
        local before = self.value
        self.value = value
        Place()
        if value ~= before and self.onValueChanged then self.onValueChanged(value) end
    end

    function bar:GetValue() return self.value end

    function bar:SetMinMaxValues(low, high)
        low = tonumber(low) or 0
        self.min, self.max = low, math.max(low, tonumber(high) or 0)
        self:SetValue(self.value)
        Place()
    end

    function bar:GetMinMaxValues() return self.min, self.max end

    --- The value that puts the thumb's top `pos` pixels down the bar.
    function bar:ValueAt(pos)
        local room = self:Room()
        if room <= 0 then return self.min or 0 end
        pos = math.max(0, math.min(room, pos))
        return (self.min or 0) + pos / room * ((self.max or 0) - (self.min or 0))
    end

    --- How far down the bar the cursor is, in the bar's own pixels, or nil.
    function bar:CursorDown()
        local top = self:GetTop()
        if type(top) ~= "number" or type(GetCursorPosition) ~= "function" then return nil end
        local _, y = GetCursorPosition()
        if type(y) ~= "number" then return nil end
        local scale = self:GetEffectiveScale()
        if type(scale) ~= "number" or scale <= 0 then scale = 1 end
        return top - y / scale
    end

    --- Press on the thumb: it is held where it was caught. Off it, the
    --- thumb's middle jumps under the cursor. Until the button comes up the
    --- thumb follows the cursor (OnUpdate runs only then).
    local function StartDrag(self)
        if (self.max or 0) <= (self.min or 0) then return end
        local pos = self:CursorDown()
        if not pos then return end
        local top, size = self:ThumbTop(), self.thumbHeight or 0
        if pos >= top and pos <= top + size then
            self.grabAt = pos - top
        else
            self.grabAt = size / 2
            self:SetValue(self:ValueAt(pos - self.grabAt))
        end
        self:SetScript("OnUpdate", function(held)
            local now = held:CursorDown()
            if now then held:SetValue(held:ValueAt(now - (held.grabAt or 0))) end
        end)
    end

    local function StopDrag(self)
        self.grabAt = nil
        self:SetScript("OnUpdate", nil)
    end

    bar:SetScript("OnMouseDown", function(self, button)
        if button ~= nil and button ~= "LeftButton" then return end
        StartDrag(self)
    end)
    bar:SetScript("OnMouseUp", StopDrag)
    -- Hidden mid-drag (the list shrank), the mouse-up never comes: let go.
    bar:SetScript("OnHide", StopDrag)
    bar:SetScript("OnSizeChanged", function() Place() end)

    return bar
end

--------------------------------------------------------------------------------
-- Sortable column headings
--------------------------------------------------------------------------------

-- The house's gold sort arrow (Media/Frame/SortArrow.tga, drawn by
-- tools/make_frame_art.py, the same in every addon), pointing down; flipped
-- for smallest first.
local SORT_ARROW = [[Interface\AddOns\Blackthornes_TS\Media\Frame\SortArrow]]

-- Room a heading keeps beside its words for the sort arrow: 8 wide, 2 off
-- the words.
Widgets.SORT_ARROW_ROOM = 10

-- A heading's words are given this much more than they measure. Laid out
-- to the exact pixel, the game can find them a hair too wide and draw
-- nothing at all (the Prices tab's TREND heading went blank while it
-- sorted, 2026-10-14).
Widgets.HEADING_SLACK = 2

-- The widest amount a money column is made to hold whole, every coin shown.
-- One digit of gold: at level 30 most amounts are under 10g, and every
-- pixel more goes from the item names. A larger amount is measured down to
-- "12g 35s" (Theme.SetMoneyText).
Widgets.MONEY_SAMPLE = "9g 99s 99c"

--- Widen a list's columns so every heading shows whole beside its sort arrow
--- and every money column holds a full amount, never ending in "..."
--- (a player's request, 2026-10-07). Measured, since the game's font runs
--- wider than any width picked by eye.
--
-- Each column is a table with `width` (the least it is given; kept as
-- `baseWidth`, so calling this again starts over), and optionally `label`
-- (its heading), `money = true` and `sample` (a wider amount to hold, for a
-- list with room to spare). A money column's width is measured
-- whole, from its heading and MONEY_SAMPLE, once they can be measured: its
-- own width was picked by eye, and the room it saves goes to the names. Call it before the rows and headings are
-- laid out, which then read `width` as before. A centred heading needs no
-- more room than another: SortableHeadings narrows it while it sorts.
-- @param texts  optional function(column) returning the heading's text, or
--   a list of every text it can show, for a tab whose labels live elsewhere
function Widgets.FitColumns(columns, texts)
    local measure = Theme.MeasureText
    if type(measure) ~= "function" then return end

    for _, column in ipairs(columns) do
        column.baseWidth = column.baseWidth or column.width
        local need = column.baseWidth or 0
        if column.money then
            local width = measure("small", column.sample or Widgets.MONEY_SAMPLE)
            if type(width) == "number" then need = width + 2 end
        end

        local headings = texts and texts(column) or column.label
        if type(headings) ~= "table" then headings = { headings } end
        local room = Widgets.SORT_ARROW_ROOM + Widgets.HEADING_SLACK
        for _, text in ipairs(headings) do
            local width = measure("tiny", text)
            if type(width) == "number" then need = math.max(need, width + room) end
        end

        column.width = need
    end
end

--- Make a list's column headings sort it when clicked (a player's request,
--- 2026-10-02).
--
-- The first click on a heading sorts by that column, biggest first (names A
-- to Z); a second click turns it round; a third gives the list back its own
-- order. The heading lit in the accent colour, with an arrow beside it, is the
-- one sorting the list. Nothing is saved: the tab opens in its own order.
--
-- @param labels  { [key] = fontString } the headings, as the tab made them
-- @param values  { [key] = function(row) return number or string end }; a
--   heading with no entry here is not made clickable
-- @param onChange  called after a click, to redraw the list
-- @return sorter with :Sort(rows) (a sorted copy) and :Sync() (match
--   each click area to its heading's visibility after a layout change)
function Widgets.SortableHeadings(labels, values, onChange)
    local sorter = { key = nil, ascending = false, buttons = {} }

    -- A centred heading's words sit in the middle of their column, so the
    -- arrow beside them would need room on both sides. Instead, while it
    -- sorts the list, the heading gives up the arrow's room on its left
    -- (it is laid out by its right edge), which moves its words over by
    -- half of it and leaves the arrow that room before them.
    local function Narrow(button, active)
        local label = button.label
        if not (label.GetJustifyH and label:GetJustifyH() == "CENTER") then return end

        local ok, current = pcall(label.GetWidth, label)
        if not ok or type(current) ~= "number" or current <= 0 then return end

        -- The tab may have laid the heading out again since it was narrowed.
        if button.narrowed ~= current then button.fullWidth = current end

        if active then
            -- Never narrower than its words, or they vanish.
            local words = Theme.TextWidth and Theme.TextWidth(label) or nil
            local least = type(words) == "number" and math.ceil(words) + Widgets.HEADING_SLACK or 1
            button.narrowed = math.min(button.fullWidth,
                math.max(least, button.fullWidth - Widgets.SORT_ARROW_ROOM))
            label:SetWidth(button.narrowed)
        else
            label:SetWidth(button.fullWidth)
            button.narrowed = nil
        end
    end

    local function Paint()
        for key, button in pairs(sorter.buttons) do
            local active = sorter.key == key
            if active or not button.restColor then
                button.label:SetTextColor(Theme.Unpack(active and "text" or "heading"))
            else
                button.label:SetTextColor(unpack(button.restColor))
            end

            local arrow = button.arrow
            arrow:SetShown(active)
            if active then
                if sorter.ascending then
                    arrow:SetTexCoord(0, 0.5625, 1, 0)
                else
                    arrow:SetTexCoord(0, 0.5625, 0, 1)
                end

                -- Beside the words, in the room the heading keeps for it
                -- (Widgets.FitColumns), so it never lies over the next one.
                local width = Theme.TextWidth and Theme.TextWidth(button.label) or nil
                if type(width) ~= "number" then width = 0 end
                arrow:ClearAllPoints()
                local justify = button.label.GetJustifyH and button.label:GetJustifyH() or "LEFT"
                if justify == "RIGHT" or justify == "CENTER" then
                    arrow:SetPoint("RIGHT", button.label, justify, -math.ceil(justify == "CENTER"
                        and width / 2 or width) - 2, 0)
                else
                    arrow:SetPoint("LEFT", button.label, "LEFT", math.ceil(width) + 2, 0)
                end
            end
            Narrow(button, active)
        end
    end

    for key, label in pairs(labels) do
        if values[key] then
            local button = CreateFrame("Button", nil, label:GetParent())
            button:SetPoint("TOPLEFT", label, "TOPLEFT", 0, 2)
            button:SetPoint("BOTTOMRIGHT", label, "BOTTOMRIGHT", 0, -2)
            button.label = label

            local arrow = button:CreateTexture(nil, "OVERLAY")
            arrow:SetSize(8, 7)
            pcall(arrow.SetTexture, arrow, SORT_ARROW)
            arrow:Hide()
            button.arrow = arrow

            button:SetScript("OnClick", function()
                if sorter.key ~= key then
                    sorter.key = key
                    -- Names read A to Z; numbers biggest first.
                    sorter.ascending = sorter.isText and sorter.isText[key] or false
                elseif sorter.ascending == ((sorter.isText and sorter.isText[key]) or false) then
                    sorter.ascending = not sorter.ascending
                else
                    sorter.key = nil
                end

                Paint()
                if onChange then onChange(sorter.key, sorter.ascending) end
            end)
            button:SetScript("OnEnter", function()
                if sorter.key ~= key then
                    label:SetTextColor(Theme.Unpack("text"))
                end
            end)
            button:SetScript("OnLeave", Paint)

            -- Its own colour when it is not the one sorting: some lists draw
            -- their headings dimmer than others.
            local ok, r, g, b = pcall(label.GetTextColor, label)
            button.restColor = ok and type(r) == "number" and { r, g, b } or nil

            sorter.buttons[key] = button
        end
    end

    --- Which headings hold names, so they start A to Z.
    function sorter:SetText(keys)
        self.isText = {}
        for _, key in ipairs(keys) do self.isText[key] = true end
    end

    --- Back to the list's own order, as when a tab changes what its
    --- columns hold.
    function sorter:Reset()
        self.key = nil
        Paint()
    end

    --- Buttons follow their headings. A heading gone takes its sort with
    --- it, unless `keep(key)` says the column is only out of view.
    function sorter:Sync(keep)
        for _, button in pairs(self.buttons) do
            button:SetShown(button.label:IsShown())
        end
        if self.key and self.buttons[self.key] and not self.buttons[self.key]:IsShown()
            and not (keep and keep(self.key)) then
            self.key = nil
        end
        Paint()
    end

    --- The rows in the clicked heading's order, as a new list; the rows as
    --- given when no heading is clicked. Rows with no value go last either
    --- way round, and rows that tie keep the order they came in.
    function sorter:Sort(given)
        local get = self.key and values[self.key]
        if not get or type(given) ~= "table" then return given end

        local rows, position = {}, {}
        for index, row in ipairs(given) do
            rows[index] = row
            position[row] = index
        end

        local ascending = self.ascending
        table.sort(rows, function(a, b)
            local left, right = get(a), get(b)
            if type(left) == "string" then left = left:lower() end
            if type(right) == "string" then right = right:lower() end

            if left == nil or right == nil or type(left) ~= type(right) then
                if (left == nil) ~= (right == nil) then return right == nil end
                return position[a] < position[b]
            end

            if left ~= right then
                if ascending then return left < right end
                return left > right
            end
            return position[a] < position[b]
        end)

        return rows
    end

    Paint()
    return sorter
end

--- A plain scrolling container for a laid-out panel.
--
-- Distinct from CreateScrollList, which recycles rows for a long uniform list.
-- This one scrolls a fixed set of real frames, which is what a settings page
-- needs: every control exists at once and keeps its own anchors.
--
-- Build into `scroll.content` rather than into the frame itself.
function Widgets.CreateScrollFrame(parent, opts)
    opts = opts or {}

    local scroll = CreateFrame("ScrollFrame", nil, parent)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll.content = content

    -- Parented to `parent`, not to the scroll child: anything inside the child
    -- scrolls with it, and a scrollbar that slides itself off the screen is a
    -- memorable bug to chase.
    local bar = Widgets.CreateScrollbar(parent, 8)
    bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 8, 0)
    bar:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 8, 0)
    bar:Hide()

    scroll.scrollbar = bar

    bar.onValueChanged = function(value)
        scroll:SetVerticalScroll(value)
    end

    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        bar:SetValue(bar:GetValue() - delta * (opts.step or 40))
    end)

    --- Recompute how far there is to scroll, and show the bar only if there is.
    function scroll:UpdateRange()
        local view = self:GetHeight() or 0
        local height = content:GetHeight() or 0
        local range = math.max(0, height - view)

        bar:SetMinMaxValues(0, range)

        -- Shrinking content can leave the view scrolled past the end.
        if bar:GetValue() > range then bar:SetValue(range) end

        bar:SetShown(range > 0)

        if range > 0 and view > 0 then
            -- Thumb length tracks the visible fraction, so the bar says how
            -- much more there is rather than just that there is more.
            bar:SetThumbHeight(math.max(20, view * (view / height)))
        end
    end

    --- Size the content to whatever was built into it.
    --
    -- Measured from the children rather than tracked by hand: this panel is a
    -- chain of anchors, so nothing here knows the total height, and a guessed
    -- one is either a dead region at the bottom or content you cannot reach.
    function scroll:FitContent(padding)
        local top = content:GetTop()
        if not top then return false end

        local lowest = top

        for _, child in ipairs({ content:GetChildren() }) do
            local bottom = child:IsShown() and child:GetBottom()
            if bottom and bottom < lowest then lowest = bottom end
        end

        for _, region in ipairs({ content:GetRegions() }) do
            local bottom = region.GetBottom and region:IsShown() and region:GetBottom()
            if bottom and bottom < lowest then lowest = bottom end
        end

        content:SetHeight(math.max(1, top - lowest + (padding or 16)))
        self:UpdateRange()
        return true
    end

    scroll:SetScript("OnSizeChanged", function(self, width)
        content:SetWidth(width)
        self:UpdateRange()
    end)

    return scroll
end

--- What a row's tooltip describes, kept steady across redraws: the lists
--- build their entries afresh each time, so the entry itself would count
--- as new on every redraw.
local function TipIdentity(entry)
    if type(entry) ~= "table" then return entry end
    return entry.itemID or entry.recipeID or entry.key or entry
end

--- True while a window up the line from `frame` is folded into its round
--- button (UI/FoldWindow.lua). Forever lets the mouse reach rows inside a
--- folded window, so they must not show tooltips or take clicks (a
--- player's recording, 2026-11-24).
function Widgets.InFoldedWindow(frame)
    local current = frame
    for _ = 1, 30 do
        if type(current) ~= "table" then return false end
        local fold = rawget(current, "blackthornesFold")
        if type(fold) == "table" and fold.folded == true then return true end
        local getParent = current.GetParent
        if type(getParent) ~= "function" then return false end
        local ok, parent = pcall(getParent, current)
        if not ok then return false end
        current = parent
    end
    return false
end

--- Whether the game's tooltip is showing for `frame` now.
local function OwnsTooltip(frame)
    if type(GameTooltip) ~= "table" or type(GameTooltip.IsOwned) ~= "function" then return false end
    local ok, owned = pcall(GameTooltip.IsOwned, GameTooltip, frame)
    return ok and owned == true
end

--- The item a list row stands for: its own item, else what its recipe makes.
--- A list can name it itself with opts.searchItem(data), or return false to
--- keep shift-clicks to itself.
function Widgets.RowItemID(data, searchItem)
    if type(data) ~= "table" then return nil end
    if searchItem then return searchItem(data) or nil end

    local itemID = tonumber(data.itemID) or tonumber(data.outputItemID)
    if itemID then return itemID end

    local recipeID = tonumber(data.recipeID)
    local recipes = ns.Recipes
    if recipeID and recipes and recipes.GetAny then
        local ok, recipe = pcall(recipes.GetAny, recipes, recipeID)
        if ok and type(recipe) == "table" then return tonumber(recipe.outputItemID) end
    end
end

--- An item's link from its number, or nil while the game has not loaded it.
local function ItemLink(itemID)
    if not (itemID and ns.Util and ns.Util.HasFunction("C_Item.GetItemInfo")) then return nil end
    local ok, _, link = pcall(C_Item.GetItemInfo, itemID)
    return ok and type(link) == "string" and link or nil
end

--- Put an item's link in the chat box being typed in, as a shift-click on
--- the bags does. Nothing when no chat box is open.
-- @return true when the link went in
function Widgets.LinkToChat(itemID, link)
    if type(link) ~= "string" then link = ItemLink(itemID) end
    if not link then return false end

    local util = _G.ChatFrameUtil
    local insert = (type(util) == "table" and type(util.InsertLink) == "function" and util.InsertLink)
        or _G.ChatEdit_InsertLink
    if type(insert) ~= "function" then return false end

    local ok, inserted = pcall(insert, link)
    return ok and inserted and true or false
end

--- The game's answer to IsModifiedClick(kind) (CHATLINK, DRESSUP), which
--- follows the player's own key choice; else the plain key.
local function ModifiedClick(kind, key)
    local modified = _G.IsModifiedClick
    if type(modified) == "function" then
        local ok, on = pcall(modified, kind)
        if ok then return on and true or false end
    end
    local down = _G[key]
    if type(down) ~= "function" then return false end
    local ok, on = pcall(down)
    return ok and on and true or false
end

--- True while the player has a chat box open to type in.
function Widgets.ChatBoxOpen()
    local util = _G.ChatFrameUtil
    local active = (type(util) == "table" and type(util.GetActiveWindow) == "function" and util.GetActiveWindow)
        or _G.ChatEdit_GetActiveWindow
    if type(active) ~= "function" then return false end
    local ok, box = pcall(active)
    return ok and box ~= nil and true or false
end

--- Ctrl-click tries gear on, as the game's bags do (the owner, 2026-11-21,
--- the same in all five addons). The game's own click handler does it where
--- it is there; the item's number is enough while it loads.
-- @return true when the click was taken
function Widgets.ItemTryOn(itemID, link)
    if not ModifiedClick("DRESSUP", "IsControlKeyDown") then return false end
    itemID = tonumber(itemID)
    if type(link) ~= "string" or not link:find("item:", 1, true) then
        link = ItemLink(itemID) or (itemID and ("item:" .. itemID))
    end
    if not link then return false end

    local handle = _G.HandleModifiedItemClick
    if type(handle) == "function" then
        local ok, taken = pcall(handle, link)
        if ok and taken then return true end
    end
    local dress = _G.DressUpItemLink or _G.DressUpLink
    if type(dress) ~= "function" then return false end
    local ok, taken = pcall(dress, link)
    return ok and taken and true or false
end

--- Every click on an item the addon shows: Ctrl tries gear on, Shift does
--- what Widgets.ItemShiftClick says. Anything else is left to the row.
-- @return true when the click was taken
function Widgets.ItemClick(itemID, link)
    if Widgets.ItemTryOn(itemID, link) then return true end
    return Widgets.ItemShiftClick(itemID, link)
end

--- One shift-click for every item the addon shows (the owner, 2026-10-12):
--- with a chat box open it puts the item's link in it, as the bags do
--- (2026-11-21); else with the auction house open it searches the house
--- for the item.
-- @return true when the click was taken
function Widgets.ItemShiftClick(itemID, link)
    if not ModifiedClick("CHATLINK", "IsShiftKeyDown") then return false end
    itemID = tonumber(itemID)
    if not itemID and type(link) == "string" then itemID = tonumber(link:match("item:(%d+)")) end
    if not itemID then return false end

    -- The drawer's Lists view is adding to a list: the item goes on it.
    local lists = ns.ShoppingListsView
    if lists and lists.TakeItem and lists:TakeItem(itemID, true) then return true end

    -- A chat box open: the link goes in it, as a Shift-click on the bags.
    if Widgets.ChatBoxOpen() and Widgets.LinkToChat(itemID, link) then return true end

    if ns.Scanner and ns.Scanner.isAuctionHouseOpen then
        if not (ns.UI and ns.UI.SearchAuctionHouse) then return false end
        ns.UI:SearchAuctionHouse(itemID)
        return true
    end

    return Widgets.LinkToChat(itemID, link)
end

--- An empty list's line dressed as the house empty block (the house kit,
--- 2026-10-29): the emblem faint above it, and under it a gold button when
--- there's a next step (Widgets.EmptyAction). The line keeps its place and
--- its text; the emblem and button show and hide with it.
function Widgets.DressEmpty(label)
    if not label or rawget(label, "emblem") then return label end
    local parent = label:GetParent()
    local emblem = parent:CreateTexture(nil, "ARTWORK")
    emblem:SetSize(44, 44)
    emblem:SetPoint("BOTTOM", label, "TOP", 0, 8)
    pcall(emblem.SetTexture, emblem, ([[Interface\AddOns\%s\Media\Frame\Emblem.tga]]):format(ns.ADDON_NAME or "Blackthornes_TS"))
    emblem:SetAlpha(0.22)
    emblem:SetShown(label:IsShown())
    label.emblem = emblem

    local function Follow(shown)
        emblem:SetShown(shown and true or false)
        local button = rawget(label, "emptyButton")
        if button then button:SetShown(shown and rawget(label, "emptyRun") ~= nil or false) end
    end
    local show, hide, setShown = label.Show, label.Hide, label.SetShown
    label.Show = function(self, ...) show(self, ...) Follow(true) end
    label.Hide = function(self, ...) hide(self, ...) Follow(false) end
    label.SetShown = function(self, shown, ...) setShown(self, shown, ...) Follow(shown) end
    return label
end

--- The empty block's gold button: `text` and what a click does, or nil to
--- take it away.
function Widgets.EmptyAction(label, text, onClick)
    if not label then return end
    Widgets.DressEmpty(label)
    label.emptyRun = (text and onClick) or nil
    local button = rawget(label, "emptyButton")
    if not button and text then
        button = Widgets.CreateButton(label:GetParent(), text, function()
            local run = rawget(label, "emptyRun")
            if run then run() end
        end, { primary = true, height = 22, width = 120 })
        button:SetPoint("TOP", label, "BOTTOM", 0, -10)
        label.emptyButton = button
    end
    if not button then return end
    if text then
        button:SetText(text)
        local wordsLabel = rawget(button, "label")
        local words = type(wordsLabel) == "table" and Theme.TextWidth and Theme.TextWidth(wordsLabel)
        if type(words) == "number" then button:SetWidth(math.max(120, math.ceil(words + 24))) end
    end
    button:SetShown(text ~= nil and label:IsShown())
end

--- What a click does, as the last line of a row's hover, dim (the house
--- kit, 2026-10-29: footers hold only a count and the version).
function Widgets.AddClickHint(owner, hint, data)
    if type(hint) == "function" then
        local ok, text = pcall(hint, data)
        hint = ok and text or nil
    end
    if type(hint) ~= "string" or hint == "" then return end
    if not (GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(owner)) then return end
    GameTooltip:AddLine(hint, Theme.Unpack("dim"))
    GameTooltip:Show()
end

--- A right-click on a row opens the house row menu with the row's actions,
--- the usual one first.
-- @return true when a menu opened
function Widgets.OpenRowMenu(data, menu)
    if not (ns.RowMenu and ns.RowMenu.Open) or type(menu) ~= "function" then return false end
    local ok, lines = pcall(menu, data)
    if not ok or type(lines) ~= "table" or #lines == 0 then return false end
    if GameTooltip then GameTooltip:Hide() end
    local title = type(data) == "table" and (data.name or data.itemName) or nil
    ns.RowMenu:Open(lines, { title = type(title) == "string" and title or nil })
    return true
end

--- Shift-click on a list row: link its item in an open chat box, else
--- search the auction house for it. Ctrl-click with the left button tries
--- it on (a right-click stays the list's).
-- @return true when the click was taken
function Widgets.ShiftClickSearch(data, searchItem, mouseButton)
    local shift = ModifiedClick("CHATLINK", "IsShiftKeyDown")
    local dress = mouseButton ~= "RightButton" and not shift and ModifiedClick("DRESSUP", "IsControlKeyDown")
    if not (shift or dress) then return false end

    local itemID = Widgets.RowItemID(data, searchItem)
    if not itemID then return false end

    local link = type(data.link) == "string" and data.link or nil
    if dress then return Widgets.ItemTryOn(itemID, link) end
    return Widgets.ItemShiftClick(itemID, link)
end

--- A spot over an item icon (and, with `cover`, the line it sits on) that
--- shows the item's tooltip and takes the shift-click: for the icons in
--- detail panes and reports, which are not list rows. It reads the item
--- Theme.SetItemIcon last gave the icon, and shows only with the icon.
function Widgets.ItemHotspot(icon, cover)
    if not icon then return nil end
    local spot = CreateFrame("Button", nil, icon:GetParent())
    spot:SetPoint("TOPLEFT", icon, "TOPLEFT")
    spot:SetPoint("BOTTOMRIGHT", cover or icon, "BOTTOMRIGHT")
    if spot.RegisterForClicks then spot:RegisterForClicks("LeftButtonUp") end

    spot:SetScript("OnEnter", function(self)
        local itemID, link = Theme.IconItem(icon)
        if not itemID then return end
        Widgets.ShowItemTooltip(self, "ANCHOR_RIGHT", itemID, nil, link)
        if ns.Scanner and ns.Scanner.isAuctionHouseOpen then
            GameTooltip:AddLine(L["Shift-click to search the auction house"], 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    spot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    spot:SetScript("OnClick", function()
        Widgets.ItemClick(Theme.IconItem(icon))
    end)

    Theme.SetIconSpot(icon, spot)
    return spot
end

--- The spot over a list row's item icon that opens its Price History
--- (the owner said build it, 2026-12-17): the row's full height, from its
--- left edge to `opts.right`, where the name starts. Under the mouse the
--- icon gets a 2 px bright gold edge and the row's own hover ends with
--- "Click to see its price history". A plain left click runs
--- `opts.onClick(data, itemID, link)` if given, then opens the Prices tab on
--- the item, by its link so a random suffix opens as itself. Shift, Ctrl and
--- right clicks stay the row's. `opts.item(data)` gives the row's itemID and
--- link, or nil where the row has no spot. The list's updateRow calls
--- spot:Follow(data) last, so the spot shows only with an item icon.
function Widgets.PriceHistorySpot(row, opts)
    if not (row and row.icon) then return nil end
    local icon = row.icon
    local spot = CreateFrame("Button", nil, row)
    spot:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    spot:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    spot:SetWidth(opts.right or 24)
    if spot.SetFrameLevel and row.GetFrameLevel then
        local ok, level = pcall(row.GetFrameLevel, row)
        if ok and type(level) == "number" then spot:SetFrameLevel(level + 1) end
    end
    if spot.RegisterForClicks then spot:RegisterForClicks("LeftButtonUp", "RightButtonUp") end

    -- The edge: four 2 px bars round the icon, over its 1 px quality ring.
    local edges = {}
    local r, g, b = Theme.Unpack("accentHi")
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = spot:CreateTexture(nil, "OVERLAY")
        edge:SetColorTexture(r, g, b, 1)
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT", icon, side .. "LEFT", -1, side == "TOP" and 1 or -1)
            edge:SetPoint(side .. "RIGHT", icon, side .. "RIGHT", 1, side == "TOP" and 1 or -1)
            edge:SetHeight(2)
        else
            edge:SetPoint("TOP" .. side, icon, "TOP" .. side, side == "LEFT" and -1 or 1, 1)
            edge:SetPoint("BOTTOM" .. side, icon, "BOTTOM" .. side, side == "LEFT" and -1 or 1, -1)
            edge:SetWidth(2)
        end
        edge:Hide()
        edges[#edges + 1] = edge
    end
    spot.edges = edges

    local function Edge(on)
        for _, edge in ipairs(edges) do edge:SetShown(on and true or false) end
    end

    local function Item()
        local data = row.data
        if data == nil or not opts.item then return nil end
        local ok, itemID, link = pcall(opts.item, data)
        if not ok or type(itemID) ~= "number" then return nil end
        return itemID, type(link) == "string" and link or nil
    end

    local function CanOpen()
        local prices = ns.PricesUI
        return prices ~= nil and type(prices.ShowItem) == "function"
    end

    --- Shown only over an item icon the Prices tab can open.
    function spot:Follow()
        local on = icon:IsShown() and CanOpen() and Item() ~= nil
        self:SetShown(on and true or false)
        if not on then
            self.hovered = false
            Edge(false)
        end
    end

    -- The row stays lit under the spot, with its own hover; the row's
    -- OnEnter adds the last line while the spot is hovered
    -- (Widgets.AddPriceHistoryHint).
    spot:SetScript("OnEnter", function(self)
        self.hovered = true
        Edge(true)
        local enter = row:GetScript("OnEnter")
        if enter then enter(row) end
    end)
    spot:SetScript("OnLeave", function(self)
        self.hovered = false
        Edge(false)
        local leave = row:GetScript("OnLeave")
        if leave then leave(row) end
    end)
    spot:HookScript("OnHide", function(self)
        self.hovered = false
        Edge(false)
    end)

    spot:SetScript("OnClick", function(_, mouseButton)
        local plain = mouseButton ~= "RightButton"
            and not ModifiedClick("CHATLINK", "IsShiftKeyDown")
            and not ModifiedClick("DRESSUP", "IsControlKeyDown")
        local itemID, link = Item()
        if not (plain and itemID and CanOpen()) or Widgets.InFoldedWindow(row) then
            local click = row:GetScript("OnClick")
            if click then click(row, mouseButton) end
            return
        end
        if opts.onClick then pcall(opts.onClick, row.data, itemID, link) end
        if GameTooltip then GameTooltip:Hide() end
        ns.PricesUI:ShowItem(itemID, link)
    end)

    spot:Hide()
    row.priceSpot = spot
    return spot
end

--- True while the mouse is on a row's Price History spot.
function Widgets.OnPriceHistorySpot(row)
    local spot = row and rawget(row, "priceSpot")
    return spot ~= nil and spot.hovered == true and spot:IsShown() and true or false
end

--- The last line of a row's hover while the mouse is on its icon.
function Widgets.AddPriceHistoryHint(row)
    if not Widgets.OnPriceHistorySpot(row) then return end
    if not (GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(row)) then return end
    -- A blank line first, so it stands apart from the row's own hints.
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Click to see its price history"], 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- Row Size (the owner said build it, 2026-11-21): "roomy" as the lists
-- have always been, or "compact", the game's tighter rows. Read once, at the
-- first list made, so a change waits for /reload as Text Size does. Only
-- one-line rows (up to COMPACT_MOST tall) shrink, by COMPACT_LESS, never
-- under COMPACT_LEAST; taller rows hold two lines and keep their height.
Widgets.COMPACT_LESS = 4
Widgets.COMPACT_MOST = 30
Widgets.COMPACT_LEAST = 16

--- True when the lists are drawn compact this session.
function Widgets.Compact()
    if Widgets.compactRows == nil then
        local Config = ns.Config
        local ok, size = pcall(function() return Config and Config:Get("rowSize") end)
        Widgets.compactRows = ok and size == "compact" or false
    end
    return Widgets.compactRows
end

--- A list row's height at the Row Size picked.
function Widgets.RowHeight(height)
    height = height or 22
    if not Widgets.Compact() or height > Widgets.COMPACT_MOST then return height end
    return math.max(Widgets.COMPACT_LEAST, height - Widgets.COMPACT_LESS)
end

function Widgets.CreateScrollList(parent, opts)
    local list = CreateFrame("Frame", nil, parent)

    local rowHeight = Widgets.RowHeight(opts.rowHeight or 22)

    list.data = {}
    list.rows = {}
    list.offset = 0

    local barWidth = opts.scrollbarWidth or 8
    local scrollbar = Widgets.CreateScrollbar(list, barWidth)
    scrollbar:SetPoint("TOPRIGHT", 0, 0)
    scrollbar:SetPoint("BOTTOMRIGHT", 0, 0)
    if opts.scrollbarEdge and Theme.Border then Theme.Border(scrollbar, "metal", 0.6) end

    list.scrollbar = scrollbar

    -- Whole rows only: a row that would hang past the list's bottom is not
    -- drawn. The list is a plain frame that clips nothing, and an overhanging
    -- last row once sat on top of the footer line under the Prices and
    -- Profit tabs.
    --
    -- A row is `rowHeight` tall unless a name on it wraps onto more lines
    -- than that holds (Theme.SetRowName keeps how tall in `rowNeed`); then
    -- that row alone grows to fit, so a long name never spills over its
    -- neighbours (the Profit tab, 2026-10-13). How tall each entry was drawn
    -- is kept, so the scrollbar can reach the end of a list with tall rows;
    -- an entry not drawn yet counts as `rowHeight`.
    local heights = setmetatable({}, { __mode = "k" })

    local function LabelNeed(label)
        if type(label) ~= "table" then return nil end
        local need = rawget(label, "rowNeed")
        if type(need) ~= "number" then return nil end
        -- A label whose text has since been changed some other way (a cell
        -- blanked when its column is off) no longer needs the room.
        local ok, text = pcall(label.GetText, label)
        if ok and text ~= rawget(label, "rowNeedText") then return nil end
        return need
    end

    local function RowNeed(row)
        local need = rowHeight
        local function Take(label)
            local want = LabelNeed(label)
            if want and want + 4 > need then need = want + 4 end
        end
        Take(rawget(row, "name"))
        local cells = rawget(row, "cells")
        if type(cells) == "table" then
            for _, cell in pairs(cells) do Take(cell) end
        end
        return math.ceil(need)
    end

    -- An entry not measured yet counts as tall as the ones measured are on
    -- average, so a list of long names scrolls to its end at the first try.
    local measuredSum, measuredCount = 0, 0

    local function KeepHeight(entry, need)
        if type(entry) ~= "table" then return end
        local old = heights[entry]
        if old then
            measuredSum = measuredSum - old
        else
            measuredCount = measuredCount + 1
        end
        measuredSum = measuredSum + need
        heights[entry] = need
    end

    local function ForgetHeights()
        heights = setmetatable({}, { __mode = "k" })
        measuredSum, measuredCount = 0, 0
    end

    local function HeightOf(entry)
        local known = type(entry) == "table" and heights[entry]
        if known then return known end
        if measuredCount > 0 then return math.max(rowHeight, measuredSum / measuredCount) end
        return rowHeight
    end

    --- The furthest the list can scroll: as many entries from the end as fit.
    local function MaxOffset(self, height)
        local used, index = 0, #self.data
        while index >= 1 do
            local h = HeightOf(self.data[index])
            if used + h > height then break end
            used = used + h
            index = index - 1
        end
        return math.max(0, index)
    end

    --- A line of words between the rows (opts.isHeading): it never lights
    --- up, shows no hover and takes no click.
    local function Heading(entry)
        return entry ~= nil and opts.isHeading ~= nil and opts.isHeading(entry) == true
    end

    local function AcquireRow(index)
        local row = list.rows[index]
        if row then return row end

        row = CreateFrame("Button", nil, list)
        row:SetHeight(rowHeight)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

        -- Dark glass: the row sits in the list's well, a faint band apart
        -- from its neighbours, with a fine line under it.
        row.background = Theme.Fill(row, "glass")
        row.line = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.line:SetPoint("BOTTOMLEFT")
        row.line:SetPoint("BOTTOMRIGHT")
        row.line:SetHeight(1)
        row.line:SetColorTexture(Theme.Unpack("border", 0.6))
        -- Drawn in full and faded with SetAlpha. It used to be made with a
        -- colour alpha of 0, which no SetAlpha can lift, so the wash under
        -- the mouse never showed at all (Farmer had the same bug).
        row.highlight = Theme.Fill(row, "glassHover", nil, "BORDER")
        row.highlight:SetAlpha(0)

        -- The row the detail pane is showing sits in a faint gold light from
        -- its left edge.
        if Theme.GlowBand then row.glowBand = Theme.GlowBand(row, 0.08) end

        -- A gold edge on the row under the mouse, as Farmer's lists do, so the
        -- eye can follow a row across a wide table.
        row.hoverEdge = Theme.AccentStripe(row, 2)
        row.hoverEdge:SetDrawLayer("OVERLAY")
        row.hoverEdge:SetColorTexture(Theme.Unpack("accentHi"))
        row.hoverEdge:Hide()

        -- Titanforged: under the mouse the row lights from the left too, a
        -- soft gold wash fading across it and a glow off the gold edge. Only
        -- that row: both are dark and hidden at rest.
        row.hoverWash = row:CreateTexture(nil, "BORDER", nil, 1)
        row.hoverWash:SetAllPoints(row)
        row.hoverWash:Hide()

        row.edgeGlow = row:CreateTexture(nil, "ARTWORK", nil, 7)
        row.edgeGlow:SetPoint("TOPLEFT", 2, 0)
        row.edgeGlow:SetPoint("BOTTOMLEFT", 2, 0)
        row.edgeGlow:SetWidth(10)
        pcall(row.edgeGlow.SetBlendMode, row.edgeGlow, "ADD")
        row.edgeGlow:Hide()

        if opts.createRow then
            opts.createRow(row)
        end

        -- In glass (UI/GlassLook.lua FILE_VERSION 17) the gold wash is half
        -- as strong, and the picked row takes no light under the mouse, glow
        -- included: its own gold fill and edge already mark it.
        local function Light(value)
            local glass = Theme.Glass and Theme.Glass() == true
            local lit = (glass and row.selected) and 0 or value
            row.highlight:SetAlpha(lit)
            if Theme.LightGradient then
                local wash = glass and (ns.GlassLook and ns.GlassLook.HOVER_WASH or 0.05) or 0.10
                Theme.LightGradient(row.hoverWash, "HORIZONTAL", "accent", wash, 0, lit)
                Theme.LightGradient(row.edgeGlow, "HORIZONTAL", "accentHi", 0.25, 0, lit)
            end
        end
        row.lightUp = Light

        row:SetScript("OnEnter", function(self)
            if Heading(self.data) then return end
            Motion:Blend(self, "hover", 1, 0.1, Light)
            self.hoverEdge:Show()
            if opts.onEnter and self.data and not Widgets.InFoldedWindow(self) then
                self.tipFor = TipIdentity(self.data)
                opts.onEnter(self, self.data)
                Widgets.AddClickHint(self, opts.clickHint, self.data)
                Widgets.AddPriceHistoryHint(self)
            end
        end)

        row:SetScript("OnLeave", function(self)
            Motion:Blend(self, "hover", 0, 0.18, Light)
            self.hoverEdge:SetShown(self.selected and true or false)
            self.tipFor = nil
            if opts.onLeave then opts.onLeave(self, self.data) end
        end)

        row:SetScript("OnClick", function(self, mouseButton)
            if Widgets.InFoldedWindow(self) or Heading(self.data) then return end
            -- Shift-click any item row with the auction house open and the
            -- house searches for it (2026-10-04). Right-click stays
            -- what each list already made it.
            if self.data and Widgets.ShiftClickSearch(self.data, opts.searchItem, mouseButton) then return end

            if self.data and mouseButton == "RightButton" and opts.menu
                and Widgets.OpenRowMenu(self.data, opts.menu) then
                return
            end

            if self.data and opts.onClick then
                opts.onClick(self.data, self.dataIndex, mouseButton, self)

                -- A click may have changed which row is selected.
                if opts.isSelected then list:Refresh() end
            end
        end)

        list.rows[index] = row
        return row
    end

    --- Lay the rows out from the scroll offset down, each as tall as it
    --- needs. Returns how many were drawn and whether every entry from the
    --- offset to the end was.
    local function Layout(self, height, maxOffset)
        local right = maxOffset > 0 and -(barWidth + 2) or 0
        local y, index, drawn = 0, 0, 0
        local full = false

        -- No row is shorter than `rowHeight`, so none is made that could
        -- not fit.
        while y + rowHeight <= height do
            index = index + 1
            local dataIndex = index + self.offset
            local entry = self.data[dataIndex]
            if not entry then
                full = true
                break
            end

            local row = AcquireRow(index)
            -- Placed again only when it moved: placing a row makes the game
            -- lay it and all on it out again.
            if rawget(row, "placedY") ~= y or rawget(row, "placedRight") ~= right then
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 0, -y)
                row:SetPoint("TOPRIGHT", right, -y)
                row.placedY, row.placedRight = y, right
            end
            row.data = entry
            row.dataIndex = dataIndex

            -- Alternating bands make a dense table far easier to track
            -- across, and must follow the data row, not the frame.
            row.selected = opts.isSelected and opts.isSelected(entry) or false
            -- A row picked or let go under the mouse lights again, so the
            -- picked one drops the hover light and the one let go gets it.
            if rawget(row, "litPicked") ~= row.selected then
                row.litPicked = row.selected
                row.lightUp(Motion:Value(row, "hover") or 0)
            end

            -- Painted again only when its band changed, or the look did
            -- (the Blizzard window style puts new colours in the table).
            local band = row.selected and "glassActive"
                or (dataIndex % 2 == 0 and "glassAlt" or "glass")
            local paint = type(Theme.colors) == "table" and Theme.colors[band] or band
            if rawget(row, "bandPaint") ~= paint then
                row.background:SetColorTexture(Theme.Unpack(band))
                row.bandPaint = paint
            end

            local heading = Heading(entry)
            row.hoverEdge:SetShown(row.selected or (row:IsMouseOver() and not heading))
            if heading then row.lightUp(0) end
            local glow = rawget(row, "glowBand")
            if glow then glow:SetShown(row.selected) end

            if opts.updateRow then
                opts.updateRow(row, entry, dataIndex)
            end

            local need = RowNeed(row)
            KeepHeight(entry, need)

            if y + need > height then
                row.data = nil
                row:Hide()
                break
            end

            row:SetHeight(need)
            row:Show()
            y = y + need
            drawn = index
        end

        for spare = drawn + 1, #self.rows do
            local row = self.rows[spare]
            row.data = nil
            row:Hide()
        end

        return drawn, full
    end

    local function Draw(self)
        local total = #self.data
        local height = self:GetHeight()
        if type(height) ~= "number" or height < 0 then height = 0 end
        -- To the nearest whole point. In a scaled window (the one window
        -- resized by its corner) the game reads a list sized for one row
        -- back as a hair under it, and the row was left out: the Crafting
        -- tab's only queued craft vanished while its title still said "(1)"
        -- (a player's recording, 2026-11-19). A row may overhang by half a
        -- point at most.
        height = math.floor(height + 0.5)

        local maxOffset = MaxOffset(self, height)
        if self.offset > maxOffset then self.offset = maxOffset end

        -- Rows give up 10px to the scrollbar while it shows. A table whose
        -- column headings sit outside the list is told, so its headings can
        -- move in step; otherwise every right-aligned value sat 10px left of
        -- its heading whenever the list scrolled.
        local function Scrollbar(hasScrollbar)
            if opts.onScrollbarShown and self.hadScrollbar ~= hasScrollbar then
                self.hadScrollbar = hasScrollbar
                opts.onScrollbarShown(hasScrollbar)
            end
        end
        Scrollbar(maxOffset > 0)

        local drawn, full = Layout(self, height, maxOffset)

        -- Drawing measured the rows on screen. When one grew, the list may
        -- reach further than it thought (or need a scrollbar it had not got);
        -- lay it out once more with what is now known. Scrolled as far as it
        -- goes with the last entries still out of sight (taller than they
        -- were counted), it lets the reader go on until they show.
        local measured = MaxOffset(self, height)
        if not full and self.offset >= measured then
            measured = math.max(measured, total - math.max(1, drawn))
        end
        if measured ~= maxOffset then
            local hadBar = maxOffset > 0
            maxOffset = measured
            local moved = self.offset > maxOffset
            if moved then self.offset = maxOffset end
            if moved or hadBar ~= (maxOffset > 0) then
                Scrollbar(maxOffset > 0)
                drawn = Layout(self, height, maxOffset)
            end
        end

        scrollbar:SetMinMaxValues(0, maxOffset)
        scrollbar:SetShown(maxOffset > 0)
        self.canScroll = maxOffset > 0
        if self.wheelPass then self:ApplyWheel() end

        -- The thumb is as long as the share of the list on screen, as the
        -- scroll frame's is, so it says how much more there is rather than
        -- only that there is more.
        if maxOffset > 0 and drawn > 0 and total > 0 then
            scrollbar:SetThumbHeight(math.max(20, math.floor(height * drawn / total)))
        end

        if scrollbar:GetValue() ~= self.offset then
            scrollbar:SetValue(self.offset)
        end

        -- The row under the mouse may be showing a different entry now (the
        -- list scrolled, or was rebuilt under the cursor). Its tooltip is
        -- drawn again for that entry rather than left describing the last.
        if opts.onEnter then
            for index = 1, #self.rows do
                local row = self.rows[index]
                local tipFor = row and rawget(row, "tipFor")
                if tipFor ~= nil and row.data and TipIdentity(row.data) ~= tipFor
                    and row:IsMouseOver() and OwnsTooltip(row) then
                    if Heading(row.data) then
                        row.tipFor = nil
                        GameTooltip:Hide()
                    else
                        row.tipFor = TipIdentity(row.data)
                        opts.onEnter(row, row.data)
                        Widgets.AddPriceHistoryHint(row)
                    end
                end
            end
        end
    end

    --- Draw the rows. Never inside itself: reading the list's height
    --- settles the game's layout, which can run OnSizeChanged (and with it
    --- Refresh) right there, and once a row's columns were laid out again
    --- mid-draw each pass set off the next until the stack ran out (Level
    --- Up, 2026-10-13). A call that comes while drawing asks for one more
    --- pass once this one is done, a few at most.
    local REDRAW_PASSES = 3
    local drawing, drawAgain = false, false
    function list:Refresh()
        if drawing then
            drawAgain = true
            return
        end
        drawing = true
        local passes, ok, err = 0, true, nil
        repeat
            drawAgain = false
            passes = passes + 1
            ok, err = pcall(Draw, self)
        until not ok or not drawAgain or passes >= REDRAW_PASSES
        drawing, drawAgain = false, false
        if not ok then error(err, 0) end
    end

    --- True while the rows are being drawn (for the tests).
    function list:IsDrawing()
        return drawing
    end

    --- Replace the rows, keeping the reader where they were.
    --
    -- The Post tab redraws once a second at the auction house, so going back
    -- to the top here would make it impossible to scroll. Refresh already
    -- clamps the offset to what the new data
    -- allows, so keeping it is safe; a caller showing a genuinely different
    -- list asks for the top with ScrollToTop.
    function list:SetData(data)
        self.data = data or {}
        self:Refresh()
    end

    function list:ScrollToTop()
        self.offset = 0
        self:Refresh()
    end

    function list:GetData()
        return self.data
    end

    scrollbar.onValueChanged = function(value)
        local newOffset = math.floor(value + 0.5)
        if newOffset ~= list.offset then
            list.offset = newOffset
            list:Refresh()
        end
    end

    list:EnableMouseWheel(true)

    -- While the wheel is bound to something (the auction house drawer's
    -- wheel listing, UI/AuctionWheel.lua), a list with nothing more to show
    -- lets the wheel through rather than swallowing the turn. Asked with
    -- `always`, a list with more to show lets it through too (2026-11-12:
    -- a long Sell list under the mouse scrolled when the turn should have
    -- listed); the bar still drags.
    function list:ApplyWheel()
        if not self.EnableMouseWheel then return end
        local keep = not self.wheelPass
            or (self.canScroll == true and not self.wheelPassAlways)
        self:EnableMouseWheel(keep)
    end

    function list:WheelPass(on, always)
        on = on == true
        always = on and always == true
        if self.wheelPass == on and self.wheelPassAlways == always then return end
        self.wheelPass = on
        self.wheelPassAlways = always
        self:ApplyWheel()
    end
    list:SetScript("OnMouseWheel", function(self, delta)
        local _, maxOffset = scrollbar:GetMinMaxValues()
        local newOffset = math.max(0, math.min(maxOffset, self.offset - (delta * 3)))

        if newOffset ~= self.offset then
            self.offset = newOffset
            self:Refresh()
        end
    end)

    -- Only a real change of size draws again; the game can say so more
    -- than once for the same size while it settles.
    local sizedWidth, sizedHeight
    list:SetScript("OnSizeChanged", function(self, width, height)
        if width ~= nil and width == sizedWidth and height == sizedHeight then return end
        -- A new width wraps names differently, so the heights kept go.
        if width ~= sizedWidth then ForgetHeights() end
        sizedWidth, sizedHeight = width, height
        self:Refresh()
    end)

    return list
end
