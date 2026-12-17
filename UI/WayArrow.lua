-- Blackthornes Tradeskills -- UI/WayArrow.lua
-- The arrow for Show the way (2026-10-22), Farmer's, Equipment's and Pets'
-- arrow brought over. Logic/WayArrow.lua works out where and how far; this
-- file only draws it. The art is Media/Arrow/*.tga, drawn by
-- tools/make_arrow_art.py.
--
-- One thin dark glass pill with a gold edge (the owner picked it,
-- 2026-11-25, in place of the tilted dial): a flat gold chevron in a round
-- well at its left end turns as you turn. The place on top, the distance
-- under it, the red close gem at the right end. Drag to move; no clicks
-- and no hover card. Once you are there the well shows a green check and
-- the edge turns green. When it can't point, a gold dot pulses in the well
-- and the second line says the step.
--
-- Shown only while Show the way has aimed it, put away with its red gem,
-- and hidden inside dungeons.

local ADDON, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local ArrowUI = ns.NewModule("WayArrowUI")

local Theme = ns.Theme

local MEDIA = ([[Interface\AddOns\%s\Media\]]):format(ADDON)
-- The slim pill's art (2026-11-25), drawn by tools/make_arrow_art.py.
ArrowUI.ART = MEDIA .. [[Arrow\]]

-- The pill, in game pixels at 100%: HEIGHT tall (taller only when a long
-- name wraps), as wide as its words between MIN_WIDTH and MAX_WIDTH.
local HEIGHT = 26
local WELL = 22
local CHEVRON = 16
local CLOSE = 14
local GAP = 6
local MIN_WIDTH = 140
local MAX_WIDTH = 300
-- The chevron is flat, so it turns with SetRotation. It turns in TURNS
-- steps of 2 degrees, and only a new step touches the texture.
local TURNS = 180
ArrowUI.TURNS = TURNS
-- The room the arrow leaves under Farmer's XP bar.
local CLEAR_GAP = 4
-- How big the whole arrow is drawn, in percent (Settings, "Arrow Size:").
ArrowUI.SIZES = { 50, 75, 100 }

-- Redrawn this often, seconds: smooth to the eye, cheap to run.
local STEP = 0.03

-- Standing still and facing the same way, nothing on the dial can move, so
-- it is read again only this often: 33 reads a second made new tables and
-- words for the collector while you stood in town.
local REST_STEP = 0.5
ArrowUI.REST_STEP = REST_STEP

local function ReadStill()
    if IsPlayerMoving() then return nil end
    return GetPlayerFacing() + 0
end

--- Where you face while you stand still; nil while you move, or when the
--- client won't say (the dial then keeps up every step, as before).
function ArrowUI.StillFacing()
    if type(_G.IsPlayerMoving) ~= "function" or type(_G.GetPlayerFacing) ~= "function" then return nil end
    local ok, facing = pcall(ReadStill)
    if ok and type(facing) == "number" then return facing end
    return nil
end

--- Nothing the dial shows can change: you stand still, facing as at the
--- last read, and that read changed nothing on the dial.
function ArrowUI:Quiet()
    if not self.settled or self.drawnFacing == nil then return false end
    return ArrowUI.StillFacing() == self.drawnFacing
end

local function Clock()
    if type(GetTime) ~= "function" then return 0 end
    local ok, now = pcall(GetTime)
    return ok and tonumber(now) or 0
end

-- The pill's edge and well rim: gold while it points or can't, green once
-- you are there. The glass is the house dark glass, see-through a little.
local COLORS = {
    edge = { 0.95, 0.76, 0.31 },
    edgeThere = { 0.37, 0.88, 0.48 },
    rim = { 0.61, 0.45, 0.15 },
    rimThere = { 0.25, 0.54, 0.31 },
    -- The corpse run's ghostly blue.
    edgeGhost = { 0.62, 0.72, 0.80 },
    rimGhost = { 0.50, 0.59, 0.67 },
    glass = { 0.090, 0.075, 0.055 },
    soft = { 0.81, 0.78, 0.68 },
}
ArrowUI.COLORS = COLORS

--------------------------------------------------------------------------------
-- Building
--------------------------------------------------------------------------------

--- The step `turn` (radians, anticlockwise from straight ahead) falls on:
--- 0 to TURNS - 1.
function ArrowUI.FrameFor(turn)
    return math.floor(turn / (2 * math.pi) * TURNS + 0.5) % TURNS
end

local function Additive(texture)
    pcall(texture.SetBlendMode, texture, "ADD")
    return texture
end

--- Three textures (left end, middle, right end) of one of the pill's
--- pictures, so the pill can be any width.
local function Slices(frame, file, layer, sublevel)
    local parts = {}
    for index, coords in ipairs({ { 0, 0.25 }, { 0.25, 0.75 }, { 0.75, 1 } }) do
        local texture = frame:CreateTexture(nil, layer, nil, sublevel)
        texture:SetTexture(file)
        pcall(texture.SetTexCoord, texture, coords[1], coords[2], 0, 1)
        parts[index] = texture
    end
    local left, middle, right = parts[1], parts[2], parts[3]
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    return parts
end

local function Tint(parts, color, alpha)
    for _, texture in ipairs(parts) do
        texture:SetVertexColor(color[1], color[2], color[3], alpha or 1)
    end
end

--- The glass look's body on the pill (UI/GlassLook.lua), with a shadow
--- sized to it; the pill art is put out. nil outside glass.
function ArrowUI.GlassBody(frame, ...)
    local Glass = ns.GlassLook
    if not (Glass and type(Glass.On) == "function" and Glass.On() == true and type(Glass.Body) == "function") then
        return nil
    end
    for i = 1, select("#", ...) do
        for _, tex in ipairs(select(i, ...) or {}) do
            if Glass.Quiet then Glass.Quiet(tex) elseif tex.Hide then tex:Hide() end
        end
    end
    local ok, body = pcall(Glass.Body, frame, { alpha = 0.92, midAlpha = 0.9 })
    if not ok or type(body) ~= "table" then return nil end
    -- Kept on the frame first, so the shadow follows its cut corners.
    frame.glassBody = body
    if type(Glass.Shadow) == "function" then
        local okShadow, shadow = pcall(Glass.Shadow, frame, 6.5, 5.7)
        if okShadow then body.shadow = shadow end
    end
    return body
end

--- Arrived (green) or a faint copy (grey-blue): a line of that color round
--- the glass pill's rim, on its See-Through edge pieces. nil puts it out.
function ArrowUI.TintGlassRim(body, color)
    if type(body) ~= "table" then return end
    for index, tex in ipairs(rawget(body, "seeEdges") or {}) do
        if color then
            if index <= 4 then
                tex:SetColorTexture(color[1], color[2], color[3], 1)
            else
                tex:SetVertexColor(color[1], color[2], color[3], 1)
            end
            tex:SetAlpha(1)
        else
            tex:SetAlpha(0)
        end
    end
end

--- Outlined words, so they read on any ground through the glass.
local function Label(frame, size, color)
    local label = Theme.CreateLabel(frame, size, color, "LEFT")
    pcall(label.SetFont, label, Theme.FONT, Theme.sizes[size] or 12, "OUTLINE")
    pcall(label.SetShadowColor, label, 0, 0, 0, 1)
    pcall(label.SetShadowOffset, label, 1, -1)
    return label
end

function ArrowUI:Build()
    if self.frame then return self.frame end

    local frame = CreateFrame("Frame", "BlackthornesTSWayArrow", UIParent)
    frame:SetSize(MIN_WIDTH, HEIGHT)
    frame:SetScale(ArrowUI.Scale())
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    -- The step box hangs under the pill (UI/TravelCard.lua, `Dial`).
    self.dial = frame

    -- The pill: dark glass with a gold hairline edge.
    self.glass = Slices(frame, ArrowUI.ART .. "Pill", "BACKGROUND", 0)
    Tint(self.glass, COLORS.glass, 0.86)
    self.edge = Slices(frame, ArrowUI.ART .. "PillEdge", "BORDER", 0)
    Tint(self.edge, COLORS.edge, 0.9)
    -- In the glass look the pill wears the glass body (cut corners in the
    -- gold rim) in place of the round pill art.
    self.glassBody = ArrowUI.GlassBody(frame, self.glass, self.edge)

    -- The round well at the left end: the chevron and its glow, the check
    -- once you are there, or a soft dot when it can't point.
    local well = CreateFrame("Frame", nil, frame)
    well:SetSize(WELL, WELL)
    well:SetPoint("LEFT", frame, "LEFT", (HEIGHT - WELL) / 2, 0)
    self.well = well

    local wellFill = well:CreateTexture(nil, "ARTWORK", nil, 0)
    wellFill:SetTexture(ArrowUI.ART .. "Well")
    wellFill:SetAllPoints(well)
    local rim = well:CreateTexture(nil, "ARTWORK", nil, 1)
    rim:SetTexture(ArrowUI.ART .. "WellEdge")
    rim:SetAllPoints(well)
    self.rim = { rim }
    Tint(self.rim, COLORS.rim)

    local glow = Additive(well:CreateTexture(nil, "OVERLAY", nil, 0))
    glow:SetTexture(ArrowUI.ART .. "ChevronGlow")
    glow:SetSize(CHEVRON + 8, CHEVRON + 8)
    glow:SetPoint("CENTER")
    glow:SetVertexColor(COLORS.edge[1], COLORS.edge[2], COLORS.edge[3])
    self.glow = glow

    local chevron = well:CreateTexture(nil, "OVERLAY", nil, 1)
    chevron:SetTexture(ArrowUI.ART .. "Chevron")
    chevron:SetSize(CHEVRON, CHEVRON)
    chevron:SetPoint("CENTER")
    self.chevron = chevron
    self.shownFrame = 0

    local check = well:CreateTexture(nil, "OVERLAY", nil, 2)
    check:SetTexture(ArrowUI.ART .. "Check")
    check:SetSize(CHEVRON, CHEVRON)
    check:SetPoint("CENTER")
    check:Hide()
    self.check = check

    local dot = Additive(well:CreateTexture(nil, "OVERLAY", nil, 2))
    dot:SetTexture(ArrowUI.ART .. "Dot")
    dot:SetSize(12, 12)
    dot:SetPoint("CENTER")
    dot:SetVertexColor(COLORS.edge[1], COLORS.edge[2], COLORS.edge[3])
    dot:Hide()
    self.dot = dot

    -- The house close gem at the right end, inside the pill.
    if ns.Titanforged and ns.Titanforged.CloseGem then
        local close = ns.Titanforged.CloseGem(frame, function() ArrowUI:Close() end)
        close:SetSize(CLOSE, CLOSE)
        close:ClearAllPoints()
        close:SetPoint("RIGHT", frame, "RIGHT", -GAP, 0)
        close:SetFrameLevel(frame:GetFrameLevel() + 3)
        self.close = close
    end

    -- The place on top in gilt, how far under it in white.
    self.title = Label(frame, "small", "gilt")
    self.distance = Label(frame, "normal", "text")

    frame:SetScript("OnDragStart", function(self)
        ArrowUI.dragging = true
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ArrowUI:SavePosition()
        ArrowUI:AvoidXPBar()
        ArrowUI.dragging = nil
    end)
    frame:SetScript("OnUpdate", function(_, elapsed) ArrowUI:Step(elapsed) end)

    self.frame = frame
    self:RestorePosition()
    frame:Hide()
    return frame
end


--------------------------------------------------------------------------------
-- The close gem
--------------------------------------------------------------------------------

--- The close gem: the arrow put away until Show the way aims it again.
--- How long the pill shows "You're there" before it puts itself away,
--- seconds (the owner, 2026-12-05: stay a moment, then go).
ArrowUI.ARRIVED_HOLD = 3
--- Not looked at for longer than this, the moment there starts again. More
--- than the second between wakes while TomTom or Polestar shows the way
--- and the pill is hidden: at a second, the count started over at every
--- wake and the arrow never put itself away (2026-12-06).
ArrowUI.ARRIVED_GAP = 2.5

--- True when the arrow, there for ARRIVED_HOLD at the same place, put
--- itself away (WayArrow:Arrived).
function ArrowUI:PutAwayOnArrival(state)
    if state.mode ~= "arrived" then return false end
    local place = ns.WayArrow:Place() or {}
    local key = ("%s|%s|%s"):format(tostring(place.map), tostring(place.x), tostring(place.y))
    local now = Clock()
    -- A new place, or not drawn for a while (the dial rests to every half
    -- second at most, a hidden one is woken once a second): the moment
    -- starts now.
    local seen = self.arrivedSeen
    self.arrivedSeen = now
    if self.arrivedKey ~= key or not self.arrivedAt or now < self.arrivedAt
        or not seen or now - seen > ArrowUI.ARRIVED_GAP then
        self.arrivedAt, self.arrivedKey = now, key
        return false
    end
    if now - self.arrivedAt < ArrowUI.ARRIVED_HOLD then return false end
    self.arrivedAt, self.arrivedKey = nil, nil
    if not ns.WayArrow:Arrived(state) then return false end
    self.shown = nil
    ArrowUI.Wins(false)
    ns.Polestar:Clear()
    if ns.TravelCard then ns.TravelCard:Hide() end
    if self.frame then self.frame:Hide() end
    return true
end

function ArrowUI:Close()
    ns.WayArrow:Clear()
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- One arrow at a time
--
-- Farmer, Equipment, Pets, Butler and Tradeskills each have an arrow,
-- and the owner asked (2026-10-08) that only one be up at a time. They agree through one
-- global table, BlackthornesArrows, made by whichever loads first:
--   wants[addon]   true while that addon's arrow has something to show
--   claims[addon]  when the player last turned it on or aimed it (GetTime)
-- Of those wanting to show, the one with the latest claim is drawn; the
-- others wait hidden (one that has shown is put away for good instead,
-- the owner, 2026-11-30) and come back once it is turned off or has nothing to
-- show. An addon on its own always wins. The same lines are in every addon
-- with an arrow; a change to them belongs in all of them.
--------------------------------------------------------------------------------

local ME = "Tradeskills"

local function Shared()
    local shared = rawget(_G, "BlackthornesArrows")
    if type(shared) ~= "table" then
        shared = {}
        _G.BlackthornesArrows = shared
    end
    if type(shared.wants) ~= "table" then shared.wants = {} end
    if type(shared.claims) ~= "table" then shared.claims = {} end
    return shared
end

--- This arrow was turned on or aimed: it goes on top.
function ArrowUI:Claim()
    Shared().claims[ME] = Clock()
end

--- Say whether this arrow wants to show; true when it is the one shown.
function ArrowUI.Wins(wants)
    local shared = Shared()
    shared.wants[ME] = wants and true or nil
    if not wants then return false end
    local best, bestAt
    for name, wanting in pairs(shared.wants) do
        local at = tonumber(shared.claims[name]) or 0
        if wanting and (not best or at > bestAt or (at == bestAt and tostring(name) < best)) then
            best, bestAt = tostring(name), at
        end
    end
    return best == ME
end

--- The words for a state with nothing to point at.
function ArrowUI.Words(state)
    local mode = state.mode
    -- On a trip the step box under the pill says the step.
    if ns.TravelCard and ns.TravelCard.Words then
        local distance, place, note, color = ns.TravelCard:Words(state)
        if distance then return distance, place, note, color end
    end
    if mode == "blind" then
        return L["Can't see you here"], L["The game won't say where you are"], "", "muted"
    end
    return state.distance or "", state.place or "", state.note or "", state.noteColor or "muted"
end

--- How wide a label's words are: by size and text, or by the label, as the
--- addon's Theme measures.
local function Width(size, label)
    local ok, width = pcall(Theme.TextWidth, size, label:GetText())
    if not (ok and type(width) == "number" and width > 0) then
        ok, width = pcall(Theme.TextWidth, label)
    end
    return ok and tonumber(width) or 0
end
ArrowUI.Width = Width

--- How tall a label's words are once wrapped.
local function Tall(label, size)
    if (label:GetText() or "") == "" then return 0 end
    local ok, tall = pcall(label.GetStringHeight, label)
    tall = ok and tonumber(tall) or 0
    return math.max(tall, Theme.sizes[size] or 12)
end

--- The words for the second line: how far, or the step when it can't point.
function ArrowUI.StepText(state)
    local trip = type(state) == "table" and state.trip
    local plan = type(trip) == "table" and trip.plan
    if type(plan) ~= "table" then return "" end
    local index = trip.index or ((plan.done or 0) + 1)
    local count = trip.count or ((plan.done or 0) + #(plan.steps or {}))
    return L.Format("Step %d of %d", index, count)
end

--- Size the pill to its words, measured: wider for a long name, up to
--- MAX_WIDTH, then taller, the words wrapped and never cut off.
function ArrowUI:Fit()
    local left = (HEIGHT - WELL) / 2 + WELL + GAP
    local right = GAP + CLOSE + GAP
    local words = math.max(Width("small", self.title), Width("normal", self.distance))
    local width = math.min(MAX_WIDTH, math.max(MIN_WIDTH, math.ceil(left + words + right)))
    local room = width - left - right
    for _, label in ipairs({ self.title, self.distance }) do
        label:SetWidth(room)
        label:SetWordWrap(true)
    end
    local top, under = Tall(self.title, "small"), Tall(self.distance, "normal")
    local height = math.max(HEIGHT, math.ceil(top + under + 4))
    self.frame:SetWidth(width)
    self.frame:SetHeight(height)
    for _, parts in ipairs({ self.glass, self.edge }) do
        parts[1]:SetWidth(height / 2)
        parts[3]:SetWidth(height / 2)
    end
    local pad = (height - top - under) / 2
    self.title:ClearAllPoints()
    self.title:SetPoint("TOPLEFT", self.frame, "TOPLEFT", left, -pad)
    self.distance:ClearAllPoints()
    if top > 0 then
        self.distance:SetPoint("TOPLEFT", self.title, "BOTTOMLEFT", 0, 0)
    else
        self.distance:SetPoint("TOPLEFT", self.frame, "TOPLEFT", left, -pad)
    end
end

--- Draw the state now. `force` relays the words even when they read the
--- same.
function ArrowUI:Draw(force)
    local frame = self.frame
    if not frame then return end

    local state = ns.WayArrow:State(Clock())
    self.state = state
    -- Not there (or hidden): the moment there starts again next time.
    if state.mode ~= "arrived" then self.arrivedAt, self.arrivedKey = nil, nil end

    -- Nothing aimed at: out of the way until Show the way is clicked.
    if state.mode == "off" or state.mode == "inside" then
        if state.mode == "off" then self.shown = nil end
        ArrowUI.Wins(false)
        ns.Polestar:Clear()
        if ns.TravelCard then ns.TravelCard:Hide() end
        frame:Hide()
        return
    end

    -- Another Blackthornes arrow was aimed more lately. Once this one has
    -- shown, it is put away for good, not kept to come back when the newer
    -- one goes (the owner, 2026-11-30). One that never showed yet (another
    -- arrow up at login) waits, hidden.
    if not ArrowUI.Wins(true) then
        ns.Polestar:Clear()
        if ns.TravelCard then ns.TravelCard:Hide() end
        frame:Hide()
        if self.shown then
            self.shown = nil
            ns.WayArrow:Clear()
        end
        return
    end
    self.shown = true

    -- There: the green check a moment, then the arrow puts itself away.
    if self:PutAwayOnArrival(state) then return end

    -- The steps of a trip, beside the dial or TomTom's arrow alike.
    if ns.TravelCard then ns.TravelCard:Update(state) end

    -- TomTom installed and used: its arrow shows the way, so the dial hides
    -- and only one arrow is on screen. The driver below keeps it current.
    local taken, forgot = ns.Polestar:Take(state)
    if forgot then
        -- Removed from TomTom by the player: the arrow goes away too, as
        -- its close gem does, never back as the pill.
        frame:Hide()
        self:Close()
        return
    end
    if taken then
        frame:Hide()
        return
    end

    -- The top line carries the place or nothing: never a name for the arrow.
    local title = state.name or ""
    local distance, place = ArrowUI.Words(state)
    local pointing = state.mode == "point"
    local arrived = state.mode == "arrived"
    -- With the step box up the words step aside; the pill keeps how far
    -- while it points, else the step you are on.
    if distance == "" and pointing then distance = state.distance or "" end
    if distance == "" then distance = ArrowUI.StepText(state) end
    -- Nothing to name: the place goes on top.
    if title == "" then title = place or "" end
    -- The corpse run: the pill says "Your body", in a ghostly blue.
    local ghost = type(state.trip) == "table" and state.trip.corpse == true
    if ghost then title = place or title end

    -- Joined by hand: a table here was one more for the collector 33 times
    -- a second.
    local key = title .. "\n" .. distance .. "\n" .. state.mode
    if force or key ~= self.drawnKey then
        self.drawnKey = key
        self.title:SetText(title)
        self.distance:SetText(distance)
        local color = arrived and COLORS.edgeThere or (not pointing and COLORS.soft) or nil
        if color then
            self.distance:SetTextColor(color[1], color[2], color[3])
        else
            self.distance:SetTextColor(Theme.Unpack("text"))
        end
        self:Fit()
    end

    local look = ghost and (state.mode .. ":ghost") or state.mode
    if self.drawnMode ~= look then
        self.drawnMode = look
        Tint(self.edge, arrived and COLORS.edgeThere or (ghost and COLORS.edgeGhost) or COLORS.edge, 0.9)
        -- The glass body hides that edge: its rim says it instead.
        ArrowUI.TintGlassRim(self.glassBody, arrived and COLORS.edgeThere or (ghost and COLORS.edgeGhost) or nil)
        Tint(self.rim, arrived and COLORS.rimThere or (ghost and COLORS.rimGhost) or COLORS.rim)
        self.chevron:SetShown(pointing)
        self.glow:SetShown(pointing)
        self.check:SetShown(arrived)
        self.dot:SetShown(not pointing and not arrived)
    end

    if pointing and state.turn then
        self:Turn(state.turn)
    end

    if not frame:IsShown() then self:AvoidXPBar() end
    frame:Show()
end

--- Turn the chevron toward `turn` (radians, anticlockwise). Eased on Full
--- so it swings rather than snaps; straight there otherwise. Only a new
--- step touches the textures.
function ArrowUI:Turn(turn)
    -- Where the swing ends: the pill is not settled until it is there.
    self.aimFrame = ArrowUI.FrameFor(turn)
    local shown = self.shownTurn
    if shown and ns.Motion.Level() == "full" then
        local gap = turn - shown
        while gap > math.pi do gap = gap - 2 * math.pi end
        while gap < -math.pi do gap = gap + 2 * math.pi end
        turn = shown + gap * 0.35
    end
    self.shownTurn = turn
    local index = ArrowUI.FrameFor(turn)
    if index == self.shownFrame then return end
    self.shownFrame = index
    local angle = index / TURNS * 2 * math.pi
    pcall(self.chevron.SetRotation, self.chevron, angle)
    pcall(self.glow.SetRotation, self.glow, angle)
end

--- The glow breathes on Full and holds still otherwise; when it can't
--- point, the dot pulses on Full and holds still otherwise.
function ArrowUI:Breathe(now)
    local level = ns.Motion.Level()
    local mode = self.state and self.state.mode
    if mode == "point" then
        local alpha = 0.5
        if level == "full" then
            alpha = 0.5 + 0.2 * math.sin(now * 2.2)
        elseif level == "off" then
            alpha = 0.35
        end
        self.glow:SetAlpha(alpha)
    elseif mode ~= "arrived" then
        local beat = 0.6
        if level == "full" then beat = 0.5 + 0.5 * math.sin(now * 3.9) end
        self.dot:SetAlpha(0.35 + 0.65 * beat)
        self.dot:SetSize(10 + 3 * beat, 10 + 3 * beat)
    end
end

function ArrowUI:Step(elapsed)
    self.since = (self.since or 0) + (elapsed or 0)
    if self.since < STEP then return end
    self.since = 0

    self.restFor = (self.restFor or 0) + STEP
    if not self:Quiet() or self.restFor >= REST_STEP then
        self.restFor = 0
        local key, shown = self.drawnKey, self.shownFrame
        self.drawnFacing = ArrowUI.StillFacing()
        self.aimFrame = nil
        local ok, err = pcall(self.Draw, self)
        if not ok then ns.Debug("way arrow:", tostring(err)) end
        self.settled = ok and self.drawnKey == key and self.shownFrame == shown
            and (self.aimFrame == nil or self.aimFrame == self.shownFrame)
    end
    if self.frame:IsShown() then pcall(self.Breathe, self, Clock()) end
end

--- Show or hide it as the place aimed at says. The dial keeps itself
--- current while shown; a hidden dial is woken by its driver below.
function ArrowUI:Refresh()
    if not ns.db then return end
    if not ns.WayArrow.IsOn() then
        -- Nothing to wake while nothing is aimed at: the driver rests.
        if self.driver then self.driver:Hide() end
        ArrowUI.Wins(false)
        ns.Polestar:Clear()
        if self.frame then self.frame:Hide() end
        return
    end
    if self.driver then self.driver:Show() end
    self:Build()
    -- Something changed: keep up every step until the dial settles again.
    self.settled = false
    local ok, err = pcall(self.Draw, self, true)
    if not ok then ns.Debug("way arrow:", tostring(err)) end
end

--------------------------------------------------------------------------------
-- Position
--------------------------------------------------------------------------------

--- The arrow's size as a scale: the percent picked under "Arrow Size:"
--- (`wayArrowSize`, account wide, nil for 100), else full size.
function ArrowUI.Scale()
    local percent = tonumber(type(ns.db) == "table" and ns.db.wayArrowSize)
    for _, size in ipairs(ArrowUI.SIZES) do
        if percent == size then return size / 100 end
    end
    return 1
end

--- The size picked, in percent.
function ArrowUI.Size()
    return math.floor(ArrowUI.Scale() * 100 + 0.5)
end

--- Draws the whole arrow, words and close gem too, at `percent` (50, 75 or
--- 100). 100 saves nothing, so nobody's save changes until a smaller size
--- is picked. The arrow stays where it was left.
function ArrowUI:SetSize(percent)
    percent = tonumber(percent)
    local known = false
    for _, size in ipairs(ArrowUI.SIZES) do
        if percent == size then known = true end
    end
    if not known or type(ns.db) ~= "table" then return end
    ns.db.wayArrowSize = percent ~= 100 and percent or nil
    if ns.SharedChoices then ns.SharedChoices:Changed("arrowSize", percent) end
    local frame = self.frame
    if not frame then return end
    frame:SetScale(ArrowUI.Scale())
    self:RestorePosition()
end

function ArrowUI:SavePosition()
    local frame = self.frame
    local ok, x, y = pcall(function() return frame:GetCenter() end)
    if not (ok and type(x) == "number" and type(y) == "number") then return end

    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    -- Kept in the screen's own units, so a new size keeps the spot.
    local scale = ArrowUI.Scale()
    ns.db.wayArrowX, ns.db.wayArrowY = x * scale, y * scale
end

--- Farmer's XP bar can come up after the arrow, so the arrow listens for
--- it rather than looking on a timer: the bar's own show and size change,
--- and, while the bar is not built yet, Farmer building it.
function ArrowUI:WatchXPBar()
    if self.watchingBar then return end
    pcall(function()
        local farmer = _G.BlackthornesFarmer
        local xp = farmer and farmer.XPBarUI
        if not xp then return end
        self.watchingBar = true
        local function Watch()
            local bar = xp.frame
            if bar and ArrowUI.watchedBar ~= bar then
                ArrowUI.watchedBar = bar
                local function Check() ArrowUI:AvoidXPBar() end
                bar:HookScript("OnShow", Check)
                bar:HookScript("OnSizeChanged", Check)
                -- The bar gone (the level cap, or turned off): back to the
                -- saved spot, which AvoidXPBar never changed.
                bar:HookScript("OnHide", function() ArrowUI:RestorePosition() end)
            end
            if bar then ArrowUI:AvoidXPBar() end
        end
        if xp.frame then
            Watch()
        elseif hooksecurefunc and type(xp.Build) == "function" then
            hooksecurefunc(xp, "Build", function() pcall(Watch) end)
        end
    end)
end

--- With Farmer's XP bar showing, an arrow that overlaps it sits just below
--- it: the whole pill, its close gem too. The saved spot is
--- never changed, so it goes back when the bar is gone.
function ArrowUI:AvoidXPBar()
    local frame = self.frame
    if not frame then return end
    self:WatchXPBar()
    pcall(function()
        local farmer = _G.BlackthornesFarmer
        local bar = farmer and farmer.XPBarUI and farmer.XPBarUI.frame
        if not (bar and bar:IsShown()) then return end
        local barLeft, barBottom, barWidth, barHeight = bar:GetRect()
        if not barLeft then return end
        local left, bottom, right, top
        for _, part in ipairs({ frame }) do
            local x, y, w, h = part:GetRect()
            if x and (part == frame or part:IsShown()) then
                local scale = ArrowUI.Scale()
                x, y, w, h = x * scale, y * scale, w * scale, h * scale
                left = math.min(left or x, x)
                bottom = math.min(bottom or y, y)
                right = math.max(right or x + w, x + w)
                top = math.max(top or y + h, y + h)
            end
        end
        if not left then return end
        local gap = CLEAR_GAP
        if left < barLeft + barWidth + gap and right > barLeft - gap
            and bottom < barBottom + barHeight + gap and top > barBottom - gap then
            frame:ClearAllPoints()
            frame:SetPoint("TOP", bar, "BOTTOM", 0, -(gap + 2) / ArrowUI.Scale())
        end
    end)
end

function ArrowUI:RestorePosition()
    local frame = self.frame
    if not frame then return end
    frame:ClearAllPoints()
    if ns.db.wayArrowX and ns.db.wayArrowY then
        local scale = ArrowUI.Scale()
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", ns.db.wayArrowX / scale, ns.db.wayArrowY / scale)
    else
        -- Never dragged: the next free place on the shared top shelf
        -- (UI/SharedWindow.lua), so it never starts on another piece.
        local sw = ns.SharedWindow
        local placed = sw and sw.ShelfPlace and sw.ShelfPlace(frame, "arrow.tradeskills", {
            free = function() return not (ns.db and ns.db.wayArrowX and ns.db.wayArrowY) end,
            place = function() ArrowUI:RestorePosition() end,
        })
        if not placed then
            frame:SetPoint("TOP", UIParent, "TOP", 0, -140 / ArrowUI.Scale())
        end
    end
    self:AvoidXPBar()
end

function ArrowUI:ResetPosition()
    ns.db.wayArrowX, ns.db.wayArrowY = nil, nil
    self:RestorePosition()
end

--------------------------------------------------------------------------------
-- Keeping up
--------------------------------------------------------------------------------

function ArrowUI:OnEnable()
    -- The dial's own OnUpdate stops while it is hidden, so a small driver
    -- wakes it once a second: leaving a dungeon, say. It does nothing while
    -- the arrow has no place.
    local driver = CreateFrame("Frame", nil, UIParent)
    driver.since = 0
    driver:SetScript("OnUpdate", function(selfDriver, elapsed)
        selfDriver.since = selfDriver.since + (elapsed or 0)
        if selfDriver.since < 1 then return end
        selfDriver.since = 0
        if ns.WayArrow.IsOn() and not (ArrowUI.frame and ArrowUI.frame:IsShown()) then
            ArrowUI:Refresh()
        end
    end)
    driver:Show()
    self.driver = driver

    self:Refresh()
    ns.RegisterEvent(self, "PLAYER_ENTERING_WORLD", function() ArrowUI:Refresh() end)
end
