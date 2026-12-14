-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.74.0", lines = {
        "Disenchant Results can show on every character, not just the ones with Enchanting. Turn on On Every Character: under Disenchant Results on the Tooltips page.",
    } },
    { version = "1.73.0", lines = {
        "Goblin Gold has a round See-Through button to turn it off and on.",
    } },
    { version = "1.72.0", lines = {
        "Profit can count your crafts at the week's average price. It starts off.",
        "Sales Details on item tooltips can be turned off.",
    } },
}
