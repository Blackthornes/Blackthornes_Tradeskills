-- The note on screen (UI/Notice.lua, the same file in all five addons, and so
-- is this test).
--
-- What must hold:
--   1. A note taken off early gives its frame back, so the next note makes
--      no new one.
--   2. Taken off twice, it goes back once: two notes never share a frame.
--   3. A note that fades or is pushed out gives its frame back too.

local kit = dofile(lfs_cwd .. "/tools/sharedkit.lua")
local check = kit.check
kit.Keep("CreateFrame", "UIParent", "GetTime", "BlackthornesNotice")

local made, clock = 0, 100
CreateFrame = function() made = made + 1 return kit.Frame() end
UIParent = kit.Frame()
GetTime = function() return clock end
BlackthornesNotice = nil

local ns = {
    Theme = {
        Unpack = function() return 1, 1, 1, 1 end,
        Border = function() end,
        CreateLabel = function() return kit.Frame() end,
    },
    HouseKit = { Measure = function(_, text) return #text * 6 end },
}
assert(loadfile(lfs_cwd .. "/UI/Notice.lua"))("Blackthornes_Test", ns)
local Notice = ns.Notice

-- 1. Taken off early.
for _ = 1, 5 do
    local card = Notice:Show("Your bags are full.", { key = "bags" })
    check("the note shows", card and card:IsShown() and Notice:Count() == 1)
    Notice.Remove(card)
    check("taken off, it is gone", not card:IsShown() and Notice:Count() == 0)
end
check("five notes taken off early used one frame", made == 1, made)

-- 2. Taken off twice.
local card = Notice:Show("One")
Notice.Remove(card)
Notice.Remove(card)
local one, two = Notice:Show("One"), Notice:Show("Two")
check("two notes, two frames", one ~= two and Notice:Count() == 2)
Notice.Remove(one)
Notice.Remove(two)

-- 3. Faded, then pushed out.
made = 0
card = Notice:Show("Fades", { hold = 1 })
clock = clock + 60
card.scripts.OnUpdate(card)
check("faded, it is gone", Notice:Count() == 0 and not card:IsShown())
for index = 1, 12 do Notice:Show("Note " .. index) end
check("the oldest are pushed out", Notice:Count() == Notice.MOST, Notice:Count())
check("and their frames are used again", made <= Notice.MOST + 1, made)

kit.Done("notecards")
