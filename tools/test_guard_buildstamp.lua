-- Guard: what the game said about an item keeps the game build (2026-12-14).
--
-- Forever changes vendor prices between builds: Golem Heart and Maker's
-- Spark went from 2g 50c to 50s in build 71346. The same kind of bug came
-- back twice: a price saved under an old build kept making a losing vendor
-- flip on the Deals tab.
--   * PR 1794: the item facts (itemFacts) kept no build.
--   * The 2026-12-14 panel pass: what a vendor paid in your own sales
--     (vendorPaid) kept no build either, and beat the item facts.
--
-- What must hold, so it can't come back:
--   1. Each saved table of game facts is touched by one file only, the one
--      whose readers skip a value from another build. Anything else must
--      read it through them (Vendor:GetPaid, Disenchant:GetSellPrice).
--   2. Every record written into one carries the build (b = ClientBuild()).
-- tools/test_sellpricebuild.lua walks the readers through a build change.
-- A new saved table of what the game says about items goes on this list.

local GAME_FACTS = {
    vendorPaid = { file = "Data/Vendor.lua", record = "{ pay =" },
    itemFacts = { file = "Logic/Disenchant.lua", record = "local facts = { n = name" },
}

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local root = lfs_cwd .. "/"
local function Read(path)
    local file = io.open(root .. path, "r")
    if not file then return nil end
    local text = file:read("*a")
    file:close()
    return text
end
local function CodeLines(text)
    local rows = {}
    for row in (text .. "\n"):gmatch("([^\n]*)\n") do rows[#rows + 1] = (row:gsub("%-%-.*$", "")) end
    return rows
end

local files = {}
for line in assert(io.open(root .. "Blackthornes_TS.toc", "r")):lines() do
    local path = line:match("^%s*([^#%s][^\r\n]-%.lua)%s*$")
    if path then files[#files + 1] = path:gsub("\\", "/") end
end
check("the TOC lists the addon's files", #files > 50)

print("\neach table of game facts is touched by its own file only")
for name, facts in pairs(GAME_FACTS) do
    local others = {}
    for _, path in ipairs(files) do
        if path ~= facts.file then
            for number, code in ipairs(CodeLines(Read(path) or "")) do
                if code:find(name, 1, true) then others[#others + 1] = path .. ":" .. number end
            end
        end
    end
    if #others > 0 then
        print("  " .. table.concat(others, "\n  "))
        print(("  Read %s through %s, which skips a value from another game build."):format(name, facts.file))
    end
    check(name .. " only in " .. facts.file, #others == 0)
end

print("\nevery record written keeps the build")
for name, facts in pairs(GAME_FACTS) do
    local rows = CodeLines(assert(Read(facts.file), facts.file))
    local writes, stamped = 0, 0
    for index, code in ipairs(rows) do
        if code:find(facts.record, 1, true) then
            writes = writes + 1
            -- The record, up to its closing brace.
            local record = code
            local last = index
            while not record:find("}", 1, true) and last < #rows do
                last = last + 1
                record = record .. rows[last]
            end
            if record:find("b = ClientBuild()", 1, true) then stamped = stamped + 1 end
        end
    end
    check(name .. ": a record is written", writes > 0)
    check(name .. ": each of the " .. writes .. " keeps b = ClientBuild()", stamped == writes)
end

print(("\n%d checks passed"):format(checks))
