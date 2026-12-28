-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.88.0", lines = {
        "Count Master Chef: A new switch for cooks. Turn it off and prices and profit leave out the extra food the Master Chef perk gives. It starts on. It's in Settings, on the Pricing page.",
    } },
    { version = "1.87.0", lines = {
        "List This Many: Pick how many of each item your Sell list puts up. List Next lists that many, then goes on to the next item. Leave the box empty to list all of them. It's in Settings, on the Auction House page.",
    } },
    { version = "1.86.0", lines = {
        "Stop at a Cooldown Craft: Road to 300 can stop at the skill a craft with a cooldown needs: Tailoring 230 for Mooncloth, Alchemy 275 for Arcanite and Leatherworking 250 for the Salt Shaker. The road, its total and Queue To all end there. Each of the three professions keeps its own pick.",
    } },
}
