-- Less work at login and on the main window's tabs (2026-12-25). Each
-- check holds two things: the answer is the one the longer way gives, and
-- the work is not done again. Walked in the whole addon (tools/fullgame.lua)
-- with a made-up save.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %-8s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end
local function atMost(label, got, limit)
    local ok = type(got) == "number" and got <= limit
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %-8s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(limit) .. " or less")))
end

--- KB of tables and strings a call makes.
local function Made(fn, ...)
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    fn(...)
    local made = collectgarbage("count") - before
    collectgarbage("restart")
    return math.floor(made)
end

local RECIPES, ITEMS = 120, 600
local db, items, slots = Full.Save({ recipes = RECIPES, items = ITEMS })
-- Weapons and armor of every rarity and many levels among the goods.
for index = 1, 400 do
    local item = items[1000 + index]
    item.class, item.equip = index % 3 == 0 and 2 or 4, index % 3 == 0 and "INVTYPE_WEAPON" or "INVTYPE_HEAD"
    item.quality, item.level = 1 + index % 4, 5 + index % 60
end
local game = Full.New({ db = db, items = items, slots = slots })
local ns = game.ns
check("every file loads", #game.loadFailed, 0)

-- Counted from the start: the views a tab fills when they first show.
local ledgersBuilt = 0
do
    local Build = ns.DisenchantLedgerView.Build
    ns.DisenchantLedgerView.Build = function(...)
        ledgersBuilt = ledgersBuilt + 1
        return Build(...)
    end
end
game:Login()
local UI, Prices, D = ns.UI, ns.Prices, ns.Disenchant

print("0. made ready in a quiet moment after login")
do
    check("who makes what is laid out", ns.Cost.recipeByOutput ~= nil and ns.Cost.recipeIndexStale, false)
    local folds, Fold = 0, ns.Mail.SoldAndExpired
    ns.Mail.SoldAndExpired = function(...) folds = folds + 1 return Fold(...) end
    ns.Demand:Get(1001)
    check("your own sales are added up", folds, 0)
    ns.Demand:Forget()
    ns.Demand:Get(1001)
    check("which the first question did before", folds, 1)
    ns.Mail.SoldAndExpired = Fold
end

print("1. saved prices looked over at login")
do
    local prices = Prices:GetTable()
    atMost("KB made looking over good prices", Made(Prices.Scrub, Prices), 10)
    local huge = Prices.MAX_CREDIBLE_COPPER + 1
    prices[9001] = { market = huge }
    prices[9002] = { market = 5, min = -1, rivalMin = 0 / 0, ownMin = "x" }
    prices[9003] = { market = 5, min = 4, suffixes = {
        [1] = { market = 7 }, [2] = { market = huge }, [3] = "x", [4] = {}, [5] = { market = 0 / 0 }, [6] = { market = "7" } } }
    prices[9004] = { min = 3 }
    local dropped, cleared = Prices:Scrub()
    check("a market nobody could pay drops the item", dropped, 1)
    check("and it is gone", prices[9001], nil)
    check("other such figures go one at a time", cleared, 7)
    check("the good ones stay", prices[9002].market == 5 and prices[9003].min == 4 and prices[9004].min == 3, true)
    local left = {}
    for suffix in pairs(prices[9003].suffixes) do left[#left + 1] = suffix end
    table.sort(left)
    check("and so do good suffixes, priced or not", table.concat(left, ","), "1,4")
    for id = 9002, 9004 do prices[id] = nil end
end

print("1b. the one walk at login does what the three did")
do
    local huge = Prices.MAX_CREDIBLE_COPPER + 1
    local now = getfenv(Prices.LoginLook).time()
    local old = now - 400 * 86400
    -- Every odd shape a save could hold, among good ones.
    local function Fill(t)
        for id = 1, 60 do
            t[id] = { market = id, min = id, seen = now - id, suffixes = { [5] = { market = 9 } } }
        end
        t[101] = { market = huge, seen = now }
        t[102] = { market = 5, min = -1, rivalMin = 0 / 0, ownMin = "x", seen = now }
        t[103] = { market = 5, seen = now, suffixes = { [1] = { market = 7 }, [2] = { market = huge },
            [3] = "x", [4] = {}, [6] = { market = "7" } } }
        t[104] = { min = 3, seen = now }
        t[105] = { market = 5, seen = old }
        t[106] = { market = 5 }
        t[107] = { market = 5, seen = tostring(now) }
        t[108] = { market = "5", seen = now }
        t[109] = "junk"
        t[110] = { market = 5, min = huge, seen = old }
        t[111] = { market = 5, seen = now, history = { { t = now, m = 5, q = 1 } } }
        t[112] = { market = 5, min = -1, seen = now, history = { { t = now, m = 5, q = 1 } } }
        t[113] = { market = 5, seen = now, history = { now, 5, 1 } }
        t[114] = { market = 5, seen = now, history = "1,2,3" }
        t[115] = 7
        t[116] = { market = false, seen = now }
        t[117] = { market = 5, seen = now, suffixes = 7 }
        return t
    end
    local function Text(v)
        if type(v) ~= "table" then return type(v) .. ":" .. tostring(v) end
        local parts = {}
        for key, value in pairs(v) do parts[#parts + 1] = tostring(key) .. "=" .. Text(value) end
        table.sort(parts)
        return "{" .. table.concat(parts, ",") .. "}"
    end
    local was, wasNeutral = ns.db.prices, ns.db.neutralPrices
    local GetTable, GetHome, Flatten = Prices.GetTable, Prices.GetHomeTable, Prices.FlattenSoon
    local own
    Prices.GetTable = function() return own end
    Prices.GetHomeTable = Prices.GetTable
    local ids
    local function Run(look)
        own = Fill({})
        ns.db.prices = { ["Here"] = own, ["There"] = Fill({}), ["UnknownRealm-Horde"] = Fill({}) }
        ns.db.neutralPrices = {}
        local dropped, cleared, removed = look()
        local flat = {}
        for _, id in ipairs(ids or {}) do flat[#flat + 1] = id end
        table.sort(flat)
        return table.concat({ dropped, cleared, removed, table.concat(flat, " "), Text(ns.db.prices) }, "|")
    end
    local three = Run(function()
        local dropped, cleared = Prices:Scrub()
        local removed = Prices:Prune()
        ids = {}
        for id, record in pairs(own) do
            if type(record) == "table" and type(record.history) == "table"
                and type(record.history[1]) == "table" then ids[#ids + 1] = id end
        end
        return dropped, cleared, removed
    end)
    Prices.FlattenSoon = function(_, found) ids = found return #found end
    local looked, ScrubRecord = 0, Prices.ScrubRecord
    Prices.ScrubRecord = function(...) looked = looked + 1 return ScrubRecord(...) end
    local one = Run(function() return Prices:LoginLook() end)
    check("the same prices, counts and old histories", one, three)
    check("something was dropped, cleared and aged out", one:find("^9|24|[1-9]") ~= nil, true)
    check("the good ones are not looked at twice", looked <= 3 * 17, true)
    Prices.ScrubRecord, Prices.FlattenSoon = ScrubRecord, Flatten
    Prices.GetTable, Prices.GetHomeTable = GetTable, GetHome
    ns.db.prices, ns.db.neutralPrices = was, wasNeutral
end

print("2. shared prices looked over at login")
for _, name in ipairs({ "GuildPrices", "RealmPrices" }) do
    local module = ns[name]
    local key = name:sub(1, 1):lower() .. name:sub(2)
    local now, was = 2000000000, ns.db[key]
    local realm = {}
    for id = 1, 200 do realm[id] = { 10, now - 5, "a", 1, 11, now - 9, "b", 2 } end
    local first, mixed = realm[1], { 10, now - module.KEEP - 1, "a", 1, 11, now - module.KEEP, "b", 2 }
    realm[201], realm[202], realm[203] = mixed, { 10, now - module.KEEP - 1, "a", 1 }, {}
    realm[204] = "junk"
    ns.db[key] = { ["Test Realm"] = realm }
    check(name .. ": items left with none are dropped", module:Prune(now), 3)
    check("a list with nothing old is left alone", realm[1] == first and #first, 8)
    check("an old price goes, one just in time stays", table.concat(realm[201], ","), ("11,%d,b,2"):format(now - module.KEEP))
    atMost("KB made when nothing is old", Made(module.Prune, module, now), 5)
    ns.db[key] = was
end

print("3. a tab's other views are made when first shown")
do
    UI:Show()
    UI:SelectTab("prices")
    game:Frames(240)
    local widgets = UI._PricesWidgets()
    check("Prices leaves Stats unmade", widgets.statsFilled, nil)
    ns.PricesUI:ShowView("stats")
    check("until it is picked", widgets.statsFilled, true)
    ns.PricesUI:ShowView("details")
    UI:SelectTab("disenchanting")
    game:Frames(240)
    check("Disenchanting leaves its other page unmade", ledgersBuilt, 0)

    -- A page of its own frames is made by the first look at it, once.
    local function CountBuilds(owner, name)
        local count, real = { n = 0 }, owner[name]
        owner[name] = function(...) count.n = count.n + 1 return real(...) end
        return count
    end
    local bank, bought = CountBuilds(ns.BankView, "Build"), CountBuilds(ns.SalesBought, "Build")
    local chart = CountBuilds(ns.GoldChart, "CreateChart")
    UI:SelectTab("characters")
    check("Characters leaves the bank unmade", bank.n, 0)
    ns.CharactersTab.ShowView("bank")
    ns.CharactersTab.ShowView("characters")
    ns.CharactersTab.ShowView("bank")
    check("made once when shown", bank.n, 1)
    ns.CharactersTab.ShowView("characters")

    -- The strip of pages along the top of the Sales tab.
    local strip
    local CreateTabStrip = ns.Widgets.CreateTabStrip
    ns.Widgets.CreateTabStrip = function(...)
        local made = CreateTabStrip(...)
        strip = strip or { pick = select(3, ...), frame = made }
        return made
    end
    UI:SelectTab("sales")
    ns.Widgets.CreateTabStrip = CreateTabStrip
    check("Sales leaves its Bought and Gold pages unmade", bought.n + chart.n, 0)
    for _ = 1, 2 do
        strip.pick("bought")
        strip.pick("gold")
        strip.pick("sales")
    end
    check("Bought made once when shown", bought.n, 1)
    check("and Gold", chart.n, 1)
    check("with nothing failing along the way", #game.errors, 0)

    local snipe = CountBuilds(ns.SnipeView, "Build")
    local panel = ns.PostPanel
    panel:Build()
    panel.frame:Show()
    panel:SetView("sell")
    check("the auction house drawer leaves Snipe unmade", snipe.n, 0)
    panel:SetView("snipe")
    check("nor made while its switch is off", panel.view .. snipe.n, "sell0")
    ns.Config:Set("snipeTab", true)
    panel:SetView("snipe")
    check("made when picked", panel.view .. snipe.n, "snipe1")
    check("and showing", ns.SnipeView.shown and ns.SnipeView.list:IsShown(), true)
    panel:SetView("sell")
    check("put away with the tab", ns.SnipeView.shown or ns.SnipeView.list:IsShown(), false)
    panel:SetView("snipe")
    check("made once", snipe.n, 1)
    panel:SetView("sell")
    ns.Config:Set("snipeTab", false)
    panel.frame:Hide()
    game:Frames(20)
end

print("4. a scan looked through for things to disenchant")
do
    for id = 1001, 1400 do D:GetItemFacts(id); game:Frame(0.06) end
    -- One item with results of its own, and one the game refused.
    local dust = D.MATERIALS[1].itemID
    for index, material in ipairs(D.MATERIALS) do
        Prices:GetTable()[material.itemID] = { market = 900 + index * 300, min = 900 + index * 300,
            quantity = 50, seen = Prices:GetTable()[1001].seen, scans = 20 }
    end
    local own
    for id = 1001, 1400 do if D:IsDisenchantable(id) and D:GetValue(id) then own = id break end end
    for _ = 1, 30 do ns.DisenchantLog.Add(ns.DisenchantLog:GetTable().items, own, { [dust] = 9 }) end
    D:NoteRefused(own + 4)

    local function Words(value, depth)
        if type(value) ~= "table" then return tostring(value) end
        if depth > 6 then return "..." end
        local keys, out = {}, {}
        for key in pairs(value) do keys[#keys + 1] = key end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for _, key in ipairs(keys) do out[#out + 1] = tostring(key) .. "=" .. Words(value[key], depth + 1) end
        return "{" .. table.concat(out, ",") .. "}"
    end
    local asked = 0
    local ValueOf = D.ValueOf
    D.ValueOf = function(...) asked = asked + 1 return ValueOf(...) end
    local function Look(opts, longWay)
        asked = 0
        local steps = D:BeginAuctionRows(opts)
        if longWay then steps.bandValues = nil end
        for _, id in ipairs(steps.items) do D:AuctionRowStep(steps, id) end
        local rows, hidden, pending, places = D:FinishAuctionRows(steps)
        return Words({ rows, hidden, pending, places }, 0), asked, #rows, hidden
    end
    for index, opts in ipairs({
        { profitableOnly = true },
        { profitableOnly = true, minProfit = 1, minMargin = 0 },
        { profitableOnly = true, minProfit = 8000, minMargin = 60 },
        { profitableOnly = false },
    }) do
        local short, few, rows, hidden = Look(opts)
        local long, many = Look(opts, true)
        check("look " .. index .. ": the same rows, " .. rows .. " and " .. hidden .. " held back", short == long, true)
        if index == 3 then
            check("some rows, and some held back", rows > 0 and hidden > 0, true)
            check("with far fewer items worked out in full", few < many / 2, true)
        end
    end
    check("nothing is kept once the look is over", D.bandValues, nil)
    D.ValueOf = ValueOf
end

print("5. sales in order")
do
    local function Sorted(data)
        local place, out = {}, {}
        for index, entry in ipairs(data) do place[entry], out[index] = index, entry end
        table.sort(out, function(a, b)
            if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) > (b.t or 0) end
            return place[a] < place[b]
        end)
        return out
    end
    local seed = 7
    local function Next(most) seed = (seed * 16807) % 2147483647 return seed % most end
    local same = true
    for size = 0, 60 do
        for _, spread in ipairs({ 1, 5, 1000 }) do
            local data = {}
            for index = 1, size do
                -- Mostly newest first, some out of place, some with no time.
                data[index] = { t = Next(9) > 0 and (Next(4) > 0 and 5000 - index or Next(spread)) or nil }
            end
            local want, got = Sorted(data), UI._SalesNewestFirst(data)
            if #want ~= #got then same = false end
            for index = 1, size do if want[index] ~= got[index] then same = false end end
        end
    end
    check("merged, the order a full sort gives, ties and all", same, true)
end

print("6. Prices picked again")
do
    local prices = Prices:GetTable()
    local seen = prices[1001].seen
    prices[1005].suffixes = { [590] = { market = 50, min = 40, quantity = 1, seen = seen },
        [591] = { market = 60, min = 45, quantity = 2, seen = seen } }
    Prices.changes = (Prices.changes or 0) + 1
    UI._PricesForget()
    local _, state = UI._PricesWidgets()
    local function Count(list)
        local kids, open = 0, 0
        for _, row in ipairs(list) do
            if row.kid then kids = kids + 1 end
            if row.open then open = open + 1 end
        end
        return ("%d %d %d"):format(#list - kids, kids, open)
    end
    local closed = Count(UI._PricesList(""))
    check("nothing open at first", closed:match(" 0 0$") ~= nil, true)
    local itemCount = closed:match("^%d+")
    state.open[1005] = true
    check("opened, the kept rows hold its suffixes", Count(UI._PricesList("")), itemCount .. " 2 1")
    local label = UI._PricesWidgets().countLabel
    UI:SelectTab("prices")
    game:Frames(240)
    check("which are not counted as items", (label:GetText() or ""):match("^%d+"), itemCount)
    state.open[1005] = nil
    check("closed, they are gone", Count(UI._PricesList("")), closed)
end

print("7. an item's name comes while Profit is up")
do
    game:Cost(ns.Profit, "RankOne", 1)
    -- A craft whose item the client has not loaded.
    UI:SelectTab("profit")
    game:Frames(240)
    items[1000 + ITEMS - 1] = nil
    UI:SelectTab("profit")
    game:Frames(240)

    local function Names(seconds, every)
        game:Mark()
        local since = 0
        for _ = 1, seconds * 60 do
            since = since + 1
            if since >= every then
                since = 0
                game:Do(game.Fire, game, "GET_ITEM_INFO_RECEIVED", 1000 + ITEMS - 1, true)
            end
            game:Frame()
        end
        return (game:Worst())
    end
    local finished = 0
    local Finish = ns.Profit.FinishRanked
    ns.Profit.FinishRanked = function(...) finished = finished + 1 return Finish(...) end
    local worst = Names(4, 3)
    atMost("the dearest frame, names pouring in (was 120)", worst, 5)
    atMost("each ranking runs to its end, not started over: short by", math.max(0, 3 - finished), 0)
end

for _, err in ipairs(game.errors) do print("  error: " .. err) end
check("no errors along the way", #game.errors, 0)

print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then error("login and tabs checks failed", 0) end
