-- A sale is written down once when its mail is pushed out of a full mailbox and
-- comes back, and no sale is ever missed for it.
--
-- The game lists the newest 50 mails and the server holds the rest. A mail
-- pushed out read as gone, then as new, and its sale was written down twice.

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

-- All the server holds, newest first. rig.inbox is the part last listed: a new
-- mail is not in it until the next list, and taking one leaves a gap till then.
local server, listed = {}, 0
-- Whether the total falls when a mail is taken, or only with the next list.
-- Not known for the real client, so everything runs both ways.
local totalFallsAtOnce
-- Without the total the ledger goes only by what is listed.
local noTotal = false
GetInboxNumItems = function()
    if noTotal then return #rig.inbox end
    return #rig.inbox, listed
end
GetInboxHeaderInfo = function(index)
    local mail = rig.inbox[index]
    if not mail then return nil end
    return nil, nil, mail.sender, mail.subject, mail.money or 0, mail.cod or 0,
        (mail.ends - clock) / 86400, #(mail.items or {})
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

local function List()
    rig.inbox = {}
    for i = 1, math.min(50, #server) do rig.inbox[i] = server[i] end
    listed = #server
end
local function Look() List() Mail:Read() end
local function Reset()
    clock = START
    server = {}
    List()
    ns.db.mailLedger = {}
    Mail.inboxUpdatedThisVisit = true
    Mail.nameCache = nil
end
--- A mail that lands `after` seconds later (ten minutes, if not told).
local function Lands(mail, after)
    clock = clock + (after or 600)
    mail.sender = mail.sender or "Auction House"
    mail.ends = clock + (mail.days or 30) * 86400
    table.insert(server, 1, mail)
    return mail
end
local function Sale(after, name)
    return Lands({ subject = "Auction successful: " .. (name or "Linen Bag"), money = 300 }, after)
end
local function Letter(after) return Lands({ sender = "Friend", subject = "Hello" }, after) end
local function Expired() return Lands({ subject = "Auction expired: Linen Cloth",
    items = { { itemID = CLOTH, count = 20 } } }) end
local function Drop(list, mail)
    for i, other in ipairs(list) do
        if other == mail then table.remove(list, i) return true end
    end
end
--- Taken, before the server sends the next list.
local function Take(mail)
    Drop(server, mail)
    if Drop(rig.inbox, mail) and totalFallsAtOnce then listed = listed - 1 end
    clock = clock + 1
end
local function Written(kind)
    local count = 0
    for _, entry in ipairs(Mail:GetLedger().entries) do
        if entry.kind == (kind or "sold") then count = count + 1 end
    end
    return count
end

local function Scenes()
    print("a full box: the oldest sale is pushed out and comes back")
    Reset()
    Sale()
    for _ = 1, 49 do Letter() end
    Look()
    check("the sale is written down",                       Written(), 1)
    local newest = Letter()
    Look()
    check("out of sight, nothing changes",                  Written(), 1)
    Take(newest) Mail:Read() Look()
    check("back in sight, it is not written down again",    Written(), 1)
    Mail:Read()
    check("nor on the next look",                           Written(), 1)

    print("out and back again while another mail is loading")
    newest = Letter()
    Look()
    Take(newest) Mail:Read()
    local slow = Expired()
    Take(server[5])
    slow.loading = true
    Look()
    check("back while a return is loading",                 Written(), 1)
    slow.loading = nil
    Mail:Read()
    newest = Letter()
    Look()
    Take(newest) Look()
    check("still written down once",                        Written(), 1)
    check("and so is the return",                           Written("expired"), 1)

    print("sixty like sales seconds apart, the fifty shown are taken")
    Reset()
    for _ = 1, 60 do Sale(2) end
    Look()
    check("the fifty shown are written down",               Written(), 50)
    for _ = 1, 50 do Take(rig.inbox[1]) Mail:Read() end
    Look()
    check("the ten behind them are too",                    Written(), 60)

    print("the same, listed again halfway")
    Reset()
    for _ = 1, 60 do Sale(2) end
    Look()
    for _ = 1, 7 do Take(rig.inbox[1]) Mail:Read() end
    Look()
    check("seven more come into sight",                     Written(), 57)
    for _ = 1, 7 do Take(rig.inbox[1]) Mail:Read() end
    Look()
    check("then the last three",                            Written(), 60)

    print("fifty like sales, five more push the oldest out")
    Reset()
    for _ = 1, 50 do Sale(2) end
    Look()
    for _ = 1, 5 do Sale(20) end
    Look()
    check("the five new ones are written down",             Written(), 55)
    for _ = 1, 50 do Take(rig.inbox[1]) Mail:Read() end
    Look()
    check("the five that come back are not",                Written(), 55)

    print("like sales pushed out, and one more lands as they come back")
    Reset()
    for _ = 1, 50 do Sale(2) end
    Look()
    Sale(20) Sale(20)
    Look()
    for _ = 1, 3 do Take(rig.inbox[1]) Mail:Read() end
    Sale(20)
    Look()
    check("the new one counts, the old two don't",          Written(), 53)

    print("more new mail than the box can show, since the last visit")
    Reset()
    for _ = 1, 50 do Sale(2) end
    Look()
    for _ = 1, 70 do Sale(2) end
    Look()
    local before = Written()
    while #server > 0 do
        for _ = 1, #rig.inbox do Take(rig.inbox[1]) Mail:Read() end
        Look()
    end
    check("every sale counts, seen or not",                 before >= 50 and Written() >= 120, true)

    print("a look-alike sold after the first was taken")
    Reset()
    local first = Sale()
    for _ = 1, 49 do Letter() end
    Look()
    newest = Letter()
    Look()
    Take(newest) Mail:Read() Look()
    Take(first) Mail:Read()
    Sale()
    Look()
    check("two sales",                                      Written(), 2)

    print("mail that runs out in three days sits in the full box")
    Reset()
    Sale()
    for n = 1, 49 do Lands({ sender = "Friend", subject = "Pay me", cod = 5, days = n % 9 == 0 and 3 or 30 }) end
    Look()
    newest = Letter()
    Look()
    Take(newest) Mail:Read() Look()
    check("the sale is written down once",                  Written(), 1)

    print("a mail out of sight ran out while the box was shut")
    Reset()
    Lands({ sender = "Friend", subject = "Pay me", cod = 5, days = 3 })
    for _ = 1, 49 do Sale(2) end
    Look()
    Sale(20) Sale(20)
    Look()
    table.remove(server)
    clock = clock + 4 * 86400
    Sale(20)
    Look()
    while #server > 0 do
        for _ = 1, #rig.inbox do Take(rig.inbox[1]) Mail:Read() end
        Look()
    end
    check("no sale is missed",                              Written() >= 52, true)

    print("the history cleared while a sale is out of sight")
    Reset()
    Sale()
    for _ = 1, 49 do Letter() end
    Look()
    newest = Letter()
    Look()
    Mail:ResetLedger()
    Take(newest) Look()
    check("it is written down when it is back",             Written(), 1)

    print("a return pushed out comes back still loading")
    Reset()
    local back = Expired()
    for _ = 1, 49 do Letter() end
    Look()
    newest = Letter()
    Look()
    back.loading = true
    Take(newest) Look()
    back.loading = nil
    Mail:Read()
    check("written down once",                              Written("expired"), 1)

    print("a sale taken and one like it listed before the box is read")
    Reset()
    Sale()
    for _ = 1, 48 do Letter() end
    first = Sale()
    Look()
    Letter()
    Look()
    Take(first)
    Sale(60)
    Look()
    while #server > 0 do
        for _ = 1, #rig.inbox do Take(rig.inbox[1]) Mail:Read() end
        Look()
    end
    check("all three sales count",                          Written(), 3)

    print("the same, and the new one is pushed out")
    Reset()
    for _ = 1, 49 do Letter() end
    first = Sale()
    Look()
    Take(first)
    Sale(60)
    Look()
    for _ = 1, 50 do newest = Letter() Look() end
    Take(newest) Look()
    check("both sales count",                               Written(), 2)

    print("a sale taken while a return is loading, then one like it")
    Reset()
    Sale()
    for _ = 1, 47 do Letter() end
    Expired()
    first = Sale()
    Look()
    slow = Expired()
    slow.loading = true
    Look()
    Take(first) Mail:Read()
    Sale()
    Look()
    slow.loading = nil
    Mail:Read()
    while #server > 0 do
        for _ = 1, #rig.inbox do Take(rig.inbox[1]) Mail:Read() end
        Look()
    end
    check("all three sales count",                          Written(), 3)

    print("one that passed as a look-alike is pushed out: its own price still counts")
    Reset()
    Sale().money = 99999
    for _ = 1, 50 do Sale(20) end
    Look()
    Take(rig.inbox[1]) Mail:Read() Look()
    Sale(20)
    Look()
    while #server > 0 do
        for _ = 1, #rig.inbox do Take(rig.inbox[1]) Mail:Read() end
        Look()
    end
    local priced = 0
    for _, entry in ipairs(Mail:GetLedger().entries) do
        if entry.net == 99999 then priced = priced + 1 end
    end
    check("it is written down",                             priced, 1)

    print("a sale with no amount yet pushes out one like it, and more are sold")
    Reset()
    Sale()
    for _ = 1, 49 do Letter() end
    Look()
    local held = Sale()
    held.money = 0
    Look()
    local later = { Sale(), Sale(), Sale() }
    Look()
    for _, sale in ipairs(later) do Take(sale) Mail:Read() end
    held.money = 300
    Look()
    check("the later ones don't wait for it",               Written() >= 4, true)

    print("stacks taken from the last return in a full box")
    Reset()
    local three = Expired()
    three.items = { { itemID = CLOTH, count = 20 }, { itemID = CLOTH, count = 20 }, { itemID = CLOTH, count = 20 } }
    for _ = 1, 49 do Letter() end
    Look()
    table.remove(three.items) Mail:Read()
    newest = Letter()
    Look()
    Take(newest) Look()
    table.remove(three.items) Mail:Read()
    check("written down once",                              Written("expired"), 1)
end

--- Any order of new mail, taking and looking.
-- @return for each look, how many sales first shown in it were not written
--   down, and how many were written down again
local function AnyOrder(seed)
    local state = seed
    local function Roll(n) state = (state * 16807) % 2147483647 return state % n + 1 end
    Reset()
    local shown, missed, again = {}, {}, 0
    local function Read()
        -- Each name by itself, so one counted twice can't hide one missed.
        local due, upTo = {}, #Mail:GetLedger().entries
        for _, mail in ipairs(rig.inbox) do
            if mail.money and not shown[mail] then
                shown[mail] = true
                local name = mail.subject:match(": (.*)$")
                due[name] = (due[name] or 0) + 1
            end
        end
        Mail:Read()
        local entries = Mail:GetLedger().entries
        for index = upTo + 1, #entries do
            local name = entries[index].name
            due[name] = (due[name] or 0) - 1
        end
        local short = 0
        for _, count in pairs(due) do
            if count > 0 then short = short + count else again = again - count end
        end
        missed[#missed + 1] = short
    end
    -- One item sold over and over, or up to nine, in a box from half to over full.
    local names = 1 + (seed % 3) * 4
    for _ = 1, 25 + Roll(35) do Sale(Roll(5), "Bag " .. Roll(names)) end
    List() Read()
    for _ = 1, 60 do
        local what = Roll(6)
        if what <= 3 then
            for _ = 1, Roll(what == 1 and 12 or 3) do
                local kind = Roll(8)
                if kind <= 2 then
                    Letter(Roll(40))
                elseif kind == 3 then
                    Lands({ sender = "Friend", subject = "Pay me", cod = 5, days = 3 }, Roll(40))
                else
                    Sale(Roll(40), "Bag " .. Roll(names))
                end
            end
            if what == 1 and Roll(12) == 1 then for _ = 1, 55 do Sale(1, "Bag " .. Roll(names)) end end
        else
            -- Sometimes several are taken before the box is read.
            local quick = Roll(5) == 1
            for _ = 1, Roll(what == 6 and 25 or 4) do
                if #rig.inbox > 0 then
                    Take(rig.inbox[Roll(#rig.inbox)])
                    if not quick then Read() end
                end
            end
        end
        if Roll(25) == 1 then
            clock = clock + Roll(3) * 86400
            for i = #server, 1, -1 do
                if server[i].ends <= clock then table.remove(server, i) end
            end
        end
        if Roll(3) > 1 then List() Read() end
    end
    -- Emptied, a list at a time: how many of each name were never written down.
    while #server > 0 do
        List() Read()
        while #rig.inbox > 0 do Take(rig.inbox[1]) Read() end
    end
    local short = {}
    for mail in pairs(shown) do
        local name = mail.subject:match(": (.*)$")
        short[name] = (short[name] or 0) + 1
    end
    for _, entry in ipairs(Mail:GetLedger().entries) do
        if short[entry.name] then short[entry.name] = short[entry.name] - 1 end
    end
    return missed, again, short
end

local first, last = tonumber(rawget(_G, "BOX_FIRST")) or 1, tonumber(rawget(_G, "BOX_LAST")) or 8
for _, atOnce in ipairs({ true, false }) do
    totalFallsAtOnce = atOnce
    print("")
    print(atOnce and "the total falls as mail is taken" or "the total falls with the next list")
    Scenes()
    local worse, less, more, lost, lostBefore = 0, 0, 0, 0, 0
    for seed = first, last do
        noTotal = true
        local missedBefore, againBefore, shortBefore = AnyOrder(seed * 7919)
        noTotal = false
        local missed, again, short = AnyOrder(seed * 7919)
        for look, count in ipairs(missed) do
            if count > missedBefore[look] then worse = worse + 1 end
            lost, lostBefore = lost + count, lostBefore + missedBefore[look]
        end
        for name, count in pairs(short) do
            if count > math.max(0, shortBefore[name]) then worse = worse + 1 end
        end
        less, more = less + again, more + againBefore
    end
    print(("counted again: %d, was %d; missed: %d, was %d"):format(less, more, lost, lostBefore))
    check("in any order, no sale is missed for it",         worse, 0)
    check("and fewer are counted again",                    less < more, true)
end
