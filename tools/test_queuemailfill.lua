-- What the mail list says after Send and Take (UI/QueueMailPanel.lua).
--
-- What must hold:
--   1. A fill or a take that is over at once (nothing could go in) keeps its
--      own words and leaves the Send buttons on. "Filling a mail for ..."
--      stayed up with every button grey.
--   2. A fill the mailbox refused is forgotten: the next mail sent by hand
--      said "Sent to" the character of the refused one.

local ns = { L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end }) }
local events = {}
ns.RegisterEvent = function(_, event, fn) events[event] = fn end
ns.Util = { FormatMoney = function(c) return c .. "c" end }
ns.Theme = { FitText = function(label, texts) label.text = texts[1] end }
ns.Widgets = {}
ns.MailReport = { MailboxOpen = function() return true end }

local finish
local answer = { true }
ns.QueueMail = {
    Fill = function(_, _, done)
        if answer.now then done(0, 0) end
        finish = done
        return answer[1], answer[2]
    end,
    TakeBatch = function(_, done)
        if answer.now then done(0, 0) end
        finish = done
        return answer[1], answer[2]
    end,
}
assert(loadfile(lfs_cwd .. "/UI/QueueMailPanel.lua"))("Blackthornes_TS", ns)
local Panel = ns.QueueMailPanel
local check = Suite.Check

local send = { on = true, SetEnabledState = function(self, on) self.on = on end }
local status = { SetText = function(self, text) self.text = text end }
Panel.frame = { status = status, rows = { { send = send } }, IsShown = function() return true end }
-- Drawn again, a row's button is on.
Panel.Refresh = function() send.on = true end

local row = { delivery = { name = "Enzo Sparks", items = {} } }

print("\na fill that takes a while")
Panel:FillFor(row)
check("says it is filling, the buttons grey", status.text:find("^Filling a mail") and not send.on)
finish(2, 0)
check("then that it is done, the buttons on", status.text:find("^All attached") and send.on)

print("\nnothing could go in")
answer.now = true
Panel:FillFor(row)
check("a fill over at once keeps its words", status.text:find("^Name filled in") ~= nil)
check("and leaves the buttons on", send.on)
Panel:TakeFor(row)
check("a take over at once keeps its words", status.text:find("^Took nothing") ~= nil)
check("and leaves the buttons on", send.on)

print("\nafter a refused fill")
events.MAIL_SEND_SUCCESS()
check("the filled mail that went says so", status.text == "Sent to Enzo Sparks." or status.text:find("^Sent to"))
answer = { false, "the mailbox is not open" }
Panel:FillFor(row)
check("a refused fill says why", status.text:find("^Can't fill the mail") ~= nil)
events.MAIL_SEND_SUCCESS()
check("a mail sent by hand after it is not called Enzo's", not status.text:find("^Sent to"))
