-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.53.0", lines = {
        "The Sell list checks prices ahead, so your first click on a row lists it. To turn it off: 1. Open Tradeskills. 2. Click Settings. 3. Open the Auction House page. 4. Switch off Check Prices Ahead:.",
        "New List At: setting picks the price the Sell list uses. To change it: 1. Open Tradeskills. 2. Click Settings. 3. On the Pricing page, under Auction Prices, set List At: to Average Price.",
        "Items you keep on a character now count for that character's crafts, in the bank too.",
        "Settings use switches in place of check boxes, and short lists show each choice side by side. Click anywhere on a row to flip its switch.",
    } },
    { version = "1.52.0", lines = {
        "Colors has a third pick, Blue, the cool blue look from before. To turn it on: 1. Open the addon. 2. Click Settings. 3. Open the All Addons page. 4. Click Colors until it reads Blue. 5. Type /reload.",
    } },
    { version = "1.51.0", lines = {
        "The Snipe tab is faster. It shows your last scan's deals first and tells you how far along it is.",
        "Vendor Price For lets you choose which item colors count a vendor price on the Sell list.",
        "Shift-click List lists one row anyway, and Shift-click + queues all your bags can make.",
        "A Lists button opens your shopping lists away from the auction house.",
        "Crafts with a wait, like Mooncloth, count once per wait on the Profit tab.",
    } },
}
