-- Blackthornes Tradeskills -- UI/KeepOnHandBox.lua
-- "Keep on Hand:" on the game's profession window, left of Track Recipe
-- (the owner said build it, 2026-12-05). A number for the picked recipe's
-- item: empty is off. Saved through KeepOnHand:Set (Logic/KeepOnHand.lua).
--
-- Our own frame, made on the game's recipe pane so it moves and hides with
-- it. No Blizzard frame is hidden, shown, moved or written to. The game's
-- pick is followed with read-only hooks and a light look twice a second,
-- only while the window is open, and the box is drawn again only when the
-- pick or its number changed.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local KeepOnHandBox = ns.NewModule("KeepOnHandBox")

local Theme = ns.Theme

KeepOnHandBox.LOOK = 0.5
KeepOnHandBox.BOX_WIDTH = 44

local function Field(frame, key)
    if type(frame) ~= "table" then return nil end
    local ok, value = pcall(function() return frame[key] end)
    return ok and type(value) == "table" and value or nil
end

local function Shown(frame)
    if type(frame) ~= "table" or type(frame.IsVisible) ~= "function" then return false end
    local ok, shown = pcall(frame.IsVisible, frame)
    return ok and shown and true or false
end

--- Where it goes: { parent, track (the game's Track Recipe box, or nil),
--- button (the old window's Create All, or nil) }, or nil when no recipe
--- pane shows.
function KeepOnHandBox.FindSpot()
    local form = Field(Field(_G.ProfessionsFrame, "CraftingPage"), "SchematicForm")
    if Shown(form) then
        local track = Field(form, "TrackRecipeCheckbox") or Field(form, "TrackRecipeCheckBox")
        return { parent = form, track = Shown(track) and track or nil }
    end
    local old = _G.TradeSkillFrame
    if Shown(old) then
        local button = _G.TradeSkillCreateAllButton
        return { parent = old, button = Shown(button) and button or nil }
    end
    return nil
end

--- The item the game's picked recipe makes, or nil (an enchant makes none).
function KeepOnHandBox.PickedItem()
    local pick = ns.EnchantWindow and ns.EnchantWindow.GamePick
        and select(2, pcall(ns.EnchantWindow.GamePick, ns.EnchantWindow))
    if type(pick) ~= "number" then return nil end
    local recipe = ns.Recipes and ns.Recipes:GetAny(pick)
    if type(recipe) ~= "table" then return nil end
    return tonumber(recipe.outputItemID)
end

function KeepOnHandBox:Build(parent)
    if self.frame then
        if self.frame:GetParent() ~= parent then self.frame:SetParent(parent) end
        return self.frame
    end
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetHeight(22)
    self.frame = frame

    local label = Theme.CreateLabel(frame, "small", "text")
    label:SetPoint("LEFT", frame, "LEFT", 0, 0)
    label:SetText(L["Keep on Hand:"])
    self.label = label

    local box = ns.Widgets.CreateNumberBox(frame, {
        width = self.BOX_WIDTH, height = 20, min = 0, max = ns.KeepOnHand and ns.KeepOnHand.MOST or 999,
        allowEmpty = true,
        onChange = function(value)
            if KeepOnHandBox.itemID and ns.KeepOnHand then
                ns.KeepOnHand:Set(KeepOnHandBox.itemID, value)
                KeepOnHandBox.shownKeep = ns.KeepOnHand:Get(KeepOnHandBox.itemID)
            end
        end,
    })
    box:SetPoint("LEFT", label, "RIGHT", 8, 0)
    self.box = box

    local ok, width = pcall(label.GetStringWidth, label)
    frame:SetWidth((ok and tonumber(width) or 90) + 8 + self.BOX_WIDTH)
    frame:Hide()
    return frame
end

function KeepOnHandBox:Place(spot)
    local frame = self.frame
    local key = tostring(spot.parent) .. tostring(spot.track) .. tostring(spot.button)
    if self.placedFor == key then return end
    self.placedFor = key
    frame:ClearAllPoints()
    if spot.track then
        -- On the Track Recipe line, at the pane's left edge.
        local ok, gap = pcall(function() return spot.parent:GetLeft() + 20 - spot.track:GetLeft() end)
        if not ok or type(gap) ~= "number" then gap = -(frame:GetWidth() + 24) end
        frame:SetPoint("LEFT", spot.track, "LEFT", gap, 0)
    elseif spot.button then
        frame:SetPoint("BOTTOMLEFT", spot.button, "TOPLEFT", 0, 6)
    else
        frame:SetPoint("BOTTOMLEFT", spot.parent, "BOTTOMLEFT", 20, 12)
    end
    local okLevel, level = pcall(spot.parent.GetFrameLevel, spot.parent)
    if okLevel and level then pcall(frame.SetFrameLevel, frame, level + 20) end
end

local function Typing(box)
    local edit = box and box.editBox
    return edit and edit.HasFocus and edit:HasFocus()
end

--- Show, hide or fill for how things stand.
function KeepOnHandBox:Refresh()
    local spot = self.open and KeepOnHandBox.FindSpot() or nil
    if spot and ns.KeepOnHand and ns.KeepOnHand.Enabled and not ns.KeepOnHand:Enabled() then spot = nil end
    local itemID = spot and KeepOnHandBox.PickedItem() or nil
    if not itemID then
        if self.frame then self.frame:Hide() end
        self.itemID = nil
        return
    end
    self:Build(spot.parent)
    self:Place(spot)
    local keep = ns.KeepOnHand and ns.KeepOnHand:Get(itemID) or nil
    if (self.itemID ~= itemID or self.shownKeep ~= keep) and not Typing(self.box) then
        self.box:SetValue(keep, true)
    end
    self.itemID, self.shownKeep = itemID, keep
    self.frame:Show()
end

function KeepOnHandBox:Hook()
    if self.hooked then return end
    local form = Field(Field(_G.ProfessionsFrame, "CraftingPage"), "SchematicForm")
    local again = function() KeepOnHandBox:Soon() end
    if form and type(hooksecurefunc) == "function" and type(form.Init) == "function" then
        if pcall(hooksecurefunc, form, "Init", again) then self.hooked = true end
    end
end

function KeepOnHandBox:Soon()
    if self.waiting then return end
    self.waiting = true
    C_Timer.After(0.05, function()
        KeepOnHandBox.waiting = nil
        KeepOnHandBox:Refresh()
    end)
end

--- A light look while the window is open: one pick read, kept answers.
function KeepOnHandBox:Watch()
    local watcher = self.watcher or CreateFrame("Frame")
    self.watcher = watcher
    local elapsed = 0
    watcher:SetScript("OnUpdate", function(_, step)
        elapsed = elapsed + step
        if elapsed < KeepOnHandBox.LOOK then return end
        elapsed = 0
        if not KeepOnHandBox.open then watcher:SetScript("OnUpdate", nil) end
        KeepOnHandBox:Refresh()
    end)
end

function KeepOnHandBox:OnEnable()
    ns.RegisterEvent(self, "TRADE_SKILL_SHOW", function()
        KeepOnHandBox.open = true
        KeepOnHandBox:Hook()
        KeepOnHandBox:Watch()
        KeepOnHandBox:Soon()
    end)
    ns.RegisterEvent(self, "TRADE_SKILL_CLOSE", function()
        KeepOnHandBox.open = nil
        KeepOnHandBox:Refresh()
    end)
end
