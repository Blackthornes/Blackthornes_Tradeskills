-- The silver and copper boxes beside the game's own auction house (the price
-- editor, Snipe, the shopping lists) show both their numbers at every Text
-- Size. The game's font draws a number at 0.65 of its size, and the game
-- keeps room in a box for the typing cursor: at Large and Larger the numbers
-- grew and the box did not, which is how 24 silver came to read 4 in
-- Blackthornes UI (2026-12-25).

local check = Suite.Check
local NUMBER, CURSOR = 0.65, 5
local BASE = 11

local function Frame()
    local frame = { insets = {} }
    frame.SetSize = function(self, width) self.width = width end
    frame.SetPoint = function(self, point, x) if type(x) == "number" then self.insets[point] = math.abs(x) end end
    frame.SetFont = function(self, _, size) self.size = size end
    frame.GetText = function() return "" end
    return setmetatable(frame, { __index = function() return function() end end })
end
CreateFrame = function() return Frame() end

print("")
print("money box room")

for step, name in pairs({ [0] = "Normal", [1] = "Large", [2] = "Larger" }) do
    local ns = {}
    ns.NewModule = function(key) local m = {}; ns[key] = m; return m end
    ns.Theme = {
        CreatePanel = function() return Frame() end,
        CreateLabel = function() return Frame() end,
        Unpack = function() return 0, 0, 0, 1 end,
        TextStep = function() return step end,
        TextWidth = function() return 10 end,
        FONT = "font",
        sizes = { small = BASE + step },
    }
    ns.Util = { SplitMoney = function() return 0, 0, 0 end }
    assert(loadfile(lfs_cwd .. "/UI/Widgets.lua"))("Blackthornes_TS", ns)
    assert(loadfile(lfs_cwd .. "/UI/PriceEditor.lua"))("Blackthornes_TS", ns)
    local money = ns.PriceEditor.MoneyBoxes(Frame(), function() end)
    for key, numbers in pairs({ gold = 4, silver = 2, copper = 2 }) do
        local box = money[key]
        local edit = box.editBox
        local room = box.width - edit.insets.TOPLEFT - edit.insets.BOTTOMRIGHT
        local need = numbers * NUMBER * edit.size + CURSOR
        check(("%s: %s has room for %.1f, needs %.1f"):format(name, key, room, need), room + 0.01 >= need)
    end
end
