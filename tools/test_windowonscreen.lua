-- The one Blackthornes window stays on the screen (UI/SharedWindow.lua),
-- outside WoW. The same test in all five Blackthornes addons.
--
-- A player saw the window hang off the bottom of the screen four times
-- (last on 2026-12-01, Farmer 1.40.1). Each fix before only capped the
-- height, so a window with a low saved top, or one an addon grew without
-- asking for the cap, still ran off the screen. What must hold:
--   1. Grown by an addon that never asks for the cap, it is capped anyway.
--   2. As tall as fits, but saved low on the screen, it moves up so its
--      bottom, rim and size grip are on screen; the saved place is kept.
--   3. The room left for the window takes in the rim, plate and grip.
--   4. Saved above the top or past a side, it comes back on screen.
--   5. A smaller screen or bigger UI scale fits it again.
--   6. Docked beside a game window low on the screen, it moves up.
--   7. While dragged nothing moves it; folded, only the size it opens to
--      is capped.

local NAMES = { "CreateFrame", "UIParent", "C_Timer", "time", "BlackthornesWindow",
    "UISpecialFrames", "GetCursorPosition", "GetTime", "MerchantFrame", "Enum" }
local saved = {}
for _, name in ipairs(NAMES) do saved[name] = _G[name] end

local SCREEN_W, SCREEN_H = 1920, 1080

-- Frames that keep real places: a TOPLEFT point on UIParent's BOTTOMLEFT
-- (the one way the window is placed) gives its left and top, and a size
-- change runs OnSizeChanged, as the game does.
local function Object()
    local o = { shown = false, scripts = {}, hooks = {}, scale = 1, width = 0, height = 0 }
    local function Run(self, name)
        if self.scripts[name] then self.scripts[name](self) end
        for _, fn in ipairs(self.hooks[name] or {}) do fn(self) end
    end
    o.Run = Run
    function o:Show()
        local was = self.shown
        self.shown = true
        if not was then Run(self, "OnShow") end
    end
    function o:Hide()
        local was = self.shown
        self.shown = false
        if was then Run(self, "OnHide") end
    end
    function o:IsShown() return self.shown end
    function o:SetScript(name, fn) self.scripts[name] = fn end
    function o:GetScript(name) return self.scripts[name] end
    function o:HookScript(name, fn)
        self.hooks[name] = self.hooks[name] or {}
        table.insert(self.hooks[name], fn)
    end
    function o:SetScale(scale) self.scale = scale end
    function o:GetScale() return self.scale end
    -- A window's own scale times the UI scale, as the game gives it.
    function o:GetEffectiveScale()
        if self == UIParent then return self.scale end
        return self.scale * ((UIParent and UIParent.scale) or 1)
    end
    function o:SetSize(w, h)
        local changed = w ~= self.width or h ~= self.height
        self.width, self.height = w, h
        if changed then Run(self, "OnSizeChanged") end
    end
    function o:SetWidth(w) self:SetSize(w, self.height) end
    function o:SetHeight(h) self:SetSize(self.width, h) end
    function o:GetWidth() return self.width end
    function o:GetHeight() return self.height end
    function o:ClearAllPoints() self.point = nil end
    function o:SetPoint(...) self.point = { ... } end
    function o:GetPoint() local p = rawget(self, "point"); if p then return unpack(p) end end
    function o:GetLeft()
        local p = rawget(self, "point")
        if p and p[1] == "TOPLEFT" and p[3] == "BOTTOMLEFT" then return p[4] end
        if p and p[1] == "CENTER" then return SCREEN_W / 2 + (p[4] or 0) - self.width / 2 end
        return rawget(self, "left")
    end
    function o:GetTop()
        local p = rawget(self, "point")
        if p and p[1] == "TOPLEFT" and p[3] == "BOTTOMLEFT" then return p[5] end
        if p and p[1] == "CENTER" then return SCREEN_H / 2 + (p[5] or 0) + self.height / 2 end
        return rawget(self, "top")
    end
    function o:GetRight() return rawget(self, "right") end
    function o:GetBottom()
        local top = self:GetTop()
        return top and top - self.height or nil
    end
    function o:RegisterEvent(event)
        self.registered = rawget(self, "registered") or {}
        self.registered[event] = true
    end
    function o:GetFrameLevel() return 1 end
    function o:IsMouseOver() return false end
    function o:CreateTexture() return Object() end
    function o:CreateFontString() return Object() end
    return setmetatable(o, { __index = function() return function() end end })
end

CreateFrame = function() return Object() end
UIParent = Object()
UIParent.width, UIParent.height, UIParent.shown = SCREEN_W, SCREEN_H, true
C_Timer = nil
UISpecialFrames = {}
time = function() return 1000 end
GetTime = function() return 50 end
BlackthornesWindow = nil

-- The gold rim reaches past the window's edges, the plate above most.
local REACH = { 10, 22, 36, 12 }
local ns = {
    Theme = {
        Unpack = function() return 0, 0, 0, 1 end,
        Fill = function() end,
        Border = function() end,
        CreateLabel = function() return Object() end,
    },
    Titanforged = {
        Dress = function() return {} end,
        Reach = function() return REACH[1], REACH[2], REACH[3], REACH[4] end,
    },
}
local chunk = assert(loadfile(lfs_cwd .. "/UI/SharedWindow.lua"))
chunk("Blackthornes_Test", ns)
local SW = ns.SharedWindow
assert(SW, "SharedWindow loads")

local db = {}
SW:Join({
    key = "alpha", order = 1, name = "alpha", icon = "icon",
    db = function() return db end,
    open = function() end,
    settings = function() end,
    host = { enter = function() end, leave = function() end },
})

-- The whole window, rim, plate and grip, inside the screen.
local function OnScreen(frame)
    local left, top = frame:GetLeft(), frame:GetTop()
    local l, r, t, b = SW.Reach(frame)
    return type(left) == "number" and type(top) == "number"
        and top + t <= SCREEN_H and top - frame:GetHeight() - b >= 0
        and left - l >= 0 and left + frame:GetWidth() + r <= SCREEN_W
end

db.oneWindowLeft, db.oneWindowTop = 300, 900
assert(SW.Open(), "opens")
local frame = BlackthornesWindow.frame
assert(frame and frame:IsShown(), "shown")
assert(frame.trim and frame.grip, "dressed, with its grip")
assert(OnScreen(frame), "opens on screen")

-- 3. The room takes in what reaches past the edges.
local l, r, t, b = SW.Reach(frame)
assert(t == REACH[3] and b >= SW.GRIP_ROOM, "the plate above and the grip below are counted")
assert(SW.Room(frame) <= SCREEN_H - t - b - 2 * SW.SCREEN_GAP, "the room leaves space for the rim, plate and grip")

-- 1. An addon grows it far past the screen and never asks for the cap.
frame:SetHeight(1600)
assert(frame:GetHeight() <= SW.Room(frame), "capped to the room, with no call from the addon")
assert(OnScreen(frame), "and all of it on screen")

-- 2. A height that fits, but a low saved top: Farmer's tab on 2026-12-01.
frame:SetHeight(SW.HEIGHT)
frame:ClearAllPoints()
frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 300, 500)
frame:SetHeight(SW.Room(frame))
assert(frame:GetHeight() == SW.Room(frame), "a height that fits is kept")
assert(OnScreen(frame), "it moves up so the bottom is on screen")
assert(db.oneWindowTop == 900, "the saved place is left as it was")

-- A page that only grows it a little, low on the screen.
frame:SetHeight(SW.HEIGHT)
frame:ClearAllPoints()
frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 300, SW.HEIGHT + 40)
frame:SetHeight(SW.HEIGHT + 200)
assert(OnScreen(frame), "a little taller, low down, and still on screen")

-- 4. Saved above the top, or past either side.
frame:SetHeight(SW.HEIGHT)
frame:ClearAllPoints()
frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 300, SCREEN_H + 200)
SW.Fit(frame)
assert(OnScreen(frame), "back down from above the top")
frame:ClearAllPoints()
frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", SCREEN_W - 50, 800)
SW.Fit(frame)
assert(OnScreen(frame), "back in from past the right side")
frame:ClearAllPoints()
frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", -400, 800)
SW.Fit(frame)
assert(OnScreen(frame), "back in from past the left side")

-- Opening again from a low saved spot.
SW.Close()
db.oneWindowLeft, db.oneWindowTop = 300, 200
assert(SW.Open(), "opens again")
assert(OnScreen(frame), "opens on screen from a low saved spot")
frame:SetHeight(SW.HEIGHT + 300)
assert(OnScreen(frame), "and stays on screen as a page grows it")

-- 5. A smaller screen, then a bigger UI scale.
local heard = rawget(SW.events, "registered") or {}
assert(heard.DISPLAY_SIZE_CHANGED and heard.UI_SCALE_CHANGED, "it listens for the screen and the UI scale")
SCREEN_H = 720
UIParent.height = SCREEN_H
SW.events:GetScript("OnEvent")(SW.events, "DISPLAY_SIZE_CHANGED")
assert(frame:GetHeight() <= SW.Room(frame) and OnScreen(frame), "fits a smaller screen")
SCREEN_H = 1080
UIParent.height = SCREEN_H
frame:SetHeight(1000)
UIParent.scale = 1.5
SCREEN_W, SCREEN_H = 1920 / 1.5, 1080 / 1.5
UIParent.width, UIParent.height = SCREEN_W, SCREEN_H
SW.events:GetScript("OnEvent")(SW.events, "UI_SCALE_CHANGED")
assert(frame:GetHeight() <= SW.Room(frame) and OnScreen(frame), "fits a bigger UI scale")
UIParent.scale = 1
SCREEN_W, SCREEN_H = 1920, 1080
UIParent.width, UIParent.height = SCREEN_W, SCREEN_H

-- 7. While dragged, nothing moves it; folded, the size it opens to is capped.
frame:SetHeight(SW.HEIGHT)
frame.scripts.OnDragStart(frame)
frame:ClearAllPoints()
frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 300, 100)
frame:SetHeight(SW.HEIGHT + 10)
assert(frame:GetTop() == 100, "not moved while the player drags it")
frame.scripts.OnDragStop(frame)
SW.Fit(frame)
assert(OnScreen(frame), "on screen once let go")
rawset(frame, "blackthornesFold", { folded = true, width = 900, full = 5000 })
SW.Fit(frame)
assert(frame.blackthornesFold.full <= SW.Room(frame), "folded, it opens back no taller than the room")
rawset(frame, "blackthornesFold", nil)

-- 6. Docked beside a vendor window low on the screen.
MerchantFrame = Object()
MerchantFrame.shown = true
MerchantFrame.left, MerchantFrame.right, MerchantFrame.top = 20, 400, 300
frame:SetHeight(SW.HEIGHT + 200)
SW.Arrived("vendor")
assert(SW.Docked(), "docks at the vendor")
assert(OnScreen(frame), "docked low, it moves up onto the screen")
SW.Dock(true)
assert(OnScreen(frame), "placed beside it again, still on screen")
SW.Left("vendor")
assert(not SW.Docked() and OnScreen(frame), "undocked, back on screen")

for _, name in ipairs(NAMES) do _G[name] = saved[name] end
print("test_windowonscreen: ok")
