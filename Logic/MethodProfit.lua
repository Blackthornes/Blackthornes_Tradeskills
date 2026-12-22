-- Blackthornes Tradeskills -- Logic/MethodProfit.lua
-- What you made, by the way you made it.
--
-- Asked by a player on 2026-10-11 (the owner agreeing): is there a place that
-- shows the profit from crafting, disenchanting, vendoring and flipping
-- individual items? The Sales tab knew auction profit for crafted items only,
-- and the gold chart knows sources but not items. This brings them together:
--
--   Crafted       auction sales of things you made, against what they cost
--   Flipped       auction sales of things you bought on the auction house
--   Vendored      things a vendor bought from you
--   Disenchanted  what the materials are worth, against what the item cost
--   Farmed        auction sales of things you looted, gathered or fished
--                 (Blackthornes Farmer's records say so; no cost, all profit)
--   Other         auction sales of things with no cost known
--
-- Auction sales are read from the Sales tab's mail ledger, as they stand.
-- Vendor sales and disenchants have no ledger, so each is written down as it
-- happens (`events`), per realm, with no names. What was paid for an item on
-- the auction house is kept as a short list per item (`buys`) so a later sale
-- or disenchant has a cost to be measured against.
--
-- A cost is the craft cost when the item was crafted (Logic/CraftedCost.lua),
-- or the average of what was paid for it on the auction house when it was
-- bought there after its last craft (CraftedCost:SaleCost decides). An item
-- with neither (loot) has no cost: it counts as all profit, and the figures
-- say how many units that was.
--
-- Trades with other players that count as sales (Logic/TradeSales.lua) go
-- under the same methods, with no auction cut and no deposit.
--
-- Nothing here is written into the ledger or rewrites an old record.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local MethodProfit = ns.NewModule("MethodProfit")

local Util = ns.Util

--- In the order they are listed.
MethodProfit.METHODS = {
    { key = "crafted",      text = L["Crafted"],      hint = L["made by you"] },
    { key = "flipped",      text = L["Flipped"],      hint = L["bought at auction, sold again"] },
    { key = "vendored",     text = L["Vendored"],     hint = L["sold to a vendor"] },
    { key = "disenchanted", text = L["Disenchanted"], hint = L["broken down for materials"] },
    { key = "farmed",       text = L["Farmed"],       hint = L["looted or gathered"] },
    -- No cost known, so what it brought in can't be called profit: shown,
    -- but kept out of Profit, on a line of its own (the owner, 2026-11-10).
    { key = "other",        text = L["Other sales"],  hint = L["sold at auction, cost not known"],
      uncounted = true },
}

--- Did you loot, gather or fish this yourself? Asked of Blackthornes
--- Farmer (`Looted:Has`, 2026-10-16), inside a pcall, read only; false
--- without Farmer. `cache` keeps the answers for one Summary.
function MethodProfit:Farmed(itemID, cache)
    if not itemID then return false end
    if cache and cache[itemID] ~= nil then return cache[itemID] end

    local answer = false
    local farmer = rawget(_G, "BlackthornesFarmer")
    local looted = type(farmer) == "table" and farmer.Looted
    if type(looted) == "table" and type(looted.Has) == "function" then
        local ok, has = pcall(looted.Has, looted, itemID)
        answer = ok and has == true
    end
    if cache then cache[itemID] = answer end
    return answer
end

--- Which gathering profession brings this item in, told by the item's own
--- kind: Trade Goods (class 7) Leather is Skinning, Metal & Stone is Mining
--- and Herb is Herbalism. Nil for anything else (loot, fish) and when the
--- client won't say. Splits Farmed the way Crafted is split (a player's
--- ask, 2026-12-15).
MethodProfit.GATHER_SUBCLASS = { [6] = "Skinning", [7] = "Mining", [9] = "Herbalism" }

function MethodProfit:GatherProfession(itemID)
    if not itemID then return nil end
    local items = rawget(_G, "C_Item")
    local instant = type(items) == "table" and items.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
    if type(instant) ~= "function" then return nil end
    local ok, _, _, _, _, _, classID, subclassID = pcall(instant, itemID)
    if not ok or classID ~= 7 then return nil end
    return self.GATHER_SUBCLASS[subclassID]
end

local DAY = 86400

-- Events kept per realm and for how long.
MethodProfit.MAX_EVENTS = 3000
MethodProfit.KEEP = 400 * DAY

-- Auction sales kept once they leave the mail ledger (Data/Mail.lua keeps
-- only its newest 400 entries). A busy seller filled the ledger in a day,
-- so every period from Today to All showed the same day (a player's
-- report, 2026-11-20). Kept for KEEP, at most this many.
MethodProfit.MAX_OLDER_SALES = 6000

-- Purchases kept per item, and how long one is used as a cost.
MethodProfit.MAX_BUYS = 20
MethodProfit.BUY_LIFE = 60 * DAY

--------------------------------------------------------------------------------
-- Storage
--------------------------------------------------------------------------------

--- This realm's record: { events = {...}, buys = { [itemID] = {...} },
--- sold = {...}, lost = {...} }. `sold` holds auction sales that left the
--- mail ledger, `lost` the deposits of listings that came back (never rename).
function MethodProfit:GetLog()
    if not ns.db then return { events = {}, buys = {} } end

    ns.db.methodLog = ns.db.methodLog or {}
    local realm = ns.Config:GetRealmKey()
    local log = ns.db.methodLog[realm]

    if type(log) ~= "table" then
        log = {}
        ns.db.methodLog[realm] = log
    end
    if type(log.events) ~= "table" then log.events = {} end
    if type(log.buys) ~= "table" then log.buys = {} end
    if type(log.sold) ~= "table" then log.sold = {} end
    if type(log.lost) ~= "table" then log.lost = {} end

    return log
end

local function Now() return time() end

--------------------------------------------------------------------------------
-- Costs
--------------------------------------------------------------------------------

--- A purchase on the auction house: what was paid, in all, for how many.
function MethodProfit:NoteBought(itemID, quantity, paid)
    quantity = tonumber(quantity)
    paid = tonumber(paid)
    if not itemID or not quantity or quantity <= 0 or not paid or paid <= 0 then return end

    local buys = self:GetLog().buys
    local list = buys[itemID]
    if type(list) ~= "table" then
        list = {}
        buys[itemID] = list
    end

    local at = Now()
    list[#list + 1] = { n = quantity, paid = paid, at = at }
    while #list > self.MAX_BUYS do table.remove(list, 1) end

    -- The Bought view's own log, with who bought it (Logic/BuyLog.lua).
    if ns.BuyLog then pcall(ns.BuyLog.Note, ns.BuyLog, itemID, quantity, paid, at) end
end

--- What one of an item cost on the auction house, on average, over the
--- purchases still counted; nil when there are none.
function MethodProfit:BuyCost(itemID)
    local list = itemID and self:GetLog().buys[itemID]
    if type(list) ~= "table" then return nil end

    local since = Now() - self.BUY_LIFE
    local units, paid = 0, 0
    for _, buy in ipairs(list) do
        if type(buy) == "table" and (tonumber(buy.at) or 0) >= since then
            units = units + (tonumber(buy.n) or 0)
            paid = paid + (tonumber(buy.paid) or 0)
        end
    end

    if units <= 0 then return nil end
    return math.floor(paid / units + 0.5)
end

--- The newest auction house buy of an item at or before `before`, and what
--- one cost on average over the buys counted then (those within BUY_LIFE
--- of it). nil when there is none.
-- @return newest buy's time, each
function MethodProfit:BuyBefore(itemID, before)
    local list = itemID and self:GetLog().buys[itemID]
    if type(list) ~= "table" then return nil end

    before = tonumber(before) or Now()
    local since = before - self.BUY_LIFE
    local newest
    local units, paid = 0, 0
    for _, buy in ipairs(list) do
        local n, cost, at = type(buy) == "table" and tonumber(buy.n),
            type(buy) == "table" and tonumber(buy.paid), type(buy) == "table" and tonumber(buy.at)
        if n and n > 0 and cost and cost > 0 and at and at >= since and at <= before then
            units = units + n
            paid = paid + cost
            if not newest or at > newest then newest = at end
        end
    end

    if not newest then return nil end
    return newest, math.floor(paid / units + 0.5)
end

--- What you paid for an item on the auction house, for its tooltip (a
--- player asked, 2026-11-12): the newest buy still counted, and the average
--- over every buy still counted. nil when there are none.
-- @return { each, at, average, units, buys } or nil
function MethodProfit:BoughtSummary(itemID)
    local list = itemID and self:GetLog().buys[itemID]
    if type(list) ~= "table" then return nil end

    local since = Now() - self.BUY_LIFE
    local newest
    local units, paid, buys = 0, 0, 0
    for _, buy in ipairs(list) do
        local n, cost, at = type(buy) == "table" and tonumber(buy.n),
            type(buy) == "table" and tonumber(buy.paid), type(buy) == "table" and tonumber(buy.at)
        if n and n > 0 and cost and cost > 0 and at and at >= since then
            units = units + n
            paid = paid + cost
            buys = buys + 1
            if not newest or at >= newest.at then
                newest = { each = math.floor(cost / n + 0.5), at = at }
            end
        end
    end

    if not newest then return nil end
    newest.average = math.floor(paid / units + 0.5)
    newest.units = units
    newest.buys = buys
    return newest
end

--- What one of an item cost you, and how that is known.
-- @return each, "made" | "bought", or nil when it cost you nothing known
function MethodProfit:CostOf(itemID)
    local made = itemID and ns.CraftedCost and ns.CraftedCost:Get(itemID)
    if made then return made.cost, "made" end

    local each = self:BuyCost(itemID)
    if each then return each, "bought" end

    return nil
end

--------------------------------------------------------------------------------
-- Writing it down
--------------------------------------------------------------------------------

--- One thing sold to a vendor or disenchanted.
-- @param method  "vendored" or "disenchanted"
function MethodProfit:Record(method, itemID, units, income, cost, at)
    if not itemID or (tonumber(units) or 0) <= 0 then return end

    local log = self:GetLog()
    local events = log.events

    events[#events + 1] = {
        t = at or Now(), m = method, id = itemID, n = units,
        inc = math.max(0, tonumber(income) or 0), c = cost,
    }

    if #events > self.MAX_EVENTS then table.remove(events, 1) end
    self.version = (self.version or 0) + 1
end

--- An auction sale leaving the mail ledger, kept small so Profit by method
--- still counts it in the longer periods. Returns and the like are let go.
function MethodProfit:KeepOlderSale(entry)
    if type(entry) ~= "table" then return end
    local t = tonumber(entry.t)
    if not t then return end

    -- A listing that came back keeps only its lost deposit.
    if (entry.kind == "expired" or entry.kind == "removed") and (tonumber(entry.lostDeposit) or 0) > 0 then
        local lost = self:GetLog().lost
        lost[#lost + 1] = {
            t = t, k = entry.kind, id = entry.itemID, n = tonumber(entry.quantity),
            d = math.floor(tonumber(entry.lostDeposit)), w = entry.who,
        }
        while #lost > self.MAX_OLDER_SALES do table.remove(lost, 1) end
        self.version = (self.version or 0) + 1
        return
    end
    if entry.kind ~= "sold" then return end

    local sold = self:GetLog().sold
    sold[#sold + 1] = {
        t = t, id = entry.itemID, nm = (not entry.itemID) and entry.name or nil,
        n = tonumber(entry.quantity), net = tonumber(entry.net) or 0,
        dep = tonumber(entry.deposit), c = type(entry.cost) == "number" and entry.cost or nil,
        b = entry.bought and true or nil, w = entry.who, ma = tonumber(entry.madeAt),
    }
    while #sold > self.MAX_OLDER_SALES do table.remove(sold, 1) end
    self.version = (self.version or 0) + 1
end

--- A kept sale as the ledger entry it was, for Summary and Sellers.
local function OlderLost(kept)
    return { kind = kept.k == "removed" and "removed" or "expired", t = kept.t, itemID = kept.id,
        quantity = kept.n, lostDeposit = kept.d, who = kept.w }
end

local function OlderEntry(sale)
    return {
        kind = "sold", t = sale.t, itemID = sale.id, name = sale.nm, quantity = sale.n,
        net = sale.net, deposit = sale.dep, cost = sale.c, bought = sale.b, who = sale.w, madeAt = sale.ma,
    }
end

--- Drop events too old to be asked for. Quietly, once per login.
function MethodProfit:Prune()
    local log = self:GetLog()
    local oldest = Now() - self.KEEP
    for _, list in ipairs({ log.events, log.sold, log.lost }) do
        for i = #list, 1, -1 do
            local event = list[i]
            if type(event) ~= "table" or (tonumber(event.t) or 0) < oldest then
                table.remove(list, i)
            end
        end
    end
end

--- A disenchant: what the materials are worth against what the item cost.
function MethodProfit:NoteDisenchant(itemID, results)
    if not itemID or type(results) ~= "table" then return end

    local worth = 0
    for materialID, count in pairs(results) do
        local price = ns.Disenchant and ns.Disenchant:GetMaterialPrice(materialID)
        if price then worth = worth + price * (tonumber(count) or 0) end
    end

    local each = self:CostOf(itemID)
    self:Record("disenchanted", itemID, 1, worth, each)
end

--------------------------------------------------------------------------------
-- Sold to a vendor
--------------------------------------------------------------------------------
--
-- The game never says "sold". It moves three things: the item leaves the
-- bags, the gold comes in and the stack joins the vendor's buyback list. The
-- list says what was paid but holds only 12, so once it is full of one item
-- the next sale of it looks like no change. The bags and the gold tell the
-- sales the list can't show. All three are looked at together, a moment
-- after the last of them moved, because they land in any order.

-- Seconds with nothing moving before a look.
MethodProfit.SETTLE = 0.4

-- How many sales the buyback list holds.
MethodProfit.BUYBACK_SIZE = 12

local function Gold()
    if type(GetMoney) ~= "function" then return nil end
    local ok, gold = pcall(function() return GetMoney() + 0 end)
    return ok and gold or nil
end

local function Bags()
    local inventory = ns.Inventory
    if not (inventory and inventory.GetBagCounts) then return nil end
    local ok, counts = pcall(function()
        inventory:InvalidateBagCounts()
        return inventory:GetBagCounts()
    end)
    return ok and type(counts) == "table" and counts or nil
end

--- A list as { [key] = how many }, and one stack for each key.
local function Tally(list)
    local counts, sample = {}, {}
    for _, item in ipairs(list) do
        local key = ("%s:%s:%s"):format(item.itemID, item.quantity, item.price)
        counts[key] = (counts[key] or 0) + 1
        sample[key] = item
    end
    return counts, sample
end

--- Take back what was written down for a stack sold to a vendor: it was
--- bought back. The newest sales at that price go first.
function MethodProfit:TakeBack(itemID, units, income)
    if not itemID or (tonumber(units) or 0) <= 0 then return end

    local each = income / units
    local events = self:GetLog().events
    for i = #events, 1, -1 do
        if units <= 0 then break end
        local event = events[i]
        if type(event) == "table" and event.m == "vendored" and event.id == itemID
            and (tonumber(event.n) or 0) > 0 and math.abs((tonumber(event.inc) or 0) / event.n - each) < 1 then
            local left = event.n - units
            units = units - event.n
            if left <= 0 then
                table.remove(events, i)
            else
                event.inc = math.max(0, event.inc - math.floor(each * (event.n - left) + 0.5))
                if type(event.c) == "number" then event.c = event.c / event.n * left end
                event.n = left
            end
            self.version = (self.version or 0) + 1
        end
    end
end

--- The buyback list as it stands, { {itemID, quantity, price} } with the
--- price for the whole stack. The first look of a visit is the baseline:
--- those were sold before.
-- @param whole  false when an entry on it could not be read
function MethodProfit:NoteBuyback(list, whole)
    if type(list) ~= "table" then return end

    local visit = self.buybackSeen
    if not visit then
        -- Away from the vendor, a list read late starts no visit.
        if self.leftVendor then return end
        visit = { latest = list, bags = Bags(), gold = Gold(), goldIn = 0, goldOut = 0 }
        visit.before, visit.old = Tally(list)
        self.buybackSeen = visit
        return
    end
    visit.latest, visit.partial = list, whole == false
    self:SettleSoon()
end

--- Look once nothing has moved for a moment.
function MethodProfit:SettleSoon()
    local visit = self.buybackSeen
    if not visit then return end
    if not (C_Timer and C_Timer.After) then return self:Settle() end

    local token = {}
    visit.token = token
    C_Timer.After(self.SETTLE, function()
        if MethodProfit.buybackSeen == visit and visit.token == token then MethodProfit:Settle() end
    end)
end

--- Gold moved. Each step is kept apart, so gold spent never hides gold in.
function MethodProfit:GoldMoved()
    local visit = self.buybackSeen
    local gold = visit and Gold()
    if not gold then return end
    local step = gold - (visit.gold or gold)
    visit.gold = gold
    if step > 0 then visit.goldIn = visit.goldIn + step else visit.goldOut = visit.goldOut - step end
end

--- A trade with another player went through while a vendor's window was
--- open. What it moved is taken out of the visit, or a full buyback list
--- would read it as one more sale to the vendor.
-- @param trade  { items, got, gold, paid } as Logic/TradeSales.lua read it
function MethodProfit:LeaveOutTrade(trade)
    local visit = self.buybackSeen
    if not visit then return end
    -- The gold was looked at before the game said the trade went through:
    -- there is nothing of it left to take out.
    self:GoldMoved()
    if visit.goldIn < trade.gold or visit.goldOut < trade.paid then return end
    if visit.bags then
        for _, item in ipairs(trade.items) do
            visit.bags[item.id] = (visit.bags[item.id] or 0) - item.n
        end
        for _, item in ipairs(trade.got) do
            visit.bags[item.id] = (visit.bags[item.id] or 0) + item.n
        end
    end
    visit.goldIn = visit.goldIn - trade.gold
    visit.goldOut = visit.goldOut - trade.paid
end

--- Work out what was sold and what was bought back since the last look, and
--- write it down.
function MethodProfit:Settle()
    local visit = self.buybackSeen
    if not visit then return end

    -- Read again now, so the list, the bags and the gold are of one moment.
    -- With the window shut the list can read empty: the last look stands.
    local list, partial = visit.latest, visit.partial
    if ns.Vendor and ns.Vendor.BuybackList then
        local ok, fresh, whole = pcall(ns.Vendor.BuybackList, ns.Vendor)
        if ok and type(fresh) == "table" and not (visit.closing and #fresh < #list) then
            list, partial = fresh, not whole
        end
    end
    -- An entry that won't read looks bought back, then sold. Wait for it.
    if partial and not visit.closing then return end

    self:GoldMoved()
    local bags = Bags()
    local gold, spent = visit.goldIn, visit.goldOut
    local before, old = visit.before, visit.old
    local now, sample = Tally(list)

    -- What left the bags, by item. Below nothing: more came in than left.
    local gone
    if bags and visit.bags then
        gone = {}
        for itemID, count in pairs(visit.bags) do gone[itemID] = count - (bags[itemID] or 0) end
        for itemID, count in pairs(bags) do
            if not visit.bags[itemID] then gone[itemID] = -count end
        end
    end

    -- Off the list: bought back if it was paid for and is in the bags, else
    -- a newer sale pushed it off the end.
    for key, count in pairs(before) do
        local item = old[key]
        for _ = 1, count - (now[key] or 0) do
            if spent < item.price or (gone and (gone[item.itemID] or 0) > -item.quantity) then break end
            spent = spent - item.price
            if gone then gone[item.itemID] = gone[item.itemID] + item.quantity end
            self:TakeBack(item.itemID, item.quantity, item.price)
        end
    end

    -- New on the list: sold.
    for key, count in pairs(now) do
        local item = sample[key]
        for _ = 1, count - (before[key] or 0) do
            if partial and gold < item.price then break end
            gold = gold - item.price
            if gone then gone[item.itemID] = (gone[item.itemID] or 0) - item.quantity end
            local each = self:CostOf(item.itemID)
            self:Record("vendored", item.itemID, item.quantity, item.price, each and each * item.quantity or nil)
        end
    end

    -- A full list hides sales. They left the bags, and a vendor's gold for
    -- them came in that nothing above explains.
    if gone and #list >= self.BUYBACK_SIZE and gold > 0 then
        local pays, hidden = {}, {}
        for _, item in ipairs(list) do pays[item.itemID] = item.price / item.quantity end
        for itemID, count in pairs(gone) do
            if count > 0 then hidden[#hidden + 1] = itemID end
        end
        table.sort(hidden, function(a, b)
            if (pays[a] ~= nil) ~= (pays[b] ~= nil) then return pays[a] ~= nil end
            return a < b
        end)
        for _, itemID in ipairs(hidden) do
            local pay = pays[itemID] or (Util.GetVendorSellPrice and Util.GetVendorSellPrice(itemID)) or 0
            local units = pay > 0 and math.min(gone[itemID], math.floor(gold / pay)) or 0
            if units > 0 then
                local income = math.floor(pay * units + 0.5)
                gold = gold - income
                local each = self:CostOf(itemID)
                self:Record("vendored", itemID, units, income, each and each * units or nil)
            end
        end
    end

    visit.before, visit.old, visit.latest, visit.partial = now, sample, list, nil
    visit.bags, visit.goldIn, visit.goldOut = bags, 0, 0
end

--------------------------------------------------------------------------------
-- Asking
--------------------------------------------------------------------------------

--- The start and end of a period, as the gold chart counts it.
-- @param period  "session" | "today" | "week" | "month" | "pick"
-- @return from, to (to is exclusive)
function MethodProfit.Range(period, fromKey, toKey, now)
    now = now or Now()
    local GoldLog = ns.GoldLog

    if period == "session" then
        return (GoldLog and GoldLog.sessionStart) or now, now + 1
    elseif period == "today" then
        return GoldLog.DayStart(now), now + 1
    elseif period == "month" then
        return now - 30 * DAY, now + 1
    elseif period == "quarter" then
        return now - 91 * DAY, now + 1
    elseif period == "year" then
        return now - 365 * DAY, now + 1
    elseif period == "all" then
        return 0, now + 1
    elseif period == "pick" and fromKey and toKey then
        local low, high = math.min(fromKey, toKey), math.max(fromKey, toKey)
        return GoldLog.KeyStart(low), GoldLog.DayStart(GoldLog.KeyStart(high), 1)
    end

    return now - 7 * DAY, now + 1
end

local function NewGroup()
    return { n = 0, income = 0, cost = 0, unknown = 0, lost = 0, traded = 0, items = {} }
end

-- A sale with no item ID (the mail named something the client could not
-- match) is kept under its name, so each shows as itself rather than all
-- of them lumped as one "unknown item".
local function Add(group, itemID, units, income, cost, name)
    group.n = group.n + units
    group.income = group.income + income
    group.cost = group.cost + (cost or 0)
    if not cost then group.unknown = group.unknown + units end

    local key = itemID or (type(name) == "string" and name ~= "" and ("name:" .. name)) or 0
    local item = group.items[key]
    if not item then
        item = { itemID = itemID, n = 0, income = 0, cost = 0, unknown = 0, lost = 0 }
        if not itemID and type(name) == "string" and name ~= "" then item.name = name end
        group.items[key] = item
    end
    item.n = item.n + units
    item.income = item.income + income
    item.cost = item.cost + (cost or 0)
    if not cost then item.unknown = item.unknown + units end
    return item
end

-- A deposit lost on a listing that came back, under the item it was for.
local function AddLost(group, itemID, lost)
    group.lost = group.lost + lost
    local key = itemID or 0
    local item = group.items[key]
    if not item then
        item = { itemID = itemID, n = 0, income = 0, cost = 0, unknown = 0, lost = 0 }
        group.items[key] = item
    end
    item.lost = item.lost + lost
    return item
end

local function ByProfit(a, b)
    if a.profit ~= b.profit then return a.profit > b.profit end
    if (a.itemID or 0) ~= (b.itemID or 0) then return (a.itemID or 0) < (b.itemID or 0) end
    return tostring(a.name or "") < tostring(b.name or "")
end

--- Was this sale made by `who`? Any of that character's records counts.
local function SoldBy(entry, who)
    if not who then return true end
    local by = entry.who
    if by == nil then return false end
    if by == who then return true end
    local characters = ns.Characters
    if characters and characters.Same then
        local ok, same = pcall(characters.Same, characters, by, who)
        return ok and same == true
    end
    return false
end

--- Crafted, split by the profession that makes each item, and Farmed by
--- the one that gathers it. Worked out from the items' own `profession`
--- (nil goes under OTHER_CRAFTS or OTHER_FARMED, last).
MethodProfit.OTHER_CRAFTS = "other"
MethodProfit.OTHER_FARMED = "other"

local function SplitByProfession(group, otherKey)
    local byKey, list = {}, {}
    for _, item in ipairs(group.list) do
        local key = item.profession or otherKey
        local sub = byKey[key]
        if not sub then
            sub = NewGroup()
            sub.key = key
            sub.profession = item.profession
            sub.list = {}
            byKey[key] = sub
            list[#list + 1] = sub
        end
        sub.n = sub.n + item.n
        sub.income = sub.income + item.income
        sub.cost = sub.cost + item.cost
        sub.unknown = sub.unknown + item.unknown
        sub.lost = sub.lost + (item.lost or 0)
        sub.traded = sub.traded + (item.traded or 0)
        sub.list[#sub.list + 1] = item
    end
    for _, sub in ipairs(list) do sub.profit = sub.income - sub.cost - sub.lost end
    table.sort(list, function(a, b)
        local aOther, bOther = a.key == otherKey, b.key == otherKey
        if aOther ~= bOther then return bOther end
        if a.profit ~= b.profit then return a.profit > b.profit end
        return tostring(a.key) < tostring(b.key)
    end)
    group.professions = list
end

--- Everything made between `from` and `to`, by method.
-- @param opts  optional { who = character key }: only that character's
--   auction sales. Vendor sales and disenchants have no character, so they
--   are left out while one is picked.
-- @return { methods = { [key] = group }, total = group }, where a group is
--   { n, income, cost, unknown, lost, profit, uncounted, list = { item, ... } } and
--   each item the same for one item, best profit first. A group with
--   `uncounted` (Other sales) is left out of the total's profit; the total
--   carries `uncounted` (what those brought in) and `uncountedN`. Crafted
--   also has `professions`: the same groups, one a profession, each with
--   its own `list`, "other" (no profession known) last. Farmed has them
--   too (Skinning, Mining, Herbalism, then "other") when anything in it
--   was gathered. `traded` on a group or an item is how many of its units
--   were sold in a trade, and the total's `tradedIn` what those brought in.
function MethodProfit:Summary(from, to, opts)
    local who = type(opts) == "table" and opts.who or nil
    local methods = {}
    for _, method in ipairs(self.METHODS) do methods[method.key] = NewGroup() end
    local costs = ns.CraftedCost and ns.CraftedCost:NewSaleCache() or {}

    -- Auction sales, from the ledger.
    local mail = ns.Mail
    if mail and (mail.Entries or mail.GetLedger) then
        local names = mail.NameIndex and mail:NameIndex() or {}
        local farmed = {}

        local entries = mail.Entries and mail:Entries() or mail:GetLedger().entries
        local function CountSale(entry)
            local t = tonumber(entry.t) or 0
            if entry.kind == "sold" and t >= from and t < to and SoldBy(entry, who) then
                local itemID = entry.itemID or names[entry.name]
                local units = math.max(1, tonumber(entry.quantity) or 1)
                local income = math.max(0, (entry.net or 0) - (entry.deposit or 0))
                local key, each = "other", nil

                -- Bought or made, whichever came last before the sale
                -- (CraftedCost:SaleCost), so bought stock of something you
                -- can craft counts as a flip at what you paid.
                if ns.CraftedCost and ns.CraftedCost.SaleCost then
                    local cost, source = ns.CraftedCost:SaleCost(entry, itemID, costs)
                    if cost then key, each = source == "bought" and "flipped" or "crafted", cost end
                elseif entry.bought and type(entry.cost) == "number" then
                    key, each = "flipped", entry.cost
                elseif type(entry.cost) == "number" then
                    key, each = "crafted", entry.cost
                end

                -- No cost known, but you got it yourself: Farmed.
                if key == "other" and self:Farmed(itemID, farmed) then key = "farmed" end

                local item = Add(methods[key], itemID, units, income, each and each * units or nil, entry.name)
                if key == "crafted" and item.profession == nil and ns.CraftedCost
                    and ns.CraftedCost.ProfessionOf then
                    item.profession = ns.CraftedCost:ProfessionOf(itemID, costs) or false
                elseif key == "farmed" and item.profession == nil then
                    item.profession = self:GatherProfession(itemID) or false
                end
            elseif (entry.kind == "expired" or entry.kind == "removed") and t >= from and t < to
                and SoldBy(entry, who) then
                -- A listing that came back lost its deposit. It goes under
                -- the method a sale of it then would have.
                local lost = ns.Profit and ns.Profit.LostDepositOf and ns.Profit.LostDepositOf(entry) or 0
                local itemID = entry.itemID or names[entry.name]
                if lost > 0 and itemID then
                    local key = "other"
                    if ns.CraftedCost and ns.CraftedCost.SaleCost then
                        local cost, source = ns.CraftedCost:SaleCost(entry, itemID, costs)
                        if cost then key = source == "bought" and "flipped" or "crafted" end
                    end
                    if key == "other" and self:Farmed(itemID, farmed) then key = "farmed" end
                    local item = AddLost(methods[key], itemID, lost)
                    if key == "crafted" and item.profession == nil and ns.CraftedCost
                        and ns.CraftedCost.ProfessionOf then
                        item.profession = ns.CraftedCost:ProfessionOf(itemID, costs) or false
                    elseif key == "farmed" and item.profession == nil then
                        item.profession = self:GatherProfession(itemID) or false
                    end
                end
            end
        end
        -- What left the ledger first, then what is still in it.
        for _, sale in ipairs(self:GetLog().sold) do
            if type(sale) == "table" and (tonumber(sale.t) or 0) >= from then
                CountSale(OlderEntry(sale))
            end
        end
        for _, kept in ipairs(self:GetLog().lost) do
            if type(kept) == "table" and (tonumber(kept.t) or 0) >= from then
                CountSale(OlderLost(kept))
            end
        end
        for _, entry in ipairs(entries) do CountSale(entry) end
    end

    -- Trades with other players that count as sales.
    local tradedIn = 0
    if ns.TradeSales then
        local farmed = {}
        ns.TradeSales:EachSale(from, to, function(entry, itemID, units, income, cost, source)
            if not SoldBy({ who = entry.w }, who) then return end
            local key = "other"
            if cost then
                key = source == "bought" and "flipped" or "crafted"
            elseif self:Farmed(itemID, farmed) then
                key = "farmed"
            end
            local item = Add(methods[key], itemID, units, income, cost)
            item.traded = (item.traded or 0) + units
            methods[key].traded = methods[key].traded + units
            tradedIn = tradedIn + income
            if key == "crafted" and item.profession == nil and ns.CraftedCost
                and ns.CraftedCost.ProfessionOf then
                item.profession = ns.CraftedCost:ProfessionOf(itemID, costs) or false
            elseif key == "farmed" and item.profession == nil then
                item.profession = self:GatherProfession(itemID) or false
            end
        end)
    end

    -- Vendor sales and disenchants, as they were written down. They have no
    -- character, so only while everyone is picked.
    if not who then
        for _, event in ipairs(self:GetLog().events) do
            local t = tonumber(event.t) or 0
            local group = methods[event.m]
            if group and t >= from and t < to then
                Add(group, event.id, tonumber(event.n) or 1, tonumber(event.inc) or 0,
                    tonumber(event.c))
            end
        end
    end

    local total = NewGroup()
    total.uncounted, total.uncountedN = 0, 0
    total.tradedIn = tradedIn
    for _, method in ipairs(self.METHODS) do
        local group = methods[method.key]
        group.profit = group.income - group.cost - group.lost
        group.uncounted = method.uncounted or nil

        group.list = {}
        for _, item in pairs(group.items) do
            item.profit = item.income - item.cost - (item.lost or 0)
            if item.profession == false then item.profession = nil end
            group.list[#group.list + 1] = item
        end
        table.sort(group.list, ByProfit)

        total.n = total.n + group.n
        total.income = total.income + group.income
        total.cost = total.cost + group.cost
        if method.uncounted then
            total.uncounted = total.uncounted + group.income
            total.uncountedN = total.uncountedN + group.n
        else
            total.unknown = total.unknown + group.unknown
            total.lost = total.lost + group.lost
        end
    end
    -- Taken in is everything; Profit leaves out what had no known cost,
    -- and takes off the deposits lost on listings that came back.
    total.profit = total.income - total.uncounted - total.cost - total.lost

    SplitByProfession(methods.crafted, MethodProfit.OTHER_CRAFTS)
    -- Farmed opens into rows only when something in it was gathered; all
    -- loot stays one plain list.
    SplitByProfession(methods.farmed, MethodProfit.OTHER_FARMED)
    local farmedRows = methods.farmed.professions
    if #farmedRows == 0 or (#farmedRows == 1 and farmedRows[1].key == MethodProfit.OTHER_FARMED) then
        methods.farmed.professions = nil
    end

    return { methods = methods, total = total }
end

--- The characters who sold something on this realm, for the
--- Character: menu: { { key, name } }, by name. Each character once, under
--- the key it goes by now. Kept until the ledger moves.
function MethodProfit:Sellers()
    local mail = ns.Mail
    if not (mail and (mail.Entries or mail.GetLedger)) then return {} end
    local entries = mail.Entries and mail:Entries() or mail:GetLedger().entries
    local older = self:GetLog().sold
    local trades = ns.TradeSales and ns.TradeSales:List() or {}
    if self.sellersTrades == (ns.TradeSales and ns.TradeSales.version or 0) and self.sellersFor == entries and self.sellersCount == #entries
        and self.sellersOlder == #older and self.sellers then
        return self.sellers
    end

    local raw, seen = {}, {}
    local function Note(by)
        if type(by) == "string" and by ~= "" and not seen[by] then
            seen[by] = true
            raw[#raw + 1] = by
        end
    end
    for _, sale in ipairs(older) do
        if type(sale) == "table" then Note(sale.w) end
    end
    for _, entry in ipairs(entries) do
        Note(entry.kind == "sold" and entry.who)
    end
    for _, trade in ipairs(trades) do
        Note(type(trade) == "table" and trade.s == "counted" and trade.w)
    end

    local characters = ns.Characters
    local list = {}
    for _, by in ipairs(raw) do
        local key = by
        if characters and characters.Canonical then
            local ok, canonical = pcall(characters.Canonical, characters, by)
            if ok and type(canonical) == "string" then key = canonical end
        end
        local found = false
        for _, known in ipairs(list) do
            if known.key == key then found = true break end
            if characters and characters.Same then
                local ok, same = pcall(characters.Same, characters, known.key, key)
                if ok and same then found = true break end
            end
        end
        if not found then
            local name = Util and Util.CharacterName and Util.CharacterName(key) or ""
            if name ~= "" then list[#list + 1] = { key = key, name = name } end
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)

    self.sellersTrades = ns.TradeSales and ns.TradeSales.version or 0
    self.sellersFor, self.sellersCount, self.sellersOlder, self.sellers = entries, #entries, #older, list
    return list
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

function MethodProfit:OnEnable()
    pcall(self.Prune, self)

    -- A new visit starts a new baseline for the buyback list. A sale made
    -- just before the window shut still gets its look.
    local function EndVisit()
        if MethodProfit.buybackSeen then
            pcall(MethodProfit.Settle, MethodProfit)
            MethodProfit.buybackSeen = nil
        end
    end
    ns.RegisterEvent(self, "MERCHANT_SHOW", function()
        MethodProfit.leftVendor = nil
        EndVisit()
    end)
    local function Leave()
        MethodProfit.leftVendor = true
        local visit = MethodProfit.buybackSeen
        if not visit then return end
        if not (C_Timer and C_Timer.After) then return EndVisit() end
        visit.closing = true
        C_Timer.After(MethodProfit.SETTLE, function()
            if MethodProfit.buybackSeen == visit then EndVisit() end
        end)
    end
    ns.RegisterEvent(self, "MERCHANT_CLOSED", Leave)
    -- Forever can end a visit without MERCHANT_CLOSED. Left open, cloth
    -- handed in for gold out in the world would read as a sale.
    ns.RegisterEvent(self, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, _, kind)
        local types = rawget(_G, "Enum") and rawget(Enum, "PlayerInteractionType")
        local merchant = type(types) == "table" and rawget(types, "Merchant") or 5
        if kind == merchant then Leave() end
    end)
    ns.RegisterEvent(self, "PLAYER_MONEY", function()
        MethodProfit:GoldMoved()
        MethodProfit:SettleSoon()
    end)
    for _, event in ipairs({ "MERCHANT_UPDATE", "BAG_UPDATE_DELAYED" }) do
        ns.RegisterEvent(self, event, function() MethodProfit:SettleSoon() end)
    end
end
