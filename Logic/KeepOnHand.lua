-- Blackthornes Tradeskills -- Logic/KeepOnHand.lua
-- Keep on Hand (a player asked on Discord, the owner said build it,
-- 2026-12-05): a number set on a recipe's item. When the characters on
-- this realm and side hold fewer, plus what is already queued for it, the
-- rest goes on the craft queue by itself.
--
-- Saved account wide as `keepOnHand[itemID] = count` (never rename). No
-- number means off for that item. It is apart from the auction house's
-- Keep in Stock: that one refills after a sale, this one keeps copies for
-- the player's own use.
--
-- Counted: bags, bank and mail of the character playing, live; bags, bank
-- and mail of every other character on this realm and side as last seen
-- (Queue:HeldBy); and crafts already queued that make it. Looked at a
-- moment after the bags settle (Inventory's snapshot hands over what
-- moved), only for items with a number, and never while the client won't
-- say who is playing. It only ever adds to the queue; it never takes a
-- row off.
--
-- Queued rows show Keep on their AH/DE/Vendor button (QueueActions), and
-- the auction house's Sell list holds back what the keep needs here
-- (Posting, KeepOnHand:HoldHere). Butler's verdicts hold the same copies
-- (KeepOnHand:Here), and mail to another character for a craft leaves
-- them too (KeepHere:Kept reads KeepOnHand:KeptHere).

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local KeepOnHand = ns.NewModule("KeepOnHand")

KeepOnHand.MOST = 999
-- How long after the bags settle to look: the queue's own count of what
-- was crafted runs off the same bag change and must go first.
KeepOnHand.WAIT = 2

--------------------------------------------------------------------------------
-- The saved numbers
--------------------------------------------------------------------------------

local function Saved(create)
    if type(ns.db) ~= "table" then return nil end
    local all = ns.db.keepOnHand
    if type(all) ~= "table" then
        if not create then return nil end
        all = {}
        ns.db.keepOnHand = all
    end
    return all
end

--- False when the player switched Keep on Hand off in Settings (saved as
--- `keepOnHandOn`, never rename; on unless set to false).
function KeepOnHand:Enabled()
    local ok, value = pcall(function() return ns.Config:Get("keepOnHandOn") end)
    return not ok or value ~= false
end

--- How many of this item to keep on hand, or nil when none is set.
function KeepOnHand:Get(itemID)
    local all = Saved(false)
    local count = all and itemID and tonumber(all[itemID])
    if not count or count <= 0 then return nil end
    return math.floor(count)
end

--- Set how many to keep. nil, 0 or less takes the item off.
function KeepOnHand:Set(itemID, count)
    itemID = tonumber(itemID)
    if not itemID then return false end
    count = tonumber(count)
    if count and (count ~= count or count == math.huge) then count = nil end
    local all = Saved(true)
    if not all then return false end
    local before = all[itemID]
    if not count or count < 1 then
        all[itemID] = nil
    else
        all[itemID] = math.min(self.MOST, math.floor(count))
        self:Soon({ [itemID] = true })
    end
    -- Butler holds what the keep needs (KeepOnHand:Here) and keeps each
    -- answer until told: an open Butler window caught up only on the next
    -- bag change (2026-12-08).
    if all[itemID] ~= before and ns.Queue and ns.Queue.TellButlerSoon then
        pcall(ns.Queue.TellButlerSoon, ns.Queue)
    end
    if ns.UI and ns.UI.OnQueueUpdated then pcall(ns.UI.OnQueueUpdated, ns.UI) end
    return true
end

--------------------------------------------------------------------------------
-- Counting
--------------------------------------------------------------------------------

local function PerCraft(recipe)
    return math.max(1, (recipe and tonumber(recipe.quantityMin)) or 1)
end

--- How many queued crafts will make. Sub-crafts are used up in another
--- craft, so they are not stock.
function KeepOnHand:Queued(itemID)
    local total = 0
    if not (ns.Queue and ns.Recipes) then return 0 end
    for _, entry in ipairs(ns.Queue:GetAll()) do
        if not entry.isDependency then
            local recipe = ns.Recipes:GetAny(entry.recipeID)
            if recipe and recipe.outputItemID == itemID then
                total = total + (tonumber(entry.quantity) or 0) * PerCraft(recipe)
            end
        end
    end
    return total
end

--- Held by every other character this one can mail: the same realm and
--- side (Characters:InReach), never an old record of the one playing.
function KeepOnHand:HeldByOthers(itemID)
    local total = 0
    local characters = ns.Characters
    local records = ns.db and type(ns.db.characters) == "table" and ns.db.characters
    if not records or not (ns.Queue and ns.Queue.HeldBy) then return 0 end
    local selfKey = ns.Config:GetCharacterKey()
    for key in pairs(records) do
        local playing = characters and characters:IsPlaying(key) or (not characters and key == selfKey)
        local reach = not characters or not characters.InReach or characters:InReach(key)
        if not playing and reach then
            local ok, held = pcall(ns.Queue.HeldBy, ns.Queue, key, itemID)
            if ok and tonumber(held) then total = total + held end
        end
    end
    return total
end

--- What the character playing holds: bags, bank and mail.
function KeepOnHand:HeldHere(itemID)
    local inventory = ns.Inventory
    if not (inventory and inventory.GetOwnedCount) then return 0 end
    local ok, held = pcall(inventory.GetOwnedCount, inventory, itemID)
    return ok and tonumber(held) or 0
end

--- Everything held on this realm and side.
function KeepOnHand:Have(itemID)
    return self:HeldHere(itemID) + self:HeldByOthers(itemID)
end

--- How many more to make: the keep, less what is held and queued.
function KeepOnHand:Short(itemID)
    local keep = self:Get(itemID)
    if not keep then return 0 end
    return math.max(0, keep - self:Have(itemID) - self:Queued(itemID))
end

--- Can the client say who is playing? With no readable GUID nothing is
--- queued (one key per character).
function KeepOnHand.KnowsWhoIsPlaying()
    local ok, guid = pcall(function()
        local value = UnitGUID("player")
        if type(value) == "string" and value ~= "" then return value .. "" end
    end)
    return ok and type(guid) == "string" and guid:find("^Player%-") ~= nil
end

--------------------------------------------------------------------------------
-- Queueing
--------------------------------------------------------------------------------

local function ItemLink(itemID, recipe)
    local Util = ns.Util
    local ok, _, link = pcall(function()
        local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        return get(itemID)
    end)
    if ok and type(link) == "string" and link ~= "" then return link end
    local name = Util and Util.GetItemName and Util.GetItemName(itemID, recipe and recipe.name)
    return "[" .. tostring(name or (recipe and recipe.name) or itemID) .. "]"
end

--- The recipe to queue for an item: one the character playing knows, else
--- one known by a character it can mail (Characters:InReach). A craft
--- already queued for the item comes first when one of them knows it.
---
--- The numbers are account wide. A character whose only crafter was on
--- the other side or another realm queued crafts that could never reach
--- it, and again each time the crafter made them (2026-12-06). With no
--- maker in reach nothing is queued.
--- @return recipeID, recipe; or nil
function KeepOnHand:MakerInReach(itemID)
    local recipes = ns.Recipes
    if not (recipes and itemID) then return nil end
    local known, first = {}, nil
    local function Take(recipeID, recipe)
        if type(recipe) == "table" and recipe.outputItemID == itemID and recipeID and not known[recipeID] then
            known[recipeID] = recipe
            if not first or tostring(recipeID) < tostring(first) then first = recipeID end
        end
    end
    for recipeID, recipe in pairs(recipes:GetAll() or {}) do Take(recipeID, recipe) end
    if not first then
        local characters = ns.Characters
        local records = ns.db and type(ns.db.characters) == "table" and ns.db.characters or {}
        for key, record in pairs(records) do
            local reach = false
            if characters and characters.InReach then
                local ok, can = pcall(characters.InReach, characters, key)
                reach = ok and can == true
            end
            if reach and type(record) == "table" and type(record.recipes) == "table" then
                for recipeID, recipe in pairs(record.recipes) do
                    Take(type(recipe) == "table" and recipe.recipeID or recipeID, recipe)
                end
            end
        end
    end
    if not first then return nil end
    if ns.Queue then
        for _, entry in ipairs(ns.Queue:GetAll()) do
            if not entry.isDependency and known[entry.recipeID] then return entry.recipeID, known[entry.recipeID] end
        end
    end
    return first, known[first]
end

--- Queue the shortfall of one item. Returns how many items it queued.
function KeepOnHand:Top(itemID)
    local keep = self:Get(itemID)
    if not keep or not ns.Queue then return 0 end
    local short = self:Short(itemID)
    if short <= 0 then return 0 end
    local recipeID, recipe = self:MakerInReach(itemID)
    if not recipeID then return 0 end
    local crafts = math.ceil(short / PerCraft(recipe))
    if not ns.Queue:Add(recipeID, crafts, { keepOnHand = true }) then return 0 end
    local made = crafts * PerCraft(recipe)
    if ns.Config:Get("craftChat") ~= false then
        ns.Print(L.Format("queued %d %s to keep %d on hand.", made, ItemLink(itemID, recipe), keep))
    end
    return made
end

--- Look at the items that moved (every kept item when nil) and queue what
--- is short. Returns how many items it queued in all.
function KeepOnHand:Check(changed)
    if not self:Enabled() then return 0 end
    local all = Saved(false)
    if not all or next(all) == nil then return 0 end
    if not self.KnowsWhoIsPlaying() then return 0 end
    local total = 0
    for itemID in pairs(all) do
        if changed == nil or changed[itemID] then
            local ok, made = pcall(self.Top, self, itemID)
            if ok and tonumber(made) then total = total + made end
        end
    end
    return total
end

local function Casting()
    local ok, name = pcall(function() return UnitCastingInfo and UnitCastingInfo("player") end)
    return ok and name ~= nil
end

--- Look once, a moment from now, at everything that moved by then.
function KeepOnHand:Soon(changed)
    if not self:Enabled() then return end
    local all = Saved(false)
    if not all or next(all) == nil then return end
    self.pending = self.pending or {}
    local any = false
    for itemID in pairs(changed or all) do
        if all[itemID] then self.pending[itemID] = true; any = true end
    end
    if not any or self.timer then return end
    if not (C_Timer and C_Timer.After) then return end
    self.timer = true
    local function Look()
        -- A craft still casting lands its item soon: wait for it.
        if Casting() then C_Timer.After(KeepOnHand.WAIT, Look) return end
        KeepOnHand.timer = nil
        local pending = KeepOnHand.pending
        KeepOnHand.pending = nil
        if pending then KeepOnHand:Check(pending) end
    end
    C_Timer.After(self.WAIT, Look)
end

--- What moved in the bags (Inventory's snapshot).
function KeepOnHand:HoldingsChanged(changed)
    if type(changed) ~= "table" or next(changed) == nil then return end
    self:Soon(changed)
end

--------------------------------------------------------------------------------
-- The Sell list
--------------------------------------------------------------------------------

--- How many of `count` carried copies the auction house's Sell list holds
--- back for the keep: what it still needs after every other copy held on
--- this realm and side. Returns hold and the keep, or 0.
function KeepOnHand:HoldHere(itemID, count)
    count = tonumber(count) or 0
    if count <= 0 then return 0 end
    local need, keep = self:Here(itemID)
    if not need then return 0 end
    return math.min(count, need), keep
end

--------------------------------------------------------------------------------
-- What Butler and this addon's mail hold back
--------------------------------------------------------------------------------

--- How many bag copies the character playing holds for the keep: the keep
--- less every copy held elsewhere on this realm and side (its own bank and
--- mail too). nil when no number is set or Keep on Hand is off. When the
--- client won't say who is playing, the whole keep (holding more is safe).
--- Butler reads it inside a pcall (KeepHere.FromTradeskills), so a mail
--- rule or an alt's want never sends kept copies off (a player asked,
--- 2026-12-08). The second return is the keep.
function KeepOnHand:Here(itemID)
    if not self:Enabled() then return nil end
    local keep = self:Get(itemID)
    if not keep then return nil end
    if not self.KnowsWhoIsPlaying() then return keep, keep end
    local carried = 0
    if ns.Inventory and ns.Inventory.GetBagCount then
        local ok, bags = pcall(ns.Inventory.GetBagCount, ns.Inventory, itemID)
        carried = ok and tonumber(bags) or 0
    end
    local elsewhere = math.max(0, self:Have(itemID) - carried)
    return math.max(0, keep - elsewhere), keep
end

--- How many the character playing keeps in all (bags, bank and mail): the
--- keep less what the other characters on this realm and side hold. 0 for
--- none. KeepHere:Kept takes it, so mail to another character for a craft
--- leaves these copies too.
function KeepOnHand:KeptHere(itemID)
    if not self:Enabled() then return 0 end
    local keep = self:Get(itemID)
    if not keep then return 0 end
    if not self.KnowsWhoIsPlaying() then return keep end
    return math.max(0, keep - self:HeldByOthers(itemID))
end

--------------------------------------------------------------------------------
-- The Settings list
--------------------------------------------------------------------------------

--- Every kept item, by name: { itemID, keep, have, name }.
function KeepOnHand:List()
    local list = {}
    local Util = ns.Util
    for itemID, count in pairs(Saved(false) or {}) do
        local keep = tonumber(count)
        if keep and keep > 0 then
            local name = Util and Util.GetItemName and Util.GetItemName(itemID) or nil
            list[#list + 1] = { itemID = itemID, keep = math.floor(keep), have = self:Have(itemID),
                name = type(name) == "string" and name or tostring(itemID) }
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.itemID < b.itemID
    end)
    return list
end

function KeepOnHand:OnEnable()
    -- Once after logging in, when the bags and mail have been read.
    if C_Timer and C_Timer.After then
        C_Timer.After(15, function() KeepOnHand:Soon(nil) end)
    end
end
