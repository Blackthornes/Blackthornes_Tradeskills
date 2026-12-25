-- Sales heard in chat are paired with the ledger's at every look at the
-- mailbox. Each one waiting walked the whole ledger; now one walk finds the
-- sales any of them could be.
--
-- What must hold:
--   1. The same sales are settled, by the same ledger entries, whatever the
--      order of either list.
--   2. The ledger is walked once, however many are waiting.

local NOW = 5000000000
local oldTime = time
time = function() return NOW end

local ns = { COLORS = {}, db = { heardSales = {} } }
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Util = { HasFunction = function() return false end }
ns.Config = { Get = function() return nil end, GetRealmKey = function() return "Test" end,
    GetCharacterKey = function() return "me" end }
assert(loadfile(lfs_cwd .. "/Data/Mail.lua"))("Blackthornes_TS", ns)
local Mail = ns.Mail

local ledger = { entries = {} }
Mail.GetLedger = function() return ledger end
Mail.GetHeardList = function() return ns.db.heardSales.Test end

local failures = 0
local function check(label, ok)
    if not ok then failures = failures + 1 end
    print(("  %s  %s"):format(ok and "ok   " or "FAIL ", label))
end

local KEEP = 31 * 86400
local NAMES = { "Linen Belt", "Wool Cape", "Iron Rod" }

-- The plain way: the whole ledger for each sale.
local function Plain(list, entries)
    local kept, waiting = {}, {}
    for _, heard in ipairs(list) do
        local settled = false
        if heard.collected then
        elseif (heard.t or 0) < NOW - KEEP then
            settled = true
        else
            for _, entry in ipairs(entries) do
                local same = entry.name == heard.name
                if heard.itemID and entry.itemID then same = heard.itemID == entry.itemID end
                if entry.kind == "sold" and not entry.heard and (entry.t or 0) >= (heard.t or 0) - 5
                    and (heard.who == nil or entry.who == heard.who) and same then
                    entry.heard, entry.heardAt, settled = true, heard.t, true
                    break
                end
            end
        end
        if not settled then
            kept[#kept + 1] = heard
            if not heard.collected then waiting[#waiting + 1] = heard end
        end
    end
    return waiting, kept
end

local seed = 3
local function Pick(low, high)
    seed = (seed * 16807) % 2147483647
    return low + seed % (high - low + 1)
end
local function When() return Pick(1, 12) == 1 and nil or NOW - Pick(0, 34 * 86400) end

local same, settledSome = true, 0
for _ = 1, 400 do
    local heardA, heardB, entriesA, entriesB = {}, {}, {}, {}
    for i = 1, Pick(0, 9) do
        local item = Pick(1, 3)
        local t, who, id, gone = When(), ({ "me", "alt" })[Pick(1, 3)], Pick(1, 2) == 1 and item or nil, Pick(1, 6) == 1
        heardA[i] = { t = t, who = who, name = NAMES[item], itemID = id, collected = gone or nil }
        heardB[i] = { t = t, who = who, name = NAMES[item], itemID = id, collected = gone or nil }
    end
    for i = 1, Pick(0, 25) do
        local item = Pick(1, 3)
        local t, who, id = When(), ({ "me", "alt" })[Pick(1, 2)], Pick(1, 2) == 1 and item or nil
        local kind, heard = Pick(1, 4) == 1 and "expired" or "sold", Pick(1, 5) == 1 or nil
        entriesA[i] = { t = t, who = who, name = NAMES[item], itemID = id, kind = kind, heard = heard }
        entriesB[i] = { t = t, who = who, name = NAMES[item], itemID = id, kind = kind, heard = heard }
    end
    ledger.entries, ns.db.heardSales.Test = entriesA, heardA
    local waitA, keptA = Mail:SettleHeard()
    local waitB, keptB = Plain(heardB, entriesB)
    same = same and #waitA == #waitB and #keptA == #keptB
    for i = 1, #keptB do same = same and keptA[i].t == keptB[i].t and keptA[i].name == keptB[i].name end
    for i = 1, #entriesB do
        same = same and entriesA[i].heard == entriesB[i].heard and entriesA[i].heardAt == entriesB[i].heardAt
    end
    settledSome = settledSome + #heardB - #keptB
end
check("400 made-up mailboxes settle the same sales", same)
check("plenty of them settled", settledSome > 200)

local reads = 0
ledger.entries = {}
for i = 1, 500 do
    ledger.entries[i] = setmetatable({}, { __index = function(_, key)
        if key == "kind" then reads = reads + 1 return "sold" end
        if key == "t" then return NOW - 20 * 86400 end
    end })
end
ns.db.heardSales.Test = {}
for i = 1, 30 do ns.db.heardSales.Test[i] = { t = NOW - i, name = "Linen Belt", who = "me" } end
check("thirty still waiting", #Mail:SettleHeard() == 30)
check("each ledger entry looked at once", reads == 500)

time = oldTime
if failures > 0 then error(("%d heard walk check(s) failed"):format(failures)) end
