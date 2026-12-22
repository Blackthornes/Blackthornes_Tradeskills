-- What a vendor bought from you, counted for the Sales tab's Vendored rows.
--
-- The vendor's buyback list holds 12. Comparing it before and after missed
-- every sale of the same item once the list was full of it (12 of 36 counted
-- over three visits), and an item bought back stayed counted. So the bags
-- and the gold are read too. The whole addon runs here, with a vendor that
-- moves items, gold and its list the way the game does.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")
local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-62s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-62s %s", label, tostring(got)))
  end
end

local BRACERS, CLOTH, THREAD, JUNK = 2868, 2589, 2320, 7000

--- A game with a vendor in it. `order` is how the game's answers land.
local function NewGame(order)
  local db, items = Full.Save({ recipes = 1, items = 5 })
  items[BRACERS] = { name = "Patterned Bronze Bracers", quality = 1, vendor = 700 }
  items[CLOTH] = { name = "Linen Cloth", quality = 1, vendor = 13 }
  items[THREAD] = { name = "Coarse Thread", quality = 1, vendor = 2 }
  for i = 1, 30 do items[JUNK + i] = { name = "Junk " .. i, quality = 0, vendor = 10 + i } end
  local slots = {}
  local game = Full.New({ db = db, items = items, slots = slots })
  local V = { game = game, list = {}, order = order or { "MERCHANT_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_MONEY" } }
  game.env.GetNumBuybackItems = function() return #V.list end
  game.env.GetBuybackItemInfo = function(i)
    local b = V.list[i]
    if b.secret then return nil end
    return b.name, 1, b.price, b.n
  end
  game.env.C_MerchantFrame = { GetBuybackItemID = function(i) return V.list[i].id end }
  function V:Say(wait)
    for _, event in ipairs(self.order) do game:Fire(event) end
    if wait ~= false then game:Frames(60) end
  end
  function V:Bag(id, n)
    for slot = 1, 100 do
      if not slots[slot] then slots[slot] = { itemID = id, stackCount = n or 1 } return end
    end
  end
  function V:Drop(id, n)
    for slot = 1, 100 do
      if slots[slot] and slots[slot].itemID == id and slots[slot].stackCount == (n or 1) then
        slots[slot] = nil
        return
      end
    end
    error("not in the bags: " .. id)
  end
  --- Sell one stack, already in the bags or put there first.
  function V:Sell(id, n, wait)
    n = n or 1
    self:Bag(id, n)
    game:Fire("BAG_UPDATE_DELAYED")
    if wait ~= false then game:Frames(60) end
    self:SellHeld(id, n, wait)
  end
  function V:SellHeld(id, n, wait)
    n = n or 1
    self:Drop(id, n)
    local price = items[id].vendor * n
    self.list[#self.list + 1] = { id = id, name = "x", price = price, n = n }
    if #self.list > 12 then table.remove(self.list, 1) end
    game.money = game.money + price
    self:Say(wait)
  end
  function V:BuyBack(index)
    local b = table.remove(self.list, index)
    self:Bag(b.id, b.n)
    game.money = game.money - b.price
    self:Say()
  end
  function V:Open() game:Fire("MERCHANT_SHOW") game:Frames(60) end
  function V:Close(wait) game:Fire("MERCHANT_CLOSED") if wait ~= false then game:Frames(60) end end
  function V:Count()
    local s = game.ns.MethodProfit:Summary(0, math.huge).methods.vendored
    return s.n, s.income
  end
  game:Login()
  return V
end

local ORDERS = {
  { "MERCHANT_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_MONEY" },
  { "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "MERCHANT_UPDATE" },
  { "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "MERCHANT_UPDATE" },
}
for index, order in ipairs(ORDERS) do
  print("the game's answers in order " .. index)
  local V = NewGame(order)
  V:Open()
  for _ = 1, 20 do V:Sell(BRACERS) end
  local n, income = V:Count()
  check("20 of the same, one at a time", n, 20)
  check("and what they brought in", income, 14000)
  V:Close()
  for _ = 1, 2 do
    V:Open()
    for _ = 1, 12 do V:Sell(BRACERS) end
    V:Close()
  end
  check("12 more on each of two more visits", V:Count(), 44)
end

print("bought back")
local V = NewGame()
V:Open()
V:Sell(BRACERS)
V:BuyBack(1)
check("sold one and bought it back", V:Count(), 0)
check("nothing left written down", #V.game.ns.MethodProfit:GetLog().events, 0)
V:SellHeld(BRACERS)
check("and sold it again", V:Count(), 1)
for _ = 1, 14 do V:Sell(BRACERS) end
V:BuyBack(3)
local n, income = V:Count()
check("one bought back off a full list", n, 14)
check("its gold comes off too", income, 14 * 700)
V:Close()
V:Open()
V:BuyBack(1)
check("bought back on a later visit", V:Count(), 13)

print("a stack")
V = NewGame()
V:Open()
V:Sell(CLOTH, 20)
V:Sell(CLOTH, 5)
check("two stacks", V:Count(), 25)
V:BuyBack(1)
n, income = V:Count()
check("the bigger one bought back", n, 5)
check("its gold", income, 65)

print("a rush of sales")
V = NewGame()
for _ = 1, 30 do V:Bag(BRACERS) end
V:Open()
for _ = 1, 30 do V:SellHeld(BRACERS, 1, false) end
V.game:Frames(60)
check("30 of the same at once", V:Count(), 30)
V:Close()
V = NewGame()
for i = 1, 30 do V:Bag(JUNK + i) end
V:Open()
local worth = 0
for i = 1, 30 do V:SellHeld(JUNK + i, 1, false) worth = worth + 10 + i end
V.game:Frames(60)
n, income = V:Count()
check("30 different ones at once", n, 30)
check("each at its own price", income, worth)

print("the window shut right after a sale")
V = NewGame()
for _ = 1, 13 do V:Bag(BRACERS) end
V:Open()
for _ = 1, 12 do V:SellHeld(BRACERS) end
V:SellHeld(BRACERS, 1, false)
V:Close()
check("the last sale still counts", V:Count(), 13)
V = NewGame()
for _ = 1, 14 do V:Bag(BRACERS) end
V:Open()
for _ = 1, 13 do V:SellHeld(BRACERS) end
V:SellHeld(BRACERS, 1, false)
V:Close(false)
V:Open()
check("another vendor opened at once", V:Count(), 14)

print("not sales")
V = NewGame()
V:Bag(BRACERS) V:Bag(BRACERS) V:Bag(CLOTH, 20)
V:Open()
for _ = 1, 12 do V:Sell(BRACERS) end
local before = V:Count()
V:Drop(BRACERS)
V.game:Fire("BAG_UPDATE_DELAYED") V.game:Frames(60)
check("one thrown away", V:Count(), before)
V:Drop(CLOTH, 20)
V.game.money = V.game.money + 5
V.game:Fire("BAG_UPDATE_DELAYED") V.game:Fire("PLAYER_MONEY") V.game:Frames(60)
check("one used up, with less gold in than a vendor pays", V:Count(), before)
V:Bag(THREAD, 5)
V.game.money = V.game.money - 5000
V:Say()
check("thread bought from the vendor", V:Count(), before)
V:Sell(CLOTH, 1)
check("an older sale falling off the list is still a sale", V:Count(), before + 1)
V.game.money = V.game.money - 5000
V.game:Fire("PLAYER_MONEY") V.game:Frames(60)
check("gold spent on repairs takes nothing off", V:Count(), before + 1)

print("the vendor gone without MERCHANT_CLOSED")
V = NewGame()
V:Open()
for _ = 1, 12 do V:Sell(BRACERS) end
V.game:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 17) V.game:Frames(60)
V:Sell(BRACERS)
check("another window shutting ends nothing", V:Count(), 13)
V.game:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 5) V.game:Frames(60)
V:Bag(CLOTH, 10)
V.game:Fire("BAG_UPDATE_DELAYED") V.game:Frames(60)
V:Drop(CLOTH, 10)
V.game.money = V.game.money + 50000
V.game:Fire("BAG_UPDATE_DELAYED") V.game:Fire("PLAYER_MONEY") V.game:Frames(60)
check("cloth handed in for gold afterwards is no sale", V:Count(), 13)

print("a list that can't be read")
V = NewGame()
V:Open()
V:Sell(BRACERS) V:Sell(CLOTH, 5)
V.list[1].secret = true
V.game.money = V.game.money - 700
V:Say()
check("an entry gone unreadable is not a buy back", V:Count(), 6)
V.list[1].secret = nil
V:Say()
check("and is not a new sale when it reads again", V:Count(), 6)

check("no errors", #(V.game.errors or {}), 0)
if failures > 0 then error(failures .. " failure(s)") end
