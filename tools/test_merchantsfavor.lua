-- Merchant's Favor on the Deals tab: Waylaid Crates by what a point of
-- favor costs bought on the auction house (a player's idea, 2026-10-08).
--
-- What this pins down:
--   * crate names are read whole word by whole word, whatever the order;
--   * a favor costs the crate + its cheapest bundle - the silver back, over
--     the favor it pays, a bundle over one stack counting like any other;
--   * the rewards players report stand in until a turn-in is seen, and a
--     crate nobody knows the reward of has none and sorts last;
--   * filling a crate says which sealed crate it becomes, and a sealed crate
--     leaving the bags with favor and money coming in is what it paid; the
--     smallest favor seen is kept, as a perk doubles some turn-ins;
--   * a bundle is priced as the rest of the addon prices a material, except
--     that a shop with limited stock gives way to an auction listing, and a
--     vendor price is marked;
--   * the game's item ID for a crate beats the typed one;
--   * the Deals tab's Show menu swaps in the view, which lists, sorts and
--     explains the crates;
--   * the Buy tab's crate list asks each crate in the bags for its cheapest
--     bundle you can buy, adds crates needing the same, and takes off what
--     you have after the queue's share.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
local handlers = {}
ns.RegisterEvent = function(_, event, fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event], fn) end
local function Fire(event, ...)
    for _, fn in ipairs(handlers[event] or {}) do fn(nil, event, ...) end
end

local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end

-- Put back at the end: every suite shares one Lua runtime.
local saved = { C_Item = C_Item, GetTime = GetTime, CreateFrame = CreateFrame, GameTooltip = GameTooltip,
                C_Timer = C_Timer, C_CurrencyInfo = C_CurrencyInfo, GetMoney = GetMoney }

local clock = 100
GetTime = function() return clock end
time = time or os.time

local later = {}
C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
local function Flush()
    local run = later
    later = {}
    for _, fn in ipairs(run) do fn() end
end

local LINEN, LEATHER, PEACEBLOOM, SILVERLEAF = 2589, 2318, 2447, 765
local TEXTILES, HERBS, SEALED, SOMETHING = 248684, 248690, 249000, 248600

-- itemID -> name, max stack
local items = {
    [TEXTILES] = { "Waylaid Crate: Apprentice Textiles", 5 },
    [HERBS] = { "Waylaid Crate: Apprentice Herbs", 5 },
    [SOMETHING] = { "Some Other Forever Item", 1 },
    [SEALED] = { "Sealed Apprentice Crate", 5 },
    [LINEN] = { "Linen Cloth", 20 },
    [LEATHER] = { "Light Leather", 20 },
    [PEACEBLOOM] = { "Peacebloom", 20 },
    [SILVERLEAF] = { "Silverleaf", 20 },
}

local asked = {}
C_Item = {
    GetItemInfo = function(itemID)
        local item = items[itemID]
        if not item then return nil end
        return item[1], "link" .. itemID, 1, 10, 1, "Trade Goods", "Cloth", item[2]
    end,
    RequestLoadItemDataByID = function(itemID) asked[itemID] = true end,
}

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)

-- Copper for one, the cheapest listing.
local prices = {
    [TEXTILES] = 2000,
    [HERBS] = 1000,
    [LINEN] = 30,
    [LEATHER] = 80,
    [PEACEBLOOM] = 10,
    [SILVERLEAF] = 5,
}

local config = {}
ns.Config = {
    Get = function(_, key) return config[key] end,
    Set = function(_, key, value) config[key] = value end,
}
-- Items whose record says none are listed now.
local noneListed = {}
ns.Prices = {
    GetValue = function(_, itemID) return prices[itemID] end,
    ListedNow = function(_, itemID)
        if noneListed[itemID] then return nil, true end
        return prices[itemID], false
    end,
    ListedCounts = function(_, itemID)
        if noneListed[itemID] then return nil, nil end
        return 4, 9
    end,
    Count = function() return 6 end,
}
-- Shops, as Cost prices them: a vendor's price beats the auction house's.
-- itemID -> { price, limited }
local shops = {}
local makes = {}
ns.Cost = {
    GetReagentUnitCost = function(_, itemID)
        if shops[itemID] then return shops[itemID][1], "vendor" end
        return prices[itemID], "buy"
    end,
    -- Made from bought materials: itemID -> { recipeID, copper for one }.
    FindAnyRecipeForItem = function(_, itemID) return makes[itemID] and makes[itemID][1] end,
    GetMaterialValue = function(_, recipeID)
        for _, make in pairs(makes) do
            if make[1] == recipeID then return make[2] end
        end
    end,
}
ns.Vendor = { IsLimited = function(_, itemID) return shops[itemID] ~= nil and shops[itemID][2] == true end }

local bags = {}
ns.Inventory = {
    GetBagCounts = function() return bags end,
    GetBagCount = function(_, itemID) return bags[itemID] or 0 end,
}

ns.db = {}

assert(loadfile(lfs_cwd .. "/Data/WaylaidCrates.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/MerchantsFavor.lua"))("Blackthornes_TS", ns)

local MerchantsFavor = ns.MerchantsFavor

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local function Row(rows, key)
    for _, row in ipairs(rows) do
        if row.key == key then return row end
    end
end

local function Crate(key)
    for _, crate in ipairs(ns.WAYLAID_CRATES) do
        if crate.key == key then return crate end
    end
end

--------------------------------------------------------------------------------
print("\nthe typed rewards")

check("Journeyman Textiles pays 10 favor and 5s", Crate("journeyman-textiles").favor == 10
    and Crate("journeyman-textiles").silver == 500)
check("plain goods pay 5, 10 or 15 by tier, crafted goods 10, 20 or 30", (function()
    local plain = { curiosities = true, herbs = true, earthly = true, flowering = true, ore = true, textiles = true }
    for _, crate in ipairs(ns.WAYLAID_CRATES) do
        if crate.favor then
            local kind = crate.key:match("%-(%a+)$")
            local want = (plain[kind] and 5 or 10) * crate.tier
            if crate.favor ~= want or crate.silver ~= crate.favor * 50 then return false end
        end
    end
    return true
end)())
check("every crate has its item ID", (function()
    for _, crate in ipairs(ns.WAYLAID_CRATES) do
        if type(crate.id) ~= "number" then return false end
    end
    return true
end)())

local function Takes(key, itemID, count)
    for _, bundle in ipairs(Crate(key).bundles) do
        if bundle[1] == itemID then return bundle[2] == count end
    end
    return false
end
check("Artisan Ore takes Truesilver Ore", Takes("artisan-ore", 7911, 10))
check("Artisan Earthly Herbs takes Sungrass", Takes("artisan-earthly", 8838, 20))
check("Artisan Textiles takes Thick Leather", Takes("artisan-textiles", 4304, 20))
check("Artisan Ingots takes Truesilver Bar", Takes("artisan-ingots", 6037, 10))
check("Artisan Parts takes Truesilver Transformer", Takes("artisan-parts", 18631, 5))
check("Artisan Parts takes 2 Thorium Tube", Takes("artisan-parts", 16000, 2))

-- The checks below find crates by name, as for a crate the game names
-- under another ID, so these start without a typed one.
Crate("apprentice-herbs").id = nil
Crate("expert-ore").id = nil
Crate("artisan-ore").id = nil

check("Artisan crates pay 20 favor and 10s, 40 and 20s for crafted goods",
    Crate("artisan-ore").favor == 20 and Crate("artisan-ore").silver == 1000
    and Crate("artisan-parts").favor == 40 and Crate("artisan-parts").silver == 2000)
-- Artisan Ore stands in below for a crate whose reward nobody knows yet.
Crate("artisan-ore").favor, Crate("artisan-ore").silver = nil, nil

--------------------------------------------------------------------------------
print("\nreading crate names")

local function Key(name)
    local crate = MerchantsFavor.CrateForName(name)
    return crate and crate.key
end

check("a crate's name finds it", Key("Waylaid Crate: Journeyman Ore") == "journeyman-ore")
check("whatever the case", Key("WAYLAID CRATE: apprentice herbs") == "apprentice-herbs")
check("in either word order", Key("Waylaid Crate: Earthly Expert") == "expert-earthly"
    and Key("Waylaid Crate: Expert Flowering Herbs") == "expert-flowering")
check("whole words only: Curiosities holds no ore", Key("Waylaid Crate: Apprentice Curiosities")
    == "apprentice-curiosities")
check("other items are not crates", Key("Iron Ore") == nil and Key(nil) == nil)
check("a filled crate is sealed", MerchantsFavor.IsSealedName("Sealed Apprentice Crate")
    and MerchantsFavor.IsSealedName("Stocked Journeyman Crate")
    and not MerchantsFavor.IsSealedName("Waylaid Crate: Apprentice Ore"))

--------------------------------------------------------------------------------
print("\nwhat a favor costs")

local rows = MerchantsFavor:GetRows()
check("every crate is a row", #rows == #ns.WAYLAID_CRATES)

local textiles = Row(rows, "apprentice-textiles")
check("the crate is priced from the auction house", textiles.cratePrice == 2000)
check("40 Linen Cloth counts, though it is over a stack", textiles.bundles[1].overStack == nil
    and textiles.bundles[1].cost == 1200)
check("so the cheapest bundle is the linen", textiles.best.itemID == LINEN and textiles.bundleCost == 1200)
check("with the reported 5 favor and 2s 50c", textiles.favor == 5 and textiles.money == 250
    and textiles.source == "reported")
check("total is crate + bundle - silver back", textiles.total == 2000 + 1200 - 250)
check("and a favor is a fifth of that", textiles.perFavor == 590)

-- None on the auction house: no crate to buy, so no price (a player asked,
-- 2026-10-11, for the column to go blank rather than show the average).
noneListed[textiles.itemID] = true
local gone = Row(MerchantsFavor:GetRows(), "apprentice-textiles")
check("with none listed the crate column is blank", gone.cratePrice == nil and gone.noneListed == true
    and gone.total == nil and gone.perFavor == nil)
check("but its bundle is still worked out", gone.bundleCost == 1200)
noneListed[textiles.itemID] = nil

local herbs = Row(rows, "apprentice-herbs")
check("a crate the game has not shown yet has no price", herbs.itemID == nil and herbs.cratePrice == nil
    and herbs.perFavor == nil)
check("but its cheapest bundle is still worked out", herbs.bundleCost == 100 and herbs.best.itemID == SILVERLEAF)

local artisan = Row(rows, "artisan-ore")
check("a crate nobody knows the reward of has none", artisan.favor == nil and artisan.source == nil)
check("unknown and unpriced crates sort after priced ones", rows[1].key == "apprentice-textiles"
    and rows[#rows].tier == 4)

-- Performance Bonus (a Legacy perk): a 15% chance of double favor at 3
-- ranks, so each favor costs less on average; the favor shown stays 5.
local savedLegacy = ns.Legacy
ns.Legacy = { FavorBonus = function() return 0.15 end }
rows = MerchantsFavor:GetRows()
textiles = Row(rows, "apprentice-textiles")
check("Performance Bonus keeps the favor shown", textiles.favor == 5)
check("and counts the favor to expect", math.abs(textiles.expected - 5.75) < 1e-9)
check("so each favor costs less", math.abs(textiles.perFavor - (2000 + 1200 - 250) / 5.75) < 1e-9)
ns.Legacy = { FavorBonus = function() return 0 end }
textiles = Row(MerchantsFavor:GetRows(), "apprentice-textiles")
check("no ranks spent: as before", textiles.perFavor == 590 and textiles.expected == 5)
ns.Legacy = savedLegacy

--------------------------------------------------------------------------------
print("\nvendor prices in a bundle")

-- Reported 2026-10-09: 20 Heavy Leather read 20s, 1s each, while the
-- auction house wanted 10s 58c.
shops[SILVERLEAF] = { 1, true }
shops[PEACEBLOOM] = { 2, false }
herbs = Row(MerchantsFavor:GetRows(), "apprentice-herbs")
local silverleaf, peacebloom = herbs.bundles[2], herbs.bundles[1]
check("a shop with limited stock gives way to the auction house", silverleaf.itemID == SILVERLEAF
    and silverleaf.unit == 5 and silverleaf.cost == 100 and not silverleaf.vendor)
check("a shop that never runs out keeps its price, marked", peacebloom.itemID == PEACEBLOOM
    and peacebloom.unit == 2 and peacebloom.vendor == true and herbs.best == peacebloom)

prices[SILVERLEAF] = nil
herbs = Row(MerchantsFavor:GetRows(), "apprentice-herbs")
check("with nothing listed, the limited shop is all there is", herbs.bundles[2].unit == 1
    and herbs.bundles[2].vendor == true)

prices[SILVERLEAF] = 5
shops[SILVERLEAF], shops[PEACEBLOOM] = nil, nil

--------------------------------------------------------------------------------
print("\nfinding crates in the game")

MerchantsFavor:FindCrates()
check("a crate in Forever's item IDs is found by name", MerchantsFavor:GetCrateID(ns.WAYLAID_CRATES[2]) == HERBS
    and ns.db.merchantsFavor.crateIDs["apprentice-herbs"] == HERBS)
check("unknown item IDs are asked for", asked[248541] == true)

items[248541] = { "Waylaid Crate: Expert Ore", 5 }
MerchantsFavor:OnItemInfo(248541)
check("and read when they arrive", ns.db.merchantsFavor.crateIDs["expert-ore"] == 248541)

ns.db.merchantsFavor.crateIDs["apprentice-textiles"] = 248699
check("the game's item ID beats the typed one", MerchantsFavor:GetCrateID(ns.WAYLAID_CRATES[4]) == 248699)
ns.db.merchantsFavor.crateIDs["apprentice-textiles"] = nil

rows = MerchantsFavor:GetRows()
herbs = Row(rows, "apprentice-herbs")
check("found, it is priced", herbs.cratePrice == 1000 and herbs.total == 1000 + 100 - 250 and herbs.perFavor == 170)
check("and now the cheapest favor", rows[1].key == "apprentice-herbs")

--------------------------------------------------------------------------------
print("\nlearning what a turn-in pays")

local money = 1000
GetMoney = function() return money end
C_CurrencyInfo = {
    GetCurrencyInfo = function(id)
        if id == 3001 then return { name = "Merchant's Favor" } end
        return { name = "Honor" }
    end,
}

bags = { [HERBS] = 2, [SOMETHING] = 1, [LINEN] = 40 }
MerchantsFavor:OnEnable()
check("the bags are looked at once to start", MerchantsFavor.held[HERBS] == 2 and MerchantsFavor.held[LINEN] == nil)

-- Filling: one crate goes, a sealed one comes.
bags = { [HERBS] = 1, [SEALED] = 1 }
Fire("BAG_UPDATE_DELAYED")
check("filling a crate says which sealed crate it is", ns.db.merchantsFavor.links["apprentice-herbs"] == SEALED)

-- Handing it in: the favor, then the money, then the bags.
clock = 200
Fire("CURRENCY_DISPLAY_UPDATE", 3001, 5, 5)
Fire("CURRENCY_DISPLAY_UPDATE", 1792, 10, 10)
money = 1250
Fire("PLAYER_MONEY")
clock = 201
bags = { [HERBS] = 1 }
Fire("BAG_UPDATE_DELAYED")
Flush()

local learned = ns.db.merchantsFavor.rewards[SEALED]
check("the turn-in's favor and money are kept", learned and learned.favor == 5 and learned.money == 250
    and learned.turnIns == 1)

herbs = Row(MerchantsFavor:GetRows({}), "apprentice-herbs")
check("the crate now says it was seen paid", herbs.source == "learned" and herbs.turnIns == 1)

-- A turn-in the perk doubled.
bags = { [SEALED] = 1 }
Fire("BAG_UPDATE_DELAYED")
clock = 300
bags = {}
Fire("BAG_UPDATE_DELAYED")
Fire("CURRENCY_DISPLAY_UPDATE", 3001, 15, 10)
money = 1500
Fire("PLAYER_MONEY")
Flush()
check("a doubled turn-in is counted, the smaller favor kept", learned.favor == 5 and learned.turnIns == 2)

-- A sealed crate thrown away, with no favor coming in.
bags = { [SEALED] = 1 }
Fire("BAG_UPDATE_DELAYED")
clock = 400
bags = {}
Fire("BAG_UPDATE_DELAYED")
clock = 420
Flush()
Fire("CURRENCY_DISPLAY_UPDATE", 3001, 20, 5)
Flush()
check("favor long after a crate went is not put down to it", learned.turnIns == 2)

-- Raising client values in an instance are no error.
local raising = C_CurrencyInfo.GetCurrencyInfo
C_CurrencyInfo.GetCurrencyInfo = function() error("secret") end
local ok = pcall(Fire, "CURRENCY_DISPLAY_UPDATE", 9999, 1, 1)
check("a secret currency is ignored, not an error", ok)
C_CurrencyInfo.GetCurrencyInfo = raising

--------------------------------------------------------------------------------
print("\nwhat Road to 300 asks (Use Merchant's Favor, 2026-12-01)")

check("favor by the trade camps' currency", MerchantsFavor.IsFavorCost({ amount = 30, currency = 3402 }))
check("favor by the currency a turn-in taught", MerchantsFavor.IsFavorCost({ amount = 30, currency = 3001 }))
check("favor by name when no currency is given", MerchantsFavor.IsFavorCost({ name = "Merchant's Favor", amount = 5 }))
check("a token item is not favor", not MerchantsFavor.IsFavorCost({ name = "Carved Centaur Totem", amount = 60, item = 254432 }))
check("another currency is not favor", not MerchantsFavor.IsFavorCost({ name = "Honor", amount = 5, currency = 1792 }))

-- Before any turn-in taught the currency, the trade camps' one is read,
-- but only when the game names it Merchant's Favor.
local taught = ns.db.merchantsFavor.favorCurrency
ns.db.merchantsFavor.favorCurrency = nil
local currencyName = "Merchant's Favor"
C_CurrencyInfo.GetCurrencyInfo = function(id)
    if id == 3402 then return { name = currencyName, quantity = 77 } end
    return { name = "Honor", quantity = 1 }
end
check("favor held, read before any turn-in", MerchantsFavor:FavorHave() == 77)
currencyName = "Something Else"
check("not when the game names that currency otherwise", MerchantsFavor:FavorHave() ~= 77)
ns.db.merchantsFavor.favorCurrency = taught
C_CurrencyInfo.GetCurrencyInfo = raising

local perFavor = MerchantsFavor:PerFavor()
check("what a favor costs: a number or nil", perFavor == nil or type(perFavor) == "number")
check("kept for the next ask", MerchantsFavor:PerFavor() == perFavor)

--------------------------------------------------------------------------------
print("\nthe crate list on the auction house's Buy tab")

-- Two Apprentice Textiles and one Apprentice Herbs in the bags, 23 Linen
-- Cloth with them, and the craft queue wanting 3 of the linen.
local keptHeld = MerchantsFavor.held
bags = { [TEXTILES] = 2, [HERBS] = 1, [LINEN] = 23 }
MerchantsFavor.held = nil
MerchantsFavor:OnBags()
local queueLines = { { itemID = LINEN, needed = 3 } }
local crateLines, crateCount = MerchantsFavor:CrateShoppingLines(queueLines)
local function CrateLine(itemID)
    for _, line in ipairs(crateLines) do if line.itemID == itemID then return line end end
end
check("every crate in the bags is counted", crateCount == 3 and #crateLines == 2)
local linen = CrateLine(LINEN)
check("both textiles crates share the linen, the cheapest bundle", linen and linen.needed == 80
    and linen.fills[1].count == 2 and linen.fills[1].label == "Apprentice Textiles")
check("what the queue needs is taken off what you have", linen.have == 20 and linen.shortfall == 60)
check("and the rest is priced", linen.unitCost == 30 and linen.estimatedCost == 1800)
check("the hover's other choice is the leather", linen.others[1].itemID == LEATHER
    and linen.others[1].count == 20 and linen.others[1].cost == 1600)
local silverleaf = CrateLine(SILVERLEAF)
check("the herbs crate takes Silverleaf", silverleaf and silverleaf.needed == 20 and silverleaf.shortfall == 20
    and silverleaf.estimatedCost == 100)

makes[LINEN] = { 999, 1 }
crateLines = MerchantsFavor:CrateShoppingLines(queueLines)
check("a craft that makes it cheaper does not change the list", CrateLine(LINEN).unitCost == 30)
makes[LINEN] = nil

bags[LINEN], bags[SILVERLEAF] = 83, 20
crateLines = MerchantsFavor:CrateShoppingLines(queueLines)
check("with enough on hand nothing is short", CrateLine(LINEN).shortfall == 0
    and CrateLine(SILVERLEAF).shortfall == 0 and CrateLine(LINEN).estimatedCost == nil)

bags = {}
MerchantsFavor:OnBags()
crateLines, crateCount = MerchantsFavor:CrateShoppingLines(queueLines)
check("no crates, no list", #crateLines == 0 and crateCount == 0)
MerchantsFavor.held = keptHeld

print("\nthe view on the Deals tab")

bags = { [HERBS] = 1 }

local function Stub(fields)
    local frame = fields or {}
    frame.IsVisible = frame.IsVisible or function() return true end
    frame.SetShown = frame.SetShown or function(self, value) rawset(self, "shown", value) end
    frame.Hide = frame.Hide or function(self) rawset(self, "shown", false) end
    return setmetatable(frame, { __index = function(self, key)
        -- Textures, labels and animations made on a frame are frames too.
        local noop = key:match("^Create") and function() return Stub() end or function() end
        rawset(self, key, noop)
        return noop
    end })
end

local labels = {}
-- A font string in the game has no scripts: calling SetScript on one raises,
-- and the favor goal's gold line once stopped the whole window being built
-- that way (2026-10-20). The labels here raise too.
local function NoScripts(_, name)
    error("a font string has no " .. name .. "; run it on a frame", 2)
end
local function Label()
    local label = Stub({
        SetScript = function(self) NoScripts(self, "SetScript") end,
        HookScript = function(self) NoScripts(self, "HookScript") end,
        GetScript = function(self) NoScripts(self, "GetScript") end,
        text = "",
        SetText = function(self, value) self.text = tostring(value) end,
        GetText = function(self) return self.text end,
        SetTextColor = function(self, a) self.color = a end,
    })
    labels[#labels + 1] = label
    return label
end

CreateFrame = function() return Stub() end
GameTooltip = Stub({ lines = {}, AddLine = function(self, text) self.lines[#self.lines + 1] = text end })

ns.Theme = {
    Hex = function() return "ffffffff" end,
    SetRowName = function(label, text) label:SetText(text) end,
    SetItemNameColor = function() return false end,
    CreateLabel = function() return Label() end,
    CreatePanel = function() return Stub() end,
    CreateDivider = function() return Stub() end,
    Unpack = function(key) return key end,
    ProfitColor = function(value) return (value or 0) >= 0 and "profit" or "loss" end,
    AccentStripe = function() return Stub() end,
    CreateItemIcon = function() return Stub() end,
    SetItemIcon = function() end,
    CreateHeading = function(_, text) local label = Label(); label.text = text; return label end,
    CreateBar = function() return Stub({ track = Stub() }) end,
    FitText = function(label, texts) label:SetText(texts[1]); return texts[1] end,
}

local checkboxes, lists, dropdowns, buttons, numberBoxes = {}, {}, {}, {}, {}
local searched
local pages = {}
ns.Widgets = {
    CreateTabStrip = function(_, tabs, onSelect)
        local options = {}
        for index, tab in ipairs(tabs) do options[index] = { text = tab.text, value = tab.key } end
        local strip = Stub({ options = options, onSelect = onSelect,
            Select = function(self, key) self.value = key end })
        pages[#pages + 1] = strip
        return strip
    end,
    CreateDropdown = function(_, options, onSelect, opts)
        local dropdown = Stub({ options = options, onSelect = onSelect, opts = opts })
        dropdowns[#dropdowns + 1] = dropdown
        return dropdown
    end,
    CreateSearchBox = function(_, _, onChange) searched = onChange; return Stub() end,
    CreateCheckbox = function(_, text, onToggle, initial)
        local box = Stub({ onToggle = onToggle, initial = initial })
        checkboxes[text] = box
        return box
    end,
    CreateButton = function(_, text, onClick) local button = Stub({ onClick = onClick }); buttons[text] = button; return button end,
    CreateNumberBox = function(_, opts)
        local box = Stub({ opts = opts, editBox = Stub(), SetValue = function(self, value) self.value = value end })
        numberBoxes[#numberBoxes + 1] = box
        return box
    end,
    ShowItemTooltip = function() return true end,
    CreateScrollList = function(_, opts)
        local list = Stub({ opts = opts, SetData = function(self, data) self.data = data end })
        lists[#lists + 1] = list
        return list
    end,
}
-- Toolbars use switches since 2026-12-04; the fake answers both.
ns.Widgets.CreateSwitch = rawget(ns.Widgets, "CreateSwitch") or ns.Widgets.CreateCheckbox

local sent = {}
ns.Scanner = { isAuctionHouseOpen = true }
local tabs = {}
ns.UI = Stub({
    RegisterTab = function(_, tab) tabs[tab.key] = tab end,
    SearchAuctionHouse = function(_, itemID) sent[#sent + 1] = itemID; return true end,
})
ns.Disenchant = { factsVersion = 0, WasRequested = function() return false end }
ns.VendorFlips = {
    GetAuctionRows = function() return {}, 0, 0 end,
    GetResaleRows = function() return {}, 0, 0 end,
    MIN_RESALE_SCANS = 3,
}
ns.Demand = { TooltipText = function() return nil end }

-- Light Leather made from Ruined Leather Scraps, three a craft.
local LEATHER_RECIPE, SCRAPS = 2881, 2934
ns.Recipes = {
    GetAny = function(_, recipeID)
        if recipeID == LEATHER_RECIPE then
            return { quantityMin = 1, quantityMax = 1, reagents = { { itemID = SCRAPS, quantity = 3 } } }
        end
    end,
}
local many
ns.ShoppingLists = { SearchMany = function(_, ids, counts) many = { ids = ids, counts = counts }; return true end }
local queued = {}
ns.Queue = {
    Find = function(_, recipeID) if queued[recipeID] then return 1, { quantity = queued[recipeID] } end end,
    Ensure = function(_, recipeID, quantity) queued[recipeID] = quantity; return true end,
}

assert(loadfile(lfs_cwd .. "/UI/Columns.lua"))("Blackthornes_TS", ns)

assert(loadfile(lfs_cwd .. "/UI/DealsFavor.lua"))("Blackthornes_TS", ns)
ns.DEALS_FLIPS = true  -- the flips, put away for now, are still tested
assert(loadfile(lfs_cwd .. "/UI/Tab_Deals.lua"))("Blackthornes_TS", ns)

local tab = tabs.deals
tab.build(Stub())

local show = pages[1]
check("the Deals tab has pages", show and #show.options == 3 and show.options[2].value == "favor")
check("the flips stay the first view", #lists == 1)
check("no over-a-stack box: the game fills a crate from two stacks", checkboxes["Skip bundles over a stack"] == nil)

show.onSelect("favor")
local list = lists[#lists]
check("Merchant's Favor builds its own list", #lists == 2 and list.data and #list.data == #ns.WAYLAID_CRATES)
check("cheapest favor first", list.data[1].key == "apprentice-herbs")

local row = Stub()
list.opts.createRow(row)
list.opts.updateRow(row, list.data[1])
-- Right to left: PER FAVOR, TOTAL, BUNDLE, CRATE, FAVOR.
check("PER FAVOR shows a price", row.cells[1].text ~= "" and row.cells[1].color == "accent")
check("FAVOR shows what it pays", row.cells[5].text == "5")
check("the name is the crate alone", row.name.text == "Apprentice Herbs")
check("ON AH counts the crates listed at this price", row.cells[6].text == "4" and row.cells[6].color == "text")

local unknown = Row(list.data, "artisan-ore")
list.opts.updateRow(row, unknown)
check("an unknown crate's favor is a question mark", row.cells[5].text == "?" and row.cells[5].color == "warn"
    and row.cells[1].text == "")

local function Showing(pattern)
    for _, label in ipairs(labels) do
        if label.text:find(pattern) then return label.text end
    end
end

--- A hover in the detail pane that holds the pattern.
local function Hover(pattern)
    for _, note in ipairs(ns.DealsFavor.DetailNotes()) do
        if note:find(pattern) then return note end
    end
end

list.opts.onClick(Row(list.data, "apprentice-textiles"), 1, "LeftButton")
check("the detail shows the favor", Showing("^Favor:$") ~= nil and Showing("^5$") ~= nil)
check("its hover says the reward is reported", Hover("^Players report 5 favor") ~= nil)
check("and lists the bundles, none marked", Showing("^40 Linen Cloth$") ~= nil
    and Showing("^20 Light Leather$") ~= nil)
check("with no over-a-stack note", Showing("more than one stack") == nil)

list.opts.onClick(Row(list.data, "apprentice-herbs"), 1, "LeftButton")
check("a learned reward says how often it was seen", Hover("seen on 2 turn%-ins") ~= nil)

buttons["Search Bundle"].onClick()
check("the bundle button searches for its material", sent[#sent] == SILVERLEAF)
list.opts.onClick(Row(list.data, "apprentice-herbs"), 1, "RightButton")
check("right-click searches for the crate and its cheapest bundle", many and many.ids[1] == HERBS
    and many.counts[HERBS] == 1 and many.counts[SILVERLEAF] == 20)
check("and says so in chat", printed[#printed]:find("^Searching the auction house for") ~= nil)

local buyBox = numberBoxes[#numberBoxes]
buyBox.opts.onChange(2)
many = nil
buttons["Search Both"].onClick()
check("Search Both buys as many as the Buy box says", many and many.counts[HERBS] == 2
    and many.counts[SILVERLEAF] == 40)
buyBox.opts.onChange(1)

-- Light Leather made for 50 each beats 80 bought.
makes[LEATHER] = { LEATHER_RECIPE, 50 }
local made = Row(MerchantsFavor:GetRows(), "apprentice-textiles").best
check("a bundle cheaper made is priced made", made.itemID == LEATHER and made.made == true
    and made.cost == 1000 and made.buy == 1600 and made.recipeID == LEATHER_RECIPE)
searched("")
list.opts.updateRow(row, Row(list.data, "apprentice-textiles"))
check("BUNDLE says Make, pinned at the column's left", row.make and row.make.text == "Make" and row.make.shown == true
    and row.cells[3].text:find("Make") == nil)
list.opts.onClick(Row(list.data, "apprentice-textiles"), 1, "LeftButton")
check("the bundle's hover says making is cheaper", Hover("^Cheaper to make:") ~= nil)

-- A craft with a cooldown is never Make (Discord, 2026-11-27: 10 Gold Bars
-- by transmute, one an hour at most). Cost:FindRecipeToMake leaves it out.
ns.Cost.FindRecipeToMake = function(_, itemID) return itemID ~= LEATHER and makes[itemID] and makes[itemID][1] or nil end
local bought = Row(MerchantsFavor:GetRows(), "apprentice-textiles").best
check("a cooldown craft is not made for a crate", not bought.made and bought.make == nil)
ns.Cost.FindRecipeToMake = nil
many = nil
buttons["Search Both"].onClick()
check("Search Both looks for what makes the bundle", many and many.ids[1] == TEXTILES
    and many.counts[SCRAPS] == 60 and not many.counts[LEATHER])
buttons["Queue Craft"].onClick()
check("Queue Craft queues the crafts for the bundle", queued[LEATHER_RECIPE] == 20
    and printed[#printed] == "Added 20 Light Leather to your craft queue.")
makes[LEATHER] = nil
searched("")

list.opts.onClick(Row(list.data, "artisan-ore"), 1, "LeftButton")
printed = {}
buttons["Search Crate"].onClick()
check("a crate never seen says to type its name", #printed == 1 and printed[1]:find("type its name") ~= nil)

check("the over-a-stack box is gone", checkboxes["Skip bundles over a stack"] == nil)
check("and the linen counts", Row(list.data, "apprentice-textiles").best.itemID == LINEN)

searched("textiles")
check("search narrows the crates", #list.data == 4)
searched("")

show.onSelect("flips")
check("back to the flips, the favor list is left alone", #lists == 2)

print("\nwith the flips put away (the owner, 2026-10-13)")
ns.DEALS_FLIPS = nil
for key in pairs(dropdowns) do dropdowns[key] = nil end
for key in pairs(pages) do pages[key] = nil end
for key in pairs(lists) do lists[key] = nil end
assert(loadfile(lfs_cwd .. "/UI/Tab_Deals.lua"))("Blackthornes_TS", ns)
tab = tabs.deals
check("the tab is Favors and Writs", tab.text == "Favors and Writs")
tab.build(Stub())
show = pages[1]
check("the pages have no Flips", #show.options == 2 and show.options[1].value == "favor"
    and show.options[2].value == "writs")
check("it opens on Merchant's Favor", #lists == 2
    and lists[2].data and #lists[2].data == #ns.WAYLAID_CRATES)
check("the flips' menus stay hidden", dropdowns[1].shown == false)
ns.UI.DealsSetView("flips")
check("asking for the flips still shows the favor", dropdowns[1].shown == false and #lists == 2)

for _, key in ipairs({ "C_Item", "GetTime", "CreateFrame", "GameTooltip", "C_Timer", "C_CurrencyInfo", "GetMoney" }) do
    _G[key] = saved[key]
end

print(("\n%d checks passed"):format(checks))
