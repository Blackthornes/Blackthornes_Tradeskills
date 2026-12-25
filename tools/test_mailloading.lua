-- A return is written down once in a slow mailbox.
--
-- While one of two look-alike mails was still loading, the one that was
-- there made the list forget the other, so the next full reading wrote it
-- down again.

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

-- Newest first. Each mail runs out at `ends`; `loading` hides its item.
GetInboxNumItems = function() return #rig.inbox, #rig.inbox end
GetInboxHeaderInfo = function(index)
    local mail = rig.inbox[index]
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
local function Expired() return Lands({ subject = "Auction expired: Linen Cloth",
    items = { { itemID = CLOTH, count = 20 } } }) end
local function Take(mail)
    for i, other in ipairs(rig.inbox) do
        if other == mail then table.remove(rig.inbox, i) return end
    end
end
local function Written() return #Mail:GetLedger().entries end

print("")
print("one of two look-alike returns still loading")
Reset()
local a = Expired()
Expired()
Mail:Read()
check("both are written down",                          Written(), 2)
a.loading = true
Mail:Read()
a.loading = nil
Mail:Read()
check("neither is written down again",                  Written(), 2)
a.loading = true
Take(rig.inbox[1])
Mail:Read()
a.loading = nil
Mail:Read()
Expired()
Mail:Read()
check("a third that lands after one is taken is new",   Written(), 3)
