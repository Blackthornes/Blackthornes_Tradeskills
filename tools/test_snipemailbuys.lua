-- Bought but still in the mail counts as had, at once.
--
-- A player's report (1.56.3): needing 30 Heavy Leather with 20 in the
-- bags, Snipe bought the last 10 and then offered 10 more; a list of 200
-- Silk Cloth ended with 319 bought. A buy goes to the mailbox, and
-- AHBuys writes it down as soon as the game says it went through, but
-- Snipe and the shopping lists counted only bags, bank and the last
-- reading of the mailbox. Until the player opened a mailbox, every
-- bought unit still read as needed.
--
-- What must hold:
--   1. A Snipe buy for a list lowers what is still needed right away,
--      before the mail is opened, and Snipe lets the find go.
--   2. A buy short of the list leaves only the rest to buy.
--   3. Opening the mailbox, which now shows the bought units, does not
--      count them twice; taking them into the bags does not either.
--   4. The shopping list's own line counts the same as Snipe.

local GLOBALS = { "time", "GetMoney", "C_AuctionHouse", "hooksecurefunc" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local clock = 300000
time = function() return clock end
local money = 1000000
GetMoney = function() return money end

hooksecurefunc = function(owner, name, fn)
    local was = owner[name]
    owner[name] = function(...)
        local a, b, c = was(...)
        fn(...)
        return a, b, c
    end
end

C_AuctionHouse = {
    GetItemCommodityStatus = function() return 2 end,
    MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function() return true end,
    StartCommoditiesPurchase = function() end,
    CancelCommoditiesPurchase = function() end,
    ConfirmCommoditiesPurchase = function() end,
    PlaceBid = function() end,
}

local ns = {}
ns.NewModule = function(name) local m = { moduleName = name }; ns[name] = m; return m end
ns.Util = { HasFunction = function() return true end, FormatMoney = tostring }
ns.Print, ns.Debug, ns.RegisterCommand = function() end, function() end, function() end
ns.Notice = { Show = function() end }
local settings = { snipeCap = 1000000, snipeWatch = "lists" }
ns.Config = { Get = function(_, k) return settings[k] end }
local record = {}
ns.Recipes = { GetCharacterRecord = function() return record end }

-- Bags and the last reading of the mailbox, as the game would show them.
local bags, mail = {}, {}
ns.Inventory = {
    GetMailCount = function(_, id) return mail[id] or 0 end,
    GetOwnedCount = function(_, id) return (bags[id] or 0) + (mail[id] or 0) end,
}
ns.Vendor = { GetUnitPrice = function() return nil end, KeepsInStock = function() return false end,
    IsLimited = function() return false end }
ns.Prices = { GetValue = function() return 100 end }

local handlers = {}
ns.RegisterEvent = function(owner, event, fn)
    handlers[event] = handlers[event] or {}
    table.insert(handlers[event], { owner = owner, fn = fn })
    return true
end
local function Fire(event, ...)
    for _, entry in ipairs(handlers[event] or {}) do entry.fn(entry.owner, event, ...) end
end

assert(loadfile(lfs_cwd .. "/Logic/AHBuys.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Snipe.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/ShoppingLists.lua"))("Blackthornes_TS", ns)
local AHBuys, Snipe, Lists = ns.AHBuys, ns.Snipe, ns.ShoppingLists
AHBuys:OnEnable()
Snipe:OnEnable()

local LEATHER, SILK = 4234, 4306

-- Snipe buys `count` of a list find, through the game's own calls.
local function Buy(find, count, each)
    Snipe.pending = { itemID = find.itemID, count = count, phase = "quoted",
        total = count * each, expected = count * each, find = find, stack = true }
    assert(Snipe:Pay() == true, "the click pays the quote")
    money = money - count * each
    Fire("PLAYER_MONEY")
    Fire("COMMODITY_PURCHASE_SUCCEEDED")
    assert(Snipe.pending == nil, "the buy went through")
end

-- 1. 30 wanted, 20 in the bags, the last 10 bought: nothing more needed.
record.mailAt = clock - 600
bags[LEATHER] = 20
local leather = { itemID = LEATHER, kind = "lists", want = 30, price = 50, worth = 100, qty = 40 }
Snipe.running, Snipe.spent, Snipe.finds = false, 0, { leather }
assert(Snipe.Need(30, LEATHER) == 10, "10 still needed before the buy")
clock = clock + 5
Buy(leather, 10, 50)
assert(Snipe.Need(30, LEATHER) == 0,
    "10 bought and in the mail, but Snipe still needs " .. Snipe.Need(30, LEATHER))
assert(Snipe:MostFor(leather) == 0 and Snipe:UnitsFor(leather) == 0, "Snipe offers none more")
assert(#Snipe.finds == 0, "the find is let go once the list is met")
print("ok 1 a Snipe buy counts as had before the mail is opened")

-- 2. 200 Silk wanted, 190 bought (over many clicks): only 10 more.
local silk = { itemID = SILK, kind = "lists", want = 200, price = 20, worth = 100, qty = 400 }
Snipe.finds = { silk }
clock = clock + 5
Buy(silk, 190, 20)
assert(Snipe.Need(200, SILK) == 10, "10 left to buy, but Snipe says " .. Snipe.Need(200, SILK))
assert(Snipe:MostFor(silk) == 10, "one click buys at most the 10 left")
print("ok 2 a short buy leaves only the rest")

-- 3. The mailbox is opened and shows them, then they are taken.
clock = clock + 30
mail[LEATHER], mail[SILK] = 10, 190
record.mailAt = clock
assert(Snipe.Need(30, LEATHER) == 0 and Snipe.Need(200, SILK) == 10,
    "the mailbox reading does not count them twice")
AHBuys:Remove(LEATHER, 10); AHBuys:Remove(SILK, 190)
mail[LEATHER], mail[SILK] = 0, 0
bags[LEATHER], bags[SILK] = 30, 190
assert(Snipe.Need(30, LEATHER) == 0 and Snipe.Need(200, SILK) == 10,
    "taken into the bags, they are still counted once")
print("ok 3 no double count once the mail is read or taken")

-- 4. The list line agrees with Snipe while the buy is in the mail.
bags[SILK], record.mailAt = 0, clock
clock = clock + 5
silk.want = 200
Snipe.finds = { silk }
Buy(silk, 40, 20)
local line = Lists:Line(SILK, 200)
assert(line.have == 40 and line.need == 160,
    "the list should show 40 had and 160 needed, not " .. tostring(line.have) .. " and " .. tostring(line.need))
print("ok 4 the shopping list counts bought-in-the-mail like Snipe")

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
