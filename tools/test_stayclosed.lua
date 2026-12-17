-- "At The Auction House:", "At A Profession:" and "At The Mailbox:" set to
-- Stay Closed (a player's report, 2026-12-10): with "Open By Itself At:"
-- Vendors on as well, Tradeskills still came up by itself at the auction
-- house, and its drawer with it. Vendors opened it at the auction house
-- too (UI:OpenWithShop). Now Stay Closed holds at all three places, and
-- Vendors still opens it at a vendor.

local GLOBALS = { "CreateFrame", "UIParent", "C_Timer", "Minimap", "GetTime", "time" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end
local function NewFrame()
    return setmetatable({}, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end
CreateFrame = function() return NewFrame() end
UIParent = NewFrame()
Minimap = nil
GetTime = function() return 0 end
time = function() return 100000 end

local later = {}
C_Timer = {
    After = function(_, fn) later[#later + 1] = fn end,
    NewTicker = function() return { Cancel = noop } end,
}
local function RunLater()
    while #later > 0 do
        local due = later
        later = {}
        for _, fn in ipairs(due) do fn() end
    end
end

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

local handlers = {}
ns.RegisterEvent = function(owner, event, fn)
    handlers[event] = handlers[event] or {}
    handlers[event][#handlers[event] + 1] = { owner = owner, fn = fn }
    return true
end
local function Fire(event, ...)
    for _, entry in ipairs(handlers[event] or {}) do entry.fn(entry.owner, event, ...) end
end

local settings = {}
ns.Config = {
    Get = function(_, key) return settings[key] end,
    Set = function(_, key, value) settings[key] = value end,
}
ns.db = {}
ns.Scanner = { isAuctionHouseOpen = false }
ns.Theme, ns.Widgets = {}, {}
ns.PostPanel = { Refresh = noop, Place = noop, Hide = noop }
ns.Crafting = {}
ns.QueueMailPanel = { MailboxOpen = function() return true end }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/Main.lua"))("Blackthornes_TS", ns)

local UI = ns.UI
-- Tradeskills' own window: shown or not. The one window is off here.
local window = { shown = false }
function window:Show() self.shown = true end
function window:Hide() self.shown = false end
function window:IsShown() return self.shown end
UI.window = window
local attached = 0
local realAttach = UI.AttachToAuctionHouse
for _, name in ipairs({ "BuildMinimapButton", "HookAltClickSearch", "UpdateHeader",
    "RestorePosition", "UpdateWaitLabels", "RefreshActiveTab", "RepositionMinimapButton",
    "UpdatePostButton" }) do
    UI[name] = noop
end
UI.Build = noop
-- What the real UI:Show does first: the player opened it here.
UI.Show = function(self)
    UI:AskedAtAuction()
    window:Show()
end
UI.Hide = function() window:Hide() end
UI.OneWindowOn = function() return false end
-- Only the gate at the top of the real one is under test.
UI.FindAuctionFrame = function() attached = attached + 1; error("stop") end
UI.AttachToAuctionHouse = function(self) pcall(realAttach, self) end

UI:OnEnable()

assert(loadfile(lfs_cwd .. "/UI/CraftPanel.lua"))("Blackthornes_TS", ns)
local CraftPanel = ns.CraftPanel
local panes = 0
CraftPanel.Attach = function() panes = panes + 1 end
CraftPanel:OnEnable()

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-58s %-6s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

local function Reset()
    window.shown = false
    attached, panes = 0, 0
    UI.openedFor = nil
    UI.ahAsked = false
end

-- The player's settings, from the screenshot.
settings.windowAtAuction = "closed"
settings.windowAtProfession = "closed"
settings.windowAtMail = "closed"
settings.openWithShops = true

print("")
print("Stay Closed at all three places, Vendors on")

Reset()
ns.Scanner.isAuctionHouseOpen = true
Fire("AUCTION_HOUSE_SHOW")
RunLater()
check("auction house: the window stays shut", window:IsShown(), false)
check("auction house: the drawer stays shut", attached, 0)
Fire("AUCTION_HOUSE_CLOSED")
ns.Scanner.isAuctionHouseOpen = false

Reset()
Fire("TRADE_SKILL_SHOW")
RunLater()
check("profession: the window stays shut", window:IsShown(), false)
check("profession: the craft pane stays shut", panes, 0)
Fire("TRADE_SKILL_CLOSE")

Reset()
Fire("MAIL_SHOW")
RunLater()
check("mailbox: the window stays shut", window:IsShown(), false)
Fire("MAIL_CLOSED")

Reset()
Fire("MERCHANT_SHOW")
check("vendor: Vendors still opens it", window:IsShown(), true)
Fire("MERCHANT_CLOSED")
check("and closes it as the vendor closes", window:IsShown(), false)

Reset()
ns.Scanner.isAuctionHouseOpen = true
Fire("AUCTION_HOUSE_SHOW")
RunLater()
UI:Show()
RunLater()
check("the player opens it at the auction house: it comes up", attached > 0, true)
Fire("AUCTION_HOUSE_CLOSED")
ns.Scanner.isAuctionHouseOpen = false

print("")
print("Full Window at the auction house, Vendors on")
Reset()
settings.windowAtAuction = "full"
ns.Scanner.isAuctionHouseOpen = true
Fire("AUCTION_HOUSE_SHOW")
RunLater()
check("it still opens by itself", window:IsShown() and attached > 0, true)
Fire("AUCTION_HOUSE_CLOSED")
check("and closes as the auction house closes", window:IsShown(), false)
ns.Scanner.isAuctionHouseOpen = false

print("")
print("One window already up at a vendor (Butler first), Vendors on")
do
    local oneOpen = true
    local api = { Hosts = function() return true end, IsOpen = function() return oneOpen end }
    ns.SharedWindow = { Drawer = function() return { api = api } end }
    UI.OneWindowOn = function() return true end
    Reset()
    Fire("MERCHANT_SHOW")
    check("the one window up: Tradeskills leaves it be", window:IsShown(), false)
    check("and has nothing of its own to close", UI.openedFor, nil)
    Fire("MERCHANT_CLOSED")
    oneOpen = false
    Reset()
    Fire("MERCHANT_SHOW")
    check("the one window shut: Vendors still opens it", window:IsShown(), true)
    Fire("MERCHANT_CLOSED")
    check("and closes it as the vendor closes", window:IsShown(), false)
    ns.SharedWindow = nil
    UI.OneWindowOn = function() return false end
end

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
if failed > 0 then
    error(string.format("%d check(s) failed", failed))
end
