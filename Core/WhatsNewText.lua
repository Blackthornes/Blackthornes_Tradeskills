-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.55.0", lines = {
        "The Disenchanting tab has a Bought and Broken page. It shows what you spent on items you bought to disenchant, what they gave, and your profit. It shows up once this realm has a buy marked to disenchant.",
        "Your queue can skip the items you keep on a character. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Queue page. 4. Switch on Keep Kept Items Out of Crafts:.",
        "A Sell list row that waits says the prices it is comparing.",
        "The Characters tab shows Rested as Full at each character's own cap, with Well Rested ranks counted.",
        "The Sell list holds back what Butler keeps for leveling and for the restock list.",
    } },
    { version = "1.54.0", lines = {
        "The Disenchanting tab has a Price By: bar. Pick Salvager to price and sort the lists by your Salvager results. To use it: 1. Open Tradeskills. 2. Click the Disenchanting tab. 3. Next to Price By:, pick Salvager.",
    } },
    { version = "1.53.0", lines = {
        "The Sell list checks prices ahead, so your first click on a row lists it. To turn it off: 1. Open Tradeskills. 2. Click Settings. 3. Open the Auction House page. 4. Switch off Check Prices Ahead:.",
        "New List At: setting picks the price the Sell list uses. To change it: 1. Open Tradeskills. 2. Click Settings. 3. On the Pricing page, under Auction Prices, set List At: to Average Price.",
        "Items you keep on a character now count for that character's crafts, in the bank too.",
        "Settings use switches in place of check boxes, and short lists show each choice side by side. Click anywhere on a row to flip its switch.",
    } },
}
