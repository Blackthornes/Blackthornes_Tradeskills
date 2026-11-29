-- Sell list rows show the item's name, never "item 12345".
--
-- The owner's screenshot (2026-11-29): while a quick scan read the auction
-- house, two Sell rows read "item 279985" and "item 4261". A scan loads
-- thousands of items, and the game had not handed back those two names when
-- the rows were made. The row kept its stand-in for good: a row carried over
-- while the scan answered in fits kept its old words, and nothing drew the
-- row again when the name came in.
--
-- What must hold:
--   1. When the game loads the item, a row still showing its number takes
--      the real name, and only that row is drawn again (no whole list).
--   2. A row carried over while the scan answers in fits reads the name
--      again if it still shows a number.
--   3. With the name not loaded yet, the bag copy's own link names the row.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
local events = {}
ns.RegisterEvent = function(owner, event, fn) events[event] = events[event] or {}; table.insert(events[event], { owner, fn }); return true end
ns.Print, ns.Debug, ns.Warn = function() end, function() end, function() end

local function Stub(fields)
    local frame = fields or {}
    frame.GetParent = frame.GetParent or function() return Stub() end
    frame.IsVisible = frame.IsVisible or function() return true end
    return setmetatable(frame, { __index = function(self, key)
        local noop = function() end
        rawset(self, key, noop)
        return noop
    end })
end

local savedCreate, savedTimer = CreateFrame, C_Timer
CreateFrame = function() return Stub() end
C_Timer = { After = function() end, NewTicker = function() return Stub() end }

local names = {}   -- what the game has loaded
local function Label(itemID)
    if names[itemID] then return "|cffffffff|Hitem:" .. itemID .. "|h[" .. names[itemID] .. "]|h|r" end
    return ("item %d"):format(itemID)
end

ns.Theme = setmetatable({}, { __index = function() return function() return Stub() end end })
ns.Widgets = setmetatable({}, { __index = function() return function() return Stub() end end })
ns.Util = { FormatMoney = function(c) return tostring(c) end, GetItemLabel = Label }
ns.COLORS = {}
ns.Config = { Get = function() return nil end }

local PostPanel
local realNew = ns.NewModule
ns.NewModule = function(name) local m = realNew(name); PostPanel = m; return m end
assert(loadfile(lfs_cwd .. "/UI/PostPanel.lua"))("Blackthornes_TS", ns)

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

-- 1. The name comes in: only that row is drawn again.
local feather = { itemID = 279985, label = Label(279985) }
local powder = { itemID = 4261, label = Label(4261) }
local cloth = { itemID = 2589, label = "|cffffffff|Hitem:2589|h[Linen Cloth]|h|r" }
PostPanel.frame = Stub({ IsShown = function() return true end })
PostPanel.view = "sell"
PostPanel.list = Stub({ rows = { { data = feather }, { data = powder }, { data = cloth } } })
PostPanel.shownLines = { feather, powder, cloth }

local redone, refreshed = {}, 0
PostPanel.RedoRow = function(_, itemID) redone[#redone + 1] = itemID; return 1 end
local realRefresh = PostPanel.Refresh
PostPanel.Refresh = function() refreshed = refreshed + 1 end

check("the game telling us of an item is heard", events.GET_ITEM_INFO_RECEIVED ~= nil)
local function Loaded(itemID)
    for _, entry in ipairs(events.GET_ITEM_INFO_RECEIVED or {}) do
        entry[2](entry[1], "GET_ITEM_INFO_RECEIVED", itemID, true)
    end
end

Loaded(99999)   -- an item that is not on the list
check("an item not on the list draws nothing", #redone == 0 and refreshed == 0)

Loaded(279985)  -- still not loaded: nothing to show yet
check("an answer without a name draws nothing", #redone == 0)

names[279985] = "Jungle Stalker Feather"
Loaded(279985)
check("the row takes the real name", feather.label:find("Jungle Stalker Feather", 1, true) ~= nil)
check("only that row is drawn again", #redone == 1 and redone[1] == 279985)
check("the list is not built again", refreshed == 0)
check("the row still waiting keeps its place", powder.label == "item 4261")

Loaded(2589)
check("a row with its name is left alone", #redone == 1)

-- 2. A row carried over during a scan reads its name again.
ns.Inventory = { GetBagCount = function() return 1 end }
ns.Posting = { IsIgnored = function() return false end }
names[4261] = "Solid Blasting Powder"
local kept = PostPanel.KeepSteady({ powder }, {})
check("the carried row reads its name again", kept[1] and kept[1].carried
    and kept[1].label:find("Solid Blasting Powder", 1, true) ~= nil)

-- 3. Posting names a row from the bag copy's link when the game has not
-- loaded the item yet.
local Posting = assert(loadfile(lfs_cwd .. "/Logic/Posting.lua"))
local probe = {}
for key, value in pairs({ NewModule = function(name) local m = {}; probe[name] = m; return m end,
    RegisterCommand = function() end, RegisterEvent = function() return true end,
    Print = function() end, Debug = function() end, Warn = function() end,
    Util = { GetItemLabel = Label }, COLORS = {} }) do probe[key] = value end
local okLoad, loadErr = pcall(Posting, "Blackthornes_TS", probe)
if not okLoad then print("Posting load: " .. tostring(loadErr)) end
local LabelFor = probe.Posting and probe.Posting.LabelFor
check("Posting.LabelFor exists", type(LabelFor) == "function")
local bagLink = "|cff1eff00|Hitem:300001::::::::45|h[Ironbark Shield]|h|r"
check("an unloaded item takes the bag copy's name", LabelFor(300001, { link = bagLink }) == bagLink)
check("with no copy it stays the number", LabelFor(300002, nil) == "item 300002")
check("an empty link name is not used", LabelFor(300003, { link = "|Hitem:300003|h[]|h" }) == "item 300003")
names[300004] = "Thick Leather"
check("a loaded item keeps the game's label", LabelFor(300004, { link = bagLink }):find("Thick Leather", 1, true) ~= nil)

PostPanel.Refresh = realRefresh
CreateFrame, C_Timer = savedCreate, savedTimer
print(("sellnames: %d checks passed"):format(checks))
