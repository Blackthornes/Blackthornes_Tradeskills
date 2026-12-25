-- The Prices tab search finds items the game has not loaded yet, by the name
-- the addon saved itself (sales history, what your recipes make). It must not
-- ask the game about every priced item to do it: the item cache is small.

local LINEN_BAG, SILK, MYSTERY = 4238, 4306, 9999

local ns = {
    Theme = {}, Widgets = {},
    Util = {
        -- The client holds nothing: every item is "not loaded".
        HasFunction = function() return false end,
    },
    UI = { RegisterTab = function() end },
    Prices = {
        GetTable = function()
            return { [LINEN_BAG] = { market = 100 }, [SILK] = { market = 50 }, [MYSTERY] = { market = 10 } }
        end,
        GetAge = function() return 60 end,
        GetSalesPerDay = function() return nil end,
    },
    Mail = {
        GetLedger = function()
            return { entries = { { kind = "sold", itemID = SILK, name = "Silk Cloth" } } }
        end,
    },
    db = { characters = {
        ["Tester-Realm"] = { recipes = { [1] = { name = "Linen Bag", outputItemID = LINEN_BAG } } },
    } },
}

assert(loadfile(lfs_cwd .. "/UI/Columns.lua"))("Blackthornes_TS", ns)

assert(loadfile(lfs_cwd .. "/UI/Tab_Prices.lua"))("Blackthornes_TS", ns)

local failures = 0
local function check(label, got, expected)
    local ok = got == expected
    if not ok then failures = failures + 1 end
    print(("  %-52s %-8s %s"):format(label, tostring(got), ok and "ok" or ("FAILED, expected " .. tostring(expected))))
end

local function Found(rows, itemID)
    for _, row in ipairs(rows) do if row.itemID == itemID then return true end end
    return false
end

print("the Prices tab search, items the game has not loaded")

local bag = ns.UI._PricesList("linen")
check("a recipe's output is found by its name",       Found(bag, LINEN_BAG), true)
check("and nothing else",                              #bag, 1)

local silk = ns.UI._PricesList("silk")
check("a sold item is found by its ledger name",       Found(silk, SILK), true)

check("an item with no saved name is not",             #ns.UI._PricesList("mystery"), 0)
check("an empty search shows everything",              #ns.UI._PricesList(""), 3)

ns.UI._PricesList("")

-- Typing on: what the last letters ruled out is not asked for its name again.
local COPPER, COD, ROBE, LATE = 1, 2, 3, 4
local names = { [COPPER] = "Copper Bar", [COD] = "Cod", [ROBE] = "Robe" }
local asked = 0
ns.Disenchant = { KnownName = function(_, id) asked = asked + 1; return names[id] end }
local tails = { [14] = " of the Bear" }
local table1 = { [COPPER] = { market = 1 }, [COD] = { market = 2 }, [ROBE] = { market = 3, suffixes = "1|15:3:1::::-|" },
    [LATE] = { market = 4 } }
for id = 100, 199 do table1[id] = { market = id }; names[id] = "Linen " .. id end
ns.Prices.GetTable = function() return table1 end
ns.Prices.SuffixCount = function(_, id) return table1[id].suffixes and 1 or 0 end
ns.Prices.SuffixTails = function() return tails end
local List = ns.UI._PricesList
check("one letter finds both",                         #List("co"), 2)
asked = 0
check("more letters narrow it",                        #List("cop"), 1)
check("asking only what is left, and what has no name", asked, 3)
check("fewer letters find both again",                 #List("co"), 2)
check("other letters start over",                      #List("linen"), 100)
List("cop")
names[LATE] = "Copper Rod"
check("a name that arrives late is found",             Found(List("copp"), LATE), true)
List("of the")
table1[ROBE].suffixes = "2|14:3:1::::-|15:3:1::::-|"
check("a suffix priced since is found",                Found(List("of the b"), ROBE), true)
table1[ROBE].suffixes = "1|114:3:1::::-|"
check("suffix 114 is not suffix 14",                   Found(List("of the be"), ROBE), false)
tails[114] = " of the Beast"
check("a suffix whose name is learned since is found", Found(List("of the bea"), ROBE), true)
table1[ROBE].suffixes = { [15] = {} }
List("robe of the b")
table1[ROBE].suffixes[14] = {}
check("one added to unpacked rows is found",           Found(List("robe of the be"), ROBE), true)
local other = { [COD] = { market = 2 } }
List("copper")
table1 = other
names[COD] = "Copper Cod"
check("another house's prices start over",             #List("copper c"), 1)
List("")

if failures > 0 then error(("%d price search check(s) failed"):format(failures)) end
print("  price search: all checks passed")
