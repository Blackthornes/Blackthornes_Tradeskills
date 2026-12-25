-- The Recipe Book costs a craft with owned materials charged, whatever the
-- setting says. That costing must not stand in for the player's own when the
-- undercut is checked against the least profit (2026-12-25).
local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")
local guid = "Player-1-00000001"
local db, items, slots = Full.Save({ recipes = 3, items = 300 })
for i = 1, 3 do db.characters[guid].recipes[50000 + i].reagents = { { itemID = 1010, quantity = 1 } } end
local game = Full.New({ db = db, items = items, slots = slots })
local ns = game.ns
game:Login()

local failures = 0
local function check(what, got, want)
    if got ~= want then
        failures = failures + 1
        print("  FAIL  " .. what .. ": " .. tostring(got) .. ", not " .. tostring(want))
    end
end

local bags = ns.Inventory.GetBagCount
ns.Inventory.GetBagCount = function(self, id, ...) if id == 1010 then return 50 end return bags(self, id, ...) end
ns.Scanner.GetCommodityStatus = function() return false end
ns.Prices:SetMine(1010, 500000, "use")
ns.Config:Set("undercutCopper", 1)

local recipe = ns.Recipes:Get(50001)
local made = recipe.outputItemID
ns.Prices:Record(made, 30000, 30000, 5, nil, 30000)

for _, charged in ipairs({ true, false }) do
    ns.Config:Set("valueOwnedMaterials", charged)
    local book = ns.Cost:GetCraftCost(50001, nil, nil, { valueOwned = true, recipe = recipe })
    local own, how = ns.Profit:ChooseRivalPostPrice(made)
    local with, withHow = ns.Profit:ChooseRivalPostPrice(made, book)
    check("owned charged " .. tostring(charged) .. ": the same price", with, own)
    check("and the same way", withHow, how)
end
check("owned free: the undercut pays", select(2, ns.Profit:ChooseRivalPostPrice(made)), "undercut")
check("a plain costing is not apart", ns.Cost:GetCraftCost(50001).apart, nil)

if failures > 0 then error(failures .. " check(s) failed") end
print("  all checks passed")
