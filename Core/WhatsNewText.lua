-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.71.0", lines = {
        "The auction house lists can show each price as a percent of what the item is worth. Green means a good deal, red means it costs more than usual. It starts off.",
    } },
    { version = "1.69.0", lines = {
        "Hide Camp Crafts on the Profit tab leaves out crafts that need a camp station, like a Loom or an Iron Oven.",
    } },
    { version = "1.68.0", lines = {
        "Enchant by the Sheet puts a small Enchanting panel beside your character sheet. Pick an enchant, then click the gear it goes on. Turn it on in Settings.",
        "Snipe rows have a red x. Click it and that item stays out of Snipe.",
        "Prices from Booty Bay, Gadgetzan and Everlook are kept apart from your side's prices.",
    } },
}
