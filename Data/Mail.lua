-- Blackthornes Tradeskills -- Data/Mail.lua
-- The mailbox: stock you own but cannot see, and the record of what sold.
--
-- Two jobs, deliberately independent of each other.
--
-- The first is stock. An auction that expires comes back as mail, and until you
-- collect it that item is counted nowhere: it has dropped off your auctions and
-- it is not in your bags yet. The Profit tab would cheerfully tell you to craft
-- more of something already on its way home. Anything sitting in the mailbox is
-- yours, so it counts.
--
-- The second is reconciliation. A listing leaves and something comes back --
-- either gold, because it sold, or the item, because it did not. Nothing in the
-- addon recorded which. Owned auctions are read fresh each time, so a sale and
-- an expiry look identical: the listing is simply gone. This keeps a ledger, so
-- "the Profit tab said 3s profit" can be checked against what the auction house
-- actually paid.
--
-- The stock half needs no interpretation at all -- an item in the mailbox is an
-- item in the mailbox. The ledger half has to work out WHY a mail arrived, and
-- that rests on the client exposing its own auction mail subjects. Where it
-- does not, the stock half still works and the ledger simply records less;
-- `/bts mail` reports which of the two you are getting.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Mail = ns.NewModule("Mail")

local Util = ns.Util

-- Attachment slots on one mail. Read from the client where it says, because a
-- walk that stops short silently loses stock -- the same failure the reagent
-- bag had in Data/Inventory.lua.
local MAX_ATTACHMENTS = tonumber(_G.ATTACHMENTS_MAX_RECEIVE) or 16

-- Ledger entries kept per realm: every one from the last LEDGER_KEEP_DAYS, up
-- to MAX_LEDGER. A busy seller filled the old 400 in a day or three. Each
-- entry is small, so two thousand weigh little. A player back from a long
-- break still keeps their last LEDGER_KEEP_ANYWAY.
local MAX_LEDGER = 2000
local LEDGER_KEEP_DAYS = 60
local LEDGER_KEEP_ANYWAY = 400

--------------------------------------------------------------------------------
-- Storage
--------------------------------------------------------------------------------

--- Mailbox contents are per character, like bags and bank: your other
--- character's mailbox is not something you can reach.
local function GetRecord(create)
    return ns.Recipes:GetCharacterRecord(create)
end

--- The realm's ledger of what sold and what came back.
--
-- Per realm rather than per character because it is a record of the market,
-- and each entry names the character it happened to anyway.
function Mail:GetLedger()
    if not ns.db then return { entries = {}, seen = {} } end

    local realmKey = ns.Config:GetRealmKey()

    ns.db.mailLedger = ns.db.mailLedger or {}
    ns.db.mailLedger[realmKey] = ns.db.mailLedger[realmKey] or { entries = {}, seen = {} }

    local ledger = ns.db.mailLedger[realmKey]
    ledger.entries = ledger.entries or {}
    ledger.seen = ledger.seen or {}

    return ledger
end

--------------------------------------------------------------------------------
-- Counts
--------------------------------------------------------------------------------

--- itemID -> how many sit in this character's mailbox, as last read.
--
-- Cached, because the inbox is only readable while standing at a mailbox. Same
-- shape as the bank snapshot in Data/Inventory.lua and for the same reason.
function Mail:GetCounts()
    local record = GetRecord(false)
    return (record and record.mail) or {}
end

--- How many of an item are waiting in the mailbox.
--
-- Zero when the player has turned mail off as a stock source, so every caller
-- respects the setting without having to know about it.
function Mail:GetCount(itemID)
    if not itemID then return 0 end
    if ns.Config:Get("countMailAsStock") == false then return 0 end

    return self:GetCounts()[itemID] or 0
end

--- When the mailbox was last read, or nil if never.
function Mail:GetAge()
    local record = GetRecord(false)
    if not record or not record.mailAt then return nil end
    return time() - record.mailAt
end

--- Has the mailbox been opened since logging in?
--
-- A snapshot from yesterday is better than nothing, but a player deciding
-- whether to craft another twenty should know which they are looking at.
function Mail:HasReadThisSession()
    return self.readThisSession == true
end

--------------------------------------------------------------------------------
-- Reading the inbox
--------------------------------------------------------------------------------

--- The itemID on an attachment, and how many of it.
--
-- The item id comes from the link rather than the return values, because
-- `GetInboxItem` has had two different shapes: the older one returns
-- (name, texture, count, ...) and the newer one (name, itemID, texture, count,
-- ...). Both are numbers in the second slot, so the returns alone cannot tell
-- you which client you are on.
--
-- The link settles it. Parse the id out of the link, then look at what the
-- second return actually is: if it equals that id, this is the newer shape and
-- the count is fourth; otherwise it is the older shape and the count is third.
-- That is a real test of which client this is rather than an assumption about
-- it, which is the whole point.
--
-- @return itemID, count -- itemID nil when the attachment is not readable yet
function Mail:ReadAttachment(index, slot)
    local itemID

    if Util.HasFunction("GetInboxItemLink") then
        local ok, link = pcall(GetInboxItemLink, index, slot)
        if ok and link then
            itemID = tonumber(link:match("item:(%d+)"))
        end
    end

    if not Util.HasFunction("GetInboxItem") then
        return itemID, itemID and 1 or nil
    end

    local ok, _, second, third, fourth = pcall(GetInboxItem, index, slot)
    if not ok then return itemID, itemID and 1 or nil end

    -- No link to check against: fall back to the newer shape, which is what
    -- this client's interface number says it should be, and record that the
    -- guess was made so the diagnostic can show it.
    if not itemID then
        if type(second) == "number" then
            self.shapeUnknown = true
            return second, tonumber(fourth) or 1
        end
        return nil, nil
    end

    if second == itemID then
        self.attachmentShape = "itemID second"
        return itemID, tonumber(fourth) or 1
    end

    self.attachmentShape = "count third"
    return itemID, tonumber(third) or 1
end

--- Whether a mail goes back to its sender when it runs out, rather than
-- being gone for good. The game's own answer when it has one
-- (InboxItemCanDelete), else its rule: a player's mail that carries money
-- or items and has not been sent back once already goes back.
function Mail.GoesBack(index, money, itemCount, wasReturned, canReply)
    if type(InboxItemCanDelete) == "function" then
        local ok, canDelete = pcall(InboxItemCanDelete, index)
        if ok and canDelete ~= nil then return not canDelete end
    end
    local carries = (tonumber(money) or 0) > 0 or (tonumber(itemCount) or 0) > 0
    return carries and canReply and not wasReturned and true or false
end

-- Mail that runs out within this many days counts as running out soon
-- (Butler's "Mail Running Out", 2026-11-09).
Mail.SOON_DAYS = 3

--- What runs out soon in a reading of the inbox: the soonest days left of
-- any mail, how many mails there are, how many run out within SOON_DAYS,
-- and how many of those go back to the sender or are gone for good.
function Mail.Expiry(mails)
    local summary = { count = 0, soon = 0, returns = 0, gone = 0 }
    for _, mail in ipairs(mails or {}) do
        summary.count = summary.count + 1
        local left = tonumber(mail.daysLeft)
        if left then
            if not summary.soonest or left < summary.soonest then
                summary.soonest = left
            end
            if left <= Mail.SOON_DAYS then
                summary.soon = summary.soon + 1
                if mail.goesBack then
                    summary.returns = summary.returns + 1
                else
                    summary.gone = summary.gone + 1
                end
            end
        end
    end
    return summary
end

--- Everything the inbox is showing right now.
--
-- @return mails, complete, more, total
--   mails    array of { index, sender, subject, money, cod, daysLeft,
--                       attachments = { {itemID, count}, ... }, pending }
--   complete false when an attachment has not loaded yet, so the caller knows
--            this reading is not the final word on what is there
--   more     true when the server holds more mail than the box is showing
--            (it shows 50 at most; the rest come in as mail is taken)
--   total    how many mails the server holds, or nil when it doesn't say
function Mail:ReadInbox()
    local mails, complete = {}, true

    if not Util.HasFunction("GetInboxNumItems") then return mails, false, false end

    local ok, count, total = pcall(GetInboxNumItems)
    if not ok or not count then return mails, false, false end

    local more, held = false, nil
    pcall(function()
        more = tonumber(total) ~= nil and tonumber(total) > tonumber(count)
        held = tonumber(total)
    end)

    for index = 1, count do
        local mail = { index = index, attachments = {} }

        if Util.HasFunction("GetInboxHeaderInfo") then
            local infoOk, _, _, sender, subject, money, cod, daysLeft, itemCount,
                _, wasReturned, _, canReply = pcall(GetInboxHeaderInfo, index)

            if infoOk then
                mail.sender = sender
                mail.subject = subject
                mail.money = tonumber(money) or 0
                mail.cod = tonumber(cod) or 0
                mail.daysLeft = tonumber(daysLeft)
                mail.itemCount = tonumber(itemCount) or 0
                mail.goesBack = Mail.GoesBack(index, mail.money, mail.itemCount,
                    wasReturned, canReply)
            end
        end

        local declared = mail.itemCount or 0

        -- Every slot, not the first `declared` of them. Attachments keep their
        -- slot numbers: take the first stack of three from a mail and the two
        -- left are in slots 2 and 3, so a walk of slots 1 and 2 found one,
        -- called the mail "still loading" for ever and never counted the third.
        for slot = 1, (declared > 0 and MAX_ATTACHMENTS or 0) do
            local itemID, quantity = self:ReadAttachment(index, slot)

            if itemID then
                mail.attachments[#mail.attachments + 1] =
                    { itemID = itemID, quantity = quantity or 1 }
            end
        end

        -- The client loads attachments lazily. A mail whose attachments are
        -- declared but not yet readable is not "a mail with no items" -- it is
        -- a mail we cannot see into yet, and treating the two the same would
        -- both undercount stock and write a wrong ledger entry.
        if declared > 0 and #mail.attachments < declared then
            mail.pending = true
            complete = false
        end

        mails[#mails + 1] = mail
    end

    return mails, complete, more, held
end

--- Read the mailbox once the burst of inbox events is over.
function Mail:ReadSoon()
    if self.readTimer then return end
    if not C_Timer or type(C_Timer.NewTimer) ~= "function" then
        self:Read()
        return
    end
    self.readTimer = C_Timer.NewTimer(0.2, function()
        Mail.readTimer = nil
        Mail:Read()
    end)
end

--- Read the mailbox and store what it holds.
--
-- Local reads only, nothing throttled, safe to call on every inbox update.
function Mail:Read()
    if not Util.HasFunction("GetInboxNumItems") then return end

    local mails, complete, more, total = self:ReadInbox()

    -- An empty list before the server has answered the mailbox's first inbox
    -- request is not an empty mailbox. Trusting it emptied the stock counts
    -- and forgot every mail already recorded, so the next update wrote each
    -- sale down a second time.
    -- The same holds when the mailbox was shut before the server answered:
    -- bumping one and pressing Escape used to land here with nothing listed.
    if #mails == 0 and not self.inboxUpdatedThisVisit then
        ns.Debug("mailbox: nothing listed yet, waiting for the inbox")
        return
    end

    local counts, money = {}, 0
    for _, mail in ipairs(mails) do
        -- Gold waiting in the box (2026-11-10): Butler checks a gold
        -- top-up it filled against it, so one already taken stops showing
        -- as on its way. Cash on delivery is what you pay, not gold here.
        money = money + (tonumber(mail.money) or 0)
        -- A COD mail's items are not yours until you pay, and Take Next
        -- Batch leaves them (the audit, 2026-12-07).
        if (tonumber(mail.cod) or 0) == 0 then
            for _, attachment in ipairs(mail.attachments) do
                counts[attachment.itemID] =
                    (counts[attachment.itemID] or 0) + attachment.quantity
            end
        end
    end

    local record = GetRecord(true)
    if not record then return end

    record.mail = counts
    record.mailAt = time()
    record.mailExpiry = Mail.Expiry(mails)
    record.mailMoney = money
    self.readThisSession = true
    self.lastComplete = complete

    self.newSales = nil
    self:Reconcile(mails, complete, total)
    if self.newSales and ns.SaleAlarm and ns.SaleAlarm.RestockFromMail then
        pcall(ns.SaleAlarm.RestockFromMail, ns.SaleAlarm, self.newSales)
    end
    self.newSales = nil

    -- A craft whose listings have all run out can now be judged: back in
    -- the mail, or sold (Logic/SellOut.lua).
    if ns.SellOut then pcall(ns.SellOut.MailRead, ns.SellOut, complete and not more) end

    -- Auction purchases taken out of the mail stop counting as on their way.
    if ns.AHBuys then pcall(ns.AHBuys.Reconcile, ns.AHBuys, mails, complete, more) end

    -- Only a full reading can say a sale's mail is gone, and only one with
    -- every sale priced: one waiting on its amount is not in the ledger yet.
    -- An empty box the server has not answered for yet never gets here. Nor
    -- does a box holding back mail past the 50 it shows: a heavy seller's
    -- sale mail is often in the part not shown yet.
    if complete and not more and (self.awaitingAmount or 0) == 0 then
        self:SweepHeard(mails)
    end

    -- What left the mailbox since the last reading is what was collected,
    -- which is what the report after a mailbox visit is made of.
    if ns.MailHaul then ns.MailHaul:Observe(mails, complete) end

    ns.Debug(("mailbox: %d mail(s), %d item stack(s)%s"):format(
        #mails, Util.Count(counts), complete and "" or " (still loading)"))

    if ns.UI then ns.UI:OnInventoryUpdated() end
end

--------------------------------------------------------------------------------
-- Classifying auction mail
--------------------------------------------------------------------------------

--- Turn one of the client's own mail subject formats into a Lua pattern.
--
-- The subjects are localised, so the English strings are no use. The client
-- carries its own -- AUCTION_SOLD_MAIL_SUBJECT and friends -- in whatever
-- language it is running, and matching against those works everywhere and
-- breaks nowhere. Where the global is missing the matcher is simply absent and
-- that kind of mail goes unclassified rather than being guessed at.
local function SubjectPattern(format)
    if type(format) ~= "string" then return nil end

    -- Escape everything the pattern language would otherwise read, then put the
    -- item name capture back where the %s was.
    local escaped = format:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    local pattern = escaped:gsub("%%%%s", "(.+)")

    return "^" .. pattern
end

-- Logic/MailHaul.lua classifies mail for the collection report the same way.
Mail.SubjectPattern = SubjectPattern

local subjectMatchers

--- Matchers for the three ways an auction ends, built once from the client.
local function GetMatchers()
    if subjectMatchers then return subjectMatchers end

    subjectMatchers = {
        { kind = "sold",     pattern = SubjectPattern(_G.AUCTION_SOLD_MAIL_SUBJECT) },
        { kind = "expired",  pattern = SubjectPattern(_G.AUCTION_EXPIRED_MAIL_SUBJECT) },
        { kind = "removed",  pattern = SubjectPattern(_G.AUCTION_REMOVED_MAIL_SUBJECT) },
    }

    return subjectMatchers
end

--- Let the tests rebuild the matchers after changing the client's globals.
function Mail:InvalidateMatchers()
    subjectMatchers = nil
end

--- What kind of auction mail this is, and the item name in its subject.
-- @return kind ("sold"|"expired"|"removed"), itemName -- both nil if it is not
--         auction mail, or if this client does not expose the subjects
function Mail:Classify(mail)
    if not mail or type(mail.subject) ~= "string" then return nil end

    for _, matcher in ipairs(GetMatchers()) do
        if matcher.pattern then
            local name = mail.subject:match(matcher.pattern)
            if name then return matcher.kind, name end
        end
    end

    return nil
end

--- The seller's invoice, where the client has one.
--
-- This is the honest source for a sale: the amount actually bid, the deposit
-- handed back and the cut the auction house took, rather than a single lump of
-- gold that has to be guessed apart.
-- @return table or nil
function Mail:ReadInvoice(index)
    if not Util.HasFunction("GetInboxInvoiceInfo") then return nil end

    local ok, invoiceType, itemName, playerName, bid, _, deposit, consignment,
        moneyDelay, _, _, count = pcall(GetInboxInvoiceInfo, index)

    if not ok or not invoiceType then return nil end

    return {
        invoiceType = invoiceType,
        itemName = itemName,
        buyer = playerName,
        bid = tonumber(bid),
        deposit = tonumber(deposit),
        cut = tonumber(consignment),
        -- How long the auction house is still holding the gold for. While that
        -- runs, the mail's own money field reads zero.
        moneyDelay = tonumber(moneyDelay),
        -- How many were in the stack, where the client says (the retail
        -- engine's eleventh value). Not yet seen on Forever.
        count = Mail.InvoiceCount(count),
    }
end

--- A stack size from the invoice, or nil for anything that isn't one.
function Mail.InvoiceCount(value)
    local n = tonumber(value)
    if n and n >= 1 and n < 100000 and n == math.floor(n) then return n end
    return nil
end

--- What a sale actually put in your pocket.
--
-- The header's money is the ground truth once it is there, so it wins. But a
-- sale whose gold is still being held reads zero in the header while the
-- invoice already knows the numbers, and recording that as a sale for nothing
-- is how the ledger came to say "sold Linen Reagent Bag for 0c".
--
-- So fall back to the invoice arithmetic: what the buyer bid, less the cut the
-- auction house takes, plus the deposit handed back because it sold.
--
-- @return amount, estimated -- amount nil when neither source can say yet
local function SaleAmount(mail, invoice)
    local money = tonumber(mail.money) or 0
    if money > 0 then return money, false end

    if invoice and invoice.bid then
        return invoice.bid - (invoice.cut or 0) + (invoice.deposit or 0), true
    end

    return nil, false
end

--------------------------------------------------------------------------------
-- The ledger
--------------------------------------------------------------------------------

--- The part of it that reads the same before the attachments have loaded.
local function Prefix(mail)
    return table.concat({ tostring(mail.sender or "?"), tostring(mail.subject or "?"),
        tostring(mail.cod or 0) }, "|")
end

--- A stable identity for one mail.
--
-- Mail has no id, and indices shuffle as mail is taken, so identity has to be
-- built out of what a mail is rather than where it sits. Two genuinely
-- identical mails collide on purpose: they are counted rather than matched, so
-- a collision is handled by arithmetic instead of being a bug.
-- Money is deliberately NOT part of this. It was, and that was a bug: the gold
-- on a sale is held for a while and the header reads zero until it is released,
-- so the same mail fingerprinted one way before the payout and another way
-- after, and the ledger wrote the sale down twice. Identity has to be the
-- things about a mail that cannot change while it sits in the box.
local function Fingerprint(mail)
    local parts = { Prefix(mail) }

    -- Attachments in a fixed order, so the same mail fingerprints the same way
    -- however the client happens to hand back its slots.
    local stacks = {}
    for _, attachment in ipairs(mail.attachments) do
        stacks[#stacks + 1] = ("%d:%d"):format(attachment.itemID, attachment.quantity)
    end
    table.sort(stacks)

    parts[#parts + 1] = table.concat(stacks, ",")

    return table.concat(parts, "|")
end

--- An itemID for a name the auction house gave us.
--
-- A sale leaves no attachment -- the item is gone -- so the invoice's item name
-- is all there is to go on. Resolved against what the addon already knows
-- about, which is every recipe output it has cached. An unresolved name is
-- still recorded, by name, rather than dropped.
--- { [name] = itemID } for every crafted item the client already holds,
--- kept for the frame it was built in (GetTime does not move in a frame).
function Mail:OutputNames()
    local ok, now = pcall(function() return GetTime() end)
    now = ok and now or nil
    local kept = self.outputNames
    if kept and now and kept.at == now then return kept.names end

    -- Only each recipe's output is read, so the list that copies nothing
    -- is asked: GetAccountWide copies every recipe of every character, and
    -- this ran once for each name not yet matched (a slow frame five
    -- seconds after login, 2026-11-26).
    local source = ns.Recipes:GetAccountWideOutputs()

    -- Only items the client already holds are looked at. Asking about one it
    -- does not would fetch it into the small item cache, and a walk over
    -- hundreds of outputs for every new sale pushed bag items out of it.
    local canAsk = Util.HasFunction("C_Item.IsItemDataCachedByID")

    -- Each output once.
    local names, seen = {}, {}
    for _, recipe in pairs(source) do
        local itemID = type(recipe) == "table" and recipe.outputItemID
        if itemID and not seen[itemID] then
            seen[itemID] = true
            local cached = true
            if canAsk then
                local asked, answer = pcall(C_Item.IsItemDataCachedByID, itemID)
                cached = asked and answer == true
            end
            if cached then
                local got, itemName = pcall(C_Item.GetItemInfo, itemID)
                if got and type(itemName) == "string" and names[itemName] == nil then
                    names[itemName] = itemID
                end
            end
        end
    end

    self.outputNames = { at = now, names = names }
    return names
end

function Mail:ResolveItemName(name)
    if not name or name == "" then return nil end

    self.nameCache = self.nameCache or {}
    if self.nameCache[name] ~= nil then
        return self.nameCache[name] or nil
    end

    -- A stack's mail names it with its count ("Silk Cloth (20)"), which no
    -- item is called. The plain name is what is looked for.
    local wanted = Mail.PlainName(name) or name
    local found

    -- The crafted items the client holds, by name. Built once a frame:
    -- a mailbox read asks for every sale it cannot name yet, and each
    -- asking walked every recipe's output again (2026-12-04).
    found = self:OutputNames()[wanted]

    -- Not something you craft (cloth, shards, bars): the game knows an item
    -- by name once it is in its item cache, as anything you posted is. A
    -- name can't make it fetch anything, so this costs the cache nothing.
    local getInfo = not found and C_Item and C_Item.GetItemInfo
    if getInfo then
        local ok, itemName, link = pcall(getInfo, wanted)
        if ok and itemName == wanted and type(link) == "string" then
            found = tonumber(link:match("item:(%d+)"))
        end
    end

    -- Only a hit is remembered. The name of an item the client has not cached
    -- yet comes back nil, and a miss remembered for the session would leave
    -- every later sale of that item filed by name only. This runs once per
    -- new sale, not per redraw, so the walk is affordable.
    if found then self.nameCache[name] = found end

    return found
end

--- A sale filed by name only gets its item once the game loads that item.
--
-- A sale mail names its item but has no attachment, and ResolveItemName only
-- looks at items the game already holds. So a crafted item sold before the
-- game had loaded it was filed by name. GET_ITEM_INFO_RECEIVED calls this for
-- each item the game loads for any reason (bags, tooltips, a scan), which
-- fills those sales in without asking the game to load anything itself.
function Mail:FillItemID(itemID)
    if type(itemID) ~= "number" or not ns.db then return end

    local ledger = self:GetLedger()

    -- The names still waiting, worked out again only when the ledger gains
    -- an entry. Nothing waiting is the usual case, and costs nothing.
    local last = ledger.entries[#ledger.entries]
    local key = #ledger.entries .. "|" .. tostring(last and last.t or 0)
    if self.unresolvedFor ~= ledger or self.unresolvedKey ~= key then
        self.unresolved = {}
        for _, entry in ipairs(ledger.entries) do
            local plain = not entry.itemID and Mail.PlainName(entry.name)
            if plain then self.unresolved[plain] = true end
        end
        self.unresolvedFor, self.unresolvedKey = ledger, key
    end

    -- Any item, not only crafted ones: cloth, shards and bars sold from the
    -- bags were filed by name too, and showed with no icon or link.
    if not next(self.unresolved) then return end

    -- The game just loaded this item, so reading its name asks for nothing.
    local ok, name = pcall(C_Item.GetItemInfo, itemID)
    if not ok or type(name) ~= "string" or not self.unresolved[name] then return end

    local filled = 0
    for _, entry in ipairs(ledger.entries) do
        if not entry.itemID and Mail.PlainName(entry.name) == name then
            entry.itemID = itemID
            filled = filled + 1
        end
    end

    self.unresolved[name] = nil
    if filled > 0 and self.NamesMoved then self:NamesMoved() end
    self.nameCache = self.nameCache or {}
    self.nameCache[name] = itemID
    ns.Debug(("mail: %d sale(s) of %s now know their item"):format(filled, name))
end

-- How many days the auction house's mail stays in the box. daysLeft counts
-- down from here, so it also says when the mail was sent.
local AUCTION_MAIL_DAYS = 30

--- Record what a new mail tells us, if anything.
local function Describe(mail, kind, itemName, invoice)
    local entry = {
        t = time(),
        kind = kind,
        who = ns.Config:GetCharacterKey(),
        name = itemName,
    }

    if kind == "sold" then
        local amount, estimated = SaleAmount(mail, invoice)

        entry.net = amount
        entry.estimated = estimated or nil

        if invoice then
            entry.gross = invoice.bid
            entry.deposit = invoice.deposit
            entry.cut = invoice.cut
            entry.name = invoice.itemName or entry.name
            entry.buyer = invoice.buyer
        end

        entry.itemID = ns.Mail:ResolveItemName(entry.name) or ns.Mail:NameIndex()[entry.name]

        -- How many sold. A stack was counted as one, so its cost came out a
        -- fraction of what it was. The invoice says where the client gives
        -- it; else the gold against the prices it was listed at.
        local units = invoice and invoice.count
        if not units and entry.itemID and entry.gross and ns.Auctions and ns.Auctions.UnitsSold then
            local ok, n = pcall(ns.Auctions.UnitsSold, ns.Auctions, entry.itemID, entry.gross)
            units = ok and n or nil
        end
        if units and units > 1 then entry.quantity = units end

        -- What one cost, as it stood when this sold, so a later craft or
        -- buy at a different price does not rewrite what this sale made:
        -- the last craft, or what was paid on the auction house when that
        -- came after it (CraftedCost:CostTheSale).
        if entry.itemID and ns.CraftedCost and ns.CraftedCost.CostTheSale then
            ns.CraftedCost:CostTheSale(entry)
        end
    else
        -- An expired or cancelled auction comes back as the item itself, so
        -- the attachment is the authority and the subject is only a label.
        local attachment = mail.attachments[1]

        if attachment then
            entry.itemID = attachment.itemID

            -- One listing can come back as several stacks in one mail. The
            -- first stack alone undercounted what came back.
            entry.quantity = 0
            for _, stack in ipairs(mail.attachments) do
                if stack.itemID == attachment.itemID then
                    entry.quantity = entry.quantity + (stack.quantity or 0)
                end
            end
        end

        -- Its deposit stays with the auction house. About what it was, from
        -- the deposit remembered for the item; the Sales tab takes it off.
        if (kind == "expired" or kind == "removed") and entry.itemID
            and ns.Profit and ns.Profit.DepositForListing then
            entry.lostDeposit = ns.Profit.DepositForListing(entry.itemID, math.max(1, entry.quantity or 1))
        end

        -- When it was sent back, which is when the auction ended. The inbox
        -- can be read long after, and Data/Auctions.lua needs to know whether
        -- the stack was still listed when your auctions were last read.
        -- Taken off a reading that had already left it out, 5 still listed
        -- read as none.
        if mail.daysLeft then
            local sent = entry.t - math.floor((AUCTION_MAIL_DAYS - mail.daysLeft) * 86400 + 0.5)
            entry.sent = math.min(entry.t, sent)
        end
    end

    return entry
end

--- A sale recorded while its gold was held, now paid: the estimated entry
--- for this same sale takes the mail's real amount.
--
-- Every paid sale mail comes through here on each inbox read, including ones
-- that were paid when first seen. Matching on the item name alone let one of
-- those settle a different, still-held sale of the same item with its own
-- amount. So the entry must also carry this mail's invoice estimate: that is
-- what it was written down as while the gold was held.
function Mail:SettleHeldSale(mail)
    local ledger = self:GetLedger()
    if not ledger or not ledger.entries then return end

    local invoice = self:ReadInvoice(mail.index)
    if not (invoice and invoice.bid) then return end

    -- The name as Describe wrote it down: the invoice's, which has no stack
    -- size in it, ahead of the subject's.
    local kind, itemName = self:Classify(mail)
    if kind ~= "sold" and invoice.invoiceType ~= "seller" then return end
    itemName = invoice.itemName or itemName

    local estimate = invoice.bid - (invoice.cut or 0) + (invoice.deposit or 0)

    for index = #ledger.entries, 1, -1 do
        local entry = ledger.entries[index]
        if entry.kind == "sold" and entry.estimated and entry.name == itemName
            and entry.net == estimate then
            entry.net = mail.money
            entry.estimated = nil
            return true
        end
    end
end

--- Is any sale in the ledger still written down with its gold held?
--- `memo` is one reading's: the ledger is walked again only after it grew.
function Mail.AnyHeldSale(ledger, memo)
    local entries = ledger and ledger.entries or {}
    local count = #entries
    if memo.count ~= count then
        memo.count, memo.held = count, false
        for index = count, 1, -1 do
            local entry = entries[index]
            if type(entry) == "table" and entry.kind == "sold" and entry.estimated then
                memo.held = true
                break
            end
        end
    end
    return memo.held
end

--- Fold a reading of the inbox into the ledger.
--
-- Works by difference, not by presence: for each fingerprint we hold the number
-- currently in the inbox, and record only the increase. Taking a mail drops the
-- count back, so an identical mail arriving later is recorded properly instead
-- of being mistaken for the one already seen.
--
-- The upshot is that re-reading the same inbox any number of times changes
-- nothing, which matters because MAIL_INBOX_UPDATE fires repeatedly and a
-- half-loaded inbox is a normal thing to be handed.
--- Which mails this character has already written down.
--
-- Kept per character. It was one list for the whole realm, and a mail
-- fingerprint does not say whose mailbox it is in: another character's
-- identical sale read as already seen and was never recorded, and a complete
-- reading by one character wiped the other's list, so its mails were written
-- down a second time on its next visit.
--
-- @return the list, and true when this character has none of its own yet
local function SeenFor(ledger, who)
    ledger.seenBy = ledger.seenBy or {}

    local seen = ledger.seenBy[who]
    if seen then return seen, false end

    -- First reading since lists were kept per character. The old shared list
    -- is the best start there is for the first character to read: it is right
    -- for whoever read last. It is used once. Copied to every character, it
    -- made a new character's first sale of an item on it read as already
    -- seen, and that sale was never written down. Everyone after the first
    -- starts empty, and AlreadyWritten finds the mails they wrote down before.
    seen = {}
    if not ledger.seenSeeded and next(ledger.seenBy) == nil then
        for key, count in pairs(ledger.seen or {}) do seen[key] = count end
    end
    ledger.seenSeeded = true
    ledger.seenBy[who] = seen
    return seen, true
end

--- On a character's first reading with its own list, a mail missing from the
--- old shared list may still have been written down before the shared list
--- lost it. An entry this character already has for the same thing counts
--- as that mail, once each, so the switch never writes a sale down twice.
--
-- The same thing means the same figure too. On the name alone, a sale
-- collected weeks ago passed a new sale of the same item off as written down,
-- and the new one never was. A sale's entry holds what the mail pays, or its
-- invoice's estimate while the gold was held. A return's entry holds what
-- came back, and the mail can only have lost stacks since. Before 0.16.0 it
-- held the first stack alone, so that counts as the same too.
--
-- Entries written before characters were keyed by GUID (2026-09-27) still
-- carry the old name-realm key, so that counts as this character too.
local function AlreadyWritten(entries, upTo, used, who, kind, name, mail, invoice)
    local legacy
    if ns.Config.GetLegacyCharacterKey then
        local ok, key = pcall(ns.Config.GetLegacyCharacterKey, ns.Config)
        if ok and type(key) == "string" then legacy = key end
    end

    local paid, estimate = tonumber(mail.money) or 0, nil
    if invoice and invoice.bid then
        estimate = invoice.bid - (invoice.cut or 0) + (invoice.deposit or 0)
    end

    local first = mail.attachments[1]
    local quantity = 0
    for _, stack in ipairs(mail.attachments) do
        if first and stack.itemID == first.itemID then quantity = quantity + (stack.quantity or 0) end
    end

    for index = upTo, 1, -1 do
        local entry = entries[index]
        local same
        if kind == "sold" then
            same = entry.net ~= nil and ((paid > 0 and entry.net == paid) or entry.net == estimate)
        else
            same = first ~= nil and entry.itemID == first.itemID
                and ((entry.quantity or 0) >= quantity or entry.quantity == first.quantity)
        end

        if same and not used[index] and (entry.who == who or (legacy and entry.who == legacy))
            and entry.kind == kind and entry.name == name then
            used[index] = true
            return true
        end
    end
    return false
end

--- A returned auction's mail with some of its stacks taken.
---
--- Its fingerprint lists the stacks, so taking one of three made it read as
--- a new mail, and the expiry was written down once per stack taken. It is
--- the same mail when an earlier one from the same sender with the same
--- subject held every stack this one holds and more, and that earlier one is
--- no longer in the box.
--
-- @param gone fingerprint -> how many of it were seen before but are not now
-- @return the earlier fingerprint, or nil
local function Split(key)
    local prefix, stacks = key:match("^(.*)|([^|]*)$")
    if not prefix then return nil end

    local counts = {}
    for stack in stacks:gmatch("[^,]+") do counts[stack] = (counts[stack] or 0) + 1 end
    return prefix, counts
end

local function ShrunkFrom(key, gone)
    local prefix, stacks = Split(key)
    if not prefix or next(stacks) == nil then return nil end

    for earlier, count in pairs(gone) do
        if count > 0 then
            local earlierPrefix, earlierStacks = Split(earlier)

            if earlierPrefix == prefix then
                local holdsAll, holdsMore = true, false

                for stack, n in pairs(stacks) do
                    if (earlierStacks[stack] or 0) < n then holdsAll = false break end
                end
                for stack, n in pairs(earlierStacks) do
                    if n > (stacks[stack] or 0) then holdsMore = true end
                end

                if holdsAll and holdsMore then return earlier end
            end
        end
    end

    return nil
end

--- Drop the oldest entries once there are more than MAX_LEDGER, or once they
--- are older than LEDGER_KEEP_DAYS, keeping at least LEDGER_KEEP_ANYWAY. Each
--- one dropped is handed to Profit by method, which keeps it small.
function Mail:TrimLedger(ledger, now)
    local entries = ledger and ledger.entries
    if type(entries) ~= "table" or #entries <= LEDGER_KEEP_ANYWAY then return end
    local cutoff = (tonumber(now) or time()) - LEDGER_KEEP_DAYS * 86400
    local drop = 0
    local count = #entries
    while count - drop > LEDGER_KEEP_ANYWAY do
        local oldest = entries[drop + 1]
        -- Oldest first, so the first one young enough ends the trim.
        if count - drop <= MAX_LEDGER and (tonumber(oldest and oldest.t) or 0) >= cutoff then break end
        drop = drop + 1
    end
    if drop == 0 then return end
    local keep = ns.MethodProfit and ns.MethodProfit.KeepOlderSale
    for i = 1, drop do
        if keep then pcall(keep, ns.MethodProfit, entries[i]) end
    end
    -- One shift, not a table.remove per entry.
    for i = 1, count - drop do entries[i] = entries[i + drop] end
    for i = count, count - drop + 1, -1 do entries[i] = nil end
end


--------------------------------------------------------------------------------
-- Mails pushed out of a full box
--------------------------------------------------------------------------------

-- The box lists the newest 50 mails and the server holds the rest. A new mail
-- pushes the oldest out of sight, and taking mail brings it back. It read as
-- gone, then as new, and its sale was written down twice.
--
-- A mail's place counted from the bottom of all the server holds never changes
-- while it is out of sight, and the total says how many are out of sight. So
-- the mails out of sight are kept as a list, and one that comes back is known
-- by its place. This is only done while every mail out of sight has been
-- written down. When anything doesn't fit, the list is dropped and a mail that
-- comes back counts as new: a sale counted twice is better than one missed.
--
-- `ledger.boxBy[who]` (never rename):
--   shown   the box as last read, newest first: { key, ends, known } for each
--           mail. known when it was written down itself, not only passed over
--           as a look-alike of one that was: its price may be another
--   hidden  the same for the mails out of sight, newest first. Nil when not
--           known
--   newest  when the newest mail seen so far runs out
--   most    the most mails the box has listed
--   at      when the list last read came in
--   spare   by fingerprint, how many that came back were not counted again,
--           less the mails passed over as an old look-alike that had just
--           been taken. Above 0, the next such mail is written down. Below
--           0, the next to come back counts as new. So the count never ends
--           up lower than if every mail that came back counted as new

-- Two readings of when one mail runs out can differ by this many seconds.
local SAME_MAIL = 120
-- And by this many when both were taken just after the server's list came in.
local JITTER = 10
local SAME_LIST = 2
-- A list with a mail this close to running out is dropped: once it is gone the
-- places below it have moved.
local RUNNING_OUT = 600
-- Mail with cash on delivery, and mail already read, runs out in 3 days. What
-- has longer left was sent with the full 30.
local SHORT_MAIL_DAYS = 3.1

--- Is this mail the one noted? One still loading goes by sender and subject.
local function IsNoted(mail, ends, noted)
    if not (noted and noted.key and noted.ends and ends) then return false end
    if math.abs(noted.ends - ends) > SAME_MAIL then return false end
    if mail.pending then return noted.key:match("^(.*)|[^|]*$") == Prefix(mail) end
    return noted.key == Fingerprint(mail)
end

--- The mails out of sight after this reading, or nil when that can't be said
--- for sure, with what the reading brought back and pushed out.
-- @return hidden, back { [mail] = key }, pushed { key, ... }
local function OutOfSight(box, mails, ends, total)
    local shown, hidden = box.shown, box.hidden
    if not (shown and hidden and total) then return nil, {}, {} end
    for _, noted in ipairs(hidden) do
        if noted.ends <= time() + RUNNING_OUT then return nil, {}, {} end
    end

    local count = #mails
    local out = total - count

    -- Fewer than the box can list, with more waiting: mail was just taken and
    -- the server has not sent the next list. The total may still count what
    -- was taken, so it says nothing yet.
    if out > 0 and count < box.most then
        if count <= #shown and out >= #hidden then return hidden, {}, {} end
        return nil, {}, {}
    end

    if out == #hidden then return hidden, {}, {} end

    if out < #hidden then
        local back = {}
        for place = out + 1, math.min(#hidden, total) do
            local index = total - place + 1
            local noted = hidden[#hidden - place + 1]
            if not IsNoted(mails[index], ends[index], noted) then return nil, {}, {} end
            back[mails[index]] = noted.key
        end
        local still = {}
        for i = #hidden - out + 1, #hidden do still[#still + 1] = hidden[i] end
        return still, back, {}
    end

    -- More out of sight than before. With nothing taken, `came` new mails sit
    -- on top and the old box follows, moved down by as many. Every mail still
    -- shown must fit that, and one must be older than anything that can have
    -- come since: then all below it is older too, and was seen.
    local came = total - #shown - #hidden
    if came < 1 or came >= count or not box.newest then return nil, {}, {} end
    local older = false
    for index, mail in ipairs(mails) do
        local full = (tonumber(mail.daysLeft) or 0) > SHORT_MAIL_DAYS
        if index <= came then
            if full and ends[index] < box.newest - JITTER then return nil, {}, {} end
        else
            if not IsNoted(mail, ends[index], shown[index - came]) then return nil, {}, {} end
            if full and ends[index] < box.newest - JITTER then older = true end
        end
    end
    if not older then return nil, {}, {} end

    local now, pushed = {}, {}
    for i = count - came + 1, #shown do
        local noted = shown[i]
        if not (noted.known and noted.ends) or noted.ends <= time() + RUNNING_OUT then return nil, {}, {} end
        now[#now + 1] = noted
        pushed[#pushed + 1] = noted.key
    end
    for _, noted in ipairs(hidden) do now[#now + 1] = noted end
    return now, {}, pushed
end

-- What was last read this session, by character:
-- { count, total, left = { [daysLeft] = true } }.
local lastRead = {}

--- Is this a new list from the server? If the client keeps the days left as
--- the server sent them, an old list read again gives the very same numbers,
--- and its mails would seem to run out later than they do.
local function NewList(who, mails, total)
    local before, left = lastRead[who], {}
    -- Only a new list can hold more than before.
    local new = before ~= nil and (#mails > before.count or (total or 0) > before.total)
    for _, mail in ipairs(mails) do
        if mail.daysLeft then
            left[mail.daysLeft] = true
            if not (before and before.left[mail.daysLeft]) then new = true end
        end
    end
    lastRead[who] = { count = #mails, total = total or 0, left = left }
    return new
end

--- The mails that were in the last reading too: { [mail] = as noted then }.
local function StillThere(box, mails, ends)
    local before, still = {}, {}
    for _, noted in ipairs(box.shown or {}) do
        if noted.key and noted.ends then
            before[noted.key] = before[noted.key] or {}
            table.insert(before[noted.key], noted)
        end
    end
    -- The closest first, so like sales a second apart don't change places.
    for apart = 0, SAME_LIST do
        for index, mail in ipairs(mails) do
            local list = not mail.pending and not still[mail] and ends[index] and before[Fingerprint(mail)]
            for i, noted in ipairs(list or {}) do
                if math.abs(noted.ends - ends[index]) == apart then
                    still[mail] = table.remove(list, i)
                    break
                end
            end
        end
    end
    return still
end

--- Is there a sale of this fingerprint with no amount yet? Counted as new, it
--- would hold back every sale like it until its gold came, and those taken
--- before then would never be written down.
local function AnyUnpriced(mails, key)
    for _, mail in ipairs(mails) do
        if not mail.pending and Fingerprint(mail) == key and Mail:Classify(mail) == "sold"
            and SaleAmount(mail, Mail:ReadInvoice(mail.index)) == nil then
            return true
        end
    end
    return false
end

--- Set `seen` right for the mails that left the box or came back to it.
-- @return what KeepBox needs once the reading is written down
local function SettleBox(ledger, who, mails, total, seen)
    ledger.boxBy = ledger.boxBy or {}
    local box = ledger.boxBy[who] or { most = 0, spare = {} }
    ledger.boxBy[who] = box

    local newList, ends = NewList(who, mails, total), {}
    if newList or not box.at then box.at = time() end
    for index, mail in ipairs(mails) do
        local left = tonumber(mail.daysLeft)
        ends[index] = left and math.floor(box.at + left * 86400 + 0.5) or nil
    end

    local hidden, back, pushed = OutOfSight(box, mails, ends, total)
    local spare, loading = box.spare, {}

    -- One pushed out is not in the box, so a new look-alike is a new sale.
    for _, key in ipairs(pushed) do
        if seen[key] and not AnyUnpriced(mails, key) then
            seen[key] = seen[key] > 1 and seen[key] - 1 or nil
        end
    end

    -- One that came back was written down before, but never so many that a
    -- mail sent since the last list passes as an old one.
    local old, inBox, first = {}, {}, {}
    local still = StillThere(box, mails, ends)
    for index, mail in ipairs(mails) do
        if not mail.pending then
            local key = Fingerprint(mail)
            inBox[key] = (inBox[key] or 0) + 1
            if ends[index] and box.newest and ends[index] < box.newest - JITTER then
                old[key] = (old[key] or 0) + 1
            end
            if newList and box.shown and not still[mail] then first[key] = (first[key] or 0) + 1 end
        end
    end
    for mail, key in pairs(back) do
        if mail.pending or (seen[key] or 0) < (old[key] or 0) then
            if (spare[key] or 0) >= 0 then
                if mail.pending then
                    loading[key] = (loading[key] or 0) + 1
                else
                    seen[key] = (seen[key] or 0) + 1
                    if first[key] then first[key] = first[key] - 1 end
                end
            end
            spare[key] = (spare[key] or 0) + 1
        end
    end
    for key, count in pairs(loading) do seen[key] = (seen[key] or 0) + count end

    -- First shown now, and about to pass as look-alikes no longer there.
    for key, count in pairs(first) do
        local there = inBox[key] - count + (loading[key] or 0)
        local passed = math.min(count, (seen[key] or 0) - there)
        if passed > 0 then
            local write = math.max(0, math.min(passed, spare[key] or 0))
            if write > 0 and AnyUnpriced(mails, key) then write = 0 end
            if write > 0 then seen[key] = there + passed - write end
            spare[key] = (spare[key] or 0) - passed
        end
    end
    for key, count in pairs(spare) do
        if count == 0 then spare[key] = nil end
    end

    local known = {}
    for mail, was in pairs(still) do known[mail] = was.known end
    for mail in pairs(back) do known[mail] = true end

    return { box = box, ends = ends, hidden = hidden, back = back, known = known,
        loading = loading, newList = newList }
end

--- Note the box as it stands.
-- @param written the mails that count as written down by this reading
local function KeepBox(settled, mails, total, written)
    local box, ends, hidden = settled.box, settled.ends, settled.hidden
    local count = #mails

    -- All of it is listed, so nothing is out of sight.
    if total and total <= count then hidden = {} end

    -- Only a new list from the server can hold a newer mail.
    if settled.newList then
        for index, mail in ipairs(mails) do
            if ends[index] and mail.daysLeft <= AUCTION_MAIL_DAYS + 0.001 then
                box.newest = math.max(box.newest or 0, ends[index])
            end
        end
    end

    if hidden then box.most = math.max(box.most, count) end
    box.hidden, box.shown = hidden, {}
    for index, mail in ipairs(mails) do
        box.shown[index] = {
            key = settled.back[mail] or not mail.pending and Fingerprint(mail),
            ends = ends[index],
            known = written[mail] or settled.known[mail] or nil,
        }
    end
end

function Mail:Reconcile(mails, complete, total)
    local ledger = self:GetLedger()
    local who = ns.Config:GetCharacterKey()
    local seen, firstReading = SeenFor(ledger, who)
    local settled = SettleBox(ledger, who, mails, total, seen)
    local written = {}
    local used = {}
    -- Only entries from earlier visits: two identical sales in this reading
    -- are two sales.
    local earlier = #ledger.entries

    -- Counted fresh each reading, not accumulated: it answers "is anything
    -- waiting right now", which is what the diagnostic reports.
    self.awaitingAmount = 0
    local heldMemo = {}

    local present = {}

    -- Mails seen before and missing from this reading. A returned auction
    -- with a stack taken is one of these under its old fingerprint.
    local inBox = {}
    for _, mail in ipairs(mails) do
        if not mail.pending then
            local key = Fingerprint(mail)
            inBox[key] = (inBox[key] or 0) + 1
        end
    end
    local gone = {}
    for key, count in pairs(seen) do
        -- One back in the box and still loading is not gone.
        local missing = count - (inBox[key] or 0) - (settled.loading[key] or 0)
        if missing > 0 then gone[key] = missing end
    end
    -- Mails still loading, by sender and subject: any mail missing from this
    -- reading may be one of them.
    local loading = {}
    for _, mail in ipairs(mails) do
        if mail.pending then
            local start = Prefix(mail)
            loading[start] = (loading[start] or 0) + 1
        end
    end
    -- How many of each old fingerprint turned out to be a shrunk mail.
    local shrunk = {}

    -- Each mail is recorded from its own reading rather than from whichever
    -- one of a matching pair happened to be walked first. Two sales of the same
    -- item share a fingerprint on purpose, and they can still have landed
    -- different amounts of gold -- one paid out, one still being held -- so
    -- describing both from the first mail would have put the wrong figure on
    -- one of them.
    --
    -- Walked oldest first, so the mails already written down are the ones
    -- counted against `seen` and a newer look-alike is the one recorded. The
    -- inbox lists the newest first: walked in that order, a sale arriving
    -- while an older one of the same item still sat in the box (its gold
    -- held, say) passed as the one written down, and the older one was
    -- written down a second time with its own figure.
    local walk = {}
    for position, mail in ipairs(mails) do walk[position] = mail end
    table.sort(walk, function(a, b)
        local left, right = a.daysLeft or 0, b.daysLeft or 0
        if left ~= right then return left < right end
        return a.index > b.index
    end)

    -- A fingerprint with a sale that cannot be priced yet waits as a whole.
    -- A newer look-alike counted in its place would leave the next reading
    -- numbering them differently, and one sale written down twice.
    local deferred = {}
    local wrote = false

    for _, mail in ipairs(walk) do
        -- A mail whose attachments have not arrived yet would fingerprint as a
        -- different mail than the same one fully loaded, so it waits.
        if not mail.pending then
            local key = Fingerprint(mail)
            local occurrence = (present[key] or 0) + 1
            present[key] = occurrence

            if deferred[key] then
                present[key] = occurrence - 1

            elseif occurrence > (seen[key] or 0) then
                local kind, itemName = self:Classify(mail)
                local invoice = self:ReadInvoice(mail.index)

                -- Some clients do not carry the subject globals. An invoice
                -- marked "seller" is a sale whatever the subject says, so it
                -- is still recorded; everything else stays unclassified rather
                -- than being guessed at.
                if not kind and invoice and invoice.invoiceType == "seller" then
                    kind = "sold"
                    itemName = invoice.itemName
                end

                if kind == "sold" and SaleAmount(mail, invoice) == nil then
                    -- Neither the header nor an invoice can say what this sale
                    -- paid yet. Writing it down as nothing is worse than
                    -- writing it down later, so it waits like an unloaded
                    -- attachment does.
                    mail.pending = true
                    present[key] = occurrence - 1
                    deferred[key] = true
                    self.awaitingAmount = (self.awaitingAmount or 0) + 1

                elseif kind ~= "sold" and #mail.attachments == 0 and (mail.money or 0) == 0 then
                    -- An expired or cancelled auction whose item has just been
                    -- taken. The emptied mail lingers for an update or two, and
                    -- with no attachment it fingerprints as a new mail; it was
                    -- written down when it arrived, so it is not written again.
                    ns.Debug("mail already collected:", tostring(mail.subject))

                elseif kind and kind ~= "sold" and ShrunkFrom(key, gone) then
                    -- Some of its stacks were taken; written down when it
                    -- arrived, so not again.
                    local earlier = ShrunkFrom(key, gone)
                    gone[earlier] = gone[earlier] - 1
                    shrunk[earlier] = (shrunk[earlier] or 0) + 1
                    ns.Debug("mail with stacks taken:", tostring(mail.subject))

                elseif kind and firstReading and AlreadyWritten(ledger.entries, earlier, used, who, kind,
                    (kind == "sold" and invoice and invoice.itemName) or itemName, mail, invoice) then
                    ns.Debug("mail written down before:", tostring(mail.subject))

                elseif kind then
                    local entry = Describe(mail, kind, itemName, invoice)
                    ledger.entries[#ledger.entries + 1] = entry
                    wrote = true
                    -- A sale first seen now can top the stock up
                    -- (SaleAlarm:RestockFromMail); not on a character's
                    -- first reading, which writes down every old mail.
                    if kind == "sold" and not firstReading then
                        self.newSales = self.newSales or {}
                        self.newSales[#self.newSales + 1] = entry
                    end
                    self.unresolvedFor = nil
                    -- How long your listings take to sell (Data/StatsLog.lua).
                    if ns.StatsLog then pcall(ns.StatsLog.NoteLedger, ns.StatsLog, entry, mail) end

                else
                    -- Ordinary mail from a person. Counted as stock above, and
                    -- deliberately not a ledger entry.
                    ns.Debug("mail not from the auction house:", tostring(mail.subject))
                end

            elseif (mail.money or 0) > 0 then
                -- A sale already written down from its invoice while its gold
                -- was held. The gold has now been released, so the entry takes
                -- the real amount and stops saying "gold still held".
                -- Every paid sale in the box came through here on every
                -- reading, each walking the whole ledger, and the names
                -- were folded again after (a slow frame for each mail
                -- taken, 2026-12-04). Only while a sale is still held,
                -- and only a sale settled counts as written.
                if Mail.AnyHeldSale(ledger, heldMemo) and self:SettleHeldSale(mail) then
                    wrote = true
                end
            end

            -- Not one waiting for its amount, nor one only passed over. A
            -- letter has nothing to write down.
            if present[key] == occurrence and (occurrence > (seen[key] or 0)
                or ((mail.money or 0) == 0 and not self:Classify(mail))) then
                written[mail] = true
            end
        end
    end

    -- Whatever is in the box now is what has been seen. Taking a mail drops the
    -- count back, so an identical one arriving later reads as new rather than
    -- as one already recorded. Not for a mail that may only be loading: let
    -- go here, the next full reading wrote it down again.
    for key, count in pairs(present) do
        local start = key:match("^(.*)|[^|]*$")
        seen[key] = math.max(count, math.min(seen[key] or 0, count + (loading[start] or 0)))
    end

    -- A mail that shrank lives on under its new fingerprint, so its old one
    -- is let go even on a half-loaded reading. Kept, it could pass a later,
    -- genuinely new return of the same item off as this one.
    for key, count in pairs(shrunk) do
        if not present[key] and seen[key] then
            seen[key] = seen[key] - count
            if seen[key] <= 0 then seen[key] = nil end
        end
    end

    -- Fingerprints that vanished entirely. Only safe when we saw the whole
    -- inbox: zeroing on a half-loaded reading would re-record everything.
    if complete then
        for key in pairs(seen) do
            if not present[key] then seen[key] = nil end
        end
    end

    KeepBox(settled, mails, total, written)

    -- A sale trimmed off here is kept, small, for Profit by method's longer
    -- periods (Logic/MethodProfit.lua), so they don't all show one day.
    self:TrimLedger(ledger, time())

    -- A new sale filed by name may match an item another entry knows, and a
    -- new return may name the item for older sales.
    if wrote then self:FoldNamedSales() end

    -- With Share Sales ticked, the other account hears in a few seconds.
    if wrote and ns.AccountLink and ns.AccountLink.SalesChanged then
        pcall(ns.AccountLink.SalesChanged, ns.AccountLink, who)
    end
end

--------------------------------------------------------------------------------
-- History carried over from macro storage
--------------------------------------------------------------------------------

-- Until the game kept saved data (build 1.60.1.70009, 2026-09-24), sales
-- history crossed a restart in macros as a per-item rollup: db.sellThrough,
-- with db.sellThroughRolledAt as the moment it was rolled up to. The macro
-- store is gone, but that history is in the saved file now and is still
-- counted. It is frozen: nothing writes to it any more, so every ledger entry
-- after the cutoff is new and every one before it is already inside it.

--- When the carried-over history was rolled up to, for a realm, or nil.
function Mail:LedgerCutoff(realmKey)
    if not ns.db or type(ns.db.sellThroughRolledAt) ~= "table" then return nil end
    return tonumber(ns.db.sellThroughRolledAt[realmKey or ns.Config:GetRealmKey()])
end

--- Is this ledger entry already inside the carried-over history?
function Mail:IsRolledUp(entry, realmKey)
    -- The other account's sales were never in this account's carried-over
    -- history.
    if entry.linked then return false end
    local cutoff = self:LedgerCutoff(realmKey)
    return cutoff ~= nil and entry.t ~= nil and entry.t <= cutoff
end

--- The carried-over per-item history for this realm, or nil.
function Mail:GetRestoredRollup()
    if not ns.db or not ns.db.sellThrough then return nil end

    local rollup = ns.db.sellThrough[ns.Config:GetRealmKey()]

    if type(rollup) ~= "table" or not next(rollup) then return nil end
    return rollup
end

--------------------------------------------------------------------------------
-- Reading the ledger back
--------------------------------------------------------------------------------

--- This realm's ledger entries, oldest first, with the sales your other
--- account shares (Account Link's Share Sales, ticked here; 2026-11-07)
--- read in among them. What the Sales and Stats tabs read; anything that
--- writes keeps to GetLedger. The other account's entries carry `linked`
--- and their character in `who`, and count only while that character is
--- still one of the linked ones. Kept until the ledger, the shared sales
--- or the setting move, so a redraw costs nothing.
function Mail:Entries()
    local own = self:GetLedger().entries
    local shared = ns.db and ns.db.linkedSales
    local on = ns.Config and ns.Config:Get("linkShareSales") == true
    if not on or type(shared) ~= "table" then return own end

    local realmKey = ns.Config:GetRealmKey()
    local realm = shared[realmKey]
    if type(realm) ~= "table" or next(realm) == nil then return own end

    local last = own[#own]
    local key = table.concat({ realmKey, #own, tostring(last and last.t or 0),
        tostring(last and last.net or 0),
        tostring(ns.AccountLink and ns.AccountLink.salesVersion or 0) }, "|")
    local kept = self.mergedEntries
    if kept and kept.key == key then return kept.entries end

    local merged = {}
    for _, entry in ipairs(own) do merged[#merged + 1] = entry end
    local characters = ns.db.characters or {}
    for guid, held in pairs(realm) do
        local record = characters[guid]
        if type(record) == "table" and record.linkedFrom ~= nil
            and type(held) == "table" and type(held.entries) == "table" then
            for _, entry in ipairs(held.entries) do
                if type(entry) == "table" and type(entry.t) == "number" then
                    merged[#merged + 1] = entry
                end
            end
        end
    end
    if #merged == #own then
        self.mergedEntries = { key = key, entries = own }
        return own
    end

    -- Stable by time: equal times keep their order (own first).
    for index, entry in ipairs(merged) do merged[index] = { entry, index } end
    table.sort(merged, function(a, b)
        if a[1].t ~= b[1].t then return a[1].t < b[1].t end
        return a[2] < b[2]
    end)
    for index, pair in ipairs(merged) do merged[index] = pair[1] end

    self.mergedEntries = { key = key, entries = merged }
    return merged
end

--- What the ledger says about one item, or about everything.
--
-- @param itemID optional; nil totals the lot
-- @return { sold, soldUnits, returned, expired, cancelled,
--           net, gross, cut, deposit, lastAt }
--- Item IDs by name, learned from ledger entries that carry both.
--
-- A sale mail names its item but has no attachment, so a sale gets an id only
-- when the name matches a cached recipe output. Its expiries always have one,
-- from the item that came back. Without this, anything not crafted (cloth
-- sold from the whole-bag Post tab) showed as two rows on the Sales tab, one
-- with the sales and one with the expiries, each with the wrong sell-through.
--
-- A stack's mail names it with its count ("Silk Cloth (20)") and a sale's
-- invoice may not, so the two kinds of entry could carry different names for
-- the same item. Each name is filed as written and as its plain name, and a
-- name looked up that isn't there is tried as its plain name.
local NAME_INDEX_META = {
    __index = function(index, name)
        local plain = Mail.PlainName(name)
        if plain and plain ~= name then return rawget(index, plain) end
    end,
}

-- Kept between calls (2026-12-04): a mailbox read asked for it for every
-- sale it could not name, and each asking walked the whole ledger. The
-- ledger only grows at its end, so the kept index reads just the entries
-- added since. It starts afresh when the list is another one, got shorter
-- or was shifted (TrimLedger), or an older entry learned its item
-- (Mail:NamesMoved). Nobody writes to the index handed back.
function Mail:NameIndex()
    local entries = self:Entries()
    local count = #entries
    local kept = self.nameIndexKept
    if not (kept and kept.entries == entries and kept.count <= count
        and (kept.count == 0 or entries[kept.count] == kept.last)) then
        kept = { entries = entries, count = 0, index = setmetatable({}, NAME_INDEX_META) }
        self.nameIndexKept = kept
    end

    local index = kept.index
    for position = kept.count + 1, count do
        local entry = entries[position]
        if entry.itemID and type(entry.name) == "string" then
            if rawget(index, entry.name) == nil then index[entry.name] = entry.itemID end
            local plain = Mail.PlainName(entry.name)
            if plain and rawget(index, plain) == nil then index[plain] = entry.itemID end
        end
    end
    kept.count, kept.last = count, entries[count]
    return index
end

--- An entry already in the ledger learned its item: the kept name index
--- is built afresh the next time it is asked for.
function Mail:NamesMoved()
    self.nameIndexKept = nil
end

--- Give every entry filed by name only its item, where it can be told.
--
-- From another entry for the same item (an expired stack of it came back
-- with its id), else from the game's item cache. Only adds the missing id:
-- nothing is removed and no other field changes. Run at login and after a
-- mailbox read adds entries, so a sale and its returns land on one row with
-- the item's icon, colour and link.
-- @return how many entries got their item
function Mail:FoldNamedSales()
    if not ns.db then return 0 end

    local ledger = self:GetLedger()
    local index, tried, filled = nil, {}, 0

    for _, entry in ipairs(ledger.entries) do
        if type(entry) == "table" and not entry.itemID and type(entry.name) == "string" then
            local plain = Mail.PlainName(entry.name) or entry.name
            if tried[plain] == nil then
                index = index or self:NameIndex()
                tried[plain] = index[entry.name] or self:ResolveItemName(entry.name) or false
            end
            if tried[plain] then
                entry.itemID = tried[plain]
                filled = filled + 1
            end
        end
    end

    if filled > 0 then
        self.mergedEntries = nil
        self.unresolvedKey = nil
        self:NamesMoved()
        ns.Debug(("mail: %d sale(s) filed by name now know their item"):format(filled))
    end
    return filled
end

function Mail:GetSummary(itemID)
    local totals = {
        sold = 0, soldUnits = 0,
        -- `returned` is everything that came back. It is split because the two
        -- halves mean opposite things: an expiry is the auction house telling
        -- you nobody wanted it at that price, a cancellation is you changing
        -- your mind. Only the first is evidence about demand.
        returned = 0,
        expired = 0, cancelled = 0,
        net = 0, gross = 0, cut = 0, deposit = 0,
        -- Sales priced from the invoice because the gold had not been released
        -- when they were recorded. Real, but not yet in your pocket.
        estimated = 0,
    }

    local names = itemID and self:NameIndex() or {}

    -- An entry from before the restored history was rolled up is already in
    -- that history, added below; counting it here as well was the bug.
    for _, entry in ipairs(self:Entries()) do
        local rolled = self:IsRolledUp(entry)
        local entryItemID = entry.itemID or names[entry.name]

        if (not itemID or entryItemID == itemID) and not rolled then
            if entry.kind == "sold" then
                totals.sold = totals.sold + 1
                totals.soldUnits = totals.soldUnits + (entry.quantity or 1)
                totals.net = totals.net + (entry.net or 0)
                if entry.estimated then totals.estimated = totals.estimated + 1 end
                totals.gross = totals.gross + (entry.gross or entry.net or 0)
                totals.cut = totals.cut + (entry.cut or 0)
                totals.deposit = totals.deposit + (entry.deposit or 0)
            else
                totals.returned = totals.returned + 1

                if entry.kind == "removed" then
                    totals.cancelled = totals.cancelled + 1
                else
                    totals.expired = totals.expired + 1
                end
            end

            if not totals.lastAt or entry.t > totals.lastAt then totals.lastAt = entry.t end
        end
    end

    -- History carried across a client restart in macro storage, which held a
    -- rollup rather than the entries themselves. The ledger above is
    -- everything after it; the two never overlap, because entries up to the
    -- cutoff are skipped above.
    --
    -- Only what a 17-character record can hold comes back: what sold, how
    -- many, what expired, the money, and when. Deposits, the auction house
    -- cut and cancellations are this session's alone, so `restored` is set
    -- for anything that wants to say so rather than quietly showing a gross
    -- that does not match the net.
    local restored = self:GetRestoredRollup()

    if restored then
        for id, record in pairs(restored) do
            if not itemID or id == itemID then
                totals.sold = totals.sold + (record.sold or 0)
                totals.soldUnits = totals.soldUnits + (record.soldUnits or 0)
                totals.expired = totals.expired + (record.expired or 0)
                totals.returned = totals.returned + (record.expired or 0)
                totals.net = totals.net + (record.net or 0)

                local at = record.lastAt
                if at and at > 0 then
                    if not totals.lastAt or at > totals.lastAt then totals.lastAt = at end
                end
            end
        end
    end

    -- The number the Profit tab is really being judged on: of everything the
    -- market got to decide on, how much of it actually sold. Cancellations are
    -- left out on purpose -- pulling a listing yourself says nothing about
    -- whether it would have sold, and counting it as a failure would make any
    -- session of relisting look like the price was wrong.
    local judged = totals.sold + totals.expired
    totals.sellThrough = judged > 0 and (totals.sold / judged) or nil

    return totals
end

--- The most recent ledger entries, newest first.
function Mail:GetRecent(limit, itemID)
    local entries = self:Entries()
    local out = {}

    for i = #entries, 1, -1 do
        local entry = entries[i]
        if not itemID or entry.itemID == itemID then
            out[#out + 1] = entry
            if #out >= (limit or 10) then break end
        end
    end

    return out
end

--- Mail.ItemKey, with each answer kept for one walk of the ledger: the same
--- few names come up again and again, and each asks the game for the item.
local function KeyKeeper()
    local byItem = {}
    return function(itemID, name)
        if not itemID or type(name) ~= "string" then return Mail.ItemKey(itemID, name) end
        local keys = byItem[itemID]
        if not keys then
            keys = {}
            byItem[itemID] = keys
        end
        local key = keys[name]
        if key == nil then
            key = Mail.ItemKey(itemID, name)
            keys[name] = key
        end
        return key
    end
end

--- Each item's sales and expiries over every sale ever kept, as
--- { [itemID] = { sold =, expired = } }: what GetItems() counts for the last
--- of its rows with that item ID, without working out what each sale made.
--- Demand asks for it each time the ledger moves. Keep the two in step.
function Mail:SoldAndExpired()
    local byKey, byItem = {}, {}
    local KeyOf = KeyKeeper()

    local function Bucket(itemID, name)
        local key = KeyOf(itemID, name)
        local bucket = byKey[key]
        if not bucket then
            bucket = { sold = 0, expired = 0 }
            byKey[key] = bucket
            byItem[itemID] = bucket
        end
        return bucket
    end

    local names = self:NameIndex()
    local cutoff = self:LedgerCutoff()

    for _, entry in ipairs(self:Entries()) do
        local itemID = entry.itemID or names[entry.name]
        if itemID then
            local bucket = Bucket(itemID, entry.name)
            local rolledUp = cutoff ~= nil and not entry.linked and entry.t ~= nil and entry.t <= cutoff
            if rolledUp or entry.kind == "removed" then
                -- The row stands, with nothing to add.
            elseif entry.kind == "sold" then
                bucket.sold = bucket.sold + 1
            else
                bucket.expired = bucket.expired + 1
            end
        end
    end

    for itemID, record in pairs(self:GetRestoredRollup() or {}) do
        local bucket = Bucket(itemID, nil)
        bucket.sold = bucket.sold + (record.sold or 0)
        bucket.expired = bucket.expired + (record.expired or 0)
    end

    return byItem
end

--- The whole ledger folded down to one row per item.
--
-- The same arithmetic GetSummary does for a single item, done once for all of
-- them. A tab drawing a list of forty items would otherwise walk four hundred
-- ledger entries forty times over, on every redraw.
--
-- An entry whose item could not be resolved from its name is still counted --
-- under its name rather than being dropped, which is the same promise
-- ResolveItemName makes.
--
-- @return array of { key, itemID, name, sold, soldUnits, expired, cancelled,
--         returned, net, gross, cut, deposit, estimated, sellThrough, lastAt,
--         restored }
-- With `from` and `to` (to exclusive) only entries made in that window count,
-- the ones inside the carried-over history too, and that history (which has
-- no dates) is left out. Without them it is every sale ever kept.
function Mail:GetItems(from, to)
    local windowed = from ~= nil and to ~= nil
    local byKey = {}
    local order = {}
    local KeyOf = KeyKeeper()

    local function Bucket(itemID, name)
        -- Two different unresolved names must not share a row, and an
        -- unresolved name must not collide with item 0 either, so the string
        -- key is prefixed rather than used bare.
        local key = KeyOf(itemID, name)
        local bucket = byKey[key]

        if not bucket then
            bucket = {
                key = key, itemID = itemID, name = name,
                sold = 0, soldUnits = 0, expired = 0, cancelled = 0,
                net = 0, gross = 0, cut = 0, deposit = 0, estimated = 0,
                -- What the costed sales made over what the item cost, and how
                -- many sales went into it: `costed` from a real craft cost,
                -- `guessed` from today's materials, `uncosted` neither.
                profit = 0, costed = 0, guessed = 0, uncosted = 0,
                -- Deposits kept by the auction house on listings that came
                -- back, taken off `profit`.
                lostDeposits = 0,
            }

            byKey[key] = bucket
            order[#order + 1] = bucket
        end

        -- A later entry can name an item an earlier one only had an id for.
        if not bucket.name then bucket.name = name end

        return bucket
    end

    local names = self:NameIndex()
    local costs = ns.CraftedCost and ns.CraftedCost:NewSaleCache()

    for _, entry in ipairs(self:Entries()) do
        local outside = windowed and not (entry.t and entry.t >= from and entry.t < to)
        local bucket = not outside and Bucket(entry.itemID or names[entry.name], entry.name)

        -- Outside the window asked for: no row at all.
        if outside then
            -- nothing to add

        -- Already inside the restored history added below. The row is still
        -- made, so the item keeps its name.
        elseif not windowed and self:IsRolledUp(entry) then
            -- nothing to add

        elseif entry.kind == "sold" then
            bucket.sold = bucket.sold + 1
            bucket.soldUnits = bucket.soldUnits + (entry.quantity or 1)
            bucket.net = bucket.net + (entry.net or 0)
            bucket.gross = bucket.gross + (entry.gross or entry.net or 0)
            bucket.cut = bucket.cut + (entry.cut or 0)
            bucket.deposit = bucket.deposit + (entry.deposit or 0)

            if entry.estimated then bucket.estimated = bucket.estimated + 1 end

            local profit, _, source
            if costs then
                profit, _, source = ns.CraftedCost:SaleProfit(entry, bucket.itemID, costs)
            end

            if profit then
                bucket.profit = bucket.profit + profit
                if source == "made" or source == "bought" then
                    bucket.costed = bucket.costed + 1
                else
                    bucket.guessed = bucket.guessed + 1
                end
            else
                bucket.uncosted = bucket.uncosted + 1
            end

        elseif entry.kind == "removed" then
            -- Kept apart from an expiry all the way through: you pulling a
            -- listing says nothing about whether it would have sold.
            bucket.cancelled = bucket.cancelled + 1

        else
            bucket.expired = bucket.expired + 1
        end

        if bucket and (entry.kind == "expired" or entry.kind == "removed")
            and not (not windowed and self:IsRolledUp(entry)) then
            local lost = ns.Profit and ns.Profit.LostDepositOf and ns.Profit.LostDepositOf(entry) or 0
            bucket.lostDeposits = bucket.lostDeposits + lost
            bucket.profit = bucket.profit - lost
        end

        if bucket and entry.t and (not bucket.lastAt or entry.t > bucket.lastAt) then
            bucket.lastAt = entry.t
        end
    end

    -- History from before the client was last closed. It survives as a per-item
    -- rollup rather than as entries, so it can only ever appear here and in the
    -- totals -- never in a list of individual sales. `restored` is set so a row
    -- carrying it can say where the numbers came from instead of showing a
    -- gross and a cut that do not add up to the net.
    local restored = not windowed and self:GetRestoredRollup()

    if restored then
        for itemID, record in pairs(restored) do
            local bucket = Bucket(itemID, nil)

            bucket.sold = bucket.sold + (record.sold or 0)
            bucket.soldUnits = bucket.soldUnits + (record.soldUnits or 0)
            bucket.expired = bucket.expired + (record.expired or 0)
            bucket.net = bucket.net + (record.net or 0)
            -- Carried over without the sales themselves, so nothing to cost.
            bucket.uncosted = bucket.uncosted + (record.sold or 0)
            bucket.restored = true

            local at = record.lastAt
            if at and at > 0 and (not bucket.lastAt or at > bucket.lastAt) then
                bucket.lastAt = at
            end
        end
    end

    for _, bucket in ipairs(order) do
        bucket.returned = bucket.expired + bucket.cancelled

        local judged = bucket.sold + bucket.expired
        bucket.sellThrough = judged > 0 and (bucket.sold / judged) or nil
    end

    return order
end

--- How many recorded sales carry no gold.
--
-- Only rows written before the payout-delay fix can look like this: a sale is
-- now priced from the invoice when the header's money is still zero, and one
-- that neither source can price is not recorded at all. So this counts history
-- rather than anything the addon would write today.
function Mail:CountUnpriced()
    local n = 0

    for _, entry in ipairs(self:GetLedger().entries) do
        if entry.kind == "sold" and (entry.net or 0) <= 0 then n = n + 1 end
    end

    return n
end

--- Throw away this realm's ledger.
--
-- `seen` goes with the entries on purpose. It is the record of which mails have
-- already been written down, and keeping it would mean anything sitting in the
-- mailbox right now never gets recorded again.
function Mail:ResetLedger()
    local ledger = self:GetLedger()
    local had = #ledger.entries

    ledger.entries = {}
    ledger.seen = {}
    ledger.seenBy = {}
    ledger.boxBy = {}

    return had
end

--------------------------------------------------------------------------------
-- Sales heard in chat
--------------------------------------------------------------------------------

-- A sale made while you are online is announced in chat at once, but its mail
-- (and so its price) only reaches the ledger when you next open a mailbox.
-- Heard sales fill that gap: the Sales tab lists them straight away, marked as
-- waiting for their mail, and each one gives way to the ledger's real entry
-- once that mail is read.

-- Heard sales kept per realm, and how long one waits for its mail. Auction
-- mail lasts 30 days, so a sale whose mail never turned up by then never will.
local MAX_HEARD = 200
local HEARD_KEEP_SECONDS = 31 * 86400

--- This realm's heard sales, oldest first.
function Mail:GetHeardList()
    if not ns.db then return {} end

    local realmKey = ns.Config:GetRealmKey()
    ns.db.heardSales = ns.db.heardSales or {}
    ns.db.heardSales[realmKey] = ns.db.heardSales[realmKey] or {}

    return ns.db.heardSales[realmKey]
end

--- The game said one of your auctions sold. `name` is the item's plain name,
--- from the chat line.
function Mail:NoteHeardSale(name)
    if type(name) ~= "string" or name == "" then return nil end

    local list = self:GetHeardList()
    local heard = {
        t = time(),
        name = name,
        who = ns.Config:GetCharacterKey(),
        itemID = self:ResolveItemName(name),
    }
    heard.quantity = self:HeardQuantity(name, heard.itemID, heard.who)

    list[#list + 1] = heard
    while #list > MAX_HEARD do table.remove(list, 1) end

    return heard
end

--- How many a heard sale sold: the count on the line ("Linen Cloth (5)"),
--- else the stack of the cheapest listing of it, the one a buyer takes
--- first, else 1.
function Mail:HeardQuantity(name, itemID, who)
    local count = type(name) == "string"
        and (name:match("%((%d+)%)%s*$") or name:match("%s[xX]%s?(%d+)%s*$"))
    if tonumber(count) then return tonumber(count) end
    if not itemID or not (ns.Auctions and ns.Auctions.GetListings) then return 1 end

    local ok, listings = pcall(ns.Auctions.GetListings, ns.Auctions)
    if not ok or type(listings) ~= "table" then return 1 end
    local best
    for _, listing in ipairs(listings) do
        if listing.itemID == itemID and not listing.ended
            and (who == nil or listing.who == who)
            and (not best or (listing.unit or math.huge) < (best.unit or math.huge)) then
            best = listing
        end
    end
    return best and tonumber(best.quantity) or 1
end

--- An item name as the two sides of a sale both mean it.
--
-- The notice names the item ("Linen Cloth"), but a stack's mail names the
-- stack ("Linen Cloth (20)"), and a notice can carry a link or a count of its
-- own. Compared as written, a stack's sale never found its mail and said "gold
-- waiting in the mail" for a month. Only for comparing: what is saved keeps
-- the name it was written down with.
-- A name always comes out the same, and the Sales tab asks for every
-- ledger entry's on each draw, so answers are kept (false for none). The
-- few thousand names a ledger holds; started over past PLAIN_KEPT_MOST.
local plainKept, plainCount = {}, 0
local PLAIN_KEPT_MOST = 20000

local function Strip(name)
    local t = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    t = t:match("|h%[(.-)%]|h") or t
    t = t:gsub("%s*%(%d+%)%s*$", ""):gsub("%s+x%s?%d+%s*$", "")
    t = t:gsub("^%s+", ""):gsub("%s+$", "")
    return t
end

function Mail.PlainName(name)
    if type(name) ~= "string" then return nil end

    local known = plainKept[name]
    if known ~= nil then return known or nil end

    local ok, plain = pcall(Strip, name)
    if not ok or type(plain) ~= "string" or plain == "" then plain = nil end

    if plainCount >= PLAIN_KEPT_MOST then plainKept, plainCount = {}, 0 end
    plainKept[name] = plain or false
    plainCount = plainCount + 1
    return plain
end

--- The name a mail gave one random suffix copy ("Royal Cape of the
--- Sorcerer"), when it is the item's own name with words added after it;
--- nil for the plain item, or while the client has no name for it.
function Mail.SuffixName(itemID, name)
    local plain = itemID and Mail.PlainName(name)
    if not plain or not (C_Item and C_Item.GetItemInfo) then return nil end
    local ok, base = pcall(C_Item.GetItemInfo, itemID)
    if not ok or type(base) ~= "string" or base == "" then return nil end
    if #plain <= #base + 1 or plain:sub(1, #base + 1) ~= base .. " " then return nil end
    return plain
end

--- The key By item files an entry under: the item, and each random suffix
--- of it on a row of its own (a player's report, 2026-11-23). An entry
--- with no item is keyed by its name.
function Mail.ItemKey(itemID, name)
    if not itemID then return "?" .. tostring(name or "unknown") end
    local suffixName = Mail.SuffixName(itemID, name)
    if suffixName then return itemID .. ":" .. suffixName end
    return itemID
end

local function SameItem(heard, entry)
    if heard.itemID and entry.itemID then return heard.itemID == entry.itemID end

    local a, b = Mail.PlainName(heard.name), Mail.PlainName(entry.name)
    return a ~= nil and a == b
end

-- How long after a sale its mail can take to turn up. Classic holds it for an
-- hour; the margin covers a slow server.
local MAIL_DELAY_SECONDS = 90 * 60

--- Pair heard sales with the ledger's sold entries, and drop the ones that
--- found their mail (or waited past the life of a mail).
--
-- A ledger entry pairs with at most one heard sale, the oldest one before it
-- for the same character and item, and is marked `heard` so a later pass does
-- not pair it again. The heard sale is then dropped: the ledger entry is the
-- same sale with its price.
--
-- A heard sale marked `collected` is one whose mail left the box without
-- being read (see Mail:SweepHeard). It is kept, as the only record of that
-- sale, but no longer waits.
function Mail:SettleHeard()
    local list = self:GetHeardList()
    if #list == 0 then return {}, list end

    local entries = self:GetLedger().entries
    local now = time()
    local kept, waiting = {}, {}

    -- The sales any of them could be, in the ledger's order: found in one
    -- walk, not one for each sale waiting at every look at the mailbox.
    local first
    for _, heard in ipairs(list) do
        local at = heard.t or 0
        if not heard.collected and at >= now - HEARD_KEEP_SECONDS and (not first or at < first) then first = at end
    end
    local sales = {}
    if first then
        for _, entry in ipairs(entries) do
            if entry.kind == "sold" and not entry.heard and (entry.t or 0) >= first - 5 then
                sales[#sales + 1] = entry
            end
        end
    end

    for _, heard in ipairs(list) do
        local settled = false

        if heard.collected then
            settled = false
        elseif (heard.t or 0) < now - HEARD_KEEP_SECONDS then
            settled = true
        else
            for _, entry in ipairs(sales) do
                if not entry.heard and (entry.t or 0) >= (heard.t or 0) - 5
                    and (heard.who == nil or entry.who == heard.who)
                    and SameItem(heard, entry) then
                    entry.heard = true
                    -- When it sold, for Keep in stock (Auctions:GetPostedCount).
                    entry.heardAt = heard.t
                    settled = true
                    break
                end
            end
        end

        if not settled then
            kept[#kept + 1] = heard
            if not heard.collected then waiting[#waiting + 1] = heard end
        end
    end

    if #kept ~= #list then
        ns.db.heardSales[ns.Config:GetRealmKey()] = kept
    end

    return waiting, kept
end

--- After a full look at the inbox: a heard sale of this character's, old
--- enough that its mail has arrived, that found no mail in the ledger and
--- has none in the box, was collected without its mail being read (another
--- mail addon, or a mailbox read before this one could see it). It stops
--- waiting. Nothing is removed: it is marked, and stays a sale.
--
-- @param mails the inbox as Mail:ReadInbox read it
-- @return how many were marked
function Mail:SweepHeard(mails)
    if not ns.db then return 0 end

    local waiting = self:SettleHeard()
    if #waiting == 0 then return 0 end

    -- A sale still in the box, priced or not, is not collected yet.
    local inBox = {}
    for _, mail in ipairs(mails or {}) do
        local kind, itemName = self:Classify(mail)
        if kind == "sold" or not kind then
            local plain = self.PlainName(itemName or mail.subject)
            if plain then inBox[plain] = true end
        end
    end

    local who = ns.Config:GetCharacterKey()
    local now = time()
    local marked = 0

    for _, heard in ipairs(waiting) do
        if (heard.who == nil or heard.who == who)
            and (heard.t or now) < now - MAIL_DELAY_SECONDS
            and not inBox[self.PlainName(heard.name) or ""] then
            heard.collected = now
            marked = marked + 1
        end
    end

    if marked > 0 then
        ns.Debug(("mail: %d heard sale(s) collected without their mail being read"):format(marked))
    end
    return marked
end

--- Heard sales still waiting for their mail, oldest first.
function Mail:GetHeard()
    if not ns.db then return {} end
    return (self:SettleHeard())
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

function Mail:OnEnable()
    -- Registering is not receiving -- see Data/Auctions.lua -- so the count is
    -- kept and reported by `/bts mail` rather than assumed either way.
    self.inboxEventCount = 0

    -- Taking mail fires one or more of these a mail, and each read walks
    -- the whole box and redraws the open tab, so a burst shares one read a
    -- moment after the last of them.
    self.hasInboxEvent = ns.RegisterEvent(self, "MAIL_INBOX_UPDATE", function()
        Mail.inboxEventCount = (Mail.inboxEventCount or 0) + 1
        Mail.inboxUpdatedThisVisit = true
        Mail:ReadSoon()
    end) and true or false

    ns.RegisterEvent(self, "MAIL_SHOW", function()
        Mail.isOpen = true
        Mail.inboxUpdatedThisVisit = false
        -- The inbox is not ready to be read the instant the frame appears.
        C_Timer.After(0.5, function() if Mail.isOpen then Mail:Read() end end)
    end)

    ns.RegisterEvent(self, "MAIL_CLOSED", function()
        -- A read still waiting is taken now, as it would have been on the
        -- last inbox event before the box shut.
        if Mail.readTimer then
            Mail.readTimer:Cancel()
            Mail.readTimer = nil
            Mail:Read()
        end
        Mail.isOpen = false
    end)

    ns.RegisterEvent(self, "GET_ITEM_INFO_RECEIVED", function(_, _, itemID, success)
        if success ~= false then Mail:FillItemID(itemID) end
    end)

    -- Sales saved by name only before this fix get their item once, a moment
    -- after login when the item cache has settled.
    C_Timer.After(5, function() pcall(Mail.FoldNamedSales, Mail) end)

    -- Taking an attachment moves stock from the mailbox to the bags, and both
    -- counts have to move together or the item is briefly counted twice.
    ns.RegisterEvent(self, "MAIL_SEND_SUCCESS", function() Mail:ReadSoon() end)
end

--------------------------------------------------------------------------------
-- Diagnostics
--------------------------------------------------------------------------------

--- Every value a call handed back, counted exactly.
--
-- `{ f() }` cannot be trusted to say how many returns there were: a nil in the
-- middle leaves a hole and `#` on a table with a hole is undefined. `select`
-- counts the arguments themselves, so a nil is counted like anything else.
local function PackResults(...)
    return select("#", ...), { ... }
end

ns.RegisterCommand("mail", L["[reset]: what is in the mailbox and what has sold"], function(args)
    local sub = (args or ""):lower():match("^(%S*)")

    if sub == "reset" then
        local ledger = Mail:GetLedger()
        local entries = #ledger.entries

        if entries == 0 then
            ns.Print(L["the sales record is already empty"])
            return
        end

        -- Clearing it is not undoable and it is the only record of what sold,
        -- so it takes a second word rather than happening on a typo.
        if not (args or ""):lower():match("^reset%s+confirm") then
            ns.Print(L.Format("this will delete %d recorded sale(s) and return(s) for %s",
                entries, ns.Config:GetRealmKey()))
            ns.PrintRaw("  " .. L.Format("taken in so far: %s",
                Util.FormatMoney(Mail:GetSummary().net)))

            local unpriced = Mail:CountUnpriced()
            if unpriced > 0 then
                ns.PrintRaw("  " .. L.Format("%d of them show no gold (recorded before an addon fix)",
                    unpriced))
            end

            ns.PrintRaw("  " .. L.Format("to go ahead: |c%s/bts mail reset confirm|r",
                ns.COLORS.accent))
            return
        end

        local had = Mail:ResetLedger()
        ns.Print(had == 1 and L.Format("cleared %d sales record entry", had)
            or L.Format("cleared %d sales record entries", had))
        ns.PrintRaw("  " .. L["anything still in the mailbox is recorded again next time you open it"])

        -- Whatever is in the box is unrecorded again, so read it now if we can.
        if Mail.isOpen then Mail:Read() end

        return
    end

    local hasNum = Util.HasFunction("GetInboxNumItems")
    local hasHeader = Util.HasFunction("GetInboxHeaderInfo")
    local hasItem = Util.HasFunction("GetInboxItem")
    local hasLink = Util.HasFunction("GetInboxItemLink")
    local hasInvoice = Util.HasFunction("GetInboxInvoiceInfo")

    ns.Print("mailbox")
    ns.PrintRaw(("  GetInboxNumItems:     %s"):format(hasNum and "yes" or "no"))
    ns.PrintRaw(("  GetInboxHeaderInfo:   %s"):format(hasHeader and "yes" or "no"))
    ns.PrintRaw(("  GetInboxItem:         %s"):format(hasItem and "yes" or "no"))
    ns.PrintRaw(("  GetInboxItemLink:     %s"):format(hasLink and "yes" or "no"))
    ns.PrintRaw(("  GetInboxInvoiceInfo:  %s"):format(hasInvoice and "yes" or "no"))

    -- Whether this client names its own auction mail decides whether the ledger
    -- can tell a sale from an expiry at all. It is the single most useful line
    -- here, so it is spelled out rather than left to be inferred.
    local subjects = {}
    for _, pair in ipairs({
        { "sold",      _G.AUCTION_SOLD_MAIL_SUBJECT },
        { "expired",   _G.AUCTION_EXPIRED_MAIL_SUBJECT },
        { "cancelled", _G.AUCTION_REMOVED_MAIL_SUBJECT },
    }) do
        subjects[#subjects + 1] = ("%s=%s"):format(
            pair[1], type(pair[2]) == "string" and "yes" or "no")
    end
    ns.PrintRaw(("  auction subjects:     %s"):format(table.concat(subjects, "  ")))

    local announces
    if not Mail.hasInboxEvent then
        announces = "not in this version of the game"
    elseif (Mail.inboxEventCount or 0) > 0 then
        announces = ("yes, %d time(s) this session"):format(Mail.inboxEventCount)
    else
        announces = "listening, but it has not happened this session"
    end
    ns.PrintRaw(("  change alerts:        %s"):format(announces))

    if Mail.attachmentShape then
        ns.PrintRaw(("  attachment order:     %s"):format(Mail.attachmentShape))
    elseif Mail.shapeUnknown then
        ns.PrintRaw("  attachment order:     could not be checked (no item link)")
    end

    local age = Mail:GetAge()
    ns.PrintRaw(("  last read:            %s"):format(
        age and (Util.FormatAgeAgo(age) .. (Mail:HasReadThisSession() and "" or ", before this session"))
            or "never"))

    if not hasNum then
        ns.Warn("this version of the game does not let addons read the mailbox; mail cannot be counted as stock.")
        return
    end

    if not Mail.isOpen then
        ns.PrintRaw("  (open a mailbox to read it again)")
    end

    local counts = Mail:GetCounts()
    local itemIDs = Util.SortedKeys(counts)

    if #itemIDs == 0 then
        ns.PrintRaw("  holding:              nothing")
    else
        ns.PrintRaw("  holding:")
        for _, itemID in ipairs(itemIDs) do
            ns.PrintRaw(("    %dx %s"):format(counts[itemID], Util.GetItemLabel(itemID)))
        end
    end

    local summary = Mail:GetSummary()
    ns.PrintRaw(("  sales record:         %d sold, %d expired, %d cancelled"):format(
        summary.sold, summary.expired, summary.cancelled))

    if summary.sold > 0 then
        ns.PrintRaw(("    taken in:           %s"):format(Util.FormatMoney(summary.net)))
    end

    if (Mail.awaitingAmount or 0) > 0 then
        ns.PrintRaw(("    gold not paid yet:  %d sale(s)"):format(Mail.awaitingAmount))
    end

    local recent = Mail:GetRecent(6)
    if #recent > 0 then
        ns.PrintRaw("  recent:")
        for _, entry in ipairs(recent) do
            local label = entry.itemID and Util.GetItemLabel(entry.itemID)
                or (entry.name or "?")

            if entry.kind == "sold" then
                ns.PrintRaw(("    sold %s for %s%s"):format(
                    label, Util.FormatMoney(entry.net),
                    entry.estimated and "   (from the invoice, gold not paid yet)" or ""))
            else
                ns.PrintRaw(("    %s came back (%s)"):format(label, entry.kind))
            end
        end
    end

    -- Printed raw, mail by mail, to check what the ledger read.
    local mails = Mail:ReadInbox()

    if #mails > 0 then
        ns.PrintRaw("  what the game says, mail by mail:")

        for _, mail in ipairs(mails) do
            local kind = Mail:Classify(mail)

            ns.PrintRaw(("    %d: %s"):format(mail.index, tostring(mail.subject)))
            ns.PrintRaw(("       from=%s  read as=%s  money=%s"):format(
                tostring(mail.sender), kind or "not auction mail",
                Util.FormatMoney(mail.money, { noColor = true })))

            local invoice = Mail:ReadInvoice(mail.index)

            if invoice then
                ns.PrintRaw(("       invoice %s: bid=%s cut=%s deposit=%s held=%s"):format(
                    tostring(invoice.invoiceType),
                    Util.FormatMoney(invoice.bid, { noColor = true }),
                    Util.FormatMoney(invoice.cut, { noColor = true }),
                    Util.FormatMoney(invoice.deposit, { noColor = true }),
                    tostring(invoice.moneyDelay)))
            else
                ns.PrintRaw("       invoice: none")
            end

            -- Everything the invoice returns past the eight ReadInvoice names, so
            -- a new value from the client shows here.
            if hasInvoice then
                local count, results = PackResults(pcall(GetInboxInvoiceInfo, mail.index))

                if results[1] and count > 9 then
                    local tail = {}
                    for position = 10, count do
                        tail[#tail + 1] = ("%d=%s"):format(
                            position - 1, tostring(results[position]))
                    end
                    ns.PrintRaw(("       invoice extras: %s"):format(
                        table.concat(tail, "  ")))
                end
            end

            for _, attachment in ipairs(mail.attachments) do
                ns.PrintRaw(("       attached: %dx %s"):format(
                    attachment.quantity, Util.GetItemLabel(attachment.itemID)))
            end

            if mail.pending then
                ns.PrintRaw("       not recorded yet, still loading")
            end
        end
    end
end)

ns.RegisterCommand("sold", "<name or link>: what it really earned, next to the estimate", function(args)
    local recipe, errorMessage, ambiguous = ns.Profit:Resolve(args)

    if ambiguous then
        ns.Print(("several recipes match '%s'. Try /bts why first"):format(args))
        return
    end

    if not recipe or not recipe.outputItemID then
        ns.Print(errorMessage or "type an item name, or shift-click an item")
        return
    end

    local itemID = recipe.outputItemID
    local summary = Mail:GetSummary(itemID)

    ns.Print(Util.GetItemLabel(itemID))

    if summary.sold == 0 and summary.returned == 0 then
        ns.PrintRaw("  nothing recorded yet. Visit a mailbox after a listing ends")
        return
    end

    ns.PrintRaw(("  sold:             %d listing(s)"):format(summary.sold))
    ns.PrintRaw(("  expired:          %d listing(s)"):format(summary.expired))

    -- Shown, but kept out of the ratio below. Pulling a listing yourself is
    -- not the market turning it down.
    if summary.cancelled > 0 then
        ns.PrintRaw(("  you cancelled:    %d listing(s)"):format(summary.cancelled))
    end

    if summary.sellThrough then
        ns.PrintRaw(("  sell-through:     %d%%   (of %d that sold or expired)")
            :format(math.floor(summary.sellThrough * 100 + 0.5),
                summary.sold + summary.expired))
    end

    if summary.sold > 0 then
        ns.PrintRaw(("  taken in:         %s%s"):format(Util.FormatMoney(summary.net),
            summary.estimated > 0
                and ("   (%d still being paid out)"):format(summary.estimated) or ""))

        if summary.cut > 0 then
            ns.PrintRaw(("    auction cut:    %s"):format(Util.FormatMoney(summary.cut)))
        end

        -- Per listing sold: a sale records no quantity, so this is not a
        -- per-unit figure and is labelled so beside the estimate below.
        local perSale = summary.net / summary.sold
        ns.PrintRaw(("  average per sale: %s"):format(Util.FormatMoney(perSale)))

        -- The comparison worth having: what the Profit tab promised against
        -- what the auction house paid. Deposits lost on listings that came
        -- back are part of that answer and are easy to forget.
        local analysis = ns.Profit:Analyse(recipe.recipeID or recipe.id)

        if analysis and analysis.priceable then
            ns.PrintRaw(("  estimated at:     %s per unit"):format(
                Util.FormatMoney(analysis.unitRevenue)))
        end
    end
end)
