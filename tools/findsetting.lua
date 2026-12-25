-- Find a Setting in the one Settings window (UI/OneSettings.lua), for each
-- addon's tools/test_onesettings.lua. The same file in all five.
--
--     dofile(lfs_cwd .. "/tools/findsetting.lua")(ns, check)
--
--   1. Typing uses its result rows again: no new frames once a list this
--      long has been shown.
--   2. The rows used again say the new results, lead to them, and the ones
--      left over are hidden.
--   3. A row its page hides (Colors: without Gold Frame) is not found.

return function(ns, check)
    local Window = ns.OneSettings.Window
    ns.OneSettings:Open("all")

    local function Rows()
        local list = {}
        for _, row in ipairs(Window.results.rows) do
            if row:IsShown() then list[#list + 1] = row end
        end
        return list
    end

    -- 1. The frames made while typing.
    Window:Search("s")
    Window:Search("zzzz")
    local real, made = CreateFrame, 0
    CreateFrame = function(...) made = made + 1 return real(...) end
    for _, text in ipairs({ "s", "so", "sou", "so", "s", "zzzz", "s" }) do Window:Search(text) end
    CreateFrame = real
    check("typing makes no new rows", made == 0, made)

    -- 2. What the rows say.
    local many = Window:Search("s")
    check("a row for each setting found", #many > 1 and #Rows() == #many, #Rows() .. " for " .. #many)
    local few = Window:Search("window style")
    local rows = Rows()
    check("fewer found, the rest hidden", #few == 1 and #rows == 1, #few .. " " .. #rows)
    check("the row says the new setting", rows[1].label:GetText() == "Window Style:" and rows[1].labelText == "Window Style:")
    check("and where it is", rows[1].where:GetText() == few[1].where)
    check("the list is as tall as its rows", Window.results:GetHeight() < 60, Window.results:GetHeight())
    Window:Search("zzzz")
    rows = Rows()
    check("nothing found says so, with no page", #rows == 1 and rows[1].label:GetText() == ((ns.L or {})["Nothing found."] or "Nothing found.")
        and (rows[1].where:GetText() or "") == "")
    rows[1]:GetScript("OnMouseUp")(rows[1], "LeftButton")
    check("and leads nowhere", Window.results:IsShown())
    Window:Search("mute all")
    rows = Rows()
    rows[1]:GetScript("OnMouseUp")(rows[1], "LeftButton")
    check("a click opens the page of the row's new setting", Window.page == "sounds" and not Window.results:IsShown(),
        Window.page)

    -- 3. Colors: is found only where the page shows it.
    local function FindsColors()
        for _, hit in ipairs(Window:Find("colors")) do
            if hit.label == "Colors:" and hit.page == "visual" then return true end
        end
        return false
    end
    if ns.GlassLook then
        local style
        for _, row in ipairs(Window:Content("all", "visual").kit.rows) do
            if row.label == "Window Style:" then style = row.frame.control end
        end
        local before = ns.db.windowStyle
        for _, pick in ipairs({ { "titanforged", true }, { "glass", false }, { "titanforged", true }, { "blizzard", false } }) do
            style.choose(pick[1])
            check("Colors with " .. pick[1], FindsColors() == pick[2])
        end
        -- Not opened yet, the page has never read the pick.
        Window.contents["all:visual"] = nil
        check("Colors before the page was opened", not FindsColors())
        style.choose(before or "glass")
    else
        check("Colors is found where nothing hides it", FindsColors())
    end
    Window:Search("")
end
