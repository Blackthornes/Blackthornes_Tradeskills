-- A sale is written down once, in a full mailbox and in a slow one.
--
-- The game shows the newest 50 mails and the server holds the rest. A mail
-- pushed out by a new one read as gone, then as new when it came back, and
-- was written down twice.

Suite.Keep({ "GetInboxNumItems", "GetInboxHeaderInfo", "GetInboxItem", "GetInboxItemLink",
    "GetInboxInvoiceInfo", "ATTACHMENTS_MAX_RECEIVE", "AUCTION_SOLD_MAIL_SUBJECT",
    "AUCTION_EXPIRED_MAIL_SUBJECT", "AUCTION_REMOVED_MAIL_SUBJECT", "C_Item", "C_Container",
    "C_Timer", "CreateFrame", "GetTime", "time" })

local function noop() end

local rig = dofile(lfs_cwd .. "/tools/rig_mail_haul.lua")
local ns, record = rig.ns, rig.record
ns.RegisterCommand = noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

local START = 1790000000
local clock = START
GetTime = function() return clock end
time = function() return clock end

local SHOWN = 50
-- Newest first. Each mail runs out at `ends`; `loading` hides its item.
GetInboxNumItems = function() return math.min(SHOWN, #rig.inbox), #rig.inbox end
GetInboxHeaderInfo = function(index)
    local mail = index <= SHOWN and rig.inbox[index]
    if not mail then return nil end
    return nil, nil, mail.sender, mail.subject, mail.money or 0, 0, (mail.ends - clock) / 86400,
        #(mail.items or {})
end
local function Item(index, slot)
    local mail = rig.inbox[index]
    return mail and not mail.loading and mail.items and mail.items[slot] or nil
end
GetInboxItem = function(index, slot)
    local item = Item(index, slot)
    if not item then return nil end
    return "Linen Cloth", item.itemID, 133633, item.count, 1, true
end
GetInboxItemLink = function(index, slot)
    local item = Item(index, slot)
    return item and ("|cffffffff|Hitem:%d::::::::::|h[Linen Cloth]|h|r"):format(item.itemID)
end
GetInboxInvoiceInfo = noop

local CLOTH = 2589
C_Item = { GetItemInfo = function(itemID) return itemID == CLOTH and "Linen Cloth" or nil end }
C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerItemInfo = noop }
C_Timer = { After = noop, NewTimer = function() return { Cancel = noop } end }
CreateFrame = function()
    return setmetatable({}, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return noop end
    end })
end
ns.Config = {
    Get = function() return nil end,
    GetRealmKey = function() return "Testrealm-Alliance" end,
    GetCharacterKey = function() return "Player-1-0001" end,
    GetLegacyCharacterKey = function() return "Tester-Testrealm" end,
}
ns.Recipes = {
    GetCharacterRecord = function() return record end,
    GetAll = function() return {} end,
    GetAccountWideOutputs = function() return {} end,
}

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Mail.lua"))("Blackthornes_TS", ns)

local Mail, check = ns.Mail, Suite.Same

local function Reset()
    clock = START
    rig.inbox = {}
    ns.db.mailLedger = {}
    Mail.inboxUpdatedThisVisit = true
    Mail.nameCache = nil
end
--- A mail that lands now, on top.
local function Lands(mail)
    clock = clock + 600
    mail.sender = mail.sender or "Auction House"
    mail.ends = clock + 30 * 86400
    table.insert(rig.inbox, 1, mail)
    return mail
end
local function Sale(name, money)
    return Lands({ subject = "Auction successful: " .. name, money = money })
end
local function Letter(n) return Lands({ sender = "Friend", subject = "Letter " .. n }) end
local function Expired() return Lands({ subject = "Auction expired: Linen Cloth",
    items = { { itemID = CLOTH, count = 20 } } }) end
local function Take(mail)
    for i, other in ipairs(rig.inbox) do
        if other == mail then table.remove(rig.inbox, i) return end
    end
end
local function Written() return #Mail:GetLedger().entries end

print("")
print("a full box: the oldest sale is pushed out and comes back")
Reset()
Sale("Linen Bag", 300)
for n = 1, 49 do Letter(n) end
Mail:Read()
check("the sale is written down",                       Written(), 1)
local newest = Letter(50)
Mail:Read()
check("pushed out by a new letter, nothing changes",    Written(), 1)
Take(newest)
Mail:Read()
check("back in sight, it is not written down again",    Written(), 1)
Mail:Read()
check("nor on the next look",                           Written(), 1)

print("")
print("it comes back while another mail is loading")
newest = Letter(51)
Mail:Read()
Take(newest)
rig.inbox[3].items, rig.inbox[3].loading = { { itemID = CLOTH, count = 1 } }, true
Mail:Read()
rig.inbox[3].loading = nil
Mail:Read()
check("still written down once",                        Written(), 1)

print("")
print("a full box of old sales: new ones behind them still count")
Reset()
for _ = 1, 60 do Sale("Linen Bag", 300) end
Mail:Read()
check("the fifty shown are written down",               Written(), 50)
for _ = 1, 10 do Take(rig.inbox[1]) end
-- The game lists the forty left, and the ones behind them a moment later.
SHOWN = 40
Mail:Read()
SHOWN = 50
Mail:Read()
check("the ten waiting behind them are too",            Written(), 60)
Mail:Read()
check("once",                                           Written(), 60)

print("")
print("a look-alike sold later is a new sale")
Reset()
local first = Sale("Linen Bag", 300)
for n = 1, 49 do Letter(n) end
Mail:Read()
newest = Letter(50)
Mail:Read()
Take(newest) Take(first)
Mail:Read()
Sale("Linen Bag", 300)
Mail:Read()
check("two sales",                                      Written(), 2)

print("")
print("a sale taken by hand from a full box, then a look-alike")
Reset()
first = Sale("Linen Bag", 300)
for n = 1, 60 do Letter(n) end
for _ = 1, 11 do table.remove(rig.inbox, 1) end
Mail:Read()
check("written down",                                   Written(), 1)
Take(first)
Mail:Read()
Sale("Linen Bag", 300)
Mail:Read()
check("two sales",                                      Written(), 2)

print("")
print("a letter that runs out in three days sits in the full box")
Reset()
Sale("Linen Bag", 300)
for n = 1, 49 do Letter(n) end
rig.inbox[20].ends = clock + 3 * 86400
Mail:Read()
newest = Letter(50)
Mail:Read()
Take(newest)
Mail:Read()
check("the sale pushed out is written down once",       Written(), 1)

print("")
print("the history cleared while a sale is out of sight")
newest = Letter(51)
Mail:Read()
Mail:ResetLedger()
Take(newest)
Mail:Read()
check("it is written down again when it is back",       Written(), 1)

print("")
print("stacks taken from the last return shown, with more mail waiting")
Reset()
Letter(0)
local three = Lands({ subject = "Auction expired: Linen Cloth", items = {
    { itemID = CLOTH, count = 20 }, { itemID = CLOTH, count = 20 }, { itemID = CLOTH, count = 20 } } })
for n = 1, 49 do Letter(n) end
Mail:Read()
check("the return is written down",                     Written(), 1)
table.remove(three.items)
Mail:Read()
table.remove(three.items)
Mail:Read()
check("and not again for each stack taken",             Written(), 1)

print("")
print("every mail shown is taken at once while a sale is out of sight")
Reset()
Sale("Linen Bag", 300)
for n = 1, 49 do Letter(n) end
Mail:Read()
Letter(50)
Mail:Read()
local waiting = table.remove(rig.inbox)
rig.inbox = { waiting }
SHOWN = 0
Mail:Read()
SHOWN = 50
Mail:Read()
check("the sale waiting behind them is not written again", Written(), 1)

print("")
print("a look-alike pushed out and back while a return is loading")
Reset()
Sale("Linen Bag", 300)
Sale("Linen Bag", 300)
for n = 1, 48 do Letter(n) end
Mail:Read()
local slow = Expired()
slow.loading = true
Mail:Read()
Take(rig.inbox[5])
Mail:Read()
slow.loading = nil
Mail:Read()
check("two sales and the return",                       Written(), 3)

print("")
print("a mail lands and another is taken before the box is read")
Reset()
Sale("Linen Bag", 300)
for n = 1, 49 do Letter(n) end
Mail:Read()
Letter(50)
waiting = table.remove(rig.inbox)
Take(rig.inbox[5])
SHOWN = 49
rig.inbox[50] = waiting
Mail:Read()
SHOWN = 50
Mail:Read()
check("the sale pushed out is still written down once", Written(), 1)
