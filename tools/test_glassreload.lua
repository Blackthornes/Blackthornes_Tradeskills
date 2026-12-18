-- Reloading from a click (UI/GlassLook.lua, FILE_VERSION 15), outside WoW.
-- The same file is in all five addons; keep it the same.
--
-- The game blocks ReloadUI from addon code, even from a click ("ADDON
-- BLOCKED: Reload()" on the one-time card's Try Glass). What must hold:
--   1. Nothing calls ReloadUI. A Reload button reloads through a secure
--      button that runs the game's own /reload, laid over it while the
--      mouse is on it.
--   2. Its click saves what the button saves first, and says nothing.
--   3. If the screen did not reload, or the secure button could not be
--      laid (a fight), the player is told to type /reload. Nobody is stuck.
--   4. In a fight nothing secure is laid or moved; a fight starting puts
--      it away.

local passed, failed = 0, 0
local function check(name, ok)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. name) end
end

local saved = {}
for _, name in ipairs({ "CreateFrame", "UIParent", "ReloadUI", "C_Timer", "InCombatLockdown",
    "GameTooltip", "DEFAULT_CHAT_FRAME" }) do saved[name] = rawget(_G, name) end

local frames = {}
local function Frame(kind, parent, template)
    local f = { kind = kind, parent = parent, template = template, shown = true, scripts = {},
        attributes = {}, points = {}, events = {}, rect = { 0, 0, 0, 0 }, scale = 1 }
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:SetShown(on) self.shown = on and true or false end
    function f:IsShown() return self.shown end
    function f:IsVisible()
        local at = self
        while at do
            if not at.shown then return false end
            at = at.parent
        end
        return true
    end
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:GetScript(name) return self.scripts[name] end
    function f:HookScript(name, fn)
        local old = self.scripts[name]
        self.scripts[name] = function(...)
            if old then old(...) end
            fn(...)
        end
    end
    function f:SetAttribute(key, value)
        if rawget(_G, "fighting") and self.template then error("blocked: SetAttribute in a fight") end
        self.attributes[key] = value
    end
    function f:GetAttribute(key) return self.attributes[key] end
    function f:RegisterEvent(event) self.events[event] = true end
    function f:UnregisterEvent(event) self.events[event] = nil end
    function f:RegisterForClicks(...) self.clicks = { ... } end
    function f:SetFrameStrata(s) self.strata = s end
    function f:SetFrameLevel(l) self.level = l end
    function f:ClearAllPoints() self.points = {} end
    function f:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function f:SetSize(w, h) self.width, self.height = w, h end
    function f:SetWidth(w) self.width = w end
    function f:SetHeight(h) self.height = h end
    function f:GetRect() return unpack(self.rect) end
    function f:GetEffectiveScale() return self.scale end
    function f:IsMouseOver() return self.mouseOver == true end
    function f:EnableMouse() end
    function f:SetClampedToScreen() end
    frames[#frames + 1] = f
    return f
end

local function Install()
    _G.fighting = false
    _G.UIParent = Frame("Frame")
    _G.CreateFrame = function(kind, _, parent, template)
        if _G.fighting and template then error("blocked: secure frame made in a fight") end
        return Frame(kind, parent, template)
    end
    _G.reloads = 0
    _G.ReloadUI = function()
        _G.reloads = _G.reloads + 1
        error("ADDON BLOCKED: Reload()")
    end
    _G.timers = {}
    _G.C_Timer = { After = function(wait, fn) _G.timers[#_G.timers + 1] = { wait = wait, fn = fn } end }
    _G.InCombatLockdown = function() return _G.fighting end
    _G.GameTooltip = { SetOwner = function() end, SetText = function(_, text) _G.tip = text end,
        Show = function() end, Hide = function() _G.tip = nil end }
end

local function RunTimers()
    local list = _G.timers
    _G.timers = {}
    for _, timer in ipairs(list) do timer.fn() end
end

local lines
local function Load()
    Install()
    lines = {}
    local looks = {}
    local ns = {
        L = setmetatable({}, { __index = function(_, key) return key end }),
        Print = function(text) lines[#lines + 1] = text end,
        db = { windowStyle = "titanforged" },
        SharedChoices = { LOOKS = { glass = true }, board = {},
            Look = function(_, kind) return looks[kind] end,
            SetLook = function(_, kind, value) looks[kind] = value end },
    }
    local chunk = assert(loadfile("UI/GlassLook.lua"))
    chunk("Blackthornes_Test", ns)
    return ns, ns.GlassLook, looks
end

-- A plain house button on screen at 100, 200, under the mouse.
local function Button(parent)
    local button = Frame("Button", parent or _G.UIParent)
    button.rect = { 100, 200, 120, 24 }
    button.clicked = 0
    button:SetScript("OnClick", function() button.clicked = button.clicked + 1 end)
    button:SetScript("OnEnter", function(self) self.lit = true end)
    button:SetScript("OnLeave", function(self) self.lit = false end)
    return button
end

local function Fire(frame, script, ...)
    local fn = frame.scripts[script]
    if fn then fn(frame, ...) end
end

-- The secure button the game would click: what Glass laid over `button`.
local function Laid()
    for _, f in ipairs(frames) do
        if f.template == "SecureActionButtonTemplate" and f.shown then return f end
    end
end

local function Click(secure)
    -- As the game does: PreClick, then the template's own click, which runs
    -- the macro. Here the macro does not reload the screen.
    Fire(secure, "PreClick", "LeftButton", false)
    Fire(secure, "PostClick", "LeftButton", false)
end

print("Try Glass on the one-time card")
do
    local ns, Glass, looks = Load()
    check("the file is version 16 or newer", Glass.FILE_VERSION >= 16)
    Glass.TryGlass()
    check("its own click never calls ReloadUI", _G.reloads == 0)
    check("it saves glass", ns.db.windowStyle == "glass" and looks.glass == "tried")
    check("and tells the player to type /reload", lines[1] == "Type /reload to finish.")
end

print("a Reload button with the mouse on it")
do
    local ns, Glass = Load()
    local button = Button()
    local saves = 0
    Glass.ReloadOn(button, function() saves = saves + 1 end)
    button.mouseOver = true
    Fire(button, "OnEnter")
    local secure = Laid()
    check("a secure button is laid over it", secure ~= nil)
    check("it runs the game's own /reload", secure and secure.attributes.type == "macro"
        and secure.attributes.macrotext == "/reload")
    check("it sits where the button is", secure and secure.points[1] and secure.points[1][4] == 100
        and secure.points[1][5] == 200 and secure.width == 120 and secure.height == 24)
    Fire(secure, "OnEnter")
    check("the button under it still lights", button.lit == true)
    Click(secure)
    check("the click saves first", saves == 1)
    check("and says nothing while the screen reloads", #lines == 0)
    check("ReloadUI is never called", _G.reloads == 0)
    RunTimers()
    check("if the screen did not reload, the player is told to type /reload", lines[1] == "Type /reload to finish.")
    check("the secure button is put away", Laid() == nil)
end

print("Glass.Reload from a plain click")
do
    local _, Glass = Load()
    Glass.Reload()
    check("tells the player to type /reload", lines[1] == "Type /reload to finish.")
    check("never calls ReloadUI", _G.reloads == 0)
end

print("in a fight")
do
    local _, Glass = Load()
    local button = Button()
    Glass.ReloadOn(button, function() end)
    _G.fighting = true
    button.mouseOver = true
    local ok = pcall(Fire, button, "OnEnter")
    check("hovering lays nothing and raises nothing", ok and Laid() == nil)
    _G.fighting = false
    Fire(button, "OnEnter")
    local secure = Laid()
    check("out of the fight it is laid", secure ~= nil)
    Fire(secure, "OnEvent", "PLAYER_REGEN_DISABLED")
    check("a fight starting puts it away", Laid() == nil)
end

print("the mouse moves off, or the button goes")
do
    local _, Glass = Load()
    local button = Button()
    Glass.ReloadOn(button, function() end)
    button.mouseOver = true
    Fire(button, "OnEnter")
    local secure = Laid()
    button.mouseOver = false
    Fire(secure, "OnUpdate", 0.01)
    check("off the button it is put away", Laid() == nil)
    button.mouseOver = true
    Fire(button, "OnEnter")
    secure = Laid()
    Fire(secure, "OnLeave")
    check("leaving it puts it away", Laid() == nil)
    check("and the button under it goes dark", button.lit == false)
    Fire(button, "OnEnter")
    secure = Laid()
    button:Hide()
    Fire(secure, "OnUpdate", 0.01)
    check("a hidden button takes it away", Laid() == nil)
end

print("a button that reloads only once armed")
do
    local _, Glass = Load()
    local button = Button()
    local armed = false
    Glass.ReloadOn(button, function() end, { ready = function() return armed end })
    button.mouseOver = true
    Fire(button, "OnEnter")
    check("not armed: nothing laid, its own click arms it", Laid() == nil)
    armed = true
    Glass.PlaceReload(button, function() end)
    check("armed under the mouse: laid at once", Laid() ~= nil)
    Glass.Unplace(button)
    check("disarmed: put away", Laid() == nil)
end

print("a click whose work puts the button away")
do
    local _, Glass = Load()
    local button = Button()
    Glass.ReloadOn(button, function() Glass.Unplace(button) end)
    button.mouseOver = true
    Fire(button, "OnEnter")
    local secure = Laid()
    check("only the left button reloads", secure and secure.clicks and secure.clicks[1] == "LeftButtonUp" and #secure.clicks == 1)
    Fire(secure, "PreClick", "LeftButton", false)
    check("it stays for its own /reload", Laid() == secure)
    local other = Button()
    Glass.ReloadOn(other, function() end)
    other.mouseOver = true
    button.mouseOver = false
    Glass.PlaceReload(other, function() end)
    RunTimers()
    check("the late line leaves another button's secure button be", Laid() == secure and secure.target == other)
end

print("the shared files never call ReloadUI")
do
    for _, path in ipairs({ "UI/GlassLook.lua", "UI/OneSettings.lua" }) do
        local file = io.open(path, "r")
        local text = file and file:read("*a") or ""
        if file then file:close() end
        local code = text:gsub("%-%-[^\n]*", "")
        check(path .. " has no ReloadUI call", not code:find("ReloadUI%s*%(") and not code:find("C_UI%.Reload"))
    end
end

for key in pairs(saved) do _G[key] = saved[key] end
_G.fighting, _G.reloads, _G.timers, _G.tip = nil, nil, nil, nil

print("")
print(string.format("%d passed, %d failed", passed, failed))
assert(failed == 0, "reload tests failed")
