-- Using an item from the bags must never be blocked by this addon (a
-- player's report, 2026-12-12: a Scroll of Spirit used from the bags gave
-- "Blackthornes_TS tried to call a protected function", stack through
-- C_Container.UseContainerItem and the bag button's click). The Disenchant
-- record watched bag clicks by hooking C_Container.UseContainerItem and
-- PickupContainerItem, the very calls every bag click makes. What must hold:
--   1. Nothing in the addon hooks or writes anything in C_Container.
--   2. The Disenchant record still learns which item was disenchanted,
--      from the item the game locks for the spell (ITEM_LOCK_CHANGED).
--   3. An item picked up on the cursor, or a lock with no spell, is not
--      taken as the target.
--   4. The game's "cannot be disenchanted" answer still names the item,
--      read from the bag button under the mouse.

local GLOBALS = { "C_Item", "C_Container", "GetTime", "CreateFrame", "SpellIsTargeting",
  "SPELL_FAILED_CANT_BE_DISENCHANTED", "ERR_CANT_BE_DISENCHANTED", "time", "hooksecurefunc",
  "GetCursorInfo", "GetMouseFoci", "GetMouseFocus" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local checks = 0
local function check(label, condition)
  checks = checks + 1
  if not condition then error(("FAILED: %s"):format(label), 2) end
  print(("  ok  %s"):format(label))
end

-- 1. No file the game loads touches C_Container but to read it.
local root = lfs_cwd .. "/"
local toc = assert(io.open(root .. "Blackthornes_TS.toc", "r"))
local bad = {}
for line in toc:lines() do
  local path = line:match("^%s*([^#%s][^\r\n]-%.lua)%s*$")
  if path then
    path = path:gsub("\\", "/")
    local file = io.open(root .. path, "r")
    if file then
      local text = file:read("*a")
      file:close()
      local number = 0
      for row in (text .. "\n"):gmatch("([^\n]*)\n") do
        number = number + 1
        local code = row:gsub("%-%-.*$", "")
        if code:find("hooksecurefunc%s*,?%s*%(?%s*C_Container")
          or code:find("hooksecurefunc%s*%(%s*C_Container")
          or code:find("C_Container%.[%w_]+%s*=[^=]")
          or code:find("C_Container%s*%[[^%]]+%]%s*=[^=]")
          or code:find("hooksecurefunc%s*%(%s*\"UseContainerItem\"")
          or code:find("hooksecurefunc%s*%(%s*\"PickupContainerItem\"") then
          bad[#bad + 1] = path .. ":" .. number
        end
      end
    end
  end
end
toc:close()
check("no file hooks or writes C_Container (" .. table.concat(bad, ", ") .. ")", #bad == 0)

-- The module itself, set up the way the game sets it up.
local hooked = {}
hooksecurefunc = function(owner, name)
  hooked[#hooked + 1] = (owner == C_Container and "C_Container." or "") .. tostring(name)
end

local MOB_WAND, CHEST = 5001, 1001
local items = {
  [MOB_WAND] = { 2, 40, "INVTYPE_RANGEDRIGHT", 2, "Dire Wand" },
  [CHEST] = { 2, 25, "INVTYPE_CHEST", 4, "Green Chest" },
}
C_Item = {
  GetItemInfo = function(itemID)
    local item = items[itemID]
    if not item then return nil end
    return item[5], nil, item[1], item[2], 1, "Armor", "Cloth", 1,
      item[3], 1, 10, item[4], 1, 2
  end,
}
CreateFrame = function()
  local frame = {}
  for _, name in ipairs({ "SetScript", "Show", "Hide", "SetPoint", "SetSize" }) do
    frame[name] = function() end
  end
  return frame
end
local clock = 100
GetTime = function() return clock end
time = time or os.time

local bag = {}       -- slot -> { itemID, locked }
local cursor
local targeting = false
C_Container = {
  GetContainerItemID = function(_, slot) return bag[slot] and bag[slot].itemID end,
  GetContainerItemInfo = function(_, slot)
    local held = bag[slot]
    return held and { itemID = held.itemID, isLocked = held.locked } or nil
  end,
  UseContainerItem = function() end,
  PickupContainerItem = function() end,
}
local realUse, realPickup = C_Container.UseContainerItem, C_Container.PickupContainerItem
GetCursorInfo = function() return cursor end
SpellIsTargeting = function() return targeting end
SPELL_FAILED_CANT_BE_DISENCHANTED = "Item cannot be disenchanted"
ERR_CANT_BE_DISENCHANTED = nil

local mouse
GetMouseFoci = function() return { mouse } end
GetMouseFocus = nil

local events = {}
local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function(_, event, fn) events[event] = fn end
ns.RegisterPlayerEvent = ns.RegisterEvent
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Config = { Get = function() return nil end, GetCharacterKey = function() return "me" end }
ns.db = {}
ns.Prices = { GetValue = function() return 100 end }
ns.Inventory = { GetBagCounts = function() return {} end }
ns.Recipes = { GetAll = function() return {} end, GetAccountWide = function() return {} end }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
for _, f in ipairs({ "Data/RecipeBook.lua", "Data/ForeverRecipes.lua", "Data/LearnSpots.lua",
  "Logic/RecipeBook.lua", "Logic/Disenchant.lua", "Logic/DisenchantLog.lua" }) do
  assert(loadfile(lfs_cwd .. "/" .. f))("Blackthornes_TS", ns)
end
local Log = ns.DisenchantLog
Log:OnEnable()

check("setting up hooks nothing in C_Container (" .. table.concat(hooked, ", ") .. ")", #hooked == 0)
check("UseContainerItem is still the game's own", C_Container.UseContainerItem == realUse)
check("PickupContainerItem is still the game's own", C_Container.PickupContainerItem == realPickup)
check("the record listens for the game's item locks", type(events.ITEM_LOCK_CHANGED) == "function")

local function Lock(slot, on)
  bag[slot].locked = on
  events.ITEM_LOCK_CHANGED(Log, "ITEM_LOCK_CHANGED", 0, slot)
end

-- 2. A Disenchant pointed at the chest: the game locks it, then casts.
bag[1] = { itemID = CHEST }
targeting = true
Lock(1, true)
targeting = false
Log:OnCastSent("UNIT_SPELLCAST_SENT", "player", "", "cast", 13262)
local spell = Log._Aimed and Log:_Aimed() or nil
check("the locked item is taken as the spell's target", spell and spell.itemID == CHEST and spell.from == "click")
Lock(1, false)

-- 3. Picking an item up locks it too; that is no target.
clock = clock + 60
bag[2] = { itemID = MOB_WAND }
cursor = "item"
Lock(2, true)
cursor = nil
local aimed = Log:_Aimed()
check("an item on the cursor is not a target", not (aimed and aimed.itemID == MOB_WAND))
Lock(2, false)

-- 4. The game refuses the wand: no lock, the spell still waits.
clock = clock + 60
targeting = true
mouse = { GetBagID = function() return 0 end, GetID = function() return 2 end }
Log:OnUIError("UI_ERROR_MESSAGE", 0, "Item cannot be disenchanted")
check("the refusal names the wand under the mouse", ns.db.refusedDisenchant
  and ns.db.refusedDisenchant[MOB_WAND] == true)

-- A refusal with the mouse off the bags teaches nothing.
bag[3] = { itemID = 5003 }
mouse = { GetID = function() return 3 end }
Log:OnUIError("UI_ERROR_MESSAGE", 0, "Item cannot be disenchanted")
check("no bag button under the mouse teaches nothing", not ns.db.refusedDisenchant[5003])
targeting = false

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print(("baguse_notaint: %d checks passed"):format(checks))
