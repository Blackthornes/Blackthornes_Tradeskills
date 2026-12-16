-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.76.0", lines = {
        "With Blackthornes UI, buttons, switches and gems take its new look.",
    } },
    { version = "1.75.0", lines = {
        "Farmed on the Sales tab's Profit by method opens into Skinning, Mining and Herbalism. Loot, fish and the rest stay together in Other Farmed.",
    } },
    { version = "1.74.0", lines = {
        "Disenchant Results can show on every character, not just the ones with Enchanting. Turn on On Every Character: under Disenchant Results on the Tooltips page.",
    } },
}
