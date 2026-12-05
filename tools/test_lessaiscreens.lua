-- The screens the owner approved on 2026-12-04 to look less like stock
-- design: no rows of number tiles, no "a · b · c" strings, notes on hovers.
-- This guards each screen once it is built, so an old look can't creep back.

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-58s %-12s %s", label, tostring(got), ok and "ok" or ("WRONG, wanted " .. tostring(want))))
end

local function Source(file)
    local handle = assert(io.open(lfs_cwd .. "/" .. file, "r"))
    local text = handle:read("*a")
    handle:close()
    return text
end

local function Code(file)
    -- Comments out, so a note about the old look doesn't count.
    return (Source(file):gsub("%-%-%[%[.-%]%]", ""):gsub("%-%-[^\n]*", ""))
end

print("no dotted strings")
for _, file in ipairs({ "UI/Tab_Queue.lua", "UI/CraftPanel.lua", "UI/Tab_Stats.lua",
    "UI/Tab_Profit.lua", "UI/Tab_LevelUp.lua", "UI/Tab_Prices.lua",
    "UI/RecipeBookView.lua", "UI/YourTimeView.lua",
    "UI/Tab_Deals.lua", "UI/DealsWrits.lua", "UI/Tab_Characters.lua", "UI/BankView.lua",
    "UI/MailReport.lua", "UI/EnchantWindow.lua" }) do
    check(file, Code(file):find("·", 1, true) == nil, true)
end

print("no tiles")
check("Sales By item has no tiles", Code("UI/Tab_Sales.lua"):find("tiles", 1, true) == nil, true)
check("Stats has no tiles", Code("UI/Tab_Stats.lua"):find("CreateTile", 1, true) == nil, true)

print("second lines gone")
check("Your Time has no tagline",
    Code("UI/YourTimeView.lua"):find("Gold an hour of your time", 1, true) == nil, true)
check("Recipe Book has no long Sells for label",
    Code("UI/RecipeBookView.lua"):find("Sells for, after the cut", 1, true) == nil, true)
check("Disenchanting leads with Disenchant:",
    Code("UI/Tab_Disenchanting.lua"):find('L["Disenchant:"]', 1, true) ~= nil, true)

check("Shopping Lists has no click-a-list helper",
    Code("UI/ShoppingListsView.lua"):find("Click a list to open it.", 1, true) == nil, true)
check("Deals has no verdict on show", Code("UI/Tab_Deals.lua"):find("block.verdict:Hide()", 1, true) ~= nil, true)

check("Welcome has no glow", Code("UI/Welcome.lua"):find("Theme.Halo", 1, true) == nil, true)
check("Goal Reached has no title", Code("UI/GoldGoal.lua"):find('title = L["Tradeskills"]', 1, true) == nil, true)
check("Mail tally has no side stripe", select(2, Code("UI/MailReport.lua"):gsub("AccentStripe", "")) == 1, true)

print("short sentences")
local ns = {}
assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
local Util = ns.Util
check("each piece a sentence", Util.Sentences("you make this for Ann", "ready to craft"),
    "You make this for Ann. Ready to craft.")
check("empty pieces left out", Util.Sentences("", "paused", nil), "Paused.")
check("a stop is not doubled", Util.Sentences("Done."), "Done.")

print("")
print(string.format("%d passed, %d failed", passed, failed))
assert(failed == 0, "less AI screens checks failed")
