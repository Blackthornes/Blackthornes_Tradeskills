-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.59.0", lines = {
        "Butler can take a craft off your queue, or forget a mail, from its job menu. It needs the new Butler.",
    } },
    { version = "1.58.0", lines = {
        "Item tooltips show Week Average, Month Average, Trend (30 Days) and Sells In.",
        "Each Sell list row gets a last line with the price change this week and how many days it takes to sell.",
    } },
    { version = "1.56.0", lines = {
        "The Road to 300 can use Merchant's Favor. It starts off. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Pricing page. 4. Under Road to 300, switch on Use Merchant's Favor:.",
        "The Road to 300 can pick recipes that quests give, says where the road stops, leaves off recipes that need a camp station, and adds a step to make an Enchanting rod.",
        "The arrow keeps the way you are on unless a new one is clearly quicker, takes the Deeprun Tram, starts with a Mage or Druid teleport you know, and goes around zones far above your level and the other side's towns.",
        "Boat and zeppelin steps tell you when the next one leaves, after your first ride. Walks over a zone line follow the roads and tunnels you have walked.",
        "When you die, the arrow points to your body, and gold dots on the minimap show the walk ahead.",
        "To change any of these: 1. Open Tradeskills. 2. Click Settings. 3. Open the Windows page. 4. Find Use Teleports:, Walk Around Danger:, Trail on Minimap: and Lead Me to My Body: next to Guide Me:.",
    } },
}
