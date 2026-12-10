-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.72.0", lines = {
        "Profit can count your crafts at the week's average price. It starts off.",
        "Sales Details on item tooltips can be turned off.",
    } },
    { version = "1.71.0", lines = {
        "The auction house lists can show each price as a percent of what the item is worth. Green means a good deal, red means it costs more than usual. It starts off.",
    } },
    { version = "1.69.0", lines = {
        "Hide Camp Crafts on the Profit tab leaves out crafts that need a camp station, like a Loom or an Iron Oven.",
    } },
}
