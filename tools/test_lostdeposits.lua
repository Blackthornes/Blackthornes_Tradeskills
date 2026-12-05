-- Deposits lost on listings that came back (a player asked, the owner said
-- build it, 2026-12-04). An expired or cancelled auction keeps its deposit.
-- The Sales tab showed no loss for it and Profit by method left it out, so
-- a slow seller looked better than it was.
--
--   1. Reading an expired or cancelled mail saves about what its deposit was,
--      from the deposit remembered for the item.
--   2. By item takes it off the item's profit and says how much.
--   3. Profit by method takes it off under the item's method, also for an
--      item that never sold, and for a listing that has left the ledger.
--   4. Ignore Deposit counts none of it.

local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

local clock = 0
GetTime = function() return clock end
local function Tick() clock = clock + 10 end

time = time or os.time

--------------------------------------------------------------------------------
-- A client with a mailbox
--------------------------------------------------------------------------------

-- Each entry: { sender, subject, money, cod, items = { { itemID, count } },
--               invoice = { ... }, declared = n }
--
-- `declared` overrides the attachment count in the header, which is how a mail
-- whose attachments have not loaded yet is simulated: the header says two
-- items, the slots hand back nothing.
local inbox = {}

ATTACHMENTS_MAX_RECEIVE = 16

GetInboxNumItems = function() return #inbox end

GetInboxHeaderInfo = function(index)
    local mail = inbox[index]
    if not mail then return nil end

    local declared = mail.declared or #(mail.items or {})

    -- packageIcon, stationeryIcon, sender, subject, money, COD, daysLeft, items
    return nil, nil, mail.sender, mail.subject,
        mail.money or 0, mail.cod or 0, 27.5, declared
end

-- The newer return shape: name, itemID, texture, count, quality, canUse.
GetInboxItem = function(index, slot)
    local mail = inbox[index]
    local item = mail and mail.items and mail.items[slot]
    if not item or item.unloaded then return nil end

    return "Some Item", item.itemID, 133633, item.count, 1, true
end

GetInboxItemLink = function(index, slot)
    local mail = inbox[index]
    local item = mail and mail.items and mail.items[slot]
    if not item or item.unloaded then return nil end

    return ("|cffffffff|Hitem:%d::::::::::|h[Some Item]|h|r"):format(item.itemID)
end

GetInboxInvoiceInfo = function(index)
    local mail = inbox[index]
    if not mail or not mail.invoice then return nil end

    local i = mail.invoice
    return i.invoiceType or "seller", i.itemName, i.buyer or "Someone",
        i.bid, i.buyout, i.deposit, i.cut, i.moneyDelay, nil, nil, i.count
end

-- The client's own subject formats, which is what the classifier matches
-- against rather than hardcoded English.
AUCTION_SOLD_MAIL_SUBJECT = "Auction successful: %s"
AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
AUCTION_REMOVED_MAIL_SUBJECT = "Auction cancelled: %s"

local LINEN_BAG, CLOTH, VIAL = 4238, 2589, 3371

local itemNames = {
    [LINEN_BAG] = "Linen Bag",
    [CLOTH] = "Linen Cloth",
    [VIAL] = "Crystal Vial",
}

C_Item = {
    GetItemCount = function() return 0 end,
    GetItemInfo = function(itemID) return itemNames[itemID] end,
}

C_Container = {
    GetContainerNumSlots = function() return 0 end,
    GetContainerItemInfo = function() return nil end,
}

C_Timer = {
    After = function() end,
    NewTimer = function() return { Cancel = function() end } end,
}

CreateFrame = function()
    local frame = {}
    for _, name in ipairs({ "SetScript", "Show", "Hide", "SetPoint", "SetSize" }) do
        frame[name] = function() end
    end
    return frame
end

GetInventoryItemID = function() return nil end

--------------------------------------------------------------------------------
-- The addon around it
--------------------------------------------------------------------------------

local characterRecord = { recipes = {}, inventory = {} }
local settings = { countMailAsStock = true, stockPenalty = 1 }

ns.db = { mailLedger = {} }

ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetRealmKey = function() return "Testrealm-Alliance" end,
    GetCharacterKey = function() return "Tester-Testrealm" end,
}

ns.Recipes = {
    GetCharacterRecord = function(_, create)
        if create then return characterRecord end
        return characterRecord
    end,
    GetAll = function() return {} end,
    GetAccountWide = function()
        return { [1] = { outputItemID = LINEN_BAG }, [2] = { outputItemID = VIAL } }
    end,
}

ns.Queue = { GetAll = function() return {} end }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Inventory.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Mail.lua"))("Blackthornes_TS", ns)

local Mail = ns.Mail

-- The real deposit sum (Logic/Posting.lua's DepositFromRecord), kept small.
ns.Posting = { DepositFromRecord = function(record, quantity)
    if type(record) ~= "table" or not record.unit then return nil end
    return math.max(1, math.floor(record.unit * quantity + 0.5))
end }
ns.Util.GetMaxStackSize = function() return 20 end
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)

local failures = 0
local function check(label, got, expected)
    local ok = got == expected
    if not ok then failures = failures + 1 end
    print(("  %-54s %-10s %s"):format(label, tostring(got), ok and "ok" or
        ("FAILED, expected " .. tostring(expected))))
end

local function Reset()
    inbox = {}
    characterRecord.mail = nil
    characterRecord.mailAt = nil
    ns.db.mailLedger = {}
    Mail.nameCache = nil
    Mail.inboxUpdatedThisVisit = true
    Tick()
end

local function Entries()
    local list = {}
    for _, entry in ipairs(Mail:Entries()) do list[#list + 1] = entry end
    return list
end

print("")
print("an expired or cancelled listing saves its lost deposit")

Reset()
ns.db.deposits = { [VIAL] = { unit = 5, quantity = 20 } }
inbox = {
    { sender = "Auction House", subject = "Auction expired: Crystal Vial",
      items = { { itemID = VIAL, count = 5 } } },
    { sender = "Auction House", subject = "Auction cancelled: Crystal Vial",
      items = { { itemID = VIAL, count = 2 } } },
    { sender = "Auction House", subject = "Auction expired: Linen Cloth",
      items = { { itemID = CLOTH, count = 20 } } },
}
Mail:Read()

local byKind = {}
for _, entry in ipairs(Entries()) do byKind[entry.kind .. ":" .. tostring(entry.itemID)] = entry end
check("5 expired lost 5 deposits of 5c",     byKind["expired:" .. VIAL] and byKind["expired:" .. VIAL].lostDeposit, 25)
check("2 cancelled lost 10c",                byKind["removed:" .. VIAL] and byKind["removed:" .. VIAL].lostDeposit, 10)
check("no deposit ever seen: none saved",    byKind["expired:" .. CLOTH] and byKind["expired:" .. CLOTH].lostDeposit, nil)
check("Sales counts the expiry's loss",      ns.Profit.LostDepositOf(byKind["expired:" .. VIAL]), 25)
check("a sale loses no deposit",             ns.Profit.LostDepositOf({ kind = "sold", lostDeposit = 9 }), 0)
check("an old entry with none counts 0",     ns.Profit.LostDepositOf({ kind = "expired" }), 0)

print("")
print("By item takes it off the profit")

local function ItemFor(itemID)
    for _, item in ipairs(Mail:GetItems()) do
        if item.itemID == itemID then return item end
    end
end
local vial = ItemFor(VIAL)
check("deposits lost on the vial",           vial and vial.lostDeposits, 35)
check("and its profit is that loss",         vial and vial.profit, -35)
check("still 1 expired, 1 cancelled",        vial and (vial.expired .. "/" .. vial.cancelled), "1/1")
check("cloth lost nothing known",            ItemFor(CLOTH) and ItemFor(CLOTH).lostDeposits, 0)

settings.ignoreDeposit = true
check("Ignore Deposit: nothing lost",        ItemFor(VIAL).lostDeposits, 0)
check("and no loss in profit",               ItemFor(VIAL).profit, 0)
settings.ignoreDeposit = nil

print("")
print("Profit by method takes it off under the item's method")

ns.GoldLog = { sessionStart = 0, DayStart = function(t) return t end, KeyStart = function(k) return k end }
ns.CraftedCost = {
    NewSaleCache = function() return {} end,
    -- The vial is something you craft for 40c.
    SaleCost = function(_, entry, itemID)
        if (itemID or entry.itemID) == VIAL then return 40, "made" end
    end,
    ProfessionOf = function() return "Alchemy" end,
}
assert(loadfile(lfs_cwd .. "/Logic/MethodProfit.lua"))("Blackthornes_TS", ns)
local MP = ns.MethodProfit
local now = time()

local s = MP:Summary(now - 3600, now + 3600)
local crafted = s.methods.crafted
check("never sold, still under Crafted",     crafted.items[VIAL] and crafted.items[VIAL].n, 0)
check("its loss",                            crafted.items[VIAL] and crafted.items[VIAL].lost, 35)
check("Crafted profit is the loss",          crafted.profit, -35)
check("Alchemy carries it",                  crafted.professions[1] and crafted.professions[1].profit, -35)
check("the total takes it off",              s.total.profit, -35)
check("and says how much",                   s.total.lost, 35)

-- It sells on the third try: 3 at 100c each after the cut.
table.insert(ns.db.mailLedger[ns.Config:GetRealmKey()].entries,
    { kind = "sold", itemID = VIAL, net = 300, deposit = 0, quantity = 3, t = now, who = "Tester-Testrealm" })
s = MP:Summary(now - 3600, now + 3600)
check("sale less cost less lost deposits",   s.methods.crafted.items[VIAL].profit, 300 - 120 - 35)
check("3 sold",                              s.methods.crafted.items[VIAL].n, 3)

settings.ignoreDeposit = true
check("Ignore Deposit leaves it out",        MP:Summary(now - 3600, now + 3600).total.lost, 0)
settings.ignoreDeposit = nil

print("")
print("a lost deposit leaving the ledger still counts")

MP:KeepOlderSale({ kind = "expired", itemID = VIAL, quantity = 4, lostDeposit = 20, t = now - 100, who = "Tester-Testrealm" })
MP:KeepOlderSale({ kind = "expired", itemID = CLOTH, quantity = 4, t = now - 100 })
check("kept with its loss",                  #MP:GetLog().lost, 1)
s = MP:Summary(now - 3600, now + 3600)
check("counted with the rest",               s.methods.crafted.items[VIAL].lost, 55)
check("outside the period: not counted",     MP:Summary(now - 50, now + 3600).methods.crafted.items[VIAL].lost, 35)

print("")
if failures > 0 then
    error(("%d check(s) failed"):format(failures))
end
print("all lost deposit checks passed")
