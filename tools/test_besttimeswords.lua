-- The price graph's best times line and its hover, in every language.
--
-- Both showed in English whatever the game's language. Each state (still
-- learning, steady all day, a best hour) is acted out with real scans: no
-- line may stay in English, and the shortest wording must fit the narrowest
-- pane the graph sits in (276 wide), since nothing shorter is left to try.

local savedLocale, savedTime, savedDate = _G.GetLocale, _G.time, _G.date
local passed, failed = 0, 0
local function check(label, ok, got)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print(("  FAIL  %s: %s"):format(label, tostring(got)))
    end
end

local HOUR, DAY = 3600, 24 * 3600
local now = 1760000000
now = now - now % HOUR
_G.time = function() return now end
_G.date = function(format, at) return os.date("!" .. format, at) end

local ROOM, WIDE = 276, 6 -- a tiny label's letters, on the wide side
local function Letters(text)
    local count = 0
    for lead in text:gmatch("[%z\1-\127\194-\244]") do
        -- A Chinese character is as wide as the font is tall.
        count = count + (lead:byte() >= 227 and 10 / WIDE or 1)
    end
    return count
end

--- The words for scans at `hours` hours a day over `days` days; `price`
--- gives the price at each hour.
local function Describe(locale, hours, days, price)
    _G.GetLocale = function() return locale end
    local ns = { Config = { Get = function() end, GetRealmKey = function() return "R" end } }
    ns.NewModule = function(name) ns[name] = {}; return ns[name] end
    ns.RegisterCommand, ns.RegisterEvent = function() end, function() end
    assert(loadfile(lfs_cwd .. "/Locale/Locale.lua"))("Blackthornes_TS", ns)
    if locale ~= "enUS" then
        assert(loadfile(lfs_cwd .. "/Locale/" .. locale .. ".lua"))("Blackthornes_TS", ns)
    end
    assert(loadfile(lfs_cwd .. "/Data/PriceHistory.lua"))("Blackthornes_TS", ns)
    local points = {}
    for day = days, 1, -1 do
        local midnight = now - now % DAY - day * DAY
        for hour = 0, hours - 1 do
            points[#points + 1] = { t = midnight + hour * 2 * HOUR, p = price(hour) }
        end
    end
    ns.PriceHistory.GetPoints = function() return points end
    local texts, why, best = ns.PriceHistory:DescribeBestTimes(1, now)
    return texts, why, best, ns.PriceHistory.HourText
end

local STATES = {
    { name = "one scan", hours = 2, days = 1, price = function() return 100 end },
    { name = "learning", hours = 3, days = 3, price = function() return 100 end },
    { name = "steady", hours = 10, days = 6, price = function() return 100 end, steady = true },
    { name = "best hours", hours = 12, days = 6, ready = true,
        price = function(hour) return hour == 5 and 80 or hour == 11 and 130 or 100 end },
}

local english = {}
for _, locale in ipairs({ "enUS", "deDE", "frFR", "esES", "ruRU", "zhCN" }) do
    for _, state in ipairs(STATES) do
        local label = locale .. ", " .. state.name
        local texts, why, best = Describe(locale, state.hours, state.days, state.price)
        check(label .. " acts out its state",
            best.ready == (state.ready or state.steady or false)
                and (best.steady or false) == (state.steady or false), best.ready)
        if locale == "enUS" then
            english[state.name] = { texts = texts, why = why }
        else
            for index, text in ipairs(texts) do
                check(label .. " line " .. index .. " is translated",
                    text ~= english[state.name].texts[index], text)
            end
            local from = {}
            for part in (english[state.name].why .. "\n\n"):gmatch("(.-)\n\n") do from[#from + 1] = part end
            local at = 0
            for part in (why .. "\n\n"):gmatch("(.-)\n\n") do
                at = at + 1
                check(label .. " hover part " .. at .. " is translated", part ~= from[at], part)
            end
            check(label .. " hover has every part", at == #from, at)
        end
        local last = texts[#texts]
        check(label .. " shortest line fits", Letters(last) * WIDE <= ROOM, last)
    end
end

-- The English stays word for word as it was.
check("English learning line", english.learning.texts[1]
    == "Best times: learning (3 of 8 hours, 3 of 5 days)", english.learning.texts[1])
check("English learning hover", english.learning.why
    == "Scan at different times of day to learn when the price is lowest and highest. "
    .. "It needs scans in 8 different hours, on 5 days in the last week, "
    .. "with each hour scanned on two of those days.\n\nSo far: 3 hours and 3 days.", english.learning.why)
check("English one day", english["one scan"].why:find("So far: 2 hours and 1 day.", 1, true),
    english["one scan"].why)
check("English best line", english["best hours"].texts[1]:find(
    "^Cheapest around %d+[ap]m %(%-%d+%%%), highest around %d+[ap]m %(%+%d+%%%)$"), english["best hours"].texts[1])

-- Each language writes the hour its own way: 1am, noon, 8pm and midnight.
-- They read "4am" and "8pm" in every language.
local HOURS = {
    enUS = { "1am", "12pm", "8pm", "12am" },
    deDE = { "1 Uhr", "12 Uhr", "20 Uhr", "0 Uhr" },
    frFR = { "1 h", "12 h", "20 h", "0 h" },
    esES = { "1:00", "12:00", "20:00", "0:00" },
    ruRU = { "1:00", "12:00", "20:00", "0:00" },
    zhCN = { "1点", "12点", "20点", "0点" },
}
local BEST = {
    enUS = "Cheapest around 10am, highest around 10pm",
    deDE = "Am günstigsten gegen 10 Uhr, am teuersten gegen 22 Uhr",
    frFR = "Le moins cher vers 10 h, le plus cher vers 22 h",
    esES = "Hora más barata: 10:00, más cara: 22:00",
    ruRU = "Дешевле всего около 10:00, дороже всего около 22:00",
    zhCN = "10点左右最便宜，22点左右最贵",
}
for locale, want in pairs(HOURS) do
    local texts, why, _, HourText = Describe(locale, 12, 6, STATES[4].price)
    for index, hour in ipairs({ 1, 12, 20, 0 }) do
        check(locale .. " writes hour " .. hour, HourText(hour) == want[index], HourText(hour))
    end
    check(locale .. " best hours sentence", texts[2] == BEST[locale], texts[2])
    check(locale .. " best hours hover", why:find(HourText(10), 1, true) and why:find(HourText(22), 1, true), why)
end
-- Spanish says "la 1:00" but "las 2:00", so no article may sit before the hour.
do
    local texts, why = Describe("esES", 12, 6, STATES[4].price)
    for _, text in ipairs({ texts[1], texts[2], texts[3], why }) do
        check("esES no article before an hour", not text:find("las? %d+:00"), text)
    end
end

_G.GetLocale, _G.time, _G.date = savedLocale, savedTime, savedDate
print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(failed .. " checks failed", 0) end
