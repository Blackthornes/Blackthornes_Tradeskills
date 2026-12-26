-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.85.0", lines = {
        "Cheaper Books: When the Expert book for Cooking, First Aid or Fishing costs less at the auction house than at its vendor, Road to 300 says to buy it there. The road's total counts that price.",
    } },
    { version = "1.84.1", lines = {
        "Memory: With a lot of saved prices, Tradeskills uses about 30% less memory after login, and about 50% less after a full scan.",
        "Login and logout: The biggest step at login takes about 50% less time. Logging out after a full scan takes about 80% less.",
        "Auction house and mailbox: Both open in about 50% less time.",
        "Crafting: Working through your queue with Profit open uses up about 40% less memory.",
        "Tabs: Going back to Prices takes about 80% less time, and searching Level Up takes about 65% less.",
    } },
    { version = "1.84.0", lines = {
        "Boats and Skycutters: Take Me There knows more rides: Stormwind Harbor to Auberdine, Menethil Harbor to Southshore and Feathermoon Stronghold to the Forgotten Coast for the Alliance, and Steamwheedle Port to Powderfuse Port for both sides. It also knows the skycutters to Zephras Isle, from Dalaran for the Alliance and from Mulgore for the Horde.",
    } },
}
