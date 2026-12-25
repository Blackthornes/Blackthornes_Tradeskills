-- "Mail for Alts:" off (Settings, Mail & Vendors): nothing to send shows
-- at the mailbox. The switch used to hide only the queue's rows, so the
-- disenchanter's gear still opened the list beside the mailbox.
-- "Take Mail in Batches:" is its own switch and still works.

local ns = { L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end }) }
ns.RegisterEvent = function() end
ns.Debug = function() end
ns.Theme, ns.Widgets, ns.Util = {}, {}, {}

local settings = { queueMailPanel = false }
ns.Config = { Get = function(_, key) return settings[key] end }

local gear = { disenchant = true, name = "Enzo Sparks", recipient = "Enzo Sparks", items = { { itemID = 1 } } }
local batch = { items = { { itemID = 2 } }, batches = 1, spare = 5 }
local queued = { { name = "Mara Vell", items = { { itemID = 3 } } } }
local takeOn = false
ns.QueueMail = {
  GetMailBatch = function() return takeOn and batch or nil end,
  GetDisenchantDelivery = function() return gear end,
  GetDeliveries = function() return queued end,
}

local oldMail, oldOpen = _G.MailFrame, _G.OpenMailFrame
_G.MailFrame = { IsShown = function() return true end }
_G.OpenMailFrame = { IsShown = function() return false end }

ns.MailReport = { MailboxOpen = function() return MailFrame:IsShown() end }
assert(loadfile(lfs_cwd .. "/UI/QueueMailPanel.lua"))("Blackthornes_TS", ns)
local Panel = ns.QueueMailPanel

-- Off, with a green in the bags and an enchanter alt known.
local rows, hasGear = Panel:GetDeliveries()
assert(#rows == 0, "switch off: nothing to send is listed (got " .. #rows .. ")")
assert(not hasGear, "switch off: no disenchanter row")

-- The list stays shut at the mailbox.
local hidden, built = 0, 0
Panel.frame = { Hide = function() hidden = hidden + 1 end }
Panel.Build = function() built = built + 1; return Panel.frame end
Panel.StaysClosed = function() return false end
Panel:Draw()
assert(built == 0 and hidden == 1, "switch off: the list stays shut at the mailbox")

-- Take Mail in Batches on: that row still shows, on its own.
takeOn = true
rows = Panel:GetDeliveries()
assert(#rows == 1 and rows[1].take, "Take Mail in Batches still lists the next batch")

-- On: the disenchanter and the queue both list again.
takeOn = false
settings.queueMailPanel = nil
rows, hasGear = Panel:GetDeliveries()
assert(#rows == 2 and hasGear, "switch on: disenchanter and queue rows are listed")

_G.MailFrame, _G.OpenMailFrame = oldMail, oldOpen
print("mail for alts off: ok")
