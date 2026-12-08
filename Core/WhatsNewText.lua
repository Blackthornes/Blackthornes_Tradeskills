-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.67.0", lines = {
        "Shopping lists are easier to build. New List sits at the top, and a List Name row handles New List, Rename, Copy and Paste a List.",
        "Each list ends with an Add Item row. Type a name, or Shift-click an item.",
        "At the auction house, Search All checks a whole list, one item at a time.",
    } },
    { version = "1.66.0", lines = {
        "Worth More As on an item tooltip has an Extra Profit line, such as \"1s 12c each, 3% more\". It shows how much more one item brings as the craft than sold after the cut.",
        "Worth More As can use your Minimum Profit and Minimum Margin, on the tooltip and on the Sell list. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Tooltips page. 4. Set Use My Minimums: to On.",
    } },
    { version = "1.65.0", lines = {
        "Keep on Hand has an Off and On switch. To turn it off: 1. Open Tradeskills. 2. Click Settings. 3. Open the Queue page. 4. Set Keep on Hand: to Off.",
    } },
}
