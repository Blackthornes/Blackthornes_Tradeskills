# Changelog

Versions follow [semantic versioning](https://semver.org): the middle number
moves for new behaviour, the last for fixes alone. The newest version goes at
the top; a release is refused if its version has no section here.

## 1.90.4

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** On the Profit tab, ticking Time, A day, Gold/hr or Who in the Columns menu shows that column.
- **Fix.** Butler goes by the price you type on the Sell list for a crafted piece with random stats, like one "of the Monkey".

## 1.90.3

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Gear you craft with DE picked on the Queue tab gets a button at the mailbox to send it to your disenchanter. Only as many copies as you picked DE for are sent. If you use Butler, update it to 1.46.3 too.
- **Fix.** On the Sell list, two copies of an item with different stats, like one "of Strength" and one "of the Monkey", each get their own row, price and amount.

## 1.90.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The game no longer stutters when a fight ends with the window open on Profit or Level Up.

## 1.90.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **BT Gear Sets:** With BT Gear Sets on in Blackthornes Equipment 2.21.0, Tradeskills stops keeping a piece of gear once a better one takes its place in the set.

## 1.90.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Cooldowns:** The Characters tab has a Cooldowns page. It lists the craft cooldowns of all your characters and the time left on each. Ready ones come first.
- **Dedicated Study:** This perk is on the Cooldowns page too, for each character who has it. Chat tells you when it is ready.
- **Crafting Tools:** When your queue's materials come out of the bank, the tools those crafts need come too, like a Blacksmith Hammer or a runed rod. A tool stays in the bank when you already have one that does the job.
- **Tools You Need:** A tool your queue needs stays in your bags. Butler keeps it, and the Mail page no longer offers it to another character.
- **Fix.** The arrow beside a sorted column heading shows whole. It looked cut in half before.
- **Fix.** In Русский, transmute names show whole in chat and on the Characters tab.
- **Fix.** In Français, transmutes that share a cooldown show as one line, "Transmutation".
- **Fix.** In 简体中文, the colon on the Writs list's "Done" line shows right.

## 1.89.3

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Sell Marked and Disenchant Next leave alone the crafted items Butler keeps: ones set to Keep For Now, ones in an equipment set, ones you bought back and anything else it keeps.
- **Fix.** Disenchant Next picks the spare copy when Butler keeps another one.
- **Fix.** The My Bags list on the Disenchanting tab leaves out items you bought back or set to Keep For Now in Butler.

## 1.89.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** On the Snipe tab, hovering a green like "of the Monkey" shows its stats, and its row shows the full name.
- **Fix.** With Watch on Priced Items, Snipe uses the price of that exact green. "Of the Monkey" and "of the Bear" each have their own.
- **Fix.** These greens stay on the Snipe list when a search starts, and Buy works on them.
- **Fix.** Sell Marked no longer sells crafted items you keep on this character. Only whole stacks past that number are sold.
- **Fix.** Sell Marked counts stacks right. One stack of 11 says "1 stack to sell".
- **Fix.** Disenchant Next leaves the items you keep on this character alone.

## 1.89.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Show Percent of Value on the game's auction house uses the price of that exact green. "Of the Monkey" and "of the Bear" each have their own.

## 1.89.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Disenchant Value:** This line on item tooltips is purple.
- **Fix.** While a scan runs, the List buttons on the Sell list stay on "wait" until you can list again.
- **Fix.** Sell Marked no longer offers the tools you craft to keep: the five runed enchanting rods, Arclight Spanner, Gyromatic Micro-Adjustor, Philosophers' Stone and Salt Shaker.
- **Fix.** Those tools no longer get an AH, DE or Vendor button on the Queue tab.

## 1.88.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Count Master Chef:** A new switch for cooks. Turn it off and prices and profit leave out the extra food the Master Chef perk gives. It starts on. It's in Settings, on the Pricing page.

## 1.87.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The Queue tab no longer shows a big loss on a craft when its materials are already in your bags.
- **Fix.** Picking a craft on the Profit tab lists its materials when there is room. It used to show only "+3 more materials".

## 1.87.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **List This Many:** Pick how many of each item your Sell list puts up. List Next lists that many, then goes on to the next item. Leave the box empty to list all of them. It's in Settings, on the Auction House page.

## 1.86.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Stop at a Cooldown Craft:** Road to 300 can stop at the skill a craft with a cooldown needs: Tailoring 230 for Mooncloth, Alchemy 275 for Arcanite and Leatherworking 250 for the Salt Shaker. The road, its total and Queue To all end there. Each of the three professions keeps its own pick.

## 1.85.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Cheaper Books:** When the Expert book for Cooking, First Aid or Fishing costs less at the auction house than at its vendor, Road to 300 says to buy it there. The road's total counts that price.
- **Fix.** At a goblin auction house, profits take off the 15% it keeps. They took off 5% before.
- **Fix.** A sale is counted once when you have more than 50 mails waiting.
- **Fix.** A returned auction is no longer counted twice while another one like it is still loading.
- **Fix.** A bank with tabs no longer counts items from the old bank slots.
- **Fix.** Talking to a goblin in town no longer counts as a visit to the goblin auction house.
- **Fix.** A search the game turned down can be tried again at once.
- **Fix.** Queue Done counts enchants.
- **Fix.** Runecloth Bag lists the right materials.
- **Fix.** A recipe price seen at its vendor no longer gets the Bartering discount twice.
- **Fix.** Disenchanting takes off the auction house's cut before it compares with a vendor's price.
- **Fix.** A gold goal Tradeskills can't read, like "5k", no longer clears your goal.
- **Fix.** Snipe skips an item once you have enough of it, and a click on a row no longer drops a buy you are paying for.
- **Fix.** My Auctions keeps each group together, and overcut listings have their own heading.
- **Fix.** A number typed in Keep on Hand, Want or Most I'll Pay is saved for the item you typed it for.
- **Fix.** The Sell drawer stays where you dragged it.
- **Fix.** Send works again after a mail that could not be filled, and "Sent to" names the right character.
- **Fix.** The picked suffix's prices follow a new scan.
- **Fix.** Crafts That Pay counts only the crafts it can show.
- **Fix.** Cancel in Tidy Up always puts your last pick back.
- **Fix.** The Welcome card counts as seen when you close it with Escape.
- **Fix.** Columns fit their words at every Text Size.
- **Fix.** A window you closed and opened again stays open when you leave the vendor.
- **Fix.** In the glass look, the fold gem on the sell list and craft pane is glass too.
- **Fix.** The step box goes away with the arrow.
- **Fix.** Find a Setting leaves out Colors: when your Window Style hides it.
- **Fix.** Floating panels close the gap when the step box moves off their shelf.
- **Fix.** What's New uses the font you picked.

## 1.84.1

**This round of updates is all about making the Blackthornes addons faster and lighter on memory.** Here is what got better, along with a few fixes.

For WoW: Forever (interface 16001). Restart the game fully after updating.

- **Memory:** With a lot of saved prices, Tradeskills uses about 30% less memory after login, and about 50% less after a full scan.
- **Login and logout:** The biggest step at login takes about 50% less time. Logging out after a full scan takes about 80% less.
- **Auction house and mailbox:** Both open in about 50% less time.
- **Crafting:** Working through your queue with Profit open uses up about 40% less memory.
- **Tabs:** Going back to Prices takes about 80% less time, and searching Level Up takes about 65% less.
- **Fix.** Buy Sets no longer pays twice for a row, or goes past your spend limit, when the game turns down a buy and you try again.
- **Fix.** Looking up one version of an item, such as "of the Wolf", no longer changes the prices of its other versions.
- **Fix.** Check Places stops when you leave the auction house. It used to stay stuck until a `/reload`.
- **Fix.** Road to 300 stays on the recipes you queued when prices move. For crafts already in your queue, press Queue To 300 once more.
- **Fix.** Silver and copper boxes show the whole number at Large and Larger Text Size.
- **Fix.** The best times under the price graph show in your game's language, and hours are written the way your language writes them.

## 1.84.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Boats and Skycutters:** Take Me There knows more rides: Stormwind Harbor to Auberdine, Menethil Harbor to Southshore and Feathermoon Stronghold to the Forgotten Coast for the Alliance, and Steamwheedle Port to Powderfuse Port for both sides. It also knows the skycutters to Zephras Isle, from Dalaran for the Alliance and from Mulgore for the Horde.
- **Fix.** The wait shown for a boat or zeppelin goes by how long the ship's round trip really takes.
- **Fix.** A trip from Orgrimmar to Undercity takes the zeppelin that goes straight there, not the one to Grom'gol.
- **Fix.** Take Me There keeps your trip and its steps while you are out at sea.

## 1.83.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Goal Reached Window:** A new switch on the Settings Panels page turns off the window that opens when you reach your gold goal, and the new goal window after it. The bar still cheers.
- **Disenchants on Screen:** A new switch on the Chat page turns off the notes that show when you disenchant.
- **Buy Button at Vendors:** A new switch on the Mail & Vendors page hides the Buy Materials button at vendors.
- **Take Materials Button:** A new switch on the Mail & Vendors page hides the Take Materials button at the bank.
- All four switches are on to start.

## 1.82.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Gear for Alts:** Gear Blackthornes Butler is keeping until an alt is close to its level stays out of the Sell list, List All and List Next.
- **Common Gear:** With Butler's new Sell Common Gear Drops on, white gear Butler will sell to a vendor stays out of them too.

## 1.81.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Keep on This Character:** On the Sell list, what the character has in the bank counts toward the number, so fewer copies are held back. Keep Counts the Bank on the Queue page in Settings starts on. Turn it off to keep the whole number in your bags.

## 1.80.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **SELLS on the Profit tab:** It shows the price of one. When a craft makes more, it says so after the price, like x1.5. COST and PROFIT are still for the whole craft.
- **Average Price:** With Profit at Average Price or List At: Average Price on, Profit counts today's cheapest listing when it is lower than the average. The price you list at does not change.
- **Fix.** Gear, bags and recipes keep their full price in the Sell list. A belt listed at 84s could fill in as 1s.
- **Fix.** Quick buy on the Disenchanting tab checks gear against your limit by its full price.
- **Fix.** The percent of value on the game's auction house rows is right for gear.
- **Fix.** After a page-by-page scan, Tradeskills checks your crafts and materials whose prices fell a lot. Keep the auction house open while it works.
- **Fix.** The open Profit tab updates when a search finds a new price.

## 1.80.0

For WoW: Forever (interface 16001). Restart the game fully after updating.

- **Trades count as sales:** Items you sell to another player in the trade window count in Profit by method. The Sales tab has a new Trades page. Trades with an odd price wait there for you to pick Count as Sale or Leave Out. Count Fair Trades for Me starts on.
- **Take Materials:** A button over the bank takes out what your queued crafts still need. With Blackthornes Butler on, its own bank button does this.
- **Almost There:** When there is room, My Crafts also lists crafts that lose only a little. Pick one to see what its costliest material must cost for it to pay.
- **Speed:** Tradeskills does less work at login. Each tab is built the first time you open it, and only your own language is loaded.
- **Prefer TSM Prices:** It uses TSM's price once your own scan is an hour old.
- **Profit:** Hover a row to see how many each craft makes, when it makes more than one.
- **My Crafts:** It opens on its top craft. A click on the name under Best Right Now picks that craft.
- **Fix.** Chat says a transmute is ready once, not after every craft.
- **Fix.** Sales and Profit by method count every sale to a vendor. An item you buy back comes off the count.
- **Fix.** The Pay button for a Favor goal keeps its own item's price when you click another item at the auction house.
- **Fix.** In the craft queue, the line under a name is grey, or gold when queued. It is no longer red.
- **Fix.** The price's hover says 1.5 when a craft makes 1.5. It said 1.
- **Fix.** In the glass look, notes that float at the top of the screen have a dark back.

## 1.79.11

For WoW: Forever (interface 16001). Restart the game fully after updating.

- **Look.** The marks on the round window buttons (close, fold, swap) are drawn in one matching style, and read better over a bright world.
- **Look.** Lists that open and shut use one plus and one bar on every page.
- **Look.** The See-Through button on Goblin Gold is an empty ring while off, and half gold while on.
- **Look.** Drop-down arrows, the search box, right-click menus, done checks, the better gear arrow on item icons, and the price trend arrows in an item's hover have new marks to match.

## 1.79.10

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The Mail for Alts list beside the mailbox comes back when there is something new to send, like an item you just made. You no longer have to close and open the mailbox.

## 1.79.9

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Item names on the Disenchanting tab show in your game's language. A name saved once in another language no longer stays.

## 1.79.8

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The Hidden Items window scrolls to show every hidden item. A search box over the list finds an item by name.

## 1.79.7

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** In the Craft queue, a craft with some of its materials names what is missing, not "No materials." Its hover lists each missing material.
- **Fix.** What's New: Open in Settings only opens the window. A second click no longer closes it.

## 1.79.6

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** With Mail for Alts off, the list beside the mailbox stays shut. It no longer opens for the disenchanter's gear.

## 1.79.5

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** In the glass look, words have a soft shadow.
- **Fix.** In the glass look, lists are a step darker, and filter and heading rows a step lighter.
- **Fix.** In the glass look, a soft light runs just inside the window's edge.
- **Fix.** At the auction house, the join gem on the Full Window puts Tradeskills in the one window beside the auction house, with the drawer in it.
- **Fix.** In the glass look, the tabs no longer hang below the bottom of the one window.
- **Fix.** On the game's auction house, Show Percent of Value lines up the percent at the left of the price column on every row.
- **Fix.** The Made For line counts what you paid for materials you bought on the auction house.

## 1.79.4

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The Disenchanting tab shows a 0.5% Nexus Crystal chance as 0.5%, not 1%.

## 1.79.3

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Bought For shows the whole price when one buy takes items from more than one seller.

## 1.79.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** In the glass look, grey words and red numbers are easier to read.
- **Fix.** In the glass look, grey, blue and purple item names are easier to read. Shaman names take the same lighter blue.
- **Fix.** In the glass look, words on the picked row and on the row under the mouse are easier to read.

## 1.79.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Try Glass on the new look card, and the Reload buttons in Settings, reload your game again.
- **Fix.** My Crafts on the Profit tab fits at every text size and in every language. Nothing overlaps, runs past the edge or ends in "...".
- **Fix.** Recipes that aren't in the game, such as Glowing Chitin Armor Kit, are gone from the recipe lists.
- **Fix.** The buttons on the new look card grow to fit longer words.
- **Fix.** At Larger text, the auction house drawer's words fit. Nothing is cut short or sits on top of other words.

## 1.79.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Glass look:** Glass is the new default look: smoked glass with a thin gold rim and cut corners. A new save starts on it. If you already had a look, a card asks once, for all the addons, if you want to try it. Window Style in Settings has three picks: Glass, Gold Frame and Game.
- **Coins:** In the glass look, money shows as coin pictures.

## 1.78.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The game's enchanting window no longer stays invisible after you close Enchant by the Sheet.

## 1.78.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **My Crafts columns:** When the columns you picked on Profit's My Crafts don't all fit, a bar under the list slides them sideways. Shift and the mouse wheel move it too.
- **Fix.** The window no longer opens again on Butler after you leave a vendor.

## 1.77.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Price History from a row:** On the auction house drawer's Sell, Buy and Lists rows, click an item's icon to open its Price History.

## 1.76.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Enchanting materials show by their name in your game's language.
- **Fix.** Some Chinese words on the Sell list, the trainer line and the disenchant chat line are fixed.

## 1.76.1

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Fix.** Each addon now has its own section, with its name, on the Key Bindings page.

## 1.76.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Blackthornes UI look:** With Blackthornes UI, buttons, switches and gems take its new look.
- **Fix.** With Polestar picked under Arrow:, Take Me There no longer opens a place already checked off.
- **Fix.** Made For, Last Posted, Costs Now and Profit Now on tooltips follow Value on Tooltips.
- **Fix.** Forget Character also clears what Butler keeps for that character.
- **Fix.** A material the game's count once ran ahead of comes back into your craft counts.
- **Fix.** Set Default turns Keep on Hand back on and Keep Kept Items Out of Crafts back off.
- **Fix.** Writs show one zone heading per map, in your game's language.
- **Fix.** When two equipment sets share an item, the Sell list keeps a copy for each set.

## 1.75.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Other Farmed:** On the Sales tab's Profit by method, Farmed opens into Skinning, Mining and Herbalism rows. Loot, fish and everything else stay together in a new Other Farmed row.
- **Fix.** Goblin prices and other realms' prices are trimmed and packed like your own, which keeps your save smaller.
- **Fix.** Sorting by Trend and logging out take less time.
- **Fix.** Windows with buttons the game guards in a fight wait for the fight to end before they move below Blackthornes UI's bar.

## 1.74.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** With the queue shared across characters, it no longer plans transmutes or Mooncloth for the bars and cloth a craft needs. It buys them, unless the craft is set to Make on the Level Up tab.

## 1.74.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The Sell list no longer risks closing the game on a Mac when you have a saved gear set.

## 1.74.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **On Every Character:** a new switch under Disenchant Results on the Tooltips page, off to start. Turn it on to see what an item breaks into on every character, not just the ones with Enchanting.
- **Fix.** With Blackthornes UI, windows stay below its bar only while the bar is along the top of the screen.

## 1.73.13

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The Alchemy Level Up road no longer lists potions you can't learn yet, like Mageblood Potion and Major Troll's Blood.
- **Fix.** Poisons and other crafts the game makes without a reagent no longer say "need materials".
- **Fix.** A vendor sale from before a game update no longer shows a losing vendor flip on the Deals tab.
- **Fix.** When a vendor won't buy an item, only that item is marked as worth 0 at the vendor.
- **Fix.** A new listing no longer matches a cheaper auction of yours that already sold or was cancelled.
- **Fix.** A buyout is counted in the mail and on the paid list, even when another search answers just before your click.
- **Fix.** When the auction house turns down one buy and takes the next, the right item is written down.
- **Fix.** A row's search right after Search All goes out as it should.
- **Fix.** A buy from your own list's Search All is counted once, so the list keeps what you still need.
- **Fix.** The buy box counts down with each buy.
- **Fix.** A single item's search is asked again when it gets no answer.
- **Fix.** With the drawer folded, the mouse wheel moves the camera again.
- **Fix.** Faded auction house windows take no clicks.

## 1.73.12

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Search All on a shopping list waits longer for its turn at the auction house, and asks again when its search gets no answer.

## 1.73.11

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Vendor prices saved before a game update are checked again. Golem Heart and Maker's Spark now show the 50s a vendor pays.
- **Fix.** Items a vendor won't buy, like Blinding Powder, are worth 0 at the vendor and leave the Deals tab and Snipe.

## 1.73.10

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Search All on a shopping list fills the Buy tab on your first auction house visit, too.

## 1.73.9

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The "Bought For:" price in item tooltips is right after two quick auction house buys in a row.

## 1.73.8

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Change.** In the Craft Queue, profits show the g, s and c in gold, silver and copper. The numbers stay green or red.

## 1.73.7

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** With DE picked on the Profit tab, a craft that can't be disenchanted shows its auction house or vendor profit in the Queue and the craft pane.

## 1.73.6

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Recipes show the new materials from the December 11 game update. This covers 17 potion and elixir recipes, and 4 Alchemy recipes that now need a new material.

## 1.73.5

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The Disenchant button stops offering an item the game won't let you disenchant.
- **Fix.** An item you moved, sold or mailed is no longer marked as one you can't disenchant.
- **Fix.** Your favorites stay on the Buy tab after the auction house opens.

## 1.73.4

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The tooltip's Profit Now for a Goblin Mortar matches the Profit tab.
- **Fix.** Using a scroll or other item from your bags no longer shows a "tried to call a protected function" error.
- **Fix.** A list's Search All results stay on the Buy tab the first time you open the auction house.

## 1.73.3

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Items you keep no longer show on the Disenchanting tab's bag list. With Keep on This Character, only the copies past the number you keep show.
- **Fix.** The Material Finder no longer suggests breaking items you keep.
- **Fix.** The mouse wheel no longer scrolls a window that is hidden from view.

## 1.73.2

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Small update.** Nothing changes in how you play.

## 1.73.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** With Show Percent of Value on, the percent stays inside the price column in the buy window.
- **Fix.** After Search All on the Buy tab, picking an item with many listings fills the amount you still need again, in place of 1.

## 1.73.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **New.** Goblin Gold has a round See-Through button in its top right corner. A click turns See-Through off, or back on at the last level you picked.
- **Fix.** With "At The Auction House:" set to Stay Closed, Tradeskills stays closed at the auction house, even when "Open By Itself At:" has Vendors on.
- **Fix.** With "At The Mailbox:" set to Stay Closed, the mail list no longer shows beside the one window when another addon opens it at the mailbox.

## 1.72.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Closing a goblin auction house during a scan no longer puts goblin prices in with your own side's prices.
- **Fix.** Trips keep the right spot for where your Hearthstone lands, even after a Hearthstone into the zone you were already in.

## 1.72.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **New.** Profit at Average Price, in Settings > Pricing, counts a craft's sale on the Profit tab at the week's average price. It starts off.
- **New.** Sales Details on the Tooltips page can be set to Off. Off hides Demand and the sales lines under it on item tooltips.
- **Fix.** With Count Gold On: All Characters, a goal set in Gold Goal shows on the Gold Tracker.
- **Fix.** Profit counts Master Chef's extra cooking yield.
- **Fix.** A Farmer goal set from the Gather tab stays while its craft is still queued.

## 1.71.0

For WoW: Forever (interface 16001). A full restart is needed after updating, since a file was added.

- **New.** Show Percent of Value, in Settings > Auction House, puts a small percent beside each price in the auction house lists: that price as a percent of the item's Auction Value. Green is under 90%, white is 90 to 110%, red is over 110%. Hover the number to see the Auction Value. It starts off.

## 1.70.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** With Prefer TSM Prices on, the tooltip's Auction Value shows the TSM price.
- **Fix.** Recipes not yet learned show the cheaper materials from the December 8 game update. This covers the recipe book, Road to 300 and learn costs.
- **Change.** On the Profit tab, a Keep in Stock number learned from your sales shows with a ~, like 0/~3. A number you typed shows as before.

## 1.70.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Change.** Craftsman's Writs treat each writ as one-time. A writ you turn in stays done.
- **Change.** Writs show the new rep: 175, 225 and 300.
- **Change.** Expert writs stay hidden below level 20, and Artisan writs below level 35.
- **Change.** The rep goal counts the You're Hired! and Special Deliveries quests.

## 1.69.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** On the auction house Sell tab, Hide Losses, Overcutting, Crafted Only and Hidden now stay inside the drawer when it sits beside the auction house. They wrap to a second line when they don't fit on one.

## 1.69.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **New.** Hide Camp Crafts on the Profit tab. Turn it on to leave out crafts that need a camp station, like a Loom or an Iron Oven. It works on My Crafts, All Recipes and Recipes to Learn. Off at first.
- **Change.** Per Day moved to the top bar of the window, left of Lists. It shows while the Profit tab is open.
- **Fix.** On the Profit tab, a craft's materials no longer draw over its price lines in a short window.

## 1.68.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** A character who unlearns a profession no longer shows it or its crafts.
- **Fix.** With Polestar picked under Arrow:, our route lines stay off the minimap.

## 1.68.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **New.** Enchant by the Sheet. With the character sheet and the Enchanting window open, a small Enchanting panel sits beside the sheet. Pick an enchant, then click a gold ring on a slot to pick the item. Turn it on in Settings, Profession Window.
- **New.** Each Snipe row has a red x. Click it to stop seeing that item in Snipe. Settings lists them under Ignored in Snipe, with Restore.
- **Change.** Priced Items in Snipe no longer shows white weapons and armor.
- **Change.** Prices from a goblin auction house (Booty Bay, Gadgetzan, Everlook) are kept apart from your side's prices. They are used only while that house is open.
- **Fix.** Deleting a shopping list no longer moves another list's search or Buy Sets run onto the wrong list.
- **Fix.** An open Butler window shows a new Keep on Hand number right away.

## 1.67.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **New.** Easier Shopping lists. New List now sits at the top beside Paste a List. New List, Rename, Copy and Paste a List share one List Name row, and Make List opens the new list ready for its first item.
- **New.** An open list ends with an Add Item row. Type a name and pick it from the names under the box, or Shift-click an item.
- **New.** At the auction house, one Search All button under the list name searches the whole list, one item at a time.
- **Fix.** Butler no longer mails away copies that Keep on Hand still needs on the character playing.
- **Fix.** An amount box with the keyboard no longer blocks the name row in a list.

## 1.66.5

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Rows in the Shopping lists window no longer overlap. The amount box, Search and x now sit on the name line.

## 1.66.4

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Listing goods from the Sell list no longer warns that they did not show up in your auctions when they did.
- **Fix.** Prices on the Sell list show in full next to the deposit.

## 1.66.3

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The Sell list matches your own price only while that listing is still up.
- **Fix.** Items in cash on delivery mail no longer count as on hand for the queue and shopping list.
- **Fix.** Buy Sets waits longer for a buy to go through and no longer buys the same row twice.

## 1.66.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Take Me There.** Show the Way is now Take Me There on Level Up, Road to 300 and the writs list.
- **Fix.** A profession cooldown with days left no longer says it is ready when you log in.

## 1.66.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Butler's Bags window moves materials out of Auction as soon as their craft is queued.
- **Fix.** The Characters tab shows Fishing with the other professions.

## 1.66.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Extra Profit.** Under Worth More As on an item tooltip, a line shows how much more one item brings as the craft than sold after the cut, for example "1s 12c each, 3% more". It follows your Worth More As choice of Off, Shift or Always.
- **Use My Minimums.** Worth More As can name only crafts that make your Minimum Profit and Minimum Margin, on the tooltip and on the Sell list. It starts off. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Tooltips page. 4. Set Use My Minimums: to On.
- **Fix.** AGE on the Profit tab turns the warning color when the newest scan did not read the price of the made item or of a material.
- **Fix.** Profit prices two or more of a material the same way as one, including a Prefer TSM Prices or guildmate price.
- **Fix.** A page-by-page scan runs to the last page of the auction house.
- **Fix.** The page-by-page scan progress bar fills toward the item count of your last whole scan.
- **Fix.** Stopping a scan, or leaving the auction house, keeps the pages already read.

## 1.65.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Keep on Hand switch.** Keep on Hand: has an Off and On switch. Off hides the box on the profession window, stops the auto queue and stops the Sell list hold. To turn it off: 1. Open Tradeskills. 2. Click Settings. 3. Open the Queue page. 4. Set Keep on Hand: to Off.
- **Fix.** Keep on Hand queues a craft only when you, or a character you can mail, know the recipe.
- **Fix.** The arrow puts itself away about 3 seconds after you arrive when TomTom or Polestar shows the way.
- **Fix.** With Polestar picked and then turned off, TomTom gets the place.
- **Fix.** Buy instead on a sub-craft stays set after a `/reload`.
- **Fix.** When ore is in your bags and some bars are held, the queue smelts what is still short.
- **Fix.** Sell Marked and Disenchant Next leave out items on Butler's Always keep, Always bank and Always mail lists.
- **Fix.** Goals set from the Gather tab show the item's icon in Farmer.

## 1.64.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Polestar.** Tradeskills can hand its arrow to Polestar. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open All Addons, then Every Arrow. 4. Pick Polestar in Arrow:. The row shows only when Polestar is installed.
- **Arrow.** The Show the way arrow shows "You're there" for about 3 seconds after you arrive, then puts itself away with its map marker.

## 1.63.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Green and red profit.** Profit shows green when a craft pays and red when it loses, beside each recipe in the profession window and on the Queue tab's Profit: line.
- **Recipes updated.** Five recipes match the latest game build.
- **Fix.** The queue smelts the ore in your bags instead of buying the bars.
- **Fix.** Worth More As on a tooltip uses the price you would list for.
- **Fix.** Prefer TSM Prices now covers random "of the" greens.
- **Fix.** The Tradeskills window comes in front of the craft queue again after you turn One Window off.
- **Fix.** On a controller, the mailbox no longer stops jump and interact after Tradeskills sends mail.
- **Fix.** The lists at the bottom of the Queue page in Settings scroll all the way down.

## 1.62.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Keep on Hand.** Keep a number of a craft in stock for your own use, and Tradeskills queues the missing ones. To set it: 1. Open a profession window. 2. Type a number in Keep on Hand: beside Track Recipe. You can also set it in Settings: 1. Open Tradeskills. 2. Click Settings. 3. Open the Queue page. 4. Use the Keep on Hand list.
- **Hide Bind on Pickup.** Learn Next and Recipes to Learn can leave out crafts that make Bind on Pickup items. It starts off. To turn it on: 1. Open Tradeskills. 2. Click Learn Next, or open Recipes to Learn on the Profit tab. 3. Turn on Hide Bind on Pickup:.
- **Deposit on the Sell list.** Each row shows its deposit, and the total sits beside the listing length.
- **Fix.** A Bind on Pickup craft is no longer priced at the auction house.
- **Fix.** The Sell list holds a recipe that Butler keeps for a character who can learn it.
- **Fix.** Cooking shows under Keep in Stock by Profession.
- **Fix.** Enchanting crafts stay off the Disenchanting tab after the Enchanting window opens.
- **Fix.** A character saved on a "?" realm no longer gets mail or crafts meant for another server.

## 1.61.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Goblin Gold.** The gold bar shows your goal on the left, like Goal: 200g, and the gold left to reach it on the right, like Left: 49g. At the goal it says Goal reached!.

## 1.60.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **One Settings window.** Settings for all five Blackthornes addons open in one window. To open it: 1. Open Tradeskills. 2. Click Settings. All Addons and Tradeskills are in the left column.
- **Bronze Plate buttons.** Buttons are dark metal plates with gold words. The main button is bronze.
- **Worth More As on Tooltips.** An item's tooltip can show the craft you know that makes the item worth more, like the Worth More As row on the Sell list. It starts off. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Tooltips page. 4. Pick Shift or Always for Worth More As on Tooltips:.
- **Pick a queued craft.** Click a craft on the Queue tab to see only its materials. Click it again, or click Show All, to see the full list.
- **Lost deposits.** An auction that expires or is cancelled keeps its deposit. The Sales tab shows that loss in red, and Profit by method takes it off. Ignore Deposit leaves it out.
- **Prefer TSM Prices.** With the switch on, TSM's price takes over from your own scan whenever TSM has one, at any scan age. Posting prices still come from your scans.
- **Buy Materials.** At a vendor, the Buy Materials button also buys materials that are cheaper at the auction house, once the ones this vendor is the place for are bought.
- **Plainer screens.** The Queue, Sales, Stats, Profit, Level Up, Prices, Disenchanting, Deals, Favors, Characters, Bank, Shopping Lists, Ready to Sell, Mail Report, Goblin Gold, Enchant and Welcome screens show fewer extra lines. The number that matters leads, and notes sit on hovers.
- **Switches and Title Case.** Check boxes on tab toolbars are switches. Buttons and headings are in Title Case.
- **Queue footer.** The Queue footer is one line. The main window footer shows only a scan's progress.
- **Chat.** One chat line shows when a batch of crafts ends, not one for each craft.
- **See-through panels.** While a see-through panel has no mouse on it, its words get a thin black outline and grey words turn light parchment.
- **What's New and About.** Both windows have a cleaner top, and Show After Updates and Motion are switches.
- **Fix.** Setting your own price in the price editor and clicking List no longer gets blocked by the game.
- **Fix.** Butler no longer works from an old scan when Prefer TSM Prices is on.
- **Fix.** The Buy Materials button no longer goes missing at a vendor when a material is left for the auction house.
- **Fix.** Login, loot, coins and the mailbox cause less stutter.
## 1.59.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Learn Next no longer lags the first time it opens.

## 1.59.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** A craft you never scanned shows no profit in the craft list and the queue.
- **Fix.** The queue drops the last craft when the items land in your bags in two parts.

## 1.59.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Butler jobs.** Butler can take a craft off your queue, or forget a mail, from its job menu. It needs the new Butler.
- **Fix.** Recipes to Learn leaves out recipes for a specialty you cannot have. A specialty you have not picked yet shows "Needs Gnomish Engineer." in the where to learn lines.
- **Fix.** A Weaponsmith with no master picked keeps the master smith recipes in Recipes to Learn.
- **Fix.** Learn Next with Have Skill ticked keeps your Cooking and First Aid recipes.
- **Fix.** Cooking and First Aid skill is read for the Wishlist, Road to 300, Shuffle, alt level up and Butler.
- **Fix.** Crafts you owe an alt clear once you sell, use, trade or delete the items.
- **Fix.** Opening a profession window no longer hitches.
- **Fix.** Sells In takes both its numbers from the same place.
- **Fix.** Picking an item in Search all fills in the crates' share as well as the queue's.
- **Fix.** Elixir of Minor Strength shows as a trainer recipe at skill 15, not a starter.
- **Fix.** Butler's Craft rows skip crafts you ignored on the Profit tab.
- **Fix.** Butler's job menu offers its clear rows only when there is something to clear.

## 1.58.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** A random green you are the only one selling is no longer told to wait because of a cheaper copy with another suffix.

## 1.58.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Price trends.** Item tooltips show Week Average, Month Average, Trend (30 Days) with an up or down mark, and Sells In. Auction Value, Lowest Posting, Sold a Day and Listed Now also fill in from the daily price list when your own scans have none, tagged (daily prices).
- **Sell list.** Each row gets a last line, like Price up 11% this week., Price down 18% this week., Price steady. and Sells in about 5 days.

## 1.57.3

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Transmute: Iron to Gold and Transmute: Mithril to Truesilver each show their own 1 hour wait, not the 2 day wait of Arcanite.
- **Fix.** When nobody lists a material for a sub-craft on the auction house, the sub-craft is made from the materials your characters on this realm hold.

## 1.57.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Road to 300: Queue Step adds up the materials when two steps use a recipe you still have to learn.
- **Fix.** Listing a green no longer says it is in use right now when it sits in the game's Sell slot.

## 1.57.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Quick scan keeps listening after the game sends an empty answer first.
- **Fix.** Alts mail the materials for sub-crafts, like Stonescale Oil, to the character who crafts the potion.

## 1.57.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Windows.** Windows no longer have the pointed name plate on top. The name sits in the top left corner.
- **Salvager.** Butler's Disenchant worth uses your Salvager results once you have learned them at a Salvager. Chat says when.
- **Fix.** Items Enchanting makes, like Dreambough Wand, are no longer offered for disenchanting.
- **Fix.** Snipe stops buying once a shopping list is full, counting buys still in the mail.
- **Fix.** Learn Next and Road to 300 no longer stall the game when they open.

## 1.56.4

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Recipe notes about where a recipe comes from read the same for every recipe.

## 1.56.3

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The Sell list no longer says "Still listing the last one" when nothing is being listed.
- **Fix.** An item that is in use now says "[item] is in use right now. Put it back in your bags and try again."

## 1.56.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Undercut By now applies to looted items that no recipe makes, such as greens.
- **Fix.** Show Waiting, when switched off, now hides every Waiting row on the Sell list, not only the ones from Butler.
- **Fix.** A random green is priced from its own suffix when nothing is listed. With no recent price of its own, it shows no price.
- **Fix.** Craft Next makes the Road to 300 steps in the order of the road.
- **Fix.** Six lines in Settings and the Queue show in your language again.

## 1.56.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Show the Way no longer sends a character to a trainer of a specialty it does not have, such as Elemental, Dragonscale or Tribal Leatherworking, Armorsmith or Weaponsmith, or Gnomish or Goblin Engineering.
- **Fix.** Butler's gold goal leaves out recipes for a specialty the character does not have.
- **Fix.** Recipes that need a specialty are mailed only to alts that have it. An alt shows its specialty after you log in on it once.

## 1.56.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Use Merchant's Favor.** A new switch for the Road to 300. It starts off, and recipes that cost Merchant's Favor or a token stay off the road. Switch it on and the road can pick favor recipes, as far as your favor goes. The step says Buy it from NAME in ZONE for N Merchant's Favor, and a line under the bar says how much favor the road uses. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Pricing page. 4. Under Road to 300, switch on Use Merchant's Favor:.
- **Quest recipes.** The Road to 300 can pick a recipe a quest gives, such as the Imperial Plate pieces from Derotain Mudsipper in Tanaris. The step tells you which quest to do.
- **Where the road stops.** When the road ends short of 300, a line says so and names the way past it: learn a specialty, or find a drop or quest. The Tailoring road now goes to 295.
- **Green crafts.** A green craft wins over a costly yellow one when a point costs at most half as much and saves at least 1g a point.
- **Fishing zones.** The Fishing road names Stranglethorn Vale for 125 to 150, Dustwallow Marsh for 150 to 225 and Tanaris for 225 to 300.
- **Camp stations.** A recipe that needs a station a camp builds, such as an Iron Oven or a Loom, stays off the road until you know how to make the station or carry one.
- **Enchanting rods.** An enchant that needs a rod you lack gets a step to make the plainest rod first. A later step says Keep this rod. The next enchants need it.
- **Recipe sellers.** The road knows eight more recipe sellers, and a recipe sold for gold and for favor is bought for gold.
- **Steady routes.** The arrow keeps the way you are on unless a new way saves a tenth of the trip or 30 seconds.
- **Tram.** Trips take the Deeprun Tram between Stormwind and Ironforge once you have ridden it. The step says Take the tram to NAME and Get on at the NAME station.
- **Teleports.** Trips can start with a Mage or Druid teleport you know, when you carry its rune and it is ready. The step says Cast SPELL.
- **Walk Around Danger.** Walks go around zones far above your level and the other side's towns. The step says Goes around ZONE.
- **Lead Me to My Body.** When you die, the arrow points to your body and shows how far.
- **Trail on Minimap.** Gold dots on the minimap show the walk ahead.
- **Boat and zeppelin waits.** After your first ride on a boat or zeppelin, the step says when the next one leaves. Trips pick the one that comes soonest.
- **Learned paths.** Walks over a zone line follow the roads and tunnels you have walked. The step says Along the road to NAME or Through the tunnel at NAME.
- **To change them.** 1. Open Tradeskills. 2. Click Settings. 3. Open the Windows page. 4. Find Use Teleports:, Walk Around Danger:, Trail on Minimap: and Lead Me to My Body: next to Guide Me:. All four start on.
- **Fix.** The one window stays on screen when a page makes it taller, and after a change of screen size or UI scale.
- **Fix.** The Salvager chat line says what the materials are worth.
- **Fix.** Less stutter when prices change, a scan finishes, you loot and the Sell list redraws.

## 1.55.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** With Keep Kept Items Out of Crafts on, the queue makes a part you keep and can craft, and the list no longer says to buy it.
- **Fix.** Adding, changing or removing a craft in the Queue works on this side's row when the other side has the same craft queued.
- **Fix.** Clear All in the Queue clears only this side's crafts.

## 1.55.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Bought and Broken.** The Disenchanting tab has a new Bought and Broken page. It shows what you spent on items you bought to disenchant, what they gave, and your profit, for Today, 7 Days, 30 Days or All, and for Snipe or Buy One buys. The page shows up once this realm has a buy marked to disenchant. Nothing to turn on.
- **Keep Kept Items Out of Crafts.** Your queue skips the items you keep on a character, bank first and then bags. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Queue page. 4. Switch on Keep Kept Items Out of Crafts:. It starts off.
- **Waiting words.** A Sell list row that waits says the prices: "Waiting, cheapest listing X, your least is Y", or "Waiting, vendor pays X, auction usually Y". A narrow row keeps the short words.
- **Well Rested.** The Characters tab shows Rested as Full at each character's own cap, so a character with Well Rested ranks reads Full only at its higher cap. A character shows it after it logs in once.
- **Sell list keeps.** The Sell list holds back what Butler keeps for leveling and for the restock list.
- **Fix.** Never list above your own cheapest listing: the Sell list matches your own lower listing.
- **Fix.** "Cannot be auctioned" no longer shows for an item while your last listing is still going up. It says "Still listing the last one. Try again in a moment." and keeps the item.
- **Fix.** A Queue row you set to AH, DE or Vendor counts that pick in its profit, its hover, the footer total and Gold per Hour.
- **Fix.** The buy warning under Buy Now expects the same price the shopping list shows.
- **Fix.** Butler's jobs no longer ask you to mail the same materials twice, or materials a character's own craft needs.
- **Fix.** The slim craft pane keeps its round button when the queue is empty.

## 1.54.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The 7 Day and 14 Day price graphs show a craft's daily prices from before you learned it.

## 1.54.1

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Fix.** Closing the Show the Way arrow with the red X also takes off the gold map marker.
- **Fix.** Taking Tradeskills' waypoint off TomTom, or clearing it from TomTom's arrow, puts the arrow away for good. TomTom clearing it when you arrive ends it too.
- **Fix.** A newer Blackthornes arrow puts this one away for good once it has shown.
- **Fix.** The Vendor Price For buttons in Settings read Common, Uncommon, Rare and Epic in their colors and no longer overlap the next column.
- **Fix.** After Updates: in Settings fits inside its column.

## 1.54.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Price By.** The Disenchanting tab has a Price By: bar with Plain and Salvager. Salvager prices and sorts the Auction House and My Bags lists by your Salvager results, and a purple dot marks each value that comes from them. It shows only while Keep Salvager Results Apart is on, and it starts on Plain. To use it: 1. Open Tradeskills. 2. Click the Disenchanting tab. 3. Next to Price By:, pick Salvager.

Fixes:

- The price graph on the Sell list now fills its 7 and 14 day views for items you don't craft.
- Turning Mail Report off now also stops the "Mail collected" line in chat.

## 1.53.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Quick List.** The Sell list checks prices while it shows at the auction house, so your first click on a row lists it. The row button reads Checking, Listing, then Listed, and a row says if its listing did not go up. To turn it off: 1. Open Tradeskills. 2. Click Settings. 3. Open the Auction House page. 4. Switch off Check Prices Ahead:. It starts on.
- **List At.** New List At: setting picks the price the Sell list uses. 1. Open Tradeskills. 2. Click Settings. 3. On the Pricing page, under Auction Prices, set List At: to Average Price. Set it back to Cheapest Listing to list at the lowest price again.
- **Kept items.** Items you keep on a character now count for that character's crafts, in the bank too.
- **Settings switches.** Every check box on the Settings pages is now a switch, and short lists show each choice side by side. Click anywhere on a row to flip its switch. Your settings stay as they were.

Fixes:

- A listing the game asks you to confirm a second time now goes up when you click List.
- Sell list rows show the item's name, never its number.

## 1.52.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Blue colors.** The Colors row on the All Addons page has a third pick, Blue, the cool blue look from before. To turn it on: 1. Open the addon. 2. Click Settings. 3. Open the All Addons page. 4. Click Colors until it reads Blue. 5. Type `/reload`. To go back, pick Warm or Darker the same way.

Fixes:

- Road to 300 Alchemy no longer sends you to a trainer for Troll's Blood Elixir or Elixir of Fortitude.
- The Undercity trainer pins sit inside Undercity.
- The Lists window opens in front of the Tradeskills window.

## 1.51.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Faster Snipe.** The Snipe tab shows deals from your last scan at once, marked Last Scan, and checks them first. Items that were close to a deal come up more often. The footer shows how many items it checked and how long a full pass takes, with a thin gold bar under the list
- **Check Price Again.** When a material's price runs out on the Snipe tab, the buy stays and the button reads Check Price Again. A gold bar under the button shows how long the price holds
- **Vendor Price For.** Pick which item colors a vendor price counts for on the Sell list. To turn a color off: 1. Open Tradeskills. 2. Click Settings. 3. Open the Auction House page and find Buying and Posting. 4. Untick White, Green, Blue or Purple on Vendor Price For:. All four start ticked
- **Shift-click List.** Shift-click List on a Sell list row lists that one row even when Tradeskills would hold it back. The button reads List Anyway while Shift is down
- **Shift-click +.** Shift-click the + in the craft pane, or on a queued craft on the Queue tab, to queue all your bags can make
- **Lists button.** A Lists button next to Scan Auctions, and `/bts lists`, open your shopping lists away from the auction house
- **Crafts with a wait.** Crafts you can make once every few days, such as Mooncloth, count once per wait on the Profit tab. A pocket watch mark shows Ready or the time left on My Crafts, All Recipes and Your Time
- **Fix.** The buy box on a shopping list item follows that item's own Most I'll Pay.
- **Fix.** The craft queue, its materials list and mail show only crafts from your realm and side.
- **Fix.** Fill Mail for Butler takes the version of an item it names, not the version you keep.
- **Fix.** Keep on This Character holds what is in the bank too.
- **Fix.** Tidy Up on Price History keeps a reading's place when it leaves out old ones.
- **Fix.** A fold gem on a window set to a round button no longer reads "Expand this window" at the wrong time.
- **Fix.** The vendor window sits under the stack split pop-up and other buy pop-ups.

## 1.50.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** My Crafts, All Recipes and Recipes to Learn keep the same profession pick when you switch between them.
- **Fix.** All professions carries over between those three views too.

## 1.50.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Can Learn: line.** A recipe's tooltip lists which of your other characters can learn it, under Known By. It shows by itself.
- **Level up materials for your alts.** Tradeskills works out what each alt on this realm and side still needs for its Road to 300, minus what that alt already has. Butler mails it. To turn it on: 1. Open Butler. 2. Click Settings. 3. On the Keep page, tick Send Level Up Materials to Alts:. It is off unless ticked.
- **Recipes for the alt who can learn them.** Butler mails a recipe nobody knows to the alt with that profession. To turn it on: 1. Open Butler. 2. Click Settings. 3. On the Errands page, under Mail and Bank, tick Mail Recipes to Who Can Learn Them:. It is off unless ticked.
- **Leave an alt out.** To skip a character: 1. Open Butler. 2. Click Settings. 3. On the Keep page, untick the character under Characters That Get Them:. The next alt gets the item.
- **Sell list.** It holds back what an alt needs while Send Level Up Materials to Alts: is ticked. Anything past that still sells.
- **Fix.** Buy materials at a vendor buys only what this character's own crafts use. Materials for an alt's crafts are bought when that alt is at a vendor.

## 1.49.3

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Materials on your other characters only count when that character is on the same realm and faction, so they can mail them to you. This covers the craft pane, the Queue and gather lists, and the mail helper.
- **Fix.** Price History on the Sell list opens the exact item you picked, including its suffix, such as "of the Monkey", with that item's own prices.

## 1.49.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** Merchant's Favor and Craftsman's Writs never say to make an item by transmute or another craft with a cooldown. They count it as bought, and a plain craft of the same item is still made.

## 1.49.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fix.** The Sell list shows your other copies of an item when one copy is soulbound.

## 1.49.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Profit tab.** Each craft shows a 7 Days price line. A sell-speed bar sits under Demand. Three cards sit over the list: Best Right Now, Crafts That Pay and Prices Read. An empty list says what to do.
- **How This Profit Adds Up.** Click a profit to see the sale, the cut, the deposit, each material and where it comes from, and how many one craft makes. Crafts with random rolls show a range.
- **Road to 300.** Stop At buttons, Fewest Materials, No Auction House, a Skip on each step and Queue To.
- **Queue.** Sort By chips: My Order, Profit, Gold per Hour and Frees Bag Space. Queue Done Sound plays a chime when the last craft is made. It is off unless ticked.
- **My Auctions.** It lists today's sales under Sold Today.
- **Opening Tradeskills.** Three rows on the Windows page pick Full Window, Slim Panel, Round Button or Stay Closed at the auction house, a profession and the mailbox.
- **Price History.** A Price History button on the Sell list opens the Prices tab on the picked item. Keep Price History For and the Tidy Up window trim old readings. Keep Price History For starts at Always, and nothing is removed until you press Confirm.
- **Recipes to Learn.** The pane shows every material, costliest first.
- **Look.** The All Addons page has Font, Colors and Fold Gem rows, picked once for all five addons. Each starts on the look you had before.
- **Tooltips.** Lines that show only while Shift is held go at the bottom of the block under a thin gold line.
- **Fix.** The game no longer stutters while a quick scan is read.
- **Fix.** The Prices, Disenchanting, Level Up and Profit tabs open without a stall.
- **Fix.** Opening Settings no longer freezes the game while it measures the save.
- **Fix.** The save is smaller. Price readings are kept as one short string.
- **Fix.** Road to 300 skips recipes before their skill and cooldown crafts such as transmutes in every language.
- **Fix.** The Sell list sells a new copy of gear while the equipment set's own copy is worn.
- **Fix.** The minimap button stays where a button drawer puts it.

## 1.48.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Bartering.** Vendor prices count the Bartering perk from the Legacy perks you have spent points on.
- **Costs Now.** The item tooltip shows a Costs Now line above Profit Now.
- **Bought stock.** Items you bought at the auction house are costed at what you paid, and their sales show under Flipped in Profit by Method.
- **Arcane Salvager.** The Lucky line and its sound are back for lucky disenchants.
- Various other bug fixes for Tradeskills.

## 1.47.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Snipe and Disenchant Quick Buy.** Both buy the item when you press Buy.
- **Salvager.** The cut and profit follow your Salvager value.
- Various other bug fixes for Tradeskills.

## 1.47.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Plain Disenchant Results.** Move to Salvager and Clear on the Tooltips page of Settings. Move to Salvager adds your old plain disenchants to your Salvager results. Clear removes them. Each asks you to confirm first.

## 1.47.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Profit Now.** Profit Now on the item tooltip uses what one costs to make today, and shows for any item a recipe makes.
- **Craft queue.** Hovering a craft's profit shows the profit for one craft.

## 1.46.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- Lowest Posting on the item tooltip shows the cheapest listing.

## 1.46.1

For WoW: Forever (interface 16001). A full restart is needed after updating.

- The guide arrow is now a slim bar that takes less room.

## 1.46.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Quick Scan.** Quick scan reads big auction houses much faster.
- **Specialties.** Road to 300 and Learn Next leave out recipes for a specialty you do not have.
- **Road to 300.** Road to 300 leaves out cooldown crafts such as Mooncloth.
- **Suffixes.** The sell drawer hover shows the suffix name. Suffix graphs show the scans they have. The Stats page lists suffixes under each item.
- Various bug fixes for Tradeskills.

## 1.45.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Buy One.** Buy One buys the next listing as soon as you click it again.
- **Sales.** The Sales tab keeps 60 days of sales, up to 2,000.
- Various bug fixes for Tradeskills.

## 1.44.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Upgrades Only.** The Craft queue on the Crafting tab has an Upgrades Only box beside Search recipes. It shows when Equipment is installed. Ticked, the list holds only crafts that make an upgrade for you.
- **Your Way There.** The Your Way There window is now a small see-through box. It shows only your current step, how far it is and the time left. A dial at the end turns to point the way. Stop and Show on Map show while the mouse is on the box. A red X puts it away for this trip. While the box shows, the big arrow keeps only its name. It sits under the big arrow.
- **Arcane Salvager.** The Salvager notice goes away when the Boosted Disenchanting buff ends.
- **Scroll bars.** Scroll bars move the way you drag them.

## 1.43.0

For WoW: Forever (interface 16001). A full restart is needed after updating, because a file and a key binding were added.

- **Buy One.** On the Disenchanting tab, click Search the auction house, then the same button buys the cheapest listing on each click. No Accept pop-up shows. It stops at the highest price your Disenchanting minimums allow, and it skips your own listings. Double Check Over still asks you to confirm. You can bind a key to Disenchanting: Buy Next. It also works on armor and weapon listings.
- **Arcane Salvager.** Keep Salvager Results Apart on the Tooltips page of Settings now starts ticked, so disenchants at an Arcane Salvager are kept in their own record. The addon spots a Salvager by its Boosted Disenchanting buff. `/bts salvager on` or `off` sets it by hand.
- **Random suffixes.** Each suffix on the Prices tab has its own My Price. A suffix with none of its own uses the item's price. Item cards and Sales show the suffix name (of the Eagle, of Magic and so on), and each suffix gets its own By item row.
- **Sell list.** Rows stay in the order they first showed in while the auction house is open, and new items join at the bottom. Rows no longer jump or vanish while a scan runs. The scroll bar is wider.
- **Disenchanting.** Any enchanter can disenchant any item, so level 21 and up deals no longer show as too high for a low enchanter. The Disenchanting tab, the deals message, Profit and Butler all agree.
- **Value on Tooltips.** Off now hides the Disenchant Value line too, for both Off and Shift.
- **Buy For.** The Disenchanting and Deals tabs redraw when a search you start yourself shows a new price.
- **Prices tab.** In a short window the graph stays readable when Never Below shows its limits. Side by Side no longer draws over the Disenchant Value and Sells For lines.

## 1.42.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Restore Defaults.** The All Addons page in Settings has a Set Default button under Window Locations. After you click Confirm, it puts this addon's settings back to how they started.

## 1.41.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Gathered goods.** Light Leather and other goods you gather now list at the auction price. Before, they were held back as if you crafted them.
- **Buy Sets and Merchant's Favor.** They no longer stick on "auction house is busy" when gear sells one piece at a time.
- **Disenchanting.** Buy For moves to the next price after you buy. The row leaves when none are left.

## 1.41.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Road to 300.** Trainers in Undercity, Thunder Bluff and Darnassus show the city name, not the zone around it.
- **Smoother play.** Scans finish without a freeze. Typing in the Profit and Prices searches is quicker, and the windows follow your bags sooner.
- Various bug fixes for Tradeskills.

## 1.41.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Queue From Sell List.** A new box on the Pricing page of Settings, under Craft First. It starts off, and is grey while Craft First is off. Tick it and each row Craft First holds back gets a Queue button, and Queue All shows by List Next.
- **Sell list.** After a quick or full scan, the Sell list lists an item as soon as you click, with no wait to search it again. This holds for fifteen minutes, even through a `/reload`.
- **Snipe.** Snipe buys materials again. When a buy fails, it tells you why. The To Disenchant list says why it is empty.
- **Value on Tooltips.** Setting it to Off hides only the price, the lowest posting and the stack total. Sales, disenchant and the other lines stay. Value on Shift works the same way.
- **Suffix prices.** A random suffix item's new price shows the next time you open the auction house.
- **Profession list.** The recipe count no longer covers a long profit number.
- **Gamepad.** Closing windows with a gamepad no longer gives a blocked action error.


## 1.40.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Upgrades Only.** A box under the search field of the profession window. Tick it to list only the crafts that are upgrades for you. It starts off, and shows when Equipment is loaded and its arrows are on.
- **Quick scan.** A quick full scan that you stop while it waits keeps its prices. The answer is read when it arrives, or when you next open the auction house.


## 1.39.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Road to 300.** Fishing sends every race to the right zones.
- **Shuffle.** No more Lua error on a recipe with no top yield.
- **Tooltips.** The bag stack total stays inside the tooltip edge.

## 1.39.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Auction House tab.** The sell list no longer folds into its round button while it is a tab in the One Window, so the tab is never empty. The Crafting tab does the same.
- **My Auctions.** Rows grow to fit a long item name, so names no longer run into the rows below. Gear with a random suffix shows its full name, like "of the Beast", without brackets.

## 1.39.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Round button.** The gold gem on a window's title bar folds the window into a round button with the Tradeskills badge, on the window's top right corner. Click it to open the window. Drag it where you like. It stays a button after `/reload`.
- **Disenchanting.** Minimums by Profession on the Pricing page of Settings has a Disenchanting row. Its Minimum Profit and Minimum Margin set which auction house gear counts as a deal to buy and disenchant. Blank uses the usual numbers.
- **One Window.** Folding the One Window no longer shuts it for good. It opens full from its button.
- **Road to 300.** Blacksmithing recipes like Mithril Coif go to the trainer who teaches them.
- **Profit Now.** When every listing is yours, the tooltip counts profit at what the item last sold for, and shows no line when there is none.
- **Profit tab.** When nobody else is selling, the Profit tab counts the market value, not the materials plus the markup. The detail pane shows the price the Sell tab lists at. Listing is unchanged.
- **Demand.** The market reading waits until three listings are gone from the auction house.

## 1.38.0

For WoW: Forever (interface 16001). A full restart is needed after updating.

- **Warm look.** Panels and rows are warm brown-black, with yellow column headings.
- **Slim frame.** The main window has a slimmer frame. What the scan knows moves to a footer.
- **Row Size.** Row Size on the WINDOWS page makes one-line rows Roomy or Compact. It starts on Roomy. Use /reload after a change.
- **Options list.** Blackthornes Tradeskills has a line in the game's Options, AddOns list that opens its settings.
- **Item rows.** Shift-click an item row to link it in an open chat box. Ctrl-click tries gear on.
- **Recipes to Learn.** Recipes to Learn shows the Profit: choice, so a change there shows on My Crafts too.
- **Tooltips.** Item tooltip lines sit in one tidy block.

## 1.37.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Buy Materials.** The button stays on the vendor window when Butler is loaded. It hides only when the vendor has nothing the queue needs.
- **Prices tab.** A suffix row you pick shows its own price graph, and Stats opens on that suffix.
- **Sales tab.** Sales of stacks and items you did not craft are filed under their item, on one row.
- **Tab switching.** Prices, Profit, Queue and Settings open with less stalling.
- **Auction house.** A steady run of listings keeps going without waiting. Snipe finds hold still between searches.
- **Road to 300.** Recipes use the skill the trainer asks for.
- **Chat channels.** Blackthornes' own channel no longer takes the /1 spot at login.

## 1.36.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Prices tab.** An item with random suffixes opens to show each suffix as its own row with its own price, and the search reads suffix names too.
- **Cooldown crafts.** Crafts with a cooldown, like transmutes, are priced at what the item costs to buy, and the queue no longer plans as many as it likes. Set one to Make on the Level Up tab to plan it anyway.
- **Mailbox visits.** The list keeps 60 days of visits, up to 2,000.
- Various bug fixes for Tradeskills.

## 1.35.4

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Prices and sales.** Your prices and sales are kept when the game gives a blank realm name.

## 1.35.3

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Road to 300.** First Aid and Cooking recipes now find their trainer, so the road keeps going past the recipes you know.

## 1.35.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Post at Minimum Profit.** Trade goods like leather post at the market price.

## 1.35.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Trip line.** The trip line and stop dots now draw on the world map.
- **Profit by method.** Longer periods count older sales past the last 400.
- **Disenchant profit.** The age shown for a disenchant profit reads the material you mostly get.

## 1.35.0

For WoW: Forever (interface 16001). A full restart is needed after updating, because a file was added.

- **One Window switch.** Every Blackthornes window has a gold gem on its title bar. It swaps between the one window and each addon's own windows.
- **Road to 300 trainers.** When you open a profession trainer, Tradeskills notes the recipes it teaches, with their price and the skill each needs. Road to 300 and Learn Next then offer them. Some trainer recipes are known ahead of your visit.
- **Road to 300 standing.** A recipe only a vendor teaches stays off the road while you lack the standing it asks for.
- **Disenchanting.** Disenchant value is the average of every result, counting each by its chance.
- **Prices tab.** Item names fill in once the game loads them.
- **Craft queue.** The queued craft stays showing when you resize the window.
- **Snipe.** Snipe lists only show finds your Spending Cap can buy.
- **Crafted gear.** A crafted piece with a suffix is priced by that suffix.

## 1.34.5

For WoW: Forever (interface 16001). A full restart is needed after updating, because a file was added.

- **Listing from a bag item.** Fixed the "blocked" pop-up when you list a Spellstone or other bag item. List It and Skip now open in Tradeskills' own window.
- **Gear prices.** Gear lists now price to the copper, even after a listing was missed.
- **Road to 300.** Materials you already own count as free when Charge for Own Materials: is off, so hides get used first. The "Get everything before you start" row is gone.
- **Quick Scan.** If it stops partway, it keeps the rows it already read.

## 1.34.4

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Restocking.** After a sale, Tradeskills queues enough crafts to reach the amount you keep in stock.

## 1.34.3

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Cooldowns.** Fixed an error in the cooldown timer.
- **Road to 300.** Steps show in green when nothing better is known, and the game's own colours still win.
- **Recipes to Learn.** A click on the Skill column sorts by skill again.

## 1.34.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Road to 300.** Queue Step queues only the step you click.

## 1.34.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Bug fixes.** Various bug fixes for Tradeskills.

## 1.34.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Queue on the Crafting tab.** The craft queue and the Shopping List show on the one window's Crafting tab. They show only while something is queued.
- **Sold items.** An item that sold is no longer logged as cancelled. Restocking happens when your listed count reaches 0.
- **Road to 300.** Each rank sends you to the trainer who teaches it.
- **Profit tab.** Hovering a recipe that makes more than one item no longer shows an error.

## 1.33.0

For WoW: Forever (interface 16001). `/reload` is not enough: files were added, so close the game fully and start it again after updating.

- **Small Craft Queue.** A new Small Craft Queue: box on the Windows page of Settings keeps the profession window to the small craft queue beside it. It starts off.
- **Only My Crafts.** A new Only My Crafts: box on the Queue page of Settings shows only the crafts this character makes. Crafts for your other characters stay in the queue. It starts off.
- **Empty queue stays hidden.** The folded craft pane stays out of the way until something is queued.
- **All Recipes.** The Profit tab has a new All Recipes view after My Crafts. It lists every recipe you know, with KEEP and IGNORE in the row. Alt-click a craft row, or pick Set Keep in Stock in a Profit row's menu, to open a small Keep in Stock box.
- **Keep in Stock.** Worn and soulbound copies no longer count toward Keep in Stock.
- **Soulbound crafts.** The Profit tab prices a soulbound craft by what a vendor pays or by disenchanting it.
- **Full prices.** Recipes to Learn shows gold, silver and copper, and your skill sits above the list on the Profit tab.
- **Neutral auction house.** A visit to a neutral auction house keeps its own listings. It no longer replaces your home listings.
- **Writs Done Today.** Writs can be marked done today, and the list says when new orders come in.
- **Minimums by Profession.** A new Minimums by Profession: row on the Pricing page of Settings gives each profession its own Minimum Profit and Minimum Margin.
- **Leave Out of Report.** Right-click a visit in Mailbox visits on the Sales tab and pick Leave Out of Report. The visit stays in the list, dimmed, and stops counting toward your totals. Count It Again puts it back.
- **Used In.** Material tooltips say which professions use the material and how many of your recipes need it. Hold Shift for the recipe names. The Used In Recipes: row is on the Tooltips page of Settings and starts on Always.
- **Learn Next.** Level Up's LEARN NEXT line has two new filters, Have Skill and Learn From, and recipe names are easier to read.
- **Recipe Wishlist.** A new Recipe Wishlist: box on the Mail & Vendors page of Settings, under RECIPES, puts a star on recipes to learn. A card at vendors and trainers lists the starred recipes they teach. It starts off.
- **Craft First.** A new Craft First: box on the Pricing page of Settings keeps an item off List all when a craft you know makes it worth more. It starts off.
- **Craft Messages.** A new Craft Messages: box on the Tooltips page of Settings turns the chat lines you get when you make something from your queue on or off. It starts on.
- **Butler.** Butler's Profession Leveling shows Cooking and First Aid, and Butler can ask which materials your Level Up list still needs.
- **Blackthornes button for addon bars.** If you already use an addon bar, Blackthornes now puts one button on it. Left-click opens the menu and right-click opens the All Addons page of Settings.
- **Settings pages in one order.** Every Blackthornes addon now lists its Settings pages the same way. Sounds is on its own page.
- **Butler at a vendor.** At a vendor the one window opens on Butler, then goes back to the addon you had open when you leave.
- **Thunder Bluff trainers.** Show the way points to Thunder Bluff and Mulgore trainers and vendors again.
- **Sold a Day.** Sold a Day no longer counts a look at the auction house that read only part of the listings as sales.
- Various bug fixes for Tradeskills.

## 1.32.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Post at Minimum Profit.** A new Post at Minimum Profit: box on the Pricing page of Settings, under When to Sell. When others sell a craft for less than it can earn, your listing goes at the lowest price that still makes your Minimum Profit. It starts off.
- **TSM Sold a Day.** A new TSM Sold a Day: box on the Pricing page of Settings takes the Sold a day number on item tooltips from TSM. It starts off and is greyed while TSM Prices is off.
- **Window spot.** The one window stays where you drag it.

## 1.31.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Suffix gear prices.** Tooltips for random suffix gear now show the price for that suffix.
- **Road to 300.** Artisan Enchanting now shows where the trainer is inside Uldaman, with Show the Way.
- **Import Prices.** Codes from your other account on the same realm now import.
- **Artisan crates.** Crates show their favor and silver.

## 1.31.0

For WoW: Forever (interface 16001). `/reload` is not enough: a file was added, so close the game fully and start it again after updating.

- **Crate Shopping List.** A new Crate Shopping List: box on the Auction House page of Settings adds a Waylaid Crates group to the Buy tab of the auction house drawer. It lists the cheapest bundle to buy for each crate in your bags, adds up crates that need the same material and takes off what you have. Groups fold and sort by item, amount or cost. It starts off.
- **Crafting and Mail tabs.** With One Window on, the craft pane shows as a Crafting tab beside the profession window, and the mail list shows as a Mail tab at the mailbox while it has something on it.
- **Slim craft strip.** When there is no room beside the profession window, a slim craft strip sits inside it instead.
- **Queue page.** The Queue page of Settings groups its choices into Restocking, Sub-Crafts and Alts, and The List, with Stock From Sales and Raise When Sold Out in one box.
- **Settings pages.** Settings has new Tooltips and Windows pages, with each row moved to the page where you would look for it.
- **All Addons page.** The settings every Blackthornes addon shares (Window Style, Text Size, Effects, Mute All Sounds, Combine Addon Buttons, One Window, Window Spots, Sister Addons and What's New) now sit on one All Addons page, behind the gear on the one window's rail. The two What's New boxes became one After Updates: drop-down. Nothing was renamed and your choices carry over.
- **One window docks in more places.** It sits on the free side of the game's window, shrinks only a little when there is no room, and lets you resize it by hand with the grip. Each addon keeps its own height when you switch between them.
- **Shared shelves.** Small pieces you never dragged, such as arrows, bars and cards, line up on a top or right shelf instead of starting on one spot.
- **Fixes.** Crate bundles that need more than one stack now count, because the game fills a crate from two stacks. The Skip bundles over a stack box on the Merchant's Favor view of the Deals tab is gone. Fixed the "invalid key to 'next'" error from the background worker. A long item name in the Your Time note wraps instead of running off its card.

## 1.30.3

For WoW: Forever (interface 16001). `/reload` is enough.

- **Prices match what a craft makes.** When one craft makes two or more, the Rival, Your Listing and Post prices in the Profit detail now say x2 (or x3), and hovering shows how many each craft makes.
- **Forget Character and Clear Items work again.** Both buttons on the Characters tab no longer hit an error when you arm them.
- **Vendor pays more is more careful.** An item stays off the Sell list when breaking it down is worth more. A lost deposit no longer makes a vendor look better than the auction house.
- **Demand compares like with like.** Potions, food and bandages are rated against their own kind, so they no longer all read High.
- **Gear posts keep exact copper.** A 0c undercut now matches a gear rival to the copper, and a copper undercut takes off just that copper. If a listing with copper fails to go up, the rest of the session lists gear in whole silver.

## 1.30.2

For WoW: Forever (interface 16001). `/reload` is enough.

- **Recipe materials and skills match the game.** Recipe amounts and professions now come from the game's own tables, so more recipes show the right materials.

## 1.30.1

For WoW: Forever (interface 16001). `/reload` is enough.

- **Mail between your own characters is not profit.** Gold you mail from one of your characters to another no longer counts as income in the mailbox report.
- **Writ hand-in spots show right away.** When the addon learns where a writ is handed in, the writ list redraws at once instead of waiting.
- **Snipe Buy no longer sticks on "asking".** A stack buy now finishes instead of hanging.

## 1.30.0

For WoW: Forever (interface 16001). A full restart is needed after updating, because files were added.

- **Bought list on the Sales tab.** A new Bought view lists what you bought on the auction house: what you spent, the items you bought most, what you paid each, when, and which character bought it. Pick it from the view tabs at the top of the Sales tab. It keeps a log from now on, starting at your oldest buy.

## 1.29.0

For WoW: Forever (interface 16001). A full restart is needed after updating, because files were added.

- **Butler Says Wait on the auction drawer.** When Butler says to hold an item, the Sell drawer shows why and has a Sell Anyway button. A Waiting strip with Sell All Waiting and a Show Waiting tick sits above the list.
- **Ignore Deposit.** A new Ignore Deposit box on the Pricing page leaves the deposit out of a sale's cost. It starts off.
- **Craft Cost and Profit.** A new Craft Cost and Profit: row under Show Value in Profession Window adds cost and profit to the game's profession window. It starts off.
- **Goblin Gold goals.** A new goal window sets your next gold goal. Right-click the bar for a menu, and use Change Goal to pick another.
- **Profit by profession and character.** Crafted sales are split by profession, and a Character: menu shows all characters or one of this realm's sellers.
- **TSM BoE Price Source.** A new TSM BoE Price Source: box on the Sharing page prices gear that binds when worn. Empty uses your main TSM price source.
- **Queue control.** You can pause crafts, move them and right-click for a menu. Crafts that need a tool nearby are skipped and say "Needs a NAME".
- **Cost to make on tooltips.** A recipe's cost to make also lists bind on pickup materials, such as "12g 30s, plus 4 Demonic Rune".
- **Road to 300.** Thick Leather is offered at 175, Show the Way picks a trainer on your own continent first, and two steps of one recipe add up in the queue.
- **Gear posts round up.** A gear post at 0c undercut rounds up to the next whole silver and never goes under the rival.
- **Old professions are let go.** A character that dropped every profession is no longer named for crafts.
- **Fixes.** The Sell button fits its words, such as Check Price and Sell Anyway. Scrolling and List Next skip items Butler says to wait on. The addon uses less memory. The mouse wheel works the first time you open the auction house.

## 1.28.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Road to 300 finds the right trainer.** Show the Way now sends you to the trainer who teaches your next rank, such as Artisan, instead of one that only teaches an earlier rank.

## 1.27.0

For WoW: Forever (interface 16001). A full restart is needed after updating, because a file was added.

- **Export Prices and Import Prices.** Two new buttons on the Queue page of Settings copy your recent auction prices so you can use them on another computer.
- **TSM Price Source.** A new TSM Price Source: box on the Sharing page picks which TSM price to use: DBRecent, DBMarket, DBMinBuyout or your own TSM price. It starts on DBRecent.
- **Disenchant Results.** A new Disenchant Results: row on the Look page (or `/bts dechat on|off`) lets you keep disenchant lines out of chat.
- **Snipe buys in one click.** The top find's price is ready ahead of time, so Buy pays in one click.
- **Auction house wheel fix.** The wheel on Sell and Snipe now posts and buys every time, with no second check after a scan.
- **Vendor-pays-more fix.** An old 1 silver deposit floor no longer counts when a vendor pays more.
- **One Window fix.** The One Window stays in front of the craft pane when a profession opens.

## 1.26.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Window Spots.** Windows now remember where you drag them, and the one window remembers its spot beside each game window it docks to (the auction house, mailbox, vendor and trainer). Every window stays on screen. A new Window Spots: Set Default row on the Look page (or `/bts windows reset`) puts every Blackthornes window back where it started. Sizes, settings and data stay as they are.
- **Gold an Hour.** A new Gold an Hour: row on the Pricing page of Settings (or `/bts goldhour on|off`) shows whether buying the parts or making them earns more an hour. Only crafting time counts, not buying or selling. It starts off.
- **Writs by zone.** The Group By: choice on the Writs list can put writs under zone headings, with Show the Way on each one. Hand-in spots are learned as you play. It starts on no grouping.
- **Prefer TSM Prices.** TSM's price now takes over once your own scan is an hour old, instead of four hours.
- **Craft pane steps aside.** The craft pane moves out of the way when the Character window opens.
- **Drag the auction house drawer.** The sell list drawer at the auction house can be dragged, and it remembers its spot.

## 1.25.0

For WoW: Forever (interface 16001). A full restart is needed after updating, because a file was added.

- **Buy Sets.** Each open list in the auction house drawer's Lists view has a Spend Up To: box and a Buy Sets button. It fills the list in whole sets, keeps listings above Most I'll Pay out, and buys row by row with Buy, then Confirm.
- **Mute All Sounds.** A new Mute All Sounds: row on the General page of Settings (or `/bts mute on|off`) quiets every sound from every Blackthornes addon at once. It starts off.
- **Prefer TSM Prices.** A new Prefer TSM Prices: row on the Sharing page of Settings picks TSM's price over the shared ones while TSM Prices is on.
- **Where profit comes from.** Level Up and Recipes to Learn show (AH), (Vendor) or (DE) after each profit. The recipe tooltip names the way that won. The Profit: choice on the Profit tab gains Vendor and DE, which leaves the auction house out.
- **Road to 300.** Right-click a craft step and pick Skip This Recipe. The road works itself out again with the next cheapest one. Show All brings skipped recipes back.
- **Queue time.** Each craft row on the Queue tab shows how long it takes to cast, and the footer says about how long the whole queue takes. Hover to see it by character.
- **Demand in Recipes to Learn.** A Demand column on both Recipes to Learn lists, and a Demand line on recipe tooltips, so you can tell a recipe's item sells before you buy it.
- **What you paid.** Item tooltips can say Bought For: your newest auction house buy and when, and Shift adds the average paid. Choose Off, Shift or Always under Bought For: on Tooltips.
- **Posting price floor.** Your own scans now keep posting's price floor.
- **Cured Thick Hide.** The Thunder Bluff and Darnassus trainers now teach it at skill 175.

## 1.24.0

For WoW: Forever (interface 16001). A /reload is enough after updating.

- **Reset window places.** If a window ever ends up off your screen, press Reset next to "Window Places:" on the Look page of Settings, or type `/bts resetwindows`. Every Tradeskills window goes back to where it starts.
- **Road to 300.** With Real Cost picked, the plan no longer uses long yellow steps.
- **Deutsch.** The new words are in Deutsch, and in Simplified Chinese, French, Spanish and Russian.


## 1.23.1

For WoW: Forever (interface 16001). A /reload is enough after updating.

- **Small fixes.** A few small touch-ups.

## 1.23.0

For WoW: Forever (interface 16001). Files were added, so quit the game and start it again after updating.

- **My Auctions.** A small window that lists what you have up on the auction house: the item, how long is left and the price. When something sells, its row lights gold, SOLD stamps on, coins burst out and the row slides away, and Sold Today: counts up. New posts show right away, and the list scrolls to the newest one. Turn it on with Auction Tracker: under AUCTION TRACKER on the Auction page of Settings. It starts off. Sold Effects: (Full, Subtle or Off), Transparent: and Tracker Place: (Set Default) are there too.
- **Sales by item.** The Sales tab can now show your sales by item, with last sold, each price, taken in, sales and how many sold, plus totals. Clicking an item shows how it has done. The footer counts only what the search shows.
- **Clear Items.** A Clear Items button on a character's card forgets its saved bags, bank, mail and gold, so old counts stop sending jobs there. It asks you to click again first. Logging in on that character reads it again.
- **Alts not seen in 30 days.** Butler's jobs skip an alt whose bags were last seen more than 30 days ago.
- **Smaller least deposit.** Forever's least deposit is 1 copper now, so profit guesses made away from the auction house use it.

## 1.22.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Potential Sale Total.** It now shows what everything on your Sell list should bring in, from the start. Held lines and lines with a note are left out. It stays the same while you post, and follows prices as a scan runs. The hover still splits it into Listed, Still to List and Held Back.
- **Profit by method counts whole stacks.** Each sale now remembers how many items were in it, so a stack of 20 is costed as 20 and not as one. Sales with no known cost show "Not Counted" and sit on their own "Sold, no cost known" line, outside Profit. Farmed sales still count.
- **Legacy perks.** Working Overtime now counts in the chance a yellow craft gives a skill point, and Performance Bonus counts in Merchant's Favor costs and crate numbers. Only ranks you have spent count. With none spent, nothing changes.

## 1.21.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Auction or vendor agree.** The item tooltip, Butler and the Sell list now weigh the auction house against a vendor the same way, so the tooltip no longer says Auction for an item the Sell list sends to a vendor.
- **Mail running out.** Tradeskills now saves when each character's mail runs out, so Butler can warn you.

## 1.21.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Buy from Snipe.** Each find on the Snipe list has its own Buy button. It checks the price first, then shows what you'll pay, like Buy 20 for 1g 20s. Past your Double Check price it asks you to click again.
- **Gold In and Out.** The bars follow This Character. Gold from the mailbox is sorted as auction sales, outbid refunds or gold sent from your characters.
- **Vendor or auction.** An item goes to the vendor when the auction house would pay less than one deposit more.
- **Price sharing quiets down.** Refusal lines from the price channel are hidden, and sending slows down after a refusal and stops after three. You still hear prices from others.
- **Shift tooltips.** Holding Shift over a tooltip no longer throws a Lua error.

## 1.20.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Mouse wheel follows the auction house tab.** On Sell, turning the wheel either way lists your next stack. On Auctions, either way cancels your next undercut auction. On other tabs the wheel is left alone.

## 1.20.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Where trade camp recipes come from.** Recipes sold for Merchant's Favor show the vendor, zone, cost and any standing they need in the Recipe Book, and Show the Way on the Level Up tab can lead you there. A vendor shows once you open it with this version.
- **Hover a recipe's materials.** In the Recipe Book and Your Time, hovering a material shows the item's tooltip. Recipe Book material names are white now.
- **Match the cheapest listing.** New players start with Undercut By at 0c, so posts match the cheapest price. Your saved Undercut By stays as it is. On Your Auctions, a listing tied with someone else's price shows Cheapest in amber until you run Check Places.
- **Limited stock vendors.** A material a vendor sells only a few of at a time is no longer on your shopping list as a vendor buy. It's priced from the auction house instead.
- **Craftsman's Writs in other languages.** Writs are found by your game's own item names, so they get prices on clients that aren't English.

## 1.19.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Drop-down menus open over the window.** Drop-down lists in the Rules window and other windows are no longer hidden behind the window they sit in.
- **Mouse wheel posting keeps going.** Scrolling to post moves on past a stack the game refused or that was skipped, instead of stopping there.
- **Mouse wheel posting works after the auto scan.** Scrolling to post lists right after the auto scan finishes, at the price the scan found.

## 1.19.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fishing on the Road to 300.** The Road to 300 view on the Level Up tab now takes Fishing to 300. Each step shows the pole to wear, the lure you need, the best spot you have fished, about how many catches are left and about how long that takes at your pace, with Artisan coming from the quest chain. Fishing is in the profession drop-down. There is no queue button for it, since there is nothing to craft.
- **Price graph in Recipes to Learn and Your Time.** Both views can swap the materials list for the price graph, like My Crafts does, with a button on the heading. Under it is the average for the days shown. Recipes to Learn also says after how many crafts the recipe pays for itself at that price, and Your Time says what farming and crafting makes an hour at that price. Both start off showing the materials.
- **Linked-account prices.** Prices now go to your linked account after any new price, not only after a full scan, so a scan cut short or a search reaches the other account too. Prices it already holds are no longer dropped when the other account has been quiet for a few days.

## 1.18.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Cooking and First Aid on the Road to 300.** The Road to 300 view on the Level Up tab now takes Cooking and First Aid all the way to 300. Expert comes from a book and Artisan from a quest chain, each for your side, and Show the Way leads you to the quest giver or teacher. Both are in the profession drop-down.
- **Better Cooking and First Aid recipes.** The Road to 300 skips old recipes Forever remade under the same name, such as Basic Campfire. Ingredients nobody sells or lists are priced at what a vendor pays, so meat recipes stay on the road past 75. Recipes you see in your Cooking window now stay on the Cooking road.

## 1.17.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Crafted Only on the Sell tab.** A new Crafted Only tick box at the auction house hides everything your recipes don't make. It starts off.
- **Various bug fixes for Tradeskills.** Shuffles' Queue It no longer doubles a craft that is also made as a sub-craft.

## 1.16.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Fairer listing deposits in profit.** When you list several crafts together, each craft's profit now takes only its own share of the auction deposit, not the whole thing.

## 1.16.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Shared prices on linked accounts.** If you play on two accounts that name each other, each account's newest auction prices now go across too, with no tick box to find. The newer price wins, and nothing taken is passed on to anyone else.

## 1.16.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Last Synced.** If you play on two accounts, the Sharing page of Settings and the other account's tooltip now say when you last synced. It says Not yet until the first time.
- **Queue and patterns you learn later.** Once a pattern's craft is queued, the materials listed for that pattern come off your shopping list.

## 1.15.0

For WoW: Forever (interface 16001). Do a full restart after updating, since Snipe has a new key.

- **Snipe buys in one click.** Snipe gets the top deal ready while you watch, so one click buys it. The new Snipe: Buy Top key does the same. Buy It shows what you will pay, and Checking... while it gets ready. Nothing ever buys by itself. Every buy still takes a click, a key press or a wheel turn.
- **More of a good deal.** After a buy, the item stays on top while more of its listings are deals, and its row says how many are left.
- **Double Check Over:** Any buy above the price in this new box asks Click Again.
- **A list that holds still.** The Snipe list stays put while your mouse is on it. New finds wait behind a small chip.
- **Stacks.** Snipe now reads a stack's listings and buys the cheapest units first. It stops at the first unit that isn't a deal and stays under Most I'll Pay.
- **Watch and List.** Changing either one while Snipe runs starts it over with your new choice and keeps the amount you have spent.
- **Share Sales:** A new tick under Settings, Sharing, Your Other Account. It stays off until you tick it on both accounts. Then the Sales and Stats tabs show both accounts together, and a new sale reaches the other account within seconds. Buyer names never leave the account.
- **Share Shopping Lists:** A new tick in the same place, also off until you tick it on both accounts. Each account's lists and craft queue list show read only on the other account, with how many it still needs. Snipe's My Lists picks those up too.
- **Mouse wheel.** With Mouse Wheel ticked, the wheel keeps listing at the auction house even if something else takes it. A drawer list with nothing more to show now lets the turn through.
- **Sharing your data.** If you chose to share your data, it now goes to one more of our collecting characters. It is still off until you turn it on, and what gets sent is the same.

## 1.14.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Healing potions.** Forever moved them from Alchemy to First Aid, so Road to 300 no longer tells alchemists to make Minor and Lesser Healing Potion. Other Classic recipes Forever removed are left out of the recipe book too.

## 1.14.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Disenchanting.** A character with Enchanting on record now counts as able to disenchant, even when the game's spell check says no. Butler no longer says none of your characters can break your Always disenchant list.

## 1.14.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Auction deposit.** Ready to sell rows now show the auction house deposit. It turns orange when the deposit is more than the item sells for.

## 1.13.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Share Craft Queue.** Under Sharing, Your Other Account, tick Share Craft Queue to send what your queued crafts still need to your other account. Its mail suggestions then offer those items to the matching character on the same realm and side. Off unless you tick it.

## 1.12.2

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Profit.** Profit now counts the 1 silver minimum deposit Forever's auction house charges, so cheap items show the right profit.

## 1.12.1

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Realm prices.** If you leave the price channel, Tradeskills joins it again a few seconds later. Settings says when you aren't in it.

## 1.12.0

For WoW: Forever (interface 16001). A full restart is needed after updating, because a file was added.

- **Snipe: Buy It.** A gold Buy It button sits left of Start on the Snipe tab. It buys the top find. Big buys ask you to Click Again first.
- **Snipe: My Lists.** Watch: has a new choice, My Lists, with a List: drop-down. Snipe looks for the items on your shopping lists and stops once you have what the list wants.
- **Most I'll Pay.** In the Lists view, each item has a Most I'll Pay box, so you can set your own top price for Snipe.
- **Sell tab.** Every item in your bags now shows on the Sell tab unless you hid it. Items it won't list sit dimmed at the bottom and say why, like "No price yet."
- **Hidden items.** A Hidden button beside Overcutting opens a list of the items you hid on the Sell tab, with Restore on each.
- **Snipe.** Buying a find works again, also for items sold one at a time.
- **Snipe.** Pressing Stop keeps your finds, so you can still buy them.
- **Sell tab.** Grey items never show there. Sell those to a vendor.
- **Auction house.** The drawer builds right again, and Snipe's labels only show on the Snipe tab.

## 1.11.0

For WoW: Forever (interface 16001). A full restart is needed after updating, because files were added.

- **Enchant Window.** A strip under the recipe in your Enchanting window. Pick an item, then click Enchant. Turn it on in Settings, on the Look page, under ENCHANTING: Enchant Window:. It starts off. A one-time What's New card offers to turn it on.
- **Character window.** The craft pane now drops below the game's character window while it is open, so you can click your gear to enchant it.

## 1.10.0

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Auto open.** Two new settings on the Auction House page under AUTO OPEN: Open at AH: and Open at Professions:. Both start on, so nothing changes unless you untick them. Unticked, Tradeskills stays shut at the auction house or beside your profession window until you open it yourself.
- **Your other account.** Listings from your other account now count under this account's realm, so Keep in stock sees them.

## 1.9.7

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Realms.** Characters on your second account now count as this realm in Characters, queue mail and gold totals.
- **Your price.** Use suggested only shows once you type your own price.
- **Your price.** The labels fit in full, so Suggested and How many are no longer cut short.

## 1.9.6

For WoW: Forever (interface 16001). `/reload` is enough after updating.

- **Cooldowns.** Plain cooking recipes no longer show up as cooldowns, and Butler no longer lists them as ready.
