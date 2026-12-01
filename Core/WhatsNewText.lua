-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.56.0", lines = {
        "The Road to 300 can use Merchant's Favor. It starts off. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Pricing page. 4. Under Road to 300, switch on Use Merchant's Favor:.",
        "The Road to 300 can pick recipes that quests give, says where the road stops, leaves off recipes that need a camp station, and adds a step to make an Enchanting rod.",
        "The arrow keeps the way you are on unless a new one is clearly quicker, takes the Deeprun Tram, starts with a Mage or Druid teleport you know, and goes around zones far above your level and the other side's towns.",
        "Boat and zeppelin steps tell you when the next one leaves, after your first ride. Walks over a zone line follow the roads and tunnels you have walked.",
        "When you die, the arrow points to your body, and gold dots on the minimap show the walk ahead.",
        "To change any of these: 1. Open Tradeskills. 2. Click Settings. 3. Open the Windows page. 4. Find Use Teleports:, Walk Around Danger:, Trail on Minimap: and Lead Me to My Body: next to Guide Me:.",
    } },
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
}
