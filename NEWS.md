# News

What each release says in the Discord server's #general channel: a few
short bullets per version, in plain words for players, saying what they'll
notice, then one line thanking, by their Discord name, everyone whose
feedback or report led to the changes (each name once; no line when nobody
asked). Each release PR writes the new version's section here next to its
CHANGELOG.md section, and after the upload `tools/post_general.py` posts it
under a line with the addon's name and version that points players to
#announcements for the full list. No link or addon card goes with it. This
is the only report that names players. A version with no section here posts
nothing in #general.
This file does not ship in the addon, but its newest sections do, without
the thanks line: `python tools/make_whatsnew.py` writes them into
Core/WhatsNewText.lua for the in-game What's New window. Run it after
writing a section; the release check refuses a tag while it is behind.

The window shows new features only. Write a section's features first, then
a "Fixes and changes:" line with the fixes and other changes under it: those
go to Discord but stay out of the window, and a section of only fixes puts
nothing in it. Say what each feature does in a few plain words, the way you'd
tell a friend: no hype, no questions to the reader, no exclamation marks
outside the thanks line, no dashes as punctuation, no "now you can". The
tool prints a note for a shipped line that reads like an advert.

## 1.90.4

Fixes and changes:
- On the Profit tab, ticking Time, A day, Gold/hr or Who in the Columns menu shows that column.
- Butler goes by the price you type on the Sell list for a crafted piece with random stats, like one "of the Monkey".

## 1.90.3

Fixes and changes:
- Gear you craft with DE picked on the Queue tab gets a button at the mailbox to send it to your disenchanter. Only as many copies as you picked DE for are sent. If you use Butler, update it to 1.46.3 too.
- On the Sell list, two copies of an item with different stats, like one "of Strength" and one "of the Monkey", each get their own row, price and amount.

## 1.90.2

Fixes and changes:
- The game no longer stutters when a fight ends with the window open on Profit or Level Up.

## 1.90.1

Fixes and changes:
- With BT Gear Sets on in Blackthornes Equipment 2.21.0, Tradeskills stops keeping a piece of gear once a better one takes its place in the set.

## 1.90.0

- Cooldowns: The Characters tab has a Cooldowns page. It lists the craft cooldowns of all your characters and the time left on each. Ready ones come first.
- Dedicated Study: This perk is on the Cooldowns page too, for each character who has it. Chat tells you when it is ready.
- Crafting Tools: When your queue's materials come out of the bank, the tools those crafts need come too, like a Blacksmith Hammer or a runed rod. A tool stays in the bank when you already have one that does the job.

Fixes and changes:
- A tool your queue needs stays in your bags. Butler keeps it, and the Mail page no longer offers it to another character.
- The arrow beside a sorted column heading shows whole. It looked cut in half before.
- In Русский, transmute names show whole in chat and on the Characters tab.
- In Français, transmutes that share a cooldown show as one line, "Transmutation".
- In 简体中文, the colon on the Writs list's "Done" line shows right.

## 1.89.3

Fixes and changes:
- Sell Marked and Disenchant Next leave alone the crafted items Butler keeps: ones set to Keep For Now, ones in an equipment set, ones you bought back and anything else it keeps.
- Disenchant Next picks the spare copy when Butler keeps another one.
- The My Bags list on the Disenchanting tab leaves out items you bought back or set to Keep For Now in Butler.

## 1.89.2

Fixes and changes:
- On the Snipe tab, hovering a green like "of the Monkey" shows its stats, and its row shows the full name.
- With Watch on Priced Items, Snipe uses the price of that exact green. "Of the Monkey" and "of the Bear" each have their own.
- These greens stay on the Snipe list when a search starts, and Buy works on them.
- Sell Marked no longer sells crafted items you keep on this character. Only whole stacks past that number are sold.
- Sell Marked counts stacks right. One stack of 11 says "1 stack to sell".
- Disenchant Next leaves the items you keep on this character alone.

## 1.89.1

Fixes and changes:
- Show Percent of Value on the game's auction house uses the price of that exact green. "Of the Monkey" and "of the Bear" each have their own.

## 1.89.0

- Disenchant Value: This line on item tooltips is purple.

Fixes and changes:
- While a scan runs, the List buttons on the Sell list stay on "wait" until you can list again.
- Sell Marked no longer offers the tools you craft to keep: the five runed enchanting rods, Arclight Spanner, Gyromatic Micro-Adjustor, Philosophers' Stone and Salt Shaker.
- Those tools no longer get an AH, DE or Vendor button on the Queue tab.

## 1.88.0

- Count Master Chef: A new switch for cooks. Turn it off and prices and profit leave out the extra food the Master Chef perk gives. It starts on. It's in Settings, on the Pricing page.

## 1.87.1

Fixes and changes:
- The Queue tab no longer shows a big loss on a craft when its materials are already in your bags.
- Picking a craft on the Profit tab lists its materials when there is room. It used to show only "+3 more materials".

## 1.87.0

- List This Many: Pick how many of each item your Sell list puts up. List Next lists that many, then goes on to the next item. Leave the box empty to list all of them. It's in Settings, on the Auction House page.

## 1.86.0

- Stop at a Cooldown Craft: Road to 300 can stop at the skill a craft with a cooldown needs: Tailoring 230 for Mooncloth, Alchemy 275 for Arcanite and Leatherworking 250 for the Salt Shaker. The road, its total and Queue To all end there. Each of the three professions keeps its own pick.

Road to 300 stop at a cooldown craft, sent in by FlisherOfatale. Thanks!

## 1.85.0

- Cheaper Books: When the Expert book for Cooking, First Aid or Fishing costs less at the auction house than at its vendor, Road to 300 says to buy it there. The road's total counts that price.

Fixes and changes:
- At a goblin auction house, profits take off the 15% it keeps. They took off 5% before.
- A sale is counted once when you have more than 50 mails waiting.
- A returned auction is no longer counted twice while another one like it is still loading.
- A bank with tabs no longer counts items from the old bank slots.
- Talking to a goblin in town no longer counts as a visit to the goblin auction house.
- A search the game turned down can be tried again at once.
- Queue Done counts enchants.
- Runecloth Bag lists the right materials.
- A recipe price seen at its vendor no longer gets the Bartering discount twice.
- Disenchanting takes off the auction house's cut before it compares with a vendor's price.
- A gold goal Tradeskills can't read, like "5k", no longer clears your goal.
- Snipe skips an item once you have enough of it, and a click on a row no longer drops a buy you are paying for.
- My Auctions keeps each group together, and overcut listings have their own heading.
- A number typed in Keep on Hand, Want or Most I'll Pay is saved for the item you typed it for.
- The Sell drawer stays where you dragged it.
- Send works again after a mail that could not be filled, and "Sent to" names the right character.
- The picked suffix's prices follow a new scan.
- Crafts That Pay counts only the crafts it can show.
- Cancel in Tidy Up always puts your last pick back.
- The Welcome card counts as seen when you close it with Escape.
- Columns fit their words at every Text Size.
- A window you closed and opened again stays open when you leave the vendor.
- In the glass look, the fold gem on the sell list and craft pane is glass too.
- The step box goes away with the arrow.
- Find a Setting leaves out Colors: when your Window Style hides it.
- Floating panels close the gap when the step box moves off their shelf.
- What's New uses the font you picked.

## 1.84.1

**This round of updates is all about making the Blackthornes addons faster and lighter on memory.** Here is what got better, along with a few fixes.

- Memory: With a lot of saved prices, Tradeskills uses about 30% less memory after login, and about 50% less after a full scan.
- Login and logout: The biggest step at login takes about 50% less time. Logging out after a full scan takes about 80% less.
- Auction house and mailbox: Both open in about 50% less time.
- Crafting: Working through your queue with Profit open uses up about 40% less memory.
- Tabs: Going back to Prices takes about 80% less time, and searching Level Up takes about 65% less.

Fixes and changes:
- Buy Sets no longer pays twice for a row, or goes past your spend limit, when the game turns down a buy and you try again.
- Looking up one version of an item, such as "of the Wolf", no longer changes the prices of its other versions.
- Check Places stops when you leave the auction house. It used to stay stuck until a `/reload`.
- Road to 300 stays on the recipes you queued when prices move. For crafts already in your queue, press Queue To 300 once more.
- Silver and copper boxes show the whole number at Large and Larger Text Size.
- The best times under the price graph show in your game's language, and hours are written the way your language writes them.

## 1.84.0

- Boats and Skycutters: Take Me There knows more rides: Stormwind Harbor to Auberdine, Menethil Harbor to Southshore and Feathermoon Stronghold to the Forgotten Coast for the Alliance, and Steamwheedle Port to Powderfuse Port for both sides. It also knows the skycutters to Zephras Isle, from Dalaran for the Alliance and from Mulgore for the Horde.

Fixes and changes:
- The wait shown for a boat or zeppelin goes by how long the ship's round trip really takes.
- A trip from Orgrimmar to Undercity takes the zeppelin that goes straight there, not the one to Grom'gol.
- Take Me There keeps your trip and its steps while you are out at sea.

## 1.83.0

- The window for reaching your gold goal has an off switch. It is Goal Reached Window, on the Panels page in Settings.
- Disenchants on Screen, on the Chat page, turns off the notes that show when you disenchant.
- Buy Button at Vendors and Take Materials Button, on the Mail & Vendors page, hide those two buttons.
- All four are on to start.

## 1.82.0

- Gear for Alts: Gear Blackthornes Butler is keeping until an alt is close to its level stays out of the Sell list, List All and List Next.
- Common Gear: With Butler's new Sell Common Gear Drops on, white gear Butler will sell to a vendor stays out of them too.

## 1.81.0

- Keep on This Character: On the Sell list, what the character has in the bank counts toward the number, so fewer copies are held back. Keep Counts the Bank on the Queue page in Settings starts on. Turn it off to keep the whole number in your bags.

## 1.80.1

Fixes and changes:
- SELLS on the Profit tab: It shows the price of one. When a craft makes more, it says so after the price, like x1.5. COST and PROFIT are still for the whole craft.
- Average Price: With Profit at Average Price or List At: Average Price on, Profit counts today's cheapest listing when it is lower than the average. The price you list at does not change.
- Gear, bags and recipes keep their full price in the Sell list. A belt listed at 84s could fill in as 1s.
- Quick buy on the Disenchanting tab checks gear against your limit by its full price.
- The percent of value on the game's auction house rows is right for gear.
- After a page-by-page scan, Tradeskills checks your crafts and materials whose prices fell a lot. Keep the auction house open while it works.
- The open Profit tab updates when a search finds a new price.

## 1.80.0

- Trades count as sales: Items you sell to another player in the trade window count in Profit by method. The Sales tab has a new Trades page. Trades with an odd price wait there for you to pick Count as Sale or Leave Out. Count Fair Trades for Me starts on.
- Take Materials: A button over the bank takes out what your queued crafts still need. With Blackthornes Butler on, its own bank button does this.
- Almost There: When there is room, My Crafts also lists crafts that lose only a little. Pick one to see what its costliest material must cost for it to pay.
- Speed: Tradeskills does less work at login. Each tab is built the first time you open it, and only your own language is loaded.
- Prefer TSM Prices: It uses TSM's price once your own scan is an hour old.

Fixes and changes:
- Hover a row on the Profit tab to see how many each craft makes, when it makes more than one.
- My Crafts opens on its top craft. A click on the name under Best Right Now picks that craft.
- Chat says a transmute is ready once, not after every craft.
- Sales and Profit by method count every sale to a vendor. An item you buy back comes off the count.
- The Pay button for a Favor goal keeps its own item's price when you click another item at the auction house.
- In the craft queue, the line under a name is grey, or gold when queued. It is no longer red.
- The price's hover says 1.5 when a craft makes 1.5. It said 1.
- In the glass look, notes that float at the top of the screen have a dark back.

## 1.79.11

Fixes and changes:
- The marks on the round window buttons (close, fold, swap) are drawn in one matching style, and read better over a bright world.
- Lists that open and shut use one plus and one bar on every page.
- The See-Through button on Goblin Gold is an empty ring while off, and half gold while on.
- Drop-down arrows, the search box, right-click menus, done checks, the better gear arrow on item icons, and the price trend arrows in an item's hover have new marks to match.

## 1.79.10

Fixes and changes:
- The Mail for Alts list comes back at the mailbox when you have something new to send.

## 1.79.9

Fixes and changes:
- Item names on the Disenchanting tab show in your game's language. A name saved once in another language no longer stays.

## 1.79.8

Fixes and changes:
- The Hidden Items window scrolls to show every hidden item. A search box over the list finds an item by name.

## 1.79.7

Fixes and changes:
- In the Craft queue, a craft with some of its materials names what is missing, not "No materials." Its hover lists each missing material.
- What's New: Open in Settings only opens the window. A second click no longer closes it.

## 1.79.6

Fixes and changes:
- With Mail for Alts off, the list beside the mailbox stays shut. It no longer opens for the disenchanter's gear.

## 1.79.5

Fixes and changes:
- In the glass look, words have a soft shadow.
- In the glass look, lists are a step darker, and filter and heading rows a step lighter.
- In the glass look, a soft light runs just inside the window's edge.
- At the auction house, the join gem on the Full Window puts Tradeskills in the one window beside the auction house, with the drawer in it.
- In the glass look, the tabs no longer hang below the bottom of the one window.
- On the game's auction house, Show Percent of Value lines up the percent at the left of the price column on every row.
- The Made For line counts what you paid for materials you bought on the auction house.

## 1.79.4

Fixes and changes:
- The Disenchanting tab shows a 0.5% Nexus Crystal chance as 0.5%, not 1%.

## 1.79.3

Fixes and changes:
- Bought For shows the whole price when one buy takes items from more than one seller.

## 1.79.2

Fixes and changes:
- In the glass look, grey words and red numbers are easier to read.
- In the glass look, grey, blue and purple item names are easier to read. Shaman names take the same lighter blue.
- In the glass look, words on the picked row and on the row under the mouse are easier to read.

## 1.79.1

Fixes and changes:
- Try Glass on the new look card, and the Reload buttons in Settings, reload your game again.
- My Crafts on the Profit tab fits at every text size and in every language. Nothing overlaps, runs past the edge or ends in "...".
- Recipes that aren't in the game, such as Glowing Chitin Armor Kit, are gone from the recipe lists.
- The buttons on the new look card grow to fit longer words.
- At Larger text, the auction house drawer's words fit. Nothing is cut short or sits on top of other words.

## 1.79.0

- Glass is the new default look: smoked glass with a thin gold rim. If you already had a look, a card asks once if you want to try it. You can switch any time with Window Style in Settings.
- In the glass look, money shows as coin pictures.

## 1.78.1

Fixes and changes:
- The game's enchanting window no longer stays invisible after you close Enchant by the Sheet.

## 1.78.0

- On Profit's My Crafts, a bar under the list slides the columns sideways when they don't all fit. Shift and the mouse wheel move it too.

Fixes and changes:
- The window no longer opens again on Butler after you leave a vendor.

Sideways bar for My Crafts, idea from Solvely-Colin. Thanks!

## 1.77.0

- On the auction house drawer's Sell, Buy and Lists rows, click an item's icon to open its Price History.

Click the icon for Price History, idea from asamahy. Thanks!

## 1.76.2

Fixes and changes:
- Enchanting materials show by their name in your game's language.
- Some Chinese words on the Sell list, the trainer line and the disenchant chat line are fixed.

## 1.76.1

Fixes and changes:
- Each addon now has its own section, with its name, on the Key Bindings page.

## 1.76.0

- With Blackthornes UI, buttons, switches and gems take its new look.

Fixes and changes:
- With Polestar picked under Arrow:, Take Me There no longer opens a place already checked off.
- Made For, Last Posted, Costs Now and Profit Now on tooltips follow Value on Tooltips.
- Forget Character also clears what Butler keeps for that character.
- A material the game's count once ran ahead of comes back into your craft counts.
- Set Default turns Keep on Hand back on and Keep Kept Items Out of Crafts back off.
- Writs show one zone heading per map, in your game's language.
- When two equipment sets share an item, the Sell list keeps a copy for each set.

## 1.75.0

- Farmed on the Sales tab's Profit by method opens into Skinning, Mining and Herbalism. Loot, fish and the rest stay together in Other Farmed.

Fixes and changes:
- Goblin prices and other realms' prices are trimmed and packed like your own, which keeps your save smaller.
- Sorting by Trend and logging out take less time.
- Windows with buttons the game guards in a fight wait for the fight to end before they move below Blackthornes UI's bar.

## 1.74.2

Fixes and changes:
- With the queue shared across characters, it no longer plans transmutes or Mooncloth for the bars and cloth a craft needs. It buys them, unless the craft is set to Make on the Level Up tab.

## 1.74.1

Fixes and changes:
- The Sell list no longer risks closing the game on a Mac when you have a saved gear set.

## 1.74.0

- Disenchant Results can show on every character, not just the ones with Enchanting. Turn on On Every Character: under Disenchant Results on the Tooltips page.

Fixes and changes:
- With Blackthornes UI, windows stay below its bar only while the bar is along the top of the screen.

## 1.73.13

Fixes and changes:
- The Alchemy Level Up road no longer lists potions you can't learn yet, like Mageblood Potion and Major Troll's Blood.
- Poisons and other crafts the game makes without a reagent no longer say "need materials".
- A vendor sale from before a game update no longer shows a losing vendor flip on the Deals tab.
- When a vendor won't buy an item, only that item is marked as worth 0 at the vendor.
- A new listing no longer matches a cheaper auction of yours that already sold or was cancelled.
- A buyout is counted in the mail and on the paid list, even when another search answers just before your click.
- When the auction house turns down one buy and takes the next, the right item is written down.
- A row's search right after Search All goes out as it should.
- A buy from your own list's Search All is counted once, so the list keeps what you still need.
- The buy box counts down with each buy.
- A single item's search is asked again when it gets no answer.
- With the drawer folded, the mouse wheel moves the camera again.
- Faded auction house windows take no clicks.

## 1.73.12

Fixes and changes:
- Search All on a shopping list waits longer for its turn, and asks again when its search gets no answer.

## 1.73.11

Fixes and changes:
- Vendor prices saved before a game update are checked again. Golem Heart and Maker's Spark now show 50s.
- Items a vendor won't buy, like Blinding Powder, no longer show up as vendor deals.

## 1.73.10

Fixes and changes:
- Search All on a shopping list fills the Buy tab on your first auction house visit, too.

## 1.73.9

Fixes and changes:
- The "Bought For:" price in item tooltips is right after two quick auction house buys in a row.

## 1.73.8

Fixes and changes:
- In the Craft Queue, profits show the g, s and c in gold, silver and copper. The numbers stay green or red.

## 1.73.7

Fixes and changes:
- With DE picked on the Profit tab, a craft that can't be disenchanted shows its auction house or vendor profit in the Queue and the craft pane.

## 1.73.6

Fixes and changes:
- Recipes show the new materials from the December 11 game update. This covers 17 potion and elixir recipes, and 4 Alchemy recipes that now need a new material.

## 1.73.5

Fixes and changes:
- The Disenchant button stops offering an item the game won't let you disenchant.
- An item you moved, sold or mailed is no longer marked as one you can't disenchant.
- Your favorites stay on the Buy tab after the auction house opens.

## 1.73.4

Fixes and changes:
- The tooltip's Profit Now for a Goblin Mortar matches the Profit tab.
- Using a scroll or other item from your bags no longer shows a "tried to call a protected function" error.
- A list's Search All results stay on the Buy tab the first time you open the auction house.

## 1.73.3

Fixes and changes:
- Items you keep stay off the Disenchanting tab's bag list.
- The Material Finder no longer suggests breaking items you keep.
- The mouse wheel no longer scrolls a window that is hidden from view.

## 1.73.2

Fixes and changes:
- A small update. Nothing changes in how you play.

## 1.73.1

Fixes and changes:
- The percent of value stays inside the price column in the buy window.
- Search All on the Buy tab fills the amount you still need again.

## 1.73.0

- Goblin Gold has a round See-Through button to turn it off and on.

Fixes and changes:
- Stay Closed keeps Tradeskills closed at the auction house.
- Stay Closed keeps the mail list away at the mailbox.

## 1.72.1

Fixes and changes:
- Closing a goblin auction house during a scan no longer mixes goblin prices into your side's prices.
- Trips keep the right spot for where your Hearthstone lands.

## 1.72.0

- Profit can count your crafts at the week's average price. It starts off.
- Sales Details on item tooltips can be turned off.

Fixes and changes:
- Gold Goal shows on the Gold Tracker when you count gold on all characters.
- Profit counts Master Chef's extra cooking yield.
- Farmer goals set from the Gather tab stay while the craft is still queued.

## 1.71.0

- The auction house lists can show each price as a percent of what the item is worth. Green means a good deal, red means it costs more than usual. It starts off.

## 1.70.1

Fixes and changes:
- With Prefer TSM Prices on, the tooltip's Auction Value shows the TSM price.
- Recipes you haven't learned show the cheaper materials from the December 8 game update.
- On the Profit tab, a Keep in Stock number learned from your sales shows with a ~, like 0/~3.

## 1.70.0

Fixes and changes:
- Craftsman's Writs treat each writ as one-time. A writ you turn in stays done.
- Writs show the new rep: 175, 225 and 300.
- Expert writs stay hidden below level 20, and Artisan writs below level 35.
- The rep goal counts the You're Hired! and Special Deliveries quests.

## 1.69.1

Fixes and changes:
- On the Sell tab, the switches and the Hidden button stay inside the drawer beside the auction house.

## 1.69.0

- Hide Camp Crafts on the Profit tab leaves out crafts that need a camp station, like a Loom or an Iron Oven.

Fixes and changes:
- Per Day moved to the top bar, left of Lists.
- On the Profit tab, a craft's materials no longer draw over its price lines.

## 1.68.1

Fixes and changes:
- A profession you unlearn no longer shows, and its crafts go away.
- With Polestar picked under Arrow:, our route lines stay off the minimap.

## 1.68.0

- Enchant by the Sheet puts a small Enchanting panel beside your character sheet. Pick an enchant, then click the gear it goes on. Turn it on in Settings.
- Snipe rows have a red x. Click it and that item stays out of Snipe.
- Prices from Booty Bay, Gadgetzan and Everlook are kept apart from your side's prices.

Fixes and changes:
- Priced Items in Snipe no longer shows white weapons and armor.
- Deleting a shopping list no longer mixes up another list's search.
- An open Butler window shows a new Keep on Hand number right away.

## 1.67.0

- Shopping lists are easier to build. New List sits at the top, and a List Name row handles New List, Rename, Copy and Paste a List.
- Each list ends with an Add Item row. Type a name, or Shift-click an item.
- At the auction house, Search All checks a whole list, one item at a time.

Fixes and changes:
- Butler no longer mails away copies that Keep on Hand still needs on the character playing.
- An amount box with the keyboard no longer blocks the name row in a list.

## 1.66.5

Fixes and changes:
- Rows in the Shopping lists window no longer overlap. The amount box, Search and x now sit on the name line.

## 1.66.4

Fixes and changes:
- Listing goods from the Sell list no longer warns that they did not show up in your auctions when they did.
- Prices on the Sell list show in full next to the deposit.

## 1.66.3

Fixes and changes:
- The Sell list matches your own price only while that listing is still up.
- Items in cash on delivery mail no longer count as on hand for the queue and shopping list.
- Buy Sets waits longer for a buy to go through and no longer buys the same row twice.

## 1.66.2

Fixes and changes:
- Buttons that start an arrow say Take Me There.
- A profession cooldown with days left no longer says it is ready when you log in.

## 1.66.1

Fixes and changes:
- Butler's Bags window moves materials out of Auction as soon as their craft is queued.
- The Characters tab shows Fishing with the other professions.

## 1.66.0

- Worth More As on an item tooltip has an Extra Profit line, such as "1s 12c each, 3% more". It shows how much more one item brings as the craft than sold after the cut.
- Worth More As can use your Minimum Profit and Minimum Margin, on the tooltip and on the Sell list. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Tooltips page. 4. Set Use My Minimums: to On.

Fixes and changes:
- AGE on the Profit tab turns the warning color when the newest scan did not read a price used in the profit.
- Profit prices two or more of a material the same way as one.
- A page-by-page scan runs to the last page of the auction house.
- The page-by-page scan progress bar fills toward the item count of your last whole scan.
- Stopping a scan, or leaving the auction house, keeps the pages already read.

## 1.65.0

- Keep on Hand has an Off and On switch. To turn it off: 1. Open Tradeskills. 2. Click Settings. 3. Open the Queue page. 4. Set Keep on Hand: to Off.

Fixes and changes:
- Keep on Hand queues a craft only when you, or a character you can mail, know the recipe.
- The arrow puts itself away about 3 seconds after you arrive when TomTom or Polestar shows the way.
- With Polestar picked and then turned off, TomTom gets the place.
- Buy instead on a sub-craft stays set after a `/reload`.
- When ore is in your bags and some bars are held, the queue smelts what is still short.
- Sell Marked and Disenchant Next leave out items on Butler's Always keep, Always bank and Always mail lists.
- Goals set from the Gather tab show the item's icon in Farmer.

## 1.64.0

- Tradeskills can hand its arrow to Polestar. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open All Addons, then Every Arrow. 4. Pick Polestar in Arrow:. The row shows only when Polestar is installed.
- The Show the way arrow shows "You're there" for about 3 seconds after you arrive, then puts itself away.

## 1.63.0

- Profit shows green when a craft pays and red when it loses.
- Five recipes match the latest game build.

Fixes and changes:
- The queue smelts the ore in your bags instead of buying the bars.
- Worth More As on a tooltip uses the price you would list for.
- Prefer TSM Prices now covers random "of the" greens.
- The Tradeskills window comes in front of the craft queue again after you turn One Window off.
- On a controller, the mailbox no longer stops jump and interact after Tradeskills sends mail.
- The lists at the bottom of the Queue page in Settings scroll all the way down.

## 1.62.0

- Keep on Hand keeps a number of a craft in stock for you and queues the ones you are missing. To set it: 1. Open a profession window. 2. Type a number in Keep on Hand: beside Track Recipe.
- Learn Next and Recipes to Learn can hide crafts that make Bind on Pickup items. To turn it on: 1. Open Tradeskills. 2. Click Learn Next. 3. Turn on Hide Bind on Pickup:.
- Each Sell list row shows its deposit again.

Fixes and changes:
- A Bind on Pickup craft is no longer priced at the auction house.
- The Sell list holds a recipe that Butler keeps for a character who can learn it.
- Cooking shows under Keep in Stock by Profession.
- Enchanting crafts stay off the Disenchanting tab after the Enchanting window opens.
- A character saved on a "?" realm no longer gets mail or crafts meant for another server.

## 1.61.0

- Goblin Gold shows your goal on the left and the gold left to reach it on the right.

## 1.60.0

- Settings for all five addons open in one window. To open it: 1. Open Tradeskills. 2. Click Settings.
- Buttons are dark metal plates with gold words, and the main button is bronze.
- Item tooltips can show Worth More As, the craft you know that makes the item worth more. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Tooltips page. 4. Pick Shift or Always for Worth More As on Tooltips:.
- Click a craft on the Queue tab to see only its materials.
- The Sales tab shows the deposit lost on an auction that expires or is cancelled, and Profit by method takes it off.
- Most screens show fewer extra lines, with the main number first.

Fixes and changes:
- Setting your own price in the price editor and clicking List no longer gets blocked by the game.
- Butler no longer works from an old scan when Prefer TSM Prices is on.
- With Prefer TSM Prices on, TSM's price takes over from your own scan whenever TSM has one.
- The Buy Materials button no longer goes missing at a vendor when a material is left for the auction house.
- At a vendor, Buy Materials also buys materials that are cheaper at the auction house.
- Login, loot, coins and the mailbox cause less stutter.

## 1.59.2

Fixes and changes:
- Learn Next no longer lags the first time it opens.

## 1.59.1

Fixes and changes:
- A craft you never scanned shows no profit in the craft list and the queue.
- The queue drops the last craft when the items land in your bags in two parts.

## 1.59.0

- Butler can take a craft off your queue, or forget a mail, from its job menu. It needs the new Butler.

Fixes and changes:
- Recipes to Learn leaves out recipes for a specialty you cannot have.
- A Weaponsmith with no master picked keeps the master smith recipes in Recipes to Learn.
- Learn Next with Have Skill ticked keeps your Cooking and First Aid recipes.
- Cooking and First Aid skill is read for the Wishlist, Road to 300, Shuffle, alt level up and Butler.
- Crafts you owe an alt clear once you sell, use, trade or delete the items.
- Opening a profession window no longer hitches.
- Sells In takes both its numbers from the same place.
- Picking an item in Search all fills in the crates' share as well as the queue's.
- Elixir of Minor Strength shows as a trainer recipe at skill 15, not a starter.
- Butler's Craft rows skip crafts you ignored on the Profit tab.
- Butler's job menu offers its clear rows only when there is something to clear.

## 1.58.1

Fixes and changes:
- A random green you are the only one selling is no longer told to wait because of a cheaper copy with another suffix.

## 1.58.0

- Item tooltips show Week Average, Month Average, Trend (30 Days) and Sells In.
- Each Sell list row gets a last line with the price change this week and how many days it takes to sell.

Fixes and changes:
- Auction Value, Lowest Posting, Sold a Day and Listed Now also fill in from the daily price list when your own scans have none.

## 1.57.3

Fixes and changes:
- Transmute: Iron to Gold and Transmute: Mithril to Truesilver each show their own 1 hour wait, not the 2 day wait of Arcanite.
- When nobody lists a material for a sub-craft on the auction house, the sub-craft is made from the materials your characters on this realm hold.

## 1.57.2

Fixes and changes:
- Road to 300: Queue Step adds up the materials when two steps use a recipe you still have to learn.
- Listing a green no longer says it is in use right now when it sits in the game's Sell slot.

## 1.57.1

Fixes and changes:
- Quick scan keeps listening after the game sends an empty answer first.
- Alts mail the materials for sub-crafts, like Stonescale Oil, to the character who crafts the potion.

## 1.57.0

Fixes and changes:
- Windows no longer have the pointed name plate on top. The name sits in the top left corner.
- Butler's Disenchant worth uses your Salvager results once you have learned them at a Salvager. Chat says when.
- Items Enchanting makes, like Dreambough Wand, are no longer offered for disenchanting.
- Snipe stops buying once a shopping list is full, counting buys still in the mail.
- Learn Next and Road to 300 no longer stall the game when they open.

## 1.56.4

Fixes and changes:
- Recipe notes about where a recipe comes from read the same for every recipe.

## 1.56.3

Fixes and changes:
- The Sell list no longer says "Still listing the last one" when nothing is being listed.
- An item that is in use says "[item] is in use right now. Put it back in your bags and try again."

## 1.56.2

Fixes and changes:
- Undercut By now applies to looted items that no recipe makes, such as greens.
- Show Waiting, when switched off, now hides every Waiting row on the Sell list, not only the ones from Butler.
- A random green is priced from its own suffix when nothing is listed.
- Craft Next makes the Road to 300 steps in the order of the road.
- Six lines in Settings and the Queue show in your language again.

## 1.56.1

Fixes and changes:
- Show the Way no longer sends a character to a trainer of a specialty it does not have.
- Butler's gold goal leaves out recipes for a specialty the character does not have.
- Recipes that need a specialty are mailed only to alts that have it. An alt shows its specialty after you log in on it once.

## 1.56.0

- The Road to 300 can use Merchant's Favor. It starts off. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Pricing page. 4. Under Road to 300, switch on Use Merchant's Favor:.
- The Road to 300 can pick recipes that quests give, says where the road stops, leaves off recipes that need a camp station, and adds a step to make an Enchanting rod.
- The arrow keeps the way you are on unless a new one is clearly quicker, takes the Deeprun Tram, starts with a Mage or Druid teleport you know, and goes around zones far above your level and the other side's towns.
- Boat and zeppelin steps tell you when the next one leaves, after your first ride. Walks over a zone line follow the roads and tunnels you have walked.
- When you die, the arrow points to your body, and gold dots on the minimap show the walk ahead.
- To change any of these: 1. Open Tradeskills. 2. Click Settings. 3. Open the Windows page. 4. Find Use Teleports:, Walk Around Danger:, Trail on Minimap: and Lead Me to My Body: next to Guide Me:.

Fixes and changes:
- The one window stays on screen when a page makes it taller, and after a change of screen size or UI scale.
- The Salvager chat line says what the materials are worth.
- Less stutter when prices change, a scan finishes, you loot and the Sell list redraws.

## 1.55.1

Fixes and changes:
- With Keep Kept Items Out of Crafts on, the queue makes a part you keep and can craft.
- Adding, changing or removing a craft in the Queue works on this side's row when the other side has the same craft queued.
- Clear All in the Queue clears only this side's crafts.

## 1.55.0

- The Disenchanting tab has a Bought and Broken page. It shows what you spent on items you bought to disenchant, what they gave, and your profit. It shows up once this realm has a buy marked to disenchant.
- Your queue can skip the items you keep on a character. To turn it on: 1. Open Tradeskills. 2. Click Settings. 3. Open the Queue page. 4. Switch on Keep Kept Items Out of Crafts:.
- A Sell list row that waits says the prices it is comparing.
- The Characters tab shows Rested as Full at each character's own cap, with Well Rested ranks counted.
- The Sell list holds back what Butler keeps for leveling and for the restock list.

Fixes and changes:
- The Sell list never lists above your own cheapest listing.
- "Cannot be auctioned" no longer shows while your last listing is still going up.
- A Queue row you set to AH, DE or Vendor counts that pick in its profit and in Gold per Hour.
- The buy warning under Buy Now expects the same price the shopping list shows.
- Butler's jobs no longer ask you to mail the same materials twice.
- The slim craft pane keeps its round button when the queue is empty.

## 1.54.2

Fixes and changes:
- The 7 Day and 14 Day price graphs show a craft's daily prices from before you learned it.

## 1.54.1

Fixes and changes:
- Closing the Show the Way arrow with the red X also takes off the gold map marker.
- Taking Tradeskills' waypoint off TomTom, or clearing it from TomTom's arrow, puts the arrow away for good. TomTom clearing it when you arrive ends it too.
- A newer Blackthornes arrow puts this one away for good once it has shown.
- The Vendor Price For buttons in Settings read Common, Uncommon, Rare and Epic in their colors and no longer overlap the next column.
- After Updates: in Settings fits inside its column.

## 1.54.0

- The Disenchanting tab has a Price By: bar. Pick Salvager to price and sort the lists by your Salvager results. To use it: 1. Open Tradeskills. 2. Click the Disenchanting tab. 3. Next to Price By:, pick Salvager.

Fixes and changes:
- The price graph fills its 7 and 14 day views for items you don't craft.
- Turning Mail Report off now also stops the "Mail collected" line in chat.

## 1.53.0

- The Sell list checks prices ahead, so your first click on a row lists it. To turn it off: 1. Open Tradeskills. 2. Click Settings. 3. Open the Auction House page. 4. Switch off Check Prices Ahead:.
- New List At: setting picks the price the Sell list uses. To change it: 1. Open Tradeskills. 2. Click Settings. 3. On the Pricing page, under Auction Prices, set List At: to Average Price.
- Items you keep on a character now count for that character's crafts, in the bank too.
- Settings use switches in place of check boxes, and short lists show each choice side by side. Click anywhere on a row to flip its switch.

Fixes and changes:
- A listing the game asks you to confirm a second time now goes up when you click List.
- Sell list rows show the item's name, never its number.

## 1.52.0

- Colors has a third pick, Blue, the cool blue look from before. To turn it on: 1. Open the addon. 2. Click Settings. 3. Open the All Addons page. 4. Click Colors until it reads Blue. 5. Type /reload.

Fixes and changes:
- Road to 300 Alchemy no longer sends you to a trainer for Troll's Blood Elixir or Elixir of Fortitude.
- The Undercity trainer pins sit inside Undercity.
- The Lists window opens in front of the Tradeskills window.

## 1.51.0

- The Snipe tab is faster. It shows your last scan's deals first and tells you how far along it is.
- Vendor Price For lets you choose which item colors count a vendor price on the Sell list.
- Shift-click List lists one row anyway, and Shift-click + queues all your bags can make.
- A Lists button opens your shopping lists away from the auction house.
- Crafts with a wait, like Mooncloth, count once per wait on the Profit tab.

Fixes and changes:
- The buy box on a shopping list item follows that item's own Most I'll Pay.
- The craft queue, its materials list and mail show only crafts from your realm and side.
- Fill Mail for Butler takes the version of an item it names, not the version you keep.
- Keep on This Character holds what is in the bank too.
- Tidy Up on Price History keeps a reading's place when it leaves out old ones.
- A fold gem on a window set to a round button no longer reads "Expand this window" at the wrong time.
- The vendor window sits under the stack split pop-up and other buy pop-ups.

## 1.50.1

Fixes and changes:
- My Crafts, All Recipes and Recipes to Learn keep the same profession pick when you switch between them.

## 1.50.0

- Recipe tooltips show which of your other characters can learn the recipe.
- Butler can mail your alts the materials for their Road to 300. It is off unless ticked.
- Butler can mail a recipe to the alt who can learn it. It is off unless ticked.
- You can leave an alt out of both.

Fixes and changes:
- Buy materials at a vendor buys only for the character you are playing.

## 1.49.3

Fixes and changes:
- Materials on your other characters only count when that character is on the same realm and faction.
- Price History on the Sell list opens the exact item you picked, including its suffix.

## 1.49.2

Fixes and changes:
- Favors and writs no longer say to make an item by transmute or another craft with a cooldown.

## 1.49.1

- The Sell list shows your other copies of an item when one copy is soulbound.

## 1.49.0

- The Profit tab shows a 7 Days price line, a sell-speed bar and three cards. Click any profit to see how it adds up.
- Road to 300 has Stop At buttons, Fewest Materials, No Auction House and Skip on each step.
- The Queue has Sort By chips and an optional chime when it is done.
- My Auctions lists today's sales under Sold Today.
- Pick how Tradeskills opens at the auction house, a profession and the mailbox.
- New Font, Colors and Fold Gem choices on the All Addons page.

Fixes and changes:
- The game no longer stutters while a quick scan is read.
- The Prices, Disenchanting, Level Up and Profit tabs open without a stall.
- Opening Settings no longer freezes the game.
- The save is smaller.
- Road to 300 skips recipes before their skill and cooldown crafts such as transmutes.
- The Recipes to Learn pane shows every material, costliest first.
- A new copy of gear sells while the equipment set's own copy is worn.
- The minimap button stays where a button drawer puts it.
- Shift tooltip lines sit at the bottom of the tooltip.

## 1.48.0

- Vendor prices count the Bartering perk.
- The item tooltip shows what an item costs to make now, above Profit Now.
- Stock you bought is costed at what you paid and shows under Flipped.
- Lucky disenchants at an Arcane Salvager say so again, with the sound.

Fixes and changes:
- Various other bug fixes for Tradeskills.

## 1.47.2

Fixes and changes:
- Snipe and Disenchant Quick Buy buy the item when you press Buy.
- The Salvager tab shows the cut and profit from your Salvager value.
- Various other bug fixes for Tradeskills.

## 1.47.1

Fixes and changes:
- Plain Disenchant Results in Settings lets you move your old disenchants to your Salvager results, or clear them.

## 1.47.0

- Profit Now on the item tooltip uses what one costs to make today, and shows for any item a recipe makes.
- Hovering a craft's profit in the Craft queue shows the profit for one craft.

## 1.46.2

Fixes and changes:
- Lowest Posting on the item tooltip shows the cheapest listing.

## 1.46.1

Fixes and changes:
- The guide arrow is now a slim bar that takes less room.

## 1.46.0

- The Stats page lists suffixes under each item.

Fixes and changes:
- Quick scan reads big auction houses much faster.
- Road to 300 and Learn Next leave out recipes for a specialty you do not have.
- Road to 300 leaves out cooldown crafts such as Mooncloth.
- The sell drawer hover shows the suffix name, and suffix graphs show the scans they have.
- Various bug fixes.

## 1.45.0

- Buy One buys the next listing as soon as you click it again.
- The Sales tab keeps 60 days of sales, up to 2,000.

Fixes and changes:
- Various bug fixes.

## 1.44.0

- The Craft queue has an Upgrades Only box that lists only crafts that make an upgrade for you.
- Your Way There is now a small see-through box with only your current step and a dial that points the way.

Fixes and changes:
- The Salvager notice goes away when the Boosted Disenchanting buff ends.
- Scroll bars move the way you drag them.

## 1.43.0

- Buy One on the Disenchanting tab buys the cheapest listing on each click, with no pop-up. You can bind a key to it.
- Each random suffix on the Prices tab has its own My Price, and item cards and Sales show the suffix name.
- The Sell list keeps its order while the auction house is open.
- Disenchants at an Arcane Salvager are kept in their own record from the start. The addon spots the Salvager by its buff.

Fixes and changes:
- Any enchanter can disenchant any item.
- Value on Tooltips set to Off hides the Disenchant Value line too.
- The Disenchanting and Deals tabs update when you search the auction house yourself.
- The Prices graph stays readable in a short window, and Side by Side no longer covers the value lines.

## 1.42.0

- The All Addons page in Settings has a Set Default button. Click Confirm and this addon's settings go back to how they started.

## 1.41.2

Fixes and changes:
- Light Leather and other gathered goods list at the auction price.
- Buy Sets and Merchant's Favor no longer stick on "auction house is busy".
- Buy For on Disenchanting moves to the next price after you buy.

## 1.41.1

- Road to 300 names the city for Undercity, Thunder Bluff and Darnassus trainers.
- Scans finish without a freeze, and the Profit and Prices searches are quicker.

Fixes and changes:
- Various bug fixes for Tradeskills.

## 1.41.0

- A new Queue From Sell List box in Settings puts crafts that Craft First holds back into your queue. It starts off.

Fixes and changes:
- After a scan, the Sell list lists an item as soon as you click, with no wait. This holds for fifteen minutes.
- Snipe buys materials again, and tells you why when a buy fails. To Disenchant says why its list is empty.
- Value on Tooltips set to Off hides only the price lines. Sales, disenchant and the other lines stay.
- A random suffix item's new price shows the next time you open the auction house.
- The recipe count no longer covers a long profit number in the profession list.
- Closing windows with a gamepad no longer gives a blocked action error.


## 1.40.0

- A new Upgrades Only box on the profession window lists only the crafts that are upgrades for you.

Fixes and changes:
- A quick full scan that you stop keeps its prices.


## 1.39.2

Fixes and changes:
- Road to 300 Fishing sends every race to the right zones.
- Shuffle no longer shows an error on a recipe with no top yield.
- The bag stack total on item tooltips stays inside the tooltip.

## 1.39.1

Fixes and changes:
- The Auction House tab always shows the sell list in the One Window.
- My Auctions rows grow to fit long item names.
- Gear with a random suffix shows its full name in My Auctions.

## 1.39.0

- Windows fold into a round button with the Tradeskills badge.
- Minimums by Profession has a Disenchanting row.

Fixes and changes:
- Folding the One Window no longer shuts it for good.
- Road to 300 sends smiths to the trainer who teaches the recipe.
- Profit Now and the Profit tab count what an item sold for when nobody else is selling.
- Demand waits for three listings to be gone before it reads a market.

## 1.38.0

- Panels and rows have a warm brown-black look.
- The main window has a slimmer frame.
- One-line rows can be Compact if you like.
- Item rows link in chat and try on gear.
- Recipes to Learn shows the Profit: choice.
- Tradeskills has a line in the game's Options.

## 1.37.0

- The Buy Materials button stays on the vendor window when Butler is loaded.
- Each suffix on the Prices tab shows its own price graph and Stats.
- Sales of stacks and other items are filed under their item, on one row.

Fixes and changes:
- Prices, Profit, Queue and Settings open with less stalling.
- A steady run of listings keeps going, and Snipe finds hold still between searches.
- Road to 300 uses the skill the trainer asks for.
- Blackthornes' own channel no longer takes the /1 spot at login.

## 1.36.0

- Random suffix items open on the Prices tab to show a price for each suffix.

Fixes and changes:
- Crafts with a cooldown, like transmutes, are priced at what the item costs to buy.
- Mailbox visits keep 60 days, up to 2,000.
- Various bug fixes for Tradeskills.

## 1.35.4

Fixes and changes:
- Your prices and sales are kept when the game gives a blank realm name.

## 1.35.3

Fixes and changes:
- Road to 300 finds trainers for First Aid and Cooking recipes, so the road keeps going.

## 1.35.2

Fixes and changes:
- Trade goods like leather post at the market price with Post at Minimum Profit.

## 1.35.1

Fixes and changes:
- The trip line and stop dots now draw on the world map.
- Longer periods count older sales past the last 400.
- The age shown for a disenchant profit reads the material you mostly get.

## 1.35.0

- Every window has a gold gem on its title bar. Click it to switch between the one window and separate windows.
- Road to 300 learns the recipes a profession trainer teaches when you open one.
Fixes and changes:
- Road to 300 leaves off vendor recipes that need a standing you don't have.
- Disenchant value is the average of every result, counting each by its chance.
- Item names on the Prices tab fill in once the game loads them.
- The queued craft stays showing when you resize the window.
- Snipe lists only show finds your Spending Cap can buy.
- Crafted pieces with a suffix are priced by that suffix.

## 1.34.5

Fixes and changes:
- Listing a Spellstone or other bag item no longer gets blocked. List It and Skip show in our own window.
- Gear lists price to the copper.
- Road to 300 counts materials you own as free when Charge for Own Materials is off, and the "Get everything before you start" row is gone.
- A Quick Scan that stops partway keeps what it read.

## 1.34.4

Fixes and changes:
- Restocking after a sale queues enough crafts to reach the amount you keep in stock.

## 1.34.3

Fixes and changes:
- The cooldown timer no longer shows an error.
- Road to 300 steps show in green.
- In Recipes to Learn, a click on Skill sorts by skill again.

## 1.34.2

Fixes and changes:
- Road to 300: Queue Step now queues only the step you click.

## 1.34.0

- The craft queue and Shopping List show on the Crafting tab of the one window, and only while something is queued.
Fixes and changes:
- An item that sold is no longer logged as cancelled, and restocking starts when your listed count hits 0.
- Road to 300 sends each rank to the trainer who teaches it.
- Hovering a recipe that makes more than one item in the Profit tab no longer shows an error.

## 1.33.0

- Star the recipes you want to learn, and vendors and trainers tell you when they teach one.
- Each profession can have its own minimum profit.
- The Profit tab has a new All Recipes view, and soulbound crafts get a price.
- Material tooltips show which professions use them.
- Butler's leveling help now covers Cooking and First Aid.
- Various bug fixes for Tradeskills.

## 1.32.0

- There's a Post at Minimum Profit box on the Pricing page. It lists your crafts at the lowest price that still makes your Minimum Profit. It starts off.
- There's a TSM Sold a Day box on the Pricing page. It takes the Sold a day number on tooltips from TSM. It starts off.
Fixes and changes:
- The window stays where you drag it.

## 1.31.1

Fixes and changes:
- Tooltips for random suffix gear show the price for that suffix.
- Road to 300 shows where the Artisan Enchanting trainer is, with Show the Way.
- Import Prices works between your own accounts on the same realm.
- Artisan crates show their favor and silver.

## 1.31.0

- There's a Crate Shopping List for Waylaid Crates on the auction house Buy tab. It starts off.
- The craft pane and mail list can be tabs in the one window.
- A slim craft strip sits inside the profession window when there's no room beside it.
- The Queue page and Settings are sorted into clearer groups, with an All Addons page.
- The window can dock in more places and you can resize it by hand.
Fixes and changes:
- Crate bundles over a stack now count.
- Fixed an error from the background worker.
- Long Your Time notes wrap.

## 1.30.3

Fixes and changes:
- Craft prices in the Profit detail now show x2 when a craft makes more than one.
- Forget Character and Clear Items work again on the Characters tab.
- Items no longer sit off the Sell list for the wrong reason when breaking them down pays more.
- Potions, food and bandages are rated against their own kind for demand.
- Gear posts keep their exact copper price when you undercut.

## 1.30.2

Fixes and changes:
- More recipes show the right materials and professions.

## 1.30.1

Fixes and changes:
- Gold you mail between your own characters no longer counts as profit.
- Writ hand-in spots show up right away.
- Snipe Buy no longer gets stuck on asking.

## 1.30.0

- The Sales tab has a new Bought view. It shows what you spent at the auction house, what you bought most, and what you paid each.

## 1.29.0

- Butler can tell you why an item should wait, and Sell Anyway sells it when you disagree.
- A new goal window helps you pick your next gold goal.
- Profit shows your crafted sales by profession and by character.
- You can pause crafts in the Queue, move them, and skip ones that need a tool.
- There is a new price box for gear that binds when worn, on the Sharing page.
- The game's profession window can show what a craft costs and earns. It starts off.
Fixes and changes:
- Gear posts at no undercut round up to a whole silver.
- Road to 300 picks a closer trainer and adds up repeated steps.
- Tooltips show the cost to make with bind on pickup parts.
- The addon uses less memory.
- The mouse wheel works the first time you open the auction house.

## 1.28.0

Fixes and changes:
- Road to 300 now points you to the trainer who teaches your next rank.

## 1.27.0

- You can copy your recent auction prices to use on another computer, with new buttons on the Queue page.
- You can pick which TSM price to use, on the Sharing page. It starts on the recent price.
- You can keep disenchant lines out of chat with a new tick box on the Look page.
- Snipe pays in one click when you buy.
Fixes and changes:
- The auction house wheel works every time on Sell and Snipe.
- Items a vendor pays more for are no longer held back by an old deposit rule.
- The One Window stays in front when a profession opens.

## 1.26.0

- Windows now remember where you drag them, so they come back in the same spot.
- A new button on the Look page puts every window back where it started.
- Gold an Hour shows whether buying the parts or making them earns more each hour. It starts off.
- You can group writs by the zone where you hand them in.
- TSM prices take over sooner, after your own scan is an hour old.
Fixes and changes:
- The craft pane moves out of the way when the Character window opens.
- The auction house drawer can be dragged and remembers where you put it.
## 1.25.0

- Buy Sets fills a shopping list in whole sets and stops at the gold you pick.
- A new box mutes every sound from all the Blackthornes addons at once. It starts off.
- Recipes show whether the profit comes from the auction house, a vendor or disenchanting.
- You can skip a recipe on Road to 300, and the road picks the next one.
- The Queue shows how long your crafts will take.
- Tooltips can show what you paid at the auction house, and Recipes to Learn shows demand.

## 1.24.0

- New Reset button in Settings to bring every window back if one gets lost.
- Road to 300 plans smarter steps when you pick Real Cost.


## 1.23.0

- There is a new little window called My Auctions. It shows everything you have up, and when something sells, the row lights up and slides away.
- It starts off. You turn it on in Settings, on the Auction page.
- The Sales tab can show your sales by item, with totals for what you took in.
- You can clear what an old character was carrying, so you do not get sent to log in on it.

Fixes and changes:

- Profit guesses use Forever's new 1 copper least deposit.
- Alts not seen in 30 days are skipped when jobs are planned.

## 1.22.0

- Your Potential Sale Total now shows the whole Sell list right away and stays steady while you post.
- Profit now counts every item in a stack, so big stacks no longer look like huge wins.
- Sales with no known cost are kept out of your profit.
- Working Overtime and Performance Bonus now count in your skill point and Merchant's Favor numbers.

## 1.21.1

Fixes and changes:

- The tooltip and the Sell list agree on auction or vendor.
- Butler can see when a character's mail is about to run out.

## 1.21.0

- Each find on the Snipe list has a Buy button that shows what you'll pay.

Fixes and changes:

- Gold In and Out follows This Character and sorts mailbox gold by where it came from.
- Items go to the vendor when the auction house pays less than one deposit more.
- Price channel refusal lines are hidden, and sending slows down after a refusal.
- Holding Shift over a tooltip no longer causes an error.

## 1.20.1

Fixes and changes:

- The mouse wheel now follows the auction house tab: on Sell it lists your next stack, on Auctions it cancels your next undercut auction.

## 1.20.0

- The Recipe Book shows which vendor sells a trade camp recipe, what it costs and the standing it needs.
- Hover a material in the Recipe Book or Your Time to see the item's tooltip.

Fixes and changes:

- New players match the cheapest listing by default. Your own Undercut By setting stays the same.
- A tie with someone else's price shows Cheapest in amber until you check places.
- Vendors that only sell a few at a time are left off your shopping list.
- Craftsman's Writs get prices on clients that aren't English.

## 1.19.1

Fixes and changes:

- Drop-down lists now open on top of their window, so none get hidden.
- Scrolling to post no longer stops on a stack that was skipped or refused.
- Scrolling to post now works right after the auto scan.

## 1.19.0

New:

- Fishing now goes all the way to 300 on the Road to 300. It shows the pole, the lure and the best spot for each step. Find it in the profession drop-down on the Level Up tab.
- Recipes to Learn and Your Time can show the price graph now. Use the button on the heading. It also tells you when a recipe pays for itself.

Fixes and changes:

- Prices reach your linked account after any new price, not only after a full scan.

## 1.18.0

New:

- Cooking and First Aid now go all the way to 300 on the Road to 300, with the Expert and Artisan steps. Find them in the profession drop-down on the Level Up tab.

Fixes and changes:

- Cooking and First Aid recipes on the road are more accurate, and old campfire recipes are left out.

## 1.17.0

New:

- The Sell tab has a Crafted Only tick box. Tick it and you only see things your own recipes make. It starts off.

Fixes and changes:

- Queue It in Shuffles no longer doubles a craft that is also made along the way.

## 1.16.2

Fixes and changes:

- Each craft's profit now counts only its own share of the auction house deposit.

## 1.16.1

- If you play on two accounts, they now share the newest auction prices with each other. Nothing to turn on.

## 1.16.0

New:

- Two accounts now show when they last synced, in Settings on the Sharing page and on the other account's tooltip.

Fixes and changes:

- After you queue a craft, the materials listed for learning its pattern come off your list.

## 1.15.0

New:

- Snipe can buy the top deal with one click or one key. It never buys on its own.
- After a buy, Snipe keeps the item on top while more of it is a good deal.
- If you play on two accounts, they can now share sales and shopping lists. It stays off until you turn it on for both.

Fixes and changes:

- Snipe buys stacks cheapest first and stays under your price.
- The mouse wheel keeps working at the auction house.

## 1.14.2

Fixes and changes:

- Road to 300 no longer tells alchemists to make healing potions. Forever moved them to First Aid.

## 1.14.1

Fixes and changes:

- Butler now knows your enchanter can disenchant, so it stops saying nobody can.

## 1.14.0

- Ready to sell rows now show the auction house deposit. It turns orange when it costs more than the item sells for.

## 1.12.2

Fixes and changes:

- Profit counts the 1 silver minimum deposit the auction house charges, so cheap items show the right profit.

## 1.12.1

Fixes and changes:

- If you leave the price channel, Tradeskills joins it again a few seconds later. Settings says when you aren't in it.

## 1.12.0

- A Buy It button on the Snipe tab buys the top find.
- Snipe can watch your shopping lists. Pick My Lists under Watch.
- You can set the most you'll pay for each item on your lists.
- The Sell tab shows every item in your bags unless you hid it. Items it won't list say why.
- A Hidden button on the Sell tab shows what you hid, so you can bring items back.

Fixes and changes:

- Buying a find on the Snipe tab works again.
- Pressing Stop on the Snipe tab keeps your finds.
- Grey items no longer show on the Sell tab.
- The auction house drawer builds right again.

## 1.11.0

- A new strip sits under the recipe in your Enchanting window. Pick an item, then click Enchant. It starts off. Turn it on in Settings, on the Look page.

Fixes and changes:

- The craft pane steps aside for your character window, so you can click your gear to enchant it.

## 1.10.0

- Two new settings let Tradeskills stay shut at the auction house and beside your professions until you open it. Both start on. Find them in Settings, on the Auction House page.

Fixes and changes:

- Listings from your other account now count under this account's realm.

## 1.9.7

Fixes and changes:

- Characters on your second account now count as this realm.
- Use suggested only shows once you type your own price.
- The labels in the price box fit in full.

## 1.9.6

Fixes and changes:

- Plain cooking recipes no longer show up as cooldowns.

## 1.9.5

Fixes and changes:

- No more frame drops with the profession window open over a long session.

## 1.9.4

Fixes and changes:

- Vendor map pins show the material icon round and clear.

## 1.9.3

Fixes and changes:

- One Window keeps its size when it docks while folded.

## 1.9.2

Fixes and changes:

- Vendor map pins show the icon of the material to buy.

## 1.9.1

Fixes and changes:

- Various bug fixes for Tradeskills.

## 1.8.0

Fixes and changes:

- Added a Snipe tab to the Auction House. Snipe actively scans the AH for items posted under their usual price and alerts you. This is an early build of this feature, and it is off by default. You can turn it on in Settings > Auction House > Snipe Tab:.
- Various bug fixes for Tradeskills.

