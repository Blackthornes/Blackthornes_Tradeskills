-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.62.0", lines = {
        "Keep on Hand keeps a number of a craft in stock for you and queues the ones you are missing. To set it: 1. Open a profession window. 2. Type a number in Keep on Hand: beside Track Recipe.",
        "Learn Next and Recipes to Learn can hide crafts that make Bind on Pickup items. To turn it on: 1. Open Tradeskills. 2. Click Learn Next. 3. Turn on Hide Bind on Pickup:.",
        "Each Sell list row shows its deposit again.",
    } },
    { version = "1.61.0", lines = {
        "Goblin Gold shows your goal on the left and the gold left to reach it on the right.",
    } },
    { version = "1.60.0", lines = {
        "Settings for all five addons open in one window. To open it: 1. Open Tradeskills. 2. Click Settings.",
        "Buttons are dark metal plates with gold words, and the main button is bronze.",
        "Item tooltips can show Worth More As, the craft you know that makes the item worth more. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Tooltips page. 4. Pick Shift or Always for Worth More As on Tooltips:.",
        "Click a craft on the Queue tab to see only its materials.",
        "The Sales tab shows the deposit lost on an auction that expires or is cancelled, and Profit by method takes it off.",
        "Most screens show fewer extra lines, with the main number first.",
    } },
}
