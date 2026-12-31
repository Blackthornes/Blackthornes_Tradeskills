-- Two copies of one sword with different random suffixes, on the Sell list.
--
-- A player's report (2026-12-30): two swords in the bags, one of Strength
-- and one of the Monkey, and one row on Sell. The other showed only after
-- the first was listed. Each suffix is its own row, with its own price, and
-- its List lists that copy.

local rig = dofile(lfs_cwd .. "/tools/rig_bags.lua")
local ns, Posting = rig.ns, rig.Posting
local same = Suite.Same
ns.Print, ns.Warn, ns.PrintRaw, ns.Debug = function() end, function() end, function() end, function() end

local SWORD, ORE = 15210, 2770
local STRENGTH, MONKEY = 17, 589
local function Link(suffix, name)
    return ("|cff1eff00|Hitem:%d::::::%d:::::::|h[Raider Shortsword of %s]|h|r"):format(SWORD, suffix, name)
end
local A, B = Link(STRENGTH, "Strength"), Link(MONKEY, "the Monkey")

local function At(bag, slot) return rig.bags[bag] and rig.bags[bag][slot] or nil end
C_Container = {
    GetContainerNumSlots = function(bag) return rig.bags[bag] and #rig.bags[bag] or 0 end,
    GetContainerItemLink = function(bag, slot) local e = At(bag, slot) return e and e.link end,
    GetContainerItemInfo = function(bag, slot)
        local e = At(bag, slot)
        if not e then return nil end
        return { itemID = e.itemID, stackCount = e.stackCount, isLocked = e.isLocked or false,
            isBound = e.isBound or false, quality = 2, hyperlink = e.link }
    end,
}
C_Item = { GetItemInfo = function(id)
    return "item" .. id, nil, 2, 1, 1, "Weapon", "", id == SWORD and 1 or 20, "", "", 0, 2, 7, 0
end }

local clock = 1000
GetTime = function() return clock end
local timers = {}
C_Timer = { After = function(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn } end,
    NewTicker = function() return { Cancel = function() end } end }

local function Suffix(link) return link and tonumber(link:match("item:%d+::::::(%d+)")) or 0 end
local sent, owned, answer = {}, 0, nil
C_AuctionHouse = {
    IsSellItemValid = function(loc) local e = At(loc.bag, loc.slot) return e ~= nil and not e.isBound end,
    -- Every copy of the item, whichever suffix.
    GetAvailablePostCount = function(loc) return ns.Inventory:GetBagCount(At(loc.bag, loc.slot).itemID) end,
    GetItemKeyFromItem = function(loc)
        local e = At(loc.bag, loc.slot)
        return { itemID = e.itemID, itemLevel = 0, itemSuffix = Suffix(e.link) }
    end,
    PostItem = function(loc, _, quantity, _, price)
        sent[#sent + 1] = { link = At(loc.bag, loc.slot).link, price = price, quantity = quantity }
    end,
}
local searched = {}
ns.Scanner = {
    isAuctionHouseOpen = true,
    IsCommodity = function(_, id) return id == ORE end,
    AbandonItemScan = function() end,
    ScanItem = function(_, _, fn, opts) searched[#searched + 1] = opts.itemKey; answer = fn return true end,
}
ns.Auctions = {
    GetOwnPostedCount = function() return owned end,
    GetOwnedIDs = function() return {} end,
    Refresh = function() end,
}
ns.AHQueue = { PRIORITY = { urgent = 10, normal = 1 }, SecondsUntilReady = function() return 0 end,
    Yield = function() end }
ns.db = { ignoredSellItems = {} }
local config = { undercutCopper = 1, postDuration = 2, staleAfterSeconds = 48 * 3600 }
ns.Config = { Get = function(_, key) return config[key] end, GetPriceTable = function() return {} end }
ns.Recipes = { GetAccountWide = function() return {} end }
ns.Vendor = { GetPaid = function() end }

-- Each suffix has a price of its own.
local worth = { [STRENGTH] = 4000, [MONKEY] = 9000 }
ns.Prices = {
    Get = function() return nil end,
    GetValue = function(_, _, key) return key == "market" and 5000 or nil end,
}
ns.Profit.ChoosePostPrice = function(_, itemID, _, link)
    return itemID == SWORD and worth[Suffix(link)] or 500, "market"
end

local function Sword(link) return { itemID = SWORD, stackCount = 1, link = link } end
local function Fresh(...)
    rig.bags = { [0] = { ... } }
    ns.Inventory.changes = (ns.Inventory.changes or 0) + 1
    Posting.pending, Posting.others, Posting.requesting = nil, nil, {}
    Posting.chosenPrice, Posting.chosenQuantity = {}, {}
    Posting:ForgetChecks()
    Posting:ForgetSellInfo()
    sent, timers, owned, searched, answer = {}, {}, 0, {}, nil
end
local function Lines() return Posting:GetPostable({ includeAll = true, showHeld = true, showNoted = true }) end
local function Row(link)
    for _, line in ipairs(Lines()) do if line.link == link then return line end end
end

print("\none row a suffix")
Fresh(Sword(A), Sword(B))
same("two swords, two rows", #Lines(), 2)
same("Strength's price", Row(A).unitPrice, 4000)
same("the Monkey's price", Row(B).unitPrice, 9000)
same("Strength counts one", Row(A).count, 1)
same("the Monkey counts one", Row(B).count, 1)
same("each names where it sits", Row(B).slot, 2)

Fresh(Sword(A), Sword(A))
same("two of one suffix stay one row", #Lines(), 1)
same("counting both", Row(A).count, 2)

Fresh(Sword(A), Sword(B))
rig.bags[0][1].isBound = true
same("a soulbound one leaves only the other", #Lines() == 1 and Lines()[1].link, B)

Fresh(Sword(A), Sword(B))
Posting:SetIgnored(SWORD, true, "Raider Shortsword")
same("hiding the sword hides every suffix", #Lines(), 0)
Posting:SetIgnored(SWORD, false)

print("\na price typed for one is not the other's")
Fresh(Sword(A), Sword(B))
Posting:ApplyPrice(Row(A), 3900)
same("on its own row", Row(A).unitPrice, 3900)
same("not on the other", Row(B).unitPrice, 9000)
table.remove(rig.bags[0], 1)
same("nor once the first is gone", Row(B).unitPrice, 9000)

print("\na price typed on a crafted suffix reaches Butler")
do
    -- Selling under cost is off, and one costs 60s to make.
    local util, prices = ns.Util, ns.Prices
    assert(loadfile(lfs_cwd .. "/Logic/Butler.lua"))("Blackthornes_TS", ns)
    ns.Util = setmetatable({ IsBoundOnPickup = function() return false end }, { __index = util })
    ns.Prices = setmetatable({ GetLinkValue = function() return 5000, true end }, { __index = prices })
    C_Item.GetItemQualityByID = function() return 2 end
    local net, recipe, below = ns.Profit.NetAfterRisk, ns.Cost.FindAnyRecipeForItem, Posting.BelowCost
    ns.Profit.NetAfterRisk = function(_, _, unit) return unit end
    ns.Cost.FindAnyRecipeForItem = function(_, id) return id == SWORD and 1 or nil end
    Posting.BelowCost = function(_, _, price) return price < 6000 and 6000 or nil end
    config.allowPostingAtALoss = false
    ns.Scanner.MayHaveSuffix = function() return true end
    local function Cost(item) return ns.Butler:Advise(item).belowCost end

    Fresh(Sword(A), Sword(B))
    same("Strength's own price is under cost", Cost(A), 6000)
    same("the Monkey's is not, though it sits second", Cost(B), nil)
    Posting:ApplyPrice(Row(A), 8000)
    same("a price typed over cost clears it", Cost(A), nil)
    same("asked by the item's number too", Cost(SWORD), nil)
    Posting:ApplyPrice(Row(B), 5000)
    same("one typed under cost says so", Cost(B), 6000)
    same("and only for its own suffix", Cost(A), nil)

    -- Butler keeps its answers, so it is told, once for a price being typed.
    local told = 0
    _G.BlackthornesButler = { Verdicts = { Changed = function() told = told + 1 end } }
    ns.Butler.pricePending, timers = nil, {}
    Posting:ApplyPrice(Row(A), 700)
    Posting:ApplyPrice(Row(A), 7000)
    same("one wait for a burst", #timers, 1)
    local changes = Posting.changes
    timers[1].fn()
    same("Butler judges again", told, 1)
    same("and the Sell list asks it again", Posting.changes > changes, true)
    Posting:ApplyPrice(Row(A), 7000)
    same("the same price tells it nothing", #timers, 1)
    config.allowPostingAtALoss = true
    Posting:ApplyPrice(Row(A), 7500)
    same("nor does one with no cost guard on", #timers, 1)

    _G.BlackthornesButler, ns.Scanner.MayHaveSuffix = nil, nil
    ns.Util, ns.Prices, ns.Butler = util, prices, nil
    ns.Profit.NetAfterRisk, ns.Cost.FindAnyRecipeForItem, Posting.BelowCost = net, recipe, below
    config.allowPostingAtALoss, C_Item.GetItemQualityByID = nil, nil
end

print("\nList lists the copy whose row was clicked")
Fresh(Sword(A), Sword(B))
Posting:NoteWholeScan()
local line = Row(B)
Posting:Request(line.itemID, line.postQuantity, line.unitPrice, { row = true, link = Posting.LineCopy(line) })
same("the second one's row lists the second", sent[1] and sent[1].link, B)
same("at its price", sent[1] and sent[1].price, 9000)
same("its row says Listing", Posting:RowState(SWORD, B), "listing")
same("the other's does not", Posting:RowState(SWORD, A) ~= "listing", true)

print("\nboth go up one after another, and each row hears its own")
rig.bags[0] = { Sword(A) }
ns.Inventory.changes = ns.Inventory.changes + 1
local nextLine = Posting:GetNextPostable({ skipSettling = true }, Lines())
same("List Next goes on to the other while the first is confirmed", nextLine and nextLine.link, A)
Posting:Request(SWORD, 1, 4000, { link = A })
same("sent as itself", sent[2] and sent[2].link, A)
local told = {}
ns.SaleTotal = { NoteListed = function(_, _, quantity, price) told[price] = quantity end }
Posting:ResolvePending(2, true)
same("Strength reads Listed", Posting:RowState(SWORD, A), "listed")
same("the Monkey reads Listed", Posting:RowState(SWORD, B), "listed")
same("the total counts each at its own price", told[4000] == 1 and told[9000] == 1, true)
ns.SaleTotal = nil

print("\none that did not go up")
Fresh(Sword(A), Sword(B))
Posting:Request(SWORD, 1, 4000, { link = A })
Posting:ResolvePending(0, false)
same("its row says so", Posting:RowState(SWORD, A), "missed")
same("the other's does not", Posting:RowState(SWORD, B) ~= "missed", true)

print("\npassing one over leaves the other next")
Fresh(Sword(A), Sword(B))
Posting:PassOver(SWORD, B)
same("the other is next", Posting:GetNextPostable(nil, Lines()).link, A)

print("\na price check asks about the clicked copy")
Posting.wholeScanAt = nil
ns.Prices.GetLastScan = nil
Fresh(Sword(A), Sword(B))
Posting:Request(SWORD, 1, 9000, { link = B })
same("the search names the Monkey", searched[1] and searched[1].itemSuffix, MONKEY)
same("its row is checking", Posting:RowState(SWORD, B), "checking")
same("the other's is not", Posting:RowState(SWORD, A) ~= "checking", true)
answer(nil, nil, nil, nil, nil, nil, "fresh")
same("it reads checked", Posting:RowState(SWORD, B), "checked")
same("the other still needs its check", Posting:ClickChecksFirst(SWORD, A), true)
Posting:Request(SWORD, 1, 9000, { link = B })
same("and the next click lists it", sent[1] and sent[1].link, B)

print("\na question on one row outlasts the other's price check")
Fresh(Sword(A), Sword(B))
Posting.asking = { itemID = SWORD, link = A, quantity = 1, unitPrice = 4000 }
Posting:NoteChecked(SWORD, { itemID = SWORD, itemSuffix = MONKEY })
same("the Monkey's check leaves Strength's question", Posting:RowState(SWORD, A), "asking")
Posting:NoteChecked(SWORD, { itemID = SWORD, itemSuffix = STRENGTH })
same("its own check takes it down", Posting:AskingFor(SWORD, A), nil)

print("\na keep is a number of the item, shared by its rows")
Fresh(Sword(A), Sword(B))
ns.KeepOnHand = { HoldHere = function(_, id, count) return id == SWORD and math.min(count, 1) or 0, 1 end }
local held = 0
for _, l in ipairs(Lines()) do if l.held then held = held + 1 end end
same("keeping one holds one row, not both", held, 1)
ns.KeepOnHand = { HoldHere = function(_, id, count) return id == SWORD and math.min(count, 2) or 0, 2 end }
held = 0
for _, l in ipairs(Lines()) do if l.held then held = held + 1 end end
same("keeping two holds both", held, 2)
ns.KeepOnHand = nil
local function Upgrade(_, _, slot, count) return slot.link == B and math.min(count, 1) or 0, "An upgrade", "copy" end
ns.SisterKeeps = { Hold = Upgrade, HoldCopy = Upgrade }
same("an upgrade is held", Row(B).held, "An upgrade")
same("the other suffix is not", Row(A).held, nil)
Fresh(Sword(A), Sword(A), Sword(B))
ns.SisterKeeps.Hold = function(_, _, _, count) return math.min(count, 2), "Keeping 2" end
same("a number kept in full by the first suffix", Row(A).held, "Keeping 2")
same("still leaves the other's upgrade held", Row(B).held, "An upgrade")
ns.SisterKeeps = nil

-- The real one: the upgrade answers though Butler's number is bigger.
_G.BlackthornesEquipment = { Butler = { Advise = function(_, link)
    return link == B and { upgrade = "now", gain = 10 } or nil
end } }
assert(loadfile(lfs_cwd .. "/Logic/SisterKeeps.lua"))("Blackthornes_TS", ns)
ns.SisterKeeps.IsOn = function() return true end
same("this copy is held as an upgrade", (ns.SisterKeeps:HoldCopy(SWORD, { link = B, bag = 0, slot = 1 }, 1)), 1)
same("a copy that is none is not", (ns.SisterKeeps:HoldCopy(SWORD, { link = A, bag = 0, slot = 2 }, 1)), 0)
ns.SisterKeeps, _G.BlackthornesEquipment = nil, nil

print("\nKeep Listed counts both suffixes")
Fresh(Sword(A), Sword(B))
Posting:NoteWholeScan()
ns.ListRules = { For = function() return { name = "Swords", rules = {} } end, Duration = function() end,
    ListedRoom = function() return 1, 0 end, OwnPriceWins = function() end }
Posting:Request(SWORD, 1, 9000, { link = B })
table.remove(rig.bags[0], 2)
local waits, settling = Posting:GetNextPostable({ skipSettling = true }, Lines())
same("the other waits until the first is confirmed", waits == nil and settling, true)
ns.ListRules = nil

print("\nthe drawer keeps both rows")
local function Stub()
    return setmetatable({}, { __index = function(t, k) local f = function() end rawset(t, k, f) return f end })
end
ns.RegisterEvent = function() return true end
CreateFrame = function() return Stub() end
ns.Theme = setmetatable({}, { __index = function() return function() return Stub() end end })
ns.Widgets = setmetatable({}, { __index = function() return function() return Stub() end end })
assert(loadfile(lfs_cwd .. "/UI/PostPanel.lua"))("Blackthornes_TS", ns)
local Panel = ns.PostPanel
Fresh(Sword(A), Sword(B))
local first = Lines()
same("held in order, both stay", #Panel.HoldOrder(first, Lines(), nil), 2)
Panel.picked, Panel.pickedLink = SWORD, B
same("the picked row is the Monkey's", Panel:IsPicked(Row(B)), true)
same("and only that one", Panel:IsPicked(Row(A)), false)
table.remove(rig.bags[0], 1)
ns.Inventory.changes = ns.Inventory.changes + 1
local after = Panel.KeepSteady(first, Lines())
same("listed, its row goes though the other is in the bags", #after == 1 and after[1].link, B)

print("\na row read before its suffix was known does not stay")
Fresh(Sword(A), Sword(B))
local early = { { itemID = SWORD, count = 2, postQuantity = 1, maxQuantity = 1, label = "Raider Shortsword" } }
same("two rows, no third", #Panel.KeepSteady(early, Lines()), 2)
