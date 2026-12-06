-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.66.0", lines = {
        "Worth More As on an item tooltip has an Extra Profit line, such as \"1s 12c each, 3% more\". It shows how much more one item brings as the craft than sold after the cut.",
        "Worth More As can use your Minimum Profit and Minimum Margin, on the tooltip and on the Sell list. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Tooltips page. 4. Set Use My Minimums: to On.",
    } },
    { version = "1.65.0", lines = {
        "Keep on Hand has an Off and On switch. To turn it off: 1. Open Tradeskills. 2. Click Settings. 3. Open the Queue page. 4. Set Keep on Hand: to Off.",
    } },
    { version = "1.64.0", lines = {
        "Tradeskills can hand its arrow to Polestar. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open All Addons, then Every Arrow. 4. Pick Polestar in Arrow:. The row shows only when Polestar is installed.",
        "The Show the way arrow shows \"You're there\" for about 3 seconds after you arrive, then puts itself away.",
    } },
}
