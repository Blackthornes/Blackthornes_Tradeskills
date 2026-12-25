-- Tradeskills' tabs in the one Blackthornes window (UI/Main.lua's TSTabs,
-- the owner said build it, 2026-10-30).
--
-- What must hold:
--   1. On unless unticked; unticked, the window opens in its own place.
--   2. Ticked, opening Tradeskills opens the one window on it, with the
--      window laid into its area, bare of its own grip.
--   3. Settings and the other tabs open in the same area.
--   Swapping addons on the rail keeps the one window up.
--   4. Closing the one window gives the window back its own place.
--   5. "One Window:" on the General page writes every save.
--   6. Docked at the auction house, the drawer is the Auction House tab,
--      with only the tabs that help there, Settings last; leaving gives
--      the drawer and the usual tabs back.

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
C_Timer = { After = noop }
UISpecialFrames = {}
tinsert = table.insert
GetTime = function() return 0 end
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
Load("/UI/Main.lua")

local UI, Tabs, SW = ns.UI, ns.TSTabs, ns.SharedWindow
local panel = { into = 0, outOf = 0, attach = 0 }
ns.PostPanel = {
    Reflow = noop,
    IntoOne = function(_, container) panel.into = panel.into + 1; panel.container = container end,
    OutOfOne = function() panel.outOf = panel.outOf + 1 end,
    Attach = function() panel.attach = panel.attach + 1 end,
}
for index, key in ipairs({ "profit", "queue", "gather", "disenchanting", "levelup", "deals",
        "prices", "sales", "characters" }) do
    UI:RegisterTab({ key = key, text = key, order = index, build = noop })
end
UI:RegisterTab({ key = "settings", text = "Settings", order = 99, opensWindow = noop })

ns.SharedMinimap = { Join = noop }
UI.minimapButton = {}
UI:JoinSharedMinimap()
local hub = _G.BlackthornesWindow

local passed, failed = 0, 0
local function check(label, ok)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-60s %s", label, ok and "ok" or "WRONG"))
end

print("")
check("Tradeskills joins with its tabs", hub.entries.tradeskills and hub.entries.tradeskills.host == Tabs.host)
check("the one window is Tradeskills' own copy", Tabs.One() == SW)

print("1. off")
ns.db.oneWindow = nil
check("on unless unticked", SW.On())
ns.db.oneWindow = false
UI:Show()
check("off: the window opens by itself", UI.window:IsShown() and Tabs.area == nil)
UI:Hide()

print("2. on")
SW.SetOn(true)
UI:Show()
local area = hub.frame and hub.frame.area
check("on: the one window opens", hub.frame and hub.frame:IsShown())
check("on Tradeskills", hub.current == hub.entries.tradeskills and ns.db.oneWindowPick == "tradeskills")
check("the window is in it", Tabs.area ~= nil and UI.window:GetParent() == area and UI.window:IsShown())
check("without its own size grip", UI.sizeGrip == nil or not UI.sizeGrip:IsShown())

print("3. tabs")
local before = UI.activeTab
UI:SelectTab("settings")
check("the Settings tab opens its own window; the tab showing stays", UI.activeTab == before
    and UI.activeTab ~= "settings" and UI.window:GetParent() == area)
UI:SelectTab("profit")
check("back on Profit, still in the one window", UI.activeTab == "profit" and hub.frame:IsShown()
    and Tabs.area ~= nil)

-- A window built for the first time hides itself before it is laid in
-- (a player's report, 2026-10-30: picking another addon on the rail once
-- turned the one window into that addon's own window).
local fresh = { GetParent = function() return UIParent end }
Tabs:Closed(fresh)
check("a window not yet laid in hiding keeps the one window", hub.frame:IsShown() and Tabs.area ~= nil)

-- Swapping to another addon on the rail hands Tradeskills' window back
-- without closing the one window.
local entered, left = 0, 0
SW:Join({ key = "butler", order = 5, name = "Butler", db = function() return {} end,
    host = { enter = function() entered = entered + 1 end, leave = function() left = left + 1 end } })
SW.Pick("butler")
check("swapping keeps the one window up", hub.frame:IsShown() and hub.current == hub.entries.butler)
check("the other addon moved in", entered == 1)
check("Tradeskills went home, hidden", Tabs.area == nil and UI.window:GetParent() == UIParent
    and not UI.window:IsShown())
SW.Pick("tradeskills")
check("back on Tradeskills in the same window", hub.frame:IsShown()
    and hub.current == hub.entries.tradeskills and Tabs.area ~= nil and left == 1)
hub.entries.butler = nil

print("4. closing")
hub.frame:Hide()
check("closing it lets Tradeskills go", Tabs.area == nil and hub.current == nil)
check("the window is back on its own", UI.window:GetParent() == UIParent and not UI.window:IsShown())
check("with its grip", UI.sizeGrip == nil or UI.sizeGrip:IsShown())

print("5. the setting")
local other = {}
SW:Join({ key = "pets", order = 3, name = "Pets", db = function() return other end })
Tabs:SetOneWindow(false)
check("unticked in every save", ns.db.oneWindow == false and other.oneWindow == false)
UI:Show()
check("opens on its own again", Tabs.area == nil and UI.window:GetParent() == UIParent)
UI:Hide()
Tabs:SetOneWindow(true)
check("ticked again in every save", ns.db.oneWindow == true and other.oneWindow == true)

print("6. at the auction house")
local function Keys(strip)
    local keys = {}
    for _, button in ipairs(strip.tabs) do keys[#keys + 1] = button.key end
    return table.concat(keys, ",")
end
UI:Show()
UI:SelectTab("queue")
_G.AuctionHouseFrame = Region()
_G.AuctionHouseFrame.GetRight = function() return 600 end
_G.AuctionHouseFrame.GetTop = function() return 650 end
hub.place = "auction"
Tabs:AtAuctionHouse()
check("docks beside the auction house", SW.Docked())
check("on the Auction House tab", Tabs.atAuction and UI.activeTab == "auctionhouse")
check("the drawer is laid in the tab", panel.into == 1 and panel.container == UI.ahContainer
    and UI.ahContainer:IsShown())
check("its own row of tabs shows", UI.ahTabStrip:IsShown() and not UI.tabStrip:IsShown())
-- Every tab stays a click away at the auction house (a player's report,
-- 2026-11-17: Sales was missing there). The ones that help there first.
check("the tabs that help first, then every other, Settings last",
    Keys(UI.ahTabStrip) == "auctionhouse,prices,profit,queue,disenchanting,deals,gather,levelup,sales,characters,settings")
check("never kept as the tab to open on", ns.db.lastTab == "queue")
UI:SelectTab("prices")
check("another tab there", UI.activeTab == "prices" and UI.ahTabStrip.selected == "prices"
    and not UI.ahContainer:IsShown())
UI:SelectTab("auctionhouse")
SW.Left("auction")
check("leaving hands the drawer back", not Tabs.atAuction and panel.outOf == 1)
check("the usual tabs come back", UI.tabStrip:IsShown() and not UI.ahTabStrip:IsShown())
check("on the tab picked before", UI.activeTab == "queue" and UI.tabStrip.selected == "queue")
_G.AuctionHouseFrame = nil

print("7. at the profession window and the mailbox")
local craft = { into = 0, outOf = 0, back = 0 }
ns.CraftPanel = {
    IntoOne = function(_, container) craft.into = craft.into + 1; craft.container = container end,
    OutOfOne = function() craft.outOf = craft.outOf + 1 end,
    BackBeside = function() craft.back = craft.back + 1 end,
}
local mail = { into = 0, work = false }
ns.QueueMailPanel = {
    HasWork = function() return mail.work end,
    IntoOne = function() mail.into = mail.into + 1 end,
    OutOfOne = noop, BackBeside = noop,
}
UI:SelectTab("queue")
_G.ProfessionsFrame = Region()
_G.ProfessionsFrame.GetRight = function() return 600 end
_G.ProfessionsFrame.GetTop = function() return 650 end
hub.place = "profession"
Tabs:AtDock("profession")
check("docks beside the profession window", SW.Docked())
check("on the Crafting tab", Tabs.atDock == "profession" and UI.activeTab == "crafting")
check("the craft pane is laid in the tab", craft.into == 1
    and craft.container == UI.dockContainers.profession and UI.dockContainers.profession:IsShown())
check("its own row of tabs shows", UI.dockStrips.profession:IsShown() and not UI.tabStrip:IsShown())
-- Favors and Writs and Sales were missing here, so with the auction house
-- and the profession window both open neither could be reached (a player's
-- report, 2026-11-17).
check("Crafting first, then every tab, Settings last", Keys(UI.dockStrips.profession)
    == "crafting,queue,profit,prices,gather,disenchanting,levelup,deals,sales,characters,settings")
check("never kept as the tab to open on", ns.db.lastTab == "queue")
check("opened only once a visit", Tabs.dockOpened.profession == true)
local function HasTab(strip, key)
    for _, button in ipairs(strip.tabs) do if button.key == key then return true end end
    return false
end
UI:SelectTab("deals")
check("Favors and Writs opens there", UI.activeTab == "deals"
    and HasTab(UI.dockStrips.profession, "deals") and UI.dockStrips.profession:IsShown())
UI:SelectTab("sales")
check("Sales opens there", UI.activeTab == "sales" and HasTab(UI.dockStrips.profession, "sales"))
UI:SelectTab("crafting")
SW.Left("profession")
check("leaving hands the pane back", Tabs.atDock == nil and craft.outOf == 1 and craft.back == 1)
check("the usual tabs come back", UI.tabStrip:IsShown() and UI.activeTab == "queue")
Tabs:DockClosed("profession")
check("a new visit opens it again", Tabs.dockOpened.profession == nil)
_G.ProfessionsFrame = nil

_G.MailFrame = Region()
_G.MailFrame.GetRight = function() return 600 end
_G.MailFrame.GetTop = function() return 650 end
hub.place = "mail"
pcall(SW.Dock)
Tabs:SettleDock()
check("nothing to mail: no Mail tab", Tabs.atDock == nil and mail.into == 0)
mail.work = true
Tabs:SettleDock()
check("something to mail: the Mail tab", Tabs.atDock == "mail" and UI.activeTab == "mail" and mail.into == 1)
mail.work = false
Tabs:SettleDock()
check("all sent: back to the tab before", Tabs.atDock == nil and UI.activeTab == "queue")
_G.MailFrame = nil

print("8. Small Craft Queue: ticked")
-- A player asked (2026-11-17) for only the small craft queue at the
-- profession window while the one window stays on everywhere else.
pcall(SW.Close)
Tabs:SettleDock()
Tabs:DockClosed("profession")
settings.craftPaneBeside = true
_G.ProfessionsFrame = Region()
_G.ProfessionsFrame.GetRight = function() return 600 end
_G.ProfessionsFrame.GetTop = function() return 650 end
hub.place = "profession"
local intoBefore = craft.into
local took = Tabs:AtDock("profession")
check("the one window stays shut", not (hub.frame and hub.frame:IsShown()))
check("the small pane opens beside the window", took == false and craft.into == intoBefore)
check("the one window is still on", SW.On())
pcall(SW.Open, "tradeskills")
Tabs:AtDock("profession")
check("opened by hand, the pane moves into it as before", Tabs.atDock == "profession"
    and craft.into == intoBefore + 1)
pcall(SW.Close)
Tabs:SettleDock()
Tabs:DockClosed("profession")
settings.craftPaneBeside = nil
_G.ProfessionsFrame = nil

-- How Tradeskills opens in each place (ts-improve-2, the owner said build
-- it, 2026-11-26): Full Window, Slim Panel, Round Button or Stay Closed.
local function Reset()
    pcall(SW.Close)
    Tabs:SettleDock()
    Tabs:DockClosed("profession")
    Tabs:DockClosed("mail")
    Tabs.ahOpened = false
    UI.ahAsked = false
    UI.openedFor = nil
    hub.place = nil
end
local folded = {}
local keptFold, keptTimer = ns.FoldWindow, C_Timer
ns.FoldWindow = { Fold = function(_, frame) folded[#folded + 1] = frame; return true end, Unfold = noop,
    IsFolded = function() return false end }
C_Timer = { After = function(_, fn) fn() end }

print("9. the defaults stay as before")
Reset()
check("auction house: the full window", UI.WindowAt("auction") == "full")
check("profession: the full window", UI.WindowAt("profession") == "full")
check("mailbox: the slim list beside it", UI.WindowAt("mail") == "slim")
settings.windowAtAuction, settings.windowAtProfession, settings.windowAtMail = "auto", "auto", "auto"
check("auto reads the same", UI.WindowAt("auction") == "full" and UI.WindowAt("profession") == "full"
    and UI.WindowAt("mail") == "slim")
settings.openAtAuction, settings.openAtProfessions = false, false
check("Open By Itself unticked reads as Stay Closed", UI.WindowAt("auction") == "closed"
    and UI.WindowAt("profession") == "closed" and not UI.OpensAtAuction())
settings.openAtAuction, settings.openAtProfessions = nil, nil
settings.craftPaneBeside = true
check("Small Craft Queue ticked reads as Slim Panel", UI.WindowAt("profession") == "slim")
settings.craftPaneBeside = nil
SW.SetOn(false)
check("One Window off: the slim panel", UI.WindowAt("auction") == "slim" and UI.WindowAt("profession") == "slim")
SW.SetOn(true)
check("an older setting is never written", settings.openAtAuction == nil and settings.craftPaneBeside == nil)

print("10. Slim Panel at the auction house")
settings.windowAtAuction = "slim"
_G.AuctionHouseFrame = Region()
_G.AuctionHouseFrame.GetRight = function() return 600 end
_G.AuctionHouseFrame.GetTop = function() return 650 end
hub.place = "auction"
local intoBefore = panel.into
check("the one window stays shut", Tabs:AtAuctionHouse() == false and not (hub.frame and hub.frame:IsShown()))
check("the drawer stays beside the auction house", panel.into == intoBefore)
UI:OpenFullHere()
check("Full Window opens the one window there", hub.frame:IsShown() and SW.Docked())
check("the drawer moves into its Auction House tab", Tabs.atAuction and panel.into == intoBefore + 1)
SW.Left("auction")
Reset()
settings.windowAtAuction = "button"
hub.place = "auction"
folded = {}
Tabs:AtAuctionHouse()
check("Round Button: opens, then folds", hub.frame:IsShown() and folded[1] == hub.frame)
SW.Left("auction")
Reset()
settings.windowAtAuction = "closed"
hub.place = "auction"
check("Stay Closed: nothing comes up", not UI.AuctionWanted() and not (hub.frame and hub.frame:IsShown()))
settings.windowAtAuction = nil
_G.AuctionHouseFrame = nil

print("11. at the profession window")
_G.ProfessionsFrame = Region()
_G.ProfessionsFrame.GetRight = function() return 600 end
_G.ProfessionsFrame.GetTop = function() return 650 end
Reset()
settings.windowAtProfession = "button"
hub.place = "profession"
folded = {}
Tabs:AtDock("profession")
check("Round Button: the one window opens folded", hub.frame:IsShown() and folded[1] == hub.frame)
Reset()
settings.windowAtProfession = "slim"
settings.craftPaneBeside = nil
hub.place = "profession"
check("Slim Panel: the pane stays beside it", Tabs:AtDock("profession") == false
    and not hub.frame:IsShown())
Reset()
settings.windowAtProfession = "full"
settings.craftPaneBeside = true
hub.place = "profession"
Tabs:AtDock("profession")
check("a pick beats Small Craft Queue", hub.frame:IsShown() and Tabs.atDock == "profession")
Reset()
settings.windowAtProfession, settings.craftPaneBeside = nil, nil
_G.ProfessionsFrame = nil

print("12. at the mailbox")
_G.MailFrame = Region()
_G.MailFrame.GetRight = function() return 600 end
_G.MailFrame.GetTop = function() return 650 end
Reset()
hub.place = "mail"
UI:ArrivedAt("mail")
check("as before: the one window stays shut", not (hub.frame and hub.frame:IsShown()))
settings.windowAtMail = "full"
UI:ArrivedAt("mail")
check("Full Window: the one window opens there", hub.frame:IsShown() and SW.Docked())
Reset()
SW.SetOn(false)
settings.windowAtAuction = "full"
UI:ArrivedAt("auction")
check("One Window off, Full Window: Tradeskills' own window", UI.window:IsShown()
    and Tabs.area == nil and UI.openedFor == "auction")
UI:CloseWithShop("auction")
check("it closes with the auction house", not UI.window:IsShown())
settings.windowAtAuction = "slim"
UI:ArrivedAt("auction")
check("One Window off, Slim Panel: it stays shut", not UI.window:IsShown())
SW.SetOn(true)
settings.windowAtAuction, settings.windowAtMail = nil, nil
_G.MailFrame = nil
Reset()
ns.FoldWindow, C_Timer = keptFold, keptTimer

SW.SetOn(false)
_G.BlackthornesWindow = nil
for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print(string.format("\n%d passed, %d failed", passed, failed))
assert(failed == 0, "one window checks failed")
