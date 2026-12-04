-- The daily price list (the Blackthornes Prices addon), asked last
-- (the owner said build it, 2026-12-03).
--
-- What must hold:
--   1. Without the Prices addon nothing changes.
--   2. Prices:GetValue asks the list only when nothing else had a price;
--      your own scan always wins, and "rival" never asks.
--   3. A Prices addon that raises, or hands back a non-number, is no price.
--   4. Week Average needs 7 days, Month Average and Trend 30; Trend, Sold a
--      Day and Sells In go once the list is over 3 days old.
--   5. The tooltip fills Auction Value, Lowest Posting, Sold a Day and
--      Listed Now from the list with "(daily prices)", and adds Week
--      Average, Month Average, Trend (30 Days) and Sells In.
--   6. The Sell row's last line: "Price up 11% this week.", down, steady
--      under 10%, "Sells in about 5 days.", and nothing when nothing is
--      known.

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-56s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-56s %s", label, tostring(got)))
  end
end

local DAY, HOUR = 86400, 3600
local NOW = 20000 * DAY
local saved = { time = time, GetTime = GetTime, BlackthornesPrices = rawget(_G, "BlackthornesPrices"),
  C_Item = rawget(_G, "C_Item"), IsShiftKeyDown = rawget(_G, "IsShiftKeyDown") }
time = function() return NOW end
local clock = 100
GetTime = function() return clock end

local RUNEBAG, MOONCLOTH, FROSTOIL, UNKNOWN, MINE = 14046, 14342, 3829, 4242, 2589

-- The Prices addon as Core.lua answers: market, cheapest, quantity, at and
-- week, month, sold a day, days, at.
local LIST = {
  [RUNEBAG]   = { 64015, 63800, 212, NOW - 5 * HOUR, 65280, 58710, 40, 30 },
  [MOONCLOTH] = { 30000, 29000, 10, NOW - 5 * HOUR, 30500, 30000, 10, 30 },
  [FROSTOIL]  = { 5000, 4800, 30, NOW - 5 * HOUR, nil, nil, 10, 5 },
  [MINE]      = { 999, 999, 9, NOW - 5 * HOUR, 1000, 1000, 1, 30 },
}
local asked = 0
local function Install()
  _G.BlackthornesPrices = {
    Get = function(_, id)
      asked = asked + 1
      local r = LIST[id]
      if not r then return nil end
      return r[1], r[2], r[3], r[4]
    end,
    Trends = function(_, id)
      local r = LIST[id]
      if not r then return nil end
      return r[5], r[6], r[7], r[8], r[4]
    end,
  }
end

local ns = {}
ns.L = setmetatable({ Format = string.format }, { __index = function(_, k) return k end })
ns.COLORS = setmetatable({ profit = "ff00ff00", warn = "ffffff00" }, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Util = {
  Clamp = function(v, l, h) return math.max(l, math.min(h, v)) end,
  Count = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end,
  FormatMoney = function(c) return ("<%d>"):format(c) end,
  FormatAge = function() return "" end,
  FormatAgeAgo = function(s) return ("%dh ago"):format(math.floor(s / 3600)) end,
  HasFunction = function(path) return path == "C_Item.GetItemInfo" end,
  GetItemLabel = function(i) return "item" .. tostring(i) end,
}
local priceTable = {}
local settings = {}
ns.Config = { Get = function(_, key) return settings[key] end, GetPriceTable = function() return priceTable end }
ns.db = {}

assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/DailyPrices.lua"))("Blackthornes_TS", ns)
local Prices, DP = ns.Prices, ns.DailyPrices

--------------------------------------------------------------------------------
print("\nwithout the Prices addon")
--------------------------------------------------------------------------------
_G.BlackthornesPrices = nil
check("not loaded", DP:Loaded(), false)
check("no price", Prices:GetValue(RUNEBAG), nil)
check("no info", DP:Info(RUNEBAG), nil)

--------------------------------------------------------------------------------
print("\nasked last")
--------------------------------------------------------------------------------
Install()
DP:Forget()
check("an item nobody priced takes the list's", Prices:GetValue(RUNEBAG), 64015)
check("lowest is the list's cheapest", Prices:GetValue(RUNEBAG, "min"), 63800)
local before = asked
check("rival never asks", Prices:GetValue(RUNEBAG, "rival"), nil)
check("rival asked nothing", asked, before)
priceTable[MINE] = { market = 2000, min = 1900, seen = NOW - HOUR }
check("your own scan wins", Prices:GetValue(MINE), 2000)
check("not on the list: nothing", Prices:GetValue(UNKNOWN), nil)
before = asked
Prices:GetValue(RUNEBAG)
check("kept for a while, not asked again", asked, before)

_G.BlackthornesPrices = { Get = function() error("broken") end }
DP:Forget()
check("a Prices addon that raises is no price", Prices:GetValue(RUNEBAG), nil)
_G.BlackthornesPrices = { Get = function() return "lots" end }
DP:Forget()
check("a non-number is no price", Prices:GetValue(RUNEBAG), nil)
Install()
DP:Forget()

--------------------------------------------------------------------------------
print("\nwhat can be trusted")
--------------------------------------------------------------------------------
local info = DP:Info(RUNEBAG)
check("week with 30 days", DP.Week(info), 65280)
check("month with 30 days", DP.Month(info), 58710)
check("trend is the week against the month", math.floor(DP.Trend(info) * 100 + 0.5), 11)
check("sold a day", DP.SoldPerDay(info), 40)
check("sells in: 212 at 40 a day", DP.SellsIn(info.quantity, DP.SoldPerDay(info)), 5)
check("sells in at least a day", DP.SellsIn(3, 40), 1)
check("nothing sells: no sells in", DP.SellsIn(10, 0), nil)

local young = DP:Info(FROSTOIL)
check("5 days: no week", DP.Week(young), nil)
check("5 days: no month", DP.Month(young), nil)
check("5 days: no trend", DP.Trend(young), nil)

LIST[RUNEBAG][4] = NOW - 4 * DAY
DP:Forget()
local old = DP:Info(RUNEBAG)
check("old: not fresh", DP.Fresh(old), false)
check("old: no trend", DP.Trend(old), nil)
check("old: no sold a day", DP.SoldPerDay(old), nil)
check("old: week and month still show", DP.Week(old) ~= nil and DP.Month(old) ~= nil, true)
LIST[RUNEBAG][4] = NOW - 5 * HOUR
DP:Forget()

--------------------------------------------------------------------------------
print("\nthe tooltip")
--------------------------------------------------------------------------------
C_Item = { GetItemInfo = function(id)
  return "item", nil, 2, nil, nil, nil, nil, nil, nil, nil, nil, 7, nil, 0
end }
IsShiftKeyDown = function() return false end
local ItemTooltip
do
  local realNew = ns.NewModule
  ns.NewModule = function(name) local m = realNew(name); ItemTooltip = m; return m end
  assert(loadfile(lfs_cwd .. "/UI/ItemTooltip.lua"))("Blackthornes_TS", ns)
  ns.NewModule = realNew
end
ItemTooltip.fired, ItemTooltip.counts, ItemTooltip.seen = {}, {}, 0

local function Lines(id)
  ItemTooltip:ForgetLines()
  local byLabel = {}
  for _, l in ipairs(ItemTooltip:LinesFor(id, nil)) do
    byLabel[(l[1]:gsub("^%s+", ""))] = l
  end
  return byLabel
end

local l = Lines(RUNEBAG)
check("auction value from the list, tagged", l["Auction value"] and l["Auction value"][2], "<64015> (daily prices)")
check("lowest posting, tagged", l["Lowest posting"] and l["Lowest posting"][2], "<63800> (daily prices)")
check("week average", l["Week average"] and l["Week average"][2], "<65280>")
check("month average", l["Month average"] and l["Month average"][2], "<58710>")
local trend = l["Trend (30 days)"]
check("trend up 11%", trend and trend[2]:match("up 11%%$") ~= nil, true)
check("with an up mark", trend and trend[2]:find("Arrow%-Up") ~= nil, true)
check("in green", trend and trend.color, "profit")
check("sold a day, tagged", l["Sold a day"] and l["Sold a day"][2], "about 40 (daily prices)")
check("listed now, tagged with when", l["Listed now"] and l["Listed now"][2], "212 (daily prices, 5h ago)")
check("sells in", l["Sells in"] and l["Sells in"][2], "about 5 days")

LIST[RUNEBAG][6] = 75000          -- the month higher than the week
DP:Forget()
l = Lines(RUNEBAG)
trend = l["Trend (30 days)"]
check("trend down, in warn", trend and trend.color, "warn")
check("down 13%", trend and trend[2]:match("down 13%%$") ~= nil, true)
LIST[RUNEBAG][6] = 58710

LIST[RUNEBAG][4] = NOW - 4 * DAY
DP:Forget()
l = Lines(RUNEBAG)
check("old: the value says how old", l["Auction value"] and l["Auction value"][2], "<64015> (daily prices, 4 days old)")
check("old: no trend", l["Trend (30 days)"], nil)
check("old: no sold a day", l["Sold a day"], nil)
check("old: no sells in", l["Sells in"], nil)
check("old: month still shows", l["Month average"] ~= nil, true)
LIST[RUNEBAG][4] = NOW - 5 * HOUR
DP:Forget()

l = Lines(FROSTOIL)
check("5 days: no week line", l["Week average"], nil)
check("5 days: no month line", l["Month average"], nil)
check("5 days: no trend line", l["Trend (30 days)"], nil)

l = Lines(MINE)
check("your own scan: no tag on the value", l["Auction value"] and l["Auction value"][2], "<2000>")

_G.BlackthornesPrices = nil
DP:Forget()
l = Lines(RUNEBAG)
check("no Prices addon: no week line", l["Week average"], nil)
check("no Prices addon: no sells in", l["Sells in"], nil)
Install()
DP:Forget()

--------------------------------------------------------------------------------
print("\nthe Sell row")
--------------------------------------------------------------------------------
-- PostPanel.OutlookText alone: the rest of the drawer needs a game.
local outlook = assert(loadfile(lfs_cwd .. "/UI/PostPanel.lua"))
local PP
do
  local stubs = setmetatable({}, { __index = function() return function() return {} end end })
  ns.Theme = ns.Theme or stubs
  ns.Widgets = ns.Widgets or stubs
  local realNew = ns.NewModule
  ns.NewModule = function(name) local m = realNew(name); if name == "PostPanel" then PP = m end; return m end
  local ok, err = pcall(outlook, "Blackthornes_TS", ns)
  ns.NewModule = realNew
  if not ok then print("  (PostPanel load: " .. tostring(err) .. ")") end
end
ns.ItemTooltip = ItemTooltip
local function Plain(text) return text and (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")) end

check("up: green with its mark", PP and PP.OutlookText(RUNEBAG):find("ff00ff00", 1, true) ~= nil, true)
check("up and sells in", PP and Plain(PP.OutlookText(RUNEBAG)), "Price up 11% this week.   Sells in about 5 days.")
check("steady under 10%", PP and Plain(PP.OutlookText(MOONCLOTH)), "Price steady.   Sells in about 1 day.")
check("no trend yet: sells in only", PP and Plain(PP.OutlookText(FROSTOIL)), "Sells in about 3 days.")
check("nothing known: no line", PP and PP.OutlookText(UNKNOWN), nil)
LIST[RUNEBAG][6] = 80000
DP:Forget()
check("down: in warn", PP and PP.OutlookText(RUNEBAG):find("ffffff00", 1, true) ~= nil, true)
check("down words", PP and Plain(PP.OutlookText(RUNEBAG)), "Price down 18% this week.   Sells in about 5 days.")
LIST[RUNEBAG][6] = 58710

--------------------------------------------------------------------------------
print("\nsells in never mixes your auction house with the whole region")
--------------------------------------------------------------------------------
-- Listed Now from your own scan is one auction house; the list's Sold a Day
-- is the whole region. Dividing one by the other said about 2 days for
-- what takes 15 (found 2026-12-04). Sells In pairs two numbers from the
-- same place, or says nothing.
local BOLT, SILK = 2996, 4306
LIST[BOLT] = { 100, 90, 3000, NOW - 5 * HOUR, 100, 100, 200, 30 }
priceTable[BOLT] = { market = 100, min = 90, seen = NOW - HOUR, quantity = 300 }
DP:Forget()
local _, boltDays = DP:Outlook(BOLT)
check("Sell row: the list's count with the list's sales", boltDays, 15)
l = Lines(BOLT)
check("tooltip: listed now is still your scan's", l["Listed now"] and l["Listed now"][2]:match("^300") ~= nil, true)
check("tooltip: sells in from the list's own pair", l["Sells in"] and l["Sells in"][2], "about 15 days")

-- Your scans know what sells a day but not how many are up: the list's
-- count is the whole region's, so it goes with the list's own sales (5000
-- at 400 a day), never with yours (5000 at 4 a day, 1250 days).
LIST[SILK] = { 100, 90, 5000, NOW - 5 * HOUR, 100, 100, 400, 30 }
priceTable[SILK] = { market = 100, min = 90, seen = NOW - HOUR }
local realSold = Prices.GetUnitsSoldPerDay
Prices.GetUnitsSoldPerDay = function(self, id)
  if id == SILK then return 4 end
  return realSold(self, id)
end
DP:Forget()
local _, silkDays = DP:Outlook(SILK)
check("Sell row: the region's count with the region's sales", silkDays, 13)
l = Lines(SILK)
check("tooltip: your sold a day still shows", l["Sold a day"] and l["Sold a day"][2], "about 4 (from your scans)")
check("tooltip: sells in from the list's own pair", l["Sells in"] and l["Sells in"][2], "about 13 days")
-- The list doesn't know what sells a day: nothing to pair its count with.
LIST[SILK][7] = nil
DP:Forget()
_, silkDays = DP:Outlook(SILK)
check("Sell row: your sales with the region's count says nothing", silkDays, nil)
l = Lines(SILK)
check("tooltip: no sells in from mixed numbers", l["Sells in"], nil)
LIST[SILK][7] = 400

-- Both yours: as before.
priceTable[SILK].quantity = 40
DP:Forget()
_, silkDays = DP:Outlook(SILK)
check("Sell row: both yours", silkDays, 10)
l = Lines(SILK)
check("tooltip: both yours", l["Sells in"] and l["Sells in"][2], "about 10 days")
Prices.GetUnitsSoldPerDay = realSold
priceTable[BOLT], priceTable[SILK], LIST[BOLT], LIST[SILK] = nil, nil, nil, nil

time, GetTime = saved.time, saved.GetTime
_G.BlackthornesPrices, C_Item, IsShiftKeyDown = saved.BlackthornesPrices, saved.C_Item, saved.IsShiftKeyDown
if failures > 0 then error(("%d check(s) failed"):format(failures)) end
print("\ntest_dailyprices: ok")
