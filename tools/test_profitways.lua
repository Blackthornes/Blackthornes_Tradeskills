-- Profit by way (Discord, 2026-10-06): what a craft makes sold at
-- the auction house, sold to a vendor and disenchanted, and a profit for
-- whichever pays most or for one way alone.

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
Suite.Keep({ "CreateFrame", "GetTime", "time", "C_Item" })

local rig = dofile(lfs_cwd .. "/tools/rig_profit_ways.lua")
local BELT, LINEN, RECIPE, DUST, settings = rig.BELT, rig.LINEN, rig.RECIPE, rig.DUST, rig.settings
local ns, Profit = rig.ns, rig.Profit

local check = Suite.Same

local function Printed(fragment)
    for _, line in ipairs(rig.printed) do
        if tostring(line):find(fragment, 1, true) then return true end
    end
    return false
end

-- Linen at 10c: 70c of materials a belt. A rival lists it at 60c, under
-- the vendor's 80c, and a 3c deposit is known.
ns.Prices:Record(LINEN, 10, 10, 500, time(), 10, nil)
ns.Prices:Record(BELT, 65, 60, 4, time(), 60, nil)
-- The dust the belt breaks into was last scanned three days ago.
ns.Prices:Record(DUST, 50, 50, 20, time() - 3 * 86400, 50, nil)

print("")
print("asked the old way, nothing changes")

local a = Profit:Analyse(RECIPE)
check("it is still the vendor's sale", a.via, "vendor")
check("making 10c", a.profit, 10)
check("every way is still worked out", a.ways.disenchant ~= nil and a.ways.auction ~= nil, true)
check("disenchanted it makes 2s less the cut, less 70c", a.ways.disenchant.profit, 120)

print("")
print("the best way, with an enchanter who can break it")

rig.enchanterSkill = 75
a = Profit:Analyse(RECIPE, nil, "best")
check("disenchanting pays most", a.via, "disenchant")
check("so the profit is that", a.profit, 120)
check("valued at what it disenchants to", a.unitRevenue, 200)
check("less the cut on the materials", a.cut, 10)
check("with no deposit", a.deposit, 0)
check("and it says how", a.priceBasis, "disenchant")
check("margin is on what it disenchants to", a.margin, 120 / 200)
-- A player (Discord, 2026-10-08): AGE said "DE" here instead of an age.
check("its age is the dust's scan, not the belt's", a.age, 3 * 86400)
check("which is past the stale limit", a.stale, true)
check("read off the material it is valued at", a.ageItemID, DUST)

local lines = Profit:DescribeWays(a)
check("all three ways are described", #lines, 3)
check("vendor first", lines[1].way, "vendor")
check("the one chosen is marked", lines[3].chosen, true)
check("and only that one", lines[1].chosen, false)

print("")
print("nobody can disenchant it")

rig.enchanterSkill = nil
a = Profit:Analyse(RECIPE, nil, "best")
check("the vendor pays most of what is left", a.via, "vendor")
check("making 10c", a.profit, 10)
check("the disenchant line says why", Profit:DescribeWays(a)[3].note, "no enchanter")

rig.enchanterSkill = 20
a = Profit:Analyse(RECIPE, nil, "best")
-- On Forever any Enchanting skill breaks any item (2026-11-24).
check("an enchanter at 20 counts for an item Classic gates at 50", a.via, "disenchant")
check("and the line has no note", Profit:DescribeWays(a)[3].note, nil)

print("")
print("one way alone")

a = Profit:Analyse(RECIPE, nil, "auction")
check("ranked by the AH, the listing's profit", a.via, "auction")
check("is a loss: 59c less the cut and 1s deposit, less 70c", math.floor(a.profit * 100 + 0.5), -11395)
check("priced as the listing", a.priceBasis, "undercut")
check("with its 1s deposit", a.deposit, 100)

a = Profit:Analyse(RECIPE, nil, "vendor")
check("ranked by the vendor, 10c", a.profit, 10)
check("a vendor's row keeps the belt's own scan for /bts why", a.age, 0)

a = Profit:Analyse(RECIPE, nil, "disenchant")
check("ranked by disenchanting, its profit even with no enchanter", a.profit, 120)

rig.disenchantable = false
a = Profit:Analyse(RECIPE, nil, "disenchant")
check("something that cannot be disenchanted has no profit that way", a.priceable, nil)
check("and says why", a.reason, "cannot be disenchanted")
check("it is not listed", #Profit:GetRanked({ method = "disenchant", minProfit = 0 }), 0)
check("but is, ranked the best way", #Profit:GetRanked({ method = "best", minProfit = 0 }), 1)
check("with only two ways, both are described", #Profit:DescribeWays(Profit:Analyse(RECIPE, nil, "best")), 2)
rig.disenchantable = true

print("")
print("vendor and DE, the AH left out (asked 2026-11-12)")

rig.enchanterSkill = 75
a = Profit:Analyse(RECIPE, nil, "vendordisenchant")
check("disenchanting still wins when someone can break it", a.via, "disenchant")
check("at its profit", a.profit, 120)
rig.enchanterSkill = nil
a = Profit:Analyse(RECIPE, nil, "vendordisenchant")
check("with no enchanter the vendor wins", a.via, "vendor")
check("making 10c", a.profit, 10)
ns.Prices:Record(BELT, 900000, 900000, 4, time(), 900000, nil)
check("the AH pays most of all now", Profit:Analyse(RECIPE, nil, "best").via, "auction")
check("but vendor and DE never picks it", Profit:Analyse(RECIPE, nil, "vendordisenchant").via, "vendor")
ns.Prices:Record(BELT, 65, 60, 4, time(), 60, nil)
settings.profitBy = "vendordisenchant"
check("the pick is kept", Profit:GetMethod(), "vendordisenchant")
check("it is listed", #Profit:GetRanked({ method = "vendordisenchant", minProfit = 0 }), 1)
settings.profitBy = nil

check("the tag names the AH", Profit.WayTag("auction"):find("(AH)", 1, true) ~= nil, true)
check("the vendor", Profit.WayTag("vendor"):find("(Vendor)", 1, true) ~= nil, true)
check("and disenchanting", Profit.WayTag("disenchant"):find("(DE)", 1, true) ~= nil, true)
check("no way, no tag", Profit.WayTag(nil), "")

-- My Crafts and Recipes to Learn show the same Profit: drop-down (2026-11-21).
local options = Profit.MethodOptions()
check("the drop-down starts on Best", options[1].value, "best")
check("and offers every way", #options, #Profit.METHODS)
local vendorDE
for _, option in ipairs(options) do if option.value == "vendordisenchant" then vendorDE = option end end
check("Vendor and DE keeps its hover", vendorDE and vendorDE.tooltip ~= nil, true)
local paneAsked = 0
ns.Config.Set = function(_, key, value) settings[key] = value end
ns.CraftPanel = { IsShown = function() return true end, RequestRefresh = function() paneAsked = paneAsked + 1 end }
Profit:SetMethod("vendor")
check("picking one keeps it", Profit:GetMethod(), "vendor")
check("and the pane beside the profession window redraws", paneAsked, 1)
settings.profitBy, ns.CraftPanel, ns.Config.Set = nil, nil, nil

print("")
print("the choice kept in Settings")

check("nothing picked is the best way", Profit:GetMethod(), "best")
settings.profitBy = "vendor"
check("a pick is kept", Profit:GetMethod(), "vendor")
settings.profitBy = "nonsense"
check("anything else is the best way", Profit:GetMethod(), "best")

rig.enchanterSkill = 75
settings.profitBy = "best"
rig.printed = {}
rig.commands.why("Linen Belt")
check("/bts why follows it", Printed("disenchanting pays most"), true)
check("and lists every way", Printed("If vendored"), true)
settings.profitBy = nil

print("")
print("sold on the first listing, the deposit comes back")

settings.expectedRelists = 1
a = Profit:Analyse(RECIPE, nil, "auction")
check("no deposit is lost", a.deposit, 0)
check("but the one paid up front is known", a.depositHeld, 100)
check("so the listing pays 1s more", math.floor(a.profit * 100 + 0.5), -1395)
check("and a listing's net keeps it all", math.floor(Profit:NetFromListing(BELT, 84) * 10 + 0.5), 798)
rig.printed = {}
ns.Prices:Record(BELT, 200, 200, 4, time(), 200, nil)
settings.profitBy = "auction"
rig.commands.why("Linen Belt")
settings.profitBy = nil
check("/bts why says it comes back", Printed("back when it sells"), true)
settings.expectedRelists = 0
check("a saved 0 loses none either", Profit.LostListings(), 0)
settings.expectedRelists = 3
check("three listings lose two", Profit.LostListings(), 2)
settings.expectedRelists = 1

print("")
print("a slow seller is expected to lose one deposit")

local demand = { [BELT] = "low" }
ns.Demand = { Get = function(_, id) return demand[id] and { level = demand[id] } or nil end }
check("low demand loses one", Profit.LostListings(BELT), 1)
check("other items lose none", Profit.LostListings(LINEN), 0)
check("asked with no item, only the setting counts", Profit.LostListings(), 0)
a = Profit:Analyse(RECIPE, nil, "auction")
check("the craft pays the 1s deposit", a.deposit, 100)
check("a listing's net loses it too", math.floor(Profit:NetFromListing(BELT, 84) * 10 + 0.5), -202)
settings.expectedRelists = 3
check("a saved number above one still wins", Profit.LostListings(BELT), 2)
demand[BELT] = "some"
settings.expectedRelists = 1
check("some demand loses none", Profit.LostListings(BELT), 0)
ns.Demand = nil

print("")
print("a craft that stacks pays only its share of a deposit")

-- A player's report (2026-11-08): an oil that stacks to 20, from 2s of
-- materials, selling at 2s 60c, read as a 54c loss, since each craft was
-- charged the whole 1s least deposit. A stack pays one deposit.
settings.expectedRelists = 2
local whole = Profit:Analyse(RECIPE, nil, "auction")
check("sold one a listing, a craft pays the whole 1s", whole.deposit, 100)
local db = ns.db
ns.db = { deposits = { [BELT] = { unit = 3, quantity = 20 } } }
a = Profit:Analyse(RECIPE, nil, "auction")
check("listed 20 at a time, one craft pays 1s spread over 20", a.deposit, 5)
check("the deposit held up front is still the listing's 1s", a.depositHeld, 100)
check("and the profit is 95c better", math.floor((a.profit - whole.profit) * 100 + 0.5), 9500)
