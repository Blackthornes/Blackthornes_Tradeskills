-- Deleting a shopping list moves every list after it up a place
-- (Logic/ShoppingLists.lua, Delete). What still points at a list by its
-- place must follow it.
--
-- What must hold:
--   1. The list a search came from (ShoppingLists.lastSearch) stays the same
--      list: after a buy, Search All looks again for that list's items, not
--      for the list that moved into its place.
--   2. A Buy Sets run (Logic/ListSets.lua) stays on its own list.
--   3. When the list itself goes, its search and its run go with it.

local function noop() end

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
ns.Debug, ns.Warn, ns.Print = noop, noop, noop
ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })
ns.Util = { HasFunction = function() return false end }
ns.db = {}

assert(loadfile(lfs_cwd .. "/Logic/ShoppingLists.lua"))("Blackthornes_TS", ns)
local Lists = ns.ShoppingLists

local function check(label, condition)
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local stopped = 0
ns.ListSets = { Stop = function(self) self.run = nil; stopped = stopped + 1 end }

local function Fresh()
    ns.db.shoppingLists = nil
    for _, name in ipairs({ "Herbs", "Ore", "Cloth", "Leather" }) do Lists:Make(name) end
end

print("\ndeleting a list")

-- 1 and 2: a list above goes.
Fresh()
Lists.lastSearch = { owner = 3, keys = {}, ids = {}, bought = {} }
ns.ListSets.run = { key = 3 }
Lists:Delete(1)
check("Cloth is now the second list", Lists:Get(2).name == "Cloth")
check("the search still belongs to Cloth", Lists.lastSearch and Lists.lastSearch.owner == 2)
check("the Buy Sets run stays on Cloth", ns.ListSets.run and ns.ListSets.run.key == 2)

-- A list below goes: nothing moves.
Lists:Delete(3)
check("a list after it changes nothing", Lists.lastSearch.owner == 2 and ns.ListSets.run.key == 2)

-- The craft queue's search is not a list's place.
Lists.lastSearch.owner = "queue"
Lists:Delete(1)
check("the craft queue's search is left alone", Lists.lastSearch.owner == "queue")

-- 3: the list itself goes.
Fresh()
Lists.lastSearch = { owner = 2, keys = {}, ids = {}, bought = {} }
ns.ListSets.run = { key = 2 }
stopped = 0
Lists:Delete(2)
check("its search is forgotten", Lists.lastSearch == nil)
check("its Buy Sets run stops", ns.ListSets.run == nil and stopped == 1)
