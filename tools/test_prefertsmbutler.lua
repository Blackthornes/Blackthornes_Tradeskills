-- "Prefer TSM Prices:" and what Butler is told (a player's report,
-- 2026-12-04: with it on, Butler still priced items from an old scan).
--
-- Butler takes the higher of `auction` and `auctionNow`, and says Wait when
-- `auctionNow` is well under `auction`. `auctionNow` came from your own
-- scan until it was stale (two days), so a scan TSM had already taken over
-- from still set the price. What must hold, with the real Prices,
-- TSMPrices and Butler modules:
--   1. Ticked, a scan gives no price for today: the answer is TSM's price
--      alone.
--   2. That holds for a scan of any age (the owner, 2026-12-04).
--   3. Off, an old scan that isn't stale gives today's price as before.
--   4. Ticked with no TSM price, the scan stands and so does today's price.
--   5. Flipping the switch counts as a price change, so Butler asks again.
--   6. A random green ("of the Monkey") gives way to TSM too: ticked, its
--      own suffix's scan sets neither price (a player's report, 2026-12-05).
--      Off, its suffix's own price stands as before.

local GLOBALS = { "TSM_API", "GetTime" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local SELF = "Player-1"
local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.Util = {
    Clamp = function(v, l, h) return math.max(l, math.min(h, v)) end,
    Count = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end,
    FormatMoney = function(c) return tostring(c) end,
    FormatAge = function() return "" end,
    HasFunction = function() return false end,
    GetItemLabel = function(i) return "item" .. tostring(i) end,
    IsBoundOnPickup = function() return false end,
    -- Forever's link shape (the suffix is a bonus ID). Telling which suffix
    -- a bonus is gets its own tests (test_suffixownprice.lua); here bonus
    -- 12731 is "of the Monkey", suffix key 77.
    LinkSuffix = function(link)
        local bonus = type(link) == "string" and link:match("item:%d+::::::::%d*:%d*:::1:(%d+)")
        return bonus == "12731" and 77 or nil
    end,
    LinkBonuses = function() return {} end,
}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
local priceTable = {}
local settings = { staleAfterSeconds = 48 * 3600, auctionCut = 0 }
ns.Config = {
    Get = function(_, key) return settings[key] end,
    Set = function(_, key, value) settings[key] = value end,
    GetPriceTable = function() return priceTable end,
    GetCharacterKey = function() return SELF end,
}
ns.db = { characters = { [SELF] = { name = "Mia", realm = "R", faction = "Alliance", professions = {} } } }
time = time or os.time

local clock = 100
GetTime = function() return clock end
local tsm = 900
TSM_API = { GetCustomPriceValue = function() return tsm end }

assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/TSMPrices.lua"))("Blackthornes_TS", ns)
local Prices, TSM = ns.Prices, ns.TSMPrices
function Prices:GetMine() return nil end

-- The cut and deposit left out, so the numbers below are the prices.
ns.Profit = { NetFromListing = function(_, _, unit) return unit end }
ns.Disenchant = {
    GetItemFacts = function() return { quality = 2 } end,
    IsDisenchantable = function() return false end,
}
ns.Queue = { version = 0, GetAll = function() return {} end, CanMail = function() return true end }
ns.Inventory = { changes = 0, GetBankCount = function() return 0 end }
ns.QueueMail = {
    GetPlan = function() return {}, {} end,
    GetDeliveries = function() return {} end,
    GetDisenchanter = function() return nil end,
    GetDisenchantQuality = function() return 2 end,
    FindCharacter = function() return nil end,
}
ns.Recipes = { GetShortCharacterName = function(_, key) return ns.db.characters[key].name end }
assert(loadfile(lfs_cwd .. "/Core/Characters.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Butler.lua"))("Blackthornes_TS", ns)
local Butler = ns.Butler

local checks = 0
local function check(label, got, want)
    checks = checks + 1
    if got ~= want then
        error(("FAILED: %s (got %s, wanted %s)"):format(label, tostring(got), tostring(want)), 2)
    end
    print(("  ok  %s"):format(label))
end

local function Scan(itemID, market, rival, hoursOld)
    priceTable[itemID] = { market = market, min = rival, rivalMin = rival,
        scans = 1, history = {}, seen = time() - hoursOld * 3600 }
end

--- The price Butler works from, as its Verdicts.AuctionPrice has it.
local function ButlerPrice(answer)
    local usual, now = answer.auction, answer.auctionNow
    if usual and now and now > usual then return now end
    return usual
end

print("\nPrefer TSM Prices, as Butler hears it")

-- A scan from five hours ago: the item sold for more then than TSM says now.
Scan(1, 2000, 2400, 5)
-- And one that sold for much less then.
Scan(2, 300, 250, 5)

local a = Butler:Advise(1)
check("off, the old scan is the usual price", a.auction, 2000)
check("off, the old scan still gives today's price", a.auctionNow, 2400)

settings.preferTsmPrices = true
a = Butler:Advise(1)
check("ticked, TSM's price is the usual price", a.auction, 900)
check("ticked, the old scan gives no price for today", a.auctionNow, nil)
check("ticked, Butler works from TSM's price", ButlerPrice(a), 900)

a = Butler:Advise(2)
check("ticked, a cheaper old scan gives no price for today either", a.auctionNow, nil)
check("so Butler has no old price to wait on", ButlerPrice(a), 900)

Scan(3, 2000, 2400, 0.5)
a = Butler:Advise(3)
check("ticked, a scan under an hour old is the usual price", a.auction, 2000)
check("and gives today's price", a.auctionNow, 2400)

tsm = nil
TSM:Forget()
a = Butler:Advise(1)
check("ticked, no TSM price: the scan stands", a.auction, 2000)
check("and so does today's price", a.auctionNow, 2400)
tsm = 900
TSM:Forget()

print("\nFlipping the switch")
local before = Prices.changes or 0
check("there is a call for the switch", type(Prices.SetPrefersTSM), "function")
Prices:SetPrefersTSM(false)
check("off is saved", settings.preferTsmPrices, false)
check("and counts as a price change, so Butler asks again", (Prices.changes or 0) > before, true)
check("off, the old scan is back", Butler:Advise(1).auction, 2000)
before = Prices.changes or 0
Prices:SetPrefersTSM(true)
check("on is saved", settings.preferTsmPrices, true)
check("and counts as a price change too", (Prices.changes or 0) > before, true)
check("on, TSM's price is back", Butler:Advise(1).auction, 900)


print("\nA random green")
local MONKEY = 77
-- Its own suffix sold for much more in a scan five hours ago.
Scan(10, 1500, 1500, 5)
priceTable[10].suffixes = { [MONKEY] = { market = 3000, min = 3200, rival = 3200,
    quantity = 1, seen = time() - 5 * 3600 } }
local link = "|cff1eff00|Hitem:10::::::::40:1490:::1:12731::::::|h[Wild Leather Vest of the Monkey]|h|r"

Prices:SetPrefersTSM(false)
a = Butler:Advise(link)
check("off, the suffix's own scan is the usual price", a.auction, 3000)
check("off, the suffix's listing gives today's price", a.auctionNow, 3200)
check("off, the tooltip price is the suffix's own", (Prices:GetLinkValue(link, "market")), 3000)
check("off, the Sell list price is the suffix's own", Prices:GetSuffixOwnValue(link, "market"), 3000)

Prices:SetPrefersTSM(true)
a = Butler:Advise(link)
check("ticked, TSM's price is the usual price", a.auction, 900)
check("ticked, the suffix's old listing gives no price for today", a.auctionNow, nil)
check("ticked, Butler works from TSM's price", ButlerPrice(a), 900)
check("ticked, the tooltip price is TSM's", (Prices:GetLinkValue(link, "market")), 900)
check("ticked, the Sell list price is TSM's", Prices:GetSuffixOwnValue(link, "market"), 900)
check("ticked, posting still undercuts the suffix's own listing", (Prices:GetLinkValue(link, "rival")), 3200)

-- Its own suffix scanned minutes ago stands; another suffix's scan doesn't.
priceTable[10].seen = time() - 60
check("ticked, the item scanned now but not this suffix: TSM's", Prices:GetSuffixOwnValue(link, "market"), 900)
check("and no price for today from the old listing", Butler:Advise(link).auctionNow, nil)
priceTable[10].suffixes[MONKEY].seen = time() - 60
check("ticked, this suffix scanned now: its own price", Prices:GetSuffixOwnValue(link, "market"), 3000)
check("the tooltip price too", (Prices:GetLinkValue(link, "market")), 3000)
check("and today's price", Butler:Advise(link).auctionNow, 3200)
priceTable[10].seen, priceTable[10].suffixes[MONKEY].seen = time() - 5 * 3600, time() - 5 * 3600

tsm = nil
TSM:Forget()
a = Butler:Advise(link)
check("ticked, no TSM price: the suffix's scan stands", a.auction, 3000)
check("and so does today's price", a.auctionNow, 3200)
tsm = 900
TSM:Forget()

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print(("\n%d check(s) passed\n"):format(checks))
