-- Enchant by the Sheet (the owner picked it, 2026-12-08): with the character
-- sheet and the game's Enchanting window both open, our Enchanting panel
-- sits right of the sheet and the game's window goes out of sight under
-- Veil. First of all: casting still works with the game's window veiled,
-- because it stays open (only faded, with no mouse) and the casts name the
-- recipe outright.

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local saved = {}
for _, name in ipairs({ "CreateFrame", "UIParent", "InCombatLockdown", "C_TradeSkillUI", "ItemLocation",
    "SpellIsTargeting", "GetInventoryItemLink", "GetTime", "C_Container", "C_TooltipInfo", "C_Timer",
    "ProfessionsFrame", "TradeSkillFrame", "CharacterFrame", "PaperDollFrame", "CharacterWristSlot",
    "CharacterChestSlot", "GameTooltip", "GetItemInfoInstant", "C_Item", "BlackthornesOneWindow", "StaticPopup_Visible" }) do
    saved[name] = _G[name]
end

--------------------------------------------------------------------------------
-- A loose fake game
--------------------------------------------------------------------------------

local function noop() end
local hideCalls = 0

local function Obj(fields)
    local o = fields or {}
    o._shown = o._shown ~= false
    o._alpha = o._alpha or 1
    o._scripts = {}
    o._attr = {}
    o._children = o._children or {}
    o._level = o._level or 1
    o._strata = o._strata or "MEDIUM"
    o._height = o._height or 0
    function o:Show() self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end
    function o:Hide()
        local was = self._shown
        self._shown = false
        if was and self._scripts.OnHide then self._scripts.OnHide(self) end
    end
    function o:SetShown(on) if on then self:Show() else self:Hide() end end
    function o:IsShown() return self._shown end
    function o:IsVisible()
        if not self._shown then return false end
        local parent = rawget(self, "_parent")
        if parent and rawget(parent, "IsVisible") then return parent:IsVisible() end
        return true
    end
    function o:SetScript(name, fn) self._scripts[name] = fn end
    function o:GetScript(name) return self._scripts[name] end
    function o:HookScript(name, fn)
        local old = self._scripts[name]
        self._scripts[name] = function(...) if old then old(...) end fn(...) end
    end
    function o:SetAlpha(a) self._alpha = a end
    function o:GetAlpha() return self._alpha end
    function o:SetHeight(h) self._height = h end
    function o:GetHeight() return self._height end
    function o:SetText(t) self._text = t end
    function o:GetText() return self._text end
    function o:SetAttribute(k, v) self._attr[k] = v end
    function o:GetAttribute(k) return self._attr[k] end
    function o:GetEffectiveScale() return 1 end
    function o:SetFrameStrata(s) self._strata = s end
    function o:GetFrameStrata() return self._strata end
    function o:SetFrameLevel(l) self._level = l end
    function o:GetFrameLevel() return self._level end
    function o:GetChildren() return unpack(self._children) end
    function o:EnableMouse(on) self._mouse = on and true or false end
    function o:IsMouseEnabled() return self._mouse == true end
    function o:IsMouseClickEnabled() return self._mouse == true end
    function o:IsMouseMotionEnabled() return self._mouse == true end
    function o:SetMouseClickEnabled(on) self._mouse = on and true or false end
    function o:SetMouseMotionEnabled(on) self._mouse = (on or self._mouse) and true or false end
    function o:SetEnabledState(on) self._enabled = on end
    function o:CreateTexture() return Obj({ _parent = self }) end
    function o:SetPoint(...) self._point = { ... } end
    return setmetatable(o, { __index = function() return noop end })
end

CreateFrame = function(_, name, parent)
    local frame = Obj({ _shown = true, _parent = parent, _name = name })
    if name then _G[name] = frame end
    return frame
end
UIParent = Obj()

local combat, targeting = false, false
InCombatLockdown = function() return combat end
SpellIsTargeting = function() return targeting end
GetTime = function() return 1 end
C_Timer = nil
StaticPopup_Visible = function() return false end
GameTooltip = Obj()

local casts = {}
C_TradeSkillUI = {
    CraftEnchant = function(recipeID, _, _, location) casts[#casts + 1] = { "CraftEnchant", recipeID, location } end,
    CraftRecipe = function(recipeID) casts[#casts + 1] = { "CraftRecipe", recipeID } end,
    GetBaseProfessionInfo = function() return { professionID = 333, professionName = "Enchanting" } end,
}
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return { slot = slot } end,
    CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end,
}
local worn = { [9] = "|cff1eff00|Hitem:2000::::::::18:1485:::::|h[Green Iron Bracers]|h|r",
    [5] = "|cffffffff|Hitem:2001::::::::18:1485:::::|h[Tunic]|h|r" }
GetInventoryItemLink = function(_, slot) return worn[slot] end
C_Item = nil
GetItemInfoInstant = function(link)
    local id = tonumber(tostring(link):match("item:(%d+)"))
    return id, nil, nil, ({ [2000] = "INVTYPE_WRIST", [2001] = "INVTYPE_CHEST" })[id]
end
C_Container = { GetContainerItemLink = function() return nil end, GetContainerNumSlots = function() return 0 end }
C_TooltipInfo = {}

-- The game's Enchanting window, with a button inside that takes clicks.
local inside = Obj({ _mouse = true })
local game = Obj({ _children = { inside }, _mouse = true })
inside._parent = game
ProfessionsFrame = game
CharacterFrame = Obj({ _shown = false, _height = 560 })
PaperDollFrame = Obj({ _parent = CharacterFrame })
CharacterWristSlot = Obj({ _parent = CharacterFrame })
CharacterChestSlot = Obj({ _parent = CharacterFrame })
BlackthornesOneWindow = Obj()

--------------------------------------------------------------------------------
-- The addon's pieces
--------------------------------------------------------------------------------

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = noop
local handlers = {}
ns.RegisterEvent = function(_, event, fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event], fn) end
local function Fire(event, ...) for _, fn in ipairs(handlers[event] or {}) do fn(nil, event, ...) end end
local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.db = { settings = {} }
ns.Config = {
    Get = function(_, key) return ns.db.settings[key] end,
    Set = function(_, key, value) ns.db.settings[key] = value end,
}
ns.Util = {
    ResolvePath = function(path)
        local current = _G
        for segment in path:gmatch("[^%.]+") do
            if type(current) ~= "table" then return nil, false end
            current = current[segment]
            if current == nil then return nil, false end
        end
        return current, true
    end,
    HasFunction = function(path)
        local current = _G
        for segment in path:gmatch("[^%.]+") do
            if type(current) ~= "table" then return false end
            current = current[segment]
        end
        return type(current) == "function"
    end,
    FormatMoney = function(c) return c .. "c" end,
    GetItemLabel = function() return "Strange Dust" end,
}
ns.Recipes = { IsEnchanting = function(p) return p.skillLineID == 333 end }
ns.Inventory = { GetBagCount = function() return 10 end, GetCarriedBags = function() return {} end }
ns.Cost = { GetReagentCost = function(_, _, need) return need * 70 end }
ns.Theme = setmetatable({
    Unpack = function() return 1, 1, 1, 1 end,
    CreateLabel = function(parent) return Obj({ _parent = parent }) end,
    CreateItemIcon = function(parent) return Obj({ _parent = parent }) end,
}, { __index = function() return noop end })
ns.Widgets = {
    CreateButton = function(parent, text, onClick)
        local b = Obj({ _parent = parent, _text = text, _mouse = true })
        b.label = Obj()
        b.Click = function() onClick() end
        return b
    end,
    CreateSearchBox = function(parent, _, onChange)
        local box = Obj({ _parent = parent })
        box.Type = function(_, text) onChange(text) end
        return box
    end,
}
local folded = {}
ns.FoldWindow = {
    IsFolded = function(_, frame) return folded[frame] == true end,
    Fold = function(_, frame) folded[frame] = true; return true end,
    Unfold = function(_, frame) folded[frame] = nil; return true end,
}
local queue = {}
ns.Queue = { GetAll = function() return queue end, IsMine = function(_, entry) return entry.crafter ~= "alt" end }

assert(loadfile(lfs_cwd .. "/UI/Veil.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/EnchantWindow.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/EnchantWindow.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/EnchantSheet.lua"))("Blackthornes_TS", ns)
ns.EnchantWindowUI = { SHEET_SLOTS = { [5] = "CharacterChestSlot", [9] = "CharacterWristSlot" } }
local Veil, Logic, Sheet = ns.Veil, ns.EnchantWindow, ns.EnchantSheet

local spirit = { recipeID = 7859, name = "Enchant Bracer - Lesser Spirit", materials = { { itemID = 10, need = 2 } } }
local health = { recipeID = 7857, name = "Enchant Chest - Health", materials = { { itemID = 10, need = 1 } } }
local stamina = { recipeID = 7457, name = "Enchant Bracer - Minor Stamina", materials = { { itemID = 10, need = 1 } } }
Logic.enchants = { health, spirit, stamina }

--------------------------------------------------------------------------------
print("\ncasting works with the game's window veiled")
--------------------------------------------------------------------------------

check("the game's window covers", Veil:Cover(game) == true)
check("it is see-through", game:GetAlpha() == 0)
check("it and what's inside stop taking the mouse", game._mouse == false and inside._mouse == false)
check("it is never hidden, so the trade skill stays open", game:IsShown() == true and hideCalls == 0)

local bracers = { worn = true, slot = 9, link = worn[9] }
local result = Logic:Cast(spirit, bracers)
check("one click casts on the bracers", result == "cast" and casts[1][1] == "CraftEnchant"
    and casts[1][2] == 7859 and casts[1][3].slot == 9)
ns.db.settings.enchantWindowWay = "two"
Logic.pending = nil
result = Logic:Cast(spirit, bracers)
check("the two-step way casts too", result == "target" and casts[2][1] == "CraftRecipe" and casts[2][2] == 7859)
targeting = true
check("Put It On gets the bracers while veiled", Logic:PutOnTarget() == bracers
    and Logic.PutOnMacro(bracers) == "/use 9")
targeting = false
ns.db.settings.enchantWindowWay = nil
Logic.pending = nil

check("the game's window comes back", Veil:Uncover(game) == true)
check("seen again, mouse back", game:GetAlpha() == 1 and game._mouse == true and inside._mouse == true)

--------------------------------------------------------------------------------
print("\nwhen the panel shows")
--------------------------------------------------------------------------------

local up = { on = true, open = true, enchanting = true, sheet = true, combat = false }
check("sheet and Enchanting both open", Sheet.ShouldShow(up) == true)
for _, key in ipairs({ "on", "open", "enchanting", "sheet" }) do
    local s = {}
    for k, v in pairs(up) do s[k] = v end
    s[key] = false
    check("not without " .. key, Sheet.ShouldShow(s) == false)
end
local s = {}
for k, v in pairs(up) do s[k] = v end
s.combat = true
check("never in a fight", Sheet.ShouldShow(s) == false)
s.combat, s.dismissed = false, true
check("not after its close gem", Sheet.ShouldShow(s) == false)

--------------------------------------------------------------------------------
print("\nthe list")
--------------------------------------------------------------------------------

queue = {
    { recipeID = 7859, quantity = 1 },
    { recipeID = 9999, quantity = 3 },
    { recipeID = 7857, quantity = 2 },
    { recipeID = 7457, quantity = 4, crafter = "alt" },
    { recipeID = 7457, quantity = 0 },
}
local queued = Sheet.QueuedEnchants(queue, function(id) return Logic:Find(id) end,
    function(entry) return ns.Queue:IsMine(entry) end)
check("only this character's queued enchants", #queued == 2 and queued[1].recipeID == 7859
    and queued[2].recipeID == 7857 and queued[2].count == 2)
local rows = Sheet.Rows(queued, Logic.enchants, "")
check("Next: first, then a gap, then every enchant", rows[1].heading == "Next:" and rows[2].count == 1
    and rows[4].gap and rows[5].enchant == health and #rows == 7)
rows = Sheet.Rows(queued, Logic.enchants, "  BRACER ")
check("search keeps matching words, any case", #rows == 5 and rows[2].enchant == spirit
    and rows[4].enchant == spirit and rows[5].enchant == stamina)
rows = Sheet.Rows({}, Logic.enchants, "")
check("nothing queued: no Next:", rows[1].enchant == health and #rows == 3)
check("start on the first queued enchant", Sheet.StartRecipe(queued, 7457) == 7859)
check("else the game's pick or the last used", Sheet.StartRecipe({}, 7457) == 7457)
check("Replaces: and Cost: line", Sheet.InfoLine({ current = "+1 Spirit" }, 140, function(c) return c .. "c" end)
    == "Replaces: +1 Spirit   Cost: 140c")
check("nothing on it yet", Sheet.InfoLine({}, nil) == "Replaces: Nothing")

--------------------------------------------------------------------------------
print("\nthe player's steps")
--------------------------------------------------------------------------------

Sheet:OnEnable()
Fire("TRADE_SKILL_SHOW")
CharacterFrame:Show()
check("off by default: nothing shows", not Sheet:IsUp() and game:GetAlpha() == 1)

Sheet:SetOn(true)
check("switched on: the panel shows by the sheet", Sheet:IsUp() and Sheet.frame._point[2] == CharacterFrame
    and Sheet.frame._point[3] == "TOPRIGHT")
check("as tall as the sheet", Sheet.frame:GetHeight() >= 560)
check("the game's window steps out of sight", game:GetAlpha() == 0 and game:IsShown())
check("the main window folds", folded[BlackthornesOneWindow] == true)
ns.FoldWindow:Unfold(BlackthornesOneWindow)
Sheet:Update()
check("opened again from its button, it stays open", folded[BlackthornesOneWindow] == nil)
ns.FoldWindow:Fold(BlackthornesOneWindow)
check("it starts on the first queued enchant", Sheet.recipeID == 7859)
check("with the worn bracers picked", Sheet.item and Sheet.item.slot == 9)
check("its name and what it replaces", Sheet.name:GetText() == "Green Iron Bracers"
    and Sheet.info:GetText():find("Replaces: Nothing", 1, true) ~= nil)
local wrist = Sheet.glows and Sheet.glows[1]
check("the bracers glow on the sheet", wrist and wrist:IsShown() and wrist._point[2] == CharacterWristSlot)

Sheet:Pick(7857)
local chestGlow = Sheet.glows[1]
check("a chest enchant moves the glow to the chest", chestGlow.entry.slot == 5 and chestGlow._point[2] == CharacterChestSlot)
Sheet:Pick(7859)
Sheet.item = nil
Sheet.glows[1]._scripts.OnClick(Sheet.glows[1])
check("clicking the glowing slot picks it", Sheet.item and Sheet.item.slot == 9)

local before = #casts
Sheet.button.Click()
check("Enchant casts the picked enchant on it", #casts == before + 1 and casts[#casts][2] == 7859
    and casts[#casts][3].slot == 9)
Logic.pending = nil

Sheet.search.Type(nil, "chest")
local shownNames = {}
for _, line in ipairs(Sheet.list.lines) do
    local e = rawget(line, "enchant")
    if line:IsShown() and e then shownNames[#shownNames + 1] = e.name end
end
check("search narrows the list", #shownNames == 2 and shownNames[1]:find("Chest", 1, true) ~= nil)
Sheet.search.Type(nil, "")

Fire("PLAYER_REGEN_DISABLED")
combat = true
check("a fight: the panel goes", not Sheet:IsUp())
check("and the game's window comes back at once", game:GetAlpha() == 1 and game._mouse == true)
check("the main window opens again", folded[BlackthornesOneWindow] == nil)
Sheet:Update()
check("it stays away during the fight", not Sheet:IsUp())
combat = false
Fire("PLAYER_REGEN_ENABLED")
check("back after the fight", Sheet:IsUp() and game:GetAlpha() == 0)

CharacterFrame:Hide()
check("the sheet closes: the panel goes", not Sheet:IsUp() and game:GetAlpha() == 1)
CharacterFrame:Show()
check("the sheet opens: it comes back", Sheet:IsUp())

Sheet:Dismiss()
check("its close gem brings the game's window back", not Sheet:IsUp() and game:GetAlpha() == 1)
check("and the main window", folded[BlackthornesOneWindow] == nil)
CharacterFrame:Hide()
CharacterFrame:Show()
check("it comes back the next time the sheet opens", Sheet:IsUp())

C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 171, professionName = "Alchemy" } end
Sheet:Update()
check("another profession: the panel goes", not Sheet:IsUp() and game:GetAlpha() == 1)
C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 333, professionName = "Enchanting" } end
Sheet:Update()

worn[9], worn[5] = nil, nil
Sheet.bagsVersion = 99
Sheet:Refresh()
check("nothing can take it: one line and Enchant greyed", Sheet.empty:IsShown() and Sheet.button._enabled == false)

Fire("TRADE_SKILL_CLOSE")
check("Enchanting closes: the panel goes", not Sheet:IsUp() and game:GetAlpha() == 1)

Sheet:SetOn(false)
Fire("TRADE_SKILL_SHOW")
check("switched off: it never shows", not Sheet:IsUp() and game:GetAlpha() == 1)

for name, value in pairs(saved) do _G[name] = value end
print(("\n%d checks passed"):format(checks))
