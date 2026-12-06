-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.64.0", lines = {
        "Tradeskills can hand its arrow to Polestar. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open All Addons, then Every Arrow. 4. Pick Polestar in Arrow:. The row shows only when Polestar is installed.",
        "The Show the way arrow shows \"You're there\" for about 3 seconds after you arrive, then puts itself away.",
    } },
    { version = "1.63.0", lines = {
        "Profit shows green when a craft pays and red when it loses.",
        "Five recipes match the latest game build.",
    } },
    { version = "1.62.0", lines = {
        "Keep on Hand keeps a number of a craft in stock for you and queues the ones you are missing. To set it: 1. Open a profession window. 2. Type a number in Keep on Hand: beside Track Recipe.",
        "Learn Next and Recipes to Learn can hide crafts that make Bind on Pickup items. To turn it on: 1. Open Tradeskills. 2. Click Learn Next. 3. Turn on Hide Bind on Pickup:.",
        "Each Sell list row shows its deposit again.",
    } },
}
