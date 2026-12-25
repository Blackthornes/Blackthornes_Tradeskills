-- Frames that know where they stand, for the suites about what fits in a
-- drawer.

local rig = {}
local function noop() end

-- How wide words draw: Chinese about a full size a character, the rest a
-- little over half. Colour codes take no room; a picture is about a size.
local function TextWidth(text, size)
    text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local pictures = 0
    text = text:gsub("|T.-|t", function() pictures = pictures + 1 return "" end)
    local width = pictures * size
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        width = width + ((#char >= 3) and size or size * 0.56)
    end
    return width
end

local function X(rect, point)
    if point:find("LEFT") then return rect[1] elseif point:find("RIGHT") then return rect[2] end
    return (rect[1] + rect[2]) / 2
end
local function Y(rect, point)
    if point:find("TOP") then return rect[3] elseif point:find("BOTTOM") then return rect[4] end
    return (rect[3] + rect[4]) / 2
end

local function Overlap(a, b)
    return a[1] < b[2] - 0.5 and b[1] < a[2] - 0.5 and a[4] < b[3] - 0.5 and b[4] < a[3] - 0.5
end

local function Load(ns, path) assert(loadfile(lfs_cwd .. path))("Blackthornes_TS", ns) end

rig.noop, rig.TextWidth, rig.X, rig.Y, rig.Overlap, rig.Load = noop, TextWidth, X, Y, Overlap, Load
return rig
