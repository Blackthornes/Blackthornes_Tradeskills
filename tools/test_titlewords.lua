-- Headings and tab words in the glass look: Title Case in every language
-- where the glass look is on, and the words as before in every other look
-- (Util.Titled, Util.Heading in Core/Util.lua; ns.TitleWords per Locale file).

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-52s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-52s %s", label, tostring(got)))
  end
end

--- Locale files and Util as the TOC loads them, on a client in `locale`,
--- with the glass look on or off.
local function Load(locale, glass)
  _G.GetLocale = function() return locale end
  local ns = {}
  assert(loadfile(lfs_cwd .. "/Locale/Locale.lua"))("Blackthornes_TS", ns)
  for _, file in ipairs({ "deDE", "zhCN", "frFR", "esES", "ruRU" }) do
    assert(loadfile(lfs_cwd .. "/Locale/" .. file .. ".lua"))("Blackthornes_TS", ns)
  end
  assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
  ns.GlassLook = { On = function() return glass end }
  return ns
end

-- English, glass on.
local ns = Load("enUS", true)
local L, U = ns.L, ns.Util
check("a heading in Title Case", U.Titled(L["AGE"]), "Age")
check("two words", U.Titled(L["LAST SOLD"]), "Last Sold")
check("the AH stays capitals", U.Titled(L["ON AH"]), "On AH")
check("a Sales view", U.Titled(L["Profit by method"]), "Profit by Method")
check("a Sales view with In", U.Titled(L["Gold in and out"]), "Gold In and Out")
check("7d in full", U.Titled(L["7d"]), "7 Days")
check("3m in full", U.Titled(L["3m"]), "3 Months")
check("a word not on the list stays", U.Titled("Queue All"), "Queue All")
check("a chart heading", U.Heading(L["Total gold"]), "Total Gold")

-- English, glass off: every word as before.
ns = Load("enUS", false)
L, U = ns.L, ns.Util
check("off: heading stays capitals", U.Titled(L["AGE"]), "AGE")
check("off: 7d stays", U.Titled(L["7d"]), "7d")
check("off: Sales view stays", U.Titled(L["Recent sales"]), "Recent sales")
check("off: chart heading in capitals", U.Heading(L["Total gold"]), "TOTAL GOLD")

-- Other languages, glass on.
ns = Load("deDE", true)
check("Deutsch heading", ns.Util.Titled(ns.L["AGE"]), "Alter")
check("Deutsch two words", ns.Util.Titled(ns.L["PER REP"]), "Pro Ruf")
check("Deutsch 7d in full", ns.Util.Titled(ns.L["7d"]), "7 Tage")
check("Deutsch tab word keeps its own", ns.Util.Titled(ns.L["Recent sales"]), ns.L["Recent sales"])
check("Deutsch chart heading keeps its own", ns.Util.Heading(ns.L["Total gold"]), ns.L["Total gold"])
ns = Load("ruRU", true)
check("Russian heading", ns.Util.Titled(ns.L["AGE"]), "Возраст")
check("Russian 3m in full", ns.Util.Titled(ns.L["3m"]), "3 месяца")
ns = Load("frFR", true)
check("French keeps HV in capitals", ns.Util.Titled(ns.L["ON AH"]), "À l'HV")
ns = Load("zhCN", true)
check("Chinese heading stays", ns.Util.Titled(ns.L["AGE"]), ns.L["AGE"])
check("Chinese 30d", ns.Util.Titled(ns.L["30d"]), "30天")

-- Every language with a word table covers every capital heading the English
-- table has, so no column reads in Title Case beside one in capitals.
for _, locale in ipairs({ "deDE", "frFR", "esES", "ruRU" }) do
  local here = Load(locale, true)
  local missing = {}
  for _, key in ipairs({ "AGE", "COST", "PROFIT", "SELLS", "MARGIN", "MAKE", "DEMAND", "STOCK", "CRAFT", "7 DAYS", "VIA",
      "ITEM", "HAVE", "NEED", "MATERIAL", "RECIPE", "WHEN", "CHARACTER", "TOTAL", "7d", "30d", "3m" }) do
    if not (here.TitleWords and here.TitleWords[key]) then missing[#missing + 1] = key end
  end
  check(locale .. " has every heading word", table.concat(missing, ", "), "")
end

-- Money: coin pictures in the glass look, coin letters in every other look,
-- and letters always for plain text.
ns = Load("enUS", true)
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.GlassLook.Coin = function(kind) return "|Tcoin_" .. kind .. "|t" end
local money = ns.Util.FormatMoney(12345)
check("glass: gold is a picture", money:find("|Tcoin_gold|t", 1, true) ~= nil, true)
check("glass: plain text keeps letters", ns.Util.FormatMoney(12345, { noColor = true }):find("coin_", 1, true), nil)
ns = Load("enUS", false)
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.GlassLook.Coin = function(kind) return "|Tcoin_" .. kind .. "|t" end
check("off: gold is a letter", ns.Util.FormatMoney(12345):find("coin_", 1, true), nil)

if failures > 0 then error(failures .. " check(s) failed") end
