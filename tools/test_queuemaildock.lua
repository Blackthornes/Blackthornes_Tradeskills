-- The mail panel beside the one window (2026-10-30): while the one window
-- sits docked at the mailbox, the queue's mail panel goes to its right, so
-- the two never cover each other; undocked it goes back beside the mailbox.

local ns = { L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end }) }
ns.RegisterEvent = function() end
ns.Theme, ns.Widgets, ns.Util = {}, {}, {}

local function Frame(shown)
  return { shown = shown, IsShown = function(self) return self.shown end }
end

local docked = Frame(true)
local place, dockedFrame = nil, nil
local watchers = {}
ns.SharedWindow = {
  Place = function() return place end,
  DockedFrame = function() return dockedFrame end,
  Watch = function(fn) watchers[#watchers + 1] = fn end,
}

local oldMail, oldOpen = _G.MailFrame, _G.OpenMailFrame
_G.MailFrame = Frame(true)
_G.OpenMailFrame = Frame(false)

ns.MailReport = { MailboxOpen = function() return MailFrame:IsShown() end }
assert(loadfile(lfs_cwd .. "/UI/QueueMailPanel.lua"))("Blackthornes_TS", ns)
local Panel = ns.QueueMailPanel

local panel = {}
function panel:ClearAllPoints() self.point = nil end
function panel:SetPoint(_, anchor, rel, x, y) self.point = { anchor = anchor, rel = rel, x = x, y = y } end
Panel.frame = panel

-- Not docked: beside the mailbox.
Panel:Place()
assert(panel.point.anchor == _G.MailFrame, "beside the mailbox while nothing is docked")
assert(#watchers == 1, "listens to the one window once")

-- Docked at the mailbox: beside the one window, once a watcher says so.
place, dockedFrame = "mail", docked
watchers[1]()
assert(panel.point.anchor == docked, "beside the docked one window")
assert(panel.point.rel == "TOPRIGHT", "to its right")

-- Placed again on its own timer: still beside it, and still one listener.
Panel:Place()
assert(panel.point.anchor == docked, "stays beside the docked window")
assert(#watchers == 1, "still one listener")

-- Docked somewhere else: not followed.
place = "vendor"
watchers[1]()
assert(panel.point.anchor == _G.MailFrame, "a window docked at a vendor is not followed")

-- Undocked: back beside the open letter when one is open.
place, dockedFrame = nil, nil
_G.OpenMailFrame.shown = true
watchers[1]()
assert(panel.point.anchor == _G.OpenMailFrame, "back beside the open letter")

-- Without the one window at all, the old place still works.
ns.SharedWindow = nil
Panel.anchoredTo = nil
_G.OpenMailFrame.shown = false
Panel:Place()
assert(panel.point.anchor == _G.MailFrame, "without the one window, beside the mailbox")

-- "At The Mailbox:" Stay Closed (ts-improve-2, 2026-11-26): nothing beside
-- the mailbox, even with something to mail. Docked there by hand, the list
-- still fills the one window's Mail tab.
local choice = "closed"
ns.UI = { WindowAt = function() return choice end }
local hidden = 0
function panel:Hide() hidden = hidden + 1 end
local asked = 0
Panel.GetDeliveries = function() asked = asked + 1; return {} end
assert(Panel.StaysClosed(), "Stay Closed is read")
Panel:Draw()
assert(hidden == 1 and asked == 0, "Stay Closed: the list stays shut beside the mailbox")
Panel.inOne = true
Panel:Draw()
assert(asked == 1, "in the one window it still draws")
Panel.inOne = false
-- The one window docked at the mailbox on another addon (Butler opens it
-- there; a player's report, 2026-12-10): Tradeskills' list stayed beside
-- it, past Stay Closed. Only with Tradeskills in the one window does it draw.
local dockedOne = {}
ns.SharedWindow = { Place = function() return "mail" end, DockedFrame = function() return dockedOne end }
ns.TSTabs = { area = nil }
Panel:Draw()
assert(asked == 1, "Stay Closed: no list beside the one window on another addon")
ns.TSTabs.area = {}
Panel:Draw()
assert(asked == 2, "Tradeskills in the one window there: the list fills its Mail tab")
ns.SharedWindow, ns.TSTabs = nil, nil
choice = "slim"
Panel:Draw()
assert(asked == 3, "Slim Panel: it draws as before")
ns.UI = nil

_G.MailFrame, _G.OpenMailFrame = oldMail, oldOpen
print("test_queuemaildock: ok")
