-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.86.0", lines = {
        "Stop at a Cooldown Craft: Road to 300 can stop at the skill a craft with a cooldown needs: Tailoring 230 for Mooncloth, Alchemy 275 for Arcanite and Leatherworking 250 for the Salt Shaker. The road, its total and Queue To all end there. Each of the three professions keeps its own pick.",
    } },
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
}
