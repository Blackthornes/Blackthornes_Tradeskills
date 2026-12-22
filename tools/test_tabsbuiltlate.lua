-- A tab is built the first time it is picked, not at login (UI:NeedTab,
-- 2026-12-21). Everything that opens a tab from elsewhere, or tells one
-- something while it was never opened, still has to work: each step below
-- starts from a fresh login in the whole addon.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")
local failures = 0
local function check(label, ok, note)
  if not ok then failures = failures + 1 end
  print(string.format("  %-4s  %s%s", ok and "ok" or "FAIL", label, (not ok and note) and ("  " .. tostring(note)) or ""))
end

local ALL = { "profit", "queue", "gather", "disenchanting", "levelup", "deals", "prices", "sales", "characters" }

local function Start()
  local db, items, slots = Full.Save({ recipes = 6, items = 40 })
  local game = Full.New({ db = db, items = items, slots = slots })
  local built = {}
  for key, tab in pairs(game.ns.UI.tabs) do
    local build = tab.build
    if build then
      tab.build = function(...) built[key] = (built[key] or 0) + 1 return build(...) end
    end
  end
  game:Login()
  return game, game.ns, built
end

local function Count(built)
  local n = 0
  for _, times in pairs(built) do n = n + times end
  return n
end

print("login")
local game, ns, built = Start()
check("no tab is built at login", Count(built) == 0, Count(built))
for _, key in ipairs(ALL) do
  check("the " .. key .. " tab has its frame", type(ns.UI.tabs[key].container) == "table")
end
ns.UI:Show()
game:Frames(60)
check("opening the window builds the one tab showing", Count(built) == 1, Count(built))
for _, key in ipairs(ALL) do
  ns.UI:SelectTab(key)
  game:Frames(60)
  ns.UI:SelectTab(key)
  check(key .. " is built once", built[key] == 1, built[key])
end
ns.UI:SelectTab("stats")
check("a tab that moved opens where it went", ns.UI.activeTab == "prices" and built.prices == 1)
check("no errors", #game.errors == 0, game.errors[1])

--- One step from a fresh login: no error, and the tab it opens is there.
local function Step(label, tab, fn)
  local game2, ns2, built2 = Start()
  local ok, err = pcall(fn, ns2, game2)
  game2:Frames(60)
  check(label, ok and #game2.errors == 0, err or game2.errors[1])
  if tab then
    check("  and its tab is up", ns2.UI.activeTab == tab and built2[tab] == 1, ns2.UI.activeTab)
  else
    check("  and builds nothing", Count(built2) == 0, Count(built2))
  end
end

print("opened from elsewhere")
Step("Stats on an item", "prices", function(n) n.StatsUI:ShowItem(1001) end)
Step("Price History on an item", "prices", function(n) n.PricesUI:ShowItem(1001) end)
Step("Recipes to Learn", "profit", function(n) n.ProfitTab.ShowRecipesToLearn("Tailoring") end)
Step("Show My Road", "levelup", function(n) n.LevelUpTab.ShowRoad(197) end)
Step("the mail report's See all visits", "sales", function(n)
  n.SalesTab.ShowVisits()
  n.UI:Show()
  n.UI:SelectTab("sales")
end)
Step("the bank view", "characters", function(n)
  n.UI:Show()
  n.UI:SelectTab("characters")
  n.CharactersTab.ShowView("bank")
end)
Step("the writs view", "deals", function(n)
  n.UI.DealsSetView("writs")
  n.UI:Show()
  n.UI:SelectTab("deals")
end)

print("told something while never opened")
Step("Per Day", nil, function(n) n.ProfitTab.SetPerDay(true) end)
Step("a craft queued", nil, function(n) n.Queue:Add(50001, 2) end)
Step("a scan done", nil, function(n) n.UI:OnScanComplete({ items = 5 }) end)
Step("recipes read, bags and auctions changed", nil, function(n)
  n.UI:OnRecipesUpdated()
  n.UI:OnInventoryUpdated()
  n.UI:OnAuctionsUpdated()
  n.UI:OnQueueMarksChanged()
  n.UI:RefreshActiveTab()
end)
Step("windows put back", nil, function(n) n.UI:ResetWindowPlaces() end)
Step("gold, item names and the auction house closing", nil, function(_, g)
  g.money = g.money + 500
  for _, event in ipairs({ "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "AUCTION_HOUSE_CLOSED", "UPDATE_FACTION" }) do
    g:Fire(event)
  end
  g:Fire("GET_ITEM_INFO_RECEIVED", 1001, true)
end)

print("the crates are still looked for")
local _, ns3 = Start()
local looked = 0
local find = ns3.MerchantsFavor.FindCrates
ns3.MerchantsFavor.FindCrates = function(...) looked = looked + 1 return find(...) end
ns3.MerchantsFavor:GetPlan(500)
check("a favor plan looks for them with the tab never opened", looked == 1 and ns3.MerchantsFavor.searched == true)

if failures > 0 then error(failures .. " failure(s)") end
