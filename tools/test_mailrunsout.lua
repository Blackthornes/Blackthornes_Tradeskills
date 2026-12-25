-- Mail running out: what the inbox says about mail that will soon be gone.

local rig = dofile(lfs_cwd .. "/tools/rig_mail.lua")
local ns, LINEN_BAG, CLOTH, VIAL = rig.ns, rig.LINEN_BAG, rig.CLOTH, rig.VIAL
local characterRecord = rig.characterRecord

ATTACHMENTS_MAX_RECEIVE = 16

GetInboxHeaderInfo = function(index)
    local mail = rig.inbox[index]
    if not mail then return nil end

    local declared = mail.declared or #(mail.items or {})

    return nil, nil, mail.sender, mail.subject,
        mail.money or 0, mail.cod or 0, mail.days or 27.5, declared,
        false, mail.returned or false, false, mail.reply or false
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

Mail.inboxUpdatedThisVisit = true

print("")
print("mail that runs out soon")

rig.inbox = {
    { sender = "Bob Wither", subject = "Cloth", reply = true, days = 2.4,
      items = { { itemID = CLOTH, count = 5 } } },
    { sender = "Auction House", subject = "Auction expired: Linen Bag", days = 1.2,
      items = { { itemID = LINEN_BAG, count = 1 } } },
    { sender = "Bob Wither", subject = "Hi", reply = true, days = 0.8 },
    { sender = "Bob Wither", subject = "Back", reply = true, returned = true, days = 2.9,
      money = 100 },
    { sender = "Ana Stone", subject = "Gold", reply = true, days = 20, money = 500 },
}
Mail:Read()
local e = characterRecord.mailExpiry
check("saved after a read", type(e), "table")
check("every mail counted", e.count, 5)
check("soonest days left", e.soonest, 0.8)
check("four run out within 3 days", e.soon, 4)
check("a player's mail with items goes back", e.returns, 1)
check("auction, empty and returned mail are gone", e.gone, 3)

print("")
print("the game's own answer wins")
InboxItemCanDelete = function() return false end
Mail:Read()
check("every soon mail goes back", characterRecord.mailExpiry.returns, 4)
InboxItemCanDelete = function() error("no") end
Mail:Read()
check("an error falls back to the rule", characterRecord.mailExpiry.returns, 1)
InboxItemCanDelete = nil

print("")
print("an empty box")
rig.inbox = {}
Mail:Read()
check("nothing soonest", characterRecord.mailExpiry.soonest, nil)
check("nothing soon", characterRecord.mailExpiry.soon, 0)
