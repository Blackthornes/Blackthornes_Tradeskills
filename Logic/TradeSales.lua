-- Blackthornes Tradeskills -- Logic/TradeSales.lua
-- Items sold face to face, in a trade with another player.
--
-- A trade at a fair price counts as a sale by itself. An odd one (paid far
-- more than the item sells for, or less than it cost) waits on the Sales
-- tab's Trades page until the player marks it. Counted trades go into Profit
-- by Method (Logic/MethodProfit.lua) and what reads it, never into auction
-- prices, how fast an item sells, Recent Sales or By Item.
--
-- A trade is written down only when the game said it went through, gold came
-- to you, none left you, you handed something over, and the other player is
-- not one of your own characters. Gold is counted by Logic/GoldLog.lua as
-- before; nothing here touches it.
--
-- Saved per realm in `tradeSales[realm].list` (never rename it), and never
-- shared with anyone:
--   t     when
--   w     which of your characters, its GUID
--   nm    the other player's name
--   g     gold paid, in copper
--   items { { id, n, c = what they cost in all, k = "made" | "bought",
--            v = what they sell for in all at auction,
--            nm = its name when it has a random suffix } }
--   got   { { id, n, nm } }, what the other player gave as well
--   why   the reason it waits, a key of TradeSales.REASONS, nil when fair
--   s     "counted" | "out", nil while it waits

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local TradeSales = ns.NewModule("TradeSales")

-- Paid this many times the auction price, or this share of it, is odd.
TradeSales.FAR_MORE = 3
TradeSales.FAR_LESS = 0.5

-- Materials the buyer handed over count for this long, in seconds.
TradeSales.HANDED_LIFE = 3600

-- After the window closes, the gold and the game's message have this long.
TradeSales.SETTLE = 5

-- The slots that change hands. The seventh only shows an item to enchant.
TradeSales.SLOTS = 6

local DAY = 86400
TradeSales.KEEP = 400 * DAY
TradeSales.MAX = 3000

TradeSales.REASONS = {
    gave    = L["%s also gave you an item"],
    unknown = L["No price known for this item"],
    more    = L["%s paid far more than it sells for"],
    cost    = L["%s paid less than it cost to make"],
    less    = L["%s paid far less than it sells for"],
}

--------------------------------------------------------------------------------
-- Storage
--------------------------------------------------------------------------------

--- This realm's trades, oldest first.
function TradeSales:List()
    if not ns.db then return {} end
    local realm = ns.Config:GetRealmKey()
    if type(realm) ~= "string" then return {} end
    local all = ns.db.tradeSales
    local log = type(all) == "table" and all[realm]
    return type(log) == "table" and type(log.list) == "table" and log.list or {}
end

local function Keep(entry)
    local realm = ns.Config:GetRealmKey()
    -- A realm or side the client couldn't read is no place to keep one.
    if type(realm) ~= "string" or realm:find("^UnknownRealm") or realm:find("%-Neutral$") then return false end
    if type(ns.db.tradeSales) ~= "table" then ns.db.tradeSales = {} end
    local log = ns.db.tradeSales[realm]
    if type(log) ~= "table" then
        log = {}
        ns.db.tradeSales[realm] = log
    end
    if type(log.list) ~= "table" then log.list = {} end
    log.list[#log.list + 1] = entry
    while #log.list > TradeSales.MAX do table.remove(log.list, 1) end
    return true
end

--- Trades too old to be asked for, let go once per login.
function TradeSales:Prune()
    local list, oldest = self:List(), time() - self.KEEP
    for i = #list, 1, -1 do
        if type(list[i]) ~= "table" or (tonumber(list[i].t) or 0) < oldest then table.remove(list, i) end
    end
end

--- Something here changed: Profit by Method's lists are worked out again,
--- and the Sales tab redraws if it is showing them.
function TradeSales:Changed()
    self.version = (self.version or 0) + 1
    if ns.SalesTab and ns.SalesTab.TradesChanged then pcall(ns.SalesTab.TradesChanged) end
end

--------------------------------------------------------------------------------
-- Is it a sale
--------------------------------------------------------------------------------

function TradeSales:CountsFair()
    return ns.Config:Get("countFairTrades") ~= false
end

--- Turn counting fair trades by themselves on or off. On counts the fair
--- ones that wait. Off changes nothing already counted, and neither touches
--- what the player marked.
function TradeSales:SetCountsFair(on)
    ns.Config:Set("countFairTrades", on and true or false)
    if on then
        for _, entry in ipairs(self:List()) do
            if type(entry) == "table" and entry.s == nil and entry.why == nil then entry.s = "counted" end
        end
    end
    self:Changed()
end

--- The player's own mark: "counted" or "out".
function TradeSales:Mark(entry, mark)
    if type(entry) ~= "table" or (mark ~= "counted" and mark ~= "out") then return end
    entry.s = mark
    self:Changed()
end

--- How much of what an item cost was the buyer's own materials, handed over
--- in a trade within the last hour. What is used is taken out of `handed`,
--- so it never comes off twice.
function TradeSales:HandedOff(itemID, count, cost, handed, cache)
    local costs = ns.CraftedCost
    if not (handed and next(handed) and costs and costs.RecipeOf and ns.Cost) then return 0 end
    local recipeID = costs:RecipeOf(itemID, cache)
    if not recipeID then return 0 end
    local ok, made = pcall(ns.Cost.GetCraftCost, ns.Cost, recipeID, nil, nil, { valueOwned = true })
    if not ok or type(made) ~= "table" or not made.priceable then return 0 end
    local each = tonumber(made.perUnit)
    local total = tonumber(made.total)
    if not each or each <= 0 or not total or total <= 0 then return 0 end

    -- How many casts these items took.
    local casts = count * each / total
    local share = 0
    for _, reagent in ipairs(made.reagents or {}) do
        local need = (tonumber(reagent.quantity) or 0) * casts
        local have = tonumber(handed[reagent.itemID]) or 0
        local used = math.min(need, have)
        if used > 0 then
            share = share + (tonumber(reagent.lineCost) or 0) * casts * used / need
            handed[reagent.itemID] = have - used
        end
    end
    return math.min(cost, math.floor(cost * share / (total * casts) + 0.5))
end

--- Fill in what each item cost and sells for, and say why the trade is odd.
-- @param items  { { id, n, link } }, changed in place
-- @return a key of REASONS, or nil for a fair sale
function TradeSales:Judge(items, gold, got, handed)
    local cache = ns.CraftedCost and ns.CraftedCost.NewSaleCache and ns.CraftedCost:NewSaleCache() or {}
    local madeCost, value, unpriced = 0, 0, 0
    local allMade, allPriced, unknown = true, true, false

    for _, item in ipairs(items) do
        local each, source
        if ns.CraftedCost and ns.CraftedCost.SaleCost then
            local ok, cost, from = pcall(ns.CraftedCost.SaleCost, ns.CraftedCost, { t = time() }, item.id, cache)
            if ok and type(cost) == "number" then each, source = cost, from end
        end
        if each then
            item.c = math.floor(each * item.n + 0.5)
            item.k = source == "bought" and "bought" or "made"
        end
        if item.k == "made" then
            local ok, off = pcall(self.HandedOff, self, item.id, item.n, item.c, handed, cache)
            if ok then item.c = item.c - off end
            madeCost = madeCost + item.c
        else
            allMade = false
        end

        local ok, price = pcall(ns.Prices.GetLinkValue, ns.Prices, item.link or item.id)
        if ok and type(price) == "number" and price > 0 then
            item.v = math.floor(price * item.n + 0.5)
            value = value + item.v
        else
            allPriced = false
            if not item.c then unknown = true
            elseif item.k == "bought" then unpriced = unpriced + item.c end
        end
    end

    if #got > 0 then return "gave" end
    if unknown then return "unknown" end
    if allPriced and gold > value * self.FAR_MORE then return "more" end
    if gold < madeCost then return "cost" end
    if not allMade and gold < value * self.FAR_LESS then return "less" end
    -- Bought, with no price known now: far under what it cost you is no sale
    -- to count without asking.
    if unpriced > 0 and gold < (value + unpriced) * self.FAR_LESS then return "unknown" end
    return nil
end

--- The whole name of a random suffix copy, nil for a plain item.
local function SuffixName(item)
    local mail = ns.Mail
    return item.name and mail and mail.SuffixName and mail.SuffixName(item.id, item.name) or nil
end

--- Is this player one of your own characters, on this account or a linked
--- one?
local function IsOwn(guid, name)
    local characters = ns.Characters
    if guid then
        if characters and characters.IsPlaying and characters:IsPlaying(guid) then return true end
        if ns.db and type(ns.db.characters) == "table" and ns.db.characters[guid] ~= nil then return true end
        return false
    end
    local log = ns.GoldLog
    return log and log.IsOwnCharacter and log:IsOwnCharacter(name) or false
end

--- A trade that went through.
-- @param trade  { guid, name, gold, paid, items = { {id, n, link} }, got = { {id, n} } }
-- @return the entry written down, or nil
function TradeSales:Record(trade)
    if type(trade.name) ~= "string" or trade.name == "" then return nil end
    if IsOwn(trade.guid, trade.name) then return nil end

    local buyer = trade.guid or trade.name
    self.handed = self.handed or {}
    local now = time()

    if (trade.gold or 0) <= 0 or (trade.paid or 0) > 0 or #trade.items == 0 then
        -- No sale, but what they handed over may be materials for one.
        if #trade.got > 0 and (trade.paid or 0) == 0 then
            local known = self.handed[buyer]
            if not known or known.t < now - self.HANDED_LIFE then known = { items = {} } end
            known.t = now
            for _, item in ipairs(trade.got) do
                known.items[item.id] = (known.items[item.id] or 0) + item.n
            end
            -- Handed straight back: not materials any more.
            for _, item in ipairs(trade.items) do
                if known.items[item.id] then
                    known.items[item.id] = math.max(0, known.items[item.id] - item.n)
                end
            end
            self.handed[buyer] = known
        end
        return nil
    end

    -- Only under a character known by its GUID.
    local who = ns.Config:GetCharacterKey()
    if type(who) ~= "string" or not who:find("^Player%-") then return nil end

    local known = self.handed[buyer]
    if known and known.t < now - self.HANDED_LIFE then
        self.handed[buyer], known = nil, nil
    end

    -- Their own materials handed back with the goods are not sold to them.
    if known then
        for i = #trade.items, 1, -1 do
            local item = trade.items[i]
            local back = math.min(item.n, known.items[item.id] or 0)
            if back > 0 then
                known.items[item.id] = known.items[item.id] - back
                item.n = item.n - back
                if item.n <= 0 then table.remove(trade.items, i) end
            end
        end
        if #trade.items == 0 then return nil end
    end

    local why = self:Judge(trade.items, trade.gold, trade.got, known and known.items)
    local entry = { t = now, w = who, nm = trade.name, g = trade.gold, why = why, items = {} }
    for _, item in ipairs(trade.items) do
        entry.items[#entry.items + 1] = { id = item.id, nm = SuffixName(item), n = item.n,
            c = item.c, k = item.k, v = item.v }
    end
    if #trade.got > 0 then
        entry.got = {}
        for _, item in ipairs(trade.got) do entry.got[#entry.got + 1] = { id = item.id, nm = SuffixName(item), n = item.n } end
    end
    if not why and self:CountsFair() then entry.s = "counted" end

    if not Keep(entry) then return nil end
    self:Changed()
    return entry
end

--------------------------------------------------------------------------------
-- Asking
--------------------------------------------------------------------------------

--- Each item's part of the gold, by what each is worth: its auction price,
--- else what it cost. Items with neither share the gold evenly.
-- @return { copper, ... } in the order of entry.items, adding up to entry.g
function TradeSales:Shares(entry)
    local worth, total = {}, 0
    local items = entry.items or {}
    for i, item in ipairs(items) do
        worth[i] = tonumber(item.v) or tonumber(item.c) or 0
        total = total + worth[i]
    end
    local shares, left = {}, tonumber(entry.g) or 0
    for i = 1, #items do
        if i == #items then
            shares[i] = left
        else
            local part = total > 0 and worth[i] / total or 1 / #items
            shares[i] = math.min(left, math.floor((tonumber(entry.g) or 0) * part + 0.5))
            left = left - shares[i]
        end
    end
    return shares
end

--- What a trade's items cost in all, or nil when any has no cost known.
function TradeSales:CostOf(entry)
    local cost = 0
    for _, item in ipairs(entry.items or {}) do
        if type(item.c) ~= "number" then return nil end
        cost = cost + item.c
    end
    return cost
end

--- What they sell for in all at auction, or nil when any has no price known.
function TradeSales:ValueOf(entry)
    local value = 0
    for _, item in ipairs(entry.items or {}) do
        if type(item.v) ~= "number" then return nil end
        value = value + item.v
    end
    return value
end

--- Why a trade waits, for its row, or nil.
function TradeSales:ReasonText(entry)
    local text = entry.why and self.REASONS[entry.why]
    if not text then return nil end
    return text:find("%%s") and L.Format(text, entry.nm or "") or text
end

--- The trades between two times, newest first, in the page's three groups.
-- @return { waiting = {...}, counted = {...}, out = {...} }
function TradeSales:Groups(from, to)
    local groups = { waiting = {}, counted = {}, out = {} }
    local list = self:List()
    for i = #list, 1, -1 do
        local entry = list[i]
        local t = type(entry) == "table" and tonumber(entry.t)
        if t and type(entry.items) == "table" and t >= (from or 0) and (not to or t < to) then
            local group = groups[entry.s or "waiting"]
            if group then group[#group + 1] = entry end
        end
    end
    return groups
end

--- How many trades wait for a mark, whenever they were.
function TradeSales:Waiting()
    local count = 0
    for _, entry in ipairs(self:List()) do
        if type(entry) == "table" and entry.s == nil then count = count + 1 end
    end
    return count
end

--- Every item in the counted trades between two times, for Profit by Method:
--- fn(entry, itemID, units, income, cost or nil, "made" | "bought" | nil).
function TradeSales:EachSale(from, to, fn)
    for _, entry in ipairs(self:List()) do
        local t = type(entry) == "table" and tonumber(entry.t)
        if t and entry.s == "counted" and t >= from and t < to and type(entry.items) == "table" then
            local shares = self:Shares(entry)
            for i, item in ipairs(entry.items) do
                fn(entry, item.id, tonumber(item.n) or 1, shares[i], tonumber(item.c), item.k)
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Reading a trade
--------------------------------------------------------------------------------

--- What a client call answers, or nil. A secret value counts as no answer:
--- comparing one raises an error.
local function Ask(name, ...)
    local fn = rawget(_G, name)
    if type(fn) ~= "function" then return nil end
    local result = { pcall(fn, ...) }
    if not result[1] then return nil end
    local isSecret = rawget(_G, "issecretvalue")
    if type(isSecret) == "function" then
        for i = 2, 5 do
            local ok, secret = pcall(isSecret, result[i])
            if not ok or secret then return nil end
        end
    end
    return result[2], result[3], result[4], result[5]
end

--- One side's items, the same item once; copies with other random suffixes
--- ("of the Monkey") each on their own. nil when any can't be read.
local function ReadSide(infoName, linkName)
    local items, known = {}, {}
    for slot = 1, TradeSales.SLOTS do
        local name, _, count = Ask(infoName, slot)
        local link = Ask(linkName, slot)
        local id = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
        if id then
            count = tonumber(count)
            if not count or count < 1 then return nil end
            if type(name) ~= "string" then name = nil end
            local key = id .. ":" .. (name or "")
            if known[key] then
                known[key].n = known[key].n + count
            else
                known[key] = { id = id, n = count, link = link, name = name }
                items[#items + 1] = known[key]
            end
        elseif type(name) == "string" and name ~= "" then
            return nil
        end
    end
    return items
end

--- Both sides of the window as they stand. nil when any of it can't be read.
function TradeSales:Read()
    local gold, paid = tonumber((Ask("GetTargetTradeMoney"))), tonumber((Ask("GetPlayerTradeMoney")))
    local money = tonumber((Ask("GetMoney")))
    if not gold or not paid or not money then return nil end
    local items = ReadSide("GetTradePlayerItemInfo", "GetTradePlayerItemLink")
    local got = ReadSide("GetTradeTargetItemInfo", "GetTradeTargetItemLink")
    if not items or not got then return nil end
    return { gold = gold, paid = paid, money = money, items = items, got = got }
end

--- The other player's first and last name, or whatever the game gives.
local function BuyerName()
    local first
    for _, ask in ipairs({ { "UnitName", "NPC" }, { "GetUnitName", "NPC", true } }) do
        local name = Ask(ask[1], ask[2], ask[3])
        if type(name) == "string" and name ~= "" then
            if name:find("%S %S") then return name end
            first = first or name
        end
    end
    return first
end

function TradeSales:OnShow()
    local guid = Ask("UnitGUID", "NPC")
    self.open = {
        name = BuyerName(),
        guid = type(guid) == "string" and guid:find("^Player%-") and guid or nil,
    }
end

--- Either side pressed Trade, or took it back because something changed.
--- What the window held at the last press is what changed hands.
function TradeSales:OnAccept(mine, theirs)
    local open = self.open
    if not open or open.closed then return end
    local ok, accepted = pcall(function() return mine == 1 or theirs == 1 or mine == true or theirs == true end)
    -- A press taken back leaves what was held: no trade goes through without
    -- another press, and that reads the window again.
    if ok and not accepted then return end
    local held, now = open.held, self:Read()
    if held and now then
        -- Read again as the trade goes through, the window may be empty and
        -- the gold already in the purse. What it held before stands.
        if #now.items == 0 and #now.got == 0 and now.gold == 0 and now.paid == 0 then return end
        if held.gold > 0 and now.money - held.money == held.gold then now.money = held.money end
    end
    open.held = now
end

--- The game's own message that a trade went through. A cancelled trade never
--- has it.
function TradeSales:OnMessage(_, text)
    if not self.open then return end
    local done = rawget(_G, "ERR_TRADE_COMPLETE")
    local ok, same = pcall(function() return type(done) == "string" and text == done end)
    if ok and same then
        self.open.done = true
        self:Settle()
    end
end

function TradeSales:OnClosed()
    local open = self.open
    if not open or open.closed then return end
    open.closed = true
    if not open.held then
        self.open = nil
        return
    end
    self:Settle()
    if self.open == open and C_Timer and C_Timer.After then
        C_Timer.After(self.SETTLE, function()
            if TradeSales.open == open then TradeSales.open = nil end
        end)
    end
end

--- Write the trade down once the game has said it went through and the gold
--- is in the purse.
function TradeSales:Settle()
    local open = self.open
    local held = open and open.held
    if not (held and open.done) then return end
    if held.gold > 0 and held.paid == 0 then
        local money = tonumber((Ask("GetMoney")))
        if not money or money - held.money < held.gold then return end
    end
    self.open = nil
    held.name, held.guid = open.name, open.guid
    if ns.MethodProfit and ns.MethodProfit.LeaveOutTrade then
        pcall(ns.MethodProfit.LeaveOutTrade, ns.MethodProfit, held)
    end
    self:Record(held)
end

function TradeSales:OnEnable()
    pcall(self.Prune, self)
    ns.RegisterEvent(self, "TRADE_SHOW", function() TradeSales:OnShow() end)
    ns.RegisterEvent(self, "TRADE_ACCEPT_UPDATE", function(_, _, mine, theirs) TradeSales:OnAccept(mine, theirs) end)
    ns.RegisterEvent(self, "UI_INFO_MESSAGE", function(_, _, id, text) TradeSales:OnMessage(id, text) end)
    ns.RegisterEvent(self, "TRADE_CLOSED", function() TradeSales:OnClosed() end)
    ns.RegisterEvent(self, "PLAYER_MONEY", function() if TradeSales.open then TradeSales:Settle() end end)
end
