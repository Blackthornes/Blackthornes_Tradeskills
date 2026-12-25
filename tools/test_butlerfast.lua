-- Less work behind Butler's questions (2026-12-25), with the real Butler,
-- Profit and Cost. What must hold:
--   1. NetAfterRisk is what it was: NetFromListing, less one deposit when
--      that counts none, and it asks how the item sells once.
--   2. Analyse with a `sale` gives the same ways, pick and cost as without,
--      and reads no stock, skill-up or craft time.
--   3. A craft analysed is costed once, not again for the undercut check.
--   4. A run of CraftFor calls prices a shared material once, and again
--      after a price, a setting or the frame moves.
--   5. belowCost works out no price while neither guard is on, and does the
--      moment one is.
--   6. The enchants to level with are costed only once a green asks.
--   7. Jobs settles who may mail a crafter once, however many materials
--      are short, and follows a record or the queue at once.

local saved = { GetTime = GetTime, C_Item = C_Item, time = time }
local now = 100
GetTime = function() return now end
time = time or os.time
C_Item = nil

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterCommand, ns.RegisterEvent = function() end, function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

local ME, ALT, CRAFTER = "Player-1-1", "Player-1-2", "Player-1-3"
local function Record(name, more)
  local r = { name = name, realm = "R", faction = "Alliance", class = "Mage", professions = {}, recipes = {} }
  for k, v in pairs(more or {}) do r[k] = v end
  return r
end
ns.db = { characters = {
  [ME] = Record("Mia", { professions = { { name = "Enchanting", skillLevel = 50 } } }),
  [ALT] = Record("Ana"), [CRAFTER] = Record("Bo") }, deposits = {} }

local settings = { auctionCut = 0.05, valueOwnedMaterials = true, undercutCopper = 100, minProfit = 0,
  allowPostingAtALoss = true, expectedRelists = 1 }
ns.Config = { changes = 0, GetCharacterKey = function() return ME end,
  Get = function(_, key) return settings[key] end }
local function Set(key, value) settings[key] = value ns.Config.changes = ns.Config.changes + 1 end

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Core/Characters.lua"))("Blackthornes_TS", ns)
ns.Util.IsBoundOnPickup = function() return false end
ns.Util.GetVendorSellPrice = function(itemID) return itemID == 500 and 90000 or nil end
ns.Util.GetMaxStackSize = function() return 1 end
ns.Util.ItemAuctionPrice = function(price) return math.floor(price / 100) * 100 end

-- Silk (1) goes into every craft; 300, 400 and 500 are what they make.
local SILK, THREAD, DUST = 1, 2, 3
local recipes = {
  [30] = { name = "Robe", outputItemID = 300, reagents = { { itemID = SILK, quantity = 4 }, { itemID = THREAD, quantity = 1 } } },
  [40] = { name = "Belt", outputItemID = 400, reagents = { { itemID = SILK, quantity = 2 }, { itemID = DUST, quantity = 1 } } },
  [50] = { name = "Cloak", outputItemID = 500, reagents = { { itemID = SILK, quantity = 1 }, { itemID = THREAD, quantity = 2 } } },
  [60] = { name = "Enchant Bracer", skillLineID = 333, reagents = { { itemID = DUST, quantity = 1 } } },
}
ns.Recipes = {
  SKILL_LINE_PROFESSIONS = { [333] = "Enchanting" },
  GetAll = function() return recipes end,
  Get = function(_, id) return recipes[id] end,
  GetAny = function(_, id) return recipes[id], ME end,
  GetCharacterName = function(_, key) return ns.db.characters[key] and ns.db.characters[key].name end,
}
ns.RecipeBook = { Get = function(_, id) return id == 60 and { yellow = 60 } or nil end, IsCrafted = function() return false end }

local prices = { [SILK] = 1000, [THREAD] = 200, [DUST] = 500, [300] = 20000, [400] = 9000, [500] = 30000, [900] = 5000 }
local asked = {}
ns.Prices = { changes = 0,
  GetValue = function(_, id) asked[id] = (asked[id] or 0) + 1 return prices[id] end,
  GetScanValue = function(_, id) return prices[id] end,
  Get = function(_, id) return prices[id] and { min = prices[id] } end,
  GetConfidence = function() return 1 end, GetSalesPerDay = function() return nil end,
  IsStale = function() return false end, GetAge = function() return 0 end,
  IsCredible = function() return true end, HoldsLowest = function() return false end,
}
ns.Vendor = { GetUnitPrice = function() return nil end }
ns.Scanner = { GetCommodityStatus = function() return false end, IsCommodity = function() return false end }
local level, demanded = "some", 0
ns.Demand = { Get = function() demanded = demanded + 1 return { level = level } end }
local stock, skills, timed, priced = 0, 0, 0, 0
ns.Auctions = { GetRoom = function() stock = stock + 1 return nil, 0, 0, 0, nil, 0 end }
ns.CraftTime = { ForCost = function() timed = timed + 1 return {} end, PerHour = function() end, GetCast = function() end }
ns.Inventory = { changes = 0, GetBagCount = function() return 12 end, GetBankCount = function() return 0 end,
  GetOwnedCount = function() return 0 end, GetCharacterBagCount = function() return 12 end }
ns.Posting = {
  GetCachedUnitDeposit = function() return 40 end,
  GetPostPrice = function() priced = priced + 1 return 700 end,
  BelowCost = function(_, _, price) if settings.allowPostingAtALoss ~= true and price < 1500 then return 1500 end end,
  BelowCraftedCost = function(_, _, price) if settings.neverBelowCraftedCost == true and price < 1200 then return 1200 end end,
}
local quality = { [900] = 2 }
ns.Disenchant = {
  GetItemFacts = function(_, id) return { quality = quality[id] or 1 } end,
  IsDisenchantable = function(_, id) return id == 900 or id == 400 end,
  GetValue = function(_, id) return id == 400 and 15000 or 100, nil, nil end,
  AnyEnchanter = function() return true end,
  IsMaterial = function(_, id) return id == DUST end,
  GetOutcomes = function() return { { itemID = DUST, chance = 0.75, average = 1.5 } } end,
}
local queue = {}
local mayMail = 0
ns.Queue = { version = 0, GetAll = function() return queue end,
  GetCrafter = function(_, entry) return entry.crafter end,
  GetRecipients = function() return {} end, HeldBy = function() return 0 end,
  CanMail = function(_, a, b) mayMail = mayMail + 1 return a == b or (ns.db.characters[a] or {}).faction == (ns.db.characters[b] or {}).faction end }
ns.QueueMail = { GetDeliveries = function() return {} end, IsPlaying = function(_, key) return key == ME end,
  GetOwedBy = function() return {} end }
ns.Disenchanter = { Knows = function() return true end }

for _, file in ipairs({ "Logic/SkillUp.lua", "Logic/Cost.lua", "Logic/Profit.lua", "Logic/Butler.lua" }) do
  assert(loadfile(lfs_cwd .. "/" .. file))("Blackthornes_TS", ns)
end
ns.SkillUp.GetForRecipe = function() skills = skills + 1 return nil end
ns.Cost:InvalidateIndex()
local Butler, Profit, Cost = ns.Butler, ns.Profit, ns.Cost

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-58s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-58s %s", label, tostring(got)))
  end
end

print("\nwhat a listing is worth")
for _, case in ipairs({ { 1, "some" }, { 1, "low" }, { 3, "some" } }) do
  settings.expectedRelists, level = case[1], case[2]
  local want = Profit:NetFromListing(300, 12345)
  if Profit.LostListings(300) < 1 then want = want - Profit.LostDepositEach(300) end
  demanded = 0
  check(("%d listings, sells %s: the same"):format(case[1], case[2]), Profit:NetAfterRisk(300, 12345), want)
  check("asks how it sells at most once", demanded <= 1, true)
end
settings.expectedRelists, level = 1, "some"

print("\nthe money alone")
local costed = 0
local GetCraftCost = Cost.GetCraftCost
Cost.GetCraftCost = function(self, id, depth, ...)
  if (depth or 0) == 0 then costed = costed + 1 end
  return GetCraftCost(self, id, depth, ...)
end
local seen = {}
for _, id in ipairs({ 30, 40, 50 }) do
  costed = 0
  local whole = Profit:Analyse(id, ME, "best")
  check(recipes[id].name .. " is costed once", costed, 1)
  stock, skills, timed, costed = 0, 0, 0, 0
  local short = Profit:Analyse(id, ME, "best", nil, { cost = whole.cost })
  check("  not again when the cost is handed over", costed, 0)
  check("  the same way to sell it", short.via, whole.via)
  check("  priced as well", short.priceable, whole.priceable)
  check("  the same profit", short.profit, whole.profit)
  for way, sum in pairs(whole.ways) do
    for key, value in pairs(sum) do check(("  %s %s"):format(way, key), short.ways[way][key], value) end
  end
  seen[whole.via] = true
  check("  no stock, skill-up or craft time read", stock + skills + timed, 0)
end
check("all three ways were tried", seen.auction and seen.vendor and seen.disenchant, true)

print("\na run of questions in one frame")
local function Run() return Butler:CraftFor(SILK, 12), Butler:CraftFor(THREAD, 12), Butler:CraftFor(DUST, 12) end
Butler:Forget() asked = {}
local silk = Run()
check("an answer", silk ~= nil, true)
check("silk is in three crafts, priced once", asked[SILK], 1)
local function Fresh(why, change)
  Butler:Forget() Run() asked = {}
  change()
  Butler:CraftFor(DUST, 11)
  check("priced again after " .. why, asked[SILK], 1)
end
Fresh("a price moves", function() ns.Prices.changes = ns.Prices.changes + 1 end)
Fresh("a setting moves", function() Set("minProfit", 5) end)
Fresh("the next frame", function() now = now + 0.02 end)
Butler:Forget()
local before = Butler:CraftFor(DUST, 12).perItem
prices[SILK] = 100 ns.Prices.changes = ns.Prices.changes + 1
check("and the new price is in the answer", Butler:CraftFor(DUST, 13).perItem - before, 1800)
Set("valueOwnedMaterials", false)
Butler:Forget()
check("with own materials not charged it still answers", Butler:CraftFor(SILK, 12) ~= nil, true)
Set("valueOwnedMaterials", true)

print("\nheld back for its cost")
priced = 0
check("nothing held back as it comes", Butler:Advise(300).belowCost, nil)
check("so no price is worked out for it", priced, 0)
settings.allowPostingAtALoss = false
check("selling at a loss turned off", Butler:Advise(300).belowCost, 1500)
settings.allowPostingAtALoss, settings.neverBelowCraftedCost = true, true
check("never below what I paid turned on", Butler:Advise(300).belowCost, 1200)
settings.neverBelowCraftedCost = nil

print("\nenchants to level with")
Butler:Forget() costed = 0
check("a white item has none", Butler:Advise(300).forEnchanting, nil)
check("and nothing is costed for it", costed, 0)
check("a green names the dust", (Butler:Advise(900).forEnchanting or {}).material, DUST)
Butler:Advise(900)
check("costed once for every green", costed, 1)

print("\njobs")
ns.db.characters[ALT].inventory = { [SILK] = 50, [THREAD] = 3 }
queue[1] = { recipeID = 30, quantity = 1, crafter = CRAFTER, owner = CRAFTER }
local function Letter()
  for _, job in ipairs(Butler:Jobs()) do
    for _, step in ipairs(job.steps) do if step.kind == "mail" and step.forCraft and step.items[1].itemID == SILK then return job.name, step end end
  end
end
local who, step = Letter()
-- Bags read live: the character playing carries 12 of everything.
check("who holds the most mails it", who, "Ana")
check("as many as are short", step and step.items[1].count, 4)
mayMail = 0
Butler:Jobs()
local two = mayMail
for i = 11, 30 do recipes[30].reagents[#recipes[30].reagents + 1] = { itemID = i, quantity = 20 } end
mayMail = 0
Butler:Jobs()
check("20 more materials short: only a letter each is asked for", mayMail - two <= 20, true)
for i = 1, 20 do table.remove(recipes[30].reagents) end
ns.db.characters[ALT].faction = "Horde"
check("changed sides: the next look says so", (Letter()), "Mia")
ns.db.characters[ALT].faction = "Alliance"
ns.db.characters[ALT].inventory[SILK] = 5
check("used up: the next look says so", (Letter()), "Mia")
local function Clear(name) for _, job in ipairs(Butler:Jobs()) do if job.name == name then return job.canClear end end end
check("the crafter has a craft to clear", Clear("Bo"), true)
check("one only mailing for it has none", Clear("Mia"), false)
ns.QueueMail.GetOwedBy = function(_, key) return key == ME and { [ALT] = { [5] = 1 } } or {} end
check("until it owes a craft", Clear("Mia"), true)

for key, value in pairs(saved) do _G[key] = value end
if saved.C_Item == nil then C_Item = nil end
if saved.GetTime == nil then GetTime = nil end

print("")
if failures > 0 then error(string.format("%d check(s) failed", failures)) end
print("  all checks passed")
print("")
