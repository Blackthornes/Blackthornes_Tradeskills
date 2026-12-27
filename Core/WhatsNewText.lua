-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.87.0", lines = {
        "List This Many: Pick how many of each item your Sell list puts up. List Next lists that many, then goes on to the next item. Leave the box empty to list all of them. It's in Settings, on the Auction House page.",
    } },
    { version = "1.86.0", lines = {
        "Stop at a Cooldown Craft: Road to 300 can stop at the skill a craft with a cooldown needs: Tailoring 230 for Mooncloth, Alchemy 275 for Arcanite and Leatherworking 250 for the Salt Shaker. The road, its total and Queue To all end there. Each of the three professions keeps its own pick.",
    } },
    { version = "1.85.0", lines = {
        "Cheaper Books: When the Expert book for Cooking, First Aid or Fishing costs less at the auction house than at its vendor, Road to 300 says to buy it there. The road's total counts that price.",
    } },
}
