-- /bts tradecheck writes down what the game says during a trade with another
-- player, saves it as lastProbe once the trade has closed, and never keeps
-- the other player's name or GUID.

local failures = 0
local function check(label, ok, detail)
    if not ok then
        failures = failures + 1
        print(("FAIL: tradecheck: %s  -> %s"):format(label, tostring(detail)))
    end
end

local names = { "C_AddOns", "CreateFrame", "BlackthornesTS", "DEFAULT_CHAT_FRAME", "date", "GetTime", "GetMoney",
    "UnitName", "UnitGUID", "UnitIsPlayer", "C_Timer", "GetTradePlayerItemInfo", "GetTradePlayerItemLink",
    "GetTradeTargetItemInfo", "GetTradeTargetItemLink", "GetPlayerTradeMoney", "GetTargetTradeMoney",
    "ERR_TRADE_COMPLETE", "issecretvalue" }
local saved = {}
for _, name in ipairs(names) do saved[name] = _G[name] end

local frames, chat, timers = {}, {}, {}
C_AddOns = { GetAddOnMetadata = function() return "v1.2.3" end }
CreateFrame = function()
    local frame = {}
    function frame.RegisterEvent(_, event)
        if event == "TRADE_UPDATE" then error("unknown event") end
    end
    function frame.UnregisterEvent() end
    function frame.SetScript(self, name, fn) self[name] = fn end
    frames[#frames + 1] = frame
    return frame
end
SlashCmdList = SlashCmdList or {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) chat[#chat + 1] = message end }
date = function() return "2026-12-21 12:00:00" end
local clock, money, theirGold = 100, 5000, 0
GetTime = function() return clock end
GetMoney = function() return money end
UnitName = function() return "Maren Duskhollow", nil end
UnitGUID = function() return "Player-1-00AB12CD" end
UnitIsPlayer = function() return true end
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
GetTradePlayerItemInfo = function(slot) if slot == 1 then return "Linen Cloth", 1, 20 end end
GetTradePlayerItemLink = function(slot) if slot == 1 then return "|cffffffff|Hitem:2589::::|h[Linen Cloth]|h|r" end end
GetTradeTargetItemInfo = function() end
GetTradeTargetItemLink = function() end
GetPlayerTradeMoney = function() return 0 end
GetTargetTradeMoney = function() return theirGold end
ERR_TRADE_COMPLETE = "Trade complete."

local ns = {}
loadfile(lfs_cwd .. "/Core/Init.lua")("Blackthornes_TS", ns)
ns.db = { global = {} }
ns.Util = {}
loadfile(lfs_cwd .. "/Probe/Probe.lua")("Blackthornes_TS", ns)

local function Fire(event, ...)
    for _, frame in ipairs(frames) do if frame.OnEvent then frame.OnEvent(frame, event, ...) end end
end
local function RunTimers()
    local due = timers
    timers = {}
    for _, fn in ipairs(due) do fn() end
end
local function Lines() return ns.db.global.lastProbe and table.concat(ns.db.global.lastProbe.lines, "\n") or "" end

Fire("TRADE_SHOW")
check("nothing is written before the command", not ns.Probe.tradeLines)

SlashCmdList["BLACKTHORNESTS"]("tradecheck")
check("nothing is saved until a trade", ns.db.global.lastProbe == nil)

Fire("TRADE_REQUEST", "Maren Duskhollow")
Fire("TRADE_SHOW")
theirGold = 1200
Fire("TRADE_MONEY_CHANGED")
Fire("TRADE_ACCEPT_UPDATE", 1, 1)
Fire("CHAT_MSG_SYSTEM", "Maren Duskhollow has come online.")
Fire("UI_INFO_MESSAGE", 226, "Trade complete.")
Fire("TRADE_CLOSED")
Fire("TRADE_CLOSED")
money = 6200
Fire("PLAYER_MONEY")
RunTimers()

local text = Lines()
check("the check is saved", ns.db.global.lastProbe and ns.db.global.lastProbe.check == "tradecheck")
check("your item and how many", text:find("slot 1 item 2589 x20", 1, true), text)
check("their gold", text:find("theirs: empty; gold 1200", 1, true), text)
check("the event's arguments", text:find("TRADE_ACCEPT_UPDATE (1, 1)", 1, true), text)
check("the message that says it went through", text:find("UI_INFO_MESSAGE ERR_TRADE_COMPLETE", 1, true), text)
check("your gold after it", text:find("PLAYER_MONEY, you have 6200", 1, true), text)
check("an event the game doesn't know", text:find("doesn't know: TRADE_UPDATE", 1, true), text)
check("that the other player was read", text:find("read, 2 words, no realm; GUID a player GUID", 1, true), text)
check("never the other player's name", not text:find("Maren", 1, true), text)
check("nor their GUID", not text:find("00AB12CD", 1, true), text)

local count = select(2, text:gsub("trade 1 %-%-", ""))
check("two closes make one record", count == 1, count)

-- A second trade adds to the first.
Fire("TRADE_SHOW")
Fire("TRADE_CLOSED")
RunTimers()
check("a second trade is added", Lines():find("-- trade 1 --", 1, true) and Lines():find("-- trade 2 --", 1, true))

-- A secret name or amount is named as secret, never read.
issecretvalue = function(value) return value == 777 or value == "Maren Duskhollow" end
theirGold = 777
Fire("TRADE_SHOW")
Fire("TRADE_CLOSED")
RunTimers()
check("a secret name is only said to be secret", Lines():find("name (secret)", 1, true), Lines())
check("and so is a secret amount", Lines():find("gold (secret)", 1, true), Lines())

issecretvalue = nil

-- The command typed again right after a close: the old trade's save must not
-- end the new trade's record early.
theirGold = 5
Fire("TRADE_SHOW")
Fire("TRADE_CLOSED")
SlashCmdList["BLACKTHORNESTS"]("tradecheck")
Fire("TRADE_SHOW")
RunTimers()
Fire("UI_INFO_MESSAGE", 226, "Trade complete.")
Fire("TRADE_CLOSED")
RunTimers()
check("a new check keeps the whole new trade", Lines():find("ERR_TRADE_COMPLETE", 1, true), Lines())

-- Typed with the trade window already open.
SlashCmdList["BLACKTHORNESTS"]("tradecheck")
ns.db.global.lastProbe = nil
Fire("TRADE_CLOSED")
RunTimers()
check("a trade already open is still saved", Lines():find("TRADE_CLOSED", 1, true), Lines())

-- A full record says so.
SlashCmdList["BLACKTHORNESTS"]("tradecheck")
for _ = 1, 40 do
    Fire("TRADE_SHOW")
    Fire("TRADE_CLOSED")
    RunTimers()
end
local lines = ns.db.global.lastProbe.lines
check("a full record says so once", lines[#lines] == "full, later lines left out" and #lines == 402, #lines)

for _, name in ipairs(names) do _G[name] = saved[name] end

if failures > 0 then error(("tradecheck: %d failure(s)"):format(failures), 0) end
print("  tradecheck: all checks passed")
