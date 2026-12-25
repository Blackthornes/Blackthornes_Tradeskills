-- Opening a profession window hitched (the owner's report, 2026-12-03).
-- The one window came up on the tab used last (Disenchanting), which priced
-- every deal in full, and the Crafting tab took over a frame later, hiding
-- it unseen. Closing the profession window built that tab again for a
-- window already out of sight. And the craft pane worked out every row
-- three times in half a second (CraftPanel:RefreshKept, tested below).
--
-- What must hold:
--   1. Opened for the profession window, the tab used last is never drawn:
--      Crafting takes over and only Crafting is drawn.
--   2. At the mailbox with nothing to mail, the tab used last is drawn once,
--      once the window has docked.
--   3. A tab picked while the window is out of sight is drawn when it shows,
--      once.
--   4. Docking never comes: the tab is drawn anyway, a moment later.
--   5. The craft pane works out its rows once for an open, not three times,
--      and again when something they rest on moved.
--   6. Opened again on the same profession, the rows it showed stay up and
--      fresh ones are worked out over frames, none in the opening frame.

local GLOBALS = { "ProfessionsFrame", "MailFrame", "CreateFrame", "UIParent", "GameTooltip", "GetCursorPosition", "C_Timer",
    "UISpecialFrames", "tinsert", "GetTime", "time" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

local SCREEN_W, SCREEN_H = 1280, 720

-- Frames that remember their parent, size, scale, points and scripts.
local function Region(parent)
    local region = { parent = parent, shown = true, width = 0, height = 0, scale = 1,
        points = {}, scripts = {}, frameLevel = 1 }

    region.SetParent = function(self, p) self.parent = p end
    region.GetParent = function(self) return self.parent end
    region.SetSize = function(self, w, h) self.width, self.height = w, h end
    region.SetWidth = function(self, w) self.width = w end
    region.SetHeight = function(self, h) self.height = h end
    region.GetWidth = function(self) return self.width end
    region.GetHeight = function(self) return self.height end
    region.SetScale = function(self, s) self.scale = s end
    region.GetScale = function(self) return self.scale end
    region.GetEffectiveScale = function(self) return self.scale end
    region.SetPoint = function(self, point, relativeTo, relativePoint, x, y)
        if type(relativeTo) ~= "table" then
            relativeTo, relativePoint, x, y = self.parent, point, relativeTo, relativePoint
        end
        self.points = { { point, relativeTo, relativePoint, x or 0, y or 0 } }
    end
    region.SetAllPoints = function(self, other) self.points = { { "ALL", other } } end
    region.ClearAllPoints = function(self) self.points = {} end
    region.GetPoint = function(self)
        local p = self.points[1]
        if not p then return nil end
        return p[1], p[2], p[3], p[4], p[5]
    end
    region.Show = function(self) self.shown = true end
    region.Hide = function(self)
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    region.SetShown = function(self, on) if on then self:Show() else self:Hide() end end
    region.IsShown = function(self) return self.shown end
    region.SetScript = function(self, name, fn) self.scripts[name] = fn end
    region.GetScript = function(self, name) return self.scripts[name] end
    region.HookScript = function(self, name, fn)
        local before = self.scripts[name]
        self.scripts[name] = function(...)
            if before then before(...) end
            fn(...)
        end
    end
    region.GetRegions = function() end
    region.GetFrameLevel = function(self) return self.frameLevel end
    region.SetFrameLevel = function(self, level) self.frameLevel = level end
    region.CreateTexture = function(self) return Region(self) end
    region.CreateFontString = function(self) return Region(self) end
    region.GetStringWidth = function() return 40 end
    region.GetUnboundedStringWidth = function() return 40 end
    region.GetStringHeight = function() return 12 end

    return setmetatable(region, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return noop end
    end })
end

CreateFrame = function(_, _, parent) return Region(parent) end
UIParent = Region()
UIParent.width, UIParent.height = SCREEN_W, SCREEN_H
GameTooltip = Region()
GetCursorPosition = function() return 0, 0 end
-- Timers wait for the test to run them, as the game's wait a frame.
local timers = {}
local now = 0
C_Timer = { After = function(delay, fn) timers[#timers + 1] = { at = now + (delay or 0), fn = fn } end }
local function Wait(seconds)
    local stop = now + seconds
    while now < stop do
        now = now + 0.05
        local due, keep = {}, {}
        for _, t in ipairs(timers) do if t.at <= now then due[#due + 1] = t else keep[#keep + 1] = t end end
        timers = keep
        for _, t in ipairs(due) do t.fn() end
    end
end
UISpecialFrames = {}
tinsert = table.insert
GetTime = function() return now end
time = os.time

local settings = {}
local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = ns[name] or {}; ns[name] = m; return m end
ns.RegisterCommand = noop
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop
ns.db = { global = {}, settings = settings }
ns.Config = {
    DEFAULTS = { settings = { windowScale = 1 } },
    Get = function(_, key) return settings[key] end,
    Set = function(_, key, value) settings[key] = value end,
}
ns.Scanner = { isAuctionHouseOpen = false, CanFullScan = function() return true end,
    StartFullScan = noop }
ns.Prices = { Count = function() return 0 end, GetLastScan = noop }
ns.Recipes = { Count = function() return 0 end }
ns.VersionLabel = function() return "v1.4.0" end

local function Load(path)
    assert(loadfile(lfs_cwd .. path))("Blackthornes_TS", ns)
end

_G.BlackthornesWindow = nil
Load("/Core/Util.lua")
Load("/UI/Theme.lua")
Load("/UI/Widgets.lua")
Load("/UI/SharedWindow.lua")
ns.Queue = { Keeping = function(_, draw, ...) return draw(...) end }
Load("/UI/Main.lua")


local UI, Tabs, SW = ns.UI, ns.TSTabs, ns.SharedWindow
ns.PostPanel = { Reflow = noop, IntoOne = noop, OutOfOne = noop, Attach = noop }
local drawn = {}
local function Drawer(key) return function() drawn[key] = (drawn[key] or 0) + 1 end end
for index, key in ipairs({ "profit", "queue", "disenchanting", "prices", "settings" }) do
    UI:RegisterTab({ key = key, text = key, order = index, build = noop, refresh = Drawer(key) })
end
ns.SharedMinimap = { Join = noop }
UI.minimapButton = {}
UI:JoinSharedMinimap()
local hub = _G.BlackthornesWindow
SW.SetOn(true)

local craft = { into = 0 }
ns.CraftPanel = {
    IntoOne = function() craft.into = craft.into + 1 end,
    OutOfOne = noop, BackBeside = noop,
}
local mail = { work = false }
ns.QueueMailPanel = { HasWork = function() return mail.work end, IntoOne = noop, OutOfOne = noop, BackBeside = noop }

local passed, failed = 0, 0
local function check(label, ok)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-62s %s", label, ok and "ok" or "WRONG"))
end
local function Clear() for key in pairs(drawn) do drawn[key] = nil end end
local function Reset()
    pcall(SW.Close)
    Wait(1.5)
    Tabs:SettleDock()
    Tabs:DockClosed("profession")
    Tabs:DockClosed("mail")
    UI.openedFor = nil
    hub.place = nil
    Clear()
end

-- The Crafting tab draws through the pane; count it as drawn there.
UI:Build()

print("")
print("1. opened for the profession window")
ns.db.lastTab = "disenchanting"
Reset()
_G.ProfessionsFrame = Region()
_G.ProfessionsFrame.GetRight = function() return 600 end
_G.ProfessionsFrame.GetLeft = function() return 100 end
_G.ProfessionsFrame.GetTop = function() return 650 end
hub.place = "profession"
Tabs:AtDock("profession")
Wait(1.5)
check("the one window opens on Crafting", hub.frame:IsShown() and UI.activeTab == "crafting")
check("the craft pane moves in", craft.into >= 1)
check("the tab used last is never drawn", (drawn.disenchanting or 0) == 0)
check("it stays the tab to open on next time", ns.db.lastTab == "disenchanting")

print("2. closing the profession window with Escape")
Clear()
pcall(SW.Close)
SW.Left("profession")
Tabs:SettleDock()
Wait(1.5)
check("the tabs go back to the one used last", UI.activeTab == "disenchanting")
check("nothing is drawn for a window out of sight", (drawn.disenchanting or 0) == 0)
Tabs:DockClosed("profession")
_G.ProfessionsFrame = nil

print("3. at the mailbox with nothing to mail")
Reset()
_G.MailFrame = Region()
_G.MailFrame.GetRight = function() return 600 end
_G.MailFrame.GetLeft = function() return 100 end
_G.MailFrame.GetTop = function() return 650 end
hub.place = "mail"
UI.openedFor = "mail"
Tabs:Arriving("mail")
pcall(SW.Open, "tradeskills")
pcall(SW.Dock)
Tabs:Settle()
Wait(1.5)
check("no Mail tab, the tab used last stays", UI.activeTab == "disenchanting")
check("drawn once the window docked, once", drawn.disenchanting == 1)
_G.MailFrame = nil

print("4. picked out of sight")
Reset()
UI:Show()
Wait(0.2)
Clear()
UI.window:Hide()
UI:SelectTab("prices")
check("not drawn while out of sight", (drawn.prices or 0) == 0)
UI.window:Show()
local onShow = UI.window:GetScript("OnShow")
if onShow then onShow(UI.window) end
Wait(0.2)
check("drawn when it shows, once", drawn.prices == 1)
UI:SelectTab("profit")
check("a tab picked in sight draws at once", drawn.profit == 1)

print("5. docking never comes")
Clear()
Tabs:Arriving("profession")
UI:SelectTab("queue")
check("held a moment", (drawn.queue or 0) == 0)
Wait(Tabs.ARRIVAL_WAIT + 0.3)
check("drawn anyway, once", drawn.queue == 1)
Reset()
SW.SetOn(false)
_G.BlackthornesWindow = nil

-- The craft pane, alone: how many times it works out every row.
print("6. the craft pane works out its rows once for an open")
local cns = { Theme = { SetHalo = noop }, Widgets = {}, Util = {} }
cns.NewModule = function(name) local m = {}; cns[name] = m; return m end
assert(loadfile(lfs_cwd .. "/UI/CraftPanel.lua"))("Blackthornes_TS", cns)
local CP = cns.CraftPanel
cns.Recipes = { windowGeneration = 1, Count = function() return 272 end }
cns.Prices = { changes = 1 }
cns.Queue = { version = 1 }
cns.Inventory = { changes = 1 }
cns.Crafting = { isTradeSkillOpen = true }

local worked, sliced = 0, 0
local ORDER = "profit|cooking"
CP.frame = Region()
CP.list = { SetData = function(self, rows) self.rows = rows end }
CP.empty = Region()
CP.Build = function(self) return self.frame end
CP.GetRows = function() worked = worked + 1; return { { recipeID = 1 }, { recipeID = 2 } } end
CP.BeginRefresh = function(self)
    if not self.frame:IsShown() then return nil end
    self.orderKey = ORDER
    return { sortBy = "profit" }
end
CP.RefreshInSlices = function() sliced = sliced + 1 end
for _, name in ipairs({ "MouseOver", "UpdateIgnoredLabel", "UpdateCraftButton", "UpdateClearButton",
    "RefreshQueued", "UpdateSummary", "WatchTabSize", "LayOutInOne", "ApplyBody", "Reflow" }) do
    CP[name] = noop
end

CP.frame:Show()
CP:Refresh()
check("the open works the rows out", worked == 1)
CP:IntoOne(Region())
check("moving into the one window shows the same rows", worked == 1 and #CP.list.rows == 2)
now = now + 0.5
CP:Attach()
check("looked at again a moment later: the same rows", worked == 1)
cns.Prices.changes = 2
CP:RefreshKept()
check("a price moved: worked out again", worked == 2)
now = now + CP.KEEP_ROWS_FOR + 1
CP:RefreshKept()
check("rows from a while ago: worked out again", worked == 3)

print("7. opened again on the same profession")
CP.frame:Hide()
cns.Recipes.windowGeneration = 3
CP.frame:Show()
local before = worked
CP:RefreshOnOpen()
check("the rows shown last time stay up", worked == before and #CP.list.rows == 2)
check("fresh ones are worked out over frames", sliced == 1)
CP.slicing = {}
CP:RefreshKept()
check("while they are, the pane moving in keeps what is up", worked == before)
CP.slicing = nil
ORDER = "profit|tailoring"
CP.frame:Hide()
CP.frame:Show()
CP:RefreshOnOpen()
check("another profession is worked out at once", worked == before + 1)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print(string.format("\n%d passed, %d failed", passed, failed))
assert(failed == 0, "profession open checks failed")
