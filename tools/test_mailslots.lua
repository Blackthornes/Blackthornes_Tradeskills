-- The mailbox after the player has been at it: mail half taken, mail
-- emptied, and the box read before the server has listed anything.
--
-- Four things that went wrong, each with the ledger or the stock count:
-- a mail's attachments keep their slot numbers after a partial take, so a
-- walk of the first N slots missed the rest and called the mail "still
-- loading" for ever; an emptied "Auction expired" mail lingers for an update
-- and, with no attachment, fingerprinted as a new mail and was recorded a
-- second time; an inbox read before the server answered was trusted as empty
-- and forgot every recorded mail, so each was recorded again a moment later;
-- and an item name the client had not cached yet was remembered as "no such
-- item" for the rest of the session.

local rig = dofile(lfs_cwd .. "/tools/rig_mail.lua")
local ns, Tick, LINEN_BAG, CLOTH, VIAL = rig.ns, rig.Tick, rig.LINEN_BAG, rig.CLOTH, rig.VIAL
local characterRecord = rig.characterRecord

ATTACHMENTS_MAX_RECEIVE = 16

GetInboxHeaderInfo = function(index)
    local mail = rig.inbox[index]
    if not mail then return nil end

    local declared = mail.declared or #(mail.items or {})

    -- packageIcon, stationeryIcon, sender, subject, money, COD, daysLeft, items
    return nil, nil, mail.sender, mail.subject,
        mail.money or 0, mail.cod or 0, 27.5, declared
end

GetInboxInvoiceInfo = function(index)
    local mail = rig.inbox[index]
    if not mail or not mail.invoice then return nil end

    local i = mail.invoice
    return i.invoiceType or "seller", i.itemName, i.buyer or "Someone",
        i.bid, i.buyout, i.deposit, i.cut, i.moneyDelay
end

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

GetInventoryItemID = function() return nil end

ns.Recipes = {
    GetCharacterRecord = function(_, create)
        if create then return characterRecord end
        return characterRecord
    end,
    GetAll = function() return {} end,
    GetAccountWideOutputs = function()
        return { [1] = { outputItemID = LINEN_BAG }, [2] = { outputItemID = VIAL } }
    end,
}

ns.Queue = { GetAll = function() return {} end }

local Inventory, Mail = ns.Inventory, ns.Mail

-- Inventory and Auctions lean on each other; Auctions is not under test here.
ns.Auctions = { GetPostedCount = function(_, itemID)
    return ({ [LINEN_BAG] = 3 })[itemID] or 0
end }

--------------------------------------------------------------------------------

local check = Suite.Same

--- Start again with an empty mailbox and an empty ledger.
local function Reset()
    rig.inbox = {}
    characterRecord.mail = nil
    characterRecord.mailAt = nil
    ns.db.mailLedger = {}
    Mail.nameCache = nil
    Mail.isOpen = false
    Mail.inboxUpdatedThisVisit = nil
    Tick()
end

--------------------------------------------------------------------------------
print("")
print("a mail with one of three stacks already taken")
--------------------------------------------------------------------------------

Reset()

-- Slots 2 and 3 are left; the header says two items.
rig.inbox = {
    { sender = "Tester", subject = "cloth",
      items = { [2] = { itemID = CLOTH, count = 20 }, [3] = { itemID = CLOTH, count = 20 } },
      declared = 2 },
}
Mail:Read()

check("both stacks left are counted",           Inventory:GetMailCount(CLOTH), 40)
check("and the mail is not called still loading", Mail.lastComplete, true)

--------------------------------------------------------------------------------
print("")
print("an expired auction whose item has just been taken")
--------------------------------------------------------------------------------

Reset()

rig.inbox = {
    { sender = "Auction House", subject = "Auction expired: Linen Bag",
      items = { { itemID = LINEN_BAG, count = 1 } } },
}
Mail:Read()
check("the expiry is written down once",        Mail:GetSummary().expired, 1)

-- The item is taken. The emptied mail is still listed for an update.
rig.inbox[1].items = {}
Mail:Read()
check("taking the item does not write it again", Mail:GetSummary().expired, 1)
check("and the item has left the mailbox",      Inventory:GetMailCount(LINEN_BAG), 0)

--------------------------------------------------------------------------------
print("")
print("the mailbox read before the server has listed anything")
--------------------------------------------------------------------------------

Reset()

rig.inbox = {
    { sender = "Auction House", subject = "Auction successful: Crystal Vial",
      money = 500, invoice = { itemName = "Crystal Vial", bid = 500, deposit = 0, cut = 25 } },
}
Mail.isOpen = true
Mail.inboxUpdatedThisVisit = true
Mail:Read()
check("a sale still in the box is recorded",    Mail:GetSummary().sold, 1)

-- Next visit: the frame opens, the timed read runs, the list is still empty.
local full = rig.inbox
rig.inbox = {}
Mail.inboxUpdatedThisVisit = false
Mail:Read()
check("an empty list before the inbox arrives changes nothing", Mail:GetSummary().sold, 1)

-- The inbox arrives, with the same uncollected mail in it.
rig.inbox = full
Mail.inboxUpdatedThisVisit = true
Mail:Read()
check("so the sale is not recorded a second time", Mail:GetSummary().sold, 1)

-- Whereas a genuinely empty inbox, once listed, is believed.
rig.inbox = {}
Mail:Read()
check("an empty inbox once listed is believed",  Mail.lastComplete, true)

--------------------------------------------------------------------------------
print("")
print("a sold item whose name the client had not cached")
--------------------------------------------------------------------------------

Reset()

local vialName = itemNames[VIAL]
itemNames[VIAL] = nil
check("the name cannot be resolved yet",        Mail:ResolveItemName("Crystal Vial"), nil)
-- The client has it a frame later at the soonest: the crafted items' names
-- are read once a frame (Mail:OutputNames).
itemNames[VIAL] = vialName
rig.clock = rig.clock + 1
check("and is resolved once the client has it", Mail:ResolveItemName("Crystal Vial"), VIAL)

-- A name is matched against each recipe's output. The list that copies
-- every recipe of every character was asked for each name not yet matched:
-- a slow frame five seconds after login (2026-11-26).
do
    local copied, looked = 0, 0
    local realWide, realOutputs = ns.Recipes.GetAccountWide, ns.Recipes.GetAccountWideOutputs
    ns.Recipes.GetAccountWide = function(...) copied = copied + 1; return realWide and realWide(...) or {} end
    ns.Recipes.GetAccountWideOutputs = function() looked = looked + 1; return { { outputItemID = VIAL } } end
    Mail.nameCache = nil
    itemNames[VIAL] = vialName
    rig.clock = rig.clock + 1
    check("a crafted item is found by its name",    Mail:ResolveItemName("Crystal Vial"), VIAL)
    Mail:ResolveItemName("No Such Thing")
    check("from the list that copies nothing, once a frame for both names", looked, 1)
    check("and no recipe is copied for it",         copied, 0)
    ns.Recipes.GetAccountWide, ns.Recipes.GetAccountWideOutputs = realWide, realOutputs
    Mail.nameCache = nil
end

--------------------------------------------------------------------------------
print("")
print("a sale filed by name gets its item when the game loads it")
--------------------------------------------------------------------------------

Reset()
itemNames[VIAL] = nil
rig.inbox = {
    { sender = "Auction House", subject = "Auction successful: Crystal Vial",
      money = 500, invoice = { itemName = "Crystal Vial", bid = 500, deposit = 0, cut = 25 } },
}
Mail.isOpen = true
Mail.inboxUpdatedThisVisit = true
Mail:Read()
local nameOnly = Mail:GetLedger().entries[1]
check("filed by name while the item is not loaded", nameOnly and nameOnly.itemID, nil)

-- Some other item loading changes nothing.
Mail:FillItemID(LINEN_BAG)
check("another item loading leaves it alone",   nameOnly.itemID, nil)

itemNames[VIAL] = vialName
Mail:FillItemID(VIAL)
check("the game loading it fills in the item",  nameOnly.itemID, VIAL)
check("and the sale counts for that item",      Mail:GetSummary(VIAL).sold, 1)
Mail.isOpen = false
