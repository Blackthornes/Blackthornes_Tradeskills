-- No "Forever" labels (the owner, 2026-12-02): the addon is made for
-- Forever, so no badge, tag, note or filter sets Forever's content apart.
-- This reads every code file the TOC loads (Core, UI, Logic) and fails on a
-- quoted string that holds the word, outside comments. The About page's
-- note is the owner's own words and stays.

local TOC = "Blackthornes_TS.toc"
local ALLOWED = {
    ["UI/About.lua"] = { "WoW Forever is almost here" },
}

local function Allowed(file, line)
    for _, words in ipairs(ALLOWED[file] or {}) do
        if line:find(words, 1, true) then return true end
    end
    return false
end

local files = {}
local toc = assert(io.open(lfs_cwd .. "/" .. TOC, "r"))
for line in toc:lines() do
    local file = line:gsub("\\", "/"):gsub("%s+$", "")
    if file:match("^Core/.+%.lua$") or file:match("^UI/.+%.lua$") or file:match("^Logic/.+%.lua$") then
        files[#files + 1] = file
    end
end
toc:close()

local found, read = {}, 0
for _, file in ipairs(files) do
    local handle = io.open(lfs_cwd .. "/" .. file, "r")
    if handle then
        read = read + 1
        local n = 0
        for line in handle:lines() do
            n = n + 1
            local code = line:gsub("^%s*%-%-.*$", "")
            if (code:find('"[^"]*Forever[^"]*"') or code:find("'[^']*Forever[^']*'"))
                and not Allowed(file, line) then
                found[#found + 1] = file .. ":" .. n
            end
        end
        handle:close()
    end
end

print("noforeverlabel: " .. read .. " files read")
assert(read > 20, "too few code files read: " .. read)
assert(#found == 0, "player text calls something Forever's: " .. table.concat(found, ", "))
print("PASS no Forever labels")
