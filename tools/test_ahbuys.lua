-- Auction house buys waiting in the mail count toward the queue.
--
-- What must hold:
--   1. A commodity bought on the auction house lowers "still needed" at once,
--      though it sits in the mailbox, and only once the client says it went
--      through (the purchase event, or the gold leaving). A failed one never
--      counts.
--   2. Taking it from the mail stops it counting, so it is never counted in
--      the bags and the mail at once. Taking an expired auction's mail of the
--      same item leaves it alone.
--   3. A reading of the mailbox that no longer shows it stops it counting,
--      unless it is too new to have arrived.
--   4. Where the list already counts the mailbox, nothing is counted twice.
--   5. A buyout counts its listing's quantity; a bid below the buyout does not.
--   6. "Count mail as stock" off leaves it out, like the rest of the mail.
--   7. Two buys close together each keep their own price: a buyout clicked
--      before a commodity's answer came, or a commodity bought while the
--      last buyout's gold had not left yet (a player's report 2026-12-12,
--      a Salt Shaker read "Bought For:" at the Thick Leather's gold).
--   8. Gold that leaves in parts, one for each seller of a commodity bought
--      from several, is counted whole: three cards at 13g each read
--      "Bought For:" 4g 33s 33c, a third of their price (a player's report
--      2026-12-19). In the game's window and in Blackthornes UI's alike,
--      which both buy through the same calls.
--   9. Made For takes what the buys cost: Linen bought at 1g in either
--      window and worth 3g when a bolt is made reads 2g, not 6g (a
--      player's report 2026-12-19).

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
local GLOBALS = { "time", "GetMoney", "GetInboxHeaderInfo", "AUCTION_WON_MAIL_SUBJECT",
    "C_AuctionHouse" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

local clock = 100000
time = function() return clock end
local money = 50000
GetMoney = function() return money end
AUCTION_WON_MAIL_SUBJECT = "Auction won: %s"

local CLOTH, BOLT, BAG = 2589, 2996, 4240
local BOLT_RECIPE, BAG_RECIPE = 2963, 3755

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.Util = { HasFunction = function(name) return type(_G[name]) == "function" end }

local settings = { valueOwnedMaterials = true, autoQueueSubCrafts = true,
    suggestOtherCharacters = false, countMailAsStock = true }
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return "me" end,
}

local RECIPES = {
    [BOLT_RECIPE] = { recipeID = BOLT_RECIPE, name = "Bolt of Linen Cloth", outputItemID = BOLT,
        quantityMin = 1, quantityMax = 1, reagents = { { itemID = CLOTH, quantity = 2 } } },
    [BAG_RECIPE] = { recipeID = BAG_RECIPE, name = "Linen Bag", outputItemID = BAG,
        quantityMin = 1, quantityMax = 1, reagents = { { itemID = BOLT, quantity = 3 } } },
}
local record = {}
ns.Recipes = {
    GetAny = function(_, id) return RECIPES[id], "me" end,
    GetAll = function() return RECIPES end,
    GetCharacterRecord = function() return record end,
}

local bags, bank, mail = {}, {}, {}
local function MailCount(id)
    if settings.countMailAsStock == false then return 0 end
    return mail[id] or 0
end
ns.Inventory = {
    GetBagCount = function(_, id) return bags[id] or 0 end,
    GetBankCount = function(_, id) return bank[id] or 0 end,
    GetMailCount = function(_, id) return MailCount(id) end,
    GetOwnedCount = function(_, id) return (bags[id] or 0) + (bank[id] or 0) + MailCount(id) end,
    GetAltTotal = function() return 0 end,
}

local LOWEST = { [CLOTH] = 10, [BOLT] = 50 }
ns.Prices = { GetValue = function(_, id) return LOWEST[id] end }
ns.Vendor = { GetUnitPrice = function() return nil end, IsLimited = function() return false end }
ns.Profit = { Analyse = function() return nil end }
ns.db = { queue = {} }

-- The inbox as the client shows it: { subject, attachments = { {itemID, quantity} } }.
local inbox = {}
GetInboxHeaderInfo = function(index)
    local m = inbox[index]
    if not m then return nil end
    return nil, nil, "Auction House", m.subject
end
ns.Mail = {
    SubjectPattern = function(format)
        local escaped = format:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
        return "^" .. escaped:gsub("%%%%s", "(.+)")
    end,
    ReadAttachment = function(_, index, slot)
        local m = inbox[index]
        local a = m and m.attachments[slot]
        if a then return a.itemID, a.quantity end
    end,
}

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/AHBuys.lua"))("Blackthornes_TS", ns)
local Queue, AHBuys = ns.Queue, ns.AHBuys

local passed, failed = 0, 0

local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-60s %-8s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

local function Line(itemID)
    for _, line in ipairs(Queue:GetShoppingList()) do
        if line.itemID == itemID then return line end
    end
end

local function Reset()
    record, bags, bank, mail, inbox = {}, {}, {}, {}, {}
    AHBuys.awaiting, AHBuys.settling, AHBuys.quote = nil, nil, nil
    AHBuys:ResetMatcher()
    ns.db.queue = {}
    clock = 100000
end

local function Buy(itemID, quantity)
    AHBuys:OnConfirmCommodities(itemID, quantity)
    AHBuys:Confirm()
end

print("a commodity bought and still in the mail")

do
    Reset()
    Queue:Add(BOLT_RECIPE, 10)          -- 20 Linen
    check("twenty needed before buying", Line(CLOTH).shortfall, 20)

    AHBuys:OnConfirmCommodities(CLOTH, 12)
    check("nothing counts until the client says it went through", Line(CLOTH).shortfall, 20)
    AHBuys:Confirm()
    local line = Line(CLOTH)
    check("bought twelve: eight still needed", line.shortfall, 8)
    check("the row knows twelve are bought", line.bought, 12)
    check("and counts them as in the mail", line.inMail, 12)

    AHBuys:OnConfirmCommodities(CLOTH, 8)
    AHBuys:Fail()
    check("a failed purchase never counts", Line(CLOTH).shortfall, 8)

    -- No purchase event on this client: the gold leaving says it.
    AHBuys:OnConfirmCommodities(CLOTH, 8)
    money = money - 80
    AHBuys:OnMoney()
    line = Line(CLOTH)
    check("paid for: nothing more to buy", line.shortfall, 0)
    check("and the row sends you to the mailbox", line.needsMailTrip, true)
    AHBuys:Confirm()
    check("a late event does not count it twice", AHBuys:GetPending(CLOTH), 20)

    AHBuys:OnConfirmCommodities(CLOTH, 5)
    clock = clock + AHBuys.CONFIRM_WINDOW + 1
    AHBuys:Confirm()
    check("an answer long after the ask is not trusted", AHBuys:GetPending(CLOTH), 20)

    -- An item buyout knows its price: a deposit leaving is not the buy.
    clock = 100000
    AHBuys:Await(CLOTH, 5, 77, 500)
    money = money - 100
    AHBuys:OnMoney()
    check("less gold leaving than the buyout confirms nothing", AHBuys:GetPending(CLOTH), 20)
    money = money - 400
    AHBuys:OnMoney()
    check("the buyout leaving does", AHBuys:GetPending(CLOTH), 25)
end

print("")
print("a quantity that is not one")

do
    Reset()
    local entry, why = Queue:Add(BOLT_RECIPE, "1e999")
    check("an endless number is refused", entry, nil)
    check("and says so", why, "that is not a quantity")
    check("nothing was queued", #Queue:GetAll(), 0)
    Queue:Add(BOLT_RECIPE, "2.7")
    check("a plain one is floored", Queue:GetAll()[1].quantity, 2)
end

print("")
print("taking it from the mail")

do
    Reset()
    Queue:Add(BOLT_RECIPE, 10)
    Buy(CLOTH, 20)
    inbox = {
        { subject = "Auction expired: Linen Cloth", attachments = { { itemID = CLOTH, quantity = 20 } } },
        { subject = "Auction won: Linen Cloth", attachments = { { itemID = CLOTH, quantity = 20 } } },
    }

    AHBuys:OnTake(1, 1)
    check("an expired auction's Linen leaves the purchase alone", AHBuys:GetPending(CLOTH), 20)

    AHBuys:OnTake(2)                    -- the whole mail, as Open All does
    check("asking for the take settles nothing yet", AHBuys:GetPending(CLOTH), 20)
    -- Full bags: the server refuses, the attachment stays, the box changes.
    AHBuys:SettleTakes()
    check("a take the server refused leaves the purchase waiting", AHBuys:GetPending(CLOTH), 20)
    -- Room made; the attachment goes and the inbox says so.
    inbox[2].attachments = {}
    AHBuys:SettleTakes()
    bags[CLOTH] = 40
    local line = Line(CLOTH)
    check("the purchase taken stops counting", AHBuys:GetPending(CLOTH), 0)
    check("counted once, in the bags", line.have, 40)
    check("nothing left to settle", AHBuys.takes, nil)

    -- Open All on a mail with two attachments: they leave one at a time.
    Reset()
    Queue:Add(BOLT_RECIPE, 10)
    Buy(CLOTH, 20)
    inbox = { { subject = "Auction won: Linen Cloth",
        attachments = { { itemID = CLOTH, quantity = 12 }, { itemID = CLOTH, quantity = 8 } } } }
    AHBuys:OnTake(1)
    inbox[1].attachments[1] = nil
    AHBuys:SettleTakes()
    check("the first attachment taken is struck off", AHBuys:GetPending(CLOTH), 8)
    check("the second is still waited on", AHBuys.takes and #AHBuys.takes, 1)
    inbox[1].attachments[2] = nil
    AHBuys:SettleTakes()
    check("then the second", AHBuys:GetPending(CLOTH), 0)
end

print("")
print("a reading of the mailbox")

do
    Reset()
    Queue:Add(BOLT_RECIPE, 10)
    Buy(CLOTH, 20)
    clock = clock + 60
    Buy(CLOTH, 5)

    -- Read 10 minutes on; the first has had time to arrive, the second not.
    clock = clock + 120
    AHBuys:Reconcile({}, true, false)
    check("a purchase too new to have arrived is kept", AHBuys:GetPending(CLOTH), 25)

    clock = clock + AHBuys.GRACE
    local mails = { { subject = "Auction won: Linen Cloth", attachments = { { itemID = CLOTH, quantity = 20 } } } }
    AHBuys:Reconcile(mails, false, false)
    check("an unfinished reading changes nothing", AHBuys:GetPending(CLOTH), 25)
    AHBuys:Reconcile(mails, true, true)
    check("nor one with more mail held back", AHBuys:GetPending(CLOTH), 25)
    AHBuys:Reconcile(mails, true, false)
    check("what the mailbox no longer shows stops counting", AHBuys:GetPending(CLOTH), 20)

    AHBuys:Reconcile({}, true, false)
    check("an empty box clears the rest", AHBuys:GetPending(CLOTH), 0)
    check("and nothing is left in the saved list", #record.ahBuys, 0)
end

print("")
print("where the list already counts the mailbox")

do
    -- Bolts are made for the bag, so the bolts' row counts the mail.
    Reset()
    bags[CLOTH] = 40
    Buy(BOLT, 6)
    Queue:Add(BAG_RECIPE, 5)            -- 15 bolts: 6 bought, 9 to make
    local made = 0
    for _, entry in ipairs(Queue:GetAll()) do
        if entry.isDependency and entry.recipeID == BOLT_RECIPE then made = made + entry.quantity end
    end
    check("only the bolts not bought are made", made, 9)
    check("bought bolts not yet read in the mail count", Line(BOLT).inMail, 6)
    check("so none are left to buy", Line(BOLT).shortfall, 0)

    -- The mailbox read after: the six are in its count now.
    mail[BOLT] = 6
    record.mailAt = clock + 1
    clock = clock + 2
    check("and are not counted a second time once it shows them", Line(BOLT).inMail, 6)

    -- An expired auction's bolts were there too.
    mail[BOLT] = 9
    check("the mailbox's own count wins when it holds more", Line(BOLT).inMail, 9)
end

print("")
print("an item auction")

do
    Reset()
    local key = { itemID = CLOTH }
    C_AuctionHouse = {
        GetNumItemSearchResults = function() return 2 end,
        GetItemSearchResultInfo = function(_, i)
            return ({ { auctionID = 71, quantity = 20, buyoutAmount = 400, itemKey = key },
                      { auctionID = 72, quantity = 7, buyoutAmount = 200, itemKey = key } })[i]
        end,
    }
    AHBuys:OnItemResults(key)

    AHBuys:OnPlaceBid(72, 150)
    AHBuys:Confirm(72)
    check("a bid below the buyout is not a purchase", AHBuys:GetPending(CLOTH), 0)

    AHBuys:OnPlaceBid(72, 200)
    AHBuys:Confirm(71)
    check("another auction's answer is not ours", AHBuys:GetPending(CLOTH), 0)
    AHBuys:Confirm(72)
    check("a buyout counts its listing's quantity", AHBuys:GetPending(CLOTH), 7)
end

-- A bug pass (2026-12-14): only the last item search answered was looked
-- in, so a buyout from one item's listings went uncounted when another
-- item's search answered first (Check Prices Ahead, a page scan's follow-up,
-- Snipe, Buy One). And an auction house error dropped the newest buy asked
-- for, though the game answers in order: a refused buyout then a good one
-- wrote down the refused item at the good one's price.
print("")
print("a buyout after another item's search answered")

do
    Reset()
    local SWORD, RING = 2489, 1462
    local swordKey, ringKey, herbKey = { itemID = SWORD }, { itemID = RING }, { itemID = CLOTH }
    local results = {
        [SWORD] = { { auctionID = 81, quantity = 1, buyoutAmount = 50000, itemKey = swordKey } },
        [RING] = { { auctionID = 82, quantity = 1, buyoutAmount = 60000, itemKey = ringKey } },
        [CLOTH] = { { auctionID = 83, quantity = 5, buyoutAmount = 500, itemKey = herbKey } },
    }
    C_AuctionHouse = {
        GetNumItemSearchResults = function(key) return #(results[key.itemID] or {}) end,
        GetItemSearchResultInfo = function(key, i) return (results[key.itemID] or {})[i] end,
    }
    AHBuys:OnItemResults(swordKey)       -- the sword's listings, on show
    AHBuys:OnItemResults(herbKey)        -- a price check for another item answers
    AHBuys:OnPlaceBid(81, 50000)         -- Buyout on the sword
    AHBuys:Confirm(81)
    check("the sword is counted though another search answered after", AHBuys:GetPending(SWORD), 1)

    AHBuys:OnAuctionHouseClosed()
    AHBuys:OnPlaceBid(81, 50000)
    AHBuys:Confirm(81)
    check("a closed auction house forgets the searches", AHBuys:GetPending(SWORD), 1)
end

print("")
print("a refused buyout, then a good one")

do
    Reset()
    local SWORD, RING = 2490, 1463
    local swordKey, ringKey = { itemID = SWORD }, { itemID = RING }
    local results = {
        [SWORD] = { { auctionID = 91, quantity = 1, buyoutAmount = 50000, itemKey = swordKey } },
        [RING] = { { auctionID = 92, quantity = 1, buyoutAmount = 60000, itemKey = ringKey } },
    }
    C_AuctionHouse = {
        GetNumItemSearchResults = function(key) return #(results[key.itemID] or {}) end,
        GetItemSearchResultInfo = function(key, i) return (results[key.itemID] or {})[i] end,
    }
    AHBuys:OnItemResults(swordKey)
    AHBuys:OnPlaceBid(91, 50000)         -- the sword was just sold to someone else
    AHBuys:OnItemResults(ringKey)
    AHBuys:OnPlaceBid(92, 60000)
    AHBuys:Fail()                        -- the sword's error comes first
    money = money - 60000                -- then the ring's gold leaves
    AHBuys:OnMoney()
    check("the refused sword is not counted", AHBuys:GetPending(SWORD), 0)
    check("the ring that was bought is", AHBuys:GetPending(RING), 1)
end

print("")
print("two buys close together")

do
    local LEATHER, SHAKER = 4304, 15846
    local costs, marked, repriced = {}, {}, {}
    ns.MethodProfit = { NoteBought = function(_, itemID, quantity, paid)
        costs[#costs + 1] = { itemID = itemID, quantity = quantity, paid = paid }
    end }
    ns.DisenchantBuys = { OnBought = function(_, itemID, quantity, paid)
        local row = { itemID = itemID, quantity = quantity, paid = paid }
        marked[#marked + 1] = row
        return row
    end }
    ns.DisenchantLedger = { Repriced = function(_, row, paid)
        row.paid = paid
        repriced[#repriced + 1] = row
    end }

    local function CostOf(itemID)
        local found
        for _, c in ipairs(costs) do
            if c.itemID == itemID then
                if found then return "twice" end
                found = c.quantity .. " for " .. tostring(c.paid)
            end
        end
        return found or "none"
    end
    local function PaidOf(itemID)
        local paid, units = AHBuys:PaidFor(itemID)
        return paid and (units .. " for " .. paid) or "none"
    end
    local function MarkedOf(itemID)
        for _, row in ipairs(marked) do
            if row.itemID == itemID then return row.quantity .. " for " .. tostring(row.paid) end
        end
        return "none"
    end
    local function Begin()
        Reset()
        costs, marked, repriced = {}, {}, {}
        money = 100000
        local key = { itemID = SHAKER }
        C_AuctionHouse = {
            GetNumItemSearchResults = function() return 1 end,
            GetItemSearchResultInfo = function()
                return { auctionID = 91, quantity = 1, buyoutAmount = 20000, itemKey = key }
            end,
        }
        AHBuys:OnItemResults(key)
    end
    local function BuyLeather()
        AHBuys:OnStartCommodities(LEATHER, 6)
        AHBuys:OnPriceUpdated(79, 474)
        AHBuys:OnConfirmCommodities(LEATHER, 6)
    end
    local function Pay(amount)
        money = money - amount
        AHBuys:OnMoney()
    end
    local function Both(label)
        check(label .. ": leather's cost", CostOf(LEATHER), "6 for 474")
        check(label .. ": shaker's cost", CostOf(SHAKER), "1 for 20000")
        check(label .. ": leather's paid line", PaidOf(LEATHER), "6 for 474")
        check(label .. ": shaker's paid line", PaidOf(SHAKER), "1 for 20000")
        check(label .. ": both wait in the mail", AHBuys:GetPending(LEATHER) + AHBuys:GetPending(SHAKER), 7)
    end

    -- A: the leather is asked for, then the shaker's buyout clicked before
    -- the leather's answer came.
    Begin()
    BuyLeather()
    AHBuys:OnPlaceBid(91, 20000)
    AHBuys:Confirm()                     -- COMMODITY_PURCHASE_SUCCEEDED
    Pay(474)
    AHBuys:Confirm(91)                   -- AUCTION_HOUSE_PURCHASE_COMPLETED
    Pay(20000)
    Both("shaker clicked before the leather's answer")
    check("the marked leather carries its own price", MarkedOf(LEATHER), "6 for 474")
    check("the marked shaker carries its own price", MarkedOf(SHAKER), "1 for 20000")

    -- A again, the gold leaving before either answer.
    Begin()
    BuyLeather()
    AHBuys:OnPlaceBid(91, 20000)
    Pay(474)
    Pay(20000)
    AHBuys:Confirm()
    AHBuys:Confirm(91)
    Both("gold before the answers")

    -- A again, the shaker's gold leaving first.
    Begin()
    BuyLeather()
    AHBuys:OnPlaceBid(91, 20000)
    Pay(20000)
    AHBuys:Confirm(91)
    Pay(474)
    AHBuys:Confirm()
    Both("the shaker's gold first")

    -- B: the shaker goes through before its gold leaves, then the leather.
    Begin()
    AHBuys:OnPlaceBid(91, 20000)
    AHBuys:Confirm(91)
    BuyLeather()
    Pay(20000)
    AHBuys:Confirm()
    Pay(474)
    Both("leather bought while the shaker's gold was on its way")
    check("the marked shaker is repriced with its own gold", MarkedOf(SHAKER), "1 for 20000")

    -- B again, both prices leaving in one change of gold.
    Begin()
    AHBuys:OnPlaceBid(91, 20000)
    AHBuys:Confirm(91)
    BuyLeather()
    AHBuys:Confirm()
    Pay(20474)
    Both("both prices leaving at once")

    -- B again, the shaker's gold never seen leaving: its buyout stands.
    Begin()
    AHBuys:OnPlaceBid(91, 20000)
    AHBuys:Confirm(91)
    clock = clock + AHBuys.SETTLE_WINDOW + 1
    BuyLeather()
    AHBuys:Confirm()
    Pay(474)
    check("a shaker whose gold was missed keeps its buyout", CostOf(SHAKER), "1 for 20000")
    check("and the leather its own gold", CostOf(LEATHER), "6 for 474")

    -- A failed leather leaves the shaker waiting.
    Begin()
    BuyLeather()
    AHBuys:OnPlaceBid(91, 20000)
    AHBuys:Fail("commodity")             -- COMMODITY_PURCHASE_FAILED
    AHBuys:Confirm(91)
    Pay(20000)
    check("a failed leather leaves the shaker's buy", CostOf(SHAKER), "1 for 20000")
    check("and the leather never counts", AHBuys:GetPending(LEATHER), 0)

    ns.MethodProfit, ns.DisenchantBuys, ns.DisenchantLedger = nil, nil, nil
    C_AuctionHouse = nil
end

print("")
print("gold that leaves in parts")

do
    local CARD = 19273
    local EACH = 130000
    local costs = {}
    ns.MethodProfit = { NoteBought = function(_, itemID, quantity, paid)
        costs[#costs + 1] = { itemID = itemID, quantity = quantity, paid = paid }
    end }
    local function CostOf()
        if #costs == 0 then return "none" end
        local parts = {}
        for _, c in ipairs(costs) do parts[#parts + 1] = c.quantity .. " for " .. tostring(c.paid) end
        return table.concat(parts, ", ")
    end
    local listings
    local key = { itemID = CARD }
    local function Begin(n)
        Reset()
        costs = {}
        money = 1000000
        listings = {}
        for i = 1, n do
            listings[i] = { auctionID = 700 + i, quantity = 1, buyoutAmount = EACH, itemKey = key }
        end
        C_AuctionHouse = {
            GetNumItemSearchResults = function() return #listings end,
            GetItemSearchResultInfo = function(_, i) return listings[i] end,
        }
        AHBuys:OnItemResults(key)
    end
    local function Pay(amount)
        money = money - amount
        AHBuys:OnMoney()
    end
    -- The game's window: the quote, then Buy Now.
    local function AskThree()
        AHBuys:OnStartCommodities(CARD, 3)
        AHBuys:OnPriceUpdated(EACH, 3 * EACH)
        AHBuys:OnConfirmCommodities(CARD, 3)
    end

    Begin(0)
    AHBuys:OnStartCommodities(CARD, 1)
    AHBuys:OnPriceUpdated(EACH, EACH)
    AHBuys:OnConfirmCommodities(CARD, 1)
    Pay(EACH)
    AHBuys:Confirm()
    check("one card for 13g costs 13g", CostOf(), "1 for 130000")

    Begin(0)
    AskThree()
    AHBuys:Confirm()
    Pay(EACH) Pay(EACH) Pay(EACH)
    check("three cards, answer first, gold in three parts", CostOf(), "3 for 390000")

    Begin(0)
    AskThree()
    Pay(EACH)
    AHBuys:Confirm()
    Pay(EACH) Pay(EACH)
    check("three cards, answer after the first part", CostOf(), "3 for 390000")

    Begin(0)
    AskThree()
    Pay(EACH) Pay(EACH) Pay(EACH)
    AHBuys:Confirm()
    check("three cards, every part before the answer", CostOf(), "3 for 390000")
    check("and counted once", AHBuys:GetPending(CARD), 3)

    Begin(0)
    AskThree()
    Pay(3 * EACH)
    AHBuys:Confirm()
    check("three cards, gold at once", CostOf(), "3 for 390000")

    -- Blackthornes UI's Buy tab: the same calls, and the game may send the
    -- price again after the Confirm click.
    Begin(0)
    AHBuys:OnStartCommodities(CARD, 3)
    AHBuys:OnPriceUpdated(EACH, 3 * EACH)
    AHBuys:OnConfirmCommodities(CARD, 3)
    AHBuys:OnPriceUpdated(EACH, 3 * EACH)
    AHBuys:Confirm()
    Pay(EACH) Pay(EACH) Pay(EACH)
    check("Blackthornes UI: three cards, gold in parts", CostOf(), "3 for 390000")

    -- Three buys of one card in a row, each its own listing (either window).
    Begin(3)
    for i = 1, 3 do AHBuys:OnPlaceBid(700 + i, EACH) end
    Pay(EACH) Pay(EACH) Pay(EACH)
    for i = 1, 3 do AHBuys:Confirm(700 + i) end
    check("three buyouts in a row", CostOf(), "1 for 130000, 1 for 130000, 1 for 130000")

    -- Less left than the quote and no more comes: that is what it cost.
    Begin(0)
    AskThree()
    AHBuys:Confirm()
    Pay(2 * EACH)
    check("part of the gold: nothing written yet", CostOf(), "none")
    clock = clock + AHBuys.SETTLE_WINDOW + 1
    AHBuys:DropStale()
    check("then the gold that left", CostOf(), "3 for 260000")

    -- No answer ever comes, and less than the quote left.
    Begin(0)
    AskThree()
    Pay(2 * EACH)
    check("no answer, part of the gold: not counted yet", AHBuys:GetPending(CARD), 0)
    clock = clock + AHBuys.CONFIRM_WINDOW + 1
    AHBuys:DropStale()
    check("then it went through", AHBuys:GetPending(CARD), 3)
    check("for the gold that left", CostOf(), "3 for 260000")

    ns.MethodProfit = nil
    C_AuctionHouse = nil
end

print("")
print("Made For takes what was paid, in either window")

do
    ns.Config.GetRealmKey = function() return "Realm-A" end
    ns.Util.IsBoundOnPickup = function() return false end
    assert(loadfile(lfs_cwd .. "/Logic/MethodProfit.lua"))("Blackthornes_TS", ns)
    assert(loadfile(lfs_cwd .. "/Logic/CraftedCost.lua"))("Blackthornes_TS", ns)
    local G = 10000
    local function MadeForBolt(buy)
        Reset()
        ns.db.methodLog, ns.db.craftedCosts = nil, nil
        money = 1000000
        LOWEST[CLOTH] = 1 * G
        buy()
        money = money - 20 * G
        AHBuys:OnMoney()
        clock = clock + 3600
        LOWEST[CLOTH] = 3 * G                    -- the market went up
        local each = ns.CraftedCost:NoteCraft(BOLT_RECIPE)
        LOWEST[CLOTH] = 10
        return each
    end

    -- The game's window: the quote, then Buy Now.
    check("game's window: a bolt from 1g Linen is 2g", MadeForBolt(function()
        AHBuys:OnStartCommodities(CLOTH, 20)
        AHBuys:OnPriceUpdated(1 * G, 20 * G)
        AHBuys:OnConfirmCommodities(CLOTH, 20)
        AHBuys:Confirm()
    end), 2 * G)

    -- Blackthornes UI's Buy tab: the price may come again after Confirm.
    check("Blackthornes UI: a bolt from 1g Linen is 2g", MadeForBolt(function()
        AHBuys:OnStartCommodities(CLOTH, 20)
        AHBuys:OnPriceUpdated(1 * G, 20 * G)
        AHBuys:OnConfirmCommodities(CLOTH, 20)
        AHBuys:OnPriceUpdated(1 * G, 20 * G)
        AHBuys:Confirm()
    end), 2 * G)

    check("never bought: at its worth", (function()
        Reset()
        ns.db.methodLog, ns.db.craftedCosts = nil, nil
        LOWEST[CLOTH] = 3 * G
        local each = ns.CraftedCost:NoteCraft(BOLT_RECIPE)
        LOWEST[CLOTH] = 10
        return each
    end)(), 6 * G)

    ns.MethodProfit, ns.CraftedCost, ns.BuyLog = nil, nil, nil
    ns.db.methodLog, ns.db.craftedCosts = nil, nil
    ns.Config.GetRealmKey, ns.Util.IsBoundOnPickup = nil, nil
end

print("")
print("mail not counted as stock")

do
    Reset()
    Queue:Add(BOLT_RECIPE, 10)
    Buy(CLOTH, 12)
    settings.countMailAsStock = false
    check("purchases in the mail are left out too", Line(CLOTH).shortfall, 20)
    settings.countMailAsStock = true
    check("and come back when it is on", Line(CLOTH).shortfall, 8)
end

print("")
print("kept small")

do
    Reset()
    for _ = 1, AHBuys.MAX_KEPT + 5 do Buy(CLOTH, 1) end
    check("never more than the cap kept", #record.ahBuys, AHBuys.MAX_KEPT)
    clock = clock + AHBuys.MAX_AGE + 1
    AHBuys:Prune()
    check("and nothing older than auction mail lasts", #record.ahBuys, 0)
end

ns.db.queue = {}
for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
if failed > 0 then
    error(string.format("FAIL -- %d of %d auction buy checks wrong", failed, passed + failed))
end
print(string.format("PASS -- auction buys in the mail count toward the queue (%d checks)", passed))
