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
for _, file in ipairs({ "UI/Tab_Queue.lua", "UI/CraftPanel.lua", "UI/Tab_Stats.lua" }) do
    check(file, Code(file):find("·", 1, true) == nil, true)
end

print("no tiles")
check("Sales By item has no tiles", Code("UI/Tab_Sales.lua"):find("tiles", 1, true) == nil, true)
check("Stats has no tiles", Code("UI/Tab_Stats.lua"):find("CreateTile", 1, true) == nil, true)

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
