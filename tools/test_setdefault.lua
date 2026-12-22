-- Settings: Set Default puts Keep on Hand and Don't Craft With Kept Items
-- back too (bug hunt 2026-12-15). Both are saved outside DEFAULTS.settings,
-- so the reset that walks only DEFAULTS.settings left them as they were.

local function noop() end
time = time or os.time
local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = ns[name] or { moduleName = name }; ns[name] = m; return m end
ns.RegisterEvent, ns.RegisterCommand = noop, noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop
ns.Util = {}
assert(loadfile(lfs_cwd .. "/Core/Config.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/KeepOnHand.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/KeepHere.lua"))("Blackthornes_TS", ns)
local Config, KeepOnHand, KeepHere = ns.Config, ns.KeepOnHand, ns.KeepHere

local function copy(t) local o = {} for k, v in pairs(t) do o[k] = type(v) == "table" and copy(v) or v end return o end
ns.db = copy(Config.DEFAULTS)

-- UI:ResetSettings, the real function's text from UI/Tab_Settings.lua.
local text = assert(io.open(lfs_cwd .. "/UI/Tab_Settings.lua")):read("*a")
local keeps = assert(text:match("(UI%.RESET_KEEPS = %b{})"))
local also = assert(text:match("(UI%.RESET_ALSO = %b{})"))
local body = assert(text:match("(function UI:ResetSettings%(%).-\nend)\n"))
local UI = { RefreshActiveTab = noop }
ns.Queue = { RebuildDependencies = noop, Notify = noop }
local L = setmetatable({}, { __index = function(_, k) return k end })
assert(loadstring("local UI, ns, L = ...\n" .. keeps .. "\n" .. also .. "\n" .. body))(UI, ns, L)

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-50s %-8s %s", label, tostring(got), ok and "ok" or ("WRONG, wanted " .. tostring(want))))
end

print("")
print("a fresh save")
check("Keep on Hand starts on", KeepOnHand:Enabled(), true)
check("Don't Craft With Kept Items starts off", KeepHere:OutOfCrafts(), false)

print("")
print("switched the other way, then Set Default")
Config:Set("keepOnHandOn", false)
KeepHere:SetOutOfCrafts(true)
KeepHere:SetCountsBank(false)
Config:Set("craftChat", false)
UI:ResetSettings()
check("Keep on Hand is on again", KeepOnHand:Enabled(), true)
check("Don't Craft With Kept Items is off again", KeepHere:OutOfCrafts(), false)
check("Keep Counts the Bank is on again", KeepHere:CountsBank(), true)
check("an ordinary setting is back too", Config:Get("craftChat"), true)

print("")
print("already at the defaults: the shared switch is not written")
local at, bankAt = ns.db.keepOutOfCraftsAt, ns.db.keepCountsBankAt
UI:ResetSettings()
check("its time is left alone", ns.db.keepOutOfCraftsAt, at)
check("the bank switch's too", ns.db.keepCountsBankAt, bankAt)

print("")
print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then error(failed .. " checks failed") end
