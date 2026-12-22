-- Blackthornes Tradeskills -- UI/Tab_Settings.lua
-- Tradeskills' settings live in the one Settings window (UI/OneSettings.lua,
-- the owner said build it, 2026-12-04); its pages are in
-- UI/SettingsOnePages.lua. What stays here: the Settings tab, which opens
-- that window, the typed commands, Set Default, the choices every
-- Blackthornes addon shares, and the Join.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Theme = ns.Theme
local Widgets = ns.Widgets

local UI = ns.UI

--- A button as wide as its words, so a long word never ends in "...".
local function FitButton(button)
    local width = Theme.TextWidth(button.label)
    local have = button:GetWidth()
    if width and type(have) == "number" and width + 16 > have then
        button:SetWidth(math.ceil(width) + 16)
    end
end

-- UI:OpenSettings, the old page names and UI:RefreshSettings are in
-- UI/Main.lua, so every window can reach them.

--------------------------------------------------------------------------------
-- Clear price data and Reset to defaults, typed (the owner, 2026-10-15)
--------------------------------------------------------------------------------

--- Delete every stored price for this realm. The other realms keep their
--- prices, so they keep their scan times and sizes too.
-- Mute All Sounds: kept in this addon's settings and told to every sister.
function UI:SetMuteSounds(on)
    on = on == true
    local at = ns.SharedChoices and ns.SharedChoices:SetMute(on) or nil
    if ns.Config then
        ns.Config:Set("muteSounds", on)
        ns.Config:Set("muteSoundsAt", at)
    end
    UI:RefreshSettings()
end

function UI:ClearPriceData()
    local realmKey = ns.Config:GetRealmKey()
    ns.db.prices[realmKey] = {}
    if type(ns.db.neutralPrices) == "table" then ns.db.neutralPrices[realmKey] = nil end
    ns.db.lastFullScan = nil
    -- The page-limit stamp too: a big auction house only ever has that one,
    -- and left behind it went on saying "scanned 3h ago" over no prices.
    for _, field in ipairs({ "lastFullScanByRealm", "lastCappedScanByRealm",
                             "sweepSeenByRealm", "sweepRefusedByRealm" }) do
        if ns.db[field] then
            ns.db[field][realmKey] = nil
            ns.db[field][realmKey .. "#neutral"] = nil
        end
    end
    ns.Print(L["price data cleared for this realm"])
    if UI.RefreshActiveTab then UI:RefreshActiveTab() end
    if UI.UpdateHeader then UI:UpdateHeader() end
end

--- Settings a reset leaves alone (the owner said build Tradeskills Settings:
--- Set Default, 2026-11-23): the ALL ADDONS choices, shared by all five and
--- changed in the others too when changed here; small windows' spots; and
--- the characters and account names picked, which are kept like data.
UI.RESET_KEEPS = {
    textSize = true, windowStyle = true, windowEffects = true,
    goldTrackerX = true, goldTrackerY = true,
    auctionTrackerX = true, auctionTrackerY = true,
    disenchanterName = true, disenchanterGuess = true, linkNames = true,
}

--- Settings with no entry in the defaults (nil is how they start), put back
--- with the rest.
UI.RESET_ALSO = { "tsmPriceSource", "tsmGearPriceSource", "snipeConfirmOver" }

--- Put every setting back to how it started.
function UI:ResetSettings()
    -- Through Config:Set, as every other setting change is, so a session
    -- keeping its settings in the backup store saves these too.
    for key, value in pairs(ns.Config.DEFAULTS.settings) do
        if not UI.RESET_KEEPS[key] then
            if type(value) == "table" then value = CopyTable and CopyTable(value) or value end
            ns.Config:Set(key, value)
        end
    end
    for _, key in ipairs(UI.RESET_ALSO) do
        ns.Config:Set(key, nil)
    end
    -- Switches saved outside DEFAULTS.settings: Keep on Hand starts on,
    -- Don't Craft With Kept Items off, Keep Counts the Bank on. The last two
    -- are shared with Butler, so each is only written when it differs.
    ns.Config:Set("keepOnHandOn", ns.Config.DEFAULTS.keepOnHandOn ~= false)
    if ns.KeepHere and ns.KeepHere:OutOfCrafts() then ns.KeepHere:SetOutOfCrafts(false) end
    if ns.KeepHere and not ns.KeepHere:CountsBank() then ns.KeepHere:SetCountsBank(true) end

    -- What each control does on a change, done for the reset too. Only the
    -- values moved before: queued sub-crafts stayed as they were, the
    -- profession window kept its old values, and a folded side panel grew
    -- to full height with nothing in it.
    ns.Queue:RebuildDependencies()
    ns.Queue:Notify()
    if ns.RecipeValue then ns.RecipeValue:Refresh() end
    if ns.Columns then ns.Columns:Reload() end
    if UI.ApplyScale then UI:ApplyScale() end
    for _, panel in ipairs({ ns.PostPanel, ns.CraftPanel }) do
        if panel and panel.frame then
            ns.Collapse.Apply(panel.frame)
            panel:ApplyHeight()
            panel:Refresh()
        end
    end

    ns.Print(L["Every Tradeskills setting is back to how it started."])
    if UI.RefreshActiveTab then UI:RefreshActiveTab() end
end

--- How long the red Confirm waits for the second click, in seconds.
UI.RESTORE_CONFIRM_SECONDS = 4

--- Grey the old disenchant results buttons when there is nothing to move.
function UI:RefreshSettingsPlain()
    UI:RefreshSettings()
end

--- True when the typed words are "confirm".
local function Confirmed(args)
    return (args or ""):lower():match("^%s*confirm%s*$") ~= nil
end

--- Turns "Gold an Hour:" on or off and redraws what shows it.
function UI:SetGoldAnHour(on)
    ns.Config:Set("profitGoldAnHour", on == true)
    UI:RefreshSettings()
    if UI.RefreshActiveTab then UI:RefreshActiveTab() end
end

ns.RegisterCommand("goldhour", L["show gold an hour for buying the parts or making them (on/off)"], function(args)
    local argument = (args or ""):lower():match("^%s*(.-)%s*$")
    local on
    if argument == "on" then on = true
    elseif argument == "off" then on = false
    else on = ns.Config:Get("profitGoldAnHour") ~= true end
    UI:SetGoldAnHour(on)
    ns.Print(on and L["Gold an hour is on. The Profit tab shows whether buying the parts or making them earns more."]
        or L["Gold an hour is off."])
end)

-- These delete data, so they are typed and never a Settings button.
ns.RegisterCommand("mute", L["turn every Blackthornes sound off or back on (on/off)"], function(args)
    local argument = (args or ""):lower():match("^%s*(.-)%s*$")
    local on
    if argument == "on" then on = true
    elseif argument == "off" then on = false
    else on = not (ns.Muted and ns.Muted()) end
    UI:SetMuteSounds(on)
    ns.Print(on and L["All Blackthornes sounds are off. /bts mute off turns them back on."]
        or L["Blackthornes sounds are back on."])
end)

ns.RegisterCommand("clearprices", L["delete every saved price on this realm (add confirm)"], function(args)
    if not Confirmed(args) then
        ns.Print(L["This deletes every saved price on this realm. Type /bts clearprices confirm to do it."])
        return
    end
    UI:ClearPriceData()
end)

ns.RegisterCommand("reset", L["put every setting back to how it started (add confirm)"], function(args)
    if not Confirmed(args) then
        ns.Print(L["This puts every setting back to how it started. Type /bts reset confirm to do it."])
        return
    end
    UI:ResetSettings()
end)

-- Settings stays last on the tab strip; a click opens the one Settings
-- window and the tab showing stays up (UI/Main.lua, `opensWindow`).
UI:RegisterTab({
    key = "settings",
    text = L["Settings"],
    order = 12,
    opensWindow = function() UI:OpenSettings() end,
})

--------------------------------------------------------------------------------
-- Choices every Blackthornes addon shares (UI/SharedChoices.lua): a change
-- made in a sister is written here the way this addon writes it itself.
--------------------------------------------------------------------------------

--- A choice made in a sister (or on the one Settings window), written here
--- the way this addon writes it itself, without telling the others again.
local function WriteShared(choice, value)
    if not ns.db then return end
    if choice == "textSize" then
        if ns.Theme.TEXT_STEPS and ns.Theme.TEXT_STEPS[value] then ns.Config:Set("textSize", value) end
    elseif choice == "windowStyle" then
        if value == "glass" or value == "titanforged" or value == "blizzard" then ns.Config:Set("windowStyle", value) end
    elseif choice == "effects" then
        if value == "full" or value == "subtle" or value == "off" then ns.Config:Set("windowEffects", value) end
    elseif choice == "useTomTom" then
        if ns.TomTom then ns.TomTom:SetOn(value and true or false) end
    elseif choice == "arrowBy" then
        if ns.Polestar then ns.Polestar:SetBy(value) end
    elseif choice == "arrowRoute" then
        if ns.Travel then ns.Travel:SetOn(value and true or false) end
    elseif choice == "arrowTeleports" then
        if ns.Travel and ns.Travel.SetTeleports then ns.Travel:SetTeleports(value and true or false) end
    elseif choice == "arrowDanger" then
        if ns.Travel and ns.Travel.SetDanger then ns.Travel:SetDanger(value and true or false) end
    elseif choice == "arrowTrail" then
        if ns.Travel and ns.Travel.SetTrail then ns.Travel:SetTrail(value and true or false) end
    elseif choice == "arrowCorpse" then
        if ns.Travel and ns.Travel.SetCorpse then ns.Travel:SetCorpse(value and true or false) end
    elseif choice == "arrowSize" then
        if ns.WayArrowUI then ns.WayArrowUI:SetSize(value) end
    elseif choice == "muteSounds" then
        ns.Config:Set("muteSounds", value == true)
        ns.Config:Set("muteSoundsAt", ns.SharedChoices.board.mute and ns.SharedChoices.board.mute.at)
    end
    if ns.UI and ns.UI.RefreshActiveTab then pcall(ns.UI.RefreshActiveTab, ns.UI) end
end
UI.WriteShared = WriteShared

if ns.SharedChoices then
    ns.SharedChoices:Join("Tradeskills", WriteShared, function()
        if not ns.db or not ns.db.settings then return nil end
        return ns.db.settings.muteSounds == true, ns.db.settings.muteSoundsAt
    end)
end

--- Settings on the All Addons pages (the one window's gear).
function UI:OpenAllAddons()
    if ns.OneSettings then ns.OneSettings:Open("all") end
end

--------------------------------------------------------------------------------
-- The one Settings window (UI/OneSettings.lua, the owner said build it,
-- 2026-12-04): Tradeskills joins with how it writes the choices every addon
-- shares, its Set Default, and its rows on the All Addons pages Tooltips,
-- Sounds and Sharing. Every row writes the same saved key it always has.
--------------------------------------------------------------------------------

-- The tooltip lines, in order: the Shift key, the line's own setting (nil
-- for a line with no Off), and what else a change does.
local ONE_TOOLTIP_LINES = {
    { "value", "showValueOnItemTooltips", L["Value:"] },
    { "sales", "tooltipSalesDetails", L["Sales Details:"], L["The sales lines under Demand."] },
    { "trend", "tooltipTrend", L["Price Trend:"], L["How much the price moved from its 7 or 14 day average."] },
    { "recipe", "showRecipeValueOnTooltips", L["Recipe Value:"],
        L["On a recipe, shows its cost, what it sells for, and how many crafts pay it back."] },
    { "enchant", "tooltipEnchantCosts", L["Enchant Costs:"], L["On an enchant, shows what each material costs and who knows it."],
        function() if ns.EnchantTooltip and ns.EnchantTooltip.Forget then ns.EnchantTooltip:Forget() end end },
    { "disenchant", "tooltipDisenchantResults", L["Disenchant Results:"],
        L["On gear you can disenchant, shows what it can break into and the chance of each."] },
    { "crate", "tooltipCrateCosts", L["Crate Costs:"] },
    { "bought", "tooltipBoughtFor", L["Bought For:"], L["What you last paid for an item on the auction house."] },
    { "usedin", "tooltipUsedIn", L["Used In Recipes:"],
        L["Shows which professions use a material and how many of your recipes need it."] },
    { "worthmore", "tooltipWorthMore", L["Worth More As:"],
        L["On a material, shows a craft you know that is worth more than selling it."] },
}

local function LineOn(spec)
    return spec[2] == nil or ns.Config:Get(spec[2]) ~= false
end

local function ApplyLine(spec, mode)
    local setting, after = spec[2], spec[5]
    ns.TooltipShift:Apply(mode, spec[1], LineOn(spec), setting and function(on)
        ns.Config:Set(setting, on)
        if after then after() end
    end or nil)
end

--- A Test button left of a row's control.
local function TestButton(row, play)
    local button = Widgets.CreateButton(row, L["Test"], play, { width = 60, height = 20 })
    button:SetPoint("RIGHT", row.control, "LEFT", -8, 0)
    FitButton(button)
    return button
end

UI.OneSettingsParts = {
    tooltips = function(kit)
        local Shift = ns.TooltipShift
        local names = Shift.NAMES
        kit:Pick(L["All Lines:"], L["Sets every line below at once."], {
            { text = names[Shift.OFF], value = Shift.OFF },
            { text = names[Shift.SHIFT], value = Shift.SHIFT },
            { text = names[Shift.ALWAYS], value = Shift.ALWAYS },
        }, function()
            local common
            for _, spec in ipairs(ONE_TOOLTIP_LINES) do
                if spec[2] then
                    local mode = Shift:Mode(LineOn(spec), spec[1])
                    if common == nil then common = mode elseif common ~= mode then return nil end
                end
            end
            return common
        end, function(mode)
            for _, spec in ipairs(ONE_TOOLTIP_LINES) do
                if not (mode == Shift.OFF and not spec[2]) then ApplyLine(spec, mode) end
            end
            kit:Sync()
        end)
        for _, spec in ipairs(ONE_TOOLTIP_LINES) do
            local choices = {}
            if spec[2] then choices[#choices + 1] = { text = names[Shift.OFF], value = Shift.OFF } end
            choices[#choices + 1] = { text = names[Shift.SHIFT], value = Shift.SHIFT }
            choices[#choices + 1] = { text = names[Shift.ALWAYS], value = Shift.ALWAYS }
            kit:Pick(spec[3], spec[4], choices,
                function() return Shift:Mode(LineOn(spec), spec[1]) end,
                function(mode)
                    ApplyLine(spec, mode)
                    kit:Sync()
                end)
            -- Under Disenchant Results, set in a little (a player asked, 2026-12-13).
            if spec[1] == "disenchant" then
                local every = kit:Switch(L["On Every Character:"],
                    L["Shows disenchant results on characters without Enchanting too."],
                    function() return ns.Config:Get("tooltipDisenchantAllCharacters") == true end,
                    function(on)
                        ns.Config:Set("tooltipDisenchantAllCharacters", on)
                        if ns.ItemTooltip and ns.ItemTooltip.ForgetLines then ns.ItemTooltip:ForgetLines() end
                    end)
                if every and every.label then
                    every.label:ClearAllPoints()
                    every.label:SetPoint("LEFT", 32, 0)
                end
            end
        end
        -- Under Worth More As, set in a little (a Discord ask, 2026-12-06).
        local minimums = kit:Switch(L["Use My Minimums:"],
            L["Worth More As shows only crafts that make your Minimum Profit and Minimum Margin."],
            function() return ns.Config:Get("tooltipWorthMoreMinimums") == true end,
            function(on)
                ns.Config:Set("tooltipWorthMoreMinimums", on)
                if ns.ItemTooltip and ns.ItemTooltip.ForgetLines then ns.ItemTooltip:ForgetLines() end
                if ns.PostPanel and ns.PostPanel.Refresh then pcall(ns.PostPanel.Refresh, ns.PostPanel) end
            end)
        if minimums and minimums.label then
            minimums.label:ClearAllPoints()
            minimums.label:SetPoint("LEFT", 32, 0)
        end

        kit:Section(L["Profession Window"])
        kit:Switch(L["Value:"], L["Beside each recipe's name."],
            function() return ns.Config:Get("showValueInProfessionWindow") ~= false end,
            function(on)
                ns.Config:Set("showValueInProfessionWindow", on)
                if ns.RecipeValue then ns.RecipeValue:Refresh() end
            end)
        kit:Switch(L["Craft Cost and Profit:"], L["Profit beside each recipe, and material cost when you pick one."],
            function() return ns.Config:Get("craftProfitInProfessionWindow") ~= false end,
            function(on)
                ns.Config:Set("craftProfitInProfessionWindow", on)
                if ns.RecipeValue then ns.RecipeValue:Refresh() end
                if ns.CraftProfitCard then ns.CraftProfitCard:Refresh() end
            end)
        kit:Switch(L["Enchant Window:"], nil,
            function() return ns.Config:Get("enchantWindow") == true end,
            function(on)
                if ns.EnchantWindow then ns.EnchantWindow:SetOn(on) else ns.Config:Set("enchantWindow", on) end
            end)
        kit:Switch(L["Enchant by the Sheet:"], nil,
            function() return ns.Config:Get("enchantBySheet") == true end,
            function(on)
                if ns.EnchantSheet then ns.EnchantSheet:SetOn(on) else ns.Config:Set("enchantBySheet", on) end
            end)
    end,

    sounds = function(kit)
        local function SaleSound()
            if ns.Config:Get("saleAlarm") == false then return "off" end
            return ns.SaleAlarm and ns.SaleAlarm:Sound() or "register"
        end
        local saleRow = kit:Pick(L["An Auction Sells:"], L["Plays a sound when one of your auctions sells."], {
            { text = L["Cash register"], value = "register" },
            { text = L["Coins"], value = "coins" },
            { text = L["Raid warning"], value = "raid" },
            { text = L["Off"], value = "off" },
        }, SaleSound, function(value)
            if value == "off" then
                ns.Config:Set("saleAlarm", false)
                return
            end
            ns.Config:Set("saleAlarm", true)
            ns.Config:Set("saleSound", value)
            if ns.SaleAlarm then ns.SaleAlarm:Play(value) end
        end)
        TestButton(saleRow, function()
            local value = SaleSound()
            if ns.SaleAlarm then ns.SaleAlarm:Play(value ~= "off" and value or nil) end
        end)

        local function SoundRow(key, label, hover, test)
            local row = kit:Switch(label, hover, function()
                if key == "queueDoneSound" then return ns.Config:Get(key) == true end
                return ns.Config:Get(key) ~= false
            end, function(on) ns.Config:Set(key, on) end)
            if test then TestButton(row, test) end
        end
        SoundRow("scanSounds", L["A Scan Finishes:"],
            L["A chime when a scan finishes, and another when it finds disenchant or vendor deals."])
        SoundRow("mailReportSound", L["Mail Report:"],
            L["The coins as the mail report counts up, and the fanfare on a new record."])
        SoundRow("craftDoneSound", L["Crafting Finishes:"], L["A chime when a run of two or more crafts is done."])
        SoundRow("queueDoneSound", L["Queue Done Sound:"],
            L["Plays a short sound when the last craft in the queue is made."],
            function()
                if ns.Crafting then pcall(ns.PlaySoundFile, ns.Crafting.QUEUE_DONE_SOUND, "Master") end
            end)
        SoundRow("bagsFullSound", L["Bags Are Full:"], L["A warning the moment your last free bag slot fills."])
        SoundRow("disenchantSound", L["Disenchant Finds:"], L["A chime when a disenchant turns up something new or lucky."])
        SoundRow("altCraftSound", L["Cheaper on an Alt:"],
            L["A coin when another of your characters can make a material for less."])
        SoundRow("goalSound", L["Farmer Goal Set:"], L["A cheer when Set goal on the Gather tab makes a Farmer goal."])
        SoundRow("goldTrackerSound", L["Goblin Gold:"],
            L["Coins at each tenth of your gold goal, and a cheer when you reach it."],
            function() if ns.GoldGoalUI then ns.GoldGoalUI.Play("step") end end)
        SoundRow("statsCheer", L["Best Week of Sales:"],
            L["A cheer on the Stats tab when an item has its best week of sales yet, once a week."],
            function()
                local kit_ = type(SOUNDKIT) == "table" and SOUNDKIT.IG_QUEST_LIST_COMPLETE or 878
                pcall(ns.PlaySound or PlaySound, kit_, "Master")
            end)
    end,

    sharing = function(kit)
        kit:Box(L["Your Other Account:"],
            L["Type your other account's characters, first and last name, with commas. Type this character's name over there too."],
            L["Character names"],
            function() return ns.Config:Get("linkNames") or "" end,
            function(text)
                if ns.AccountLink then
                    ns.AccountLink:SetNames(text)
                    ns.AccountLink:Check()
                end
                kit:Sync()
            end)
        local function ShareRow(key, label, hover, offByDefault)
            kit:Switch(label, hover, function()
                if offByDefault then return ns.Config:Get(key) == true end
                return ns.Config:Get(key) ~= false
            end, function(on)
                ns.Config:Set(key, on)
                if key == "linkShareSales" and on and ns.AccountLink then ns.AccountLink:AskAgain() end
                if key == "linkShareLists" and ns.AccountLink then ns.AccountLink:ListsTicked(on) end
            end)
        end
        ShareRow("linkShareRecipes", L["Share Recipes:"], L["Your characters' professions and recipes."])
        ShareRow("linkShareBags", L["Share Bags, Bank and Mail:"], L["What your characters carry, bank and have in the mail."])
        ShareRow("linkShareGold", L["Share Gold:"], L["How much gold each of your characters has."])
        ShareRow("linkShareAuctions", L["Share Auctions:"], L["What your characters have listed, so Keep in stock counts it."])
        ShareRow("linkShareQueue", L["Share Craft Queue:"],
            L["What your queued crafts still need, so your other account knows what to mail."], true)
        ShareRow("linkShareSales", L["Share Sales:"], L["What your other account sold, so your Sales tab shows both."], true)
        ShareRow("linkShareLists", L["Share Shopping Lists:"], L["Your shopping lists, so your other account can buy for you."], true)
        kit:Button(L["Sync Now:"], L["Contact your other account now and swap anything that changed"], L["Sync"], function()
            if ns.AccountLink then ns.AccountLink:Check() end
            ns.Print(L["asked your other account for anything new"])
        end)
        kit:Note(function() return ns.AccountLink and ns.AccountLink:LastSyncedText() or "" end)
        kit:Note(function() return ns.AccountLink and ns.AccountLink:Describe() or "" end)

        kit:Switch(L["Guild Prices:"],
            L["Swaps scans with guildmates who use Tradeskills. The newest scan is used, yours or theirs."],
            function() return ns.Config:Get("guildPrices") == true end,
            function(on) ns.Config:Set("guildPrices", on) end)
        kit:Note(function() return ns.GuildPrices and ns.GuildPrices:Status() or "" end)
        kit:Switch(L["Guild Crafters:"],
            L["Shows guildmates online who can make a craft. Your guild sees which recipes you know."],
            function() return ns.Config:Get("guildCrafters") == true end,
            function(on)
                if ns.GuildCrafters then ns.GuildCrafters:SetOn(on) else ns.Config:Set("guildCrafters", on) end
            end)
        kit:Switch(L["Realm Prices:"], L["Swaps auction prices with Tradeskills players on your realm. Your own scans win."],
            function() return ns.Config:Get("realmPrices") ~= false end,
            function(on)
                if ns.RealmPrices then ns.RealmPrices:SetOn(on) else ns.Config:Set("realmPrices", on) end
            end)
        kit:Note(function() return ns.RealmPrices and ns.RealmPrices:Describe() or "" end)
        kit:Switch(L["New Prices in Chat:"], nil,
            function() return ns.Config:Get("sharedChatNotice") == true end,
            function(on) ns.Config:Set("sharedChatNotice", on) end)

        -- Sending your own disenchants and recipe skills to Blackthornes
        -- (Logic/Contribute.lua): off until turned on, North America only.
        -- It sat on the old About page and was left out when those pages
        -- went (found 2026-12-05); Farmer and Equipment keep theirs here.
        if ns.Contribute and ns.Contribute:InRegion() then
            kit:Switch(L["Share your data with Blackthornes to improve the Tradeskills AddOn."], nil,
                function() return ns.Config:Get("shareData") == true end,
                function(on) ns.Contribute:SetOn(on) end)
        end
    end,
}

-- The shared choices as Tradeskills keeps them, under its own names.
local ONE_KEYS = { textSize = "textSize", windowStyle = "windowStyle", effects = "windowEffects" }

if ns.OneSettings then
    ns.OneSettings:Join("tradeskills", {
        name = "Tradeskills",
        order = 2,
        icon = [[Interface\Icons\Trade_BlackSmithing]],
        db = function() return ns.db end,
        get = function(choice)
            if not (ns.db and ns.Config) then return nil end
            if ONE_KEYS[choice] then return ns.Config:Get(ONE_KEYS[choice]) end
            if choice == "windowScale" then
                local scale = UI.GetWindowScale and UI:GetWindowScale() or 1
                return math.floor(scale * 100 + 0.5)
            end
            if choice == "arrowSize" then return ns.WayArrowUI and ns.WayArrowUI.Size() or nil end
            return ns.db[choice]
        end,
        write = WriteShared,
        set = function(choice, value)
            if not ns.db then return end
            if choice == "windowScale" then
                if UI.SetWindowScale then UI:SetWindowScale(value / 100) end
            elseif choice == "oneWindow" then
                if ns.TSTabs then ns.TSTabs:SetOneWindow(value == true) end
            elseif choice == "resetWindows" then
                UI:ResetAllWindows()
            end
        end,
        restore = function() UI:ResetSettings() end,
        restoreLabel = L["Tradeskills Settings:"],
        restoreHover = L["Puts Tradeskills' settings back to how they started. Your prices, queue, sales and recipes stay."],
        parts = UI.OneSettingsParts,
        -- Tradeskills' own pages, in UI/SettingsOnePages.lua.
        pages = UI.ONE_PAGES,
        page = function(pageKey, kit)
            local build = UI.OnePage and UI.OnePage[pageKey]
            if build then build(kit) end
        end,
    })
end
