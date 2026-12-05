-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.60.0", lines = {
        "Settings for all five addons open in one window. To open it: 1. Open Tradeskills. 2. Click Settings.",
        "Buttons are dark metal plates with gold words, and the main button is bronze.",
        "Item tooltips can show Worth More As, the craft you know that makes the item worth more. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Tooltips page. 4. Pick Shift or Always for Worth More As on Tooltips:.",
        "Click a craft on the Queue tab to see only its materials.",
        "The Sales tab shows the deposit lost on an auction that expires or is cancelled, and Profit by method takes it off.",
        "Most screens show fewer extra lines, with the main number first.",
    } },
    { version = "1.59.0", lines = {
        "Butler can take a craft off your queue, or forget a mail, from its job menu. It needs the new Butler.",
    } },
    { version = "1.58.0", lines = {
        "Item tooltips show Week Average, Month Average, Trend (30 Days) and Sells In.",
        "Each Sell list row gets a last line with the price change this week and how many days it takes to sell.",
    } },
}
