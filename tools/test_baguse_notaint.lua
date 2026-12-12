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
--   5. The same answer to a click on the tab's own Disenchant button names
--      the item that button was aimed at (found 2026-12-12: the mouse is on
--      our button then, not on a bag button, so the refusal was never
--      learned and the button kept offering the item).
--   6. An item the game locked for anything else (a move, a sale, a letter)
--      is never marked as refused (found 2026-12-12: a refusal a few
--      seconds after a move marked the moved item for good).

local GLOBALS = { "C_Item", "C_Container", "GetTime", "CreateFrame", "SpellIsTargeting",
  "SPELL_FAILED_CANT_BE_DISENCHANTED", "ERR_CANT_BE_DISENCHANTED", "time", "hooksecurefunc",
  "GetCursorInfo", "GetMouseFoci", "GetMouseFocus", "UIParent", "InCombatLockdown", "IsPlayerSpell" }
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
mouse = nil

-- 5. The tab's own Disenchant button, aimed at a wand the game refuses.
local function Frame()
  local frame = { attributes = {}, scripts = {}, shown = false }
  function frame:SetAttribute(key, value) self.attributes[key] = value end
  function frame:GetAttribute(key) return self.attributes[key] end
  function frame:SetScript(name, fn) self.scripts[name] = fn end
  function frame:HookScript(name, fn) self.scripts[name] = fn end
  function frame:Show() self.shown = true end
  function frame:Hide() self.shown = false end
  function frame:IsShown() return self.shown end
  function frame:IsVisible() return true end
  function frame:GetLeft() return 10 end
  function frame:GetBottom() return 10 end
  function frame:GetWidth() return 100 end
  function frame:GetHeight() return 24 end
  function frame:GetEffectiveScale() return 1 end
  function frame:GetFrameStrata() return "HIGH" end
  function frame:GetFrameLevel() return 4 end
  return setmetatable(frame, { __index = function(self, key)
    local noop = function() end
    rawset(self, key, noop)
    return noop
  end })
end
CreateFrame = function() return Frame() end
UIParent = Frame()
InCombatLockdown = function() return false end
IsPlayerSpell = function() return true end
C_Container.GetContainerNumSlots = function(id) return id == 0 and 16 or 0 end
ns.Inventory.GetCarriedBags = function() return { 0 } end
ns.Theme = {
  Fill = function() return Frame() end, Border = function() end,
  CreateLabel = function() return Frame() end, Unpack = function() return 1, 1, 1 end,
}
assert(loadfile(lfs_cwd .. "/UI/Disenchanter.lua"))("Blackthornes_TS", ns)
local Disenchanter = ns.Disenchanter

local BOG_WAND, MOSS_WAND, LEFT_WAND = 5004, 5005, 5006
for _, itemID in ipairs({ BOG_WAND, MOSS_WAND, LEFT_WAND }) do
  items[itemID] = { 2, 40, "INVTYPE_RANGEDRIGHT", 2, "Wand " .. itemID }
end
local tabButton = Frame()
local function ClickOurs(itemID, slot)
  bag[slot] = { itemID = itemID }
  check("the tab's button takes item " .. itemID, Disenchanter:Arm(tabButton, itemID, 0, slot) == true)
  mouse = Disenchanter.overlay
  Disenchanter.overlay.scripts.PreClick(Disenchanter.overlay, "LeftButton", false)
end

clock = clock + 60
ClickOurs(BOG_WAND, 4)
targeting = true
Log:OnUIError("UI_ERROR_MESSAGE", 0, "Item cannot be disenchanted")
check("a refusal after a click on the tab's own button names its item",
  ns.db.refusedDisenchant[BOG_WAND] == true)
check("and the tab's button no longer offers it", Disenchanter:Check(BOG_WAND).ok == false)
targeting = false

-- The answer comes with the click. One long after it is someone else's.
clock = clock + 60
ClickOurs(MOSS_WAND, 5)
clock = clock + 10
Log:OnUIError("UI_ERROR_MESSAGE", 0, "Item cannot be disenchanted")
check("a refusal long after our button's click teaches nothing", not ns.db.refusedDisenchant[MOSS_WAND])

-- A click that cast nothing (the item left the bags) aims at nothing.
clock = clock + 60
ClickOurs(LEFT_WAND, 6)
bag[6] = nil
Disenchanter.overlay.scripts.PreClick(Disenchanter.overlay, "LeftButton", false)
Log:OnUIError("UI_ERROR_MESSAGE", 0, "Item cannot be disenchanted")
check("a click that cast nothing teaches nothing", not ns.db.refusedDisenchant[LEFT_WAND])
mouse = nil

-- 6. A chest moved to another slot: locked, nothing on the cursor, no
-- spell. A refusal three seconds later, with the mouse off the bags, is
-- about some other item.
local MOVED, SENT, LATE = 1002, 1003, 1004
for _, itemID in ipairs({ MOVED, SENT, LATE }) do
  items[itemID] = { 2, 25, "INVTYPE_CHEST", 4, "Chest " .. itemID }
end
clock = clock + 60
bag[7] = { itemID = MOVED }
Lock(7, true)
Lock(7, false)
clock = clock + 3
targeting = true
Log:OnUIError("UI_ERROR_MESSAGE", 0, "Item cannot be disenchanted")
check("an item locked by a move is not marked as refused", not ns.db.refusedDisenchant[MOVED])
check("and it is still offered", ns.Disenchant:IsDisenchantable(MOVED) == true)
targeting = false

-- A Disenchant that did go out at the locked item, and was then turned
-- down, still names it, whichever of the two the game tells first.
clock = clock + 60
bag[8] = { itemID = SENT }
Lock(8, true)
Log:OnCastSent("UNIT_SPELLCAST_SENT", "player", "", "cast", 13262)
clock = clock + 1
Log:OnUIError("UI_ERROR_MESSAGE", 0, "Item cannot be disenchanted")
check("a refusal after the cast went out names the locked item", ns.db.refusedDisenchant[SENT] == true)
Lock(8, false)

clock = clock + 60
bag[9] = { itemID = LATE }
Log:OnCastSent("UNIT_SPELLCAST_SENT", "player", "", "cast", 13262)
Lock(9, true)
clock = clock + 1
Log:OnUIError("UI_ERROR_MESSAGE", 0, "Item cannot be disenchanted")
check("and so does one whose lock came after the cast", ns.db.refusedDisenchant[LATE] == true)
Lock(9, false)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print(("baguse_notaint: %d checks passed"):format(checks))
