# Claude notes: features and history

Moved verbatim from CLAUDE.md (every feature's history and detail, plus the shared house-kit, Discord, What's New and similar notes). Grep a heading, then read about 150 lines at a time.

## Random suffix prices

A player asked (2026-10-15, the owner said build it): gear "of the Monkey"
and "of the Spirit" share one item ID, and its one price mixed every
suffix. Each suffix seen at the auction house now keeps a price of its own
beside the item's, in the item's price record as `record.suffixes[suffix]
= { market, min, rival, quantity, seen }` (never rename it; at most
`Prices.SUFFIX_MOST`, the oldest seen going first; used for
`Prices.SUFFIX_KEEP`). The item's own price is unchanged. Read from full
scans (`C_AuctionHouse.GetReplicateItemLink`, asked only for green or better
weapons and armour, `Scanner.MayHaveSuffix`), browse rows (the key's
`itemSuffix`) and item searches (each listing's `itemLink`).
`Prices:GetLinkValue(link, which)` is a copy's price: its suffix's, else
`GetValue`'s, with the player's own price still winning. The tooltip's Auction value and Lowest posting are the copy's suffix's
when it has a price (2026-11-16, a player's report; the "This one" line
is gone, its locale key kept), and an auction house row drawn with
`SetItemKey` reads its suffix from the tooltip's `GetItemKey` arguments
(`ItemTooltip.KeySuffix`), since that link names none. Trend and the
Demand lines stay by item. And Butler's `Advise` takes
the bag link. `GetValue(itemID)` is unchanged, so Farmer and Equipment read
as before. The screens that follow a copy's suffix (the owner, 2026-10-15): Post's suggested
price, worth and confirm box (`Posting:ListedCopy`, the bag copy's link,
kept until `Inventory.changes` moves; `Profit:ChoosePostPrice` takes it),
Your auctions' undercut (`MyAuctions:Judge` by the auction's link), the
Disenchanting tab's bag rows, and a "Random suffixes" row on the Prices
tab (`Prices:SuffixRows`, each on hover). For a suffixed copy whose item has
suffix readings, `GetLinkValue(link, "rival")` is that suffix's rival or
nil, never the item's mixed one. Sales, Profit and auction house search
rows stay by item: sales are money received, a craft can't pick its roll,
and the game already lists searches by suffix. Tested in
`tools/test_suffixprices.lua`.

A look at one suffix alone writes that suffix's row only (2026-12-25): a
search with a key that names a suffix (a price check, Check Places, a row
clicked in the auction house) goes to `Prices:RecordSuffixLook`, and a search
by a suffix's name ("of the Wolf", `Scanner:SearchedBySuffix`) keeps to the
rows' own suffixes. Before, 2 of the Wolf stood in for all 50 listed, and the
other 48 were counted as sold. The item's count, sales and average wait for a
look at all of it. Its cheapest follows (`FollowSuffix`): a cheaper copy takes
its place, and one that was that suffix's and is gone gives way. An item with no price yet starts from the suffix, its
count left out of sales. Tested in `tools/test_suffixsearch.lua`.

Forever names a suffix two ways, and neither is a link's old suffix field
(found 2026-11-19 from a player's report and the owner's own save: every
saved suffix was 14298 to 14473, and no link in any save had the field
filled). A link carries a bonus ID (`item:15012::::::::18:1485:::1:12722`,
"of the Bear"; several bonuses share one name), and the auction house key's
`itemSuffix` is another number, the one `record.suffixes` is keyed by. So
`Util.LinkSuffix` answered nil for every bag copy, and a crafted "of the
Monkey" piece was priced, posted and judged as the plain item, while
`Prices.SuffixName` asked the client with the key's number in the link's
field and got no name. Now `Util.LinkSuffix(link)` answers the key's
number through `Prices.ResolveSuffix` (set as `Util.ResolveSuffix`), with
a second value: false means "a suffix copy, not placed yet", and the first
is then a stand-in (the bonus, negative) that is never saved under
(`Scanner`'s `LinkSuffix` passes it over). The two numbers are joined as
they are seen together, account wide in `ns.db.suffixWords` (never rename
it): `bonuses[bonusID] = suffix` from `Prices:LearnSuffix(link, suffix)`
(a search's listing beside its key, the bag copy beside
`GetItemKeyFromItem` in `Posting:GetSearchKey`), and
`tails[locale][suffix] = " of the Monkey"` from `Prices:LearnKeyName(key)`
(browse rows, `C_AuctionHouse.GetItemKeyInfo`'s `itemName`) or a link's own
name. A link whose bonus is not known is placed by its name's tail, and
that match is kept by its bonus. Names on the Prices tab come from the
tail, else a known bonus, else the key's own name. Tested in
`tools/test_foreversuffix.lua`. Not yet seen in game: that
`GetItemKeyInfo`'s name carries the suffix, and that it answers away from
the auction house.

Suffix rows on the Prices tab (a player's report, the owner said build it
from a mockup, 2026-11-20): an item whose suffixes have recent prices
(`Prices:SuffixCount`, no names asked) shows "N suffixes" and a gold + or -
after its icon; open, each suffix is a row under it (`kid = true`, its own
Market, Cheapest, Listed and Age; Moves and Trend "--"), sorted by the same
column and never leaving its item (`SortRows`, `AddSuffixRows` in
`UI/Tab_Prices.lua`). Open while a search finds `AUTO_OPEN_MOST` (30) or
fewer items, else closed; a click keeps the player's choice in
`state.open[itemID]` (session only, nothing saved). A search also reads the
kept suffix names (`Prices:SuffixTails`, no client calls): "of the Bear"
finds the item showing only its Bear, and so does "chestpiece of the b".
Picking a suffix row shows its prices in the side pane under its full name,
leaves out Your listing (read by item), and says "Stock movement and Price
History are for every suffix together." (since 2026-11-21 "Stock movement is
for every suffix together.", the graph being the suffix's own) The item count at the foot counts
items only. Tested in `tools/test_suffixrows.lua`. Not yet seen in game.

Picking a suffix row shows that suffix (a player's report, 2026-11-21:
picking "Cabalist Chestpiece of Arcane Wrath" still drew the plain item's
graph and Stats). Each suffix entry now keeps its own readings in
`entry.history` (the item's flat layout, newest `Prices.SUFFIX_READINGS`),
and for kept items (crafted, used or starred) hour by hour lines in
`suffixHistory[realm][itemID][suffix]` and `suffixListed[...]` (never
rename them; pruned like the item's, `PriceHistory:NoteSuffix`).
`GetPoints`, `GetListed`, `GetBestTimes` and `DescribeBestTimes` take an
optional suffix; `PriceGraph.Series(..., suffix)` and `graph:SetItem(itemID,
suffix)` draw it (hourly, else the suffix's own readings, never the
item's). `PricesUI.Subject(entry)` gives a row's item and suffix to the
graph and to `StatsUI:Pick(itemID, suffix)`; `ItemStats:Build(itemID, now,
suffix)` and `Key(itemID, suffix)` price it by the suffix (worth, week's
change, heat, scans, readings), while sales, stock share and demand stay
the item's (they are read by item only). A pick from Stats' own list shows
the plain item. Tested in `tools/test_suffixdetails.lua`.

My price per suffix (a player's report, the owner chose it 2026-11-24): a
"Never below" set on "of Magic" was every suffix's. A suffix row on the
Prices tab now sets that suffix's own price, kept on the item's entry as
`myPrices[realm][itemID].suffixes[suffix] = { price, mode, high, under }`
(never rename it). `Prices:GetMine(itemID, suffix)` answers with the
suffix's own, else the item's (third return true when its own);
`GetMyLimits`, `SetMine`, `SetMyHigh` and `SetMyWait` take the suffix last.
`HasMine(itemID)` counts suffix prices too (My prices only, the list's
"my price" tag). Clearing the item's price keeps its suffixes'. Posting
(`Profit:ChoosePostPrice` by link), `GetLinkValue` and the tooltip read
the copy's suffix. A suffix row with none of its own shows empty boxes and
"Not set, the item's price is used". Tested in `tools/test_myprices.lua`
and `tools/test_uifit.lua`.

Suffix rows on the Stats tab (a player's report, the owner said build it
from a mockup, 2026-11-25): the Stats list works like the Prices tab. An
item with recent suffix prices shows "N suffixes" and a gold + or -
before its icon; open, each suffix is its own row under it (`kid = true`,
its full name and worth; `StatsUI.AddSuffixRows`). Open while a search
finds `AUTO_OPEN_MOST` (30) or fewer items, else closed; a click is kept in
`state.open[itemID]` (session only). Picking a suffix row shows that
suffix's stats (`Select(itemID, suffix)`, `StatsUI.IsPicked`); the item's
own row is still the plain item. Its hover draws `Prices.SuffixLink` when
the bonus is known, else its full name on top. Same fix day: a kept item
(crafted, a material or starred) with under two hourly prices draws its
own last scans (`PriceGraph.Series`), so an item starred after its scans
no longer shows an empty graph; and the Sell list draws a suffix copy's
card from its bag slot (`line.bag`, `line.slot`), since a card drawn from
a link was drawn again with the plain name. Tested in
`tools/test_suffixdetails.lua` and `tools/test_suffixtooltips.lua`.

## Profession cooldowns

The owner said yes (2026-10-12) to keeping profession cooldowns for every
character. `Logic/Cooldowns.lua` keeps, account wide,
`professionCooldowns[characterKey][id] = { name, group, readyAt, recipeID
or itemID, told }` (never rename it; `id` is `spell:N` or `item:N`): Classic's
cooldown crafts (`Cooldowns.KNOWN`: transmutes, Mooncloth) once the
character's recipes include them, any learned craft the game says is
cooling down (the profession window's harvest calls `Cooldowns:NoteRecipe`
with `C_TradeSkillUI.GetRecipeCooldown`; a cast by the character reads its
spell cooldown a second later), and the Salt Shaker while carried
(`Cooldowns.ITEMS`). Crafts sharing a cooldown show once, by `group` (the
name before the colon). A ready one is said in chat once each time it comes
ready (`told`), at login and from one timer for the next to come ready, and
the Characters tab's detail lists them. "Profession cooldowns" on the Look
page (`cooldownAlerts`, on unless unticked) and `/bts cooldowns`. Butler's
`Jobs()` gives each ready group as a `cooldown` step, and `Butler:Craft`
makes a ready cooldown craft once, queued or not. Tested in
`tools/test_cooldowns.lua` and `tools/test_butlerjobs.lua`.

Never "make" a cooldown craft for a favor or a writ (a player on Discord,
2026-11-27: the Deals tab said make 10 Gold Bars by transmute). The
Merchant's Favor and Craftsman's Writs views ask `Cost:FindRecipeToMake`,
which skips any craft `Cost:IsCooldownCraft` names (its ID, the book's ID,
or a name or book name starting "Transmute", the same test as
`RoadPlan.OnCooldown`) unless it is set to Make on the Level Up tab.
`FindAnyRecipeForItem` still names the transmute, for selling. The own and
alt sub-craft lists use the same test. Tested in
`tools/test_cooldowncost.lua`, `test_writs.lua` and `test_merchantsfavor.lua`.

Priced to buy (a player on Discord, 2026-11-20): a craft with a cooldown
(`Cooldowns:HasCooldown`) is never a sub-craft for the character playing
either, as it already was not for alts (`Cost:BuildAltIndex`), so a Gold
Bar or Arcanite Bar is priced at its buying price and the queue buys it
rather than planning many transmutes. Set to Make on the Level Up tab
(`alwaysSubCrafts`) it is still made. A craft first seen waiting
invalidates Cost's index. `FindAnyRecipeForItem` still names the
transmute, so the bar itself is priced as before. Tested in
`tools/test_cooldowncost.lua`.

Lesser transmutes wait on their own (a Discord report, 2026-12-03): on
Forever, Transmute: Iron to Gold and Transmute: Mithril to Truesilver each
wait 1 hour, apart from Arcanite and the other transmutes. They are in
`Cooldowns.OWN_WAIT`, so `Cooldowns.Group(name, recipeID)` gives each its
whole name as its group, and `WAITS` holds 3600 for both. Old saves filed
them under "Transmute"; `Cooldowns.GroupOf(entry)` works the group out
again from the name when it reads, so nothing in the save is changed.
Tested in `tools/test_lessertransmutes.lua`.
A report on 2026-12-21 said an Arcanite cast puts Iron to Gold on hold too.
The client's tables (build 71542) say no: Arcanite and the other transmutes
share one spell category, the two lesser ones are in none and have an hour
of their own. So `OWN_WAIT` stands. The real fault was the line in chat
saying Iron to Gold was ready after every craft: for a second or two after
a craft the profession window gives every recipe the global cooldown.
`Cooldowns:NoteRecipe` now lets a wait under `MIN_SECONDS` change no saved
time.

## Craft requests in Trade

The owner said yes (2026-10-12) to a word in chat when someone in Trade
asks for something the player's characters make. `Logic/CraftRequests.lua`
listens to `CHAT_MSG_CHANNEL` (Trade by its channel number 2, else a name
with "Trade" or "Handel"): a line with an asking word (`ASK`: LF, WTB,
need, anyone, suche...) and no selling word (`SELL`: WTS, LFW, can make,
tips...) is matched against every character's recipes, by item or enchant
link, else by name (longest first) or an enchant's effect with its slot or
"enchant". It prints "NAME in Trade wants ITEM. You and FULL NAME can make
it." with the asker as a player link to whisper. Reads only, saves
nothing; one asker and item once per `REPEAT_GAP`; the player's own lines
skipped; every read in a pcall (chat can be secret). The names are laid
out again only when the recipe count changes (checked at most every
`REBUILD_GAP`). "Craft requests in Trade" on the Look page
(`tradeRequests`, off unless ticked, the owner 2026-10-12; never rename it) and `/bts requests`.
Tested in `tools/test_craftrequests.lua`.

## Shuffles

A player asked for a shuffle calculator, and the owner said build it
(2026-10-25, from a mockup whose words he approved). The Profit tab's
switch reads MY CRAFTS, YOUR TIME, RECIPES TO LEARN, SHUFFLES (an extra
with `last = true` goes after the learn view in `RecipeBookView.WithSwitch`).
Pick something in the bags ("Start With:", only items some recipe uses) and
"How Many:", and every way to turn it into gold is listed, best gain first:
sell it as it is, or craft it up to `Shuffle.DEPTH` (3) crafts deep and
sell, vendor or disenchant the result. `Logic/Shuffle.lua` works it out a
few steps a frame (`BUDGET`), at most `MAX_NODES` looked at and `MAX_WAYS`
shown, kept `KEEP` seconds, nothing saved. Prices are the usual order:
`Prices:GetValue` (own scans, guild, realm, TSM, Auctionator), auction net
of the cut through `Profit:NetFromListing`, a grey vendor only
(`Util.GetVendorSellPrice`), a disenchant at `Disenchant:GetValue` with the
odds the player's own breaks gave. Other materials a craft needs are bought
(`Cost:GetReagentCost`); a craft with a material nobody prices is left out.
Each step says what stopping there is worth, the best one "Best place to
stop", one worth less than the step before "This step loses gold. Sell
before it." "Only My Recipes" (on, session only) leaves out recipes not
known. Queue It (`Queue:Ensure`, only when every craft is known) and Add to
List (a shopping list named for the start, never doubling a count).
`UI/ShuffleView.lua` draws it (columns `shuffles`). Tested in
`tools/test_shuffle.lua` and `tools/test_shuffleview.lua`.


## Parts an alt makes, in the profit math

A player asked, the owner said yes (2026-10-24): a part only another of
your characters can make was priced at what buying it costs. With "Alts
Make Sub-Crafts:" ticked (`queueAltCrafting`, the switch that already
hands sub-crafts to alts in `Queue:DeriveAcrossCharacters`),
`Cost:GetCraftCost` prices such a part at the alt's materials plus postage
(`Queue.PostagePerUnit`) when that beats buying, marks it `crafted` with
`madeBy` (the alt's key, `Cost:AltRecipeFor`, `BuildAltIndex`), and the
material lines on the Profit and Level Up tabs and `/bts why` say "made by
NAME" (`Cost.MadeByName`, the whole name). Left at the buying price: a
cooldown craft (`Cooldowns:HasCooldown`: Classic's `KNOWN`, or one any
character was seen waiting on), one in `neverSubCrafts`, a dropped
profession's, an alt this character can't mail, and anything bound when
picked up. The character's own recipe always comes first. Nothing saved.
Tested in `tools/test_altpartcost.lua`.

## Buy materials at a vendor: your own crafts only

The owner asked (2026-11-27): with "Alts Make Sub-Crafts:" on, the vendor's
Buy materials button (and Butler's Buy row, through `Butler:VendorOffer`
and `BuyFromVendor`) bought what an alt's crafts use too, such as Heavy
Silken Thread for an alt's bag, which then had to be mailed with postage.
`Vendor:GetNeeded` and `BuyStep` now buy only this character's part of each
shopping line (`MyShortfall` in `Data/Vendor.lua`: the shortfall less the
line's `forOthers`, less `othersHold`). The alt buys its part at a vendor
when it is the one playing. The shopping list, the auction house and
Butler's jobs are unchanged. No new setting or words. Tested in
`tools/test_buying.lua` and `tools/test_sharedqueue.lua`.

## Craft next frees bag space first

A player asked (2026-10-14, the owner agreeing) for the queue to craft
what frees the most bag slots first. Only Craft next's pick changes, on the
Queue tab and in the profession window (`Crafting:PickNext`, called by
`GetNextReady` and `CraftPanel:GetNextReadyHere`): of the ready crafts,
the one whose materials stop taking the most stacks, less the new stacks
what it makes takes (`Crafting:SlotsFreed`, from the bags' counts and
`BagsFull.MaxStack`, kept until `Inventory.changes` or `Queue.version`
moves). Ties keep queue order, and a craft waits while a ready sub-craft
of its own (up its `forRecipes` chain) is ready. Bag space only picks within the
first profession group with something ready (below), and the crafts the
player queued come after every sub-craft.

Bars all at once (a player's report, 2026-10-19: forge, anvil, forge):
`Queue:RebuildDependencies` keeps one sub-craft per recipe and crafter
(`MergeSubCrafts`, at the deeper level, `forRecipes` joined), counts what
is held once across levels (`HeldPool`), and lays the sub-crafts out a
profession at a time, the one feeding another first, deepest first within
it (`OrderSubCrafts`, `Queue:ProfessionOf`). Nothing saved changes shape;
sub-crafts are rebuilt as before. Butler's Jobs keeps this order for its
parts. Tested in `tools/test_stationorder.lua`. The stored queue never
moves. The button's tooltip says how many slots it frees. "Craft what frees
bag space first" on the Queue page (`craftFreesSpaceFirst`, on unless
unticked, never rename it). Tested in `tools/test_freespacefirst.lua`.

## Keep in stock by profession

A player asked (2026-10-13, the owner agreeing) for Keep in stock per
profession, and the owner for per item too. `Auctions:GetLimit(itemID)`
answers in three steps and says which: the item's own number
(`postLimits`, set in the Profit tab's detail pane, an x puts it back),
else its profession's (`professionStockLimits[English name]`, account wide,
never rename it; `Auctions:ProfessionOf` from every character's saved
recipes, laid out again when a `recipesCachedAt` moves), else
`maxPostedPerItem`. A profession's 0 is no limit; an empty box is the usual
number. Settings > Queue has a KEEP IN STOCK BY PROFESSION list
(`Auctions:StockProfessions`, `Widgets.CreateNumberBox` with `allowEmpty`);
the Profit tab greys an inherited number and says where it comes from. The
export code carries them as `P<name>:<n>` in its limits section. Tested in
`tools/test_professionstock.lua`.

Cooking was missing from the list (a player's report, 2026-12-05): recipes
read in Forever's Cooking and First Aid windows carry skill lines 2939 and
2942, which `Recipes.SKILL_LINE_PROFESSIONS` did not name, so the index
skipped them. Both lines are in the table now, which also joins them for
the queue's profession groups, Profit and Used In. Tested in
`tools/test_professionstock.lua` and `tools/test_onesettings.lua`.

## Raise Keep in stock when a craft sells out

The owner asked (2026-10-13): when every copy of a craft listed sells
before its listings run out, Keep in stock for that item goes up by 1.
`Logic/SellOut.lua`: a confirmed listing (`Posting:ResolvePending` calls
`SellOut:NotePosted`) opens or joins a window per character and item,
ending when its longest listing would; the poster's next full mailbox
read after that (`Mail:Read` calls `SellOut:MailRead`) settles it: anything
back expired or cancelled since it opened, nothing changes; nothing back
and a sale seen (ledger or heard), `Auctions:SetLimit(item, limit + 1)`,
once a window, with a gold chat line and a sound; no sale seen yet, it
waits. An item with no limit is left alone. Back down (the owner,
2026-10-16, part of the same tick box): every window that comes back
unsold counts (`sellOutUnsold[itemID]`, never rename it), and after
`SellOut.UNSOLD_ROUNDS` (3) in a row the number comes down by 1, never
below where it started (`sellOutRaised[itemID].base`, `own` when that
was the item's own number), and only while it is still the number this
set; a sell out starts the count again. Settings > Queue lists what it
changed under CHANGED WHEN SOLD OUT (`SellOut:Changed`), each with Reset
(`SellOut:Reset`: the item's own number back, or the usual one). "Raise it
when it sells out" on the Queue page (`raiseStockOnSellOut`, off unless
ticked, the owner 2026-10-13). Saved, never renamed: `sellOutWatch[realm][character][itemID]`,
`sellOutRaised[itemID]` (the Profit tab's tooltip on the number) and
`sellOutUnsold[itemID]`.
Tested in `tools/test_sellout.lua`.

## The neutral auction house keeps its own reading

A player found (2026-11-17, a clear bug the owner said fix) that after a
visit to a neutral auction house Keep in stock and Sales thought nothing
was listed, and names showed as "item 12345". The game shows only the
auctions at the house you stand at, and each visit wrote one reading over
the other. Now `Auctions:CurrentHouse()` reads the auctioneer once a visit
(`UnitFactionGroup("npc")`: Alliance or Horde is "home", no side is
"neutral", an auctioneer that can't be read is "home") and
`Auctions:HouseTable(kind)` gives that house's reading: the home house's
stays where it always was (`postedAuctions[realm]`, so old saves read as
home) and the neutral one's is `postedAuctions[realm].neutral`, the same
shape (never rename it). A reading replaces only its own house's.
`GetPostedCount` and `GetListings` add both (each listing carries
`house`); `GetOwnPostedCount`, `GetOwnMinPrice` and `GetAge` read the house
open now. The drawer's other characters list only this house's; the
tracker lists live rows plus your own from the other house. Saved listings
keep the item's `link`, so Still listed and the tracker name an item the
client has not sent yet; the tracker also redraws on
`GET_ITEM_INFO_RECEIVED`. Neutral readings are not sent to a linked
account (its message is unchanged). Tested in
`tools/test_neutralhouse.lua`.

## Your auctions and undercuts

A player asked (2026-10-14, the owner said build it, from a mockup) for an
Auctions switch in the auction house drawer beside Sell and Buy:
`UI/AuctionsView.lua` draws it inside `UI/PostPanel.lua`, and
`Logic/MyAuctions.lua` works it out. It lists the auctions you have up
(`Auctions.live`, kept for the session by `Auctions:ReadOwned` with each
auction's ID; nothing new is saved), then other characters' as last read
(`Auctions:GetListings`, dimmed, never cancellable here). Undercut means
your price for one is above the cheapest listing not yours
(`Prices:GetScanValue(id, "rival")`) from a scan no older than
`MyAuctions.FRESH` (an hour); older says Unknown. Undercut ones come first
with a red edge and a Cancel button; the switch shows their count in red.
`MyAuctions:Cancel` calls `C_AuctionHouse.CancelAuction` straight from a
click, one auction a click (the game wants a click each; never queue or
loop it), refuses at a busy or closed auction house, and is read back:
gone means cancelled ("comes back in the mail"), still up after
`CANCEL_WAIT` means it did not go through. Each row says about what
listing it again costs (`GetCancelCost`, else the remembered deposit) and
warns when that is more than the gap. Cancel next at the foot takes the
one with the most money under. `/bts probe` has a "cancel auctions" line.
Tested in `tools/test_myauctions.lua`.

Places in line (a player asked, the owner said build it from a mockup,
2026-10-20): "Cheapest" says nothing about auctions at your price listed
before yours, which sell first. Every item or commodity search that comes
back for an item you have up (the addon's, the player's own, or **Check
Places** at the foot, `MyAuctions:CheckPlaces`, one item and suffix at a
time at background priority, through each live auction's `itemKey`) is read
once more (`MyAuctions:NoteItemPlaces`, `NoteCommodityPlaces`, called first
in the Scanner's two search handlers): an item auction keeps how many
others at its price and suffix come before it (`MyAuctions.places`), a
commodity how many of others' units share its price (`MyAuctions.more`).
Session only, nothing saved, shown while under `FRESH`. A cheapest row then
ends its line with amber "34 ahead of you", green "First in line" or amber
"480 more at your price"; with others ahead (`row.behind`) it sorts first
among the cheapest, its "Cheapest" is amber and it gets Cancel. Cancel next
stays undercut only. Tested in `tools/test_auctionplaces.lua`.


## Can afford

A player asked, the owner said build it (2026-10-22): the Level Up tab
says when a craft's missing materials cost more than the gold on hand,
and can leave those out. `LevelUp.ToBuy(costDetail)` adds each reagent's
`shortfall` (bags and bank count as owned) times its `unitCost`; each row
carries it as `toBuy`. `LevelUp:ShortNote(row)` gives "You need about X
to buy what's missing. You have Y." in red on the row's hover and the
detail panel. "Can afford" in the toolbar (`levelUpCanAfford`, account
wide, off unless ticked, never rename it) passes `canAfford` to
`GetRanked`, which drops rows the purse (`GetMoney`) can't cover; Learn
Next and Road to 300 are unchanged. `PLAYER_MONEY` redraws the shown
list 0.3 s later. Butler's Cheapest Skill-Up follows the same box. Tested
in `tools/test_canafford.lua`.

## Legacy perks, read only

The owner said build it (2026-10-22): Forever's Legacy is a C_Traits
config (the spell "Legacy System - Create Trait Config"), and Tradeskills
reads what the player spent, never more. `Logic/Legacy.lua` finds the
config a slice a frame, 10 s after login and again after a trait event
(trait system IDs, then tree IDs; class talents never count; a config
named Legacy or holding a node in `NODE_RANGES`: 110284 to 110319 and
113506 to 113513, trees 1187 to 1189 in the Forever client's game tables,
2026-10-28), and reads each node's rank through
`C_Traits.GetNodeInfo`, every call in a pcall. It never buys a rank,
commits a config or suggests a build (the owner). Master Chef (found by its English name, or
`MASTER_CHEF_NODE` once a probe shows its ID) raises a cooking recipe's
yield in `Cost:GetCraftCost` by up to `MASTER_CHEF_MOST` (50% at its last
rank), only for a recipe the character playing knows, so the Profit tab
follows it. Bartering (2026-11-26, the owner said yes): 5% off a rank,
2 ranks, the gold price at every vendor (spell 1225459, found by spell ID
or name; its node is not pinned). `Vendor:GetUnitPrice` takes today's
discount off the shipped prices; a price seen at a merchant keeps the
discount it was seen with as `off` (never rename) and is moved to today's,
so it is never cut twice. A price seen before `off`, or before the perks
are read (`Legacy:Known`), is left as seen. Shipped recipe prices on
vendors follow it too (`RecipeBook:GetRecipePrice`). Vendor payouts do
not change. `Legacy:CheckDiscount` throws the cost index away when the
discount changes. Tested in `tools/test_bartering.lua`. Nothing read,
nothing changes. Nothing is saved and no
player words are new. `/bts probe` has "legacy" lines (the config, points
left, each node's rank, Master Chef's yield, currencies 3485 and 3499).
Since 2026-11-10 it also lists each perk's own words, read without
points: "legacy perk <node>" (name, spell, entry, rank), its tooltip at
rank 1, 2 and the last rank (`Legacy:PerkLines`, `RankText` through
`C_TooltipInfo.GetTraitEntry`) and its spell's text (`SpellText`); any of
the 21 perks in `PERK_SPELLS` no node showed is read by spell ID
("legacy spell <id>"). Typed only, never shown to players.
Tested in `tools/test_legacy.lua`.

Perks in the numbers (the owner said build it, 2026-11-10, after the
probe): only ranks the player spent count; none spent, every number is as
before. `Legacy.PERKS` names each perk by spell ID (Master Chef 1225457,
Working Overtime 1225451, Performance Bonus 1225456), the node the probe
showed (110289, 110290, 110292) and the English name, and
`Legacy:PerkNode(key)` finds it in that order, so every language works.
`Legacy:Rank(key)` gives the spent rank and the most, kept until a trait
event (`Legacy:Forget`). Working Overtime is `SkillUpBonus()` (4% a rank,
20% at 5), added in `RoadPlan.Chance` between yellow and grey only
(`RoadPlan.Overtime`, capped at 1; orange stays sure and grey stays 0).
Performance Bonus is `FavorBonus()` (5% a rank of double favor, 15% at
3): `MerchantsFavor:GetRows` keeps `favor` as shown and adds `expected =
favor * (1 + bonus)`, which cost per favor and `GetPlan`'s crates use.
Master Chef's yield now reads `Rank` too. `/bts probe` adds "legacy skill
up" and "legacy favor". No new player words. Tested in
`tools/test_legacy.lua`, `tools/test_roadto300.lua` and
`tools/test_merchantsfavor.lua`.

Master Chef left out (a player's report, 2026-12-10): Profit: Vendor read
a 5 rank cook as none. `Legacy:Node` now takes the most of
`ranksPurchased`, `currentRank` and `activeRank` (0 is a number, so the
first one read hid the others), and `Legacy:Rank` reads a 0 again after
`RECHECK_NONE` (30 s), since ranks can arrive after the config with no
trait event. Ranks found are kept until a trait event. A new cooking yield
(`CheckYield`, also at search end and on `Changed`) drops the cost index
and redraws the tab over frames; a late Bartering rank runs
`CheckDiscount`. The probe's "legacy cooking" line shows the three raw
fields. The real cause is not proven in game. Tested in
`tools/test_masterchef.lua` (whole addon).
SELLS read as an old price (two reports, 2026-12-19): with Master Chef at 5
ranks SELLS is 1.5 times the auction price, since COST, SELLS and PROFIT are
for one craft. The row's hover and the price's hover now both say "Each craft
makes 1.5." (`Profit.YieldText`; "%d" had cut it to 1). The other report's
old costs came from Prefer TSM Prices, which was on: TSM's DBMinBuyout, a day
old, stood in for a scan made minutes before. That switch now waits an hour.
"Count Master Chef:" (Settings, Pricing, What Counts as Profit; a player's
ask, 2026-12-28): `countMasterChef`, on by default, never rename. Off,
`Legacy:CookingYield` answers 1, the one place the perk enters any number.
The switch and Set Default run `CheckYield`, which redraws what shows a
cooking craft: the open tab, tooltips, the profession window's values and
card, the craft pane and the Sell list. The perk's name and "Legacy perk" in each language
are the game's own words. Leaving out the Iron Oven alone was turned down.

## Rested cap with Well Rested

A Discord report, the owner said build it (2026-11-30, mockup
`Docs/mockups/ts-rested-cap.png` in the project files). The Well Rested
legacy perk (spell 1225478, 5 ranks) raises the rested cap 4% a rank and
makes rest build 4% a rank faster, so the cap is 150% of a level up to
180% at rank 5. `Legacy.PERKS.wellRested`, read by `Legacy:WellRested()`,
which is nil until the Legacy tree is found, so a rank never read is not
taken for 0. `CharacterNotes:Note` saves it on the character's record as
`wellRested` (never rename; it goes with the identity in
`Logic/AccountLink.lua`); Legacy calls `CharacterNotes:NoteSoon()` once
the tree is found and on trait events. `CharacterNotes.RestCap(record)`
and the third return of `Rested()` give the character's own cap, nil
with no rank saved. The Characters tab's Rested column always shows the
number and adds "Full" in gold at that cap; with no rank saved it never
says Full. The bar fills to the cap. The row's hover adds "Rested Cap:"
and "Well Rested:" ("3 of 5"). Tested in `tools/test_characternotes.lua`
and `tools/test_uifit.lua`.

## Learn next

The owner said build it (2026-10-12), from a mockup he picked
(`mockups/tradeskills-learn-next-mockup.png` in the project files, Show
the way buttons in one column). The Level Up tab's own list goes on past
what the character knows: under a LEARN NEXT heading, the recipes they
have not learned that a trainer or vendor teaches and that raise the skill
now, cheapest way up first, then any a few points out of reach
(`LearnNext.REACH`), greyed, "At 120". `Logic/LearnNext.lua` builds the
rows (`GetRows`, `Place` picks a trainer or vendor of the player's side
that teaches that far, the zone they are in first, then a city);
`UI/Tab_LevelUp.lua` adds the LEARN, WHERE and Show the way columns (shown
only while "Learn next" is ticked, `levelUpLearnNext`, on unless unticked,
never rename it) and a detail pane with Show the way and Queue materials
(enough to craft until it turns yellow, `Queue:EnsureBuy`). Show the way
(`LearnNext:ShowTheWay`, also a right-click on the row) puts the game's
own map pin on them, or hands TomTom the place when it is installed
(`Logic/Waypoints.lua`, Equipment's trimmed to the pin), and says where in
chat; `/bts probe` has a "show the way" line.

`Data/LearnSpots.lua` is generated by `tools/make_learn_spots.py`, never
by hand: Forever's own skill to learn, yellow and grey for each recipe
(the client tables give yellow and grey; the skill to learn is Classic's
moved as much as the yellow moved), the trainers of each profession with
the highest skill they teach, and the spots of the vendors
`Data/RecipeBook.lua` names. `RecipeBook:GetAll` lays those skills over
the book (keeping Classic's as `classicSkill`); players' reports and a
recipe item's tooltip still win. Tested in `tools/test_learnnext.lua`.

Mulgore's spots (2026-11-17, Show the way sent players to Tepa and other
Thunder Bluff trainers just north of the city, reported twice): Forever's
Mulgore map covers more ground than the one Classic's numbers were measured
on, so a Classic spot read on it landed north of the NPC. Every other zone
the game showed vendors in matched. `make_learn_spots.py` and
`make_vendor_spots.py` call `forever_spot` (`tools/classic_maps.py`) on every
spot they write, which moves Mulgore's onto Forever's map. `LearnNext`'s Thunder Bluff box is the city's own map
on Forever's Mulgore (x 31 to 49, y 27 to 45). Thunder Bluff's spots seen in
game (`Data/ForeverVendorSpots.lua`, map 1456) were right and still win.
Tested in `tools/test_bluffspots.lua`.

### Hide Bind on Pickup (2026-12-05)

A Discord ask; the owner said build it from a mockup. "Hide Bind on
Pickup:" (`levelUpHideBound`, off, never rename) sits on the LEARN NEXT
line left of Have Skill and on Profit > Recipes to Learn beside its Have
Skill; both read and write the one key. `LearnNext.Filter{ hideBound }`
leaves out a row when `LearnNext.MakesBound(row)` (its `outputItemID`, or
its record's, is `Util.IsBoundOnPickup == true`); an item the client can't
tell yet stays. Show All turns it off. Road to 300 and the known crafts
don't change. Tested in `tools/test_learnfilters.lua` and
`tools/test_recipebookview.lua`.

### Have Skill and Learn From (2026-11-17)

The owner said build it, all choices, from a mockup. Both sit on the
LEARN NEXT line itself (`MakeHeadingFilters` in `UI/Tab_LevelUp.lua`, made
the first time a list row is that line), not the toolbar. "Have Skill"
(`levelUpHaveSkill`, off) leaves out the rows out of reach (`row.locked`).
"Learn From:" (`levelUpLearnFrom`, never rename either) is one of
`LearnNext.LEARN_FROM`: `trainerVendor` (the default, the list as before),
`trainer`, `vendor`, `drop`, `quest`, `any`, each with its count on the
menu (`option.note`, a dim right-hand word any dropdown in `UI/Widgets.lua`
can carry). The tab builds the rows once with `GetRows{ anyWay = true }`
and keeps them (`state.learnBuilt`); the filters run `LearnNext.Filter` on
those (`Refresh(true)`), so ticking reads nothing again. Every way a recipe
is got is on `place.ways` (a recipe a trainer and a vendor both teach
matches either); drop and quest come from `RecipeBook:LearnWays`, the same
reading as `LearnFrom`. A drop or quest recipe with no trainer or vendor
gets `place.kind = "drop"` or `"quest"`, its recipe item's lowest auction
price (else "--"), no Show the Way (`LearnNext.CanShowWay`), the recipe
book's lines on its hover, and shift-click searches its recipe item. When
the filters leave nothing the line stays, with a `learnEmpty` row and Show
All (`ResetLearnFilters`). Butler and Road to 300 don't read these.
Tested in `tools/test_learnnext.lua` and `tools/test_learnfilters.lua`.

## Show the way across zones and the sea

The owner said build it (2026-10-21, from a mockup) in every addon: with
"Guide Me:" ticked on the Look page (`arrowRoute`, account wide, on
unless unticked, never rename it), the arrow below leads to a trainer or
vendor in another zone or across the sea step by step (flights this
character knows, the boats and zeppelins of its side, its Hearthstone,
walks through the zones between). Without the arrow (no map for the
place) Learn next's Show the way lists the steps in chat and pins the
first stop (`LearnNext.Guide`, `Travel:Guide`). `Logic/Travel.lua`,
`Data/Travel.lua`, `Data/TravelZones.lua`, `UI/TravelCard.lua`,
`UI/TravelMap.lua`, `Media/Frame/TravelDot.tga` and the two
`tools/make_travel*.py` are Farmer's, the same in every addon (a fix to
one belongs in all; Farmer's `CLAUDE.md` has the details). It reads the
flights, crossings and Hearthstone spot the other addons saved. Tested in
`tools/test_learnnext.lua`.

## The arrow

The owner asked (2026-10-22) for Tradeskills and Butler to guide as the
other addons do: the arrow when they point at an NPC or a place, and the
same TomTom choice. `Logic/WayArrow.lua` and `UI/WayArrow.lua` are the
house dial (Farmer's `Logic/Arrow.lua` and `UI/Arrow.lua`, by way of
Butler's copy; `tools/make_arrow_art.py` draws the same `Media/Arrow/*.tga`),
with `ns.TravelHost` at the end of `Logic/WayArrow.lua`. `WayArrow:AimAt
(place, title)` (place `{ zone or mapID, x, y }`, 0 to 100; false when no
map is found) is called first by Learn next's Show the way
(`LearnNext:ShowTheWay`) and a vendor pin's click (`VendorPins:ShowTheWay`),
which print "The arrow shows the way to NAME (WHAT)."; the old pin is the
fallback. The arrow shows only while a place is set
(`charDb.wayArrowPlace`, per character; its spot `wayArrowX`/`wayArrowY`,
account wide), and goes with its close gem or when a trainer or vendor
window opens on arrival (`WayArrow:Reached`). The dial takes no clicks and shows no hover text (the owner,
2026-10-23): drag moves it and the red gem closes it. It joins the one-arrow rule
(`_G.BlackthornesArrows`, as "Tradeskills"). `Logic/TomTom.lua` is the
shared TomTom file: "Use TomTom:" on the Look page (`useTomTom`, account
wide, on unless unticked, never rename it) hands TomTom the place
instead. Never rename `wayArrowPlace`, `wayArrowX` or `wayArrowY`. Tested
in `tools/test_learnnext.lua`.

The slim pill (the owner picked "A. Slim Pill" 2026-11-25 from
`Docs/mockups/arrow-redesign/index.html` in the project files, in place of
the dial above, in all five addons): one thin dark glass pill, 26 tall at
100% Arrow Size and 140 to 300 wide by its words (taller only when a long
name wraps), a gold hairline edge, a round dark well at the left end, the
red close gem inside the right end. The name on top in gilt, the distance
under it in white; the place and note lines are gone. The chevron is flat,
so it turns with SetRotation in 180 steps (`ArrowUI.FrameFor`, `TURNS`),
touched only on a new step. There: a green check in the well, the edge and
rim green, "You're there". Can't point (a boat, a Hearthstone, far away):
a gold dot that pulses on Full only, and the second line says "Step N of
M" (`ArrowUI.StepText`) on a trip. `make_arrow_art.py` now draws
`Pill`/`PillEdge` (white, three slices), `Well`, `WellEdge` (white),
`Chevron`, `ChevronGlow` (white), `Dot` (white) and `Check`; Ring, Blade
and BladeGlow are gone, and the step box's small dial (`UI/TravelCard.lua`)
uses the same Well, Chevron and Dot. `ArrowUI.dial` is the pill itself, so
the step box hangs under it. No clicks, no hover card, as before. The
build code is the same in all five arrow files apart from names.

Our own map marker (a German player found nothing at the Crossroads; the
owner said do all six fixes, 2026-10-29, in every addon): Forever turns
the game's map pin down, so Show the way (`LearnNext:ShowTheWay`,
`VendorPins:ShowTheWay`) always lays our own gold marker on the place
(`Waypoints:Mark`, `UI/SpotMarker.lua`, the same file in Pets,
Tradeskills, Butler and Farmer; Equipment's `MapPins:Spotlight` is the
same look, a fix to one belongs in all): a gold ring with the name under
it, two waves for `WAVE_FOR` seconds then a breathing glow (Effects
Subtle a still glow, Off still). With the game's pin it goes with the
pin; without one it goes when you stand within `WayArrow.ARRIVED` of it.
"Can't pin" is said only when no marker could be laid either.
`Waypoints.ZONE_MAPS` has Forever's own zones (Mount Hyjal, Zephras
Isle, Riverglades, Shen'dralas), the same in Equipment and Pets. Tested
in `tools/test_spotmarker.lua`, `tools/test_learnnext.lua` and
`tools/test_vendorpins.lua`.

Arrow Size (the owner, 2026-10-26, in every addon with an arrow): "Arrow
Size:" under "Guide Me:" picks 50%, 75% or 100% for the whole dial,
plate and words (`ArrowUI.SIZES`, `Scale`, `Size`, `SetSize`;
`wayArrowSize`, account wide, nil for 100, never rename it). The saved
spot is kept in the screen's own units (stored times the scale), so a new
size keeps the arrow where it was. No hover. Tested in
`tools/test_arrowsize.lua`. A fix belongs in all five.

The dial rests while you stand still (the owner saw memory climb while idle
in town, 2026-11-23). Each read of the dial makes new tables, 33 a second.
While `IsPlayerMoving()` says no, `GetPlayerFacing()` is the same as at the
last read and that read changed nothing on the dial (`ArrowUI:Quiet`,
`settled`, `aimFrame` for a swing still under way), it is read only every
`REST_STEP` (0.5 s). A client that won't say keeps up every step. In
Farmer's `UI/Arrow.lua`, Equipment's `UI/QuestArrow.lua`, Pets'
`UI/BeastArrow.lua` and Tradeskills' `UI/WayArrow.lua`; a fix to one
belongs in all four. Strings cost nothing here: Lua 5.1 keeps one copy of
each, so text that comes out the same each tick makes no garbage.

## Road to 300

The owner said build it (2026-10-20, from a mockup whose words he
approved): the Level Up tab's switch reads Next Point (the tab's own
list), Road to 300 and Learn Next (the recipes to learn;
`RecipeBookView.WithSwitch` takes `learnText`). `Logic/RoadPlan.lua` lays
out the whole way to 300 for one profession: from the skill now, each
stretch takes the recipe cheapest a point, known or taught by a trainer
or vendor of the player's side (`RoadPlan:Candidates`, `LearnNext:Place`);
a step is one recipe in one colour, "every craft" while orange, "most
crafts" while yellow, its crafts 1 over the chance (`RoadPlan.Chance`: 1
below yellow, (grey - skill) / (grey - yellow) up to grey). Trainer steps
sit at Classic's ranks (`RoadPlan.RANKS`: Journeyman at 50 to 150 and
level 10, Expert at 125 to 225 and level 20, Artisan at 200 to 300 and
level 35), with "You're level N." while the level is short
(`LearnNext:TrainerFor` names the nearest trainer). What the bags, then
the bank, then the other characters this one can mail hold (their saved
bags, bank and, unless `countMailAsStock` is off, mail; each once by
`Characters:Same`, never the one playing or `linkedFrom`;
`RoadPlan.AltsHold`, 2026-10-31) comes off once across the steps, a
step they cover saying "You have enough for this step.", and the footer says how
much ("To 300:", "What you own already takes off X."). Steps below the
skill are done and sit at the foot of the list (`RoadPlan.Shown`; "Step N
of M", the meter and Queue All keep the plan's order). Queue Step queues a known recipe's crafts
(`Queue:Ensure`) or puts a recipe still to learn's materials on the list
to buy (`Queue:EnsureBuy`); Queue All does every step left; Show the Way
is `LearnNext:ShowTheWay`. A recipe still to buy says "You don't know this
recipe yet. Buy it from a vendor in ZONE." (the trainer's wording stays).
Its Queue Step lines keep how many crafts they were for (`forCrafts` on
the `queueBuys` line, never rename it), and once the character learns the
recipe (`Recipes:Harvest` adds it) `Queue:QueueLearned` queues those crafts
and takes the lines off, so nothing is bought twice; Learn next's lines,
which carry no crafts, are left alone (the owner said yes 2026-10-26). `UI/RoadView.lua` draws it (a profession
picker, the heading with the skill, "Step N of M" and a meter, dark glass
rows, the step to do now `glassActive`). The plan is worked out only
while the view shows, its prices a few recipes a frame
(`RoadPlan.BUDGET`), and kept until its key moves (skill, cap, level,
recipes, `Inventory.changes`, `Prices.scanCount`, `Queue.version`).
Nothing new is saved beyond Pick By. Cooking and First Aid go to 300
(the owner said build it, 2026-11-08, from a mockup whose words he
approved): Expert comes from a book (`how = { kind = "book", item, title,
sellers = { A, H } }`) and Artisan from a quest chain (`how = { kind =
"quest", chain = { A = {...}, H = {...} } }`, the last quest's giver
teaches), on their `RoadPlan.RANKS` rows from the Forever client's game
tables. `RoadPlan.HowNow` picks the player's side, walks the chain past
quests done (`C_QuestLog.IsQuestFlaggedCompleted`), names them by the
game's title and lays a seen spot (`VendorPins:SeenAt`) over the data's;
Show the Way follows it. The step says "Learn Expert NAME" or "Learn
Artisan NAME", "Buy BOOK from NAME in ZONE.", "Start with the quest QUEST
from NAME in ZONE." then "It leads to NAME in ZONE, who teaches you.", and
on the last quest "Do the quest QUEST for NAME in ZONE. Then they teach
you."; the Artisan step shows no price. Tested in
`tools/test_roadto300.lua`. "Pick By:" on the road's bar (the owner said build it, 2026-10-27, from a
mockup whose words he approved) picks Lowest Cost (the default, as before)
or Real Cost: each stretch's recipe is then chosen by what it costs less
what selling a craft brings back (`LevelUp:GetReturns`' best, kept on
`price.back`), and the footer adds "Selling what you make brings back
about X." (`plan.back`, `RoadView.FootText`). "To 300:" still counts the
gold spent. `roadPickBy` ("lowest" or "real", account wide, never rename
it; `RoadPlan.PickBy`) is part of the plan's key.
Tested in `tools/test_roadto300.lua`.
By real cost a craft never counts for less than `RoadPlan.REAL_FLOOR`
(a fifth) of its materials (2026-11-11, a player's report: a craft that
sold for more than it cost had a cost below 0, which looked cheaper a
point the lower its chance fell, so the road stayed on it to grey, 144
yellow crafts for 20 points). The step's own gold figure is unchanged.
With Charge for Own Materials off (`valueOwnedMaterials = false`), what
the character owns (bags, bank, alts) is free when the road picks
(2026-11-19, a player's report: it never cured the Medium Hide in their
bags, though Cured Medium Hide was orange and cost only salt). It is used
up as the road walks (`Spare`, `UseUp` in `RoadPlan:Plan`), so the road
moves on once it runs out; owned materials still count
`RoadPlan.OWNED_SHARE` (1%) so a likelier point wins a tie. The setting is
part of the plan's key; `opts.valueOwned` overrides it in tests.
The drop-down lists them (the owner found only Enchanting and Tailoring,
2026-11-08): `RoadPlan:Professions` takes a line `ClassicLine` does not
know by its English name (`Recipes.EnglishProfessionName`, so a second
Forever ID for Cooking or First Aid still lands on 185 or 129), and adds
learned ones from the Professions book (`GetProfessions`,
`GetProfessionInfo`, in a pcall) when the trade skill lines leave them out.


Cooking and First Aid (a player's report via the owner, 2026-11-08: the
road was all Basic Campfire and stopped at 75): a Classic recipe that
Forever remade under the same name in the same line (Basic Campfire,
grey at 5 on Forever) is left out of `RoadPlan:Candidates`, and
`RoadPlan.Price` values a material nobody lists or sells (raw meat,
clams) at what a vendor pays for it (`RoadPlan.SellValue`,
`Util.GetVendorSellPrice`); only a material with neither leaves the
recipe off the road. Tested in `tools/test_roadto300.lua`.

Skip This Recipe (a player asked, the owner said build it, 2026-11-12:
a vendor's limited recipe was sold out): a right-click on a craft step
not done (`RoadView.StepMenu`, through the list's `menu`) offers Queue
Step, Show the Way and Skip This Recipe. `RoadPlan:Skip` keeps it in
`roadSkipped[recipeID] = name` (account wide, never rename it; only the
road reads it), `RoadPlan:Candidates` leaves it out and
`RoadPlan.skipVersion` (in `Key`) works the road out again with the
next cheapest. The footer says "1 recipe skipped." (`RoadView.FootText`,
`SkippedText`) with a Show All button left of Queue All
(`RoadView:PlaceShowAll`, `RoadPlan:ShowAllOn(line)`), for the profession
shown only. Tested in `tools/test_roadto300.lua` and
`tools/test_roadviewfit.lua`.

Green steps (a player's report, 2026-11-18: the road called Rough
Dynamite, yellow 30 and grey 60 on Forever, a yellow step while the
game's window showed it green). Green starts halfway from yellow to grey
(`RoadPlan.Edges`, `RoadPlan.Band`, as `LearnNext.Tier`); a step ends
where yellow turns green, carries `tier` ("optimal", "medium", "easy"),
is drawn in that colour and a green one's chip says "some crafts". `Best`
takes a green craft only when no orange or yellow one is there, even if
cheaper a point. A known recipe's colour the game's window showed
(`SkillUp:GetForRecipe`, tier and skill) wins over the book: when they
disagree `RoadPlan.Agree` moves yellow, green and grey together by as
much as it takes, as a copy reading through to the record. Tested in
`tools/test_roadto300.lua`.

Trainers inside a dungeon (2026-11-16, the owner's screenshot: "Train Artisan
Enchanting" named no trainer and had no Show the Way). `Data/LearnSpots.lua`
drops any trainer with no outdoor spot, and Classic's only Artisan
Enchanting trainer is Annora inside Uldaman. `LearnNext.INSIDE_TRAINERS`
(hand kept, `{ name, zone outside, x, y, faction, top, dungeon }`) is read
only when no outdoor trainer of your side teaches the rank, by
`LearnNext:TrainerFor` and `LearnNext:Place`. The place carries `inside`:
the words name the dungeon ("Enchanting trainer in Uldaman"), the pin and
arrow go to the door in the Badlands (44.4, 12.2).
`tools/test_learnnext.lua` now checks every profession's 300 trainer too.

The whole road's shopping up front (a player's report, 2026-11-17:
Alchemy's road listed each step's herbs and vials on that step
only, so they gathered and bought for step one and went back out for each
step after). `RoadPlan.Shopping` adds up every material of the steps left
(`plan.shopping`, what you own coming off once as on the steps, `vendor`
when `Vendor:KeepsInStock`; `plan.shopCost` is what is left to buy), and
`RoadPlan.Listed` puts it first in the list as a `kind = "shop"` row, "Get
everything before you start", one `NeedText` line a material and "A vendor
sells X. Buy them all in one stop.", while two or more craft steps are left.
Queue Step (with the plan) also lists the vendor-stocked materials of every
step after it that is not already queued (`RoadPlan.VendorAfter`) through
`Queue:SetRoadBuys(line, counts, name)`: queue buy lines with `forRoad` (the
skill line) and `forRoadName` (never rename either), set to exactly those
counts, so the next Queue Step moves them on and nothing is counted twice;
Queue All clears them. Herbs and other gathered materials are not listed
to buy (the shop row tells you how many to gather). Every crafting road
gets this, not only Alchemy; fishing does not. Tested in
`tools/test_roadto300.lua` and `tools/test_queuebuys.lua`.

The shop row is gone (the owner, 2026-11-19; each step lists what it needs and has Queue Step).
`RoadPlan.Shopping`, `plan.shopping`, `plan.shopCost` and the `kind =
"shop"` row were taken out, with their two locale lines; the list
is `RoadPlan.Shown`'s. The paragraph above is kept as history.

Queue Step queues only its own step (the owner, 2026-11-18: one click
queued the whole road). The `RoadPlan.VendorAfter` part above put every
later step's vendor materials on the list with each Queue Step, which read
as the whole road queued; it is gone. Queue Step (with the plan) now calls
`Queue:SetRoadBuys(line, {})`, so `forRoad` lines an older build left come
off. Queue All is the only button for the whole road; the shop row still
adds up every material. Tested in `tools/test_roadto300.lua`.

Rank trainers by name (2026-11-18, players on Discord): a trainer's number
in `Data/LearnSpots.lua` is the highest recipe it teaches, which also counts
specialty trainers who teach no rank (Brumn Winterhoof, an Elemental
Leatherworking trainer in Arathi, was offered for Expert Leatherworking and
Cured Thick Hide; Josephine Lister, a Shadoweave trainer in Undercity, for
Artisan Tailoring). `LearnNext.RANK_TRAINERS[line][cap]` names who teaches
each rank, checked against Forever's trainer lists, and `TrainerFor` uses it
first (falling back to the highest recipe when it names no one the data has).
`LearnNext.SPECIALISTS[line][name]` (a name pattern, or false) keeps specialty
trainers out of `Place` unless the recipe is theirs or no plain trainer of
the side teaches that high. `LearnNext.TOWNS` names Daryl Stack and Serge
Hinott for Tarren Mill in words (their spots stay on the Alterac Mountains
map). Sources agree Expert is 125 (level 20) and Artisan 200 (level 35); a
player said Expert Leatherworking needed 150, most likely because the
Arathi trainer was the wrong one. Tested in `tools/test_learnnext.lua`.

The road stays on what it queued (a player's report, 2026-12-25: after
Queue To 300 and the shopping, a price moved and the road asked for other
recipes). Queue Step and Queue To keep the stretch of skill each craft is
for on its queue entry, or on its `queueBuys` lines while the recipe is
still to learn: `roadSpans` = `{ { by (GUID), line, pick, from, to } }`
(never rename it). `RoadPlan:Plan` takes them as `opts.kept`
(`RoadPlan.Kept`, `Queue:RoadKept`) and stays on each craft over its
stretch while crafts are left, whatever prices do; past that the cheapest
wins as before. Taking the craft off the queue lets it go. So does Skip
This Recipe, and a Pick By other than the one it was queued with. Queue To
starts its stretches afresh (`Queue:ForgetRoad`). `Queue:QueueLearned`
hands them from the buy lines to the queued craft. An alt's road
(`AltLevelUp`) reads that alt's. Crafts queued before this carry no
stretch until Queue To is pressed again. Tested in
`tools/test_roadkeeps.lua`.

### Trainer recipes from the trainer's window (2026-11-19)

A player's report: Road to 300 never offered Forever's new trainer recipes
(First Aid's Lesser Healing Potion, Simple Poultice and the like), since the
book had no trainer price for any recipe Forever added (`Data/ForeverRecipes.lua`
rows carry no `t`). The owner chose "Learn from trainer visits".
`Logic/TrainerRecipes.lua` reads a profession trainer's lines on
`TRAINER_SHOW` (hidden ones with the filter flipped and put back, as the
Wishlist does), matched by the tooltip's spell ID, else the one recipe with
that name, and keeps `trainerRecipes[recipeID] = { cost, skill, at }` account
wide (never rename it). `RecipeBook:GetAll` lays them over the book: the
trainer's price becomes `trainerCost` and its skill `skill` (the game's own;
Lesser Healing Potion is 55 at the trainer, 85 in the client table, which
is its yellow). The road and Learn Next then send the player to that
profession's trainers. The shipped `Data/ForeverTrainerRecipes.lua`
(`tools/forever_trainer_recipes.py <save>`, part of each fold-in) fills in
for characters who never visited; a character's own visit wins. First rows
(six First Aid lines) came from a player's trainer screenshot. Prices are
set by the server, so no site lists Forever's (checked 2026-11-19); the
fold-in is the only source. RoadPlan's key carries `TrainerRecipes.version`.
Tested in `tools/test_trainerrecipes.lua`.

No recipes that need reputation (a player's report, the owner said so,
2026-11-19): the road sent a player to a Redridge vendor for a pattern their
standing was too low to buy, after they had bought its materials.
`RoadPlan:Candidates` leaves off a recipe only a vendor teaches while
`RoadPlan.NeedsStanding(itemID)` is not false: the need comes off the recipe
item's tooltip (`ItemNeeds`, the "Requires %s - %s" line through
`Vendor.RequiresPattern`) or a vendor's offer (`VendorPins:RecipeSellers`'
`faction`, `standing`); the character's standing from `C_Reputation` or
`GetFactionInfo` by name (`PlayerStanding`, `StandingRank` by the game's
`FACTION_STANDING_LABEL` words), else the line's red colour, else off. An
item the client hasn't loaded is asked for and left off until
`GET_ITEM_INFO_RECEIVED`; `standingVersion` is in the plan's key and moves
then, and on `UPDATE_FACTION` once a need was seen (no redraw on that
one, since every kill can raise a standing). Known recipes and trainer
steps are untouched; Learn Next still lists them. Nothing saved. Tested in
`tools/test_roadto300.lua`.

Specialties (players' reports, the owner said build it from a mockup and
approved its words, 2026-11-25): a recipe that needs a specialty the
character playing doesn't have is left off Road to 300
(`RoadPlan:Candidates`) and Learn Next (`LearnNext:GetRows`). A known
recipe stays. `LearnNext.SPECIALTIES` lists the ten (Armorsmith,
Weaponsmith, the three master smiths, which count as Weaponsmith too, the
three leatherworking ones, Gnomish and Goblin); `LearnNext.HasSpecialty`
reads the game, never saved, and a client that won't say means none.
`LearnNext.NeedsSpecialty` takes the specialists' own trainer recipes
(`WEAPON_CRAFTS`, `ARMOR_CRAFTS`), the trainer line's `needs` in
`trainerRecipes` (`TrainerRecipes.SpecialtyReq`; never rename it), and the
recipe item's tooltip (`RoadPlan.ItemSpecialty`, read with its standing).
`SPELLS_CHANGED` bumps `LearnNext.specialtyVersion` (in the road's key)
only when a specialty changed. With none yet and something left off, the
road shows "Recipes for a specialty stay off until you learn one." under
its header (`RoadPlan.SpecialtyNote`, `RoadView:PlaceNote`). The probe's
"specialties" line shows what the game says. Tested in
`tools/test_roadto300.lua` and `tools/test_trainerrecipes.lua`.

Specialist trainers and Butler (a player's report, the owner asked,
2026-12-02): Butler's gold goal sent a leatherworker without Elemental to
Brumn Winterhoof for a pattern. `LearnNext.SPECIALIST_OF` names the
specialty each specialist trainer teaches (the six leatherworking ones,
the four engineering ones, and the smiths in `SPECIALISTS[164]`);
`LearnNext:Place` never picks one whose specialty the character playing
lacks, so a recipe only they teach has no place. `Butler:LearnCost` (the
gold goal) leaves out `WrongSpecialty` recipes and recipes with no place,
and its key carries `specialtyVersion`. `WhereFor` and `ShowTheWayFor`
refuse a `WrongSpecialty` recipe. Each character's specialties are kept
on its record as `specialties = { [key] = true }` (GUID records only,
written when they change; never rename it), so `AltLevelUp:CanLearn`
(Butler's "Mail Recipes to Who Can Learn Them:" and "Can Learn:") offers
a recipe that needs one only to an alt seen with it
(`AltLevelUp.HasSpecialty`; a master smith counts as Weaponsmith), and
`PlayingCouldLearn` keeps it here only with it. An alt not played since
has none. Butler needed no change. Tested in `tools/test_learnnext.lua`
and `tools/test_altlevelup.lua`.

Cooldown crafts (a player's report, the owner said leave them off,
2026-11-25): Tailoring's road asked for about 40 Mooncloth, one every 4
days. A craft with a cooldown (`Cooldowns:HasCooldown`: Classic's
transmutes and Mooncloth in `Cooldowns.KNOWN`, plus any craft a character
was seen waiting on) is never a road step (`RoadPlan.OnCooldown` in
`RoadPlan:Candidates`), known or not; the road takes the next best recipe
at each step. Not counted as skipped and no note on the road. The Profit,
Queue and Level Up tabs still show them. `Cooldowns.seenVersion` (in the
road's key) moves only when a craft is first seen waiting. Tested in
`tools/test_roadto300.lua`.

Road choices (players' asks, the owner said build them from the 2026-11-26
improvement mockups, `ts-improve-5-road-choices`, which covers its words):
- **Stop At: 150 / 225 / 300** on the road's bar (`RoadPlan.StopAt`,
  `RoadPlan.STOPS`; `roadStopAt` account wide, 300 unless picked, never
  rename it; in the plan's key). The road walks to `RoadPlan.StopFor(skill,
  stop)`: a stop the skill has passed goes on to the next, and that button
  shows grey. A rank the road to the stop doesn't need (Expert on the way
  to 150) is left out, and the step isn't split at it. `plan.stop`,
  `plan.crafts`. The footer reads "To %d: %d crafts, about %s" and the
  button "Queue To %d" (`RoadView.TotalText`); it still runs
  `RoadPlan:QueueAll`, whose steps add up per recipe by `queueCrafts`
  (tested: two steps of one recipe either side of a trainer queue the sum).
  Fishing keeps "To 300:" and shows no stops.
- **Pick By** adds Fewest Materials (`fewest`: materials a point, the gold
  only breaking a tie, `RoadPlan.FEWEST_TIE`) and No Auction House (`noah`:
  a recipe whose every material a vendor sells, the character makes
  (`Cost:FindRecipeForItem`) or a disenchant gives (`Disenchant.MATERIALS`),
  `RoadPlan.WithoutAuction`, `OffAuction`, kept on `price.offAuction`; then
  ranked by cost). Same `roadPickBy` key.
- **Skip** button on each craft step still to do (`RoadView.PlaceSkip`,
  left of Show the Way and Queue Step; the right-click Skip This Recipe
  stays). Skips are per character since: `roadSkippedBy[GUID][recipeID] =
  name` (never rename it); a GUID the client won't read writes nothing.
  Old account wide `roadSkipped` entries still count for every character.
  Under the road "Skipped: %s." names them, with Bring Back (was Show All;
  `RoadPlan:ShowAllOn`, `RoadPlan:BringBack(recipeID)` clears both). The
  plan's key carries the GUID.
Defaults read as before. The standing rules hold: no reputation or
specialty recipes, no cooldown crafts, no "Get everything" row. Tested in
`tools/test_roadto300.lua` and `tools/test_roadviewfit.lua`.

### Road logic, 2026-12-01 (the owner said build it)

- **Quest recipes.** `RoadPlan.QUEST_RECIPES[recipeID] = { level, quest,
  hand }` and `RoadPlan.QuestHow` give a recipe no trainer or vendor has a
  quest chain like the Cooking and First Aid Artisan ranks.
  `RoadPlan.QuestPlace` makes it a learning place (`kind = "quest"`, the
  quest to do now via `HowNow`, `price` = the hand-in at auction value).
  Candidates use it only when `LearnNext:Place` finds nothing. A craft step
  learned so is `locked` with the quest's `level` while the character is
  under it. First case: Imperial Plate Belt, Bracers, Boots and Leggings
  from Derotain Mudsipper, Tanaris (quests 7652 first, then 7653, 7655,
  7654, 7658, all in the build 71139 tables; Thorium Bars 20, 20, 40, 60).
  His spot is Classic's guess (51.6, 28.7) until VendorPins sees him.
  Blacksmithing now reaches 300 without a specialty.
- **Where the road stops.** `RoadPlan.StuckText(plan)`: a specialty when
  the road left a specialty's recipes off and the character has none,
  else drops or quests. `RoadView.StuckLine` shows it in the empty list
  and the footer, now also under "What you own already takes off".
- **Green over costly yellow.** `Best` takes a green craft over the
  cheapest orange or yellow one when its cost a point (chance counted) is
  at most `GREEN_EDGE` (0.5) of it and saves at least `GREEN_SAVE` (1g) a
  point; Fewest Materials keeps green for last. Leatherworking 295-300 now
  takes Runic Leather Headbands (road about 282g, was 468g); Cooking and
  the rest are unchanged.
- **Fishing zones.** `FISH_FAR` is Stranglethorn Vale (125-150), Dustwallow
  Marsh (150-225, levels 130) and Tanaris (225-300, 205), or Feralas when
  Farmer's casts show Feralas and not Tanaris (`FISH_LAST_OR`). Nine steps.

### Road filters, 2026-12-01 (the owner said build it)

- **Camp stations.** `tools/make_forever_recipes.py` reads
  SpellCastingRequirements and SpellFocusObject and writes
  `Book.STATIONS[recipeID] = station` and `Book.STATION_MAKERS[station] =
  { recipe, item, name }` into `Data/ForeverRecipes.lua`. A station counts
  only when a Forever profession recipe builds it (Tanning Rack, Spinning
  Wheel, Sewing Machine, Loom, Iron Oven, Fermenter, Master Forge, Molten
  Foundry, Arcane Forge, Anarchist's Workbench); a town's Anvil, Forge or
  Cooking Fire never does, and Classic's Alchemy Lab (flasks) isn't the
  camp's Alchemy Laboratory. `RoadPlan.HasStation(station[, knows])`: the
  character knows the station's recipe or carries one, bags or bank (the
  station item is used up when placed). `Candidates` and `KnownCandidates`
  leave the rest off; `RoadPlan.stationOff[line]` counts them. Cooking's
  285-300 was Hot Smoked Bass (Iron Oven), now Nightfin Soup.
- **Enchanting's rods.** The same tool reads SpellTotems and TotemCategory
  (type 3) and writes `Book.RODS[recipeID] = mask` and `Book.ROD_MAKERS =
  { { mask, recipe, item, name } }`, plainest first. A rod's mask holds
  every lower one's (`RoadPlan.Covers`). In `Plan`, an enchant that needs
  a rod the character doesn't hold (bags or bank) gets a one-craft step
  (`step.rod`) for the plainest rod that does, once that rod can be
  learned; until then the enchant is left out of `Best`. The step says
  "Keep this rod. The next enchants need it." Rods come only where the
  road's enchants need them: on today's data Copper at 1, Silver at 130,
  Golden at 165, Truesilver at 206, and no Arcanite (Shield - Greater
  Stamina doesn't need it). About 2g more.
- The four tables were added to the build 71139 pull on 2026-12-01; the
  Saturday pull must include them. Without them the tool keeps the file's
  station and rod lists. Tested in `tools/test_roadfilters.lua` and
  `tools/test_forever_recipes.py`.

A rank's book can be cheaper at the auction house (the owner said build it,
2026-12-25): the Expert books for Cooking, First Aid and Fishing.
`RoadPlan.BookAtAuction(rank)` gives the cheapest listing that is not the
player's own while it is under the vendor's price and the scan is no older
than `staleAfterSeconds`; the step then has `auction = true` and that price
as its cost, says to buy it there, and has no Take Me There. A book already
held, just bought and in the mail too (`AHBuys.OwnedWithBuys`), sets
`held`: read it, at no cost. Otherwise, and
with Pick By at No Auction House, the step stays at the vendor. "Vendor
Items at Auction:" is about materials and does not change this. The price
is part of the plan's key. Tested in `tools/test_roadto300.lua`.

## Welcome card

The owner said build it (2026-10-20, from the same mockup): the first
time the window opens on a character, a card ("Welcome", the house frame)
asks which of its professions to level, each ticked with its skill. Show
My Road keeps the ticked ones and opens Road to 300 on the first
(`LevelUpTab.ShowRoad`); Not Now closes it. Either way it never comes back
by itself (`Welcome:Due`, asked from `UI:Show`); "Road to 300:" on the
Look page of Settings opens it again (`WelcomeUI:Show`). It changes no
setting: the picks only put those roads first in the picker
(`RoadPlan:Professions`). `Logic/Welcome.lua` keeps, per character in
`BlackthornesTSCharDB`, `welcomeSeen` and `roadPicks` (Classic skill
lines in order); never rename either. `UI/Welcome.lua` draws it. Tested
in `tools/test_welcome.lua`.

## Vendor map pins

A player asked (2026-10-18, the owner said build it, from a mockup with
the words he approved): gold pins on the world map at vendors that sell a
material the queue still needs for less than the auction house, or that
nobody lists there. Only the world map, for the map it shows; only
vendors of the player's side or of neither; gone once there are enough
(the shopping list's shortfall). Not for an item set to Buy on the Level
Up tab. `Logic/VendorPins.lua` picks them (`Wanted`, `For(mapID)`),
`UI/VendorPins.lua` draws them on the map's canvas (a key, redrawn only
when the map, zoom, queue, bags, a scan or a learned vendor moved). The
hover names the vendor, "Has what your queue needs:", each item with how
many and the cost, "Saves you X over the auction house." and "Click to set
a map pin." (or "Click for a TomTom arrow."); a click is
`Waypoints:Pin`/`TomTom`, which now take a `mapID` in place of a zone.
The look (the owner said build it, 2026-10-19, from a mockup): a gold rim
round a bag with a gem on top and a glow that breathes (an animation the
game loops, Window effects Full only), a gold badge with how many queue
items, names under the pins only zoomed in or with `NAMES_MOST` (4) or
fewer, the vendors that save less `SMALL` the size, and a beam under the
one a click pinned (`VendorPins.pinned`); `VendorPinsUI.Looks` works it
out. The hover is our own card (`ShowCard`: gold rim, dark glass rows,
rarity and coin colours), on UIParent, never GameTooltip.
Where vendors stand: `Data/VendorSpots.lua` (`ns.VENDOR_SPOTS`, Classic's
vendors of the items in `Data/VendorPrices.lua` that never run out, by
`tools/make_vendor_spots.py <quest database>`, never by hand), and every
vendor the player opens (`VendorPins:Learn` from `Vendor:Scan`: NPC ID,
map and spot, side, its materials with whether they run out, and its
recipes, whose `off` is the Bartering discount `gold` was seen with, never
rename), kept account wide in `vendorSpots[npcID]` (never rename it; at most
`MOST_VENDORS`). A learned vendor takes its shipped place; one whose stock
runs out is pinned only while the auction house has none. Butler's Buy
from a vendor row still does the buying. "Vendor Map Pins:" under AT
VENDORS on the Mail & Vendors page (`vendorMapPins`, off unless ticked,
never rename it) and `/bts vendorpins on|off`. Tested in
`tools/test_vendorpins.lua`.

Where the game saw it wins (the owner, 2026-10-22, after a player's Show
the way led to a recipe vendor's Classic spot; his rule for every addon):
a spot seen in game always beats Classic's listed one. `Vendor:Scan`
keeps recipe-only vendors too, and a trainer's window keeps where it
stands (`VendorPins:LearnTrainer` on `TRAINER_SHOW`, account wide in
`trainerSpots[npcID] = { name, mapID, x, y, side, at }`, never rename
it). Between them and Classic sit the shipped Forever spots,
`Data/ForeverVendorSpots.lua` (`ns.FOREVER_VENDOR_SPOTS`,
`ns.FOREVER_TRAINER_SPOTS`), written by `tools/forever_vendor_spots.py
<save>` from only those two tables of the owner's save (never when it was
seen), keeping what is shipped; never by hand, and run at each release
with the other fold-ins, never announced. `VendorPins:SeenAt(name, zone,
kind)` (by name, any case, on the zone's map when known) is what Learn
next's `Place` reads first, so Show the way, the arrow and Equipment's
`WhereFor` follow; `VendorPins:Known` lays the shipped spots under the
player's own for the map pins. Tested in `tools/test_vendorpins.lua`,
`tools/test_learnnext.lua` and `tools/test_forever_vendor_spots.py`.

## Sealed writs

The owner said build it (2026-10-19): mobs drop a Sealed Journeyman's or
Expert's Writ, and tearing it open gives one Craftsman's Writ, so the
addon learns what each opens into. `Writs:NoteOpenings` (from `OnBags`):
a sealed writ (`Writs.IsSealedName`, "Sealed ... Writ") leaving the bags
and a Craftsman's Writ coming in within `MATCH_SECONDS` is one opening,
kept account wide in `merchantsFavor.sealedWrits[sealedID] = { opens,
writs = { [item the writ asks for] = count }, name, at }` (never rename
it). The item tooltip (`ItemTooltip:AddSealedLines`, `Writs:SealedInfo`)
says "You opened N", up to five writs with "3 of 6" and "Writ inside
worth about" once every writ it gave has a price; a writ row's tooltip
on the Writs view says "Came from NAME: 3 of 6" (`Writs:SealedSources`).
Nothing is opened for the player. Tested in `tools/test_writs.lua` and
`tools/test_itemtooltip.lua`.

Coin bags (the owner said build it, 2026-10-24, after a player noticed
each rank's bag shares one item ID): an item that comes into the bags
with a learned turn-in is that level's bag, account wide in
`merchantsFavor.writBags[tier] = { [itemID] = time }`; one leaving the
bags with money coming in within `MATCH_SECONDS`, never at a vendor,
mailbox, auction house or trade, is an opening, kept in
`merchantsFavor.coinBags[itemID] = { opens, copper, at }` (never rename
either). `Writs:BagWorth(tier)`, the average, is added to `GetReward`'s
money, so it comes off a turn-in's cost and shows as Money back. No new
words. Tested in `tools/test_writs.lua`.

## Where writs are handed in

The owner said build it (2026-11-12, from the mockup in `previews/ts-writ-zones/`
in the project files). The writ list said each order can be done once a
day, and nothing said where to hand one in, so the Writs view now learns
it from play only, account wide: `Writs:NoteCustomer(writ, entry)` keeps
the customer in `merchantsFavor.writCustomers[item the writ asks for] =
{ name, zone, mapID, x, y, fromLog, at }` (never rename it), standing at
the customer, else from the quest log (`fromLog`); a log spot never
replaces one read at the customer. "Group By:" on the list (`writGroupBy`,
"none" or "zone", "none" unless picked, never rename it) puts writs under
zone headings with their count and rep, Show the Way on each heading
(our marker and arrow), a right-click menu with Skip This Zone and Show
Again (`merchantsFavor.writSkipZones[zone] = true`, never rename it), and
Not Seen Yet last. `Writs:GetCustomer` reads the learned spot, else the
shipped `ns.WRIT_CUSTOMERS` (`Data/ForeverWritCustomers.lua`, written by
`tools/forever_writ_customers.py [--shared] <save>` at each release's
fold-in; never by hand). The tool reads only `merchantsFavor.writCustomers`
and, with `--shared`, `sharedData[id].writs`; only writs in
`Data/CraftsmansWrits.lua` are kept, `at` and sender ids are never written.
Shared through the opt-in "Sending data to Blackthornes"
(`Logic/Contribute.lua`'s `w`, `{ z, n, m, x, y, l }` by item, at most
`MAX_WRITS`, English clients only, checked field by field by
`CleanCustomer`, kept apart in `sharedData[id].writs`); never announced.
Tested in `tools/test_writs.lua`, `tools/test_contribute.lua` and
`tools/test_forever_writ_customers.py`.

Refreshed writ data (the owner, 2026-11-16): every entry
in `Data/CraftsmansWrits.lua` now has its `writ` item ID and `quest`, and
`ns.WRIT_HAND_INS` there types 101 hand-in spots `{ name, zone, mapID, x, y,
npc }` (npc is the creature ID; three have no x and y). `GetCustomer` reads
learned, then `WRIT_CUSTOMERS`, then `WRIT_HAND_INS`. Artisan crates in
`Data/WaylaidCrates.lua` got 20 or 40 favor and 10 or 20 silver, shown as
reported until a turn-in is seen. `tools/test_writs.lua` and
`test_writs_locale.lua` put the typed IDs aside (but Golden Rod's and Gift
of Arthas's) so their find-by-name checks still run.

## Writs done today

A player asked, the owner tapped Build it on the mockup (2026-11-17): the
Craftsman's Writs list marks each order the character playing turned in
today and says when new orders come in. Saved account wide as
`merchantsFavor.writsDone[guid][questID] = resetAt` (never rename), written
from `QUEST_TURNED_IN` by the writ's `quest` in `Data/CraftsmansWrits.lua`
(`Writs:MarkDone`), and from `C_QuestLog.IsQuestFlaggedCompleted` at login
and when the list opens (`Writs:ReadFlagged`), only when `UnitGUID` reads.
Done means `time() < resetAt`; no clean-up, the next turn-in writes over
its own mark. The reset came from `C_DateAndTime.GetSecondsUntilDailyReset`,
then `GetQuestResetTime`, in a pcall. Without one the clock words hide and
a turn-in counts for a day (a mark from an earlier session clears once the
game's done flag reads false). The row gets a green Done Today tag and
fades in place; the line over the list (moved up from the foot, as in the
mockup) says "Done Today: N of M" (of the priced writs) and "New Orders
In:"; a zone heading adds "· N done today"; the tooltip and the picked
writ's note say when it can be done again. The clocks move once a minute
only while the list shows (`DealsWrits:Tick`); a mark running out redraws
the list once. `/bts probe` prints the three calls under "Writs". Tested in
`tools/test_writs.lua`.

## Writs are one-time quests (2026-12-08 hotfix)

The game's 2026-12-08 hotfix made each writ a one-time quest (it was
daily), raised the rep to 175, 225 and 300 (was 75, 125 and 200), set
Expert writs to level 20 and Artisan to 35, and added two one-time quests
for the same camp: "You're Hired!" (3000 rep, needs a Shipping Label) and
"Special Deliveries" (4000 rep, needs "You're Hired!"). The owner tapped
Build all four fixes (2026-12-09). In `Data/CraftsmansWrits.lua`:
`WRIT_REPUTATION`, `WRIT_MIN_LEVEL`, `WRIT_QUESTS` and
`WRIT_ONE_TIME_SINCE` (2026-12-08 00:00 UTC).

- A `writRewards` entry with `at` before `WRIT_ONE_TIME_SINCE` is the old
  reward: `GetReward` passes it over and the next turn-in replaces it.
  Before this, keeping the smallest seen pinned 75, 125 and 200 for good.
- `writsDone[guid][questID]` now holds when it was turned in; a mark on or
  after the cut-off is done for good, an older one is the old daily mark.
  The clocks, the ticker and `DealsWrits:Tick` are gone; the words are
  "Done", "Done: N of M", "N done." and "Each order can be done once."
- `GetRows` leaves out writs above the character's level
  (`Writs.LevelAllows`; all show when `UnitLevel` won't read).
- `GetPlan` counts the camp quests still to do first (`QuestsLeft`), then
  the cheapest priced writs not done, one of each (`cheapest.writs`,
  `cost`, `short` when even all of them fall short). "Quickest" is gone.
  The quests' IDs are not known yet: `Writs:CampQuest` learns them from
  the title on `QUEST_ACCEPTED` or `QUEST_TURNED_IN` (English only until
  the ID is known), saved as `merchantsFavor.writQuestIDs[key]`, and
  `writQuestsDone[guid][key]` marks them done (never rename either).

## The favor goal

The owner said build it (2026-10-20, from a mockup): a Merchant's Favor
goal on the Favors and Writs tab. "Favor Goal:" takes a number
(`favorGoal`, nil for none, never rename it; `MerchantsFavor.Goal`,
`SetGoal`). `MerchantsFavor:GetPlan` works out the cheapest way there
from the first priced row of `GetRows` (crates and bundles held come off
the gold), `FavorHave` reads the favor (its currency by ID once seen,
`favorCurrency`, else its item, `favorItem`, else the currency list by
name), and `Steps` lays it out a crate and a bundle at a time. The strip
(`UI/DealsFavor.lua`) shows a gold bar with tenth ticks, You Have, Still
to go, Cheapest way and Gold to get there; Add to a List fills a list
named Merchant's Favor (`AddToList`, set, never doubled). `CheckGoal`
chimes each new tenth and cheers the goal with the game's own sounds by
ID; the first look only notes where it stands. A crate's tooltip shows
what it costs and pays (`ItemTooltip:AddCrateLines`, `RowForItem`;
"Crate Costs:" on the Look page, Off, Shift or Always, `tooltipCrateCosts`
on unless unticked and `tooltipCrateShift`, never rename either). While a
goal is set the auction house drawer has a Favors switch
(`UI/FavorsView.lua`, `PostPanel:LayTabs`): the steps, and Buy Next buys
one listing a click (a crate by a search, a bundle by
`StartCommoditiesPurchase`, then Pay with the game's total); a buy is
counted until the bags or bank show it (`FavorsView.bought`). Nothing is
bought without the player's click. Tested in `tools/test_favorgoal.lua`.


## Recipes Forever added

The owner (2026-10-17): new recipe finds always go into Tradeskills.
`Data/ForeverRecipes.lua` is written by `tools/make_forever_recipes.py
<tables folder> --build <build>` from the Forever client's game tables
(SkillLineAbility, SpellName, SpellEffect, SpellReagents, Item,
ItemEffect, ItemXItemEffect, ItemSparse); never edit it by hand, never
commit the tables. It lays every profession
recipe in Forever's own spell range (`FOREVER_FIRST`, 1,000,000 and up;
below are other Classic seasons' leftovers) that the book lacks into
`ns.RECIPE_BOOK`, in the book's row shape with `f = 1` and `y`/`g` for
yellow and grey, and its recipe items with their vendor price. So they
show among the recipes to learn and on enchant tooltips before anyone
opens a profession window; a window's own recipe still wins. They are
never matched to a Classic recipe by what they make or their name
(`record.forever`). Where to learn most is not known, so Learn next
leaves them out, and Recipes to learn says "New on Forever". **Rerun it
whenever the client tables are pulled again** (the Saturday check), and
after `make_recipe_book.py`. Tested in `tools/test_foreverrecipes.lua`.

## Sales details on the item tooltip

A player asked (2026-10-13, the owner agreeing, from a mockup) for more
under the tooltip's Demand line. `ItemTooltip:AddDemandLines` adds "Sold
a day" (`Prices:GetUnitsSoldPerDay`, listings gone per day from the kept
readings, an estimate and said so), "Listed now" (the last scan's count
and its age), "Last 7 days" (inline bars from `Prices:GetDailySales` and a
trend once four whole days were scanned) and "You sold" (`Demand:Week`,
this week's sales and expiries from the ledger). Each price record keeps
`daily` for it (`Prices.NoteDaily`; never rename it). "Sales Details:" on
the Look page, Shift or Always (`tooltipSalesShift`, true for Shift, off
unless picked, never rename it; see "Off, Shift or Always on tooltips"). Tested in `tools/test_tooltipsales.lua`. The
bars are the game's inline texture escape.

Looks at one item (2026-11-17): a single item or commodity look may read
only the first page of the book, so its count can be far under a full
scan's. Each fall from a full count to a look's count had been added up as
sales (Mithril Tube showed about 500 a day). A look the client does not call
complete (`Scanner.HasFullResults`, asking `HasFullCommoditySearchResults`
or `HasFullItemSearchResults`; anything but a plain yes is a part read)
passes `partial` to `Prices:Record`: the price and book are learned, but
the count is kept as missing in `history` (false, the layout unchanged)
and stays out of `daily` and the volume bars. `StockMovement`
and the Stats tab's stock chart pass over a reading with no count. Old
saves read as before; a look's small count already in one ages out of the
twelve kept readings. Tested in `tools/test_soldlooks.lua`.

## The Stats tab

The owner asked (2026-10-14, from a mockup) for a tab like Farmer's
Stats tab, one item at a time. `UI/Tab_Stats.lua` (order 9, after
Prices) lists what you craft, star and sell (sold most in 30 days first;
a search finds any priced item by its saved name) and draws the picked
item: four numbers (worth now against a week ago, profit each, sold a
day, you sold this week), the price graph, then cards: cheapest times
by day and hour, where each sale goes, your listings, sales by week
(the best week lit, cheered once a week with a sound, "Best week of
sales", `statsCheer`, on unless unticked), listed at each scan, price by
source, the last 90 days, who else sells it, how fast yours sell and
the last 30 days by method. `Logic/ItemStats.lua` builds it (each part
in a pcall), only while the tab shows and again only when
`ItemStats:Key` moves, a moment after. `Data/StatsLog.lua` keeps what
nothing else did, for tracked items only (`PriceHistory:IsTracked`),
per realm, never renamed: `statsDays` (day, cheapest, sold; 90 days,
from `Prices:Record`), `statsSellers` (how many sell it and the shares,
from `CommitScan` with the full scan's `seller`; never a name),
`statsPosts` and `statsSellTimes` (your postings from `Posting`, timed
when the mail ledger writes the sale) and `statsCheered`. `/bts stats
[item]`, a Settings row on the Look page and a Stats button on the
Prices tab's detail pane open it. The Sold a day tile shows demand as the
market's numbers, not High, Some or Low (a player asked, 2026-10-16):
"18% of stock sells a day" with a bar coloured by `Demand.MarketLevel`, and
a hover (`StatsUI.MarketLines`) with sells a day, up for sale now, time to
sell what's up and your own listings, all from `stats.market`
(`ItemStats` `Market`). Tested in `tools/test_itemstats.lua`.

## Disenchant results on tooltips

A player asked, the owner said build it (2026-10-29): on a character that
disenchants, an item's tooltip lists under "Disenchant value" each thing it
can break into, its count and its chance, most likely first
(`ItemTooltip:AddDisenchantResults`, from `Disenchant:GetOutcomes`: the
built-in table, or your own results once there are enough). Who disenchants
is `ItemTooltip.CanDisenchant`: `Disenchanter:Knows`, else Enchanting on the
playing character's own record, since Forever's spell checks can say no for
one that does. "Disenchant Results on Tooltips:" on the Look page, Off,
Shift or Always, Shift unless picked (`tooltipDisenchantResults`, on;
`tooltipDisenchantShift`, true; Shift key "disenchant"; never rename
them). Tested in `tools/test_disenchantresults.lua`.

## Disenchant value is the average

A player's math (2026-11-19, the owner picked "Use the true average"):
`Disenchant:GetValue` is each outcome's worth (price times average count)
times its chance, summed. The chances are not scaled to add up to one, since
your own results can have a shard turn up beside the dust. From 2026-10-03
to then it was the most likely outcome alone, with the rest tagged
"(bonus)"; that overstated an item whose likely result was its dearest
(Burnside Rifle showed 4g 27s 50c, the average is 3g 40s 63c). The tag is
gone. A rarer material with no price counts as nothing and `partial` is
true (the tooltip says "or more"); an unpriced likely material still
means no value. Each outcome carries `counted` (always true) and `likely`
(the one a disenchant most often gives; Shuffle reads it). Tested in
`tools/test_disenchant.lua`.

## Enchant costs on tooltips

A player asked (2026-10-14, the owner agreeing) for an enchant's material
cost on its tooltip. `UI/EnchantTooltip.lua` hooks spell tooltips
(`TooltipDataProcessor` for Spell and RecipeRankInfo, `OnTooltipSetSpell`,
and ItemRefTooltip's `SetHyperlink` for a linked enchant; the other
setters only when neither hook took). A recipe's ID is its spell ID, so an
Enchanting recipe that makes no item (`EnchantTooltip:RecipeFor`: a known
recipe first, else the book's, read only once `RecipeBook.merged` is built)
gets Materials with its total, each material's cost (`Cost:GetCraftCost`
with `valueOwned`, so the usual price order), You're short (bags and bank)
and Known by. Lines are kept per spell until `Inventory.changes` moves or
`KEEP_FOR` passes. "Enchant costs on tooltips" on the Look page
(`tooltipEnchantCosts`, on unless unticked, never rename it); `/bts tip`
counts them. Tested in `tools/test_enchanttooltip.lua`.

## The one window

The owner approved the mockups and said build it (2026-10-30): one
house-look window with a rail down its left side, a button for each
Blackthornes addon loaded (Farmer, Tradeskills, Equipment, Pets, Butler),
and the picked addon's own tabs beside it; one size, one size grip, one
fold gem, one place. It was built first in the Classic Era copies and
copied here by hand for Forever; nothing here reads or changes the Classic
repos. `UI/SharedWindow.lua` is the same file in all five Forever addons
(a fix to it belongs in all five), and so is `tools/test_sharedwindow.lua`;
like the shared minimap button, every copy signs up in
`_G.BlackthornesWindow`, each addon joins with `SharedWindow:Join` (beside
its `SharedMinimap:Join`), and the copy with the highest `FILE_VERSION`
builds the window. Forever counts its own `FILE_VERSION` from 1. An addon
whose pages have moved in gives `host = { enter(area), leave() }`; until
then its rail button opens its own window, so every addon works as before.
On unless unticked ("One Window:" on the General page; nil reads as on,
and a player who ticked or unticked it keeps that). Saved in every loaded
addon's account save, account wide, never rename them: `oneWindow`,
`oneWindowAt` (the newest wins), `oneWindowPick`, `oneWindowLeft`,
`oneWindowTop`, `oneWindowScale`. Floating pieces (Kills & Loot, arrows,
plaques, the loot feed, the XP bar, Feed buttons, the upgrade quest panel
and the like) stay their own.

Docking: while the game's auction house, mailbox, vendor or trainer window
is open and the one window is up, it sits beside it
(`SharedWindow.PLACES`, `Arrived`, `Dock`, by screen position only, never
in a fight), its rail a row of emblems along the top. Moving it there
saves nothing. When the game's window closes it goes back to its own place
(`Undock`) and to the addon open before (`Left`, `hub.back`). Forever's
client can close those windows through the interaction manager without
the old close event, so `PLAYER_INTERACTION_MANAGER_FRAME_HIDE` undocks
too (`SharedWindow.InteractionPlace`: `Enum.PlayerInteractionType`'s
MailInfo, Merchant, Trainer and Auctioneer, else 17, 5, 7 and 21); a later
close event for the same place changes nothing. At the auction house only
Tradeskills is needed (`PLACES.auction.only`). Tested in
`tools/test_sharedwindow.lua`.

Kept beside (2026-10-31, FILE_VERSION 3): while a game window is open, a
watcher on the one window (`SharedWindow.Keep`, every `KEEP_EVERY`
seconds, only while shown, never in a fight) docks it once the game shows
its window late, and places it beside again when the game's window moves
or the one window changes width or scale (`hub.spot`). A window too wide
for the room left was pulled back over the auction house by the screen's
edge, then narrowed to the Auction House tab where it stood. Dragged by
hand while docked, it stays. Tested in `tools/test_sharedwindow.lua`.

Closed by the player (2026-11-01, FILE_VERSION 4): closed while a game
window is open (its close gem, or Escape, which closes the vendor too),
it stays closed when that window goes; it never comes back by itself. Only
an addon closing it on leaving a place, `SharedWindow.Close(true)`, lets it
go back to the addon open before (`hub.byItself`, read in OnHide). Butler
passes it from `UI:LeftVendor` and `LeftPlace` (`ButlerTabs:Closed(frame,
byItself)`). Tested in `tools/test_sharedwindow.lua`. Docked or undocked while folded with the fold gem (2026-11-05, FILE_VERSION 6: a player found it squashed after unfolding), the sizes are worked from the size it opens back up to (`SharedWindow.FullSize`, FoldWindow's `state.width`/`state.full`), never the folded strip's, so it opens at the right size.

Tradeskills' tabs have moved in (2026-10-30): the host is `TSTabs` in
`UI/Main.lua` (`TSTabs.host`, given to `SharedWindow:Join`). With One
Window on, opening the window or Settings opens the one window on
Tradeskills (`TSTabs:Route`), laid into its area bare of its own rim and
grip, its tabs hung under the one window. A tab hiding only closes the
one window when it is in the area and no swap is under way
(`TSTabs:Closed`, `leaving`), so picking another addon on the rail never
drops Tradeskills back to its own window. "One Window:" sits on the
General page. Tested in `tools/test_onewindow.lua`.

The Auction House tab (the owner approved the mockup and its words,
2026-10-30): while the one window is docked at the auction house, it
shows its own row of tabs, Auction House (picked first: the drawer's
header and its Sell, Buy, Lists, Auctions and Favors), Prices, Profit,
Queue, Disenchanting, Favors and Writs, then Settings flush right
(`UI.AUCTION_TABS`, `UI.ahTabStrip`, `UI.ahContainer`); Gather, Level Up,
Sales and Characters wait until it leaves. `TSTabs:AtAuctionHouse` (from
`AttachToAuctionHouse`) opens the one window once a visit and docks it;
`TSTabs:Settle`, also called after every dock and undock through
`One.Watch`, lays the drawer in (`PostPanel:IntoOne`) or hands it back
(`OutOfOne`) and swaps the tab rows (`HangStrips`), back to the tab picked
before. "auctionhouse" is never saved as the tab to open on. In a fight,
or with One Window off, the drawer stays its own beside the auction house.
Nothing new is saved. Tested in `tools/test_onewindow.lua`.


Each addon gets its own height (the owner, 2026-11-16, after Butler's tall
page with gold goals left every addon after it stretched to the screen's
foot with empty room). Every addon's host only grows the window
(`Grow`), so `SharedWindow.Pick` first puts it back to its own size
(`SharedWindow.Settle`, `SharedWindow.BaseSize`: the usual size, or
docked less the rail and plus the row), its top left corner kept, and the
addon shown next grows it only as far as it needs. Butler's gold goals add
at most `UI.GOALS_MAX_EXTRA` (200) and scroll past it, and
`ButlerTabs:Grow` gives room back when they shrink, never below
`BaseSize`. FILE_VERSION 10. Tested in `tools/test_sharedwindow.lua`
(and Butler's `tools/test_onewindow.lua`).

Small Craft Queue (a player's request, 2026-11-17): "Small Craft Queue:" on
the Windows page (`craftPaneBeside`, off unless ticked, never rename it).
Ticked, `TSTabs:AtDock("profession")` leaves the one window shut and the
small craft pane opens beside the profession window; the one window stays
on everywhere else. Opened by hand there, the pane moves into it as always.
Tested in `tools/test_onewindow.lua` (part 8).

Butler at the vendor (a player's report in #bug-reports, the owner pressed
Start Fix, 2026-11-17; `UI/SharedWindow.lua` FILE_VERSION 13, in all five):
`PLACES.vendor.prefer = "butler"`. Up on another addon as a vendor opens,
`SharedWindow.Arrived` turns the window to Butler (`SharedWindow.Preferred`)
when Butler has moved in and its host's `wants("vendor")` says yes ("Vendors"
ticked, the Butler Bar off; a failing answer counts as no). Unlike `only`, the
row of addon buttons stays. `hub.back` is kept first, so closing the vendor
goes back to the addon open before. Before, the window kept the addon picked
last, and the next vendor after `Left` reopened it came up on that addon.
Butler's own open (`UI:AtVendor`) then finds itself shown and does nothing,
in either order. Without Butler nothing changes. Tested in
`tools/test_sharedwindow.lua` (all five) and Butler's `tools/test_onewindow.lua`.


Window per place (ts-improve-2, the owner said build it from the
mockups, 2026-11-26): "At The Auction House:", "At A Profession:" and
"At The Mailbox:" on the Windows page, each Full Window, Slim Panel,
Round Button or Stay Closed. Saved account wide as `windowAtAuction`,
`windowAtProfession` and `windowAtMail` (never rename them), default
"auto". `UI.WindowAt(place)` in `UI/Main.lua` answers for every caller:
a pick wins; "auto" reads the older keys and never writes them
(`openAtAuction` or `openAtProfessions` false is Stay Closed,
`craftPaneBeside` true is Slim Panel, the mailbox is Slim Panel), else
Full Window with the one window on and Slim Panel with it off. So nothing
changes for a player who never picks. The rows took over the Auction House
and Professions ticks of "Open By Itself At:" (now only a Vendors tick)
and the "Small Craft Queue:" box.

- Full Window: the one window opens docked, as before
  (`TSTabs:AtAuctionHouse`, `TSTabs:AtDock`; the mailbox through
  `UI:ArrivedAt("mail")` on MAIL_SHOW). With the one window off,
  Tradeskills' own window opens beside the slim panel and closes with the
  game's window (`UI.openedFor`, `CloseWithShop`).
- Slim Panel: the drawer, craft pane or mail list beside the game's
  window; the one window stays shut unless already open.
- Round Button: as Full Window, then folded (`UI.FoldSoon`; the one window
  folds through the drawing copy's `FoldWindow`, found by
  `SharedWindow.Drawer().ns`). Opened by the player on that visit, it
  opens full.
- Stay Closed: nothing comes up; `/bts` or the minimap button opens it.
  The mail list keeps out (`QueueMailPanel.StaysClosed`) unless the one
  window is docked at the mailbox.

The drawer beside the auction house has a Full Window button left of Scan
(`UI:PlaceFullWindowButton`, `UI:OpenFullHere`), hidden while it is the
one window's Auction House tab; `PostPanel:IntoOne`/`OutOfOne` place it
again. `UI/SharedWindow.lua` is unchanged (FILE_VERSION 17). Tested in
`tools/test_onewindow.lua` (parts 9 to 12), `tools/test_uifit.lua`,
`tools/test_auctionbar.lua` and `tools/test_queuemaildock.lua`.


## The window stays on screen (2026-12-01)

The owner saw the one window hang off the bottom of the screen again
(Farmer tab, 1.40.1), after fixes on 2026-11-01 (`SharedWindow.Fit`),
2026-11-16 (`Settle`) and Butler's 2026-11-18 (`ButlerTabs.MostHeight`).
Why each came back: `Fit` only capped the height. A window whose saved
top sat low kept that top, so a page that grew it pushed the bottom off;
the game's clamp to the screen acts only while the window is dragged.
The cap's 60 pixel margin also left out the rim, plate and size grip, a
host that grew the window without calling `Fit` was never held, and a
new UI scale or screen size was never looked at.

Now (`UI/SharedWindow.lua` FILE_VERSION 19, the same in all five):
`SharedWindow.Room` takes the screen less what reaches past the edges
(`SharedWindow.Reach`: Titanforged's rim and plate, `GRIP_ROOM` below);
`Fit` caps the height (folded, the size it opens to) and then calls
`SharedWindow.KeepOnScreen`, which moves the window so all of it is on
screen, top first, never while dragged or folded, and never writes the
saved place. The window calls `Fit` itself on `OnSizeChanged` and
`OnShow`, after `Dock` places it beside a game window, and on
`DISPLAY_SIZE_CHANGED` and `UI_SCALE_CHANGED`, so no host can skip it.
Guard: `tools/test_windowonscreen.lua` (the same in all five) fails if
the size hook, the move, the dock fit, the screen events or the rim's
room is taken out. Never remove those; a host may still call `Fit`.

## The shared minimap button

A player asked, the owner said build it from a mockup (2026-10-28), in all
five addons: one minimap button for every Blackthornes addon loaded, whose
click opens a small menu (the house frame, "BLACKTHORNES" on the plate, a
dark glass row for each addon with its icon and name; since 2026-10-29 no line under the name, and the menu is as wide as its longest name, measured). A
row's left-click opens the addon, right-click its settings; Farmer's
middle-click brings back its panels and Equipment's Shift-click toggles
the upgrade quest. `UI/SharedMinimap.lua` is the same file in all five (a
fix to it belongs in all five), and so is `tools/test_sharedminimap.lua`.
There is no shared core addon: every copy signs up in
`_G.BlackthornesMinimap`, each addon joins with its own button
(`SharedMinimap:Join`), and the copy with the highest `FILE_VERSION` draws
the shared button and menu. It is on by default (the owner, 2026-10-28):
"Combine Addon Buttons:" in each addon's Settings, ticked unless unticked;
unticked, every addon keeps its own button. Only our own buttons are hidden
or shown, never the game's. Saved in every loaded addon's account save,
account wide, never rename them: `minimapButton` ("shared" or "each", nil
reads as shared), `minimapButtonAt` (the newest answer wins) and
`minimapSharedAngle`. Never call it "One for All" (another addon's name).
Every addon's own button also takes left-click to open and right-click for
settings. Its face is the Blackthornes sign, a gold B in a ring of thorns on
a dark round face (the owner picked it over the anvil, 2026-10-28):
`Media/Frame/MinimapBadge.tga`, drawn by `tools/make_minimap_art.py` (the
same tool in all five; rerun it, never edit the TGA).

The launcher for addon bars (asked 2026-11-17, the owner said build it;
`UI/SharedMinimap.lua` FILE_VERSION 4, the same in all five): when another
addon has already loaded LibDataBroker-1.1, the copy that draws signs up one
launcher named "Blackthornes" with it, once (`SharedMinimap.Launcher`,
`hub.launcher`; tried again at each Apply and at PLAYER_LOGIN, since a bar
may load after us). LibStub is read with `rawget` and the library asked for
quietly (`silent = true`) inside a pcall; we never ship LibStub or the
library, so without them nothing changes. Icon `Media/Frame/MinimapBadge`,
label "Blackthornes AddOns". Clicks (`SharedMinimap.LauncherClick`): left
opens the shared menu beside the bar's frame (`ToggleMenu(anchor)`,
`hub.menuAnchor`), right opens the All Addons settings
(`SharedWindow.OpenAllAddons`, else the first addon's settings), middle runs
Farmer's `middle` (brings back its panels). The tooltip reuses the shared
button's lines, no new words. Never name the bar addon that asked. Tested in
`tools/test_sharedminimap.lua` (part 7).

Left where a button drawer puts it (FILE_VERSION 5, 2026-11-27; a player's
button went missing in a minimap button drawer, the owner said build it):
a drawer takes a button by giving it a new parent. `SharedMinimap.TakenAway(button)`
is true once a button's parent is no longer the minimap; then
`SharedMinimap.Reposition` and each addon's own `UpdatePosition` leave it
alone instead of pinning it back on the ring, where it ended up out of
sight. Show and Hide still follow "Combine Addon Buttons:". Tested in
`tools/test_sharedminimap.lua` (and Farmer's `tools/test_minimap.lua`).

Middle-click for Kills & Loot (FILE_VERSION 6, 2026-12-09, the owner said
yes): with Farmer loaded, a middle-click on the shared button runs Farmer's
`middle` (brings back its closed panels) and the hover shows Farmer's own
`middleTip` line ("Middle-click for Kills & Loot.", from Farmer's language
files). Without Farmer, no line, and a middle-click opens the menu. Farmer's
close line now says "Kills & Loot is closed. Middle-click the minimap button
to bring it back."

## Off, Shift or Always on tooltips

A player asked (2026-10-18, the owner said yes): each tooltip line
Tradeskills adds can be Off, Shift (only while Shift is held) or Always.
`UI/TooltipShift.lua` is the same file in all five addons (a fix to it
belongs in all five); nobody's settings change, so a line that was on
reads Always and one that was off reads Off. Whether a line is on stays in
its own setting; Tradeskills keeps the Shift choice in Config (it sets
`TooltipShift.Read`/`Write` in `UI/ItemTooltip.lua`, `ItemTooltip.SHIFT_SETTINGS`):
`value` (`showValueOnItemTooltips`, every value line, Shift in
`tooltipValueShift`), `sales` (the sales lines under Demand, no Off: their
Shift is the old `tooltipSalesShift`), `trend` (`tooltipTrend`,
`tooltipTrendShift`), `recipe` (`showRecipeValueOnTooltips`,
`tooltipRecipeShift`) and `enchant` (`tooltipEnchantCosts`,
`tooltipEnchantShift`; asked when the lines are written, never kept in
`EnchantTooltip`'s cache). Never rename any of them. A line held back adds
"Hold Shift for more." once a tooltip (`TooltipShift:Held`), and the shared
frame redraws GameTooltip when Shift moves, only while a line is on Shift.
Dropdowns on the Look page (`ShiftDropdown`, `ShowShiftMode` in
`UI/Tab_Settings.lua`); the row once "Sales Details on Shift:" is "Sales
Details:". Tested in `tools/test_tooltipshift.lua`.

## Find a material

A player asked (2026-10-16, the owner said build it, from a mockup) what
to break, make or farm for the best odds at one enchanting material, and
what had given it before. The Disenchanting tab's "Find a material" tick
box (at the toolbar's right end; the other views' tick boxes step aside)
and a material picker show it, under headings: YOU'VE GOTTEN IT FROM
(your own disenchants, `DisenchantLog`, with "You made it" or "Looted,
MOB"), BREAK WHAT YOU HAVE, BUY AND BREAK, MAKE AND BREAK (crafts this
character knows; Queue one) and FARM AND BREAK (Farmer's own kills;
Show in Farmer). Columns COST EACH (price over how many one gives on
average), ODDS and WHERE (`disenchantmaterial`). `Logic/MaterialFinder.lua`
works it out from the tab's own rows (`GetBagRows`, `GetAuctionRows`,
`GetCraftRows`; a row keeps its `source`, so a bag or auction row's detail
is the usual one), kept per material until the bags, prices, queue,
recipes or disenchants move or `KEEP` passes. Nothing is saved; the
material picked lasts the session (`FirstPick`: the best your disenchants
have given). Farmer is asked inside a pcall, read only:

```lua
_G.BlackthornesFarmer.DisenchantFarm:Best(gives, max)   -- gives(itemID): how many one gives
  -- { { mob, zone, shownZone, kills, perKill, seconds, perHour, items = { { id, name, corpses } } } }
_G.BlackthornesFarmer.DisenchantFarm:DroppedBy(itemID)  -- the mob that dropped it most, or nil
_G.BlackthornesFarmer.DisenchantFarm:Show(mob)          -- opens its loot table
```

Without Farmer the farm heading and "Looted" are left out. Tested in
`tools/test_materialfinder.lua`.

## The Characters tab by side

The owner asked (2026-10-16, from a mockup) for the Characters tab to split
Horde from Alliance and show more about each character. `UI/Tab_Characters.lua`
is one full-width table: a heading row per side (the side playing first,
then the other, then OTHER for a record saved before its side was kept)
with how many, their gold and time played; a click folds it. Columns
CHARACTER (class colour, race and class under it), LEVEL (purple XP bar),
RESTED (blue bar, Full at 150%), GOLD, PROFESSIONS (two, then "+N"), MAIL
(items waiting), ZONE, PLAYED and LAST SEEN, each sortable within its side
and hideable (`ns.Columns` list "characters"). Realm: (a player asked,
the owner said yes 2026-10-18) is first on the bar: This Realm (the
default, the realm of the character playing; a character saved with no
realm stays under it), All Realms, then each realm by name, matched
without case or spaces. Realm, Show: Both, Horde, Alliance and the search
(name, profession, zone) last the session. A click on a
character opens a line under it with its best crafts, cooldowns, bags and
bank age, and Forget character (arms first, never the one playing). The
Bank view is unchanged.

`Logic/CharacterNotes.lua` keeps what it shows on the character's own
record in `characters[guid]`, only once the GUID is known: `race`,
`classFile`, `xp`, `xpMax`, `restXP`, `resting`, `zone`, `played` and
`seenAt` (never rename them). Played time is asked of the game
(`RequestTimePlayed`, which prints in chat) once, for a character never
read, and counted on from there. Rested for a character not playing grows
by Classic's rule from when it was last seen (`CharacterNotes.Rested`,
marked a guess in the row's tooltip). `Recipes:AddNotes` gives them to
`GetCharacters`, and AccountLink carries them for the other account's
characters. Tested in `tools/test_characternotes.lua` and
`tools/test_uifit.lua`.

## Profit by method

A player asked (2026-10-11, the owner agreeing) for profit split by how it
was made. The Sales tab's **Profit by method** view (`Logic/MethodProfit.lua`,
a Period menu like Gold in and out) lists Crafted, Flipped, Vendored,
Disenchanted and Other sales, each with its items beneath. Auction sales are
read from the mail ledger: a stamped `entry.cost` is crafted, or flipped
when `entry.bought` (the average paid on the auction house, stamped in
`Mail:Describe` from `MethodProfit:BuyCost`). Vendor sales come from the
buyback list (`Vendor:ReadBuyback` hands it to `MethodProfit:NoteBuyback`;
the first look of a visit is the baseline) and disenchants from
`DisenchantLog:Record`; both are kept per realm in `methodLog[realm].events`
(never rename it), and `AHBuys:NoteCost` keeps what was paid in
`methodLog[realm].buys`. An item with no cost known counts as all profit and
the panel says how many. Tested in `tools/test_methodprofit.lua`.


Farmed (the owner said build it, 2026-10-16): an auction sale with no cost
known goes under Farmed, not Other sales, when Blackthornes Farmer says
you looted, gathered or fished it yourself (`MethodProfit:Farmed`, asked
once an item per Summary, inside a pcall, read only):

```lua
_G.BlackthornesFarmer.Looted:Has(itemID)   -- true or false; its own records only
```

Without Farmer it stays Other sales. If Farmer changes the call, change
`MethodProfit:Farmed` too.

Older auction sales (a player's report, 2026-11-20): the mail ledger keeps
only its newest 400 entries (`MAX_LEDGER` in `Data/Mail.lua`), which a busy
seller fills in a day, so every period from Today to All showed the same
numbers. A sale trimmed off the ledger now goes to
`MethodProfit:KeepOlderSale`, kept small in `methodLog[realm].sold` (never
rename it; `t, id, nm, n, net, dep, c, b, w`), at most `MAX_OLDER_SALES`
(6000) and pruned at `KEEP` (400 days). `Summary` and `Sellers` read it
before the ledger. History trimmed before this fix is gone. Tested in
`tools/test_methodprofit.lua` and `tools/test_mail.lua`.

Farmed by profession (a player's ask, 2026-12-15): Farmed opens into
Skinning, Mining and Herbalism rows the way Crafted opens into its
professions, with "Other Farmed" (loot, fish, anything else) last.
`MethodProfit:GatherProfession(itemID)` reads the item's own kind with
`GetItemInfoInstant` (Trade Goods class 7: Leather 6, Metal & Stone 7,
Herb 9), so it needs nothing new from Farmer. All loot and nothing
gathered stays one plain list. Nothing saved changed. Tested in
`tools/test_methodprofit.lua` and `tools/test_sales.lua`.

## What the other addons want kept (the Sell list)

The owner said build it (2026-10-16): the auction house drawer's Sell list
and List all used to offer the whole bag, holding back only what the craft
queue needs. `Logic/SisterKeeps.lua` asks the sisters what they would keep,
through the calls they already make for Butler, inside a pcall, read only:

```lua
_G.BlackthornesFarmer.Butler:Advise(itemID)             -- a goal: up to its target
_G.BlackthornesFarmer.Value:Contents(name)              -- a clam worth more opened
_G.BlackthornesEquipment.Butler:Advise(link, bag, slot) -- upgrade, alt, tool
_G.BlackthornesPets.Butler:Advise(itemID)               -- eats (not buff food)
_G.BlackthornesButler.Verdicts:Choice(itemID)           -- keep, bank, mail
_G.BlackthornesButler.Verdicts:InSet(itemID)            -- an equipment set
_G.BlackthornesButler.Quests:Reason(itemID)             -- an open quest
```

`Posting:GetPostable` takes off what is held (`line.kept`, `keptWhy`); one
held whole is left out, or with `showHeld` (the drawer) kept as a dimmed
row whose detail is why (`line.held`), its own List button still working.
`GetNextPostable` and `GetSummary` never pick a held line, so List all and
Post Crafted never post one; the drawer's summary counts them. Answers are
kept per bag copy until `Inventory.changes` moves or `KEEP` seconds pass. An upgrade
(for you or, ticked, an alt) is held only as many copies as a character
wears, one or two rings or trinkets (`SisterKeeps.Wears`, 2026-10-18); the
spares sell, as Butler's own window says.
"Keep What Other Addons Need" on the Pricing page (`sellHoldsSisterKeeps`,
off unless ticked since the owner asked the same day; `Config:SisterKeepsOffOnce`
turned off the true the first default saved, once, `sisterKeepsOffOnce`;
never rename either). Gear Equipment calls an upgrade
for another character (its `alt`) is held only while "Keep Upgrades for
Alts" is ticked (`sellHoldsAltUpgrades`, off unless ticked, the owner
2026-10-16, never rename it). Tested in
`tools/test_sisterkeeps.lua`. If a sister changes a call, change this file
too.

Also from the sisters (2026-10-16): the Gather tab's tooltip says how fast
you farm a material and how long the rest would take (`CraftOrFarm:PaceOf`,
the Your time view's Farmer call), and crafted gear that's an upgrade for
another of your characters says so after its name on the Profit, Level Up
and Queue tabs (`Upgrades:AltFor`, `AltText`, `WithAltText`, from
Equipment's `Butler:Advise` `alt`; off with the upgrade arrows; tested in
`tools/test_altupgradecrafts.lua`). Those lines show only while "Show
Equipment Upgrades" is ticked (the owner, 2026-10-17): a box at the right
of the Profit and Level Up switch rows (`spec.corner` in
`RecipeBookView.WithSwitch`) and after the Queue's heading, all one saved
value (`showAltUpgrades`, off unless ticked, never rename it;
`Upgrades:ShowsAlts`, `SetShowsAlts`, `CreateAltCheckbox`), shown only
while Equipment is loaded.

## Craft First on the Sell list

A player's Truesilver Ore kept coming up on the Sell tab while Butler said
smelt it (2026-11-17). The owner said build it, off unless ticked, so
nothing new keeps an item off the auction house by itself.
"Craft First:" on the Pricing page, under Keep Upgrades for Alts, saved as
`sellHoldsCraftFirst` (never rename it). While ticked,
`SisterKeeps:CraftReason` asks `Butler:CraftFor` (the same check Butler's
Craft group uses: recipes the character playing knows, the made item's best
price less other materials) and holds the whole stack when one made is worth
more than one listed brings after the cut (`Profit:NetFromListing`). The row
shows dimmed, "Worth more as <item>: <money> each", and its own List button
still lists it; List all and List Next skip it. Works without Butler and
without Keep What Other Addons Need. Tested in `tools/test_sisterkeeps.lua`.

### Queue From Sell List

The owner said build it (2026-11-23, from a mockup). "Queue From Sell
List:" sits under Craft First, saved as `sellQueueFromList` (off unless
ticked, never rename it), greyed while Craft First is off. `SisterKeeps:Hold`
gives a third answer, "craft", when Craft First kept the row, and Posting
marks the line `craftHeld`. On such a row the drawer shows a gold Queue
button where the amount box sits (`PostPanel:CraftToQueue`, the count from
`Butler:CraftFor(itemID, count).crafts`), "Queued" with a check once
`Queue:Find` holds that many. Queue All (%d) shows left of List Next only
while some row can still be queued; a recipe two rows share is asked once,
for the most either makes, through `Butler:QueueCraft` (`Queue:Ensure`
tops up, never doubles), as Butler's own Queue button does. Queued rows
stay held. The row button's word is the key `Queue##sell`, since "Queue"
already names the Queue tab (a noun in German). Tested in
`tools/test_sellqueue.lua`.


## Keep on this character

A player asked (2026-10-18, the owner said build it):
the Sell list's x hides an item on every character, so there was no way
to keep a few potions on one character and sell the rest on another.
Right-click a row on the Sell list (`UI/KeepBox.lua`, the house frame,
Save and Keep All) to keep a number of it on the character playing;
Settings, Queue page, KEEP ON THIS CHARACTER lists them with Clear.
`Logic/KeepHere.lua` keeps them account wide by GUID,
`keepOnCharacter[GUID] = { [itemID] = count }` (never rename it; a
character whose GUID isn't known reads and writes nothing; 9999,
`KeepHere.MOST`, is Keep All). `SisterKeeps`' keep-here hold takes the
bigger of this number and Butler's own (its `KeepHere:Count`), ticked or
not, and Butler reads this one back the same way, inside a pcall, read
only:

```lua
_G.BlackthornesTS.KeepHere:Count(itemID)   -- how many to keep here, or nil
_G.BlackthornesTS.KeepHere.IsAll(count)    -- true for Keep All
```

Keep both stable; if one changes, change Butler's `Logic/KeepHere.lua`
too. Tested in `tools/test_sisterkeeps.lua`.

The keep holds for crafting too (a player, 2026-11-28: 3 Gold Power Cores
kept in the bank, and the queue and Take from bank still used one).
`KeepHere:Kept(itemID)` is the bigger of this number and Butler's
`KeepHere:Count`; `KeepHere:Spare(itemID, bags, bank, mail)` takes it off
the bank first, then the bags, then the mail. The shopping list (its
`inBags`, `inBank` and `have` are past the keep), sub-craft sizing,
`Queue:HeldBy` for the character playing, `Butler:FromBank`, the mail
plan's spare count and the holder for another character's craft read it.
Tested in `tools/test_keepbanked.lua` and `tools/test_butler.lua`.

For your own crafts the keep holds nothing (a player, 2026-11-29: 12
Elemental Fire kept through Butler, all in the bags, and the list said
Have 0, buy 4; the owner, the same day: kept items in the bank count too).
The keep only stops an item leaving the character. `KeepHere:ForCrafts`
hands back the bags, bank and mail whole. The shopping list, sub-craft
sizing (`SpareOwned`), `Queue:HeldBy` for the character playing and
`Butler:FromBank` for its own crafts count every one. Mailing to another
character (the mail plan's spare count, the holder for another
character's craft, a mail job from the bank) still reads `Spare`, which
holds the keep. Butler's `Errands:PastKeep` holds the keep only for
Restock's mail wants, not Tradeskills' craft wants.

With "Keep Kept Items Out of Crafts:" on, `SpareOwned` holds the keep
back through `KeepHere:ForCrafts`, as the shopping list does (a bug pass,
2026-12-01). It had counted the kept items whole, so the queue made no
sub-craft for a kept part while the list said to buy one.

## Goblin Gold

The owner said build it (2026-10-17, from a mockup): a small bar on
screen with the gold on every character of this realm and side, and a
goal cheered a tenth at a time. Off unless ticked. `Logic/GoldGoal.lua`
adds it up from `ns.db.characters` (the character playing at `GetMoney`,
the rest as last seen, one character under two records once through
`Characters:Same`, the other account's characters counted; guild data
never), keeps the goal in `goldGoals[realmKey] = { goal, setAt, best,
reachedAt }` (never rename it) and cheers once each time `best`, the
highest tenth reached, moves (a goal starts at the tenth you are on, so
a dip and a climb back cheers nothing). A cheer waits while you fight,
at the auction house or with a game panel open (`GoldGoal:Busy`).
Today, this week, the best day and where most of it came from are
`GoldLog`'s, gold moved between your characters left out; new gold
floats up off the bar from `GoldLog:Record` (`GoldGoal:OnRecord`), never
a transfer. `UI/GoldGoal.lua` draws it: the total counting up, a fill
with lit ticks, coins and a line at each tenth, a window at the goal with
how long it took and a box for the next, the hover card listing every
character in dark glass, drag to move, its own size grip. Sounds are the
game's own by ID. Settings, Look page, GOBLIN GOLD ("Gold Tracker:",
"Gold Goal:", "Gold Tracker Place:") and "Goblin Gold:" under SOUNDS;
`/bts gold [on|off|goal N|reset]`, and `/bts gold test [goal|float]`
(typed only, not in the help line) shows a cheer without saving anything.
Saved, account wide, never renamed: `goldTracker` (off unless ticked), `goldTrackerSound`,
`goldTrackerScale`, `goldTrackerX`, `goldTrackerY`. "Count Gold On:" (a player asked,
the owner said build it, 2026-10-21) picks All Characters or This
Character (`goldTrackerCount`, "all" unless picked, never rename it):
counting one character, `GoldGoal:Members` keeps only the one playing and
its goal is its own, by GUID in `goldGoalCharacters[guid]` (the same
fields; never rename it), so the realm's goal stays as it was. Today,
this week and the sources stay the realm's, since `GoldLog` is per realm. Like every cheer, it
is never announced. Tested in `tools/test_goldgoal.lua`.


A new goal after the cheer (a player lost the Goal reached! window to
Escape, the owner said build it from a mockup, 2026-11-14): the cheer
window only cheers now (its Next Goal box is gone, a Done button closes
it). When it closes and the goal is still the one reached, a small
Goblin Gold window under the bar (`GoldGoalUI:AskNewGoal`, `ShowAsk`)
says "You reached your goal of 500g." with Set New Goal and Not Now; Set
New Goal shows "New Goal:" (filled from `GoldGoal:NextGoal`) with Set and
Cancel. It is not in UISpecialFrames, so Escape leaves it, and it waits
out `GoldGoal:Busy`. Right-click the bar opens the RowMenu (GOBLIN GOLD,
Change Goal), the same window with "Your goal now: 500g". No new setting
or saved key. Tested in `tools/test_goldgoalnewgoal.lua` and
`tools/test_goalreachedwindow.lua`.

The goal with no realm to be told (a player's report, 2026-12-10). With
Forever's blank realm name, a character on a server none of the account's
others are on gets "UnknownRealm-<side>" from `Config:GetRealmKey()`, and
`GoldGoal:Record` refused it, so Gold Goal: on All Characters saved nothing
and the bar stayed on "No goal yet". `GoldGoal:RealmGoalKey` now keeps
Config's key while it reads whole, else builds it from the realm and side
the character's record names (so a side read blank for a moment is not
filed under "Neutral"). With no realm at all the total counts only the one
playing, so the goal goes in `goldGoalCharacters[guid]`. No new saved key.
Tested in `tools/test_goldgoalrealm.lua`.

The Sales tab's gold chart under This Character (a player's report,
2026-11-09): its bars and key now follow the pick too. `GoldLog:Record`
also adds each change under the playing character's GUID in
`goldLog[realm].sourcesByCharacter[guid] = { hours, days }` (same bucket
shape, pruned the same; never rename it), and `GoldLog:Bins(..., who)`
reads it when `who` is "character". Days before this update show nothing
there. Untagged gold at the mailbox that matches an inbox amount takes
that mail's kind (`GoldLog:MailMatch`: sold is an auction sale, outbid
an auction buy, your own character a transfer); two kinds with the same
amount stay Mail. Tested in `tools/test_goldlog.lua`.

Where the gold came from (the owner said build it, 2026-10-20, from a
mockup whose words he approved): the hover card ends with THIS WEEK
(Quests with how many were handed in and gold each, Mobs with kills and
gold each counting their loot, "Their loot is worth", Auction sales and
Vendor sales) and ALL TIME (Quests done, Mobs killed, Gold from quests,
Gold looted). `GoldGoal:Sources` reads `GoldLog`'s week by source,
`GoldLog:QuestsDone` (every hand-in counted from this update, in
`goldLog[realm].questsDone[YYYYMMDD]`, never rename it) and the game's
Statistics (`GoldGoal.STATISTICS`, `GoldGoal.Statistic`: a statistic the
client does not give is left out; `/bts probe` has a "statistics" line).
Kills and loot worth are Blackthornes Farmer's, inside a pcall, read only:

```lua
_G.BlackthornesFarmer.Stats:KillsAndLoot(7)   -- { kills, loot, coin } over the last 7 days
```

Without Farmer the Mobs row is its gold alone. If the call changes, change
`GoldGoal:Sources` too. `UI/GoldGoal.lua`'s `GoldGoalUI.SourceLines`
builds the rows. Tested in `tools/test_goldsources.lua` and
`tools/test_goldlog.lua`.

Goal and Left under the bar (the owner asked, 2026-12-05, from a mockup):
"Goal: 200g" on the left and "Left: 49g" on the right, as Label: Value in
the small size, in the space under the bar, so the bar keeps its 270 by 78
size. At the goal the right side says "Goal reached!" and Left: hides; with
no goal only "No goal yet. Set one in Settings." shows. The hover no longer
repeats these. Tested in `tools/test_goldgoalmotion.lua`.

## The public price API

The owner said yes (2026-10-12) to a documented price call for other
authors' addons. `Logic/PublicAPI.lua` sets `_G.BlackthornesTS_API` with
`version` (1), `GetPrice(item)` (`Prices:GetValue(id, "market")`, copper or
nil) and `GetPriceAge(item)` (`Prices:GetAge`, seconds or nil); `item` is
an ID or a link, and neither ever raises. The README's "For addon authors"
section documents it. Other people's addons read it, so never rename or
change these; a new call raises `version`. Tested in
`tools/test_publicapi.lua`.

## Sending data to Blackthornes

The owner said build it (2026-10-18), as Farmer's "Sending drops to
Blackthornes": players can opt in to send what their disenchants gave
(`disenchantLog.items`: casts and each material's times and total) and the
skill each recipe needs on Forever (`recipeSkills`, the number only) to his
characters. Prices are never sent. Off by default (`shareData`, never
rename it), never announced: one tick box on the About page of Settings,
"Share your data with Blackthornes to improve the Tradeskills AddOn.", no
hover, only on North American clients (`Contribute:InRegion`,
`GetCurrentRegion` 1 or 110, else `GetCurrentRegionName` "US"), and
`/bts share data on|off|log` (typed only, not in the help line).
`Logic/Contribute.lua` whispers a hello (`Q<id>:<hash>`) over Comm to each
name in `Contribute.RECIPIENTS` (full names, only in code, never shown; the
same three as Farmer's and Equipment's lists, change all three together) 30 s after login and
every five minutes (the owner, 2026-10-26). Only those characters ask
(`R<id>`), one sender at a time, the next as soon as one is done (or given
up after `SYNC_TIMEOUT`), each at most every five minutes, and the sender
answers only a recipient asking for its own id, at most every `SEND_GAP`.
The sender builds and hashes its table at most every `PAYLOAD_KEEP`
(`Contribute:Built`, kept per id; the hello and the answer send the same
build, so a hash a recipient heard always matches what it then keeps), and
the receiver waits `SYNC_TIMEOUT` (30 minutes, a big table takes a while
at Comm's pace) before giving one up. The table (`K`) is checked by `Contribute:Clean` and
kept apart on the receiver in `sharedData[id] = { at, hash, disenchants,
skills }`, each sender's newest replacing the last (at most `MAX_SENDERS`);
it never joins the receiver's own logs. A chat line, a sound and a screen
line say "Got disenchants and recipe levels from NAME.", and `sharedDataLog`
(`/bts share data log`, the newest `LOG_KEEP`) keeps who sent. Never rename
`shareDataId`, `sharedData` or `sharedDataLog`. Nothing is folded into the
shipped data yet. Tested in `tools/test_contribute.lua`.


## Sharing between accounts and with a guild

Asked 2026-10-07 (on Discord, the owner agreeing). Over addon
messages (`Core/Comm.lua`, prefix `BTSshare`):

- `Logic/AccountLink.lua`: the player names characters on another account
  of theirs (`linkNames`); both sides must name each other. Their
  characters arrive as ordinary `characters[guid]` records marked
  `linkedFrom` (never rename it), so everything that reads alts (Farmer
  aside, Equipment's crafting included) sees them. A copy never replaces
  one of the account's own characters and is never sent on. Their
  listings (Share Auctions) come under the sender's realm key, which on
  Forever names another server for each account (see the realm fix in
  1.9.7), so `AccountLink:Accept` files a realm that matches ours by
  `RealmKey` under our own `GetRealmKey()`, where Keep in stock reads it
  (`OurRealmKey`); `FileListings` moves ones saved before, at login
  (2026-11-05, a player's report). Account link never sends price scans:
  prices cross accounts only through guild or realm prices.
  Share Craft Queue (the owner, 2026-11-07, a player with three accounts):
  `linkShareQueue`, off unless ticked, never rename it, never announced.
  Ticked, each own character's payload carries `queueNeeds`
  (`AccountLink:QueueNeeds`: what its queued crafts use, less what it
  makes and `Queue:HeldBy`; at most `MAX_NEEDS` items) and `mailAt`.
  The receiver keeps `queueNeeds` only while its own tick is on
  (`CleanNeeds`), and `QueueMail:LinkedNeeders` adds those characters
  (same realm and side, never the one playing) to `GetDeliveries`, less
  `InFlight` to them, so Butler's Advise and Jobs mail steps follow.
  Never relayed. Tested in `tools/test_linkqueue.lua`.
  Share Sales (the owner, 2026-11-07): `linkShareSales`, off unless ticked
  on both sides, never rename it, never announced. Ticked, each own
  character's payload carries `sales` (`AccountLink:OwnSales`: its own
  `mailLedger` entries of kind sold, expired or removed, never `linked`
  ones, never the buyer, the newest `MAX_SALES`, by realm key). The
  receiver keeps them apart in `linkedSales[realmKey][guid] = { at,
  entries }` (never rename it), filed by `OurRealmKey`, cleaned and
  deduped (`CleanSales`), each marked `linked` with `who` the sender's
  GUID, replacing what that character sent before; only while its own
  tick is on, and dropped by `Forget` and `Recipes:ForgetCharacter`.
  Ticking it calls `AccountLink:AskAgain` (clears `linkHash` so the
  partner resends). `Mail:Entries()` (kept by a key with `salesVersion`)
  merges them by time into what the Sales tab (summary, By item, Recent
  sales), `MethodProfit`, `ItemStats` and the Stats tab read; anything
  that writes, and stock decisions (Demand, SellOut, lists), stay on
  `GetLedger`. A linked entry is never rolled up. A new sale does not
  wait for the ten-minute `Check` (the owner, 2026-11-07): when
  `Mail:Reconcile` writes a ledger entry it calls
  `AccountLink:SalesChanged(guid)`, which, while the tick is on, calls
  `AccountLink:SendSoon(guid)`. That marks the character and sends a
  manifest of only the marked characters (`Manifest(only)`) to online
  partners `SOON_DELAY` (5) seconds after the last call, a burst going
  as one, never later than `SOON_MOST_WAIT` (30) after the first. Offline
  partners are left to the usual check. `SendSoon` is the reusable way to
  send any one character's change quickly. Tested in
  `tools/test_linksales.lua`.
  Share Shopping Lists (the owner, 2026-11-07, quick build): "Share
  Shopping Lists:" under YOUR OTHER ACCOUNT, `linkShareLists`, off unless
  ticked on both sides, never rename it. Only the account's own lists
  (name, item IDs, want, have) and its craft queue's list
  (`ShoppingLists:QueueLines`) go (`AccountLink:OwnLists`, at most
  `MAX_LIST_ITEMS`), never what it took from a partner, so nothing is
  relayed. The manifest carries their hash under `lists`
  (`AccountLink.LISTS_KEY`; "off" while unticked; older versions skip the
  key, it is no GUID); a new hash is asked for with V and answered with U
  `{ hash, data }`. The receiver keeps them, only while its own tick is
  on, in `linkedShoppingLists[partner name key] = { from, at, hash, lists,
  queue }` (never rename it; `CleanLists` strips colour codes, junk and
  bad counts), dropped when either side unticks (`ListsTicked`,
  `DropLists`, an "off" hash) or by `Forget`. `ShoppingLists:Linked()`,
  `LinkedList(key)` and `LinkedLines(key)` show them read only, keyed
  `link:<partner>:q` and `link:<partner>:<n>`, named "Craft queue (NAME)"
  and "LIST (NAME)", at the end of the Lists view (Search works, no
  tools, "Other account has N, needs M"), and Snipe's My Lists takes what
  they still need. A list change (`ShoppingLists` `Changed`, not `Touch`)
  or `Queue:Notify` calls `AccountLink:ListsChanged`, which uses
  `SendSoon(LISTS_KEY)`, so it goes in about 5 s. Tested in
  `tools/test_linklists.lua`.
  Prices across the link (the owner, 2026-11-07): no tick box; whenever the accounts name
  each other (`AccountLink:PricesOn`, `linkNames` set) each one's own scan
  prices for its realm and side (market, cheapest listing, when seen, up
  to `PRICES_USE_FOR` old) go across. The manifest carries `prices`
  ("<last scan b36>@<realm key>" or "off"); E asks for what was seen
  after a time, O is one plain batch, each complete in itself and at most
  255 bytes, taken only `PRICES_TAKE_FOR` after asking. Never a price
  taken from a partner, the guild or the realm, so nothing is relayed.
  Kept in `linkedPrices[realm key][partner key] = { at, count, items }`
  (never rename it), pruned after `PRICES_KEEP`. `Prices:GetValue` uses
  `AccountLink:PriceFor` before the guild and realm, when it was seen
  after this account's own record. A scan finishing (`WatchScans`) sends
  in about 5 s (`SendSoon(PRICES_KEY)`). The Sharing status adds "N prices
  from their scan AGO". Tested in `tools/test_linkprices.lua`.
  The tooltip shows it too (2026-11-18, players on two EU accounts said
  sharing did nothing): its Auction value and Lowest posting read only
  this account's scans (`GetScanValue`), so an account that never scans
  said "not scanned yet" on every item it was sent. Now
  `Prices:GetLinkedValue(itemID, which)` (the partner's price and when,
  only when newer than this account's own) feeds both `GetValue` and the
  tooltip, with its age once past the stale setting. Guild and realm
  prices still stay off the tooltip. Tested in `tools/test_itemtooltip.lua`
  and `tools/test_linkprices.lua` (also two accounts with different
  server names for one realm).

- `Logic/GuildPrices.lua`: on by default since 2026-10-07 (`guildPrices`). Guildmates'
  prices are kept apart in `guildPrices[realm][itemID]` and only fill gaps
  in `Prices:GetValue`: an item never scanned, or one gone stale while
  theirs is newer. So Farmer's `GetValue` can now answer from a guild
  price unless the player turned it off; still copper or nil.
  Catching up (a player's report, 2026-10-22): `ASK_AFTER` seconds after
  login a guildmate sends `G<newest scan held>`, and anyone whose own scan
  is newer (under `ANSWER_SCAN_AGE`) waits, the newer the sooner, and sends
  it again unless another scan went out since (`OnAsk`, `Resend`, at most
  every `ANSWER_EVERY`). "Guild Status:" on the Sharing page is
  `GuildPrices:Status()`, from the save (`guildPricesSent` now keeps
  `count`). Comm sends 8 in a burst, then one a second.

TradeSkillMaster (a player asked, the owner agreed 2026-10-12 and said TSM
may be named in public for this, a second exception beside TomTom):
`Logic/TSMPrices.lua` reads `TSM_API.GetCustomPriceValue("DBRecent" or
"DBMinBuyout", "i:<itemID>")` (DBMarket before 2026-11-13) inside a pcall, no TOC dependency, kept 60 s
an item. `Prices:GetValue` asks it only when neither your scans nor guild
prices have the item ("rival" never). "TSM prices" on the Sharing page
(`tsmPrices`, on unless unticked, never rename it). So Farmer's, Equipment's
and Butler's `GetValue` can answer from TSM too; still copper or nil. TSM's
prices come from its desktop app, which may not cover Forever's realms; then
it answers nil. Tested in `tools/test_tsmprices.lua`.
Prefer TSM Prices (a player asked, the owner said build it from a mockup,
2026-11-12): "Prefer TSM Prices:" under OTHER PRICE ADDONS on the Sharing
page (`preferTsmPrices`, account wide, off unless ticked, never rename it;
greyed while `tsmPrices` is off). Ticked, `Prices:PreferredTSM` gives TSM's
price in `GetValue` once your own scan of the item is an hour old
(`Prices.TSM_WAITS`, `Prices:ScannedLately`; the owner, 2026-12-22, after a
player's craft costs stayed at TSM's day-old price minutes after a scan. It
waited 4 hours at first, then 1 hour, then from 2026-12-04 not at all).
Under an hour the switch changes nothing for that item; a scan that found
none listed doesn't count, and a random suffix goes by its own reading.
`Prices:TouchWhenHourOld` counts a price change as each reading's hour is
up, in steps of 5 minutes (`WaitForHours` at login). Then
the other account, guild, realm and Auctionator are not asked. A price set
by hand still applies; "rival" never comes from TSM; no TSM price, the usual
way. Hover: "Uses TSM's price once your own scan is an hour old.
Posting prices still come from your scans." No status line. Never word it as
one source going first. Tested in `tools/test_prefertsm.lua`.
Butler's answer (2026-12-04, a player's report): while TSM's price stands in
for a scan (`Prices:GivesWayToTSM`), `auctionNow` is nil. It used to come
from that scan until it was stale, and Butler takes the higher of the two
and waits on a lower one, so the old scan still set its price. The switch
saves through `Prices:SetPrefersTSM`, which counts a price change
(`Prices:Touch`), as the TSM Prices switch does now, so Butler judges again.
Tested in `tools/test_prefertsmbutler.lua`.
Random greens (2026-12-05, a player's report): ticked, TSM's price stands in
for a suffix's own scan too, in `GetLinkValue` and `GetSuffixOwnValue`, and
`auctionNow` is nil for a suffix copy as for any other. A price set by hand
still applies, and posting still undercuts the suffix's own listing. Off,
the suffix's own price stands as before. Same test file.

TSM Price Source (a player asked, the owner said build it, 2026-11-13):
"TSM Price Source:" under Prefer TSM Prices on the Sharing page, a text
box (`tsmPriceSource`, account wide, nil or empty for DBRecent, the
owner's pick the same day; never rename it; greyed while `tsmPrices` is
off). It names the price TSM's "market" read uses
(`TSMPrices:MarketSource`): DBMarket, DBMinBuyout or a TSM custom price.
A source `TSM_API.IsCustomPriceValid` refuses, or one that gives no price
for an item, falls back to DBRecent, and an item DBRecent has no price for
reads DBMarket quietly (`FALLBACK_SOURCE`), so a price never goes blank;
"min" and "lowest" stay DBMinBuyout. Under the box, while refused: "TSM
doesn't know that price. Using DBRecent." (`SourceRefused`). Saving calls
`TSMPrices:Forget()`. Farmer has the same box and key on its Loot page.
Tested in `tools/test_tsmprices.lua`.
TSM BoE Price Source (a player asked, the owner said build it and named it,
2026-11-14): "TSM BoE Price Source:" under the TSM Price Source box, a
second text box for gear that binds when worn (`TSMPrices.IsBoEGear`: item
class 2 or 4, bind type 2; `tsmGearPriceSource`, account wide, nil or empty
reads the TSM Price Source; never rename it; greyed with the other box).
`TSMPrices:GearSource`, `GearSourceRefused`. A gear source TSM refuses, or
one with no price for an item, falls back to the TSM Price Source; gear
whose bind type the client hasn't loaded yet reads the TSM Price Source
and isn't kept. "min" and "lowest" stay DBMinBuyout. Farmer has the same
box and key on its Loot page. Tested in `tools/test_tsmprices.lua`. Not
yet seen in game.
TSM Sold a Day (a player asked, the owner said build it from a mockup,
2026-11-16): "TSM Sold a Day:" under TSM BoE Price Source on the Pricing
page, a tick box (`tsmSoldPerDay`, account wide, off unless ticked; never
rename it; greyed while `tsmPrices` is off). Hover: "Takes the Sold a day
number on item tooltips from TSM." (the owner had a second sentence about
the region taken out). `TSMPrices:SoldPerDay` reads `DBRegionSoldPerDay`
(`SOLD_SOURCE`), not rounded, kept 60 s; the tooltip's Sold a day then says
"about N (from TSM)", and falls back to "(from your scans)" when TSM has no
number. Listed now and Last 7 days stay on the player's scans. Tested in
`tools/test_tooltipsales.lua`. Whether TSM's Forever
data carries DBRegionSoldPerDay, and its scale, are unconfirmed.
Auctionator comes after TSM (the owner said yes and allowed naming it,
2026-10-12): `Logic/AuctionatorPrices.lua` reads
`Auctionator.API.v1.GetAuctionPriceByItemID("Blackthornes_TS", itemID)`
the same way, one price for market, min and lowest. Its price is the
player's own scans, so it has Forever prices (other Forever addons read the
same call). A stale price of your own also gives way to it when Auctionator
saw the item a whole day later (the owner said yes to a player's idea,
2026-10-22; `AuctionatorPrices:NewerThan`, from
`Auctionator.API.v1.GetAuctionAgeByItemID`, kept 60 s), as guild and
realm prices may; only for a stale price neither of those replaced. "Auctionator prices" (`auctionatorPrices`, on unless unticked,
never rename it). Tested in `tools/test_auctionatorprices.lua`.
"Price Order:" under them on the Sharing page (the owner, 2026-10-26)
picks TSM First (the default) or Auctionator First for items nothing else
has priced (`priceOrder`, "tsm" or "auctionator", account wide, never
rename it; `Prices:Order`, `OrderedOthers`). The stale-price rule above
holds either way. Farmer has the same choice (its `Value:PriceOrder`).

Farmer shares its own counts the same way (2026-10-11): its `Core/Comm.lua`
and `Core/Serialize.lua` are copies of ours (prefix `BFRshare` instead of
`BTSshare`, no test command, listening only while sharing is on), and it has
its own pairing (`shareNames`) rather than reading `linkNames`. A fix to
`Core/Comm.lua` or `Core/Serialize.lua` here belongs in Farmer's too. The
parts of `Comm.lua` that differ are under "Sharing code" in
`Docs/change-checklist.md`.

## Guildmates who can make it

A player asked (2026-10-24) to see, on a craft, who else using the addon
online knows the recipe and whisper them; the owner said guild only, never
the realm. Off unless ticked: "Guild Crafters:" under YOUR GUILD on the
Sharing page (`guildCrafters`, account wide, never rename it).
`Logic/GuildCrafters.lua` talks over `Core/Comm.lua`: a guild hello
(`B<hash>`, `:1` the first a session) 40 s after login and every ten
minutes, a whispered ask (`N`) when the hash is new, and the list whispered
back (`L`, `{ h, r }`, recipe IDs in base 36), each guildmate at most every
ten minutes, answers to a first hello spread over a few seconds. Only names
and recipe IDs go. A whisper is taken only from someone whose guild hello
came first, or in the minute after our own first hello (`OPEN_FOR`), and
once the roster is read only names on it show (`members`); one it shows
offline, or not heard for `ONLINE_FOR`, is dropped. Nothing is saved.
The Profit tab's detail pane lists them under "Guildmates who can make
it:" (`UpdateCrafters` in `UI/Tab_Profit.lua`), a click whispers by full
name (`GuildCrafters.Whisper`). Tested in `tools/test_guildcrafters.lua`.


## Sharing with your realm

The owner asked (2026-10-20) for live prices without an app, a server or a
cost, picked a hidden in-game channel, and said build it from a mockup whose
words he approved. Tradeskills only: Farmer never shares past the guild.
`Logic/RealmPrices.lua`, on unless unticked since the owner asked
2026-10-28 (`realmPrices`, YOUR REALM on the Sharing page, `/bts share
realm on|off`, typed only like guild). Release notes may say it is
there, never that its setting was turned on (the owner, 2026-10-28). Saves made before
kept `false` from the old default, so `Config:RealmPricesOnOnce` turns it
on once (`realmPricesOnOnce`, never rename it); unticked after that stays
off. No price table ships with the addon (the owner, the same day: one
region's prices don't fit another's). When on it
joins a hidden channel for the side (`BTSPrices` plus A, H or N), hides its
join lines, and shares the last scan (Y announce, then Z prices, the guild's
batches) one message every `SEND_GAP` seconds, never in a fight, at most once
an hour, and not when `COVERED_BY` (3) others covered that scan. Kept by a hash
of the sender's name, never the name, in `realmPrices[realm][itemID]` and
`realmPricesSent` (never rename either). Since 2026-11-18 (the owner, in
place of "3 players agree") one player's price is used, the middle of the
last 5 once several sent one, and only to fill a gap after your own scans
and your guild's (`Prices:GetValue`), before TSM and Auctionator. A price
under 5% (`LOW` 20) or over 10 times (`FAR`) the one you know, your own
even if old, else your guild's, is refused (`RealmPrices.TooFar`). Guild
prices the same day: a guildmate's price scanned after your own replaces
it, fresh or not (`GuildPrices:GetValue`'s `since`); the 10x guard against
a fresh price of yours stays. `Comm` hands handlers the
channel's name and target as fourth and fifth arguments. Tested in
`tools/test_realmprices.lua`.
Left by hand (a player's report, 2026-11-06): a `YOU_LEFT` notice for our
channel joins it again `REJOIN_DELAY` seconds later (`OnNotice`), a join
that did not take is followed by `JoinChannelByName` (`triedTemporary`),
and the Settings status says "You're not in the price channel right now."
while it is out (`InChannel`).
Keeps off /1 (a player's report, 2026-11-21): the join waits until the
game's own channels are in (`GameChannelsReady`: another channel listed, or
`GAME_CHANNELS_WAIT` 120 seconds after login with none), never joins inside
an instance, and a game channel's `YOU_JOINED` while it waits joins two
seconds later. When ours sits in front of a game channel (an older login,
or a channel the game remembered), `StepBack` swaps it one place back a
call (`C_ChatInfo.SwapChatChannelsByChannelIndex`) until it is behind them;
with no swap it leaves for the session (`stepAside`). Only Tradeskills joins
a channel: Farmer, Equipment, Pets and Butler share by guild and whisper.
Tested in `tools/test_realmprices.lua`.

## A quick scan when you open the auction house

The owner asked (2026-10-28): with "Auto Scan:" ticked (`autoScan`, on
unless unticked, the auction page), opening the auction house also asks
for one quick full scan when the last scan is over
`Scanner.AUTO_QUICK_AFTER` (15 minutes) old, as well as the old case
(no prices, or prices past `staleAfterSeconds`, which still scans page by
page when it must). `Scanner:ConsiderAutoScan` tries once a visit
(`autoScanTried`, reset on `AUCTION_HOUSE_SHOW`), never in a fight or
while the player is selling. `StartFullScan({ quickOnly = true })` asks
only for the quick scan: nothing while it cools down, no page-by-page
sweep when it goes unanswered or comes back empty (`StopQuickOnly`), and
nothing said in chat (`ReadReplicateResults` speaks through `ns.Debug`).
Never a continuous scan. Tested in `tools/test_autoquickscan.lua`.

A quick scan stopped while it waits is still read (a player's report,
2026-11-22: it stopped, saved no prices and still used the fifteen
minutes). The game counts a quick scan when it is sent, so
`Scanner:CancelScan` keeps `awaitingReplicate` and sets `stoppedWaiting`;
the answer is then read quietly (`quickOnly`), never page by page. An
answer that comes with the auction house shut, or rows cut short by
shutting it, set `replicateUnread`, and `Scanner:ReadWaitingSnapshot`
reads them three seconds into the next visit, within
`Scanner.REREAD_WITHIN` (5 minutes) of asking. Rows the game no longer
hands out stamp no scan. Whether the game keeps the rows after the
auction house shuts is not yet seen in game. Tested in
`tools/test_quickscanwaiting.lua`.

## German translation

The owner said yes (2026-10-12) to German in Tradeskills, after Pets'
pilot and Farmer. Players are told the language as "Deutsch"; the code
names stay `deDE` and `Locale/deDE.lua`.

- **English is the key and the fallback.** `Locale/Locale.lua` (in the TOC
  before `Core/Init.lua`, Pets' file) makes `ns.L`, whose missing keys
  answer the key itself; `L.Format(key, ...)` is `string.format` on the
  translation and puts values named by place (`%2$s ... %1$d`) in order.
  The tests load single files with a stub `ns`, so every file that shows
  text opens with `local L = ns.L or setmetatable({ Format =
  string.format }, { __index = function(_, key) return key end })`.
- **Each translation loads in its own language only** (2026-12-22): its TOC
  line ends in `[AllowLoadTextLocale deDE]`. Before, every login read all
  five and threw four or five away (about 20 ms and 5 MB in the tests' Lua).
  A new language file needs its own mark; `tools/test_languagemarks.lua`
  checks each. A tool or test that reads the TOC must expect the mark after
  the file name.
- **Adding a string:** `L["English text"]` or `L.Format("English %s",
  value)`, a literal where it is written, one whole sentence a key (never
  pieces joined with `..`), both forms for a plural; add its line to
  `Locale/deDE.lua` (informal "du" and the game's words: Auktionshaus,
  Händler, Entzaubern, Herstellen, Liste for the queue, Gewinn, Stufe) and
  run `python tools/check_locale.py` (warns only; keep it at 0 missing).
  `tools/test_locale.lua` loads the locale as a German client.
- **Text compared with text:** a caller that checks a wrapped string (an
  age's "just now", a reason like "need materials") compares it with the
  same `L[...]`, never the English.
- **Left in English on purpose:** slash command words, saved and internal
  keys, mail subjects, anything matched against the client (chat
  patterns, tooltip lines, spell and profession names), data names
  (items, crates and writs, Forever's own items such as Merchant's Favor,
  whose German names nobody has seen), debug and verbose scan lines, and
  the checks players run for a report (`/bts probe`, `perf`, `openprof`,
  `mail`, `disenchant`, `value` and the like; their help lines are
  translated).
- German runs about 30% longer: fixed-width buttons got short German
  ("Los" for Craft, "Kauf" for Buy) or grow to fit; a new fixed width must
  wrap or grow, never end in "...". The Columns menu lowers capital
  umlauts itself, since Lua's `lower()` does not.

## Simplified Chinese, French, Spanish and Russian

The owner asked (2026-10-18) for Simplified Chinese, French, Spanish and
Russian in every addon, after a player asked for Chinese. They work like
German: written by us from the English keys, never from a player's or
anyone else's file (the owner turned down a player's zip for safety).
`Locale/zhCN.lua`, `Locale/frFR.lua` ("tu"), `Locale/esES.lua` (one
Spanish for both Spanish clients: it loads on "esES" and "esMX", neutral
words, "tú") and `Locale/ruRU.lua` ("ты"), each in the game's own words,
listed in the TOC after deDE. Lines shared with the other addons (About,
the sister note, What's New, Settings) use the same wording as theirs.
Forever's own item names and "Overcutting" stay English, as in German.
Talk to the owner about "Simplified Chinese", "French" and so on, never
the codes. Every new string gets a line in all five files;
`tools/check_locale.py` checks them all. Tested in
`tools/test_locale.lua`.

## The house frame (Titanforged)

The owner picked this look for all four addons on 2026-10-04 from two mockups
(the other was "Arcane Glass"). It's the game's own window shape with the
light turned up: a gold metal rim with corner gems, a round portrait with
the addon's emblem, the name on a plate across the top edge, a red close
gem, and tabs hanging below the window. Buttons are raised metal with gold
labels, and the main action is solid gold with dark lettering.

It lives in `UI/Titanforged.lua` (`Titanforged:Dress(frame, opts)`,
`:Opened(frame)`), with the art in `Media/Frame/*.tga`, drawn by
`tools/make_frame_art.py`. Hanging tabs are `CreateTabStrip(..., { hanging =
true })`. Tradeskills got it first. Farmer, Equipment and Pets copy the file,
the art and the tool, changing only `EMBLEM` in the tool (pick, shield,
paw). Glows and glints follow the Window effects setting.

List rows are dark glass (the owner picked it 2026-10-10 over a gold glow
that lit every row): `glass`/`glassAlt` bands in the well with a fine line
under each, `glassHover` and the gold wash only under the mouse,
`glassActive` for the picked row. A gradient that fades goes through
`Theme.LightGradient`, which hides it at 0; faded with SetAlpha alone it
stayed lit on Forever. Equipment's gear window and finder have the same.

## The auction house drawer

The owner picked it from a mockup (2026-10-13), after trying and reverting a
Tradeskills tab under the auction house (#616, reverted in #618; don't
re-offer the tab). `UI/PostPanel.lua` is one drawer beside the auction
window, its full height: the Titanforged plate reads "Tradeskills", its
close gem puts it away until the next visit (`CloseForVisit`), and its
header is `UI/Main.lua`'s auction bar (`UI:GetAuctionBar`, made inside the
drawer, placed by `PostPanel:PlaceBar`): the fold button, "Ready to sell" and
its worth, the scan's status and progress, and Post Crafted and Scan as
quiet metal buttons. Post Crafted is off the header for now (the owner,
2026-10-16): its code stays, and `UI.POST_CRAFTED_BUTTON = true` in
`UI/Main.lua` brings it back. Folded, the drawer is that header
(`PostPanel.FOLDED_HEIGHT`), so Scan stays in reach. Rows are dark glass,
names whole (`Theme.SetRowName`), List quiet metal; the one gold button is
List all at the foot (`PostPanel:ListNext`, one listing a click, most
valuable first of what Sell shows). Beside it on Sell, a Duration box (2, 8 or 24
hours, opening upward) sets the same `postDuration` as the Post tab's. Tested in `tools/test_postdrawer.lua`.


## Fast listing

Players kept asking (the owner said build it, 2026-10-14) for posting
faster than about five seconds a listing. The wait was ours, not the
game's: every click searched for its one item, then asked Yes or No, and
each search and read back counted against `AHQueue`'s budget. The game
only asks for a real click per listing. Now (`Logic/Posting.lua`, "Fast
listing"): List all's first click checks every price on Sell in one
search (`Posting:CheckAll`, `C_AuctionHouse.SearchForItemKeys`, at most
`CHECK_ALL_MOST`), read back by `Posting:OnCheckResults` from the
scanner's browse handler. An item counts as checked (`NoteChecked`,
`IsFresh`, for `FRESH_FOR` seconds; also after any one-item search) only
when the cheapest is someone else's (`Posting.RivalFromRow`) and not under
`CHECK_ALL_FAR_UNDER` of market (a lone low one is the one-item search's to
judge); a copy with a random suffix is never fast. While fresh, a click
(List all, a row's List, Post Crafted, the price editor) calls `Post`
straight away with no Yes/No box (`CanListOnClick`; a listing under what
it cost to make still asks), and `Post`'s guards all still run. List all
passes over an item still being confirmed (`GetNextPostable`'s
`skipSettling`), so nothing goes up twice. Listings close together share
one read back (`ShareVerify`, `NewerVerifying`), and `MAX_CONFIRMING` is
30 (6 until 2026-11-21, see "A steady run of listings" below). Leaving the auction house forgets every check. The button says what its
next click does (the owner, 2026-10-16): "Check Prices - N to list" when
it would only check prices (`Posting:WouldCheckAll`, the same test as
`PostPanel:ListNext`, read again with the wait labels since a check goes
stale), else "List Next - N remaining", and its hover
(`PostPanel.ListNextTooltip`, through the button's `tooltipFunc`) previews
the next stack: item, how many at what price, total, after the cut,
deposit, market, vendor, disenchant, cost to make, then what comes after. "Fast listing" on the
auction page (`fastListing`, on unless unticked, never rename it). Tested
in `tools/test_fastlisting.lua`.

No Yes/No box by default (the owner, 2026-10-28: less in the way). "Ask
Before Listing:" on the auction page (`askBeforeListing`, off unless
ticked, never rename it; `Posting:AsksFirst`) brings the box back as it
was. Off, a click on a checked price lists it (`CanListOnClick`, fast
listing ticked or not, a copy with a random suffix once that suffix was
searched, `checkedSuffix`), and a click on one not checked searches, says
"Click again to list it" and the next click lists; `Post` and
`RefusesEarly` still refuse what the box warned about. "Sell at a Loss:"
(`allowPostingAtALoss`) defaults on the same day, which reaches only new
installs: a saved value is kept. The old `confirmBeforePosting` is still
unread.

A scan's prices count as checked (the owner's report, 2026-11-09: it took
two clicks to list, both saying List, since the auto scan's prices were
never marked fresh and the first click only searched). When a scan commits
prices, `Posting:NoteScanned(itemIDs)` stamps every item it priced through
`NoteChecked`, from both commit paths in `Data/Scanner.lua` (the whole-list
replicate's `CommitScan` and a page by page scan's `CommitBrowseResults`),
so for `FRESH_FOR` (five minutes since 2026-11-12) one click lists at the scan price with no
search and no "Click again". The search for the whole list (`CheckAll`)
stamps `bulkTried` only once the request really goes out, inside its
`send`, never before: one that waited in the queue and was given up asked
nothing, so the next click asks again instead of falling to one item at a
time for five minutes. `Posting:CheckPending(itemID)` says whether such a
search is still queued, or sent and not yet answered within
`CHECK_ALL_WAIT`; `BulkTried` answers true meanwhile, so the label stays
List Next while a check is out. Tested in `tools/test_fastlisting.lua`.

A steady run of listings (the owner asked for faster posting, 2026-11-21;
the cause was traced 2026-11-14 in `Docs/handoff/scroll-to-post.md`): the
wheel or quick clicks listed about seven items in three seconds, then every
click said "still confirming the last listing" for three or four seconds,
again and again. Two things made it: every listing moved the queue's last
send (`AHQueue:NoteSend`), so the urgent read back that confirms listings
never got its 1.2 seconds of quiet until the clicking stopped, and
`MAX_CONFIRMING` was 6. Now a listing calls `AHQueue:NoteListing`
(`lastListing`), which spaces only background requests; urgent ones still
wait on the queue's own sends, the client's "ready" answer and the
allowance. A read of your auctions that went out after a listing was made
and is still being read (`Auctions.sentAt`, `Auctions.READ_FOR`,
`Posting:ReadOutSince`) settles that listing with no second read and no
wait for a newer listing's, so a steady run costs about one read every six
seconds. Tested in `tools/test_poststeady.lua` with the real queue. Not yet
seen in game. Still open from that handoff: List Next spends a click on a
top line whose price is not checked while checked lines sit under it, and
an item nobody else sells still costs a check click and a list click once
the scan is over ten minutes old.

## The mouse wheel at the auction house

A player asked (2026-10-16, the owner said build it, off by default): with
"Mouse Wheel" ticked on the Auction house page (`mouseWheelListing`, off
unless ticked, never rename it), while the drawer shows, wheel up does List
Next (`PostPanel:ListNext`) and wheel down Cancel next
(`MyAuctions:CancelNext`). `UI/AuctionWheel.lua` binds the wheel with
override bindings to two named buttons (`BlackthornesTSWheelList`,
`BlackthornesTSWheelCancel`), so each notch is the click the game asks
for; they go when the drawer hides, wait out a fight, and a flick does one
thing (`AuctionWheel.GAP`). A list under the mouse still scrolls; the
camera does not zoom while it is bound. Tested in
`tools/test_auctionwheel.lua`.

Kept working (the owner's report, 2026-11-07). It used to bind once and trust a flag, so
anything that bound the wheel after it (another addon, the game) took it
until the drawer closed. `AuctionWheel:Holds` asks the game what each
wheel key really does (`GetBindingAction(key, true)` against
`AuctionWheel.ACTIONS`), and `Update` binds again (cleared first, so ours
is newest) when it isn't ours: as the drawer opens, on `UPDATE_BINDINGS`,
`AUCTION_HOUSE_SHOW`, `PLAYER_ENTERING_WORLD`, after a fight, from the
drawer's OnUpdate every `CHECK_EVERY` seconds (`Tick`, only while it
shows) and when Refresh drops a Snipe or Favors view. The drawer counts
only while `frame:IsVisible()` (a hidden One Window used to keep it
bound). While bound, the drawer lists (Sell, shopping, Auctions, Snipe,
Favors, Lists) take the wheel only when they have more rows to show
(`list:WheelPass`, `list.canScroll` in `UI/Widgets.lua`'s scroll list), so a
turn over a short list lists instead of doing nothing.

Every time, on Sell and Snipe (the owner, 2026-11-12: it "still breaks",
and no second price check within five minutes of a scan). Five causes,
all fixed: a long Sell or Snipe list under the mouse scrolled instead of
listing or buying, so while the wheel is ours `AuctionWheel:PassLists`
asks every drawer list to let every turn through (`list:WheelPass(on,
true)`, `wheelPassAlways`; the bar still drags, and the game's own
auction window still scrolls under the mouse); a list built after the
wheel was taken was never told, so `Update` tells them again on each
look; on Snipe a notch down stamped the gap and ate the notch up after
it, so `Turn` lets a turn with no job go before `Ready`; prices were
fresh for only two minutes (`FRESH_FOR` is 300 now); and an item a whole
scan never saw, or a suffix copy, was never fresh, so the first turn
only searched. A whole scan (`NoteScanned(ids, true)` from a complete
browse scan and the quick full scan, `Posting:NoteWholeScan`) makes
everything fresh for `FRESH_FOR` (`Posting:ScannedLately`, read first by
`IsFresh` and `IsFreshCopy`); `wholeScanAt` is kept through
`ForgetChecks`, so closing and opening the auction house inside five
minutes asks nothing. Canceling by wheel was not worked on. Tested in
`tools/test_wheelpass.lua`, `tools/test_auctionwheel.lua` and
`tools/test_fastlisting.lua`.

No search after a recent scan (the owner, 2026-11-23: checking again after a
quick scan slows listing down, Sell tab only): `ScannedLately` now holds for `SCAN_FRESH_FOR`
(900, the quick scan's own wait). It
also reads the saved stamp `Prices:GetLastScan()` (a full scan, or a sweep
that ran to the page limit, for this realm and faction), so a /reload or
relog inside the fifteen minutes still lists on the click. A stamp ahead
of the clock is not trusted. Snipe and the other tabs are unchanged.
Tested in `tools/test_fastlisting.lua`.

Passed over (the owner, 2026-11-08): the Sell list's next stack was picked at the price it was
drawn with, then refused at the checked price (`RefusesEarly`: under the
floor or its cost) or asked about in the box, and it stayed next, so
every click and turn hit it again. Now a refused stack, one the game
won't auction, or one Skipped in the box (not a box replaced by the
next, `reason == "override"`) is passed over for the visit
(`Posting:PassOver`, `IsPassedOver`): `GetNextPostable` and
`GetSummary` skip it. `SetChosenPrice` and `ForgetChecks` (leaving the
auction house) give it another go. A busy auction house, a throttle or a
full queue never passes over. Nothing saved. Tested in
`tools/test_passover.lua`.

The quiet auto scan never holds listing back (the owner's report,
2026-11-09: after the auction house auto scanned, the wheel did nothing).
`ConsiderAutoScan`'s `quickOnly` scan held `isScanning` for up to 30
seconds, and every Posting guard (`CanPost`, `SecondsUntilPostable`,
`WouldCheckAll`, `CheckAll`) refused with "wait for the scan to finish",
so each wheel notch and click was swallowed. They now ask
`Posting:ScanBlocks()`, which is true only for a scan that is not
`quickOnly`; `StartBrowseScan` sets `quickOnly = false`, so a player's own
page by page scan still makes listing wait as before. Tested in
`tools/test_fastlisting.lua`.

## Odd scans and the price floor

A player's Fine Leather Cloak sold for about 10s for days, then one scan saw
only two listed at 150g each, and the usual price jumped to 45g; the price
floor (a fifth of market) then refused to list it at 55s, Sell at a Loss or
not (the owner, 2026-10-28, on Classic; brought to Forever 2026-10-31).
Two fixes: `Prices.Smooth` holds back a scan
whose market value is over `Prices.ODD_RATIO` (3) times above or below the
running one, and after `Prices.ODD_SCANS` (3) such scans in a row the same
way the running value jumps straight there (`record.odd = { up, n }`, also
on suffix entries; never rename it). And `Posting:GetPriceFloor` takes a
fifth of the lower of market and the cheapest listing from a scan under
`Posting.FLOOR_LISTED_FRESH` (a day) old (`Posting.ListedRecently`), so a
price near what others list it for is never called a mistake. A 1 copper
slip is still refused. Saved prices are read as they are. Tested in
`tools/test_oddscan.lua` and `tools/test_ownprice.lua`.

A lone cheap listing on a browse page (a player's report on 1.31.1,
2026-11-17): Wool Cloth said "A vendor pays more: 33c each" while about
27,000 sold near 1s 33c, and Butler said to wait. A browse row is only the
cheapest listing, so one cheap one replaced the rival price on record, and
three in a row made it the usual price. Now `Prices:Record` with no ladder
(a browse row) whose price is over `ODD_RATIO` times under the usual
(`Prices.BrowseLow`) keeps market, `rivalMin`, the ladder and `odd` as they
were, and sets only `min` and `ignoredLow`; it returns `record, "lone low"`.
`CommitBrowseResults` sends such items to `FollowUpOwned` (a search reads
the book and `IsLoneLow` judges it) and does not mark them checked. Every
reading from `Summarise` passes its ladder (empty table when none), so only
browse rows hit this. A browse row far above the usual still counts. And
the Sell list waits instead of sending to the vendor when only today's
price loses to the vendor but the usual one beats it
(`Posting.UsuallyPaysMore`, the same market value Butler's `auction` reads),
with the existing "Waiting, others are selling for less". Tested in
`tools/test_oddscan.lua`, `tools/test_browserows.lua` and
`tools/test_vendorpile.lua`.

## Overcutting

The owner said build it (2026-10-15, from a mockup, and picked the name):
an option to post just under the big stack instead of 1c under a few cheap
listings that sell first. `Profit:Overcut` (asked by `ChooseMarketPostPrice`
for stackable goods only, `status == true`, never a random suffix) walks the
scan's price steps (`record.ladder`, now `Prices.LADDER_STEPS` 10, with
`record.ladderAt` when they were read): the first step after the cheapest
with at least `OVERCUT.WALL_MIN` and `WALL_RATIO` times everything cheaper is
the big stack, and it posts 1c under it (Undercut by) only while the
cheaper ones add up to no more than `Prices:GetUnitsSoldPerDay`, the steps
are under `FRESH` old and still start at the cheapest rival, Demand is not
low and the price is within `CAP` of the scanned market value. Basis
"overcut"; Your auctions calls such an auction "overcut", not undercut
(`MyAuctions:Judge`). "Overcutting" on the Pricing page and beside Hide
losses on Sell (`overcutting`, off unless ticked, never rename it). The
setting's tooltip is `Profit.OVERCUT_HELP`. Tested in
`tools/test_overcutting.lua`.

## Shopping lists

A player asked (2026-10-14, the owner said build it) for named shopping
lists. The auction house drawer's switch is Sell, Buy and Lists
(`UI/ShoppingListsView.lua`): "From your craft queue" first (the Buy view's
items, never saved, Save as a list keeps a copy), then the player's own
lists, each with a gold Search that looks up every item still needed (one
`C_AuctionHouse.SearchForItemKeys` through `AHQueue` where the client has
it, else one at a time with a "Next 2/5" button), and per item how many are
owned, the price, a box for how many are wanted, its own Search and an x.
The foot box adds an item (part of a name in any case, "linen 20", an ID,
or a Shift-click anywhere while a list is open and no chat box is typed in:
`View:TakeItem`, hooked after `HandleModifiedItemClick`, `ChatEdit_InsertLink`
and `ChatFrameUtil.InsertLink`, and from `Widgets.ItemShiftClick`; a player
found Shift-click and part names did nothing, 2026-10-14). Names above the
box come from `ShoppingLists:Suggest` over `BuildNames` (prices, recipes and
their materials, bags, stars, the ledger; only names the client has loaded,
built a slice a frame, kept 60 s), dark glass rows, Up/Down, Tab and Enter;
it also names a new list, renames, shows a list's
copy line (`BTSlist1:<name>:<id>x<want>,...`) or takes a pasted one. Delete
takes a second click. `Logic/ShoppingLists.lua` keeps them account wide in
`shoppingLists = { { name, items = { { id, want } } } }` (never rename it).
Tested in `tools/test_shoppinglists.lua` and
`tools/test_shoppinglistsview.lua`.

Search All and an item's Search wait only for a scan they would cut short
(`Scanner:SearchWouldCutShort`: a page-by-page sweep, or the Scan button's
scan). The auto scan's quiet quick scan reads its own rows, so they go out
beside it. Refusing them then (a chat line only) left the Buy tab empty on
the first visit of a session (a player's report, 2026-12-13; tested in
`tools/test_autoquickscan.lua`).

A search the player clicked for is watched until its answer comes (the
same player, still seeing an empty Buy tab until the auction house was
opened again, 2026-12-13). It used to be sent once and never looked at
again: it waited 8 seconds for its turn (less than the 10 second pause
after the game drops a request, and less than the quick scan's answer, 17
seconds on the owner's realm), a request the game dropped was gone for
good, and another search sent before its answer took the one set of
results. Now `ShoppingLists:SearchMany` waits `SEARCH_WAIT` (30 s) for its
turn, and one item's Search (`UI:SearchAuctionHouse`) the same. Once sent
it is kept as `ShoppingLists.awaiting` until
`AUCTION_HOUSE_BROWSE_RESULTS_UPDATED`, and sent again
(`ShoppingLists:SendAgain`, `SEND_AGAIN_MOST` 2 times at most, through
`SearchMany` so Blackthornes UI hears it again) when the game drops a
request, a search for other items goes out first (`taken`, set by the
watch in `WatchSearches`, only within `RACED_WITHIN`, 2 s, of ours), or
nothing answers for `ANSWER_WAIT` (6 s). A search after the answer, or
later than that while ours is still unanswered, is the player's own and
stays. Not known: whether
the game counts the quick scan as a request that keeps the auction house
busy until it answers. Tested in `tools/test_searchallwaits.lua`, in the
whole addon.

Away from the auction house (a player's report, 2026-11-28: lists could
only be changed with it open): a quiet **Lists** button left of Scan
Auctions in the main window's header, and `/bts lists`, open the Lists
window (`View:OpenWindow`, `ToggleWindow`, titled "Shopping lists", spot
kept as `ts.lists`). There is one set of list pieces: `View:Place` moves
them into whichever frame shows them, and the one before is told
(`opts.onLeave`), so the window closes when the drawer's Lists tab takes
them back (`PostPanel:TakeLists`, `listsSpot`). The drawer only shows or
hides them while it holds them (`View:HeldBy`). At the auction house the
button opens the drawer's Lists tab instead. Search still needs the
auction house and says so. New words: "Make and change your shopping lists
anywhere." and "open your shopping lists". Tested in part 6 of
`tools/test_shoppinglistsview.lua`.

### Easier lists (2026-12-08)

Players found the one foot box confusing (it named lists and added items),
and wanted one button to search a whole list. The owner said yes to the
mockup. New List sits at the top beside Paste a List (New List takes the
spot `placePaste` gives; Paste a List sits left of it); the foot box is
gone. Naming is a `kind = "name"` row: at the top for New List and Paste a
List, in place of the list's own row for Rename and Copy (List Name:, the
box, Make List or Save, Cancel). An own open list ends with a `kind = "add"`
row (Add Item:, the box with names under it, Add); Make List opens the new
list with the keyboard there. One set of parts per row type
(`View.nameHolder`, `View.addHolder`) moves onto whichever list row shows it
(`View:Attach`); a row let go hides them a frame later unless another row
took them (`View:Release`, `View:CheckHolders`). At the auction house only,
an open list has one wide bronze Search All (`kind = "searchall"`, the Buy
tab's words) under its name: Next 2/5 one at a time, Stop while Buy Sets
runs, greyed with nothing left. List rows lost their small Search; item
Search shows only at the auction house. Buy Sets and New List are plain.
`View.mode` is only new, rename, copy or paste now; Shift-click adds to the
open list of your own (`View.open`) unless a list's name is being typed.
Tested in `tools/test_shoppinglistsview.lua` (the flow),
`tools/test_listrowfit.lua` (both rows fit in every language at the window
and drawer widths) and `tools/test_listsets.lua` (row order).

## List rules

The owner said build it (2026-10-19, from a mockup; he approved the words):
a list can carry rules every item on it follows, like a group in other
auction addons. A **Rules** button on each list's row opens "Rules for
NAME" (`UI/ListRulesWindow.lua`, the house frame, dark glass rows): WHEN
YOU SELL Lowest Price, Keep Listed (stacks at a time), Post For, Keep in
Bags (of each); WHEN YOU BUY Most I'll Pay (each); Clear. The row shows
"N rules". `Logic/ListRules.lua` keeps them on the list itself,
`shoppingLists[i].rules = { floor, listed, duration, bags, maxPay }`, and
each list gets a stable `id` from `shoppingListNextId` (never rename
`rules`, `id` or `shoppingListNextId`). None is set on a new list, so
nothing changes until the player sets one. An item follows the first list
on the Lists view that holds it and has a rule (`ListRules:For`, laid out
once per `ShoppingLists.version`). Where they reach: `Profit:ChoosePostPrice`
(Lowest Price, basis "list", unless the Prices tab has the item's own
price: that wins), `Posting:GetPostable` (Keep in Bags, the bigger keep
wins with `SisterKeeps`; Keep Listed against `Auctions:GetOwnPostedCount`,
"Waiting, already N up"), `Posting:DurationFor` (Post For) and
`BuyQuantity:Fill` (Most I'll Pay fills the box only with units at or
under it, `BuyQuantity.UnitsUpTo`). The Sell list tags a row with its list
or "Own price". Tested in `tools/test_listrules.lua`.


## Buy Sets

The owner said build it (2026-11-12, from a mockup whose words he
approved): each open list of the player's own on the auction house
drawer's Lists view gets a foot row, "Spend Up To:" (a money box that
starts empty) and a gold **Buy Sets** button. The list's wants are the
ratio (2 herbs and 1 vial is one set). `Logic/ListSets.lua` reads each
item's live listings through `ns.AHQueue` (`Start`, `ReadNext`,
`Results`), drops listings over Most I'll Pay (the item's own, else the
list rule's `maxPay`) and the player's own (`Usable`), and fits whole
sets under the limit cheapest first (`ListSets.Fit`); when one item runs
short every row drops to match it. The view then shows "Sets That Fit:
N", "Total: X" and a BUY and COST row an item, the next lit with
`glassActive`, Buy then Confirm on each (two clicks:
`StartCommoditiesPurchase`, then `ConfirmCommoditiesPurchase` on the
quote, `Buy`, `PriceUpdated`, `Confirm`); Stop takes the list's Search
button's place. A quote that would push the run past the limit stops it
with "Prices exceed your spend limit."
Done rows read "Got", dimmed; a short item reads "Only N Up" in red.
Buy waits while Snipe is mid-buy (`ListSets:Busy`), and the auction house
closing ends the run. Nothing is saved; the limit lasts the session.
Events go in from `OnEnable`. Tested in `tools/test_listsets.lua`. Not
yet seen in game.

An item sold one at a time on the list (2026-11-24, found reading the
code): Buy Sets asked `GetItemCommodityStatus` with an item ID, which
Forever refuses, so gear read as sold in stacks. Its search answered on
`ITEM_SEARCH_RESULTS_UPDATED`, which nothing read, and the run stopped
with "the auction house is busy" every time. `IsStack` now asks
`Scanner:GetCommodityStatus` first, and `ListSets:SingleResults` takes the
single item answer for an item nobody knows yet: no listings, so no sets
fit, as for any item that can't be bought by the unit. Merchant's Favor
(`FavorsView.Kind`) asks the scanner first as well.

Each wait on a row has its own number (`WaitOn`, 2026-12-25): the wait of a
refused buy used to put the row back to Buy while the next try was being
paid for, so it could be paid for again past the limit.

## Price limits

The owner said yes (2026-10-28) to three limits on a price the player
sets. A "Never below" price on the Prices tab can carry **Highest**
(`myPrices[realm][itemID].high`, copper: never list above it) and **When
Cheaper** (`.under = "wait"`: while others sell under the floor it stays in
the bags; nil lists at the floor, as before). `Prices:GetMyLimits`,
`SetMyHigh`, `SetMyWait`; `SetMine` keeps both when the price changes, and a
"use" price ignores them. A list's rules get the same (`high`, `wait`) and a
Lowest Price as a percent (`floorMarket`, `floorCost`, 1 to
`ListRules.MAX_PERCENT`; one floor kind at a time). % of Cost is the last
craft (`CraftedCost`), else the caller's costing for the item's recipe,
else `Cost:GetMaterialValue` (`ListRules.CostOf`); no base, no floor. Never
rename any of these. `Profit:ChoosePostPrice` returns basis "highest" over
Highest (whole silver for an item auction; one under the floor is left
out) and a 5th return `waits`, never for a "derived" or "uncontested"
price; `Posting:GetPostable` then holds the row ("Waiting, others are
selling for less"), so List all skips it, its own List still lists it and a
typed price wins. `GetValue` is unchanged. The screens (the owner said
build it from the mockup `previews/ts-price-limits/`, words approved,
2026-10-28): the Prices tab's own price shows "Highest:" (gold, silver,
copper) and "When Cheaper:" (List Anyway or Wait) only under "Never
below", and its line adds "Never above X." (`UI/Tab_Prices.lua`, the graph
hangs from `my.foot`); the Rules window (`UI/ListRulesWindow.lua`, now
420 wide) has Lowest Price with a Set Price, % of Market or % of Cost
drop-down (`FLOOR_KINDS`, `PickFloor`), Highest Price and When Cheaper;
the Sell list adds "(the most you set)" to a row at Highest. Tested in
`tools/test_myprices.lua`, `tools/test_listrules.lua` and
`tools/test_ownprice.lua`.

## The fold gem

A player asked, the owner picked the mockup (2026-10-24), in all five
addons: a small gold gem left of a window's red close gem folds the window
down to its plate and opens it back up. `UI/FoldWindow.lua` is the same
file in all five (a fix to it belongs in all five), and so are
`tools/make_fold_art.py` (draws `Media/Frame/FoldGem.tga`; rerun it, never
edit the TGA) and `tools/test_foldwindow.lua`. `FoldWindow:Add(frame,
{ onToggle, canFold })` after `Titanforged:Dress`; it sits on the trim, so
`Titanforged.lua` and `BlizzardLook.lua` are untouched. Folded, the window
keeps its place and width and is `FoldWindow.HEIGHT` tall: the rim, fill
and halo stay (`FoldWindow.Keeps`, by where each lies), the bottom corners
and everything else on it hide and stay hidden while folded, and it can
still be dragged. The gem again, closing it, or opening it by a command or
the minimap button opens it full (`Unfold`). In a fight it will not fold
over a button the game guards. With the Blizzard style it is the game's
own minimize and maximize art when the client has it. Tooltips "Collapse
this window" and "Expand this window"; nothing is saved. Here: the main window (`UI/Main.lua`).


The round button (the owner tapped Build it on the mockup, 2026-11-22, in
all five): the fold gem now folds a window into a round button, the
addon's `Media/Frame/Portrait.tga` ring with its `Emblem.tga` inside
(`FoldWindow.SIZE` 46), on the window's top right corner where the
fold gem is (`FoldWindow.OUT` 8 past it; the owner, 2026-11-22). Opened
from a dragged button, the window's top right corner meets it. The strip and `FoldWindow.HEIGHT` are gone.
Folded, the window stays shown but empty: every region and child hides
(kept hidden by the same hooks as before), it takes no clicks or wheel,
and its name leaves `UISpecialFrames` so Escape leaves it alone. A click
on the button opens it (`Unfold`), at the same size; dragged, the window
opens where the button is and hears its own `OnDragStop`, so it keeps that
spot. The button stays on screen, and a newer one steps down off an older
one it would cover (`FoldWindow.Unstack`, across all five through
`_G.BlackthornesFoldHub`). Saved account wide as `foldedWindows[key] =
true` and the button's spot as `windowSpots["fold:" .. key]` (screen
pixels, like `KeepSpot`; never rename either), through
`SharedWindow.ReadSave`/`WriteSave` (FILE_VERSION 16). Keys are the
addon's folder name, ":" and the `key` given (else the frame's name); the
one window's is `BlackthornesOneWindow` (shared). After a /reload a window
up at login folds again with its button where it was left (the first show
since login only); one not up comes back as a button `RESTORE_AFTER` (2)
seconds after login when an opener was given with `FoldWindow:Opener(key,
{ open })` at load time, else it opens full next time. Opened by a command
while that button waits, it opens full and the button goes. Closing a
folded window (a `Hide` call) opens it full next time. Panels that stay up
(HouseKit `CreatePanelGems`) pass `round = { frame, key, title, pill,
line, onToggle }` and fold the same way (`FoldWindow:Join`). Tooltip: the
window's name in gold (the plate's words or `title`), its own `line`,
"Click to open it again." and grey "Drag to move it."; `pill` is the small
number under it, `FoldWindow:Refresh(frame)` updates both. The one window
uses `MinimapBadge.tga` and "Opens to %s." (the addon picked last); only
the copy that draws it brings its button back. While it folds,
`state.folding` is true and `SharedWindow.Close` does nothing: hiding the
one window's area made each addon's page ask for a close, so the one
window shut and never came back from its button (2026-11-22). A window
closed anyway as it folds opens full instead. Tested in
`tools/test_foldwindow.lua` (the same in all five).

Folded, the window hears no mouse at all (a player, 2026-11-25: the
game's ping said "Can't ping this." over the whole empty one window).
`Deafen` turns off `EnableMouse`, `SetMouseClickEnabled`,
`SetMouseMotionEnabled` and the wheel, and sets `SetHitRectInsets` so no
part of the frame hears the mouse; `Hear` puts each back as it was when it
opens. SharedWindow went to FILE_VERSION 17 so a fixed copy draws the one
window. Tested in `tools/test_foldwindow.lua` (`Catches`).

Here, the main window (opener `Main`), My Auctions (`round` key
`MyAuctions`) and the side panels through `UI/Collapse.lua`: on a house
frame the gem saves its settings key as before and folds the panel into a
round button (`Collapse.round[key]`, full height kept); each time the
panel comes back with its game window it folds again until the button is
clicked.

As a tab in the one window (the Auction House and Crafting tabs) a panel
never folds: `Collapse.Attach`'s `canFold` answers false while
`PostPanel.inOne` or `CraftPanel.inOne`, and `IntoOne` opens a folded one
as a close, so the saved fold still holds beside the game window. In
1.39.0 the sell list folded inside its tab, and the tab showed nothing to
post (a player's report, 2026-11-22). Tested in `tools/test_tabnofold.lua`.

## The Blizzard window style

The owner asked (2026-10-10) for a choice of the game's own look beside
Titanforged, in all four addons. "Window style" in Settings (`windowStyle`,
`titanforged` or `blizzard`, Titanforged by default; read once at login,
so a change waits for /reload, as Text size does). `UI/BlizzardLook.lua`
is the same file in all four (a fix to it belongs in all four): picked, it
lays the game's colours over `Theme.colors` (grey metal, the game's gold,
plain rows with a blue bar for the one picked) and puts out the halos;
`Titanforged:Dress` hands the window to `BlizzardLook.Dress` (silver rim,
a title tab where the plate sits, a silver-ringed portrait and the game's
`UIPanelCloseButton`, with the same trim fields); and the widgets call
`BlizzardLook.Button`, `.Checkbox`, `.Tab`/`.SelectTab` (hanging tabs) and
`.Thumb` (via `Widgets.LightThumb`) to wear the game's own texture files.
It never touches a Blizzard frame. Each file is checked once
(`BlizzardLook.HasArt`); a client without one keeps that widget in the
house look, and `/bts probe` lists what is missing.
New widgets should look right in both styles.

## Reading the probe

The owner asked (2026-10-10) for check results without screenshots, in all
four addons. `ns.KeepCheck(name, fn)` in `Core/Init.lua` runs a check that
prints to chat, keeps every line it prints (colours and links taken out, a
secret value kept as "(secret)") and saves them in the account save as
`lastProbe = { check, at, version, lines }`, replacing the last one; chat
adds "Saved. /reload to write it." It wraps `/bts probe`
(Tradeskills, saved under `BlackthornesTSDB.global`), `/beq probe` and
`/beq arrow check` (Equipment), `/bpet probe` and `/bpet arrow check`
(Pets), and `/farm arrow check` and `/farm gathering check` (Farmer, which
has no probe). None has a Settings button (the owner, 2026-10-23: checks and debug are typed only, so players never see them; `RegisterHiddenCommand` keeps them out of help, Tradeskills' short help leaves them out). Never rename `lastProbe`; a new
check that players run for a report goes through `ns.KeepCheck` too, and a
fix to it belongs in all four.

`/bts tradecheck` (2026-12-21) listens to the next trades with other
players until `/reload`, and saves itself about 4 seconds after each trade
closes: the events in order, both sides' items and gold, the game's own
message, and when the gold and bags change. The other player's name and GUID
are never kept, only that they could be read. Tested in
`tools/test_tradecheck.lua`.

When the owner says "read the probe": he has run the check and typed
`/reload` (or logged out). Read the addon's account save, read only, from
`WTF\Account\<account>\SavedVariables\` (`Blackthornes_TS.lua`,
`Blackthornes_Farmer.lua`, `Blackthornes_Equipment.lua` or
`Blackthornes_Pets.lua`), read only. Read its `lastProbe`: `check` says
which one ran and `at` when; one older than his message means the save was
not written yet, so ask him to `/reload`. Use only the probe lines; never
commit the save or copy anything else out of it.

## Discord

The addons share a Discord server, Blackthornes AddOns (public invite
https://discord.gg/f2geDecrw2, set up 2026-10-05). After a release uploads,
`release.yml` runs `tools/announce_discord.py`, which posts the version's
CHANGELOG section to the server's #announcements through a channel webhook
kept in the `DISCORD_WEBHOOK_URL` repository secret. The owner sets that secret
himself; never ask him to paste the webhook address anywhere. Without it the
step does nothing, and a failed post never undoes the upload. The tool is the
same in all four repos; a fix to it belongs in all four.

Release notes go only to #announcements (the owner, 2026-10-30): the
release workflow no longer posts in #general. `tools/post_general.py` stays
in the repo unused, and the #general paragraph below is history.

The owner asked (2026-10-09) for one post in #general per release too,
and (2026-10-10) for it to be short: a few bullets in plain words, a
sixth-grade reading level, warm, in his voice (short, contractions, no
jargon, no file or setting names, never his name), saying what players will
notice. Each release PR writes the new version's section in `NEWS.md`
(`## X.Y.Z`, like CHANGELOG.md; it never ships) next to the CHANGELOG
section: the bullets, then one line of thanks. After the upload
`tools/post_general.py` scans it with `check_package.py`'s PRIVATE list and
posts it through the `DISCORD_GENERAL_WEBHOOK_URL` secret, which the owner
sets himself, under a line with the addon's name and version (so each
addon's bullets are their own group) and "(full list of changes in
#announcements)". It carries no CurseForge link and no card (link previews
are turned off). No section or no secret means no post.
A player's name never goes in a report (the owner, 2026-10-09): no
CHANGELOG, #announcements post, commit or PR text names a player, and
`check_release.py` refuses a CHANGELOG section that credits one
(`names_a_player` in `post_general.py`). The #general post is the one
exception: its last line thanks, by their Discord name, everyone who asked
for or reported the changes, each name once ("Thanks Ana and Bob for the
ideas and reports!"); leave it out when nobody asked.
The thanks line no longer goes out with the webhook post (the owner,
2026-10-13: thank each player with a real @mention, so they get a
notification): `post_general.py` leaves out the paragraph that starts
"Thanks" (`without_thanks`), and it is posted under the release post
with the mentions once the owner approves the wording. Discord IDs never go in a repo. NEWS.md keeps
the thanks line, by Discord name, as before; ask the owner for any name
that isn't known.
This tool is also the same in all four repos.
Changes to the release posting tools
(like this one) never go in a CHANGELOG, #announcements or #general
section (the owner, 2026-10-10): they are not changes to the addon.

The language is "Deutsch" in every post (the owner, 2026-10-11): a
CHANGELOG.md or NEWS.md section about the German translation or German
clients says "Deutsch", or "Deutsch (German)" where English readers need
the hint, never "German" alone. `tools/check_release.py` warns (it does
not refuse) when this version's CHANGELOG.md or NEWS.md section says
German without Deutsch. This rule is in every addon's notes; keep them
the same.

## What's New

The owner asked (2026-10-12) for the Discord #general post to show in game,
the first time it loads after an update, in one window for every addon.
`UI/WhatsNew.lua` is the same file in all five (a fix to it belongs in all
five), and so are `tools/test_whatsnew.lua`, `tools/make_whatsnew.py` and
`tools/test_make_whatsnew.py`. There is no shared core addon: every copy
signs up in `_G.BlackthornesWhatsNew` as it loads, the first to reach
PLAYER_LOGIN starts the only timer (`WhatsNew.DELAY`, 5 s, never in a
fight), and that one check gathers what is new in all of them. The copy
with the highest `FILE_VERSION` draws the window (first in
`WhatsNew.ADDONS` on a tie); raise it when a change needs the newer copy.

The words are NEWS.md's: it never ships, so `tools/make_whatsnew.py` writes
its newest three sections, bullets only (the thanks line names players and
never ships), into `Core/WhatsNewText.lua` (`ns.WHATS_NEW`; never edit it by
hand). The window shows new features only (the owner,
2026-10-13): a section's
fixes and other changes go under a "Fixes and changes:" line, which go to
Discord but not the window, and every line is plain words with no hype,
no questions to the reader, no exclamation marks and no dashes as
punctuation (the tool notes one that trips `STYLE`). **Every release PR that writes a NEWS.md section runs
`python tools/make_whatsnew.py` too**; `check_release.py` refuses a tag
while the file is behind, and `tools/test_make_whatsnew.py` fails on every
push. The bullets stay in English, also on a German client.

Shown once a version: each addon keeps the newest version shown in its own
account save (`whatsNewSeen`); after an update the sections newer than that
(at most three) show, and an addon that never kept one shows its newest.
"After an update" (`whatsNewPopup`) and "What's New motion"
(`whatsNewMotion`) are on unless unticked, off in all when off in any;
`whatsNewScale` is the size grip's, where the addon has one. Never rename
them. The `whatsnew` command and a Settings button open it any time, with
each addon's newest. It rises in, its divider draws out, each addon's card
slides up with its icon popping and a light crossing it, and the Got it
button glows (one looping animation the game plays, only while it shows);
Motion off lands it all at once.


FILE_VERSION 8 (2026-12-04, the owner's less-clutter pass): no kicker, line
or divider at the top (built but hidden, so older calls still land); the
version is plain grey words after the name, no pill; no glow behind the
icon; the two check boxes are switches after "Show After Updates:" and
"Motion:" labels. The About page (`UI/About.lua`, same in all five):
headings in Title Case one size up, the Ctrl+C help on the Discord box's
hover, each sister's line on its name's hover.

## The About page and the note

The owner asked (2026-10-13) for a note on how the addons are made, once at
the top of What's New and kept on an About page in every addon's Settings.
`UI/About.lua` is the same file in all five (a fix to it belongs in all
five): `About.NOTE` is the owner's wording, a paragraph a key; change it
only when he asks, in all five, with each `Locale/deDE.lua`. `About:Note`
and `About:Info` build the page's two columns (the version, the Discord in
a box to copy, how to report a bug, a thank-you that names no player, a
What's New button and the other Blackthornes addons from
`SisterNote.ADDONS`); each addon's Settings places them on its "about"
page. `UI/WhatsNew.lua` (FILE_VERSION 3) puts the note at the top of the
next window that comes up by itself, alone when nothing is new, then sets
`aboutNoteSeen` in every sister's account save (never rename it); with the
window turned off it waits. Tested in `tools/test_whatsnew.lua`.

One-time cards (the owner, 2026-10-13): an addon can put cards in
`ns.WHATS_NEW_TIPS`, each `{ key, title, icon, paragraphs, hint, button,
run, due }`. The next window that comes up by itself shows each one after
the note, only when `due()` says so (in a pcall), with a button that calls
`run()` and closes the window. Looked at once either way: the key goes in
that addon's account save as `whatsNewTipsSeen[key]` (never rename it), so
a card never comes back; with the window turned off it waits.
`UI/WhatsNew.lua` is at FILE_VERSION 4 for it. Equipment's
`Logic/UpgradeQuest.lua` has the first, for the upgrade quest, due while
it is off.

## The sister note

The owner asked (2026-10-11) for the addons to say, once, which of the
others a player does not have. `Core/SisterNote.lua` is the same file in
all five (a fix to it belongs in all five), and so is
`tools/test_sisternote.lua`. Every copy signs up in `_G.BlackthornesSisterNote`
as it loads; the first to reach PLAYER_LOGIN starts the only timer
(`SisterNote.DELAY`, 8 s, no ticker), and that one check prints one line for
all of them: the sisters not installed (`C_AddOns.DoesAddOnExist`, else
`GetAddOnInfo`'s "MISSING"), each with what it adds. One installed but
turned off is never named. Once per account: what it named is kept in every
loaded addon's account save as `sisterNoteTold[folder] = true`, so only a
sister never named before (one released later) brings it back. "Sister
addons" in Settings (`sisterNote`, on unless unticked) and the `sisters`
command on each addon: off in any is off in all, and changing it writes all.
Never rename `sisterNote` or `sisterNoteTold`. A new addon goes in
`SisterNote.ADDONS` in all the copies. It names only our own addons.

## One look across the addons (the house kit)

The owner said build all of it (2026-10-29), from the unified look's
mockups (22 cards and 9 fixes, `reviews/unified-ui/` in the project
files). These files are the same in all five addons; a fix to one
belongs in all five:

- `UI/HouseKit.lua`: `Widgets.CreateViewTabs(parent, tabs, onSelect,
  opts)` (small tabs on top of a list, one a view: Tradeskills' My Crafts
  and Your Time, Farmer's This Session and Overall; each as wide as its
  words, never cut), `Widgets.CreateChip` (the filter chip),
  `Widgets.CreateEmpty` (the emblem faint, one short line, a gold button
  when there is a next step: "Clear Search", "Show All") and
  `Widgets.CreatePanelGems(header, { onFold, onClose })` (the gold fold
  gem and red close gem for panels that stay up while you play; folded,
  only the header shows; nothing saved).
- `UI/RowMenu.lua`: a right-click on any row opens its menu, what a click
  does first, then the rest. Shift-click and Alt-click still work; what
  the game guards (a craft, a cast, a sale) stays a button.
- `UI/Notice.lua`: one note slot under the top of the screen for every
  addon (`ns.Notice:Show(text, { icon, hold, key })`, signed up in
  `_G.BlackthornesNotice`), so two notes never land on each other.
- `UI/SharedChoices.lua`: Text Size, Window Style, Effects, Use TomTom,
  Guide Me and Arrow Size, changed in one addon, are written to every
  loaded addon (`_G.BlackthornesSharedChoices`); each keeps its own saved
  key and name, and nothing moves until the player changes one.

The rules that came with it:

- A list's footer is a count or a result on the left and the version on
  the right, nothing else. What a click does is the last line, dim, of
  the row's hover. Settings' footer reads "Changes save as you make them."
- Settings: the General page holds the look (Window Style, Text Size,
  Effects, Combine Addon Buttons), TRANSPARENT and ADDONS; Settings is
  the last tab, flush right.
- Rows are one line: a second line under a name moves to the hover.
- A sort picked by a column heading lasts the session; nothing is saved.
- Buttons are Title Case ("Show the Way", "Queue It", "Got It"), and
  "Show the Way" is our map marker and the arrow (TomTom when picked).
- Buttons out on the screen on their own wear the gold plaque
  (`UI/Plaque.lua`).

Tradeskills' part (2026-10-29): the Profit and Level Up switches and the
auction drawer's Sell, Buy, Lists, Auctions and Favors are view tabs
(`RecipeBookView.WithSwitch`, `PostPanel`); Sales keeps its View drop-down.
Stats is no longer its own tab: the Prices tab has Details and Stats view
tabs (`ns.PricesUI:ShowView`, `StatsUI.view`, `StatsUI:Pick`; `/bts stats`
and an old saved `stats` tab open it there, `MOVED_TABS`), so there are
ten tabs. Settings' Look page is LOOK (Goblin Gold, tooltips, columns and
an ARROW section) and a General page holds WINDOWS, ADDONS and SOUNDS.
The header is the version past the portrait, the scan's age as a chip
(items priced and recipes known on its hover) and Scan Auctions in gold.
A right-click on a Profit, Level Up, Deals or Disenchanting row opens the
row menu (`Widgets.CreateScrollList`'s `menu`: Queue One, Show the Way,
Bought to Disenchant, Search the Auction House), and what a click does is
the row's hover's last line (`clickHint`), not the footer. Empty lists
wear the house block (`Widgets.DressEmpty`, `EmptyAction` for Clear
Search). Characters rows are one line, race and class on the hover. The
transfer box has the close gem; Buy Materials at a vendor and Sell Marked
wear the gold plaque; Contribute and disenchant notes go in the shared
note slot. Headings sort with the house arrow (`Media/Frame/SortArrow.tga`).

## The Snipe tab

The owner approved the mockup and its words (2026-11-03). `Logic/Snipe.lua` and `UI/SnipeView.lua`: a Snipe view tab in the auction drawer, off unless ticked ("Snipe Tab:" on the auction page, `snipeTab`; never rename any snipe key: `snipeCap`, `snipePct`, `snipeSound`, `snipeWatch`, `snipeStripOpen`, `snipeWheel`). Start Sniping is a click, never automatic; a session ends on Stop, the auction house closing or the Spending Cap, and clears the finds. It searches a few items at a time, one search at a time, cheapest page only (`AHQueue`), held while the player sells or buys, and keeps listings at or under worth times Snipe Below (default 70). Watch is Priced Items or To Disenchant (green or better gear the character or the Mail page's disenchanter can break; buys are marked through `DisenchantBuys:Intend`). Below Vendor (`snipeWatch` "vendor", 2026-11-03, a player asked) watches against `Disenchant:GetSellPrice` with no cut, greys in, unsure charged prices out, any listing under it a find (`IsDealFor`), Snipe Below greyed, biggest profit a unit first (`Better`). Big buys ask "Confirm". "Wheel Buys:" (`snipeWheel`) makes wheel up buy the best find on that tab only (`AuctionWheel`). The bell is `Media/Sounds/snipe-bell-single.ogg`, once a batch, never in a fight. Tested in `tools/test_snipe.lua`. Handoff and words awaiting his yes: `Docs/handoff/snipe.md`.

The cap filters the list (a player's report, 2026-11-19: a 1g cap listed 8g to 20g snipes). Prices are each; a find whose single unit costs more than the cap left (`Snipe.Fits`) is never listed, and `Snipe:FitCap` takes out finds a buy put out of reach. Clicking one out of reach while cap money is left says so and keeps the session going; only an empty cap stops it. Tested in `tools/test_snipecap.lua`.

My Lists (the owner said build it, 2026-11-06, from a mockup whose words he saw): a fourth Watch, `snipeWatch` "lists", watches the items on the player's shopping lists. "List:" (only in that mode) picks All Lists or one list, saved account wide as `snipeList` (the list id, nil for All Lists; a gone list reads as All Lists; never rename it). Each item's limit is its own Most I'll Pay (a list item's optional `maxPay`, copper, `ShoppingLists:SetMaxPay`, `MaxPayOf`), else its list's `ListRules` maxPay, else worth times Snipe Below (`Snipe:LimitFor`); an item on two lists follows the first that holds it (`Snipe.ListItems`). The limit stands in for worth, so buying, the cap, Confirm and the bell are unchanged. An item drops out once the player has what the list wants (`Snipe.Need`, `DropMet`), and a buy takes no more than that (`UnitsFor`). Heads read Item, Price, Most I'll Pay, Deal. The Lists view gives each item on a list you can change a "Most I'll Pay:" money box on a third line (`View:ShowMaxPay`, the row grown through the name's `rowNeed`), "List rule, X" beside it when the list's rule applies, and "Got all you need" dimmed. The strip's labels share one column measured in the client's words and Watch: and List: one width (`SnipeView.LabelColumn`, `ChoiceWidth`, `LayStrip`); a cell head's sort arrow has its own room (`ARROW_ROOM`). Tested in `tools/test_snipe.lua` (15) and `tools/test_snipelayout.lua`.


Instant buys (the owner said build it, 2026-11-12, after a player found Buy stuck on Checking): the top find's price check goes ahead of searching. `Snipe:WantsReady` holds the next search (`Busy`, `Next`) while the top find has no price ready, and that check waits only when the auction requests are nearly used up (`CrowdsBuy`, `BUY_ROOM` 1 left of `AHQueue.BUDGET_MAX`), not at the searches' `HEADROOM`. A ready price that got old (`KeepFresh`, `READY_KEEP`) is asked again in place (`Snipe:Refresh`): the find stays ready, a stack's Buy reads "Checking..." only while its total is asked again (`Repricing`, `Pay` answers "checking"), and it is let go only when the new price is gone, over the cap or higher than before. A check the game gave up on backs off (`find.retryAt`, `RETRY_AFTER`) so searching goes on. Pay still only ever runs from the player's click. No new words. Tested in `tools/test_snipeinstant.lua`. If the game refuses to quote a stack's total again while one is already quoted, the find is readied again from the start.

Finds hold still (the owner's report, 2026-11-21: rows left and came back
while the auction house was searched). Each search made every find in its
batch anew, so the readied price was let go and asked for again (the view's
top find was no longer `pending.find`) and the list was drawn again every
1.5 seconds. Now `OnBrowseResults` keeps a find that is still for sale as
the same table (its `retryAt`, `left` and readied price stay), changes it in
place when the row's price or count moved (`Snipe:PriceMoved` reads a
readied price again in place), and calls `Moved` only when something on the
list changed. A find whose listings held nothing to buy (a bid with no
buyout, a row the game had not caught up on) left and came back with every
search: `Snipe:NoteGone` remembers the price its row showed and
`Snipe:WasGone` keeps that row from bringing it back for `GONE_FOR` (five
minutes) unless the price moves. A buy does not mark it gone. Tested in
`tools/test_snipesteady.lua`. Not yet seen in game.

Buying a material (2026-11-23, a player's report on 1.40.0: Buy It sat on
"Asking..." and bought nothing). `IsStack` in `Logic/Snipe.lua` answers
true, false or nil from `Scanner:GetCommodityStatus`; nil reads as a stack
first and the answering event settles it (`StackResults` and `ItemResults`
each pick up a buy asked the other way, only for an answer naming that
item). A stack's price is asked for only inside a click
(`Snipe.ASK_OUTSIDE_CLICK` is false), so a buy is planned from the
listings and the next click asks. Every
buy let go after a click says why (`Tell`, `Snipe:Refused`); a quiet ready
stays quiet. The row's badge shows "Pay X" for a planned buy too. Tested in
`tools/test_snipestackkind.lua`. `Logic/ListSets.lua` and
`UI/FavorsView.lua` ask the scanner's memory first too (2026-11-24, see
"Buy Sets").

To Disenchant with an empty pool (2026-11-23, a player's report: it still
asked for a scan right after one). Disenchant
reads no new item while the auction house is open, and Snipe only runs
there, so scanned gear with no saved facts was never watched.
`Disenchant:ReadHeld(itemID)` reads an item the client already holds and
asks the client for nothing; `BuildPool` calls it for green or better
gear, at most `Snipe.READS_A_FRAME` (20) a frame. Gear the client does not
hold is still left out. `Snipe.emptyWhy` now also says when nobody can
disenchant and when the scan held no gear worth breaking, and the empty
list shows it. Tested in `tools/test_snipedisenchant.lua`.

Whose buy an event is (2026-11-26): the stack events (`COMMODITY_PRICE_*`,
`COMMODITY_PURCHASE_*`) come for every buy at the auction house, the
player's own too. `Snipe.OwnStackBuy(pending, paying)` says whether one is
Snipe's: "it went through" only while its buy is being paid for (`buying`,
set before `ConfirmCommoditiesPurchase`), a refusal also while it asks
for a price. A readied buy waiting for the click is left alone. Snipe
never calls `AHBuys:Record`: AHBuys hooks `PlaceBid` and
`ConfirmCommoditiesPurchase` and writes every buy down itself, so a
second call counted a stack buy twice. Tested in
`tools/test_snipebuyonce.lua`, which loads both and fires each event at
every handler.


### Random suffixes on Snipe (2026-12-28)

Snipe knew a find by item ID alone. A green "of the Monkey" came up only
from the last scan, judged by one price mixed from every suffix, with no
stats on its hover, and the first search dropped it. Now each suffix is a
find of its own: `find.suffix` (the auction key's number), `find.itemKey`
(the row's key, once a search saw it) and `find.link` (the readied
listing). `Snipe.KeyOf` is what a find or pool row is known by; never go by
`itemID` alone.

- The pool gains only the suffixes the last scan saw at or near a deal
  (`PoolSuffixes`), so a pass stays short. My Lists goes by item: no
  suffixes. An item the scan saw by suffix gives no scan find of its own
  (`GoesBySuffix`).
- `WorthOf(itemID, mode, suffix)` uses the suffix's own price, never the
  item's. To Disenchant and Below Vendor pay the same for every suffix.
- A search by a suffix's key brings that suffix alone, every few seconds.
  `Scanner:KeySearchSent` marks it and `CapturePassiveBrowse` passes it
  over, or the other suffixes would count as sold. `Snipe:IsReading` does
  the same for a readied deal's listings, read twice a minute: the average
  sank to the deal's price.
- A suffix's search asks by the made key and by one with the item's level,
  and the background check waits for the row's own key (`find.itemKey`): the
  level in Forever's keys has not been seen in game.
- `Snipe.LinkOf(find)` is the card the hover shows, here and in Blackthornes
  UI.

Not yet seen in game: that `SearchForItemKeys` and `SendSearchQuery` answer
a key made with a suffix, and `GetItemKeySampleLink`. Tested in
`tools/test_snipesuffix.lua` and `tools/test_suffixsearch.lua`.

### A faster Snipe tab (2026-11-28)

The owner said build it all from `Docs/mockups/ts-snipe-faster.html`.
Not yet seen in game. Tested in `tools/test_snipestaleprice.lua`,
`tools/test_snipefaster.lua` and `tools/test_snipebuyrow.lua`.

- Bug: after a click priced a stack, `KeepFresh` called `Refresh`, which
  asked `StartCommoditiesPurchase` from a timer. With
  `ASK_OUTSIDE_CLICK = false` (Forever) nothing is asked on a timer now
  (`Snipe:AsksOnTimer`): when `QuoteLeft` reaches 0 the buy turns
  `phase = "expired"` (`Snipe:Expire`), the button reads "Check Price
  Again", and `Pay` asks again from the click with the old total as the
  most it may cost. Retail's path (`ASK_OUTSIDE_CLICK` true) is unchanged.
- A stack priced by a click (`pending.fromClick`) shows "Pay %s" with a
  thin gold bar under the row's button for the time left
  (`SnipeView.HoldShare`, `DressHold`, only that row, from the 0.2 s
  watcher).
- At Start, `FindsFromScan` puts deals the last scan saw (records with
  `seen` after `GetLastScan() - SCAN_SLACK`, price `ScanPrice`: rival
  cheapest, a lone low one included) on the list as `fromScan` finds with
  a "Last Scan" chip (tooltip "From your last scan. Snipe checks it
  first."). Their items lead the first pass (`scanFirst`). A live search
  that sees one clears the mark; a whole answer without it, or above the
  deal line, drops it.
- Passes: `NewPass` lays out `lane` from the pool: scan finds, then `hot`
  rows (`IsHot`: last low within `HOT_NEAR` of the deal line, or
  `LISTED_A_LOT` up; every list item; every item when there is no last
  scan), then a third of the rest by `passNo % COLD_EVERY`.
- Progress: `Snipe:Progress()` gives checked, total and a pass's seconds,
  from `ns.db.snipePace` (seconds an item, weighed `PACE_WEIGHT`, never
  rename) or after `PACE_LEAST` items this pass. The footer note adds
  "Checked %d of %d. A full pass takes about %s." and a 2 px gold bar runs
  under the list, both set from the watcher without a list redraw.
- Split browse answers: `OnBrowseResults` keeps the search open while
  `HasFullBrowseResults` is false, for `PART_WAIT` seconds or until the
  rest comes (`AUCTION_HOUSE_BROWSE_RESULTS_ADDED` calls it again), and
  reads every row. Only a search with no answer shrinks the next one.
- deDE "Pay %s" is now "%s zahlen" (the owner's okayed wording), which
  Favors' Buy button shares.

Ignore an item (2026-12-08, the owner said build it). Each Snipe row has a
red x past Buy (`row.ignore`, modeled on Ready to sell's). `Snipe:Ignore(find)`
lets a readied buy for that item go first (`CancelBuy`), drops the find,
takes the item out of the pool and the pass, and prints a chat line. Saved
account wide as `ns.db.snipeIgnoredItems` (itemID -> name, never rename),
apart from `ignoredSellItems`. `WorthOf` returns nil for it in Priced Items,
To Disenchant and Below Vendor, and `Next` and `OnBrowseResults` skip it
through `Snipe:Hides(id)`, so an answer already on its way can't bring it
back. My Lists still shows it, and its rows have no x. Settings lists it as
"Ignored in Snipe" right after Ignored Items, with Restore
(`Snipe:GetIgnored`, `Snipe:SetIgnored(id, false)`). The drawer is
`SnipeView.EXTRA_WIDTH` wider on the Snipe tab (`PostPanel:Width`,
`PostPanel:FitWidth`; the dock checks use the same width). Priced Items also
skips white (quality 1) weapons and armor; Below Vendor keeps them and white
materials still show. Tested in `tools/test_snipeignore.lua`.

## The Enchant strip

The owner said build it (2026-11-05) as a window beside the Enchanting
window, then (2026-11-06) picked option B of a mockup: a strip under the
game's recipe pane, since the window opened behind the queued crafts and
did not feel part of it. `UI/EnchantWindow.lua` (`EnchantWindowUI`) is our
own frame on UIParent, anchored by position to the bottom of the recipe
pane (`FindAnchor`: `ProfessionsFrame.CraftingPage.SchematicForm`, then
older frames), lifted clear of the game's Create buttons (`Lift`,
`CreateButtons`). It shows only for an enchant (`ShouldShow`), never in a
fight, and follows the game's pick through read-only hooks
(`SchematicForm.Init`, `OnRecipeSelected`) plus a look every `PICK_LOOK`
seconds. It holds the item slot (a click opens WORN / IN YOUR BAGS above
the strip), the name, the materials and cost (`InfoLine`) and Enchant or
Put It On. What it reads and casts is still `Logic/EnchantWindow.lua`.
The setting is still `enchantWindow`, off unless ticked; the old window's
saved place and size stay in the save, unread. `/bts probe` has "enchant
strip" lines. Tested in `tools/test_enchantstrip.lua`.


## Crafted Only on Sell

A player asked, the owner said build it (2026-11-08): a "Crafted Only" tick
box on the auction house drawer's Sell view, between Hidden and Overcutting.
Ticked, Sell shows only lines a recipe of yours makes (`line.isCrafted`,
`PostPanel.CraftedLines` in `PostPanel:ShownLines`), so List Next and List
All work through those only. Off unless ticked: `postCraftedOnly`, never
rename it. Tested in `tools/test_postcraftedonly.lua`.

## My Auctions (the auction tracker)

The owner asked, then said build it (2026-11-11, from a mockup whose words he
approved): a small window of what you have up on the auction house. When
something sells, the row lights gold, SOLD stamps on, coins burst with the
gold, the row slides away and Sold Today: counts up. `Logic/AuctionTracker.lua`
works it out, `UI/AuctionTracker.lua` draws it (house frame, panel gems,
dark glass rows ITEM / LEFT / PRICE, "%d up" foot, "Nothing up right now.").

- The list is read only at the open auction house (`Auctions.live`); away
  from it, what it saw last (else the saved listings of the character
  playing), counting down on its own (`BAND_MOST` for a rough band).
- A sale comes from Sale Alarm's "a buyer has been found" line
  (`SaleAlarm:LogHeard` calls `AuctionTracker:Sold`), which names the item
  only: the gold shown is the buyout less 5% (`CUT`). Two listings of one
  item: the cheapest leaves. Part of a stack: the row stays with fewer.
  An auction that runs out leaves with no gold. No row of yours, no gold.
- Sold Effects Full, Subtle (no stamp or burst) or Off (row goes at once),
  never more than Effects allows (`EffectsLevel`). The sound is Sale Alarm's.
- Settings, Auction page, AUCTION TRACKER: "Auction Tracker:" (off unless
  ticked), "Sold Effects:", "Transparent:" (Off, Some, More, Most; glass
  comes back under the mouse) and "Tracker Place:" Set Default.
- Saved, account wide, never rename them: `auctionTracker`,
  `auctionTrackerEffects`, `auctionTrackerSeeThrough`, `auctionTrackerScale`,
  `auctionTrackerX`, `auctionTrackerY`, and `auctionTrackerSold[character
  key] = { day, copper, count }` (today's sales, started again each day).
- Tested in `tools/test_auctiontracker.lua` and
  `tools/test_auctiontrackerui.lua`.
- New posts showed late or out of sight (the owner, 2026-11-11). Two causes:
  `Auctions:Refresh` dropped a non-forced ask inside its 5 s window, so a
  second post's read never went out; now `RefreshAfter` sends one more
  forced read when the window ends. And only `MOST_ROWS` (8) rows show,
  soonest to end first, so a new post (two days left) landed below them
  with no sign the list scrolled; now `Refresh` scrolls the newest new row
  into sight (never on the first read, `self.seen`) and `PlaceThumb` draws
  a slim gold thumb in the right margin while the list is longer than the
  window. No new words. Tested in `tools/test_verify.lua` and
  `tools/test_auctiontrackerui.lua`.
- Sold Today list (a player asked, the owner said build it from the
  ts-improve-7 mockup, 2026-11-26). A sold row still lights, stamps and
  slides; once it is done going it settles under the auctions, under
  "Sold Today: %d", newest first, with the time it sold ("2:14 PM" on an
  English client, 24 hours on the others, `SoldTime`) and "+gold" in the
  PRICE column. Each sale is kept in `auctionTrackerSold[key].sales`
  (`{ key, itemID, link, quantity, copper, at }`, at most `SALES_KEPT`
  100) and read by `AuctionTracker:SalesToday`; a new day clears it, and
  `Tick` notices the day change. The top "Sold Today:" gold line and its
  count-up stay. Sold rows sit on their own pool (`soldPool`) and scroll
  with the rest; `upCount` leaves them out. Written fresh: a player posted
  a patch for this on Discord, and it was not used.
- Price History on the Sell list (the same mockup): a left-click on a Sell
  row picks it (`PostPanel:Pick`, `IsPicked`; a click on it again lets it
  go, and a row that leaves the list lets it go too). While one is picked,
  Price History shows in the foot in the foot note's place; beside Queue
  All, when the foot is too narrow, it takes Duration's place as well
  (`AnchorFootNote`). It opens the Prices tab on Details with that item
  picked (`PricesUI:ShowItem`), its row scrolled into sight, the filters
  left as they were. Right-click still opens the keep box. Tested in
  `tools/test_pricehistory.lua` and `tools/test_uifit.lua`.

## Mute All Sounds

A player asked, the owner said build it (2026-11-12), in all five addons:
one box quiets every sound every Blackthornes addon plays. "Mute All
Sounds:" at the top of SOUNDS on the General page and `/bts mute [on|off]`; off unless ticked. It lives on
the shared choices board (`UI/SharedChoices.lua`, the same file in all
five): `SharedChoices:SetMute(on)` sets it and tells the others,
`ns.Muted()` answers every play call, and each addon keeps it in its own
account save as `muteSounds` and `muteSoundsAt` (never rename them). Each
joins with a reader of those two (`Join(name, write, readMute)`), read at
the first sound after its save loads, the newest winning, so an addon that
was off when the box was ticked still goes quiet. Every `PlaySound` and
`PlaySoundFile` asks `ns.Muted()` first, fallbacks too; a new sound must
as well. Warnings still show on screen and in chat. Here every call goes
through `ns.PlaySound` and `ns.PlaySoundFile` (`Core/Init.lua`), the saved
data alarm too (it was left out of the sound switches, never out of the
mute), and `tools/test_soundchannel.lua` reads that shape. Tested in
`tools/test_housekit.lua` and `tools/test_sounds.lua`.

## The auction house window (taken out)

The owner had a full replacement auction house window started
(2026-11-11, an optional setting) and scrapped it the same day, before
any release: "scrap this idea". All of it was taken out again, so the
auction house works as it did before. Never build it again unasked. A
saved `ownAuctionHouse` may sit in a save that tried it; it is unread,
never reuse the name.

## Queue crafting time

A player asked, the owner said build it from a mockup (2026-11-12): how
long the queue takes to cast. `Queue:GetCraftTime()` adds each entry's
count times one cast (`CraftTime:GetCast`: the player's own casts first,
then the game's), sub-crafts too, split by crafter (`byCrafter`); a craft
with no known cast is counted apart (`untimed`, `untimedBy`) and never
guessed, and `seconds` is nil when nothing is timed. The Queue tab shows a
time on each craft row (no heading, since the rows have none; "?" in gold
when not timed yet) and "about X" in its footer; the craft pane's bottom
line says "N queued · about X · profit Y", the time dropping first when
room runs short. Both hovers are `ns.QueueTimeTip` (UI/Tab_Queue.lua):
Crafting Time, each character most first ("You" for the one playing),
Not timed yet, and a note that only casting counts. Nothing saved, no
setting. Tested in `tools/test_queuecrafttime.lua`.

## Window spots

A player asked, the owner said build it (2026-11-12), in all five
addons: windows remember where they were dragged. `UI/SharedWindow.lua`
(FILE_VERSION 8; `UI/WhatsNew.lua` FILE_VERSION 7) keeps the one
window's spot beside each game window it docks to, once the player drags
it there (`SharedWindow.Dropped`, account wide in every save as
`oneWindowDockSpots[place]`), and small windows signed up with
`SharedWindow.KeepSpot(frame, key)` keep their top left in
`windowSpots[key] = { x, y }`, kept on screen when placed again. Never
rename either. Tradeskills' sell list drawer can be dragged too
(`PostPanel:MakeDraggable`, `SaveSpot`, `ns.db.postPanelSpot`). "Window
Spots:" Set Default on the General page (Tradeskills: its look page) and
`windows reset` on each addon's command run `SharedWindow.ResetAllSpots`,
which clears both keys and calls each addon's own reset
(`SharedWindow.AddSpotReset(name, fn)`); sizes, settings and data stay.
Chat says "Every window is back in its first spot." Tested in
`tools/test_sharedwindow.lua` and each addon's settings test
(Tradeskills: `tools/test_resetwindows.lua`).

## Export Prices and Import Prices

A player asked how to merge scan data from another computer (2026-11-13);
The owner said build it, with the words "Export Prices" and "Import Prices".
`Logic/PriceTransfer.lua` (`ns.PriceTransfer`) turns this realm and side's
own credible scans from the last `KEEP_DAYS` (21) days into text, to carry
by hand. Code format `BTSP1~realm~index/total~checksum~body`, body records
`id:market:min:seen;` in base 36 (`Comm.ToBase36`, `Comm.Hash` for the
checksum; no pipes, they are WoW's colour escape). Only item, market, cheapest
listing and time seen go out: never rival or own prices, the ladder, sales,
recipes, queue or anything taken from others. `Parse` checks everything
before `Import` changes anything: format, parts, checksum, realm and side
(another one is refused), every field, `MAX_RECORDS`, `MAX_PARTS`. `Import`
takes a price only when it is newer than the one held or none is held; an
updated record drops what described the old book (`rivalMin`, `ownMin`,
`ignoredLow`, `ladder`, `ladderAt`, `quantity`, `odd`). The same code twice
changes nothing, and parts (about `PART_CHARS` each) import alone in any
order. The buttons sit under Export and Import in EXPORT AND IMPORT on the
queue page of Settings, using the transfer dialog's modes
(`UI:ShowPricePart`, "Next Part"). Account link still never sends price
scans by itself; this is the by-hand way. Tested in
`tools/test_pricetransfer.lua`.

## A deposit share left from the 1 silver floor

A player's Sell list said "A vendor pays more" on nearly every row
(2026-11-13, the owner said build it): a share each remembered while the
least deposit was 1 silver (2026-11-06 to 2026-11-10; 100c for 11 is
about 9c each) was still taken off a sale by `Profit:NetAfterRisk`, so a
12c stone looked worth less than a vendor's 4c. `Posting.IsFloorShare`
tells such a share apart: `unit * quantity` is the old floor
(`Posting.OLD_FLOOR`, 100) and it was seen before `Posting.FLOOR_ENDED`
(`Posting.UnitSeenAt`: the record's `unitAt`, kept from now on; an older
record's `at` only when its least is for the same count, since a later
smaller quote moved `at` and kept the share). `GetCachedUnitDeposit` and
`DepositFromRecord` answer nil for one, so the least deposit stands in
until the next quote at the auction house, and `CacheUnitDeposit` no
longer keeps one. The saved record is never rewritten or deleted;
`unitAt` is an added field. The rule that a win under one deposit goes
to the vendor is unchanged, and a 1s the game quotes now still counts.
No new words. Tested in `tools/test_depositfloor.lua` and
`tools/test_vendorpile.lua`.

## Pause, move and tool skips in the queue

A player asked, the owner said build it from a mockup (2026-11-14, his yes
approved the words). Craft Next skips a craft that needs a tool or station
you are not near: `Crafting:ToolMissing(recipeID)` asks
`C_TradeSkillUI.GetRecipeRequirements` in a pcall (an unmet need wins,
"Needs a NAME"), else learns from the "Requires X" refusal that comes right
after a craft starts (`Crafting:OnUIError`, `ToolFromError`); a learned skip
is memory only and goes when the zone or subzone changes (`OnZoneChanged`).
`/bts probe` has a line for the call. A row's right-click menu (and arrows
on hover) has Move to Top, Move Up, Move Down, Pause or Resume and Remove
(`Queue:Move`, `CanMoveTop/Up/Down`, `SetPaused`); a part never goes below
its parent, and a paused part makes its parent wait (`Queue:Held` returns
`held, byPart`). Saved: `paused` on each queue entry and the order in
`ns.db.queueOrder` (never rename either). No sortable columns. Tested in
`tools/test_queuetools.lua` and `tools/test_queuepause.lua`.


## Every profession dropped

A player's report (2026-11-14, the owner said build it): a priest that
once had Enchanting and dropped it kept it in her saved professions, so
Butler named her the enchanter to mail gear to. At login every
profession reads level 0, so `Recipes:RefreshProfessions` never trusted
a read with nothing learned while something learned was saved. Now it
does once the login retries are over (`Recipes.loginSettled`, set by the
`OnEnable` ticker, which reads once more) or on a later
`SKILL_LINES_CHANGED`, and only when the professions book
(`Recipes.BookProfessions`, `GetProfessions`/`GetProfessionInfo` in a
pcall) names none of the saved ones (`Recipes.DroppedAll`). A wrong read
mends itself: the next read with something learned brings them back. No
new words. Tested in `tools/test_droppedprofession.lua`.

## One profession dropped, old levels still read (2026-12-08)

The owner dropped Leatherworking on a character that kept Skinning, and
Tradeskills still listed it: Forever went on reporting its old levels,
so every read saved it again and its crafts stayed on offer. The game's
"You have unlearned %s." line (`ERR_SPELL_UNLEARNED_S`, matched by
`Recipes.UnlearnedPattern` in any language, on `CHAT_MSG_SYSTEM`) and a
hook on `AbandonSkill` (the Unlearn button; a skill line ID) call
`Recipes:MarkDropped`, which saves `droppedProfessions[English name] =
{ level, max, at }` on the character (new key, never rename), marks the
saved profession unlearned and both its lines false. `Recipes.HoldDropped`
keeps a fresh read with those same levels unlearned; other levels (learned
again) or an unlearned read once login settled clear the mark. Nothing is
deleted. No new words. Tested in `tools/test_unlearnedprofession.lua`.

## Demand within each item's kind

A player asked (2026-11-16) why every potion read High; the owner said build
it. A market High (`Demand.MarketLevel(share, itemID)`) now also needs the
item to be in the top third of its own kind (`Demand.Kind`: consumables,
gear, trade goods, other, from the item's class). The other old Highs read
Some. Low, your own sales record and the queue's "rarely sells" warning are
unchanged. The kinds' bars are worked out from the price table over frames
(`Util.NewWorker`) when a scan finishes or the hour turns; a kind with fewer
than 8 items read keeps the plain bar. No new player words. Tested in
`tools/test_demand.lua`.

## Standing rules in full

Moved here word for word from CLAUDE.md (2026-11-16), which keeps a short
form of each. Nothing was dropped. The headings are one level down.

### No red gems on a rim's ends

The owner (2026-11-22, on the Farmer unlock placard mockup): no red circles on a window's left and right ends, in any addon. The gold plaque (`UI/Plaque.lua`, the same file in Farmer,
Pets, Equipment and Tradeskills) lost its two end gems that day; its
`button.gems` stays as an empty list. The red close gem (the X) and the
house frame's corner gems are not end gems and stay. Tested in
`tools/test_housekit.lua`. This rule is in every addon's notes; keep them
the same.

### No title plate across a window's top

The owner (2026-12-02, on the Zone Board): the diamond title plate was not needed; the Kills & Loot panel looks better without one, and the same for every window
with that bar, so it is gone everywhere. `Titanforged:Dress`
(`UI/Titanforged.lua`) no longer draws the pointed plate: `title` is now
plain gold words in the top left corner, as Kills & Loot names itself,
kept as `trim.plate` (`.label`, `:SetTitle`) so callers and the folded bar
read it as before. With the portrait, or `unnamed = true` for a window
whose own contents fill the top, the name is kept unseen for the folded
bar only. `tools/test_titanforged.lua` refuses the plate art coming back.
This rule is in every addon's notes; keep them the same.

### One key per character

The owner asked (2026-10-11) that a character can never be mistaken for
another again. Old records had sent errands to the character playing:
Butler filled a mail to itself and told a player to mail Medium Leather to,
and log out for, the character they were on (an old "Name-Realm" record of
Tradeskills' beside the GUID one), and a reload wiped alts' saved gear in
Equipment. The rule, in every addon:

- **A character is its GUID** (`UnitGUID("player")`) in saved data and in
  every call between the addons. Never a first name, "Name-Realm" or a
  short name: Forever lets characters share a first name. Names are for
  showing and for a mail's To line only, always first and last.
- **A GUID the client won't read (a dungeon) means "not sure who's
  playing":** write nothing under another key, and offer nothing for an
  alt. Tradeskills remembers each character's GUID in its own file
  (`BlackthornesTSCharDB.guid`) for that case.
- **Old records stay readable and count as the same character; nothing is
  deleted.** Tradeskills folds an old "Name-Realm" record into the GUID one
  at login, once (`Config:AdoptLegacyCharacter`): it is kept whole in
  `formerCharacters[old key]` with `retiredInto` (never rename either), what
  the GUID record lacks is filled from it when it carries that GUID, and
  the queue's references to the old key follow. Farmer reads a goal tagged
  "Name-Realm" as the character's and tags it with the GUID once the
  character gathers toward it or changes it.
- **One test per addon answers "the same character?" and "the one
  playing?"; never compare keys or names by hand.** Tradeskills:
  `Characters:Same`, `:IsPlaying` and `:Canonical` (`Core/Characters.lua`),
  and `playing` on each `Butler:Holdings()` entry. Butler:
  `Errands:IsMe(name)` (full name, first name alone, any old record's name,
  any case, with or without a realm). Farmer: `Goals:IsOwner`. Equipment:
  `Alts.PlayerGUID()`.
- **Every errand that targets a character asks that test right before it
  acts and refuses the character playing:** a mail, a gold top-up, a Log
  out, an alt's upgrade, a learned habit, the disenchanter.
- Tested in Tradeskills' `tools/test_onecharacter.lua`, Butler's
  `tools/test_notme.lua`, Farmer's `tools/test_goals.lua` and Equipment's
  `tools/test_alts.lua`. This rule is in every addon's notes; keep them the
  same.

### Writing for players

Every word a player reads (labels, buttons, tooltips, Settings rows and
their descriptions, empty lists, chat lines, slash command help) reads the
way a friend who plays would say it: plain, warm and human. Write it at a sixth grade reading level. Short
sentences in everyday words, contractions welcome. Say what the player
sees or does, not how the addon works inside. No hype or sales words
("seamlessly", "effortlessly", "now you can", "powerful"), no filler, no
em-dashes, and no questions to the reader. The German in
`Locale/deDE.lua` changes with the English, in the same informal "du"
voice. Farmer's play cheers keep their "!" (drop-quality cheers, goal
marks, streaks, "Up to #N!", "Goal done: X!"), and `About.NOTE` is the
owner's own wording. This rule is in every addon's notes; keep them the
same.

### The owner's standing rules (all the addons)

- **Every list is dark glass** (the owner, 2026-10-12, after Farmer's Kills & Loot
  panel was given the look of Tradeskills' queue). Rows or lines take
  `glass` and `glassAlt` in turn, by place, with a 1 px `border` line
  (alpha 0.6) under each; under the mouse `glassHover` and a gold edge,
  only on that row; the row picked or open is `glassActive` with a bright
  gold edge down its left. Never the older `row`/`rowAlt` bands for a
  list, a panel's lines or cards. A gradient fades through
  `Theme.LightGradient` or is hidden, never with SetAlpha alone (it stayed
  lit on Forever). This rule is in every addon's notes; keep them the same.
- **Check that it's clear to post.** Anything that goes public (a
  release, a CurseForge page, a post) is checked for private or unexpected
  content first, and nothing is published or uploaded without the owner's
  go-ahead. Merging a release PR tags and
  uploads it, so it waits for his word.
- **Changelogs come from git history.** Work out what changed since the last
  tag from the merged PRs and commits (`git log vX.Y.Z..origin/main --merges`);
  never ask the owner what went in. Claude drafts the CHANGELOG section in a PR;
  On the owner's word the PR merges, and GitHub tags and uploads it.
- **A checkout shows the real version number** (the owner,
  2026-10-12). `ns.RELEASED_VERSION` in `Core/Init.lua` is the newest
  `## X.Y.Z` in CHANGELOG.md, shown when the packager has not filled in the
  TOC's `@project-version@` (he plays from a clone). The release PR that
  writes the CHANGELOG section changes it too; `tools/check_release.py`
  refuses a tag it does not match, and `tools/test_check_release.py` fails
  while the two disagree. This rule is in every addon's notes.
- **Every reply that ships code says the PR is ready and whether the game
  needs `/reload` or a full restart** (a full restart when a file is added,
  removed or renamed, or the TOC changes). Merging, pulling and tagging go
  through the project's own steps, never by hand on github.com or in
  GitHub Desktop.
- **Grey (poor quality) items are priced at vendor only,** never from the
  auction house. Everything else is worth max(auction, vendor). Farmer applies
  this to every value it shows; follow it here if Tradeskills ever values grey
  items.
- **CurseForge descriptions are features only.** Leave out privacy or
  "your data stays yours" notes and any explanation of public emotes or their
  switches: players don't need them there. Those belong in the README and
  CHANGELOG.
- **Smooth play comes first, but never at the cost of looks** (the owner,
  2026-10-09, after a hitch while crafting). Nothing on a timer or
  OnUpdate rebuilds or re-places a whole list, map or set of markers when
  only one thing moved: keep what is drawn, and redo only rows or pins
  whose inputs changed (a per-row key, a version number). Bag, loot,
  cast, skill and profession-list events arrive in bursts, several per
  craft or loot: coalesce them, read only what they changed, and skip
  work for windows that are hidden. Work over hundreds of items (recipes,
  sources, saved spots) is spread over frames (a worker with a small
  per-frame budget) rather than done in one frame, and shown when done.
  Clicks and typing still answer at once. The two causes found: Farmer's
  minimap markers gathered, sorted and re-placed every saved spot once a
  second because the clock second was in their redraw key (now only the
  fade moves, `MapMarkers:FadeMinimap`); and on every craft Tradeskills
  re-read every recipe in the profession window and repriced the whole
  craft pane in one frame (now `Recipes:NothingNewMidCraft` skips the
  re-read mid-run and `CraftPanel:RefreshInSlices` spreads the pane over
  frames). Visuals and usability are never traded away for speed. This
  rule is in every addon's notes; keep them the same.
- **Never shorten a character's last name** (the owner, 2026-10-11). Forever names are first and
  last together, so every place a character is named shows the whole name,
  made to fit by growing or wrapping (`Theme.SetRowName`, `FitText` with a
  wording that drops words, never the surname), never "Bob B." or the
  first name alone. `Recipes:GetShortCharacterName` keeps its name for
  Equipment and Butler but returns the full name.
- **The client is WoW: Forever, a retail engine** (`## Interface: 16001`,
  modern Lua), not 1.12. Instances hand addons secret values that raise when
  compared, concatenated or formatted, so read client values inside a pcall.
  `docs/FOREVER_API_FINDINGS.md` has what the client actually does.

### Fold in fresh data at each release

Every release of this addon starts with a fold-in of fresh data from the
live game (the owner, 2026-11-07), even when nothing else about the data
changed: the release stages the owner's account save and the game's
English caches, read only, from his live Forever folder (the path is in the
project's release steps), runs the tools below, runs the tests and commits
the data in the release PR as "Refresh shipped data". Never announced (no
CHANGELOG, NEWS, What's New or post), never the save or caches committed,
nothing else copied out of them. A release whose only change is new data
does not ship on its own. If his PC can't be reached, the release asks him
once (Try again or Skip it); it never skips without saying. If the game
patched since the client tables were last pulled, those are refreshed
first.

- `tools/forever_vendor_spots.py <Blackthornes_TS.lua>`
  (`Data/ForeverVendorSpots.lua`, vendor and trainer spots seen in game).
- `tools/forever_writ_customers.py --shared <Blackthornes_TS.lua>`
  (`Data/ForeverWritCustomers.lua`, where each writ is handed in, with the
  spots players sent in).
- After a client-table re-pull, `tools/make_forever_recipes.py` as the
  tables routine does.


### Plain prose everywhere (the owner, 2026-11-21)

The owner shared these six rules for writing and asked that they be kept
from now on, in every addon's notes. They cover every piece of prose:
player words, notes, commits, PR text, release notes, Discord drafts and
replies to him.

1. Say plainly what you mean, without stock metaphors, similes or other
   figures of speech.
2. Use a short word wherever a short one will do.
3. Cut every word you can, but keep the context the reader needs.
4. Use the active voice wherever you can: say who did what.
5. Use an everyday English word, or the reader's own term, instead of a
   foreign phrase, a scientific word, jargon, or a word or abbreviation
   you made up during the work.
6. These are defaults, not hard limits. Break any of them sooner than say
   anything outright barbarous.

Review every prose output against these rules before delivering. They sit
beside "Writing for players" (sixth grade, warm, no em-dashes), which still
holds for every word a player reads.


## Shelves, dock places and the All Addons page (2026-11-16)

The owner said yes to all the UI cleanup ideas (2026-11-16). What
landed in `UI/SharedWindow.lua` (FILE_VERSION 8, the same file in all five;
`UI/WhatsNew.lua` stays FILE_VERSION 7):

- **More dock places.** `PLACES` adds `bank`, `stable`, `character` (the
  character sheet, hooked once by `SharedWindow.HookPlaces`) and
  `profession`. The newest place open wins; closing it falls back to the
  one still open. Never Hide/Show a game frame: they are only read.
- **The free side.** `SharedWindow.PickSide` measures room right and left
  of the game's window (bags count) and picks the side that fits; if
  neither does, the one window shrinks to the gap, never below its
  smallest size. A spot dragged by hand (`oneWindowDockSpots`) still wins.
- **Shelves.** One board for floating pieces, `_G.BlackthornesShelves`,
  so no two start on the same spot. `top` runs down the screen's top
  middle (gold bar, arrows, XP bar, shards, sell marked, mail tally, gold
  goal, upgrade banner, notes last); `right` runs down the right side, left
  of the quest list (auctions, Guide Me, Upgrade Tracker, upgrade quest).
  Order is `SHELF_ORDER` by kind; an unknown kind gets 80. Call
  `SharedWindow.ShelfPlace(frame, shelf, piece)` only when the piece has
  no saved spot: a dragged piece keeps its spot and leaves the shelf.
  Re-laid after a fight, never on a timer.
  Pieces: Farmer arrow, recap, rank-up; Equipment quest arrow, banner,
  Upgrade Done, Upgrade Tracker, quest panel; Pets arrow, Pet XP bar,
  Shard Tracker; Tradeskills gold bar, auctions, mail tally, arrow;
  Butler arrow; the shared Guide Me card and `UI/Notice.lua`.
- **The gear on the rail** opens the All Addons settings page of the
  addon showing (each joins with `allAddons = function() ... end`).
- **All Addons page.** The rows every General page repeated moved to one
  page, `all`, first in the switch: Window Style, Text Size, Effects, Mute
  All Sounds, Combine Addon Buttons, One Window, Window Spots, Sister
  Addons, and What's New with one "After Updates:" drop-down (Show With
  Motion, Show, Off; `SettingsPages.AfterUpdatesControl`) in place of its
  two boxes. Same saved keys, nothing renamed, no saved choice changed.
  Window Size stays on General: it is per addon. The page hides from the
  switch while One Window is on (the gear reaches it). Farmer's page is
  left to the Farmer settings work.
- **SettingsPages** (Farmer, Equipment, Pets, Butler): the page switch
  wraps to a second line, and `opts.barCap` caps `BarWidth` (Farmer
  passes 724). `Page:SetHidden(key, hidden)` hides a page from the switch.
- **Tradeskills only:** at the profession window the craft pane is the
  one window's Crafting tab (`UI.DOCK_TABS`, `TSTabs:AtDock`,
  `CraftPanel:IntoOne/OutOfOne/BackBeside`), with Queue, Profit, Prices
  and Settings beside it. At the mailbox the mail list is its Mail tab
  while it has something on it (`QueueMailPanel:HasWork`). Off One
  Window, or in a fight, both hang beside the game's window as before.
- **Every tab on every row** (a player's report, 2026-11-17: with the
  auction house and the profession window both open, Favors and Writs and
  Sales could not be reached). The auction house row and each dock row are
  their own tab, the tabs that help there (`UI.AUCTION_TABS`,
  `UI.DOCK_TABS[place].tabs`) and then every other tab in the usual order,
  Settings last (`UI:EveryTab`). Tested in `tools/test_onewindow.lua`
  (sections 6 and 7).
- The new words (All Addons, ALL BLACKTHORNES ADDONS, WHAT'S NEW, After
  Updates:, Show With Motion, Show, Off, Crafting, Mail) wait for the
  owner's yes; change them in all six languages if he picks others.
- Tested in `tools/test_sharedwindow.lua` (sections 13 to 16),
  `tools/test_settingsscroll.lua`, each addon's settings test and
  Tradeskills' `tools/test_onewindow.lua` (section 7).

## Settings pages after the UI cleanup (2026-11-16)

The owner said build it (from `Docs/handoff/ui-cleanup-tradeskills.md`,
items 5 and 6). Pages: Pricing, Queue, Mail & Vendors, Auction House,
Tooltips, Windows, Sharing, Data, About. Look and General are gone; a saved
`settingsPage` of `look` or `general` opens Tooltips or Windows
(`FORMER_PAGES` in `UI/Tab_Settings.lua`). No saved key was renamed.

- Tooltips: "All Lines:" on top sets every Off, Shift or Always line at
  once through each line's own box (`SetAllTooltipLines`), and shows Mixed
  while they differ (`ShowAllLinesMode`). Nothing new is saved. Off skips
  the sales lines, which have no Off. Then the profession window rows, the
  Enchant Window, and the chat lines.
- Windows: the old General WINDOWS rows, "Open By Itself At:" (one box with
  three ticks, each its own key: `openAtAuction`, `openWithShops`,
  `openAtProfessions`), Window Spots, then My Auctions, Goblin Gold and the
  arrow; sounds and columns on the right.
- The TSM and Auctionator rows sit on Pricing under OTHER PRICE ADDONS.
- About takes ADDONS (sister note, What's New) and Road to 300.
- Gone: the Recipes to Learn and Stats buttons (each tab is a click away),
  and Tracker Place and Gold Tracker Place (Window Spots resets both).

## The Queue page's groups and lists box (2026-11-16)

Items 7 and 8 of `Docs/handoff/ui-cleanup-tradeskills.md`, the owner said
build it.

- Column one is three groups: RESTOCKING (Keep in Stock, Restock What
  Sells, Stock From Sales, Restock When Down To, Extra for Fast Sellers),
  SUB-CRAFTS AND ALTS, THE LIST. Nothing is greyed under Restock What
  Sells: Keep in Stock and the rest also set what the Profit tab and List
  All keep, so they matter with it off.
- "Stock From Sales:" is one box over two saved keys, never renamed:
  `learnStockFromSales` (on unless off) and `raiseStockOnSellOut` (off
  unless on). Off, Follow Sales, Raise When Sold Out, Both; every old pair
  is one of the four, and only a key that changes is written.
- Column two is "Show:" over the six lists (`widgets.queueLists`, each in a
  holder of its own, sized in `ShowQueueList` so the page scrolls to its
  foot). Each name carries its count (Keep in Stock by Profession counts
  the professions with their own number). The pick is kept in
  `settingsQueueList`; with none, the first list with something in it. A
  search that matches a list shows it without keeping the pick
  (`Searchable`'s `onFound`).

## The craft strip inside the profession window (2026-11-16)

Recommendation 4 of `Docs/handoff/ui-cleanup-tradeskills.md`, the owner
said build it and approved the words. `UI/CraftStrip.lua` (in the TOC
after `UI/EnchantWindow.lua`): a slim strip at the foot of the game's
recipe pane with "Next: <craft> x<count>", Craft Next (Stop crafting while
busy) and Open Queue (`Queue:ShowQueue`). Placed like the enchant strip
(`EnchantWindowUI.FindAnchor`, `CreateButtons`, `Lift`, `Rect`), lifted
over the enchant strip when that shows. Our own frame; nothing of the
game's is hidden, shown or moved.

When it shows:
- Pane beside the profession window (One Window off, or in a fight) with
  no room: `CraftPanel:WantsStrip` asks `CraftStrip.NoRoom` (folded under
  the character sheet, or the pane would run past the screen's right
  edge). `CraftPanel:EnterStrip` hides the pane and sets `stripMode`;
  `IsShown` stays true, `Refresh` reflows and updates the strip, and
  `Reflow`/`SheetMoved` bring the pane back when room returns.
- One Window on: `TSTabs:AtDock("profession")` doesn't open the one window
  when `CraftStrip:OneHasRoom` says it can't fit on either side at
  `CraftStrip.READABLE` (75) percent, or the shared window's
  `DOCK_SCALE_MIN` if it gives one. The pane then goes beside, finds no
  room, and the strip shows. A one window already open docks as always
  (that is the shared file's call).

New words: "Next: %s x%d", "Craft Next", "Open Queue", "Opens your whole
craft queue." Probe lines join the enchant probe. Tested in
`tools/test_craftstrip.lua`.

## The folded craft pane waits for a queue (2026-11-17)

A player's report: folded to its title, the craft pane beside the
profession window still sat over other addons' windows. Now, folded by the
player (`craftPaneCollapsed`, not the fold under a sheet) with nothing
queued, `CraftPanel:Attach` leaves the pane hidden and sets
`waitingForQueue`; `OnQueueChanged` brings it back (folded) at the first
craft queued while the profession window is open, and hides it again when
the queue empties. `/bts pane` shows it anyway (`shownByHand`, until the
profession window closes). Open (not folded), the pane shows as always,
since it is where crafts are queued. The one window's Crafting tab and the
craft strip are unchanged. No new setting or words. Tested in
`tools/test_craftpane.lua`.

## Queued crafts on the one window's Crafting tab (2026-11-18)

The owner asked for the drawer's Queued crafts and Shopping List on the one
window's Crafting tab, on its right, and said build it from a mockup
(`previews/ts-crafting-tab-queue/` in the project files). Before, the
queued crafts were hidden while the pane sat in the one window. Now
`RefreshQueued` puts the same frame (`queuedFrame`) into the tab
(`CraftPanel:QueuedIntoOne`: the tab's right side, `ONE_QUEUED_WIDTH` 280,
full height, the drawer's rim and halo off) and lays the pane into the rest
(`LayOutInOne(true)`, re-placed only when the column comes or goes). It
shows while anything is queued and the tab is wide enough
(`CraftPanel.QueuedFitsInOne`: the pane's 350 plus the column); else the
pane takes the whole tab. `OutOfOne` puts it back beside the pane
(`QueuedBeside`). Hide list, Craft, the cross and right-click work as in the
drawer; no new setting or words. Tested in `tools/test_shoppinglist.lua`.

## Crate Shopping List (the Buy tab at the auction house)

The owner asked and said build it (2026-11-16, from a mockup; design notes
in `Docs/handoff/ts-crate-list.md`). With "Crate Shopping List:" ticked on
the Auction House page (`crateShoppingList`, off by default; never rename
it) and Waylaid Crates in the bags, the drawer's Buy tab
(`UI/PostPanel.lua`, `BuyData`) shows a "Waylaid Crates: N" group above a
"Craft Queue:" group. `MerchantsFavor:CrateShoppingLines(queueLines)` gives
one line per material in the queue list's shape (`kind = "crate"`, with
`fills` and `others` for the hover): each crate's cheapest bundle you can
buy (`buyUnit`, not a craft's price), crates needing the same material
added together, and bags, bank and bought-in-the-mail taken off after the
queue's share. Each group folds and sorts by ITEM, BUY or COST (session
only); Search all and the summary count both groups, adding what both
want. Worked out again at every visit (`Attach`), after `BAG_UPDATE_DELAYED`
(`PostPanel:CrateBagsChanged`) and at most every 5 seconds otherwise. Off,
or with no crates, Buy is the queue's list as before.

The same day the over-a-stack limit went: the game fills a crate from two
stacks now, so the Deals tab's "Skip bundles over a stack" box, the
`overStack` marks and `GetRows`' `skipOverStack` are gone. Old saves keep
`favorSkipOverStack`; nothing reads it.

Tested in `tools/test_merchantsfavor.lua` and `tools/test_postdrawer.lua`.

## Post at Minimum Profit

The owner asked (2026-11-16): when others sell a craft for less than it can
earn, list it at the least that still makes the Minimum Profit instead of
following them down. "Post at Minimum Profit:" on the Pricing page under
WHEN TO SELL, saved as `postAtMinProfit` (never rename it), off unless
ticked. `Profit:ChooseMarketPostPrice` asks `Profit:MinimumProfitPrice`
after the rival price (`ChooseRivalPostPrice`); only a matched, undercut or
overcut price with a known craft cost is raised, to
`Profit:LeastProfitablePrice` (cost, the cut and deposits counted, rounded
up for item auctions), basis "minprofit". At Minimum Profit 0 it is the
break even price. Prices tab and list prices still apply after it. Tested
in `tools/test_minprofitpost.lua`.

Only for listing what is already in the bags (the owner, 2026-11-17: on, it
made the Profit tab show every craft as worth making). The raise happens
only when `ChoosePostPrice` gets its fourth argument, `forSale`, which
`Posting:GetPostPrice` and the `/bts price` "you would post at" line pass.
The Profit tab (`Profit:Analyse`), Queue, Level Up, Disenchanting, craft
tooltips and the crafted-cost "Profit now" line ask without it and keep the
market's price. Tested in `tools/test_minprofitlistonly.lua`.

Trade goods are left out (2026-11-20, the owner's report): Light Leather is
also a Leatherworking craft (three Ruined Leather Scraps), so with a 20s
Minimum Profit it listed at 21s 44c while the auction house sold it at 34c.
`Profit.IsTradeGood` (item class 7: leather, cloth, bars, herbs, bolts) makes
`MinimumProfitPrice` return nil, so materials list at the market's price.
Tested in `tools/test_minprofitpost.lua`.

## Checking a change

The owner said yes (2026-11-16) to five ideas from the Claude Code team's
writeup on verification, in all five addons, after fixes kept passing the
tests and then needing a fix in game (the one window snapping back mid-drag,
TSM Sold a Day). The same in every addon; keep them the same.

- **The verify recipe** (`.claude/skills/verify/SKILL.md`), followed before
  every PR. A bug fix starts with a test that fails the way the game failed,
  then passes with the fix. The steps are acted out in the fake game
  (`tools/testenv.lua`, or Tradeskills' module stubs), and when the fake game
  allowed something Forever does not, it is fixed in the same PR.
- **The change checklist** (`Docs/change-checklist.md`,
  `tools/checklist_for_change.py`). Past misses, each with a trigger read
  from the diff (`Files:` a path pattern, `Lines:` a pattern on changed
  lines), a `Check:` and a `Why:`. The tool prints only the items a change
  touches. A miss a diff could have shown gets an item in its fix's PR; an
  item goes when the code it guards does. `tools/test_checklist_for_change.py`
  checks every item is whole.
- **How it was checked.** Every PR body ends with `Checked: tests | fake
  game | in game | none yet` (each that is true) and `Not checked:` (what
  only the real game shows). "in game" only after the owner saw it.
- **House rules** (`tools/check_house_rules.py`, tested by
  `tools/test_check_house_rules.py`). Looks at lines a change adds, against
  origin/main: em-dashes, hype words and questions in `L["..."]` and
  `L.Format("...")`, and the old `row`/`rowAlt` list bands. A line kept on
  purpose ends with `-- house-ok`. `--all` reports the whole addon (older
  lines still use the old bands in a few places) and never fails. CI runs it
  on each change as warn only.
- **Stray colors** (the owner said yes, 2026-12-02, from the design review):
  the same check flags color numbers written outside `UI/Theme.lua` in
  added lines: `SetColorTexture`, `SetTextColor`, `SetVertexColor`,
  `SetBackdropColor`, `SetBackdropBorderColor`, `SetStatusBarColor`,
  `SetShadowColor` or `CreateColor` given three plain numbers, and a
  `|cffRRGGBB` or `"#RRGGBB"` in a string. Take the color from a Theme key,
  or add a key to Theme.lua. Colors the game sets pass (`STOCK_COLORS`:
  white, black, item quality colors, gold, silver and copper coin colors,
  the game's yellow `1, 0.82, 0`). Older lines are left as they are; `--all`
  lists them.
- **Always-true tests** (property tests): `tools/test_properties_window.lua`
  (the same in all five: a window's spot comes back at any UI scale, the
  size setting stays in range), `tools/test_properties_serialize.lua`
  (Farmer and Tradeskills: shared data comes back the same, broken text
  never raises), and `tools/test_properties.lua` (Tradeskills: Characters:Same;
  Butler: Errands:IsMe). Fixed seeds, so a failure repeats. The window test
  found that `SharedWindow.Clamp` let not-a-number through (2026-11-17); the
  owner said fix it, and a bad size in a save now reads as 100
  (`UI/SharedWindow.lua` FILE_VERSION 12, in all five).
- **Three tries, then ask.** A check still failing after three rounds stops
  the work. Never skip, loosen or rerun a test to get green.

A new suite takes its checks from `tools/suite.lua`, which the runner loads:
`local check = Suite.Check` (label, condition) or `Suite.Same` (label, got,
wanted), and `Suite.Keep({ ... })` for the globals it sets. It writes no
counter and no closing lines. `tools/fitgame.lua` is a fake game whose words
have widths, for tests of what fits. `tools/rig_*.lua` hold a setup several
suites share (bags and a price list, a mailbox, the Profit tab). A suite
starts one with `local rig = dofile(lfs_cwd .. "/tools/rig_bags.lua")`; its
first line says what it is for. What a suite changes it writes on `rig`
(`rig.bags = {}`), or the setup won't see it.

## Craft Cost and Profit in the profession window: keeping it smooth (2026-11-17)

A player saw crafting stutter with "Craft Cost and Profit:" ticked (18 to 25%
of the game's time, worst as a craft finished; under 2% with it off). Fixed in
`UI/RecipeValue.lua`, `Logic/CraftProfit.lua` and `UI/CraftProfitCard.lua`:

- The recipe list's redraw hook calls `RecipeValue:RefreshSoon()`: a burst of
  redraws (a finished craft) is one refresh on the next frame. The 0.25 s
  ticker stays as the backstop.
- `RowKey` keeps the recipe, the text, the row's edges and every shown text
  region's words, but no longer asks each region where it sits (that forces
  a layout on every row, four times a second).
- A row's profit text is spelled once per figures table (`figures.rowText`).
- `CraftProfit:For` redoes at most `PER_FRAME` (4) recipes that already have
  figures per frame after a price, a setting or `KEEP` moves them; the rest
  show their old figures a moment. A recipe with none is always worked out.
- `CraftProfitCard:Place` re-anchors only when the anchor frame, side,
  strata or level changed (`self.placed`).

Tested in `tools/test_craftstutter.lua`.

## Soulbound crafts on the Profit tab (2026-11-17)

A bind-on-pickup craft used to be left out of every Profit list, though a
vendor still buys it and it can still be disenchanted. Now
`Profit:Analyse` leaves out only the auction house for one
(`analysis.soulbound`, no `ways.auction`, no rival or own-listing read):
under Best, Vendor, DE and Vendor and DE it is costed from the ways left
and can earn the skill-up star; under AH, and as the sale the Sell tab
would make (method nil, used by Queue, Posting, Sales), it stays unpriced
with "binds on pickup, so it cannot be sold". `SkillUp:GetRecommended`
ranks by `Profit:GetMethod()` so `/bts skillup` lists the stars the tab
draws. No new player words. Tested in `tools/test_soulbound.lua`.


## Used in on tooltips

Asked 2026-11-17 (a player's idea; the owner approved the mockup and words). A
material's tooltip says "Used in" with each profession the account's
characters know a recipe for, and how many, most first; Shift adds a line per
profession with up to three recipe names, easiest first, then "and N more".
When none of them use it: the professions from the full recipe book in grey,
"Your characters don't use it yet.", and with Shift one "For example" recipe.
Nothing for an item no recipe uses, or a grey item.

`Logic/UsedIn.lua` keeps two lookups built by `Util.NewWorker`, never on
hover: the book one from `RecipeBook:GetAll()` and the known one from every
character's saved recipes, leaving out dropped professions (`Recipes:IsDropped`)
and a material that is also the recipe's output. The first tooltip starts
both; until done the line is left out. `UsedIn:Stale()` rebuilds over frames
and is called by `Recipes:Harvest` when it saves new recipes, by
`ForgetCharacter`, and when a character's profession lines change. Answers are
kept per item until a rebuild. Long lists are broken into lines of about
`UsedIn.WIDTH` letters (`UsedIn.Wrap`), never cut.

Settings: Tooltips page, "Used In Recipes:" Off / Shift / Always
(`tooltipUsedIn`, on; `tooltipUsedInShift`, off; never rename), in "All
Lines". Tested in `tools/test_usedin.lua`.

## Sales in a full mailbox (2026-12-25)

The box lists the newest 50 mails and the server holds the rest. A new mail
pushes the oldest out of sight. `Mail:Reconcile` read that one as gone and
wrote its sale down again when it came back. `ledger.boxBy[who]` (never
rename) now lists the mails out of sight, by their place from the bottom of
all the server holds (`total` from `GetInboxNumItems`). See the comment above
`OutOfSight` in `Data/Mail.lua`.

- Missing a sale is worse than counting one twice. The list is kept only while
  every mail out of sight was written down, and dropped when anything doesn't
  fit: a box first opened with more than 50, a burst that fills the whole box,
  a mail about to run out. A mail that comes back then counts as new, as before.
- `total` is trusted only when the box is full or shows everything. Whether it
  falls when a mail is taken or at the next list is not known for Forever;
  `tools/test_mailfullbox.lua` runs both ways.
- Never tell two mails apart by when they run out alone: like sales land
  seconds apart.
- A sale can also pass as a look-alike taken in the same reading. That was
  missed before too, but a mail counted twice later made up for it. `spare`
  keeps that balance, so the total never ends up lower than it did.
- Still open: with more than 50 waiting at first look, a new sale just like
  the ones shown can pass as one of them.

## How many Mailbox visits are kept (2026-11-20)

A player found Mailbox visits stopped at 100, two days back. It kept the
last 100 per realm (`MAX_HAULS`), which a busy seller fills in two days,
and the report's This week total and the best haul and best sale read only
those. The owner picked "60 days, up to 2,000" (2026-11-20).
`MailHaul:TrimHistory(history, now)` runs after each visit is saved: the
oldest go once there are more than `MAX_HAULS` (2000) or once older than
`KEEP_DAYS` (60), but at least `KEEP_ANYWAY` (100) stay, so a player back
from a long break keeps what they had. The visits holding the best haul
and best sale (counted ones, as `Records` reads them) are never trimmed.
Saved visits stay small (`KEEP_SALES` 10, `KEEP_ITEMS` 8). The list is a
scroll list that draws only the rows on screen. Tested in
`tools/test_mailhaul.lua`.

## How many sales are kept (2026-11-24)

A player asked to keep sales longer than about 3 days. The mail ledger
(`mailLedger[realm].entries`, `Data/Mail.lua`) kept only the newest 400,
which a busy seller fills in a day or three, and Recent Sales and By Item
read only those. The owner said do it like Mailbox visits (2026-11-24).
`Mail:TrimLedger(ledger, now)` runs after each mailbox read: the oldest go
once there are more than `MAX_LEDGER` (2000) or once older than
`LEDGER_KEEP_DAYS` (60), but at least `LEDGER_KEEP_ANYWAY` (400) stay.
Each one dropped still goes to `MethodProfit:KeepOlderSale`. Sales sent to
the other account stay at `AccountLink.MAX_SALES` (200). Tested in
`tools/test_mail.lua`.

## Leave Out of Report (2026-11-17)

The owner said build it from a mockup (2026-11-17). On the Sales tab's
Mailbox visits view, a right-click on a visit opens the house row menu
titled MAILBOX VISIT: See Report (what a left click does) and Leave Out of
Report, or Count It Again once left out. It sets `leftOut = true` on the
saved visit in `ns.db.mailHauls[realm]` (never rename it; nothing is
deleted, and the visit still drops off the end with the rest). The list's
rows are views of their records (`record` on the view), so
`MailHaul:SetLeftOut` writes to the record and to `MailHaul.last` when it
is that visit's copy. `MailHaul.IsLeftOut` is the one test. Left out
visits are skipped by `MailHaul:Records` (best haul and best sale, so the
fanfare too), `MailHaul:TotalSince` (Today, Last 7 days) and the visits
line's collected, which adds "%d left out". The row is dimmed with a Left
Out tag in place of "best haul". A replayed report of a left out visit
shows a plain glass ribbon, no record glow or sound, and Count It Again
beside Close, which redraws the report quietly (`opts.still`). Tested in
`tools/test_mailhaul.lua` and `tools/test_sales.lua`.

## Minimums by profession

The owner said build it (2026-11-17, from a mockup): each profession can
have its own Minimum Profit and Minimum Margin. Saved account wide as
`professionMinimums` (never rename it): `[English profession] = { profit =
copper, margin = percent }`, either missing for the usual. One lookup,
`Profit:MinimumsFor(recipe, analysis, itemID or profession name)`, returns
profit, margin and the profession's name when its own number was used;
else `minProfit` and `minMarginPercent`. The profession comes from the
recipe's skill line (`Recipes.EnglishProfessionName`), else
`Auctions:ProfessionOf`. Used by `Profit:GetRanked` (Profit tab, Queue
All; numbers a caller passes still hold for every craft),
`SkillUp:IsWorthIt`, `Profit:MinimumProfitPrice` and the undercut check in
`ChooseRivalPostPrice`; the last two name the profession in their "why"
line. Deals and Vendor Flips stay on the usual numbers.
Pricing page: "Minimums by Profession:" under Minimum Margin, one dark
glass row per profession (`MinimumRow` in `UI/Tab_Settings.lua`, like
`StockRow`), profit in silver with a g/s/c preview, margin with %, an x
that clears both (`Profit:ClearProfessionMinimums`). The Profit tab's empty
list names the profession picked when it has its own numbers, or says
some have their own with all shown. Export carries `M<Name>:profit:margin`
("-" for empty) in the limits section. Tested in
`tools/test_professionminimums.lua`, `tools/test_uifit.lua` and
`tools/test_disenchantbutton.lua`.

The Disenchanting row (the owner asked 2026-11-22, from the
"ts-minimums-disenchanting" mockup): `Profit.DISENCHANTING` ("Disenchanting")
is always listed among the rows and saved under that name in
`professionMinimums`. `Profit:DisenchantMinimums()` gives its numbers, else
the usual; `Disenchant:AuctionContext` (the Disenchanting tab's buy to
disenchant deals, its held back count and empty line) reads it.
`HasProfessionMinimums` leaves it out, since it is not a craft. Import
takes `MDisenchanting`. Butler's sell or disenchant picks for bag items
use no minimums. Tested in `tools/test_professionminimums.lua`,
`tools/test_disenchantdeals.lua` and `tools/test_uifit.lua`.

## The recipe wishlist (2026-11-17)

The owner said build it, from a mockup with the words he approved
(the "ts-recipe-wishlist" mockup). "Recipe Wishlist:" on the Mail &
Vendors page under RECIPES, off unless ticked (`recipeWishlistOn`); off,
nothing of it shows. `Logic/Wishlist.lua` keeps the list and reads the
vendor or trainer; `UI/Wishlist.lua` has the star, the menu line, the
"Wishlist First" sort and the card.

- Saved account wide, one key per character:
  `recipeWishlist[guid][recipeID] = true` (never rename). With no GUID the
  client will read (`UnitGUID("player")` must be "Player-..."), a star does
  nothing and nothing is written. A recipe is kept under the merged book's
  ID (`Wishlist.Key`); `Has` finds it by either.
- A star column at the left of Level Up's LEARN NEXT rows and of Recipes to
  Learn (both copies), never beside the name: Profit's small star badge
  means "raises your skill and pays". The row's icon and name move over by
  `WishlistUI.STAR_ROOM`. Right-click: "Add to Wishlist" / "Take Off
  Wishlist". Level Up's learn pane has an "Add to Wishlist" / "On Wishlist"
  button over Show the Way.
- "Wishlist First" (no colon, like "Learn next") on the LEARN NEXT heading
  row and in Recipes to Learn's top bar, saved as `levelUpWishlistFirst`
  and `recipeBookWishlistFirst` (on by default). It sorts the rows already
  built (`WishlistUI.StarredFirst`), starred first in the order they had;
  nothing is rescanned. It shares the LEARN NEXT line with the Learn Next
  filters design (Have Skill, Learn From) when that ships.
- At a vendor: 0.3 s after MERCHANT_SHOW (after `Vendor:Scan`), its recipe
  items (`Vendor.merchantRecipes`, which now keep `index`) are matched with
  `RecipeBook:ForItem`. At a trainer (TRAINER_SHOW, TRAINER_UPDATE
  coalesced, profession trainers only by `IsTradeskillTrainer`): lines by
  the tooltip's spell ID, else by name; lines it hides until the skill is
  high enough are read with the "unavailable" filter flipped on and then
  put back (`Wishlist.flipping` keeps its own TRAINER_UPDATE out), and get
  no index, since the places differ with the filter flipped.
- The card ("On Your Wishlist:") sits under MerchantFrame or
  ClassTrainerFrame, dark glass rows from `Widgets.CreateScrollList`, Buy or
  Learn one a click (`Wishlist:Buy` / `:Learn` check the place still holds
  that recipe first). A vendor's Buy works below the skill ("Learn at
  145"); a trainer's Learn stays grey until the trainer teaches it. Chat
  says "This vendor sells 2 recipes on your wishlist." once per vendor or
  trainer a login (`Wishlist.told`).
- A starred recipe comes off on NEW_RECIPE_LEARNED, or when the book says
  this character knows it (`Wishlist:Prune`, at a vendor, a trainer and on
  Recipes to Learn's redraw), and chat says "You learned %s. It's off your
  wishlist now."
- "On your wishlist", one gold line on a recipe item's tooltip, follows the
  recipe lines' Off, Shift or Always (`ItemTooltip:AddWishlistLine`).
- Butler reads `Butler:WishlistHere()` (see claude-notes-sisters.md, "What
  Butler calls here"); while Butler's Wishlist module is loaded the card
  stays hidden.
- Tested in `tools/test_wishlist.lua` and
  `tools/test_recipebookview.lua`.

## Chat Notice for shared prices

The owner said build it (2026-11-18, from a mockup with the words): "Chat Notice:"
on the SHARING page under Realm Prices, saved `sharedChatNotice` (off unless
ticked; never rename it). `GuildPrices:NoteHeard` says one line per
guildmate's batch once they go quiet (`NOTICE_QUIET`), naming them in full;
`RealmPrices:NoteHeard` adds up every player's prices into one line, counted
by the save's hash and never named, at most once every `NOTICE_EVERY`.
Farmer has the same switch for guild drops. Sharing is never announced in
release notes. Tested in `tools/test_sharednotice.lua`.

## The List It question in its own window

The owner's Spellstone from the bags was blocked (2026-11-19): "Blackthornes_TS
has been blocked from an action only available to the Blizzard UI". The
"List It / Skip" question before a listing was shown in the game's own pop-up
(`StaticPopup_Show`), which marks the box as ours; the game lends that box to
its own questions later (replace a weapon's enchant), and their protected step
was blocked. The question is now `UI/PostConfirm.lua` (`ns.PostConfirm`:
`Show({ text, itemID, data, accept, skip })`, `IsShown`, `Close`, `Accept`,
`Skip`), same words, icon and buttons, titled "Auction House"; Escape and the
close gem skip, a newer question replaces an open one without listing or
skipping it, and the auction house closing takes it down. `Posting:AcceptConfirm`
and `Posting:SkipConfirm` do what the old popup's OnAccept and OnCancel did.
Never call `StaticPopup_Show`, `StaticPopup_Hide` or add to `StaticPopupDialogs`
from any file: `tools/test_gamepopup.lua` fails if a loaded file does. The
window is checked in `tools/test_postconfirm.lua`.

## The swap gem (One Window toggle, 2026-11-19)

The owner asked for a toggle on each window to swap between the one window
and each addon's own windows, and said build it from the mockup
(2026-11-19). A gold gem sits left of the fold gem on every real
Blackthornes window, so the gems run swap, fold, close. On the one window it
shows two panes and splits ("Split Into Own Windows"); on an own window it
shows one pane with a rail line and joins ("Join Into One Window"). Floating
arrows, bars, trackers, the Zone Board and similar pieces get none.

- `UI/SharedWindow.lua` (FILE_VERSION 17 since the fold stopped catching the mouse, the same in all five):
  `SharedWindow.AddSwap(frame, key)` puts the gem on a dressed window's
  trim (so it hides with the trim inside the one window); `key` nil is the
  one window. `SharedWindow.Swap(key, join)` is its click. Split: the
  addon showing is asked its tab, `SetOn(false)` closes the one window,
  then the addon opens on its own on that tab. Join: every addon closes its
  own windows, `SetOn(true)`, then the clicked addon opens in the one
  window on the same tab. In a fight nothing moves; it runs at
  PLAYER_REGEN_ENABLED (`hub.swapAfterFight`).
- Same `oneWindow` / `oneWindowAt` keys, no new setting or key. The "One
  Window:" box reads `On()` as Settings refreshes, so it follows.
- Each host gives three optional calls beside `enter` and `leave`:
  `tab()`, `show(tab)` (opens in the one window or its own as the choice
  now stands, through its Route) and `hide()`. Without them a split falls
  back to `open` and a join to `SharedWindow.Open(key)`, so an older
  copy still works.
- Here: the main window (`TSTabs` in `UI/Main.lua`; a docked tab, the Auction House, Crafting or Mail, is left to go back beside the game's window on a split, and the own window stays shut) carry the join gem.
- Joined at the auction house (2026-12-19): `TSTabs:Enter` asks to hear docks (`TSTabs:HearDocks`), so the dock that follows the join brings the Auction House tab and the drawer in. Before, only `AtAuctionHouse` asked, which never ran with the one window off. In the glass look the window stops `TSTabs.GlassHang()` short of the area's foot and its tabs sit in that room, inside the one window.
- Words: the six tooltip strings in every locale (deDE from the mockup).
- Tested in `tools/test_swapgem.lua` (the same in all five) and
  `tools/test_swapwindows.lua` (this addon's windows in the fake game).
  Not yet seen in game.

## An empty realm name (Forever 1.60.1)

Forever 1.60.1 (a hotfix, announced 2026-11-20) makes GetRealmName, GetRealmID and the C_BattleNet realm fields hand back "" or 0, and scrambles the realm, server and spawn parts of Creature, Vehicle, Pet and GameObject GUIDs (player GUIDs are not named). Every reader of a mob, vendor or trainer ID from a GUID takes any text in parts 2 to 5 (`[^%-]+`), never `%d+`; a new one must too. Prices, price history, sales, the gold log, guild and realm prices and posted auctions are all filed under `Config:GetRealmKey()`, so a blank realm would have opened an empty "UnknownRealm" bucket. When the client gives no realm, `SafeRealmName` uses the one remembered: the character's own file (`BlackthornesTSCharDB.realmName`, written each time the client names it; never rename it), then its record's `realm`, then the realm this account's own characters on the same server are on (the server part of the GUID; linked accounts' copies never count). A character on a server no other is on gets no realm ("?", `UnknownRealm`), never another realm's: until 2026-11-25 the fallback was the account's most common realm, so a player's new PvP and RP characters all read "Realm 3 PvE". On Forever a realm name and a GUID server go together one to one within an account, so a saved realm whose home (the server most characters naming it are on) is another server is a guess: `Config:MendGuessedRealms` (run at load while the realm reads blank) sets it to its server's realm or "?" and keeps the guess as `realmGuessed` (never rename it). A tie is left alone. `BlankRealmHome` folds nothing while a character on a realm-less server could own the bucket. `Config:RealmName()` gives that name for others (a new record, Gold Goal, the Characters tab). Nothing saved is moved or renamed. The scanner takes a blank realm as no realm, so your own listings stay yours. Tested in `tools/test_realmblank.lua`.

The bucket 1.35.3 left behind (2026-11-20, after players saw prices and price history gone). Players who played on 1.35.3 after the hotfix had a few hours of scans, sales and gold filed under "UnknownRealm-<side>". `Config:FoldBlankRealm()` runs at the end of `Config:Bootstrap`, before any module reads, and copies each such bucket into the realm all of this account's own characters on that side are on (`Config:BlankRealmHome`; two realms or none and nothing is guessed, it waits). It only adds: a record the realm already has is kept whole, price history (`priceHistory`, `priceListed`) gains the hours it lacks, the mail ledger gains entries it lacks (the same character, kind, item and money within 31 days counts as written, each matched once, then sorted by time), and the gold log adds the two stretches of an hour or day together. The stranded bucket is left as it was, and each fold is written down in `blankRealmFolded[key] = { into, at, mails }` (never rename it) so it runs once. Tested in `tools/test_realmblank.lua`.

## Sales filed by name get their item

A player report (2026-11-21): on the Sales tab, things you don't craft
(Large Glimmering Shard, Silk Cloth, Tin Bar, Rage Potion) showed as plain
white names with no icon, and By item split each into two rows, the sales
by name and the returns by item, so sell-through was wrong on both. A
stack's mail names it with its count ("Silk Cloth (20)") and a sale's
invoice may not, and `Mail:ResolveItemName` looked only at crafted outputs.
Now `ResolveItemName` and `FillItemID` compare `Mail.PlainName`, take any
item (not only crafted ones), and fall back to the game's item cache by
name (`C_Item.GetItemInfo(name)`, which never fetches). `Mail:NameIndex`
files each name as written and plain, and answers a stack's name by its
plain one. `Mail:FoldNamedSales` gives every own ledger entry with no
`itemID` the one it can be told, at login (5 s) and after a mailbox read
writes; it only adds `itemID`, nothing else changes. Tested in
`tools/test_salesnames.lua`. Not yet seen in game.

## Picking a tab (stalls swapping tabs, 2026-11-21)

The owner's report: a short stall each time a tab was picked at the auction
house. `UI:SelectTab` ran the tab's whole refresh in one frame. What it does
now, tested in `tools/test_tabstall.lua`:

- **Prices** keeps its sorted rows (`keptRows` in `UI/Tab_Prices.lua`) until
  what they are built from changes: the price table and `Prices.changes`, a
  setting (`Config.changes`), the day, the trend's days, the sort and
  heading, the three tick boxes, and how many stars and own prices there
  are. Kept rows get `age`, `suffixCount` and `open` read again. Never kept
  while names are wanted (a search, a sort by name) or under Reagents Only.
  `Prices:SetFavourite`, `Prune` and `Scrub` now call `Prices:Touch`, so
  anything that adds or drops a row counts as a change; a new writer of the
  price table must Touch too. About 170 ms down to 7 for 7,300 items.
- **Profit** has `refreshPicked` on its tab: once My Crafts has drawn, a pick
  keeps the rows up and ranks a few recipes a frame (`Util.NewWorker`, 4 ms),
  then draws. `Profit:GetRanked` is `BeginRanked`, `RankOne` and
  `FinishRanked` run straight through, so both give the same list. Any other
  refresh answers at once and drops a ranking under way; so does leaving
  the tab or the view. The first draw is at once.
- **Every pick** runs inside `Queue:Keeping` (one build of the costs and
  shopping list), and a tab whose `onShow` is its `refresh` (Settings) draws
  once.

A tab may give `refreshPicked` for a lighter redraw when picked; `refresh`
stays the at-once one every event uses.

## The tooltip block (shared item tooltip lines)

The owner said build it (2026-11-21, from the UI pass mockup), in Farmer, Tradeskills, Equipment and Butler. Every Blackthornes line on an item tooltip goes on in one block: a blank row with a thin gold line of our own on it (a texture, hidden when the tooltip clears), then each line as a yellow name ending ":" on the left and a white answer on the right, no blank rows between addons, "Hold Shift for more." last and once. `UI/TooltipBlock.lua` is the same file in the four (FILE_VERSION 2; a fix belongs in all four). `_G.BlackthornesTooltipBlock` holds the parts and the one hook (the item post call, else OnTooltipSetItem on GameTooltip, ItemRefTooltip and the shopping tooltips); the newest copy's writer wins. Each addon works out its own lines and hands them over with `TooltipBlock:Provide(part, section, order, fn)`, `fn(tooltip, data)` returning lines and whether one was held for Shift; it no longer writes item lines itself.

Order: price (Tradeskills `Tradeskills:price` 1, Butler vendor prices `Butler:price` 2), source (Farmer `Farmer:source` 1 "Farm At:", Equipment `Equipment:source` 2 "Drops From:"), advice (Equipment `Equipment:advice` 1 "For <spec>:", "For <alt>:", "Best Enchant:", "Weapon Master:", the suffix name or "Random Roll:", "Crafting:"; Butler `Butler:advice` 2 "Butler Says:"), holders (Butler `Butler:holders` 1 "You Have:", "Your Characters:"). Tradeskills maps its line names to the block's at write time (`ItemTooltip.BLOCK_LABELS`), so other windows keep "Demand" and the like; the stack count is read from the tooltip owner's bag slot. Pets' taming lines, Farmer's kill lines and Tradeskills' enchant spell lines are not item tooltips and are left alone. Tested in each addon's `tools/test_tooltipblock.lua`.

Shift lines open at the bottom (the owner said build it, 2026-11-26, Tradeskills idea 8, a player asked). A line that shows only because Shift is held carries `shift = true`; the board writes every other line first, then a second blank row with its own thin gold line (`shared.shiftRules`, hidden on clear and at each write), then the Shift lines, each group in the block's order. Holding Shift adds to the bottom and nothing above moves. Each line keeps its Off, Shift or Always choice; a line on Always never gets `shift`. Detail lines that show only while Shift is held whatever the choice (Tradeskills' crate extras, Average Paid, Used In recipes) are always `shift`. The hook on OnTooltipCleared calls the newest copy's `Forget` (`shared.handlers.Forget`). No setting of its own: the hint shows only while a line is on Shift, so setting every line to Off or Always on the Tooltips page takes it away.
## The slim window frame and Row Size (2026-11-21)

The owner said build it, Tradeskills first, from
`ui-pass-4-slimmer-frame.html`. `Titanforged:Dress(frame, { slim = true })`
(and `BlizzardLook.Dress`, which hands its colours to
`Titanforged.TitleBar`) gives a small portrait (40, reaching 6 past the
corner) and the name in one bar inside the top rim (`TITLE_TOP`,
`TITLE_BAR`, `TITLE_LEFT`), drawn on the window's own BORDER layer so the
window's buttons sit over it and the one window's bare mode hides it with
the rim. The bar answers `SetTitle` like the plate. Without `slim` every
window keeps the plate, so the shared files stay safe to copy; Farmer,
Equipment, Pets and Butler follow only after the owner tries Tradeskills.

The main window (`UI/Main.lua`): the header is that bar, the scan button in
it just left of the gems (`UI:GemRoom`, `UI:PlaceScanButton`, at the edge
inside the one window where the gems are put away). A footer
(`UI:BuildFooter`) holds what the scan knows on the left (the fullest of
three lines that fits, the whole on its hover, through `Theme.FitText`),
why a scan can't run or how far one is, and the version on the right. Tabs
were already as wide as their word with Settings last, and row hints were
already on each row's hover.

"Row Size:" on the Windows page (`rowSize`, `roomy` unless `compact` is
picked, words approved by the owner): read once a session
(`Widgets.Compact`), so it waits for /reload. `Widgets.RowHeight` shrinks
one-line rows (up to `COMPACT_MOST`, 30) by `COMPACT_LESS` (4), never under
16; taller rows hold two lines and keep their height. Tested in
`tools/test_slimframe.lua`. Not yet seen in game.

## In the game's Options list (2026-11-21)

The owner said build it (UI pass, keys and Options line): like the other
four, Tradeskills has a line under the game's Options, AddOns, named
Blackthornes Tradeskills, with a button that opens the Settings tab
(`UI:RegisterGameOptions` in `UI/Main.lua`, called from `UI:OnEnable` in a
pcall; `Settings.RegisterCanvasLayoutCategory` with
`InterfaceOptions_AddCategory` as the fallback). The words follow the
others' with the addon's name. The Farmer, Equipment, Pets and Butler
window keys copy this addon's `BLACKTHORNESTS_TOGGLE` words. Tested in
`tools/test_gameoptions.lua`.
## Warm glass (2026-11-21)

The owner said build it from the UI pass mockup (ui-pass-1-warm-glass): the
house palette moved from blue-black to warm brown-black in every addon's
`UI/Theme.lua`, the same values in all five. `panel` #1A1611, `glass`
#17130E, `glassAlt` and `well` #0F0C08, `glassHover` #201A12, `border`
#4A3C24 (row lines at 0.6), `borderLit` #6B5A3A, `window`, `header` and
the old `row` keys warmed to match; `glassActive` #241F14 is unchanged.
Plain text (`text`) is white, `muted` #9B927C and `dim` #7A715E, and
`ns.COLORS.muted` and `text` follow. A new key, `heading` (#FFD100, the
game's yellow), colours column headings; the heading that sorts the list
is `text` (white) with its arrow. Gold rim, buttons and gems are untouched,
and so are the Blizzard window style (`UI/BlizzardLook.lua`) and the shared
files' fallback palettes. New lists use these keys, never numbers.

## The Profit: choice on Recipes to Learn

A player saw "(Vendor)" on every Recipes to Learn row and in the craft pane
(2026-11-21). Their AH prices were fine: the PROFIT column follows the
Profit: drop-down (`profitBy`), and theirs left the AH out. My Crafts showed
that drop-down; Recipes to Learn did not. The owner approved a mockup
(`Docs/mockups/ts-recipes-to-learn-profit-choice.html` in the project files)
and said build it. The Profit tab's copy of the view (`methodChoice = true`
in `UI/RecipeBookView.lua`) now shows the same drop-down between the
profession list and a narrower search box. Both read `Profit.MethodOptions()`
and set the choice through `Profit:SetMethod`, which also redraws the craft
pane. My Crafts picks up a change made here on its next refresh. Level Up's
Learn Next has no drop-down. Tested in `tools/test_recipebookview.lua` and
`tools/test_profitways.lua`.

## Item rows answer the game's clicks

The owner said build it (2026-11-21, from the UI pass mockup 5): every item
row in all five addons answers the clicks the game's bags do. Here that
grew the shift-click from 2026-10-12: `Widgets.ItemShiftClick` now puts the
link in an open chat box first (`Widgets.ChatBoxOpen`), even with the
auction house open, and searches the house only while no chat box is open;
the Lists view still takes the item first while it is adding. Ctrl-click
(`IsModifiedClick("DRESSUP")`) tries gear on (`Widgets.ItemTryOn`, through
the game's `HandleModifiedItemClick` where it is there, else
`DressUpItemLink`, in pcall); `Widgets.ItemClick` does both, for the icon
hotspots and the Price History picker. `CreateScrollList` rows take both
through `ShiftClickSearch(data, searchItem, mouseButton)`; a Ctrl-right-click
stays the list's (the craft pane ignores a craft with it), and a Ctrl-click
on an item that can't be worn is still the row's own click. The sisters
have the same `Widgets.ItemClick`. Tested in `tools/test_shiftclick.lua`.

## Profit at the real price when nobody else sells (2026-11-22)

A player's report: Turtle Scale Helm ranked first on the Profit tab, with
"Profit Now: +2g at 8g", while it sold for 5g and the only listing was the
player's own. When nobody else is selling, `ChoosePostPrice` answers
"uncontested", the materials plus the markup. The Sell tab still lists at
that, but no profit number counts it any more:

- Profit Now on the item tooltip (`CraftedCost:Lines`) uses the market
  value instead, and shows no line without one (PR #1405).
- `Profit:Analyse` counts revenue at the market value and keeps the listing
  price as `analysis.listsAt`; the detail pane's "No competition" row and
  `/bts why`'s "you post at" show `listsAt`. Level Up and Butler already
  did this.
- Demand's market reading needs `Demand.MARKET_MIN_GONE` (3) listings gone
  over the kept readings (`Prices:GetListingsGone`) before it answers; with
  one or two up, one going away read as "100% of stock sells daily". Your
  own sales record (MIN_OWN) is unchanged.

Tested in `tools/test_craftedcost.lua`, `tools/test_uncontested.lua`,
`tools/test_altpricing.lua`, `tools/test_demand.lua`,
`tools/test_salesperday.lua`.

## Upgrades Only on the profession window (2026-11-22)

The owner asked for a box on Blizzard's profession window that shows only
Equipment upgrades, and said build it from the mockup
(`ts-upgrades-only-recipes.html`). `UI/UpgradesOnly.lua`: "Upgrades Only:"
under the search box. Ticked, the recipe list holds only crafts whose made
item passes `Upgrades:IsUpgrade` (the green arrow's answer, the character
playing), under the headings that still hold one. Saved account wide as
`upgradesOnlyRecipes` (never rename it), off until ticked. Shown only while
Equipment is loaded and the arrows are on. Separate from the alt box
("Show Equipment Upgrades", `showAltUpgrades`).

How: a `hooksecurefunc` on the recipe scroll box's `SetDataProvider` builds a
new tree from Blizzard's (Blizzard's entry tables, its tree never changed)
and hands it over; unticked, Blizzard's latest tree goes back. A new tree is
handed over only when the kept recipes differ. `Upgrades:RedrawSoon` calls
`UpgradesOnly:Refilter`; item details arriving refilter after 0.5 s. The
scroll box's top anchors move down `ROOM` (20) to fit the box and go back
when the box goes. `/bts value` prints an "upgrades only box" line saying
which list it found. The list path is a guess until seen in game. Tested in
`tools/test_upgradesonly.lua`.

## Upgrades Only on the Craft queue (2026-11-24)

The owner asked for the same box on the Crafting tab's Craft queue and said
build it from the mockup (`ts-craft-queue-upgrades-only.html`).
`UI/CraftPanel.lua`: "Upgrades Only:" right of Search recipes, shown only
while Equipment can answer and the arrows are on (`UpgradesAvailable`,
`UpdateUpgradesBox`, which narrows the search box to make room). Ticked,
`RowFor` keeps only crafts whose made item passes `Upgrades:IsUpgrade`, or
whose enchant `Upgrades:EnchantFor` says beats something worn
(`MakesUpgrade` in `UI/CraftPanel.lua`). Upgrades at their Keep in stock limit still
show; ignored crafts stay hidden; a search narrows the upgrades. Saved as
`craftPaneUpgradesOnly` (never rename it), off until ticked, apart from the
profession window's `upgradesOnlyRecipes`. Same words as that box, so no new
strings. `Upgrades:RedrawSoon` already redraws the pane when gear changes.
Tested in `tools/test_craftpane.lua`.

## The gamepad's window cursor (2026-11-23)

A player on a gamepad got 14x "Blackthornes_TS tried to call the protected
function SetPreferredGamepadInteractTarget()", and the gamepad stopped working
right. Read in Forever's own UI code: pressing B clicks the window's close
button; the window's hide tells `FrameControlsManager:FrameHidden`, which
moves the gamepad's window cursor away (`SmartNavigation:SelectButton`). That
runs the old button's `FocusExit` (its OnLeave) and the new one's
`FocusEnter` with no guard around them. When that button is ours, our code
runs inside the game's steps, and the next one (`CheckForInputBinding`, then
`SetPreferredGamepadInteractTarget`) is blocked. The stack named no line of
ours, so this is the likely path, not a proven one.

`Compat.KeepOffGamepad(frame)` (Core/Compat.lua) puts the game's own
`SmartNavigation_MarkFrameIgnored` mark on a frame of ours that sits inside a
game window, so the cursor skips it and its children. The game stores the
mark through its own secure step, so it is clean. Refused in a fight and
missing until the gamepad code loads: a frame that can't be marked waits and
is tried again on PLAYER_REGEN_ENABLED and ADDON_LOADED. Marked: the Upgrades
Only box and its empty note (each time the profession window opens), and the
line under Options > AddOns. The mouse works on them as before; a gamepad
player reaches them with the mouse cursor mode. Tested in
`tools/test_upgradesonly.lua`. Not seen in game yet.

Mailing with a controller (2026-12-05): after the mailbox sent greens to an
alt, closing it left jump and interact dead until /reload, with the same
SetPreferredGamepadInteractTarget line. Proven in Forever's MailFrame.lua:
`MailFrameTab_OnClick` runs `FocusGamepad`, `SmartNavigation:SelectFirstButton`
and `FrameControlsManager:FocusFrame(MailFrame)` when controller mode is on.
`QueueMail:Fill` (also behind Butler's `FillMail`) ran it from our code, so
that focus carried our name. `QueueMail.OpenSendTab` now skips the click
when the Send Mail tab already shows and never clicks in controller mode
(`InputUtil.IsGamepadUIEnabled`): the fill then says "open the Send Mail tab
first". Butler's own `MailFill:Fill` had the same click and got the same fix.
Tested in `tools/test_mailgamepad.lua`.

## Ten speed rounds (2026-11-23)

The owner asked for ten rounds on how fast posting, buying and selling
feel. Each found one stall or wait and removed it. Prices, results and
saved data are the same as before. What each leans on:

1. `Profit:UnitCostForSale(recipeID)` gives the Sell list a craft's cost
   without the full `Profit:Analyse`. Posting asks it through `UnitCostOf`.
   A test that swaps `Profit.Analyse` must swap this too.
2. `ItemTooltip.LinesFor` keeps its lines for `ItemTooltip.KEEP_FOR` (1
   second) while the item, Shift, prices, bags and settings stand.
   `ForgetLines()` drops them.
3. The scroll list places a row only when its spot moved and paints its
   band only when the band's colour table changed (`UI/Widgets.lua`).
4. A finished quick scan records its prices through a second pass of the
   frame worker (`Prices:CommitOne`, `Scanner.committing`). The scan counts
   as reading until the last item. Stopped partway, the rest is written at
   once.
5. `UI:SellListSoon()` asks for a look at the Sell list `UI.SELL_LIST_GAP`
   (0.2 s) after the last build: the bags settling, a post sent or dropped,
   the auctions read, the house coming free. The one second ticker stays.
6. A finished page-by-page scan of more than `Scanner.COMMIT_AT_ONCE` (100)
   items records them through the frame worker, as round 4 does.
7. Typing in the Profit search narrows the last ranking
   (`Profit:RankAgain`) while prices, bags, settings and filters stand. It
   drops rows that were only held in place past their listing limit.
8. Item data for an item not in the bags moves `UI.SellListKey` at most
   once every `UI.ITEM_INFO_GAP` (5 s). For a carried item it counts at
   once.
9. The Prices search checks an item's name before it builds the row, so a
   key typed reads stock history and trend only for the rows it finds.
10. `Inventory:OnBagUpdate` takes its look `SNAPSHOT_SOON` (0.5 s) after
    the bags settle and at most once every `SNAPSHOT_GAP` (2 s). It was 2 s
    after any change.

Tested in `tools/test_salecost.lua`, `test_tooltipkept.lua`,
`test_listplace.lua`, `test_scancommit.lua`, `test_sellticker.lua`,
`test_pagecommit.lua`, `test_tabstall.lua` and `test_bagsfollow.lua`. None
of it has been timed in game yet: `/bts perf` shows the big pieces.

## Restore Defaults (Tradeskills Settings: Set Default)

The owner said build it, 2026-11-23 (a player asked how to reset settings),
in all five addons, from `Docs/mockups/restore-defaults.html` in the project
files. A row on the ALL ADDONS page under Window Locations (renamed from
Window Spots the same day): "Tradeskills Settings:" with Set Default. The
first click turns it red (`SetConfirming`) and says Confirm; a second within
4 seconds runs `UI:ResetSettings()`, the same reset
as `/bts reset confirm`. It now leaves `UI.RESET_KEEPS` alone: the ALL ADDONS
choices (text size, window style, effects; changing them here changed all
five), small windows' spots, the disenchanter picked and the link names. It
also clears `UI.RESET_ALSO` (settings with no default). Chat says "Every
Tradeskills setting is back to how it started." Tested in
`tools/test_uifit.lua`.

## Buy One on the Disenchanting tab

The owner said build it (2026-11-24, from a mockup). After "Search the
auction house" in the Disenchanting side pane, the same button reads "Buy
One for %s" and each click places one bid on the cheapest listing
(`Logic/DisenchantQuickBuy.lua`, `C_AuctionHouse.PlaceBid`, no Accept
pop-up), marks it to disenchant (`DisenchantBuys:Intend`) and readies the
next. It stops at the highest price that still meets the Disenchanting
minimums (`DisenchantQuickBuy.MostToPay`, the same test as
`Disenchant:AuctionRow`), skips your own listings, and a buy at or over
Double Check Over (`snipeConfirmOver`, Snipe's setting) asks for Confirm.
Under it: "%d more at %s or less"; when done the button reads "No more
deals for this item" (disabled) over "Bought %d for %s". Key binding
"Disenchanting: Buy Next" (`BLACKTHORNESTS_DEBUYNEXT` in Bindings.xml).
One item search per Search click and none after; the list is read again
only on the game's own `ITEM_SEARCH_RESULTS_UPDATED`. Never a loop or
timer that buys. Picking another deal lets the last one go, so the key
never buys what the pane doesn't show. Tested in
`tools/test_disenchantquickbuy.lua` and the Buy One part of
`tools/test_disenchantdeals.lua`. Not yet seen in game.

## Arcane Salvager disenchants kept apart

The owner said build it from a mockup (2026-11-24). "Keep Salvager Results
Apart:" on the tooltips page under "Disenchant Results:" (`salvagerApart`,
on to start with since the owner asked, 2026-11-24; the first day's `false`
copied into saves is turned on once by `Config:SalvagerApartOnOnce`,
`salvagerApartOnOnce`, never rename it; unticked after that stays off). With it ticked, a disenchant done in Salvager mode goes
in `ns.db.salvagerLog` (never rename it; bands, items, recent, shaped like
`disenchantLog`) and the plain record is not touched. Off, nothing changes.

- Salvager mode (`Logic/DisenchantLog.lua`): on from the player's own cast
  of spell 1263056 (item 279985), or from a buff at a disenchant whose
  spell is 1263056 or whose name holds "salvager" or the client's name for
  the spell. A cast mode ends after `SALVAGER_IDLE` (600 s) with no
  disenchant, on `ZONE_CHANGED_NEW_AREA`, at logout (never saved) or from
  Stop; a buff mode ends when the buff is gone (`UNIT_AURA` for the
  player, read only while a buff mode is on, and `SalvagerUp` checks the
  buff too: before 2026-11-24 it waited for the next disenchant, so the
  purple line stayed on after walking away). One `C_Timer.After` clears
  the purple line after the idle time, no ticker.
- The buff is "Boosted Disenchanting" (spell 1283701, seen in game
  2026-11-24); it is matched by spell or name. Placing the Salvager did not
  show as spell 1263056, so a cast is also matched by a name holding
  "Salvager", and `/bts salvager on|off` sets the mode by hand.
- Before the buff was known: `/bts delog` prints the player's buffs
  at the last disenchant (`DisenchantLog.lastAuras`, read in a pcall) and
  the Salvager count, so the first disenchant at a Salvager names it.
- `Disenchant:GetSalvagerOutcomes(itemID)` and `GetSalvagerValue`: the
  item's own Salvager results after `SALVAGER_LEARN_AFTER` (5), else its
  row's after `LEARN_AFTER`; too few gives `facts.need` and `facts.seen`.
  Only the Disenchanting tab reads them; every price elsewhere stays on
  plain chances. `Disenchant:ValueOf(outcomes, facts)` is GetValue's sum.
- The tab (`UI/Tab_Disenchanting.lua`, `DrawView`): purple line at the top
  of the detail panel with Stop when only the cast turned it on; a
  Plain / Salvager / Side by Side switch above Breaks Into (opens on Side
  by Side, `state.salvagerView`); Side by Side lists both chances, both
  values and "The Salvager gives" with "%s more (%d%%)" or "%s less
  (%d%%)". Buy, profit and the bag lines stay plain; the verdict line is
  blank outside Plain.
- Chat: "Salvager: Dire Wand gave Greater Magic Essence x2, ..." when
  Disenchant Results is on; lucky (11-26) and Learned (12-02) lines too.
- Tested in `tools/test_delog.lua` (at an Arcane Salvager) and
  `tools/test_disenchantingbags.lua`.

Old plain results (a player asked, the owner said build it from a mockup,
2026-11-25): disenchants from before this came in all sit in the plain
record, Salvager ones too. The record is a tally, not a dated list, so the
player picks. Settings, under Keep Salvager Results Apart, "Plain
Disenchant Results:" with Move to Salvager (`DisenchantLog:MovePlainToSalvager`,
merges bands, items and recent into `salvagerLog`) and Clear
(`DisenchantLog:ClearPlain`). Each asks first in `UI/PostConfirm.lua`,
which now takes `title`, `yes`, `no` and `noIcon`. Both grey out with
nothing to move. The Salvager record is only
added to. Tested in `tools/test_delog.lua`, `tools/test_postconfirm.lua`
and `tools/test_uifit.lua`.

Price By (the owner said build it from a mockup, 2026-11-29, after a player
saw -32s on a deal their Salvager results put at +81s; on 11-27 the lists
had been kept plain on purpose). A "Price By:" pick bar (Plain / Salvager)
on the Disenchanting tab's toolbar, Auction House and My Bags lists only,
shown only while Keep Salvager Results Apart is on. Saved account wide as
`disenchantPriceBy` ("plain" or "salvager", never rename it), Plain to
start. `Disenchant:PricedBySalvager()` asks both; `Disenchant:ListValue`
gives the Salvager value when the item has one (GetSalvagerValue's rule),
else plain. Rows priced so carry `bySalvager` and their plain figures in
`plain` (value, partial, net, gain, margin, beatsSale); `breakdown` stays
the plain one. The tab draws a 6 px `way_disenchant` dot beside such a
value, adds "%d on plain results for now" to the count line, and gives the
detail a copy with the plain figures back (`PlainEntry`), so its Plain and
Side by Side views stay plain and its Salvager view works its own out.
Picking moves the detail's switch to the same view. Find a material, the
deals line after a scan and Buy One read the same rows, so they follow the
pick too; every other price stays plain. Tested in
`tools/test_salvagerpriceby.lua`. Not yet seen in game.

Butler and the Learned line (the owner picked it, 2026-12-02, after Butler
showed the plain worth at a Salvager and chat never said the odds moved).
`DisenchantLog:AtSalvager()` is true in Salvager mode, or with the buff on
before the first disenchant there; kept for one frame, so a bag of Advise
calls reads the buffs once. `Butler:Advise`'s `disenchant` then takes
`GetSalvagerValue` when it has one, else plain, all inside a pcall.
`RecordSalvager` says the plain "Learned: ... now uses your own results"
line (same words, no new strings) when an item reaches
`SALVAGER_LEARN_AFTER` or its row reaches `LEARN_AFTER` at the Salvager,
with the big chime. Tested in `tools/test_butler.lua` and
`tools/test_delog.lua`. Not yet seen in game.

## Any enchanter breaks any item

A player with Enchanting 4 saw only low level deals on the Disenchanting tab
(2026-11-24). On Forever any enchanter can disenchant any item from skill 1;
Classic's skill by item level (25 for item level 21 and up, and so on) does
not hold. `Logic/Disenchant.lua` has no skill table now: `facts.skill` is
nil, `canDisenchant` is true for any character with Enchanting and nil with
none. Profit's way by disenchant and Butler's `Advise` read it the same way.
The SKILL column and the "Needs Enchanting about N" words are gone. "Only
ones I can disenchant" now hides deals only when no character has
Enchanting. Tested in `tools/test_disenchantdeals.lua`.

## The Sell list is not sorted again (2026-11-24)

A player's report: during a scan, rows on Sell moved and went away, so the
second click of Check Price then List hit another item. Since 1.42.0 a scan
writes its prices a few items a frame, and the list (sorted by worth) was
sorted again each second as they landed. The owner asked to stop sorting
Sell (only Sell). `PostPanel:ShownLines` keeps the rows in the order they
first showed this visit (`PostPanel.HoldOrder`): each item keeps its place
with its new price, items no longer shown drop out, new ones join at the
bottom. While the mouse is over the list, an item still in the bags stays
even if Hide losses would now hide it; the one-second look in `UI/Main.lua`
calls `PostPanel:LetGoOfOrder()` to drop it once the mouse leaves.
`PostPanel:Hide` forgets the order, so each visit starts sorted by worth.
The Sell list's scroll bar is 12 wide with a metal edge
(`CreateScrollList`'s `scrollbarWidth` and `scrollbarEdge`; rows give up
the bar's width plus 2). Tested in `tools/test_sellhold.lua`.

## Scroll bars drawn by hand (2026-11-24)

The owner: dragging the Sell list's thumb down scrolled the list up. On
Forever the game's vertical Slider runs the wrong way (Butler met it
2026-10-13). Every scroll bar here is now `Widgets.CreateScrollbar(parent,
width)`, a plain frame copied from Butler's: the thumb sits `value` steps
down from the top and follows the cursor while the button is held (OnUpdate
only then); a press off the thumb jumps its middle there. It answers
`SetMinMaxValues`, `GetMinMaxValues`, `SetValue` and `GetValue` like the
Slider, `SetThumbHeight(h)` sizes the thumb, and `bar.onValueChanged(value)`
hears each change, from the player or code (not `SetScript("OnValueChanged")`,
which a plain frame refuses). Used by `CreateScrollList`, `CreateScrollFrame`
and the import code box in `UI/Main.lua`. Never use the game's Slider for a
scroll bar. Tested in `tools/test_scrollbar.lua`. Farmer's `UI/Widgets.lua`
list and `UI/Export.lua` still use the Slider.

## Sell rows stay while the auction house is busy (2026-11-24)

The owner: Sell rows came and went while the auction house got ready to
scan (sending your auctions, reading listings). The game can answer "cannot
be sold" or "none" by fits then, for a stack it took a moment before. Two
holds, both for the Sell list only:

- `Posting:GetSellInfo(itemID, held, steady)`: with `steady` (asked by
  `GetPostable` when `showNoted` is set, which only Sell sets), the last
  yes this visit stands while the bags hold the same number
  (`sellSeen`, cleared by `Posting:ForgetSellInfo` on AUCTION_HOUSE_CLOSED).
  `Posting:Post` asks without it and takes the game's word.
- `PostPanel.KeepSteady`: a row read before that goes missing stays while
  the item is in the bags and not hidden with its x, its count capped at
  the bags. It is marked `carried`; `GetNextPostable` and `GetSummary` pass
  it over until it is read again. `self.readLines`, forgotten in `Hide`.

Only listing an item or it leaving the bags (or its x) takes a row away.
Tested in `tools/test_sellhold.lua` and `tools/test_bagstock.lua`.

## The step box (Your Way There, 2026-11-24)

The owner said build it, from the mockup `Docs/mockups/way-there-step-box.html`
(project files). `UI/TravelCard.lua` (the same file in all five) is no longer
a window of every step: it is one small row with the step you are on, its
small line with how far (the arrow's `state.note`), and "Step 2 of 4 · About
10 minutes". A small dial at the row's end uses the arrow's own art
(`Media/Arrow/Blade`, frame by `state.turn`); with no way to point (mode
`trip`: a Hearthstone or a ride) it shows a still gold dot. Stop and Show on
Map show while the mouse is on it.

It hangs under `Travel.Host.Hang()` when that frame shows (Equipment's small
panel, as wide as it, no gem of its own), else under `Travel.Host.Dial()`'s
`dial` (the arrow module: `frame` and `dial`), else where it was dragged
(`travelCardX`/`travelCardY`, never rename) or on the right shelf; the red
close gem sits in its corner whenever it is not under a panel (the owner
asked). The gem hides it for this place only. Always see-through (the owner
asked): glass at `GLASS_CLEAR`, solid on the mouse, every word outlined and
shadowed. While it shows, each arrow's `ArrowUI.Words` asks
`TravelCard:Words(state)` and keeps only its name. `travelCardScale` is no
longer read (left in saves). Tested in `tools/test_stepbox.lua` (the same in
all five). Not yet seen in game.

## Profit Now at today's prices (2026-11-25)

A player's report: the craft queue said -8g 74s for 3 Dreamweave Circlets,
while the item tooltip said "Profit Now: +62s", worked out from Made For
(what the last one cost, 3 hours before). The owner: Profit Now always
shows the current amount.

- `CraftedCost:CostNow(itemID)` is what one costs to make today:
  `Cost:GetCraftCost` for the recipe from `Cost:FindAnyRecipeForItem`, with
  no options, so it follows "Charge for Own Materials" as the queue does.
  Nil for gear that binds when made, or an unpriced material.
- `CraftedCost:Lines` puts Profit Now on `ProfitNowAt` (sale after the cut
  minus `CostNow`), for any item a recipe makes, crafted before or not.
  Made For and Last Posted stay, from the last craft. The
  "Never below what I paid" guard still uses the last craft's cost.
- The queue row keeps its total; hovering the number shows "Profit for N"
  and "Each:" (`QueueProfitTip.Each`). The queue buys up the listings for
  every craft, so with thin listings its "each" can read worse than the
  tooltip's one.

Tested in `tools/test_craftedcost.lua` and `tools/test_queuecrafttime.lua`.

A recipe that takes the item it makes ("The Mortar: Reloaded" makes a
Goblin Mortar from a Goblin Mortar) is named by no index in `Logic/Cost.lua`
(`Cost.TakesItsOwnItem`). Named last for the mortar, it made Costs Now a
bought mortar plus the rest, and Profit Now a loss while the Profit tab's
Goblin Mortar row showed a profit (a player's report, 2026-12-12). It keeps
its own row on the Profit tab. Tested in `tools/test_owniteminrecipe.lua`.

## Look choices (Font, Colors, Fold Gem, 2026-11-26)

The owner said build it (Equipment improvement idea 9, words from its
mockup). Three rows on the All Addons page of every addon, picked once for
all five: "Font:" House (the game's own, as before), Game (the game's plain
chat font) or Clear (Liberation Sans, SIL Open Font License 1.1, shipped
unchanged in `Media/Fonts` with its license; Chinese and Korean clients
draw the house font for it, since it has no such letters); "Colors:" Warm
(as before) or Darker (the warm tint taken out of the glass, gold kept);
"Fold Gem:" Round Button (as before) or Small Bar (badge, title and the
window's small number, along the window's top right corner).

The logic is in `UI/SharedChoices.lua` (the same in all five): `Look`,
`SetLook`, `Drawn`, `NeedsReload`, `FontPath`, `Recolor`. Picks are kept in
every loaded addon's save as `lookChoices = { font, colors, fold, at }`
(never rename it), the newest `at` winning, and Restore Defaults leaves it.
Font and Colors are read once, the first time the addon draws after its
save is in, so they wait for /reload (Settings shows Reload). `Theme.FONT`
is looked up as read (`Theme.Font()`), and `Theme.Unpack`/`Theme.Font` put
Darker into the palette in place, once. The fold pick counts from the next
fold (`FoldWindow.Style`, `FoldWindow.Bar`, `FoldWindow.FitBar`). Font names
use the keys `House##font`, `Game##font`, `Clear##font`, since "Clear" is a
button's word elsewhere. Tested in `tools/test_housekit.lua` and
`tools/test_foldwindow.lua`. Not yet seen in game.

Blue (2026-11-28): a player asked for the old blue look back, and the owner
said build it from `Docs/mockups/blue-colors-choice.html` in the project
files, with its words. "Colors:" now steps Warm, Darker, Blue; Warm stays
the default. `Shared.BLUE` is the cool blue grey every addon drew before
the warm look went in on 2026-11-21 (read from Theme.lua's history), and it
also recolors `border`, `borderLit`, `muted` and `dim`; the gold, white
text and yellow headings stay. `Shared.PALETTES` maps each pick to its
palette for `Recolor`. The pick's name uses the key `Blue##colors`, since
"Blue" is a word elsewhere. No new save key. Tested in
`tools/test_housekit.lua`. Not yet seen in game.

## Queue Sort By and Queue Done Sound (2026-11-26)

The owner said do it (ts-improve-10 mockup). The Queue tab has "Sort By:"
chips: My Order (the default, today's order and Craft Next rules), Profit,
Gold per Hour and Frees Bag Space. Saved account wide as `queueSortBy`
(never rename). `Queue:Ordered(list, costs)` lays out a copy, highest
first, a part placed with the best craft it feeds and never below it
(`Queue.LayOut`, shared with `ApplyOrder`); what can't be told goes last.
The stored queue and `queueOrder` never move. `Crafting:PickNext` makes
the first ready row in that order when Sort By isn't My Order. Move Up,
Move Down and the row arrows are off outside My Order. Gold an hour is
`Queue:EntryEarns`: the row's profit over its own casts (no sub-craft
time), shown in a column only while Sort By is Gold per Hour. The craft
pane's queued list follows the same order.

When the last craft of this character's on the queue is made
(`Crafting:NoteQueueMade`, from the bag walk), the tab's footer says
"Queue done. N crafts made." until something new is queued, and with
"Queue Done Sound:" ticked (`queueDoneSound`, off unless ticked, never
rename) our own `Media/Sounds/queue-done.ogg` plays through
`ns.PlaySoundFile` (Mute All Sounds). Made by `tools/make_sounds.py
queue-done.ogg`, which writes only the files named. Emptying the queue by
hand resets the count and stays quiet. The run chime (`craftDoneSound`)
skips when the queue chime just played. The taskbar flash in the mockup is
left out: `FlashClientIcon` has not been probed on Forever. The done
line's Post Crafted button is left out too (it needs the auction house
open, and `UI.POST_CRAFTED_BUTTON` is off). Tested in
`tools/test_queuesort.lua` and the Queue part of `tools/test_uifit.lua`.


## The Today tab (taken out)

The owner said build it (2026-11-26, from the mockup ts-improve-1-today):
a new first tab, `today` (order 0), that lists what is worth doing now.
`Logic/Today.lua` finds the lines, each read inside a pcall from what
another part already knows: heard sales still in the mail
(`Mail:SettleHeard`, the character playing's only), undercut auctions
(`MyAuctions:Rows`), cooldown crafts up and not queued
(`Cooldowns:ReadyList`), crafts with their own Keep in Stock number that
have none left anywhere (`db.postLimits`, `Auctions:GetRoom`), the Profit
list's count and best (`Profit:BeginRanked`/`RankOne`/`FinishRanked`, a
few recipes a frame, kept until prices, queue, settings or recipes move),
writs that pay back more than they cost and are not done
(`Writs:GetRows`), and the next stretch of Road to 300 (`RoadPlan:Get`,
`Today.NextStretch`). Buttons only open a tab or queue (`Today:Run`).
`UI/Tab_Today.lua` draws four cards (Gold Today from `GoldLog`, Up For
Sale and Sold Today from `AuctionTracker`, Prices Read from
`Prices:GetLastScan`) and the dark glass Do Next list; a row whose line
key did not change keeps what it drew. The window opens on Today the
first time it is opened by hand in a session (`UI.todayOpened`), never
when docked. Each line kind has a box on the Windows page, saved as
`todayHide_<kind>` (true hides it; never rename). Tested in
`tools/test_today.lua`.

Names (fixed 2026-11-26, the owner saw "item 5764 sold out"): a line's
item name comes from `Today.ItemName(itemID, ...)`. When the game has not
loaded the item yet it asks for it and shows a name the addon already
holds (the recipe's, a link's, `Disenchant:KnownName`), "item N" only as
a last resort. `GET_ITEM_INFO_RECEIVED` for an item a line waited on
redraws the tab once (coalesced), and the line's key changes so its row
draws again.

The seven-tab grouping (PR 1506) was taken back out the same day: the
owner wants the old bottom tabs, with Today kept first.

Taken out (the owner, 2026-11-26): the tab made Tradeskills hang as it
opened and was not worth a tab spot. `Logic/Today.lua`, `UI/Tab_Today.lua`,
`tools/test_today.lua`, its Settings boxes, its words and
`SalesTab.ShowView` are gone; the window opens on the last tab used, else
Profit. Saved `todayHide_<kind>` keys are left in place, unread. Don't
bring the tab back without his yes.

## A lighter save (2026-11-26)

The owner said yes to the lighter save idea (ts-improve-4). The game reads
the whole save at every login and /reload. His save measured 20.6 MB with
`tools/measure_save.py` (read only; prints sizes and counts, every realm,
character and item key shown as `*`; `--ages` adds rows up by how long
since they were seen). Forever writes the save without spaces or line
breaks, so key names and numbers are what cost. `prices` was 72% of it,
and the random suffix rows in it (`record.suffixes`) 44%, half of that
their readings.

Step one, no setting: at logout (`Prices:PackAll` on PLAYER_LOGOUT) every
price history, items' and suffixes', every realm, is saved as one string
(`Prices.PackHistory`): `t,m,q;dt,m,q;...`, dt the seconds since the
reading before, an empty field a missing value. A history is packed only
when `Prices.UnpackHistory` gives back exactly what it held. It is
unpacked in place the first time it is read or added to
(`Prices.History(record)`); `HistoryCount`, `HistoryReading` and
`EachReading` also read the string as it is. Read history only through
those, never by index or with `type(record.history) == "table"`. A version
from before reads a packed history as none and starts it again (only the
twelve kept readings). Tested in `tools/test_packedhistory.lua`.

The daily prices (`trend`, one market value a day per item scanned) are
kept thirty days since 2026-12-10 (`Prices.TREND_KEEP`, was 14; the owner
said build it with Blackthornes UI's 30 Day price graph) and packed at
logout the same way (`Prices.PackTrend`: `day,copper;dd,copper;...`, dd
the days since the pair before), unpacked in place on first read
(`Prices.Trend(record)`). Read the trend only through `Prices.Trend`
(GetTrend, NoteTrend, PriceGraph.DailyBefore and ItemStats do), never
`record.trend`. The trend itself and Tradeskills' own graph still read 7
or 14 days. Tested in `tools/test_trendpack.lua`.

Step two (built as the mockup, 2026-11-26), on the
Data page under Remove Old Prices: "Saved Data:" shows about how big the
save is (`TidyUp:Measure`, added up over frames, measured again after ten
minutes or a tidy) with a Tidy Up button, and "Keep Price History For:"
(30 Days, 90 Days, A Year, Always; `keepPriceHistoryDays`, 0 is Always,
never rename it). Logic/TidyUp.lua and UI/TidyUpBox.lua. Picking a period
opens the Tidy Up window; only its Confirm saves the choice and removes
anything; Cancel, the close gem and Escape put the choice back. Tidy Up is
greyed while Always. A tidy removes, for items not yours, readings older
than the period and suffix rows not seen for that long, on every realm,
a slice of records a frame. Yours (`TidyUp:Yours`): crafted or used by a
character and starred (`PriceHistory:GetTracked`), `myPrices`,
`lastPosted`. An item's own price is never removed. While a period is
kept, the tidy runs again `TidyUp.LOGIN_DELAY` seconds after login. The
mockup's "Scans kept twice" row was left out: nothing in the save is
kept twice. Because Prices:Prune already drops items not seen for 21
days, a tidy frees little on a save that scans often. Tested in
`tools/test_tidyup.lua`.
## How This Profit Adds Up (one profit sum, 2026-11-26)

The owner said build it (ts-improve-3). One sum everywhere:

- `Profit:Counted(recipeID)` is `Analyse` with `Profit:CountedMethod()` (the
  Profit tab's "Profit:" choice; Auction counts as the sale, max(auction,
  vendor), as the craft pane always did). The Queue rows, the Queue's
  totals and snapshots (`CountedProfit` in `Logic/Queue.lua` and
  `UI/Tab_Queue.lua`, which falls back to `Analyse` for old test stubs) and
  the craft pane (`PaneMethod`) read it.
- The game's profession window (`Logic/CraftProfit.lua`) takes the same
  number through `CraftProfit.TakeCounted`: Sells For is the counted profit
  plus the materials, so Sells For less Mats Cost is the profit. A grey, or
  a craft the sum can't price, keeps its own figures.
- The tooltip's Profit Now (`CraftedCost:ProfitNowAt`, `:NetOfListing`)
  counts the deposit through `Profit:NetFromListing`, and a vendor that
  pays more is the sale, as `Analyse` with no method counts it.
- `Profit:Sum(analysis)` lays out the parts for the side card
  (`UI/ProfitCard.lua`, `windowSpots["ts.profitcard"]`): Sells For, Auction
  Cut, Deposit, each material with where it comes from, Makes, Profit. It
  adds no math; the cut takes what rounding leaves so the lines add to the
  profit as shown. Opened by a click on a Profit tab row's profit, the
  detail pane's Profit line, or a Queue row's profit.
- `Profit:RollRange(analysis)`: for a craft sold at the AH whose output has
  two or more priced random rolls, the same sum at each roll's lowest
  posting. The Profit tab shows "by roll" under Sells For and the range in
  Profit (sorting stays on profit); the card shows it under the profit.
- Tested in `tools/test_profitsum.lua`.

## Lists that read faster (the Profit list, 2026-11-26)

The owner said build it (ts-improve-6), the Profit list first. Look only:
the same rows, numbers, sorting and clicks.

- 7 DAYS column (`trend`, beside the name): a small line of the price over
  the last 7 days from `PriceGraph.Series(itemID, "week")`, bucketed into
  `TREND_POINTS` steps, green when it rose over 2%, red when it fell
  (`TrendFor`, kept per item until `Prices.changes` moves or the hour turns;
  a row redraws its line only when the shape changes). First to be squeezed
  out when the list is narrow. Sorts by the change.
- DEMAND gets a small bar under it: a third for Low, two thirds for Some,
  full for High, in the demand's colour.
- Three cards over the headings (`UpdateCards`, run by `Draw`): Best Right
  Now (the listed craft that makes most each), Crafts That Pay (listed
  crafts with a profit, of every craft in view), Prices Read (the last
  full scan's age, gold when stale).
- No prices at all: "No prices yet. Visit an auctioneer and the list fills
  in by itself." with Scan Auctions as before. The mockup's Show The Way
  button waits: no auctioneer spots are kept to point the arrow at.
- Icons with a rarity ring were already on every row (UI/ItemLook.lua).
- Tested in `tools/test_profitdetail.lua`.

## The note stack's own spot (2026-11-26)

`UI/Notice.lua` (shared by all five) reads `windowSpots["shared.notice"]`
through `Notice.Spot`: the middle of the stack's top, in screen pixels.
Farmer's Move Windows writes it when the player drags the Notes box. While
it is set, every addon's notes stack there and leave the top shelf free.
Window Locations: Set Default clears it with the other window spots. Never
rename it.

## Tab picks that stalled (2026-11-26)

The owner asked for a look at hitches when the window opens and a tab is
picked. Each tab was timed with a save of about 7,500 priced items. Nothing
a player sees changed: every row, column and sort is as before.

- **Settings.** `TidyUp:Measure` added the save's size up a whole top
  table at a time: two seconds of work in frames of up to 200 ms each time
  the page opened. Now `Walker` goes value by value and each frame stops
  after `TidyUp.FRAME_MS` (3 ms, `Share`); with no clock it does
  `TidyUp.VALUES` a frame. The sum is the one `Size` gives. Whole numbers
  are counted without making a string (`NumberSize`). The last size stays
  up while it is measured again. Tidy Up's find and remove keep to the
  same 3 ms.
- **Prices.** A row reads How fast it moves and its trend when first asked
  (the rows on screen, or every row under a sort on that column): the
  rows' metatable in `BuildList`. A kept row takes its age off its record
  and counts its suffixes again only once the first one turns too old
  (`Prices:SuffixCount` gives that time second, `row.suffixHolds`). When
  `Prices:TouchedSince` names the items that changed and no heading is
  clicked, only their rows are made again and put back by `RowBefore`,
  the sort's own test. `Prices.changes` is no longer in `KeptKey`; it is
  kept beside it as `keptRows.changes`.
- **Level Up.** Picked, it keeps its rows and builds a few a frame
  (`LevelUp:BeginRanked`, `RankOne`, `FinishRanked`, the steps `GetRanked`
  takes; `RankInSlices` and `refreshPicked` in the tab), as Profit does.
  Any other refresh is at once and drops a build under way.
- **Sales.** `Mail.PlainName` keeps each name's answer.
- **Disenchanting.** One build of the deal rows prices each material once
  (`Disenchant.materialPrices`, set only while `GetAuctionRows` runs).
- **Five seconds after login.** `Mail:ResolveItemName` asked
  `Recipes:GetAccountWide`, which copies every recipe, for each name not
  matched. It asks `GetAccountWideOutputs`, which copies nothing.
- **Disenchanting and Prices, picked when the whole list must be built
  again** (the follow-up, same day). Once rows are kept, such a pick
  (`refreshPicked`) leaves them up and builds over frames of 4 ms, then
  draws the list an at-once build gives. Disenchanting walks a few scanned
  items a frame (`Disenchant:BeginAuctionRows`, `AuctionRowStep`,
  `FinishAuctionRows`, the steps `GetAuctionRows` takes; `BuildInSlices` in
  the tab); a step holds `materialPrices` only while it runs. Prices builds
  a few rows a frame, sorts them in runs of `RUN` (1000) as it goes and
  merges two runs a step (`MERGE`, `MergeTwo`): `RowBefore` has no ties, so
  the order is `table.sort`'s. Every row's age comes off one clock, so a
  second ticking over between frames cannot swap two rows of one scan. Both
  keep what they built as of when the build began, then call their plain
  refresh, which mends what moved since the way it does for any kept list
  (the items `Prices:TouchedSince` names, else a fresh build at once). Any
  other refresh is at once and drops a build under way; leaving the tab
  drops it too. The first draw of a session is still at once (about 50 ms
  for Disenchanting and 30 ms for Prices with 7,500 priced items), so a
  list never opens empty.
- The timing was done in a loose fake game, not kept in the repo: every
  file in the TOC loaded with a stand-in for each widget, the real save
  staged read only, the login events fired, then `UI:SelectTab` timed and
  each frame's timers and OnUpdates timed after it.
- Tested in `tools/test_tidyup.lua`, `test_tabstall.lua`, `test_disenchantdeals.lua`,
  `test_learnfilters.lua`, `test_levelup.lua` and `test_mailslots.lua`.

## Materials only from this side (2026-11-27)

A player's report: a Horde character was told cloth on the same realm's
Alliance character was there to use. Items never cross sides. The counts
of what other characters hold now ask `Characters:InReach(key)` (the same
realm and side as the one playing, through `Characters:CanMail`; a field
a record lacks counts as the same): the craft pane's "on <name>"
(`CraftPanel:AltHolder`) and "On other characters" in the queue and gather
lists (`Inventory:GetAltCounts`). Butler's helper (`Holder` in
`Logic/Butler.lua`) skips anyone who can't mail the crafter, so an
Alliance alt with more never hides the Horde one that can send it.
Account-wide views stay account wide on purpose: the bank view
(`Banks:Collect`) and the disenchant buy marks (`DisenchantBuys:Held`).
Tested in `tools/test_oneside.lua` and `tools/test_butlerjobs.lua`.
Equipment (`Alts`) and Butler already keep to this realm and side.

## Butler's jobs never ask for the same materials twice (2026-11-30)

A player's report: Butler's jobs told them to mail copper bars they didn't
have, round four characters, one of them on the other side. Each short
craft asked `Holder` in `Logic/Butler.lua` on its own, so one character
was asked to mail the same bars to every crafter short of them, and the
bars its own craft needed. `Jobs()` now keeps `Held(key, itemID)`: what a
character's own queued crafts use plus what it was already asked to mail.
`Holder` counts only the rest; the character playing's own crafts take
its bank first. A mail for a craft needs both sides on record
(`KnownSide` in `Logic/Butler.lua`): a record whose side was never saved is not asked.
Crafts owed to another character are listed only when `Queue:CanMail`
says the two can mail. Tested in `tools/test_butlerjobs.lua` ("one
character's materials are never asked for twice"). Butler needs no change.

## Shift-click + to queue all you can make (2026-11-28)

A player asked, the owner said build it from the mockup. Shift-click on
either + (the craft pane's row, `CraftPanel:QueueAll`, and the Queue tab's
row, `ns.QueuePlus.Click` through `CraftPanel:QueueAllForEntry`) sets the
queued total to `Profit:GetCraftableCount` (bags only), never lower, and
stops at the max on hand the way + does (`QueueMore`). With none to make
it queues nothing, shakes the + (`CraftPanel.Shake`, an animation) and
prints "Your bags don't have the materials for any %s." Sub-crafts on the
Queue tab are left alone. Both hovers add `CraftPanel.ShiftClickLine`;
the Queue tab + got its first hover, "Add one more." No setting. Tested
in `tools/test_shiftqueueall.lua`.

## The queue only from this side (2026-11-28)

A player's report: with an Alliance and a Horde character on one realm,
the queue and mail kept naming the other side's characters. The queue is
one list for the whole account, so a Horde character saw the Alliance
one's crafts, its materials on the list to buy, and "on Ana" as who makes
them. `Queue:InReach(entry)` asks `Characters:InReach` of the craft's
maker; `Queue:Reachable()` is the queue without the crafts out of reach
(the stored list itself when none are). The Queue tab and craft pane
(`Queue:Shown`), the materials list (`BuildShoppingList`), the row prices
(`BuildEntryCosts`), the items kept off the sell list
(`GetReservedItems`), and `GetTotals`/`GetCraftTime` with no list all read
`Reachable`. The stored queue is unchanged; each side sees its own crafts
when it logs in, and the empty Queue tab says so with the Only My Crafts
words. `Queue:GetCrafter` never falls back to a character that can't mail
the craft back (it stays with whoever queued it), and Butler's restock
"who can make it" (`Butler:MakersOf`) skips characters out of reach.
Tested in `tools/test_queueoneside.lua` and `tools/test_butlercraft.lua`.

Changing the queue keeps to this side too (a bug pass, 2026-12-01).
`Queue:Find` skips a craft out of reach, so `Add`, `AddUpToLimit`,
`SetQuantity` and `Remove` work on this side's row: a Horde character
queueing a craft the Alliance one had queued gets its own row, where
before the hidden row grew and nothing showed. `Queue:Clear` takes off
only the crafts in reach and their places in `queueOrder`; it had emptied
the other side's crafts as well. Not sure who is playing, nothing is
hidden and Clear All empties it all.

## Vendor pop-ups on top (2026-11-28)

Two players saw the one window cover the game's stack split pop-up
(shift-click an item at a vendor) and another addon's buy pop-up. The owner
picked plan A from the mockup: no new words, no setting, no saved key
changed. `UI/SharedWindow.lua` is FILE_VERSION 18, the same in all five.
The window is still built at `HIGH` with toplevel. Docked at a place marked
`below` (only the vendor), `SharedWindow.Strata()` gives the vendor
window's own layer, read in a pcall: `MEDIUM` when it won't say or says one
not under `HIGH` (the stack split pop-up is `HIGH`). A local `Stack` sets it
from `Dock` and `Undock`, only when it changed (`frame.blackthornesStrata`),
so leaving the vendor, or moving beside the mailbox or the character sheet,
puts it back at `HIGH`. Clicking still brings it to the front of its layer.
Tested in `tools/test_sharedwindow.lua` (18). Not yet seen in game.

## Shift-click List on the Sell list (2026-11-28)

A player asked, the owner said build it from a mockup. Shift-click a Sell
list row's List and that one listing goes up as if "Bypass Disallowed
Postings:" (`postAnyway`) were ticked: `PostPanel:ListRow` asks
`Posting:Request(..., { anyway = true })`, which sets
`Posting:ListAnywayOnce(itemID)`. `Posting:PostsAnyway(itemID)` answers yes
for that item only, until it is listed (`EndAnywayOnce` in `Post`), a plain
click on it comes, or `ANYWAY_ONCE_SECONDS` (120) pass. Asked without an
item it is the setting alone, so `GetPostable`, List Next, List All, the
wheel and the Far Under ask never see the one-shot. `Post` and
`RefusesEarly` ask with the item. On a row Tradeskills holds back
(`PostPanel.HoldsBack`: held, kept, `queueKept`, `listCapped`, at a loss,
below crafted, noted, under the floor) Shift over List turns the button to
"List Anyway" and the box to `Posting:WholeStack` (watched through
`MODIFIER_STATE_CHANGED` only while the mouse is on a List button); a plain
row's Shift-click keeps its own amount. Butler Says Wait rows are
unchanged. A refusal while the Sell list is open adds "Shift-click List to
list it anyway." (`Posting:HintShiftClick`). No new setting. Tested in
`tools/test_sellnowclick.lua` and `tools/test_sellnowclick_ui.lua`.

## Crafts with a wait on the Profit tab (2026-11-28)

A Discord player asked, the owner said build it from the mockup: Mooncloth
can be made once every 4 days, but A DAY counted it as if one could be made
each time one sold, so it topped My Crafts. Now:

- `Profit:CooldownFor(recipeID, recipe, characterKey)` gives
  `analysis.cooldown = { wait, perDay, readyAt }` for a craft
  `Cost:IsCooldownCraft` calls one (the same test as `RoadPlan.OnCooldown`),
  read before Analyse's early exits so unpriced rows get the mark too.
- `Profit:PerDay` counts min(sells a day, `cooldown.perDay`) and returns a
  fourth value, `analysis.perDayByWait`, when the wait is what cut it.
- The wait: `Cooldowns:WaitFor(recipeID)`, the longest `wait` saved on any
  character's entry, else `Cooldowns.WAITS` (Classic's: Mooncloth 4 days,
  Iron to Gold, Mithril to Truesilver and Arcanite 2 days), else
  `Cooldowns.DAY`. `wait` is a new field inside `professionCooldowns`
  entries (never rename it or the table), written by `Note` from the game's
  spell or item cooldown duration while one runs (the global cooldown,
  under `MIN_SECONDS`, never writes it).
- Ready or time left: `Cooldowns:ReadyAtFor(key, recipeID, name)` (crafts
  of one group share a wait, so every transmute waits when one was cast),
  and `Cooldowns:SoonestFor` with All Characters ticked. `Profit.CooldownReadyAt`,
  `Profit.WithCooldownMark` (name, pocket watch icon, "Ready" green or
  `Cooldowns.LeftText` muted), `Profit.MakeNow` (MAKE 1 when ready, else 0;
  the MAKE sort uses it), `Profit.CooldownLines` (tooltip lines).
- Rows: My Crafts and All Recipes show the mark; My Crafts' tooltip adds the
  lines after "About N sell a day.", plus a GOLD/HR line with Gold an Hour
  ticked. Analyse skips `hourPlans` for these crafts, so GOLD/HR shows --.
  Your Time (`CraftOrFarm` rows carry `cooldown` and `owner`) keeps its
  numbers and shows the mark and lines. `craftableNow` itself is unchanged,
  so the queue, Queue All and the Sell list work as before. No setting.
- Tested in `tools/test_profitcooldowns.lua`.

## Drop recipes and the Apothecarium (2026-11-28)

A player's report: the Alchemy road said to train Troll's Blood Elixir
(Classic's Mighty Troll's Blood Potion, 3451) at a trainer, but Forever
teaches it only from "Recipe: Troll's Blood Elixir", a drop; Elixir of
Fortitude (3450) is the same. `FOREVER_ITEM_ONLY` in `Logic/RecipeBook.lua`
(by English book name) takes the Classic trainer price away; a trainer's
own window that shows one still wins. The book has 7 more Classic recipes
with both a trainer price and a recipe item (Thorium Grenade and Widget,
Truesilver Transformer, Goblin Rocket Boots, Shadoweave Mask, Enchant Boots
- Minor Stamina, Enchant Cloak - Minor Protection); left alone until a
player says a trainer doesn't teach one.

Show Me Where led above ground: Classic keeps the Apothecarium's trainers
and vendors on Silverpine's map (72, 9). `LearnNext.InUndercity` moves a
place in that box onto Undercity's own map (the client's UiMapAssignment
corners), unless the game saw the spot. Tested in
`tools/test_dropnottrainer.lua`.

## Quick List on the Sell list (2026-11-29)

The owner, after a player's report: posting should be easier and answer faster. He approved the mockup and its words
and said build it, with the setting on.

- **Prices checked ahead** (`Logic/CheckAhead.lua`). While the Sell list
  shows at the auction house, `PostPanel:LookAhead` (from the label ticker,
  `UpdateWaitLabels`, so no timer of its own) asks `CheckAhead:Look` with
  every line and the rows on show. First one quiet search for all plain
  items (`Posting:CheckAll(lines, { quiet = true })`: normal priority, no
  chat line), then single searches (`Scanner:ScanItem`, normal priority,
  quiet) for what that left out, top row first, one at a time,
  `CheckAhead.BETWEEN` apart. `CheckAhead:Waits` says why nothing goes out:
  a scan runs or was queued, a scan just priced everything
  (`ScannedLately`), "Auto Scan:" may still start its scan
  (`SCAN_FIRST` seconds), a search someone waits on is out
  (`Scanner.pendingItem`), a listing is being confirmed, a click was just
  made (`StandAside`, from `Posting:Request`, which also abandons the
  search that is out so the click's own is a new one), the queue is not
  ready or our sends would crowd the player's (`ROOM`). It never lists and
  never asks. "Check Prices Ahead:" on the Auction House page
  (`checkPricesAhead`, on unless unticked, never rename it).
  The game keeps one set of search results, so the search for the whole
  list stays home while the player's are on show
  (`CheckAhead:KeepsResults`): after a search of their own this visit
  (`PlayerSearched`), or while the favourites the Buy tab searches for as
  the auction house opens are still there (`FavouritesOnShow`, 2026-12-12;
  any later search, ours or theirs, replaces them). Rows are then checked
  one at a time. Tested in `tools/test_quicklist.lua`.
- **The row says what its listing is doing** (`Posting:RowState`):
  "asking", "listing" (`PendingFor`), "listed" (`listedAt`, for
  `LISTED_FOR` seconds), "checking" (a click's check in `requesting`, or
  `CheckAhead:IsChecking`), "missed" (`missedAt`: the read back did not
  find it, or the game refused; cleared by the next click) and "checked"
  (`IsCheckedForRow`: `IsFresh`, or a suffix copy's check with the box
  off, `checkedAnySuffix`). `PostLabel` turns it into Checking, Listing,
  Listed or List It ("Listing" and "Listed" also name columns, so the
  button's words are `L["Listing##row"]` and `L["Listed##row"]`).
  `RowNote` gives the line: "Price checked" at the end of the price line
  (the price text gives way, the row keeps its height, so a check never
  moves the rows), and the miss or the question on a line of its own under
  the price (the row grows through the name's `rowNeed`). The chat lines
  stay.
- **Only the row is redone.** `Posting:RowChanged(itemID)` calls
  `PostPanel:RedoRow`, which runs `UpdateRow` on that item's row; the rows
  are laid out again (`list:Refresh`, no new lines) only when a tall note
  came or went. `NoteChecked(itemID, key, quiet)`: a scan's thousands
  (`NoteScanned`) and the list search pass `quiet`.
- **Ask Before Listing on the row** (`Posting:AskOnRow`, `AskingFor`,
  `EndAsking`). A click on the row's own List (`Request` with
  `opts.row`, from `PostPanel:ListRow`) asks on the row: List It (the
  row's button, `AcceptConfirm` in that click), Skip (`row.skip`, where
  the amount box and x stand) and "Market X. Lowest Y."
  (`MarketAndLowest`). With the box on, a row click on a checked price
  asks too, so prices checked ahead never take the question away; List
  Next, the wheel and other callers list a checked price on the click as
  before. Far under the usual price, a price typed by hand, a price under
  what it cost to make, and a row not on show keep the box
  (`UI/PostConfirm.lua`).

Tested in `tools/test_quicklist.lua`. Not seen in game. Left out: the
mockup's glow on a checked row's List button (the button's hover owns its
glow).

## List At (Cheapest Listing or Average Price, 2026-11-29)

A player asked to list at the price Butler shows; the owner said build it
from the mockup (`Docs/mockups/ts-list-at-average-price.html` in the
project files). Settings, Pricing, Auction Prices: "List At:" above
"Undercut By:", saved account wide as `listAt` ("cheapest" or "average",
never rename it), starting on "cheapest" so nothing changes until a player
picks Average Price.

- `Profit:ChooseRivalPostPrice`: with Average Price and a market value
  (`Prices:GetValue(itemID, "market")`, the number Butler's Advise reads
  before the cut), it lists at the higher of that and the cheapest rival's
  price, basis "average" (why `Profit.AVERAGE_WHY`, "Average price from
  your scans", shown on the Sell row's tooltip) or "match". Undercut By
  plays no part. Item auctions: the average rounds down
  (`Util.ItemAuctionPrice`), the cheapest up (`ItemAuctionPriceUp`). No
  market value: priced as before.
- "average" is in `Profit.RIVAL_BASES`, so Post at Minimum Profit still
  lifts it; own prices, list rules, Never Below What I Paid run on top as
  before (ChoosePostPrice, Posting).
- `Profit:Overcutting()` is false under Average Price; the Settings row
  and the Sell drawer's box grey out.
- Butler's `belowCost` reads `Posting:GetPostPrice`, so it follows the
  new price with no change.
- Tested in `tools/test_listat.lua` and `tools/test_uifit.lua`.

## Settings switches (2026-11-29)

The owner said yes to the Settings makeover (mockups
`settings-improve-1` to `5` in the project files); this is step 1, in all
five addons. Every check box on the Settings pages is a switch
(`Widgets.CreateSwitch`, the same calls as `CreateCheckbox`: SetChecked,
GetChecked, SetDisabled, `.checked`, onToggle). Settings passes no word
beside it (the old "On" and "Show" went). A settings row flips the first
switch made on it when clicked anywhere (`row.flipsSwitch`, `rowSwitch`,
OnMouseUp; right click does nothing). Rows that pick several things are
chips (`Widgets.CreateToggleChip`, same calls; `Widgets.PlaceChips`).
Two to four short choices show side by side in a pick bar:
`Widgets.CreatePickBar` takes CreateChoice's opts and calls,
`Widgets.CreatePickDropdown` takes CreateDropdown's; both keep the
drop-down for more choices, headers, a multi pick or words wider than
`Widgets.PICK_BAR_MAX` (150). A pick bar is as wide as its words and
ignores SetWidth, so even-width checks skip `isPickBar`. The art is the
goal arrow's `Media/Arrow/Pill*.tga` and the game's round mask; no file
was added. The widget block is the same in all five `UI/Widgets.lua`
files ("Switch, pick bar and toggle chips"); a fix to one belongs in all.
Steps 2 to 5 (page list, one switch a group, changed marks, fewer words)
build on these. Tested in `tools/test_switches.lua` (Tradeskills:
`tools/test_uifit.lua`).

## Every arrow can be put away

The owner, 2026-11-29, after a player clicked Butler's Show the Way and could
not make the arrow go away: every arrow must always have a way to go away.
Butler was fixed first (its PR 414); this is the same fix. With TomTom,
taking our waypoint off TomTom more than `TomTomLink.ARRIVED` (40) yards from
it puts the arrow away (`Take` returns a second true and `ArrowUI:Draw` calls
`WayArrow:Clear`, as the close gem does), where before the pill came back in its
place. Closer than that, TomTom cleared it on arrival and the pill still
shows the last steps. And putting the arrow away takes off the gold world map marker laid with it (`SpotMarker.current.arrow`), which before stayed until you stood on it; a marker laid by something else stays. Never bring back an arrow the player put away.
Files: `Logic/TomTom.lua`, `UI/WayArrow.lua`, `Logic/WayArrow.lua`. Tested in `tools/test_wayarrow_away.lua`.

More of the same rule (2026-11-30, from Butler's PR 416). TomTom's "Clear
waypoint from crazy arrow" leaves our waypoint on its list, so it came back
at a reload or dungeon: `TomTomLink:Listen` hears TomTom's public
`ArrowTargetChanged` callback inside a pcall, `ArrowMoved` marks when its
arrow goes from our waypoint to nothing, and `Take` then forgets the arrow.
Another waypoint taking TomTom's arrow is not a clearing. This arrow leads to one place (`TomTomLink.LIST = false`), so TomTom clearing it on arrival forgets the arrow too (before, the pill popped up in its place); only a trip stop cleared within `ARRIVED` keeps the pill for the next step.
The close gem cancels what the arrow tracked, not only hides it (the owner,
2026-11-30): it forgets the place (`WayArrow:Clear`, `wayArrowPlace`) and takes off the map marker laid with it. Nothing brings it back but the player.

A newer Blackthornes arrow takes over for good (the owner, 2026-11-30, same
as Butler's PR 417): once this arrow has shown (`ArrowUI.shown`), another
arrow aimed later puts it away and cancels what it tracked, in the "not
Wins" branch of `ArrowUI:Draw`, where before it waited hidden and came back
when the newer one went. One that never showed yet (another arrow already
up at login) still waits, hidden.

Put away on arrival (the owner, 2026-12-05). `ArrowUI:PutAwayOnArrival` (UI/WayArrow.lua) times how long the
pill has said "You're there" at the same place (`ArrowUI.ARRIVED_HOLD`, 3
seconds; a gap of over a second between draws starts the count again),
then calls `WayArrow:Arrived()`, which is `Clear()`, as the close gem does,
map marker too. It works with TomTom's arrow too. No setting and no chat
line. Tested in `tools/test_wayarrow_away.lua`.

## Bought and Broken (2026-11-30)

The owner asked to see what he spent buying to disenchant against what it
gave, and said build it from a mockup (`ts-snipe-to-de-results`). A fourth
Disenchanting page, `UI/DisenchantLedgerView.lua`, over
`Logic/DisenchantLedger.lua`.

- Saved account wide per realm as `deLedger[realm].buys` (never rename it),
  2000 buys a realm, finished ones dropped first. Each buy: `id`, `n`,
  `paid`, `at`, `who` (GUID), `from` ("snipe", "quick" for Buy One,
  "search", "hand"), `broke`, `left`, `got`, `worth` (on the day),
  `salvager`, `brokeAt`. Nothing else saved changed.
- Written in `DisenchantBuys:OnBought(itemID, quantity, paid)`, which
  `AHBuys:Confirm` now calls with the price; when the gold leaves later,
  `AHBuys:OnMoney` sets the real price (`DisenchantLedger:Repriced`).
  `DisenchantBuys:Intend(itemID, from)` keeps where the search came from:
  Snipe passes "snipe", Buy One "quick", the tab "search". A hand mark
  (`Mark`) is written only with a buy log price from the last 30 days.
- `DisenchantLog` passes results and the Salvager flag to
  `DisenchantBuys:Used`, which gives them to the oldest open buy
  (`DisenchantLedger:Broke`). Settle and Unmark close the oldest open ones
  as left (`Left`), shown greyed as "Sold, not broken" and out of totals.
- Spent counts only what was broken (a stack's price shared out); Got is at
  today's lowest price (`Disenchant:GetMaterialPrice`), less `auctionCut`.
  The page tab shows only once this realm has a buy; nothing runs while
  the page is hidden. Tested in `tools/test_disenchantledger.lua`,
  `tools/test_disenchantledgerview.lua` and `test_disenchantingbags.lua`.

## Never above your own cheapest listing (2026-11-30)

A player's report, the owner said build it: the Sell list offered a writ at
5g while the player's own 75s listings were up, and matched others at
1g 50s a copper over their own 1g 49s 99c. Own auctions are left out of
`rival`, so with only yours up the price fell back on `market`, which your
old listings had set (and `Prices.Smooth` holds back a 3x drop for three
scans). Now `Profit:YourCheapest` holds a listing from the bags (`forSale`)
to `record.ownMin` when the book set the price (`market`, `uncontested`,
`match`, `undercut`; basis `yours`, `Profit.YOURS_WHY`). List At: Average
Price, Overcutting and random suffixes are left alone; the Prices tab, list
rules and Post at Minimum Profit still come after. A browse row held aside
as a lone low price (`Prices.BrowseLow`) still writes `ownMin`. Tested in
`tools/test_ownlisting.lua`.

## Less CPU in bursts (2026-12-01)

Players reported heavy CPU use; the owner said build all six fixes. At
rest Tradeskills was already quiet (every timer, OnUpdate and busy event
handler is guarded), so these are the bursts. None changes what a feature
does or shows.

- **Shared prices** (`Prices:SharedAnswer`, `Prices:SharedMoved`): a
  guild, realm or other-account price is counted as a change, by item
  (`Prices:Touch`), only when it moves what `Prices:GetValue` answers
  (value, "lowest", "min"). Each message used to move `Prices.changes`,
  and the auction house's Sell list (`UI.SellListKey`) was built again
  for prices a fresh scan of your own outranks. A module that stores a
  shared price must ask the same way. `tools/test_sharedpricesquiet.lua`.
- **One frame's time for all workers** (`Core/Util.lua`): the frame's
  limit is the largest `budgetMs` among the workers running, they take
  the first turn in rounds (`startOrder`), and each handles at least one
  item a frame. One worker alone is unchanged. `tools/test_workershare.lua`.
- **Disenchant deals after a scan** (`Disenchant:AnnounceDealsSoon`,
  `AnnounceRows`): a few items a frame, the same message and chime at the
  end. `AnnounceDeals` is still the at-once form.
- **Sharing a scan** (`GuildPrices:ShareSoon`, `RealmPrices:ShareSoon`,
  `GuildPrices.BatchesSoon`, `BatchItems`, `SendShare`): the once a minute
  look makes the messages over frames, the same ones byte for byte.
  `Share` and `Batches` are still the at-once forms. `Batches` and
  `BatchesSoon` are called with RealmPrices as self, so they ask nothing
  of self but its limits. `tools/test_sharesoon.lua`.
- **Bags** (`Data/Inventory.lua`): `Inventory:Snapshot` copies the walk
  `GetBagCounts` keeps (up to `SNAPSHOT_REUSE` seconds old; every bag
  event throws it away), and PLAYER_MONEY alone reads no slot
  (`bagsMoved`). `tools/test_bagreads.lua`.
- **Wait labels** (`ApplyWaitLabel` in `UI/Main.lua`): a button's words
  are set only when its label does not say them already.

Timed in the test runner before the change: the deals message 12.5 ms and
a share 13.7 ms for 7,500 priced items. `/bts perf` in game times every
event handler and the big jobs; ask for it before guessing at a hitch.

## Road to 300 data refresh (2026-12-01)

- `tools/forever_vendor_spots.py --sellers <sellers.json>` lays in recipe
  sellers Forever added that no save has seen, from the game's own data
  (Pexmit in Mount Hyjal with Runecloth Cuffs, Kor'gar in Riverglades with
  the Thorium Tube schematic, and a few more). Gold-only offers; a seller
  asking for standing or tokens is left for the game to show. A seller only
  goes in when neither a save nor the shipped file has that NPC, and a later
  save replaces it. The sellers file is made outside the repo and never
  committed.
- `tools/make_learn_spots.py --refresh <client tables>` lays a newer
  build's yellow, grey and items made over `Data/LearnSpots.lua`
  and keeps its trainers and vendors, so a game patch needs no Classic
  sources. It reproduces the shipped file byte for byte on the build it was
  made from. Run it with `make_forever_recipes.py` on every table re-pull.
- The Tailoring road now goes to 295 (was 280) on Runecloth Cuffs. Past 295
  every Forever Tailoring recipe is a drop, needs a standing or is Mooncloth
  (a cooldown), so the road still stops there.
- The owner's save had no trainer lines yet (`trainerRecipes` empty), so
  `Data/ForeverTrainerRecipes.lua` still holds 6 rows. Rerun
  `tools/forever_trainer_recipes.py` at the next fold-in after trainer visits.
- Tested in `tools/test_roaddata.lua` and `tools/test_forever_vendor_spots.py`.

## Road to 300: a stop at a cooldown craft's skill (2026-12-26)

Three professions have one more Stop At button, between 225 and 300: the
skill a craft with a cooldown needs. Tailoring 230 (Mooncloth, 18560),
Alchemy 275 (Transmute: Arcanite, 17187) and Leatherworking 250 (the Salt
Shaker, item 15846). `RoadPlan.COOLDOWN_STOPS` lists them. The first two
skills are read with `RecipeBook:GetSkill`, so fresh data moves them. The
Salt Shaker is an item: its 250 is the Leatherworking skill its tooltip asks
for, from the Forever client's item table (build 71619).

- Each profession has its own pick, account wide and off to start:
  `roadStopTailoring`, `roadStopAlchemy`, `roadStopLeatherworking` (never
  rename them). They are plain switches in the settings, so Set Default and
  the backup store cover them. `roadStopAt` keeps its name and meaning.
- `RoadPlan.StopAt(line)` gives the profession's pick, else `roadStopAt`.
  `RoadPlan.SetStop(line, value)` saves a click: 150, 225 or 300 takes the
  profession's own pick off and is saved for every road.
- Past that skill the button is grey and the road goes on to 300 (`StopFor`).
- A skill not between 225 and 300 shows no button: that is its one place.
- Tested in `tools/test_roadstops.lua` (the buttons, clicked),
  `tools/test_roadto300.lua` and `tools/test_roaddata.lua` (the real data).

## Road to 300: Use Merchant's Favor (2026-12-01)

The owner said build it from a mockup (Job 4 of the road plan).

- Forever's trade camps sell recipes for Merchant's Favor (Jim'bek and
  Beneris, Horde, The Barrens) or a token (Gorhak, Carved Centaur Totems).
  `VendorPins:RecipeSellers` hands them over with `costs` and no `gold`, so
  the road took them as free to learn. Now `LearnNext.OtherCosts(costs)`
  marks a seller's place `favor = n` or `token = true`, and `Place` picks a
  gold-only vendor first.
- `RoadPlan:Candidates` leaves token recipes off always, and favor recipes
  off unless "Use Merchant's Favor:" is on (`roadUseFavor`, account wide,
  never rename, off by default; Settings, Pricing page, ROAD TO 300).
- On: `place.favorWorth` is the favor times `MerchantsFavor:PerFavor()`
  (cheapest crate's cost a favor, 0 while none is priced), added to the
  point cost only, never to the road's gold total. `Plan` spends
  `RoadPlan.FavorHave()` down the road (opts.favor in tests); a recipe
  asking more than is left is not usable. The plan carries `favorUsed`
  and `favorHave`; `RoadPlan.FavorNote` is the line under the bar, and the
  step's learn line names the vendor and the favor.
- `MerchantsFavor.FAVOR_CURRENCY` is 3402 (seen in the shipped spots);
  `FavorHave` reads it before a turn-in taught the currency, only when the
  game names it Merchant's Favor.
- Only Horde favor sellers are in `Data/ForeverVendorSpots.lua` so far.
- Tested in `tools/test_roadto300.lua` and `tools/test_merchantsfavor.lua`.

## Steady routes (2026-12-01)

Guided travel step 1 (the owner said build it, 2026-12-01, from the guided
travel mockup). `Logic/Travel.lua` FILE_VERSION 3, the same file in all
five. A plan worked out on the clock (every `REPLAN` seconds) keeps the way
you are on unless the new one saves a tenth of the trip or 30 seconds
(`Travel.SWITCH_SHARE`, `Travel.SWITCH_SECONDS`, `Travel.ClearlyFaster`).
The kept way is costed from where you stand (`Travel.FromHere`: its first
walk or the Hearthstone starts here, the rest as it was; each leg from
`Search` carries its `cost`, and the plan keeps `legs`). A zone change, a
landing, a new place or the first plan still plan fresh (`Travel.due`). No
new words, no new saved keys. Tested in `tools/test_travelsteady.lua`, the
same file in all five, which loads `Logic/Travel.lua` by itself.

## The tram and teleports on a trip (2026-12-01)

Guided travel step 2 (the owner said build it, 2026-12-01, from the guided
travel mockup and its words). `Logic/Travel.lua` FILE_VERSION 4, the same
file in all five, with `Data/Travel.lua`, `UI/TravelCard.lua` and
`UI/TravelMap.lua` (a teleport, like the Hearthstone, draws no line).

- The Deeprun Tram: `tools/make_travel.py` writes `tram = { map, ends }`.
  The Stormwind door is the tram map's corpse spot in the Map table (where
  a ghost who died on the tram is put, the door you go in by). The tables
  place no Ironforge door, so where you come out of the tram is kept,
  account wide, in `travelTram[end]` (never rename), and the tram joins
  trips once both doors are placed (`Travel:TramEnds`). Coming off it is
  never a crossing on foot. A plan holds while you ride (`Travel.OnTram`).
  `TRAM_COST` 150 seconds. Words "Take the tram to NAME", "Get on at the
  NAME station".
- Mage and Druid teleports: `teleports[spell] = { town, side, continent,
  north, west, zone }`, the "Teleport:" spells on the Arcane and Balance
  lines (SpellName, SkillLineAbility), side from the race mask, spot the
  town's flight master until the landing is seen (Darnassus has none and
  waits). Only spells known (`IsPlayerSpell`/`IsSpellKnown`) and castable
  now (usable, so the rune is in the bags, no cooldown), the side's own,
  read in a pcall. Where one really lands is kept in
  `travelTeleports[spell]` (never rename), seen after
  UNIT_SPELLCAST_SUCCEEDED like the Hearthstone. `TELEPORT_COST` 40. A
  kept plan that starts with a Hearthstone or teleport the new search no
  longer offers gives way at once (`Travel.StillOffered`). Words "Cast
  SPELL" (the client's spell name), "It takes you to NAME".
- Use Teleports: (`arrowTeleports`, on unless switched off, never rename)
  on the Map page under Guide Me, shared through `UI/SharedChoices.lua`
  (`Travel:SetTeleports`).
- Lifts are not in yet: the client tables place no lift, only road signs
  near some.

Tested in `tools/test_travelways.lua`, the same file in all five.

Where a Hearthstone or teleport lands (bug pass, 2026-12-10,
`Logic/Travel.lua` FILE_VERSION 9): the next zone change within
`LAND_WAIT` (15 s) of the cast, or of the end of the loading screen it
brought (`Travel:LoadingDone` on PLAYER_ENTERING_WORLD, for a screen up to
`LOAD_LONGEST`, 60 s, after the cast). A Hearthstone into the zone it was
cast in brings no zone change; before, the next one (a ride into the next
zone up to a minute later) was kept as where it lands. Tested in
`tools/test_travelhearth.lua`, the same file in all five.

## Walking around danger (2026-12-01)

Guided travel step 3 (the owner said build it, 2026-12-01, from the guided
travel mockup and its words). `Logic/Travel.lua` FILE_VERSION 5, the same
file in all five, with `Data/TravelZones.lua`, `UI/TravelCard.lua` and
`UI/SharedChoices.lua`.

- Zone levels: `tools/make_travel_zones.py` writes `levels[zone] = { low,
  high }` from the mobs in Farmer's `Data/Data_Harvested.lua` and
  `Data/Data_ClassicDrops.lua` (a tenth of the mobs at or under the low
  end, a tenth at or over the high end; zones with fewer than 4 mobs and
  the capitals get none), and `sides[city]` for the six capitals.
- A zone whose low level is 5 or more above yours counts twice as slow to
  walk through, 6 times at 10 above (`DANGER_LEVELS`, `DANGER_FULL`,
  `DANGER_MOST`). The zone path is a cheapest-path search over the borders,
  zone middle to zone middle (`ZONE_HOP` yards when the client won't place
  them); the zone you start in and the zone you walk to never count. A walk
  between two zones costs its straight line times how much longer the safe
  way is than the plain one (`Travel.ZoneWalk`: `ratio`, `path`, `around`),
  so with no way round a flight or boat wins. The arrow follows the safe
  path (`Travel:Toward`).
- The other side's towns: its flight masters (`TOWN_YARDS` round) and its
  capitals (round to the nearer edge of their map, the flight master inside
  left out). The part of a walk inside one counts `TOWN_COST` times
  (`Travel.TownsOnWalk`), and the arrow aims `PAST_TOWN` times its size
  past its edge, on the side nearer the straight line (`Travel.PastTown`).
  One you start or end in never counts.
- Worked out per level and side (`Travel:Danger`, kept in
  `Travel.dangerNow`), one zone's routes at a time; walks between flight
  masters and docks are kept until your level changes. Nothing new on a
  timer.
- The step box's grey line, between the small line and the step count
  (`trip.around`): "Goes around NAME (level X to Y)" when the safe path
  left out a zone the plain one crossed and is really longer, "Goes around
  NAME (other side's town)" while the arrow aims past a town.
- Walk Around Danger: (`arrowDanger`, on unless switched off, never rename)
  under Guide Me in Settings, in all five, shared through
  `UI/SharedChoices.lua` (`Travel:SetDanger`).

Tested in `tools/test_traveldanger.lua` (the same file in all five, loads
`Logic/Travel.lua` by itself) and `tools/test_stepbox.lua`.

## The corpse run and the minimap trail (2026-12-01)

Guided travel step 4 (the owner approved the plan and mockup 2026-12-01:
`Docs/handoff/guided-travel-plan.md`, `Docs/mockups/guided-travel-steps-1-6.html`).
Shared files: `Logic/Travel.lua` (FILE_VERSION 6), `UI/TravelCard.lua`,
new `UI/TravelTrail.lua` (in the TOC after `UI\TravelMap.lua`), test
`tools/test_travelcorpse.lua`, the same in all five.

- **Lead Me to My Body:** (`arrowCorpse`, on unless switched off, never
  rename). As a ghost, `Travel:Use` returns a trip with `corpse = true`,
  `line = "Your body"`, aimed at the body and with no `plan`, before
  anything else, even with Guide Me: off. Each addon's arrow `TripState`
  shows how far as the second line, and its pill takes the title "Your
  body" with a ghostly blue edge and rim (`COLORS.edgeGhost`, `rimGhost`).
  The step box hides (no plan). The body's spot: `C_DeathInfo.GetCorpseMapPosition`
  in a pcall, else the older `GetCorpseMapPosition`, on the continent's map
  then the map you stand on (`Travel.Corpse`). Nothing given, 0,0, or the
  other continent: no corpse run, the arrow carries on. `PLAYER_UNGHOST`
  and the corpse run itself set `due`, so the trip is worked out fresh the
  moment you are alive. `Travel:Guide` gives nothing for a corpse run.
  Not yet seen in game: the arrow check (`/farm arrow check`, `/beq arrow
  check` and the like) prints a "body's spot:" line from
  `Travel.CorpseCheck` to probe it.
- **Trail on Minimap:** (`arrowTrail`, on unless switched off, never
  rename). Pale gold dots with a dark ring on the minimap, every 25 yards
  (`TravelTrail.GAP`) for 200 yards ahead (`AHEAD`), while the arrow points
  (`state.mode == "point"`): at a trip's stop, else from `state.yards` and
  `state.bearing`. The dots lie on a line laid from where you stood to the
  aim, laid again when the aim moves 20 yards, you stray 40 off it or pass
  its end. Dots behind you fade over 30 yards; none within 6 yards of you.
  Placed again only when where you stand, the minimap's turn, zoom or
  shape changed (10 looks a second, at most 11 dots made once). Only one
  copy draws: `_G.BlackthornesTravel.trail = { by, at }`, held 0.5 s. No
  dots on a flight, in a dungeon, or while the addon's pill (or Equipment's
  small panel) is hidden.
- Settings rows on the Map page under Guide Me, after Walk Around Danger:,
  as switches; both in `SETTING_KEYS` and on the shared choices board
  (`UI/SharedChoices.lua`).

## Boat and zeppelin waits (2026-12-01, new timetable 2026-12-23)

Shared, the same in all five: `Logic/Travel.lua` (FILE_VERSION 11),
`Data/Travel.lua`, `tools/make_travel.py`, `tools/test_travelboats.lua`.

What was wrong: the loop was guessed from one ride (both rides plus a
minute at each dock) and never put right. A real save had 270 seconds after 11
rides for a loop of 356, so an hour after a ride the wait was random. The
search believed it and sent a player from Orgrimmar to Undercity by way of
Grom'gol. The docks were signs and flight masters, up to 320 yards from the
ship, so most boats could not be learned at all.

- **The loop comes from the client's tables.** `make_travel.py` works out
  each ship's loop from its path in TaxiPathNode: 30 yards a second, gaining
  1 yard a second each second (the game's own object cache gives these for
  both Orgrimmar zeppelins), along the smooth curve through the points, plus
  its waits. A path is cut at each jump or change of continent, and
  the first and last point of a piece only bend the curve. In
  `Data/Travel.lua` a ride is `{ a, b, kind, side, loop, there, back, turn }`:
  on board each way, and from leaving a until it leaves b.
- **Each ride has a dock of its own at each end**, where the ship stops
  (`undercity` and `undercitygromgol`), so the arrow leads to the right
  platform. A harbor's docks share its name.
- **A ride only says where in its loop the ship is.** Dock to dock must take
  what the tables say, within 20 seconds (`RIDE_SLACK`), or it was another way
  there. Kept in `travelBoats["a>b@realm"]` (never rename; realm is the number
  in your GUID): `leave`, `ride`, `loop`, `seen`, `at`. Read for 6 hours
  (`RIDE_FRESH`), since a server restart starts every ship anew. Rows with no
  realm are from older versions: never read, never deleted.
- With no fresh ride the step gives no time ("Wait times show after your
  first ride" only before the first), and a trip counts half a loop.
- **Never two ships in a row to a harbor one ship sails to**
  (`Travel.OneShip` in `Search`), even when the clock says it is sooner.
- **On board** (`Travel:RideTick`): carried with no speed of your own soon
  after standing at a dock. The trip holds, the step gives no time,
  no walk or border crossing is learned, and the trip is worked out
  afresh when it docks.
- Out at sea the client may name no zone. The trip used to be dropped there
  and its steps counted from 1 again; it is kept for 2 minutes
  (`NO_ZONE_KEEP`).
- **The newer ships** (FILE_VERSION 11): boats Stormwind Harbor to Auberdine,
  Feathermoon to the Forgotten Coast (Alliance) and Steamwheedle Port to
  Powderfuse Port (both sides), and a skycutter for each side to Zephras Isle
  (from Dalaran, and from Mulgore). A skycutter is a ship like the rest
  (`Travel.SHIPS`), with the words "Fly to ...".
- **One boat, three stops:** Menethil Harbor, Southshore, Auberdine and
  straight back to Menethil Harbor (path 11167), so it is three rides. The tables
  also hold its old path, 295, without Southshore; 11167 was made for this
  game and has the same two docks, so that is the one used.
  Its minute at the stop in between does not end the ride (`AtStopBetween`).
- **An island on its own continent** (`DATA.islands`, `ISLANDS` in the tool):
  a walk on or off costs `SWIM_COST` more, or the straight line over the
  water beats Feathermoon's boat every time.
- The newer ships, their docks and who may ride them come from the tables. None
  has been ridden to check yet.
- Not yet seen in game: whether `GetUnitSpeed` is 0 on a moving ship, and
  whether all layers of a realm share one loop. The arrow check prints "boat
  and zeppelin times known: N of 14".

## Learned paths (2026-12-01)

Guided travel step 6, the last approved one (plan and mockup as for step 5).
Shared: `Logic/Travel.lua` (FILE_VERSION 8), new `Data/TravelPaths.lua`
(in every TOC after `Data\TravelZones.lua`; full restart), test
`tools/test_travelpaths.lua` and tool `tools/make_travel_paths.py`, the
same in all five. No switch.

- Kept: `Travel:WalkTick` runs on the dock ticker's beat (2 s). While you
  walk (not on a flight, the tram, as a ghost or in a dungeon) it keeps a
  spot every 20 yards, the last 30; crossing into a bordering zone starts
  `overLine`, which takes 8 spots more. A move faster than 40 yards a
  second, a Hearthstone or a teleport ends the walk. `Travel:NotePath`
  thins each side of the line (6 yards), and keeps it account wide in
  `travelPaths["From|To"]` (never rename): `c`, `x` (first spot past the
  line), `t` (tunnel: the subzone name when 2 or more spots were
  `IsIndoors`), `r` (length against straight), `w` (walks), `a`, `p`
  (north, west, ...). Only 150+ yards end to end and at most 1.6 times
  straight; a straighter walk takes the place of the one kept.
- Only one copy keeps paths (`Travel.KeepsPaths`: newest FILE_VERSION,
  then first addon by name); the others read it through `Travel:Kept`.
- Followed: `Travel:Path(from, to)` reads that way or the other way back,
  the straightest of the saves and `ns.TRAVEL_PATHS`. `Travel:FollowPath`
  (from `Toward`) takes a path within 300 yards when going by it costs at
  most 1.5 times the straight way, and aims 40 yards ahead along it. Just
  past a line, the end of the path that brought you is followed too.
  Lookups are cached 5 s (`PathTries`).
- A walk into the next zone used to get no trip at all; now
  `WorthATrip` gives it one when a path is near and on the way, so the
  step box shows "Walk to NAME".
- Words: "Through the tunnel at NAME" (the subzone name as the client
  wrote it, so a shipped name is English) or "Along the road to NAME"
  (no second "toward NAME"). The arrow check prints "walking paths known".
- `UI/TravelMap.lua` was left alone: the world map line stays straight.
- Not yet seen in game: whether `IsIndoors` is true in Forever's tunnels.

## Road to 300 steps keep their order on the queue (2026-12-02)

A player on Discord: Level Up showed 214 to 219 Big Voodoo Robe, then 219
to 225 Nightscape Pants, but after Queue To 225 Craft Next picked the pants,
since "Craft what frees bag space first" chose them. A later step may give
no points yet. `RoadPlan:QueueStep` now tags its craft with
`Queue:MarkRoadStep(recipeID, line)` (`forRoadStep` on the entry, never
rename it), and `Crafting:PickNext` lets only the first ready road step be
picked under My Order. Crafts queued by hand still go by bag space. The
Queue's negative profit beside Level Up's 0c is not a bug: Level Up counts
gold spent (materials owned cost nothing), the Queue counts the sale against
what the materials are worth. Tested in `tools/test_roadqueueorder.lua`.

## Tags from a merged release PR (2026-12-02)

The owner asked for a release to take one go-ahead. A merged release PR is
now the release: `.github/workflows/tag-release.yml` runs when a pull
request from this repository titled exactly "Changelog for X.Y.Z" merges
into main. It names the tag with `tools/release_tag.py` (the title matched
whole, anything else refused), runs `tools/check_release.py` (CHANGELOG.md
and `ns.RELEASED_VERSION` must say that version) and
`tools/check_private_files.py`, tags the merge commit `vX.Y.Z` and starts
`release.yml` for that tag (`workflow_dispatch`, since a tag pushed from a
workflow starts nothing by itself). `release.yml` is otherwise unchanged
and runs only for a `v` tag: the tests and the clear-to-post check still
come before any upload. A tag that exists is never moved. A tag pushed by
hand still works. So never title a PR "Changelog for X.Y.Z", or merge
one, before the owner's go-ahead. The same files are in all five addons; a
fix belongs in all. Tested in `tools/test_release_tag.py`.

## No Forever labels (2026-12-02)

The owner, 2026-12-02: the addons are made for Forever, so nothing is
tagged, labeled or sorted apart as "Forever" or "Forever's own". The
recipe notes "New on Forever. Where to get it (learn it) isn't known yet."
lost their first sentence, and `/bts sellprice` says "reported in game".
`tools/test_noforeverlabel.lua` fails on any quoted string in Core, UI or
Logic that holds "Forever", outside comments and the About note. The same
rule and test are in every addon.

## Learn Next and Road to 300 without the stall (2026-12-02)

A player's clip showed a long hitch each time the window opened on the
Level Up tab or its Learn Next or Road to 300 view was picked. Measured in a
fake game with the real shipped data: Learn Next took about 200 ms and made
97 MB of junk on every show, Road to 300 about 120 ms the first time.

- `VendorPins:RecipeSellers` and `VendorPins:SeenAt` built `Known()` (a
  copy of every shipped vendor) on each ask, and the views ask several
  times a recipe. Now the shipped spots are sorted once by recipe item
  (`VendorPins:RecipeVendors`) and by name (`VendorPins:NamedLike`), kept
  while `ns.FOREVER_VENDOR_SPOTS` and `ns.FOREVER_TRAINER_SPOTS` are the
  same tables. The account's own vendors and trainers (at most
  `MOST_VENDORS`) are read fresh on every ask and win over the shipped
  record of the same NPC, as in `Known()`. `Known()` itself is unchanged.
- `UI/RecipeBookView.lua` keeps the valued list (`ListKept`, `ListKey`)
  while the prices, bags, settings, Profit: choice, queue, recipes known,
  profession window, vendors seen, skill levels and the view's own choices
  stand, and makes it again at least every `RecipeBookView.KEEP_SECONDS`
  (60). Each show gets its own copy of the list. This covers the Profit
  tab's Recipes to Learn view too.

After: Learn Next about 30 ms the first time, then about 5 ms; Road to 300
about 16 ms the first time. Tested in `tools/test_learnviewspeed.lua` (the
answers, no `Known()` built, and a junk budget over every shipped recipe
seller) and the "kept" part of `tools/test_recipebookview.lua`.

## Items the game won't disenchant (2026-12-02)

The Dreambough Wand can't be disenchanted. Forever added it as an
Enchanting craft; it looks like any green wand, so the lists took it for
disenchantable. `Disenchant:IsDisenchantable` now says no to:

- any gear an Enchanting recipe makes (`RecipeBook:IsMadeBy(itemID, 333)`,
  read once from the book and windows seen, beside `IsCrafted`), on top of
  the old four Classic wands by ID and name;
- any item the game itself refused: `DisenchantLog:OnUIError` hears
  `SPELL_FAILED_CANT_BE_DISENCHANTED` or `ERR_CANT_BE_DISENCHANTED` (the
  client's own words) within 5 seconds of a bag click while a spell waits
  for a target, and `Disenchant:NoteRefused` keeps the clicked item in
  `refusedDisenchant[itemID] = true`, account wide (never rename it).

Every list, worth and Butler job asks `IsDisenchantable`, so all follow. No
new player words. Tested in `tools/test_refuseddisenchant.lua`.

Which item the game refused (2026-12-12, after the bag click hooks went):
the bag button under the mouse while the spell still waits for a target;
else the item the tab's own Disenchant button was clicked for within a
second (`Disenchanter.lastClick` and `lastItem`, set in its PreClick,
because the mouse is on our button then); else the item a Disenchant went
out at within 5 seconds. An item the game only locked (`aimed.lock`
without `aimed.sent`) never counts: the game locks an item for a move, a
sale or a letter too, and a refusal soon after one marked that item for
good. A lock counts once `UNIT_SPELLCAST_SENT` for Disenchant came within
a second of it, before or after. Tested in `tools/test_baguse_notaint.lua`.

## Sub-crafts stay with the character who makes them (2026-12-02)

A player on Discord: a potion queued on the alchemist got a Stonescale Oil
sub-craft, but the herb alt never offered the eels. With "Let alts make
sub-crafts" off, `Queue:RebuildDependencies` runs on whoever is logged in
(after a mail, a price change or a scan) and found sub-crafts with
`Cost:FindRecipeForItem`, this character's recipes only. On the herb alt
the oil fell off the shared queue, so `QueueMail:GetPlan` never listed the
eels. Now `KeepTheirs` (Logic/Queue.lua) keeps a sub-craft the last plan
had another character making for their own craft, sized again to what
they hold (`HeldBy`). Nothing new is planned for them; that waits for
their login. The logged-in character's own crafts work as before. No new
player words. Tested in `tools/test_subcraftmailalt.lua`.

## Sub-crafts from held materials no one lists (2026-12-03)

A player on Discord: fished Stonescale Eels sat on a herb alt, but no eels
were listed, so making Stonescale Oil had no price and the alchemist was
told to buy the oil. `HeldUnpricedPerUnit` in `Logic/Cost.lua`: when every
unpriced material of a sub-craft is one your characters hold enough of for
the line (`Inventory:GetOwnedCount` plus `GetAltTotal`, this realm and
side), making is priced at what the rest costs, and the queue plans it as
usual, so the alt offers the material by mail. Too few held, it is bought
as before. Tested in `tools/test_heldunpriced.lua`.

## The daily price list (2026-12-03)

The owner said build it, from the price trends and sell speed mockup.
`Logic/DailyPrices.lua` reads the Blackthornes Prices addon inside a pcall,
no TOC dependency: `_G.BlackthornesPrices:Get(itemID)` (market, cheapest,
quantity, at) and `:Trends(itemID)` (week, month, soldPerDay, days, at),
region wide on the player's side. Keep both calls stable; they live in that
repo's Core.lua.

- `Prices:GetValue` asks it last, after your scans, other account, guild,
  realm, TSM and Auctionator. "rival" never asks.
- The tooltip (`UI/ItemTooltip.lua`) fills Auction Value, Lowest Posting,
  Sold a Day and Listed Now from it only when nothing of yours has them,
  tagged "(daily prices)" (with its age past 3 days, or "5h ago" on Listed
  Now). It adds Week Average (your own scans' 7 day average first,
  `OwnWeekAverage`), Month Average (tagged when the week was yours), Trend
  (30 Days) (only when your own Trend line has nothing) and Sells In
  (listed now over sold a day, both yours or both the list's, never one
  of each: yours count one auction house and the list's the whole region,
  `DailyPrices.SellsInFor`, 2026-12-04).
- Week needs 7 days of list history, Month and Trend 30
  (`DailyPrices.WEEK_DAYS`, `MONTH_DAYS`). Trend, Sold a Day and Sells In
  from the list go once it is over 3 days old (`STALE_AFTER`).
- The Sell list row (`UI/PostPanel.lua`, `PostPanel.OutlookText`,
  `LayOutlook`) gets a last line under the price: "Price up 11% this
  week." (profit), "Price down 18% this week." (warn), "Price steady."
  under 10%, then "Sells in about 5 days." Own scans first
  (`DailyPrices:Outlook`). Nothing known: no line, and the row keeps its
  height. The up and down marks are the game's `Interface\Buttons\Arrow-Up-Up`
  and `Arrow-Down-Up`, tinted.
- Tested in `tools/test_dailyprices.lua`.

## Cooking and First Aid read by their own lines (2026-12-03)

A Discord report: at 225 Cooking, Have Skill on Level Up > Learn Next hid
every Cooking recipe. Forever's `GetAllProfessionTradeSkillLines` lists only
the nine main professions (seen in the owner's save: seven characters, no
Cooking or First Aid entry in `professions`, while Cooking recipes carry
2939), so `Recipes:GetLearnedProfessions` never has Cooking or First Aid.
`Recipes:GetLearnedWithSecondary()` adds them, read by
`Recipes.SECONDARY_LINES` (2939/185, 2942/129), each entry under its classic
line. `UI/RecipeBookView.lua` uses it for its profession menu and SKILL
column. Tested in `tools/test_learnedskills.lua` and
`tools/test_recipebookview.lua`.

Later the same day the read moved to the source: `Recipes:GetProfessions`
adds Cooking and First Aid through `Recipes.ReadSecondary` (only when
learned, so a login read at 0 adds nothing), so `GetLearnedProfessions`,
the saved `professions` and every reader (Wishlist, RoadPlan, Shuffle,
Butler's Holdings, AltLevelUp, Level Up) have them.
`GetLearnedWithSecondary` is gone: `GetLearnedProfessions` has them all. Butler's
`GoldGoals.Professions` reads its own list and got the same fix there.

## Opening a profession without a hitch (2026-12-03)

The owner felt a short hitch each time a profession window opened. Measured
in the fake game with his real save (full TOC loaded, timers queued), the open
cost 124 ms in one frame, then 50 ms and 49 ms in the frames after:

- The one window opened on the tab used last (`ns.db.lastTab`, here
  Disenchanting, which prices every deal), and the Crafting tab took over a
  frame later, once the window docked. Now `TSTabs:Arriving(place)` is set as
  `AtDock` or `AtAuctionHouse` opens the one window, and `UI:SelectTab` asks
  `TSTabs:HoldDraw(key)`: a tab other than that place's own (`ArrivalTab`) is
  drawn only if it is still up once the window docked, or after
  `TSTabs.ARRIVAL_WAIT` (1 s) (`TSTabs:DrawHeld`). The Mail tab shows only
  with something to mail, so at the mailbox the tab used last is drawn then.
- A tab picked while `UI.window` is out of sight is not drawn
  (`UI.drawHeld`); the window's OnShow draws it a frame later unless picking
  it again drew it (`TSTabs:DrawOnShow`). Closing the profession window with
  Escape rebuilt Disenchanting for a window already gone.
- The craft pane worked out every row at the open, again as it moved into
  the one window (`IntoOne`) and again from the 0.5 s look at the open
  (`Attach`). Now `CraftPanel:ApplyRows` keeps the rows with
  `CraftPanel:RowStamp()` (window, prices, queue, bags, recipe count), and
  `RefreshKept` shows them again for `KEEP_ROWS_FOR` (2 s) while the stamp and
  order key stand. Opened again on the same profession (same order key),
  `RefreshOnOpen` leaves last open's rows up and works out fresh ones over
  frames (`RefreshInSlices`).

After: 55 ms in the opening frame on a first open (one pass over the rows),
nothing over 17 ms after it, and no pass over the rows in the frame of a
second open. Tested in `tools/test_professionopen.lua`.

## Starters a trainer teaches (2026-12-04)

A player's report: Road to 300 told a 13 alchemist to make 37 Elixir of
Minor Strength, and Learn Next called it a Starter at 1. On Forever the
trainer teaches it (Classic's Elixir of Lion's Strength, 2329) at Alchemy
15 for 50 copper. Classic's book marks it `s = 1`, and `record.starter`
counts as known on the road.

- `tools/make_forever_recipes.py` reads AcquireMethod for every book
  starter: a spell whose profession rows are all 0 (trainer) goes in the
  data file's `trained` list, which takes `s` off. At build 71139 only
  2329 is there; every other starter still comes with the profession
  (Minor Healing Potion is gone, Basic Campfire is 3 and kept).
- `Logic/RecipeBook.lua`: `FOREVER_SKILLS` gives it 15 and
  `FOREVER_TRAINER_COSTS` 50 copper by English name, until a trainer's
  window is read. A trainer row with a price above 0 sets
  `starter = false` for any recipe.
- Not changed: Enchant Bracer - Minor Deflect (7428) is a starter in the
  client's tables, though one save at Enchanting 3 lacks it. Ask for a
  trainer screenshot if a player reports it.
- Tested in `tools/test_recipebook.lua` and `tools/test_forever_recipes.py`.

## Smooth play: lists worked out over frames (2026-12-04)

The owner asked for a pass over every hitch. Timed with the whole TOC loaded
in a fake game and his real save (the rig in the project's
`Docs/handoff/ts-profession-open/`, with item facts, bags and a mailbox
added). What was found and what each does now:

- **Login** drew the Profit and Level Up lists with the window shut (215
  of 256 ms). `RecipeBookView`'s `tab.ShowView(key, built)` leaves the list
  alone when the tab is built out of sight; the first showing draws it.
- **First pick** of Profit, Level Up, Disenchanting and Prices works the
  list out over frames (`RankInSlices`, `BuildInSlices`, the Prices
  worker) under "Working it out...", where it used to be at once. A click,
  a filter or a search still answers at once.
- **Loot and coins** with a list up (`UI:OnInventoryUpdated`) go through
  `UI:RefreshActiveTabOverFrames`, which takes a tab's `refreshPicked`: the
  rows up stay and the list is worked out a few rows a frame (53 and 68 ms
  became 4 to 6 ms slices). Level Up's own PLAYER_MONEY redraw does the
  same. `UI:RefreshActiveTab` is still the at-once redraw for clicks.
- **Learn next on Level Up**: `LearnNext:BeginRows`, `RowOne`, `FinishRows`
  (GetRows is these three). The tab's worker takes the recipes known, then
  the ones to learn, and keeps them with `KeepLearnBuilt`.
- **Mailbox** (46 ms on open, 12 ms a mail taken): `Mail.AnyHeldSale` lets
  a reading skip `SettleHeldSale` unless a sale's gold is held, and only a
  sale settled counts as written (so `FoldNamedSales` runs when something
  was). `Mail:NameIndex` is kept and reads only entries added since
  (`Mail:NamesMoved` starts it afresh). `Mail:OutputNames` reads the
  crafted items' names once a frame for `ResolveItemName`.
- **Settings** sized the whole save (`TidyUp:Measure`, 3 ms of every frame
  for about 6 s) at every draw of the tab. `ShowSaveSize` starts it only
  with the Data page up and the window showing.

Looked at and left: item hovers (0.3 ms, 4 ms at worst for a recipe),
looting with the window shut, level up, zone changes, vendors, the bank
(under 2 ms each); a full scan's last frame (about 25 ms); the Prices tab
picked again (about 11 ms to read 7,600 rows' ages); the Settings tab's
first build.

`tools/fullgame.lua` is the rig for tests: every TOC file in its own table
of globals, a made-up save (`Full.Save`), time counted instead of measured
(`game:Cost`, `game:Frames`, `game:Worst`). `tools/test_smoothplay.lua`
walks the steps above in it. New frames start shown there, as in the game:
a list's `IsVisible` follows its parents.

## Lost deposits on the Sales tab (2026-12-04)

A player asked, the owner said build it: an expired or cancelled listing
keeps its deposit, and the Sales tab showed no loss for it. Now:

- When the mail is read, `Data/Mail.lua` (Describe) saves `lostDeposit`
  on the expired or cancelled entry, from `Profit.DepositForListing`
  (the deposit remembered in `ns.db.deposits`, any listing length). Saved
  once, so a later deposit can't change it. None seen yet: none saved.
  Never rename `lostDeposit`; it rides the account link too.
- `Profit.LostDepositOf(entry)` is what every view counts: 0 for a sale,
  an old entry, or with Ignore Deposit ticked.
- Recent, all shows it in red in the money column. By item: the row line
  says "deposits lost X", the card has "Lost deposits", and `profit` takes
  it off (`bucket.lostDeposits`).
- Profit by method: `MethodProfit:Summary` puts it under the method a sale
  of the item then would have (`AddLost`), so an item that never sold shows
  as a loss; groups and items carry `lost`, and `total.lost` (counted
  methods only) comes off `total.profit`. Entries leaving the ledger keep
  it in `methodLog[realm].lost` (never rename).
- Gold in and out is unchanged: it counts the deposit when you post. The
  two views are never added together.
- Tested in `tools/test_lostdeposits.lua` and `tools/test_sales.lua`.

## Worth More As on tooltips (2026-12-04)

A Discord ask, built from a mockup the owner approved. The Sell list's
"Worth more as" line on any item tooltip: `ItemTooltip:AddWorthMoreLine`
asks `SisterKeeps:BetterCraft(itemID, WORTH_MORE_CARRIED, auctionValue)`,
the same check `CraftReason` uses (Butler:CraftFor, a recipe the character
playing knows, beats the listing after the cut). The tooltip does not need
Craft First; the Sell list still does. Only on priced items, last of
Tradeskills' lines. Off / Shift / Always on the Tooltips page ("Worth More
As on Tooltips:"), TooltipShift key `worthmore`; saved as
`tooltipWorthMore` (default false) and `tooltipWorthMoreShift`, never
rename. Weighed with a fixed 1000 carried so Butler's kept answer serves
every stack. Tested in `tools/test_worthmoretooltip.lua`.

Use My Minimums and Extra Profit (2026-12-06, a Discord ask, mockup
approved): `BetterCraft` also returns the extra over selling one (copper)
and that as a percent of what one brings after the cut. The tooltip shows
it indented under Worth More As ("Extra Profit:", same Shift choice).
"Use My Minimums:" (switch under Worth More As on the Tooltips page,
`tooltipWorthMoreMinimums`, default false, never rename) makes
`BetterCraft` answer nil for a craft whose extra on one craft (extra times
`per`) misses Minimum Profit, or whose percent misses Minimum Margin, from
`Profit:MinimumsFor(recipeID)`. So it covers the tooltip and the Sell list.

## Pick a craft on the Queue tab (2026-12-04)

A player asked to see one queued craft's materials. A left-click on a
craft row picks it (`ns.QueuePick` in `UI/Tab_Queue.lua`): the row is lit
in place of the craft being made, MATERIALS NEEDED becomes the craft's name
(wrapping, the headings moving down under it), and a Show All button
(the existing `L["Show All"]`) sits at the panel's top right. A second
click, Show All, or the craft leaving the rows shown puts the whole list
back. The pick is kept by recipe, sub-craft or not, and crafter, so a
redraw that builds the sub-craft rows anew keeps it. Nothing is saved.

`Queue:ShoppingListFor(entry)` builds the list from `Queue:ScopeFor`: the
craft plus each sub-craft on the queue that makes one of its materials
(`forRecipes`), cut to this craft's share of it, all the way down. It runs
the same `BuildShoppingList`, which now takes an optional scope (only those
crafts, only the buys asked for that recipe). Have counts everything owned,
as if it were the only craft (the owner picked this over sharing it out
down the queue). Never kept; `GetShoppingList` is unchanged, and the
alt-craft chat line still reads the whole list. Tested in
`tools/test_queuepick.lua` and the Queue part of `tools/test_uifit.lua`.

## Bronze Plate buttons (2026-12-04)

The owner picked style 4 of the button mockups for every button in all five
addons. `Widgets.CreateButton` draws it; the colors and painting live in
`UI/Theme.lua` (`bronzeTop`, `bronzeBottom`, `bronzeLitTop`,
`bronzeLitBottom`, `plateTop`, `plateBottom`, `plateShadow`;
`Theme.PaintPlate`, `Theme.PlateLabel`, `Theme.PlateSheen`), the same in
every addon.

- Main button (`opts.primary`): face fades from `bronzeTop` to
  `bronzeBottom`, 1 px `metal` edge with an `accent` top edge, a faint
  `accentHi` line inside the top, words `accentHi` with a black shadow.
  Under the mouse the face goes to `bronzeLit*`, the edge to `accent` and
  the top edge to `accentHi`. No glow, at rest or under the mouse.
- Other buttons: face `plateTop` to `plateBottom`, `border` edge, `accent`
  words; under the mouse the edge goes `accent` and the words `accentHi`.
- Held: the face drops a step darker (`Theme.PLATE_PRESSED`) and the words
  move down 1 px. Disabled words stay in their dim key.
- Danger buttons keep `loss` words and edge on the plain plate.
- A button with `opts.baseColor` (over the game world) keeps its flat face.
- The Blizzard window style still dresses buttons in the game's red with a
  gold label; nothing there changed.
- The old solid gold face with dark "ink" words, the bevel and the halo are
  gone from buttons. Switches and picked segments still use gold and ink:
  they are not buttons.

## The Buy Materials button going missing (2026-12-04)

Players reported the button above the vendor window gone. Its code was not
broken: every recipe in a large save, queued in turn in the whole addon,
got its button. With Blackthornes Butler loaded the button hides when
nothing here is to be bought (2026-11-21), and it hid the same way when
the vendor did sell a needed material that was held back, with no word why.

What holds a vendor material back (`Vendor:GetNeeded`):

- "AH for Vendor Items:" (`vendorItemsOnAuction`) is on, or the material is
  set to Buy on the Level Up tab, and the auction house is cheaper
  (`CheaperAtAuction`). Counted as `cheaperElsewhere`.
- "Alts Make Sub-Crafts:" (`queueAltCrafting`) is on and an alt makes the
  craft (`MyShortfall`, 2026-11-27). Not counted yet.
- It is already owned, in the bags, the bank or the mailbox.

What changed:

- The button is never greyed for a material that is cheaper at the
  auction house (the owner, 2026-12-04: the player decides). When every material this vendor sells
  is cheaper there, `Vendor:GetNeeded` returns those as its lines, each
  marked `cheaperAtAuction`, so the button, Butler's Buy row and
  `/bts buy` all buy them here. The hover lists them and ends with the
  count that is cheaper at the auction house (words that were already
  there). With a material this vendor is the place for, only that is
  offered; the rest are offered once it is bought.
- `Vendor:ReadOpenVendor(visit, again)` reads the vendor 0.2 s after it
  opens and again after `Vendor.READ_AGAIN` (0.5, 1, 2 and 4 s) while the
  list is empty or an item's link is not loaded (`lastCount`,
  `lastUnresolved`). `Vendor.visit` counts vendors opened, so a reading
  left from the last vendor stops. The scan runs in a pcall: an error
  while the new prices were drawn used to end the reading before the
  button was put up.

Still open: the alt case hides the button with Butler loaded and gives no
reason without it. It needs new player words, so it waits on the owner.

Tested in `tools/test_merchantmissing.lua`.


## Brighter words on see-through panels (2026-12-04)

The owner picked "Brighter Words, Thin Outline". While the Goblin Gold bar
(`goldTrackerSeeThrough`) or My Auctions (`auctionTrackerSeeThrough`) is
see-through and the mouse is off it, every word gets the font's OUTLINE flag
and the greys (`muted`, `dim`) turn `mutedSeeThrough` (#EFE6CF). Each
panel's `LightWords(lit)` calls `Theme.WordsOverWorld(frame, on)` in
`UI/Theme.lua` (the same as in Farmer and Equipment) only when that changes.
It keeps each word's own flags and color and wraps that word's
`SetTextColor` and `SetFont` once, so a redraw while see-through keeps the
look and still updates what comes back. Words that already have OUTLINE or
THICKOUTLINE are left alone. The shadow keeps its old rule. The step box
(`UI/TravelCard.lua`, the same in all five) colors its grey lines parchment
as it makes them. Tested in `tools/test_seethroughwords.lua`,
`test_goldgoalclear.lua`, `test_auctiontrackerui.lua` and `test_stepbox.lua`.


## One Settings window (2026-12-04)

The owner said build it (2026-12-04), from the one-settings mockups and
word tables. One window for every Blackthornes addon, 940 by 580, in the
house look: the name "Settings" in the top left corner (no plate), Find a
Setting in the title row, the minimize and close gems. Three columns:
All Addons and each loaded addon on the left, with the owner's emblem
under them; the picked addon's pages in the middle; that page's rows on
the right, one setting a row on dark glass, the control at the row's
right end, with the hand-drawn scroll bar.

- `UI/OneSettings.lua`, FILE_VERSION 1, is the same file in all five (a
  fix to it belongs in all five). Every copy signs up in
  `_G.BlackthornesOneSettings`; the highest FILE_VERSION builds the window
  (the first loaded on a tie). `ns.OneSettings:Join(key, entry)`,
  `:Open(addonKey, pageKey)`, `:Toggle()`, `:IsShown()`. The entry fields
  are listed at the top of the file.
- A page's rows are built by the addon that owns them, with its own
  widgets and words, the first time the page shows, through a kit:
  `kit:Section`, `:Row`, `:Switch`, `:Pick` (a pick bar for two to four
  short words, else a drop-down; `control.choose(value)` picks one),
  `:Button`, `:Confirm`, `:Stepper`, `:Box`, `:Note`, `:Custom`,
  `:Reload`. Each control reads its value again every time its page shows
  (`kit:OnSync`), so no Refresh list is needed.
- All Addons pages: Visual Styles, Panels, Arrows, Tooltips, Sounds,
  Sharing, What's New, About. A page with nothing on it is left out. The
  shared rows set every addon at once: each addon's `write` (the quiet
  writer it gives UI/SharedChoices.lua) and `set` (windowScale,
  oneWindow, resetWindows), the look choices through
  `SharedChoices:SetLook`, Mute All Sounds through `SharedChoices:SetMute`.
  One Window and Window Locations are written once
  (`OneSettings.ONCE`). Each addon adds its own section to Tooltips,
  Sounds and Sharing (`entry.parts`) and its "<Addon> Settings:" Set
  Default on Panels (`entry.restore`).
- All Lines sets every tooltip line at once. The Tradeskills rows read
  Config (`entry.get`): `windowEffects` for Motion, the window scale as a
  percent. No saved key changed name.
- The emblem: `Media/OneSettings/Disc.tga`, `Ring.tga` and `Center.tga`,
  made by `tools/make_emblem_art.py` from the owner's two pictures
  (never redrawn, only scaled). The ring turns once about every 50
  seconds by the game's Rotation animation, only while the window shows
  and Motion is Full (`OneSettings.MayTurn`).
- The one window's gear opens the All Addons pages here. Until an addon's
  own pages move in (steps 2 to 4 of the build), its entry in the left
  column holds one row that opens its old Settings. Step 5 takes the old
  pages out.
- Tested in `tools/test_onesettings.lua`, which also checks that every row
  of the old Tooltips, Sounds and Sharing pages has a place on the new
  ones.

### Tradeskills' own pages (step 3, 2026-12-04)

`UI/SettingsOnePages.lua` builds Tradeskills' seven pages in the one
window: Pricing, Queue, Mail & Vendors, Auction House, Chat, Data and
Panels (`UI.ONE_PAGES`, `UI.OnePage[key](kit)`). It loads before
`UI/Tab_Settings.lua`, whose Join passes `pages` and `page`. Words are the
Tradeskills word table's; the old Settings tab stays until step 5.

- Every row writes the Config key the old tab writes. Rows that became
  one choice write only the key that changes, so every old pair reads back
  the same: Below What It Cost (`allowPostingAtALoss`,
  `neverBelowCraftedCost`; Skip leaves the second alone), Before Each
  Listing (`askBeforeListing`, `fastListing`), Other Price Addons
  (`tsmPrices`, `auctionatorPrices`, `priceOrder`; picking one turns it on,
  both come back on only from Off), Markup With No Rivals (empty is
  `priceUnscannedCrafts` off), Disenchanter (empty turns
  `disenchanterGuess` on), Stock From Sales (as before).
- Minimums by Profession (Pricing) and Your Lists (Queue) grow with what
  they hold, so each is the last thing on its page: `Block` sets `kit.y`
  and the page height each time the page shows.
- Export and Import moved to Data ("Queue and Settings:", "Prices:").
- Widgets.CreateSearchBox takes `onAccept` and `opts.plain` as the sister
  addons' does. Before, the window's typing rows (`kit:Box`, such as Your
  Other Account) never saved in Tradeskills: the kit passes the save as
  `onAccept`, which this addon's box did not take.
- Tested in `tools/test_onesettings.lua`: each page builds to its last
  row, every old row has a place, the folded choices read and write as
  above, and typing in a box saves on Enter.

### The old pages out (step 5, 2026-12-04)

The Settings tab's old pages are gone from `UI/Tab_Settings.lua` (about
4260 lines down to about 520). What stays there: the Settings tab entry,
the typed commands (`mute`, `goldhour`, `clearprices`, `reset`),
`ResetSettings` (the "Tradeskills Settings:" Set Default on All Addons,
Panels), `WriteShared`, `OneSettingsParts` and the Join (no `open`).

- `UI:OpenSettings(pageKey)` is in `UI/Main.lua`, so every window reaches
  it. It opens the one window on Tradeskills (old page names map through
  `UI.OLD_SETTINGS_PAGES`: `windows` is Panels, the shared pages open All
  Addons). With no page, a second call while it is open puts it away (the
  minimap button's right-click). `UI:SettingsShown()` and
  `UI:RefreshSettings()` ask the one window.
- The Settings tab stays last on every tab strip. It is registered with
  `opensWindow`: `UI:SelectTab` runs that and leaves the tab showing up
  and lit. A saved `lastTab` of "settings" is skipped when the window
  opens. The mail panel's Settings button opens Mail & Vendors.
- `settingsPage` and `settingsDescriptions` stay in the save, unused.
- `UI/OneSettings.lua` is FILE_VERSION 3 in all five (2: Sister Addons on
  All Addons, What's New, and `OneSettings:Refresh()`; 3: the window
  shows before it picks a page).
- Tests: the old Settings section of `tools/test_uifit.lua` went with
  the old pages; the typed-number check moved to
  `tools/test_onesettings.lua`, which also checks the step 5 ways in.
- A page that grows while it shows (Keep on Hand, Your Lists) fits the
  scroll through `FitScroll(kit)` in `UI/SettingsOnePages.lua`, which asks
  the drawing copy (`OneSettings.Drawer().api.Window`), not this addon's
  own Window, and keeps the scroll where it was (Discord, 2026-12-05).

## House rules pass (2026-12-04)

After the one Settings window, the owner approved a list of house rule fixes
for Tradeskills (mockup over his screenshot). Part 1:

- Queue: "Queued Crafts" and "Materials Needed" in Title Case at the normal
  size (a picked craft's name is no longer upper-cased); "Clear All",
  "Stop Crafting"; Show Equipment Upgrades is a switch, as is Upgrades Only
  on the game's profession window. The footer is one Label: Value line
  (Crafts:, Time:, Materials:, Profit:); crafts with no price, paused ones
  and ones needing a tool are on its hover. "To Buy:" keeps the unpriced
  count on its hover.
- Main window footer: the counts, scan age and version are gone. The scan
  age is on the Scan Auctions hover, the version on the About page. The
  footer shows only a scan's progress, or why a click could not start one.
- Progress bar: "8 more, 1m 11s left" (no dots, no time for the one craft).
- Chat: made items are said once a batch ends (Crafting:NoteMade and
  FlushMade in Logic/Crafting.lua), sub-crafts as "made 4 of X for your
  other crafts." The "crafting 5x X..." start line is gone. Tested in
  tools/test_craftsplit.lua.
- The red X by Filter and the Track Recipe box are the game's own
  profession window; we leave them alone.

Part 2 (same day):

- Toolbar and panel check boxes are switches (`Widgets.CreateSwitch` takes
  CreateCheckbox's calls) with Title Case labels ending in ":". Tick boxes
  inside list rows stay (All Recipes' Ignore column, the column picker,
  Welcome's picks). UI/WhatsNew.lua is shared by all five, so its two boxes
  wait for a pass in every addon.
- Buttons, section headings and card titles are Title Case. Column headings
  in tables stay in caps, like Farmer's Rankings. `Theme.CreateHeading`
  now draws at "small", one size up from "tiny".
- No "..." in player words: "Working it out", "Checking", "Buying" and the
  like. Core/OldMacros.lua's one-time lines keep "BTSd..." as a macro name.
- "Open Tradeskills settings" keeps its case: the other four addons use the
  same words on the game's options page.
- The `row` color left in the house rules report is on input boxes, wells and
  dialogs, not on lists, so it stays.

## Deposit back on the Sell list (2026-12-05)

The Ready to Sell redesign (PR 1670) moved each row's deposit into its hover. A player asked where it went, and the owner picked it back on the list from a mockup: `row.deposit` ("Deposit: 21c", label muted, coins coloured) sits left of the amount box or the Queue button, and the name and price line give way by its width (added to `row.textInset`). It shows before a price check and on kept rows. The foot shows "Deposit Total:" beside the listing length through the foot note (`PostPanel:ShowDepositTotal`, `PostPanel.DepositTotal`), counting only rows ready to sell, as the sale total does. Tested in `tools/test_selldeposit.lua`.

## Keep on Hand (2026-12-05)

A player asked for a way to keep crafts for their own use (camping gear); the
owner said build it from the mockup. Apart from the auction house's Keep in
Stock on purpose: that one refills after a sale, this one keeps copies for
the player's own use.

- Saved account wide as `keepOnHand[itemID] = count` (never rename). No
  number is off for that item. No master switch.
- `Logic/KeepOnHand.lua`: Have = this character's bags, bank and mail
  (Inventory:GetOwnedCount) plus `Queue:HeldBy` for every other character
  `Characters:InReach` (this realm and side). Short = keep less Have less
  crafts already queued (sub-crafts left out). The shortfall is queued with
  `Queue:Add(recipeID, crafts, { keepOnHand = true })`, crafts rounded up
  by `quantityMin`. It never takes a row off.
- Looked at 2 s after Inventory's snapshot hands over what moved
  (`KeepOnHand:HoldingsChanged`), only for items with a number, waiting out
  a cast, so the queue's own count of a craft made goes first. Once 15 s
  after login. Nothing with an unreadable GUID.
- Queue rows: a new entry gets `keepOnHand = true, action = "keep"`;
  QueueActions shows Keep first, then the sale ways. Keep marks nothing.
- Sell list: Posting asks `KeepOnHand:HoldHere(itemID, count)`, which holds
  what the keep still needs after every copy held elsewhere on this realm
  and side ("Keep on Hand: 3" as why).
- Butler and mail (2026-12-08, a player's kept items were mailed off by
  Butler): `KeepOnHand:Here(itemID)` returns the bag copies the keep still
  needs on the character playing (nil when no number or switched off; the
  whole keep when the GUID can't be read). HoldHere caps it at the count.
  Butler reads `Here` in a pcall (`KeepHere:Effective`), so its
  verdicts hold those copies. `KeepHere:Kept` takes `KeepOnHand:KeptHere`
  (the keep less what the other characters hold), so `Spare` keeps them
  out of mail for crafts too. Butler reads `KeptHere` in a pcall as well
  (`KeepHere:OnCharacter`), so its restock jobs leave the copies in the
  bank too. On a tie with Butler's number, the Sell list
  still says "Keep on Hand: 3". Tested in `test_keeponhand.lua` (part 9)
  and Butler's `tools/test_keeponhand.lua`.
- Craft pane: `UI/KeepOnHandBox.lua`, our own frame on the game's recipe
  pane, on the Track Recipe line at the pane's left (fallbacks: the old
  window's Create All, the pane's bottom left).
- Settings > Tradeskills > Queue: the list after Restocking. It sits mid
  page, so `KeepOnHandList:Follow` moves every frame, row top and list
  built under it when it grows or shrinks.
- Chat: "BTS queued 2 [Spinning Wheel] to keep 3 on hand." while Crafts in
  Chat is on.
- Tests: `test_keeponhand.lua`, `test_keeponhandsell.lua`,
  `test_keeponhandbox.lua`, and the Keep on Hand part of
  `test_onesettings.lua`.

## Bug pass fixes (2026-12-06)

- Keep on Hand queues only when a maker is in reach (`KeepOnHand:MakerInReach`): the character playing, else one it can mail (`Characters:InReach`). The numbers are account wide, and a character whose only crafter was on the other side or another realm queued crafts it could never get.
- The arrow's moment there (`ArrowUI.ARRIVED_GAP`, 2.5 s) outlasts the one second between wakes of a hidden pill, so it puts itself away while TomTom or Polestar shows the way. The sister addons have their own copy of this count.
- `TomTomLink.IsOn` follows the old rule when `arrowBy` is "polestar" and Polestar is not installed, as `Polestar.ArrowBy` and the Arrow row in Settings read it.
- Buy instead on a sub-craft made from materials in hand is saved as `queueBoughtInstead[itemID]` (never rename), emptied by Clear All or when no asked-for craft is left.
- `Queue:MakesFromHeld` is asked for what is still short (`Queue:StillShort` across characters), not the whole need.
- Sell Marked and Disenchant Next leave out an item on Butler's Always keep, Always bank or Always mail (to another character) list (`QueueActions:ButlerKeeps`, read only, in a pcall). It does not wait on Hold What Other Addons Keep, which is off unless ticked.
- They also leave the copies a number keeps on this character (`QueueActions:PastKeep`, through `SisterKeeps:NumberHeld`, 2026-12-29): Keep on This Character, Butler's or our own, Keep on Hand, and a list's Keep in Bags. Only a whole stack past the number goes; with only part of a stack past it, the button stays hidden. A locked stack is on its way out and doesn't count as held. The plaque's "stacks to sell" counts stacks (`QueueActions:Slots`), not items.
- They also leave each copy Butler keeps, whatever the reason (`SisterKeeps:KeepsCopy`, 2026-12-29; "What Butler keeps, slot by slot" in Docs/claude-notes-sisters.md). A click acts only on the item the button names: kept in Butler since, it does nothing and the button names the next. Disenchant Next's click takes its slot from `QueueActions:SlotFor` (the button's `findSlot`), as the first copy in the bags can be a kept one.
- Crafted profession tools (`QueueActions.TOOLS`, 2026-12-28: the runed enchanting rods, Arclight Spanner, Gyromatic Micro-Adjustor, Philosophers' Stone, Salt Shaker) get no AH/DE/Vendor button on their queue row (only Keep, when Keep on Hand queued it) and are never marked or offered by Sell Marked: a bound rod's best way to sell was a vendor, so each one made from the queue was offered there. `Settle` drops a tool's old mark.

## The Polestar tab (2026-12-05)

The owner asked for it and said build it (2026-12-05). `Logic/Polestar.lua`
is the same file in all five addons (FILE_VERSION 1); a fix to one belongs
in all.

- Settings: All Addons > Every Arrow > "Arrow:" (deDE "Pfeil:") replaced
  "Use TomTom:". It lists Blackthornes and whichever of TomTom and Polestar
  are installed, and is hidden when neither is. Saved as `arrowBy`
  ("ours", "tomtom", "polestar"; shared through `UI/SharedChoices.lua`,
  written by each addon's WriteShared through `ns.Polestar:SetBy`). Unset
  keeps the old rule: TomTom when installed and `useTomTom` is not false.
  Polestar is never picked by default. `useTomTom` stays (never rename) and
  in step: `TomTomLink.IsOn` reads `arrowBy` once it is set, and
  `TomTom:SetOn` (the slash command) moves `arrowBy` too.
- With Polestar picked, each arrow driver calls `ns.Polestar:Take(state)`
  in place of `ns.TomTom:Take(state)` (same returns: shown, put away) and
  `ns.Polestar:Clear()` in place of `ns.TomTom:Clear()`. The place goes to
  one shared "Blackthornes" tab in Polestar's guide panel, one `goto` step
  per addon's place, newest first. Polestar plans the trip, draws its own
  arrow, and follows our tab only while it is the open tab.
- The arrow state skips our trip while Polestar wants the place
  (`ns.Polestar.Wants(target)` before `ns.Travel:Use`), so our step box,
  world map line and minimap trail stay away. `UI/TravelMap.lua` and
  `Logic/Travel.lua` did not change.
- Put away: the player closing our tab forgets the arrow (seen through
  `Polestar.Engine.TabIds()`). Our arrow put away (X, arrival, a newer
  Blackthornes arrow, a dungeon) takes its step out; the last step out
  closes the tab. A tab Polestar will not open (six tabs, logging in)
  leaves our pill and trip, and is asked again after 10 seconds.
- Polestar calls (GPL, nothing copied, all inside a pcall):
  `Polestar.Lookup.RegisterPlanner("blackthornes", build)`,
  `Polestar.Lookup.Guide("blackthornes", "1")` (opens tab
  `lookup/blackthornes/1`), `Polestar.API.ReplaceSteps` (API.version 1;
  another version counts as not installed), and `Polestar.Engine.TabIds`,
  `GetTabs`, `CloseTab`. Step coordinates are 0 to 100.
- The five copies share `_G.BlackthornesPolestar` (sources by addon folder
  name, `putAway`, `open`); the highest FILE_VERSION's functions run it.
- Read against Polestar 0.4.3.1. Tested with a fake Polestar in
  `tools/test_polestar.lua` (the same file in all five).
- Each place gets its own step key (FILE_VERSION 2, 2026-12-15). Polestar
  knows a step by its goals' verbs and ids: a goto's `location`, else its
  map. With the map alone, every place in one zone was the same step, so a
  place reached left the next one there checked off at once (Take Me There
  showed Polestar's check mark and 100%). `Board.Offer` names each new
  place (`source.place`: key, `time()`, count) and `Board.Steps` passes it
  as the goal's `location`. Read against Polestar 0.5.0.2
  (`Own.stepParts`, `Engine.ReplaceSteps` in Core/Engine.lua). Farmer's own
  Goals, Grind and Route tabs still key their gotos by map.

No doubled minimap line (the owner, 2026-12-08): while `arrowBy` is "polestar", `UI/TravelTrail.lua` (shared) lays no trail dots (`TravelTrail.PolestarGuides`), since Polestar draws its own minimap line. Another pick brings them back. Tested in `tools/test_travelcorpse.lua`.

## Prices a scan missed (2026-12-06)

A player's report: after the morning's scan a few crafts still showed a
profit and sold at a loss, each with dozens of listings. The quick full
scan was checked and reads every item. The page-by-page scan (when the
quick one does not answer, or was used in the last 15 minutes) stops at
`MAX_BROWSE_PAGES` (40), and items on later pages keep the price they had.
The Profit tab gave no sign: AGE read only the made item's price and stayed
grey for two days.

- `Prices:MissedByScan(itemID)`: the item's price is older than the newest
  scan (`Prices:GetLastScan`, a page-limit one counts) by more than
  `Prices.SCAN_SLACK` (10 minutes). False for an item never priced, one a
  whole scan saw sold out (stamped then), a hand price set to use, and one
  whose price in use is someone else's newer one.
- `Prices:OthersStandIn(itemID)`: true (and when) while TSM's price (Prefer
  TSM Prices), the other account's or a guildmate's newer one is what
  `Prices:GetValue` answers with. `Prices:GetAgeInUse(itemID)` is that
  price's age (nil for TSM's).
- `Profit:AgeMaterials(analysis, cost)`: `analysis.age` is now the oldest
  price in the profit, the made item's or a bought material's (sub-crafts
  read through), `stale` when any is, `scanMissed` when the newest scan
  missed one. `Profit.AgeIsOld(analysis)` colors the row's AGE. No words
  changed.
- `Prices:GetCostFor` walks your own book only while your own scan is the
  price in use. Before, with TSM's or a guildmate's newer price standing
  in, one cost that price and two or more went up the older book.

The page limit itself (the owner said build it, 2026-12-06):
`Scanner.MAX_BROWSE_PAGES` is 400, only a stop for a sweep that never says
it is whole, so a page-by-page scan runs to the game's last page and counts
as a full scan (a few minutes on a big auction house). The bar fills toward
`Scanner:BrowsePagesGuess()` (the last whole scan's item count, 50 rows a
page). `Scanner:OnBrowseResults(event, added)` adds the rows
AUCTION_HOUSE_BROWSE_RESULTS_ADDED hands over instead of reading the whole
growing list for each page; with no rows handed over it reads the list as
before. `Scanner:CancelScan` (Cancel, or the auction house shut) keeps the
pages a sweep read, as "scan stopped early". Tested in
`tools/test_scanhang.lua`. Not seen in game: whether Forever hands the rows
over with the event, and how long a whole sweep takes.

A browse row over 3 times under the usual price is still held for a search
(`Prices.BrowseLow`), so a real drop that big on a page-by-page scan waits
for it. Tested in `tools/test_scanmissed.lua`. Not seen in game.

### Prices that fell and never came down (2026-12-22)

Players' reports: after a page-by-page scan the Profit tab kept old prices,
scan after scan, until an item's listings were opened by hand. A drop of
more than 3 times is held for a search, and only eight held items were
searched after a scan, in any order; one that lost its turn was let go.
With another addon taking the quick scan, every scan is page by page.

- `Scanner:FollowUpOwned(itemIDs, crafts)` searches what your
  characters make and its materials (`Scanner.CraftItems`) first, the one
  playing ahead of the rest and the longest unread first, up to 60, then
  eight others. They leave three requests of the allowance for the player.
  A drop a search has seen is not held again (`Prices.BrowseLow`). One pushed aside or unanswered is asked for again, three times at
  most. Each may wait 60 seconds for its turn. They wait for a purchase
  (`AHBuys:IsBuying`) and for Check Places.
- While your own listing is the cheapest, a page hides the next seller, so
  the price on record stood for days. For a craft or material it is searched
  when no search or quick scan read it within `Scanner.RIVAL_KEPT`.
- The Profit tab is redrawn when a search teaches a price, ours or the
  player's (`Scanner.REDRAW_TABS`, 2 seconds apart, over frames).

Tested in `tools/test_scandrops.lua`. Not seen in game.

## Enchant by the Sheet (2026-12-08)

The owner's character sheet, the game's Enchanting window and the main
window did not fit on his screen together; he picked mockup 5 of
`Docs/mockups/ts-enchant-fit/` in the project files. `UI/EnchantSheet.lua`
(`ns.EnchantSheet`, in the TOC after `UI/CraftStrip.lua`): while the sheet
(`CharacterFrame` with `PaperDollFrame`) and Enchanting are both open, never
in a fight, our own panel sits right of the sheet, as tall as it: the
profession's name, Search, "Next:" with this character's queued enchants
(`Queue:IsMine`), every enchant known, then the item (name, Replaces:,
Cost:) and Enchant or Put It On. It starts on the first queued enchant and
the item Equipment likes best, else the first item it fits.

- The game's window goes under `ns.Veil` (`UI/Veil.lua`, the same file as
  Butler's and Equipment's; a fix belongs in all three). It stays open, so
  casting works as from the strip (`EnchantWindow:Cast` names the recipe).
  It comes back when the sheet or Enchanting closes, a fight starts
  (`PLAYER_REGEN_DISABLED`), the close gem is clicked (until the sheet or
  Enchanting opens again) or the switch goes off.
- Worn items the enchant fits get a gold ring on their sheet slot (our own
  button laid over it); a click picks that item. While a spell waits for
  its item the rings let the click through to the game's slot.
- The one window, the Tradeskills window and the craft pane fold into
  their round buttons once each while the panel shows (`FoldMain`), and
  open again after. The enchant strip and the craft strip stay out of
  sight meanwhile (`EnchantWindowUI:Update`, `CraftStrip:Show`).
- "Enchant by the Sheet:" on the Profession Window part of Settings,
  `enchantBySheet`, off unless ticked; never rename it. Probe line
  "enchant by the sheet" under `/bts enchant`. Tested in
  `tools/test_enchantsheet.lua`.
## Goblin auction house prices (2026-12-08)

The owner asked to keep the goblin (neutral) auction houses' price data
apart from his side's, with no new tooltip line. `Config:GetPriceTable()`
gives `neutralPrices[realm]` (never rename it) while
`Auctions:AtNeutralHouse()` is true: the auction house is open and its
auctioneer answers to no side (`Auctions:CurrentHouse()`). Scan stamps go
under `Config:GetPriceKey()` (the realm key plus `#neutral`). Reads go
through `Prices:ReadRecord` (`Get`, `GetScanValue`): an item with no goblin
scan reads the side's record, which must never be written to. Sharing
(`GuildPrices:BatchItems`, `AccountLink`, `PriceTransfer`) and the far-price
guards read `Prices:GetHomeTable()`. The price graph and the Stats tab skip
goblin readings. Settings' clear prices clears both. Tested in
`tools/test_neutralprices.lua`.

A scan cut short by closing a goblin house (a bug pass, 2026-12-10): the
rows a stopped scan keeps (`Scanner:CancelScan`) are written after the house
counts as shut, so they went into your side's prices, and the first goblin
visit starts a scan by itself (its prices are empty). Each scan now
remembers the house it was sent at, `Scanner.scanHouse` (the quick scan's
snapshot also `replicateHouse`), and `Scanner:AUCTION_HOUSE_CLOSED` holds it
as `keepingHouse` while it stops the scan, which `Auctions:AtNeutralHouse`
answers first. A snapshot asked for at another house is let go, never read
(`Scanner:SnapshotFromElsewhere`). Nothing saved is new. Tested in
`tools/test_goblinclosed.lua`.

The goblin houses' cut (a player's report, 2026-12-26): they keep 15% of a
sale, your own side's 5%. Every sum asks `Util.AuctionCut()`, never the
`auctionCut` setting. While the setting is the usual 5%, a goblin house open
gives 15%; any other number typed in Settings counts at both houses. Pass
"home" or "neutral" for a listing's own house (the auction tracker does).
`Auctions` counts a price change (`Prices:Touch`) when a goblin house opens
and closes, so kept lists are worked out again. Not yet seen in game: the 15%
on Forever, and that a goblin auctioneer gives no side. A goblin sale's mail
shows the first. Tested in `tools/test_goblincut.lua`.

Trimmed and packed like your own (speed and save check, 2026-12-15): goblin
prices and other realms' tables were never pruned, scrubbed or packed, so
they piled up as plain lists. `Prices.EachPriceTable(all, ...)` walks every
realm in `prices` and `neutralPrices`; `Prune` (login and Remove Old
Prices), `Scrub`, `PackAll` (logout) and Keep Price History For
(`TidyUp`'s `Others`) use it. Prune drops on another realm only what that
realm's own login would drop before anything read it, and leaves a stranded
`UnknownRealm-<side>` bucket alone until `Config:FoldBlankRealm` has folded
it. `Prices:GetTrend` reads a packed trend where it lies, so a sort on Trend
no longer unpacks every item and the logout pass no longer packs them all
again; whole-number lists pack without the read-back check. Nothing saved
is new or renamed. Tested in `tools/test_savetrim.lua`.

## Percent of Auction Value on the auction house (2026-12-09)

The owner approved the mockup (ts-ah-percent-of-value) and said build it.
`UI/PercentOfValue.lua` puts a small percent beside each price in
Blizzard's Browse Auctions results, the commodity buy list and the item
buy list: the price (per item) over the item's Auction Value. Green under
90% (`ns.COLORS.profit`), white 90 to 110%, red over 110%
(`ns.COLORS.loss`). Hover shows "Auction Value:" and the coins. No value,
or a grey item, means no number. Off until ticked: "Show Percent of
Value:" on Settings > Auction House, saved as `percentOfValue` (never
rename). The value comes from `ItemTooltip:AuctionValue(itemID, link)`,
pulled out of `AllLinesFor` so the tooltip and the lists always agree.
A browse row names its random suffix only in its key, so the suffix goes in
the link's old field and the row is judged by that suffix's own price
(2026-12-28).
Hooks after each list's `RefreshScrollFrame` and `ScrollBox:Update` ask for
one pass next frame; the pass walks only the rows shown. The number is the
addon's own frame on the row (clicks pass through to the row), kept in a
weak table. Tested in `tools/test_percentofvalue.lua`; the row shapes are
retail's and were not yet seen on Forever (see docs/FOREVER_API_FINDINGS.md
and the probe's "percent of value" line).

## The glass look with Blackthornes UI (2026-12-10)

Blackthornes UI is the sixth addon (its own repo): a glass bar along the
top of the screen and its own auction house. When it is loaded, or on and
loadable (it loads after the five), this addon draws in its smoked glass
look. Without it, nothing changes. The owner asked for this to be easy to
undo. It merged to main on his word (2026-12-11); to take it out, revert
that merge in each of the five.

- Round See-Through buttons (Farmer's `SeeThrough.Round`, Tradeskills'
  `GoldGoalUI.MakeRound`; the owner, 2026-12-10) turn into glass gems
  (`Glass.RestyleRound`): a grey disc in a thin ring, with a small ring
  whose left half is the house gold. A no-op in an addon without one.
- `UI/GlassLook.lua` (FILE_VERSION 9, the same in all five) loads right
  after `UI/HouseKit.lua`. `Glass.On()` decides once
  per session, the first time it is asked after the saved data loads. The
  player's pick of the Blizzard window style wins over glass.
- It works like `UI/BlizzardLook.lua`: it changes `Theme.colors` in place
  to the glass values (each with its own alpha, which `Theme.Unpack`
  multiplies into the caller's) and wraps the house pieces (`Titanforged`
  `Dress`, `Reach`, `Opened`, `StartGlint`; `Theme` `PaintPlate`,
  `PlateSheen`, `SetHalo`, `HeaderGlow`, `Bevel`, `HouseHeader`, `Recess`,
  `Fill`; `Widgets` `CreateTabStrip`; later `SharedWindow.AddSwap` and
  `FoldWindow.Add`).
  Each wrapper asks `Glass.On()` as it runs, so with the look off the house
  function runs as before.
- A window or panel on its own on the screen (parented to UIParent) gets
  its glass body when its flat `window` fill is made. The fill stays in the
  house code but paints nothing; its alpha and shown state go to the body
  (`Glass.Follow`), so Kills & Loot's See-Through still fades it. Its square
  `Theme.Border` lines go out. Panel gems (`Widgets.CreatePanelGems`) and
  Farmer's lock gem turn into glass gems.
- See-through palette keys (rows, hovers, borders, button faces) are mixed
  toward the glass body's middle with a raised alpha (`Tint`), so house code
  that paints a key's red, green and blue solid gets a dark grey, never
  solid white.
- Buttons are Bronze Plate in glass (the owner, 2026-12-10; follow the Bronze Plate pattern): a solid
  face, lighter at the top, smoked glass for plain buttons and bronze for
  the main one and for anything painted "on" through `PaintPlate` (a
  switch, a picked chip), lit under the mouse, a step darker held
  (`Glass.COLORS` `plateTop`, `plateBottom`, `bronze*`, laid over the same
  palette keys). The house paints the edges and the gold words with their
  black shadow (`plateShadow`). Never solid gold with dark words. Picked
  pick bar segments call `Glass.PaintPicked`.
- Below the bar (2026-12-10: the Your Run card sat over it): a window or
  panel on its own (any `Theme.Fill` on a frame parented to UIParent, and
  `Titanforged:Dress`) goes through `Glass.KeepBelowBar`. It adds
  `Glass.BarDrop(frame)` (how far Blackthornes UI's `BlackthornesUIBar`
  reaches down, plus `BAR_GAP`, 0 while it is hidden) to the top of the
  frame's clamp insets, now and on each show, keeping the house's own
  insets (it wraps the frame's `SetClampRectInsets`). Only frames clamped
  to the screen are held; anchors and saved spots are untouched.
  The frame's `GetClampRectInsets` answers the house's own insets, the
  ones `SetClampRectInsets` takes, and what the house asked for is kept on
  the frame (`frame.glassBelowBar`), shared by the five copies, so a frame
  two of them keep counts the bar once (FILE_VERSION 5, 2026-12-10).
  Before, it answered the game's insets with the bar in them, and Butler's
  tabs (`ButlerTabs:HoldTabsOnScreen` reads the one window's insets,
  `LetTabsGo` sets them back) added the bar once more on every visit:
  after seven the one window stopped a third of the way down the screen.
  Tested in `tools/test_glasslook.lua` (section 8b).
- The bar built after a panel (FILE_VERSION 6, 2026-12-12): a panel open
  at login (Kills & Loot, Goblin Gold) is built and shown before
  Blackthornes UI builds its bar, because that addon loads after the
  five. Read only as a frame showed, the bar was never counted for such a
  panel until it was closed and opened again. Each copy now keeps its
  frames in a weak list. `Glass.BarCame` runs once on
  `PLAYER_ENTERING_WORLD` (`Glass.barWatcher`): it hooks the bar's OnShow,
  OnHide and OnSizeChanged (`Glass.WatchBar`) and holds every kept frame
  again (`Glass.BarMoved`, which does nothing while the bar is where it
  was). Nothing is hooked without the glass look. The watcher is its own
  frame, as the file's `ADDON_LOADED` one is, because `ns.RegisterEvent`
  takes different arguments in the five addons.
- The bar moved (FILE_VERSION 7, 2026-12-14): Blackthornes UI's Unlock
  Bar lets the player drag the bar anywhere and leave it there. Only a bar
  whose top is at the screen's top (within `Glass.BAR_TOP_SLACK`, 2 units)
  counts in `Glass.BarDrop`: one left lower down holds no window under it.
  A drag fires no OnSizeChanged, so `Glass.WatchBar` also hears the bar's
  SetPoint (`hooksecurefunc`; Blackthornes UI sets it again at each drop),
  reads it then and once more on the next frame, and `BarAt` counts the
  bar's top too. Tested in `tools/test_glasslook.lua` (Unlock Bar section).
- In a fight (FILE_VERSION 8, 2026-12-15, from the speed and save
  check): a window holding a secure button (Pets' Feed button and Pet
  Strip, Butler's Bags, Farmer's fishing bars) is protected, and the game
  blocks an addon changing it in a fight. The bar can move in a fight
  (Blackthornes UI fits it again on UNIT_AURA), so `Glass.BarMoved`, a
  kept frame's OnShow and the house's own `SetClampRectInsets` skip a
  frame whose `IsProtected` answers true while `InCombatLockdown` does,
  and keep it in a weak list. `Glass.fightWatcher` (its own frame)
  listens for PLAYER_REGEN_ENABLED only while something waits;
  `Glass.FightOver` then holds each one below the bar as it is. A frame
  that isn't protected follows at once, as before. Tested in
  `tools/test_glasslook.lua` (in a fight). Not seen in game: whether
  Forever blocks SetClampRectInsets on a protected frame at all.
- The gems sit inside the window's top right corner (close at `GEM_X` in,
  middle at `GEM_Y` down; fold and swap left of it), where the house frame
  has them on its rim (2026-12-10: they sat over Butler's Bags button and
  Equipment's Settings tab). A window with a button or tab up there asks
  `Glass.GemRoom(frame)`: how far in from the right edge a button beside
  the gems starts, clear of all three plus `BESIDE_GAP`; 0 with the look
  off. Butler's Bags (`UI:PlaceBagsButton`) moves up beside the gems, in
  line with them, as mockup 11's Scan button sits; inside the one window
  the gems are put away, so `ButlerTabs` Bare calls `window:OnBare(bare)`
  and Bags goes back to the header row. Equipment's tab bar (`Gear:Lay`)
  stops its tabs `GemRoom` short of the right edge. Tradeskills' Scan
  Auctions (`UI:PlaceScanButton`) starts at least `GemRoom` in, at `GEM_Y`.
- A hanging tab strip's picked tab (2026-12-10: Your Bags looked
  see-through): the house paints it `header`, a faint tint meant to lie on
  a window, but a hanging tab is out over the world. `Glass.PaintTabs`
  runs after each `Select` and gives it the `window` glass the tabs at rest
  have, with a gold tint brighter at the top. Tabs inside a window keep the
  house paint.
- Corner, shadow and gem pictures are read from Blackthornes UI's own
  `Media` folder by path (`corner_fill`, `corner_edge10`, `shadow_corner`,
  `disc`, `ring`, `close_x`, `cross`). Without them the frame falls back to
  square corners and no shadow.
- The close gem (the owner's pick, 2026-12-10): a bold X from Blackthornes
  UI's `close_x` picture, drawn at `Glass.CLOSE_MARK` (0.66) of the gem so
  it spans 46% of it, on a calm red (`closeFill` 168, 62, 54 at 0.92) with
  no edge at rest and a gold edge under the mouse. With an older
  Blackthornes UI that has no `close_x`, its `cross` is drawn at 1.05 of
  the gem instead. Blackthornes UI's own close gem matches.
- The new look (2026-12-15, FILE_VERSION 9, with Blackthornes UI's new
  kit): buttons are square Bronze Plate in a thin gold edge with a bevel
  lit from above. `PaintPlate` gives a plain face a step lighter under the
  mouse and sinks it while held (darker at the top); the `PlateSheen` is
  the bevel's light line (warm on the main button); the
  `Widgets.CreateButton` wrap adds a dark line along the foot
  (`glassBevel`, faded with the face) and `Glass.OwnEdges` takes over the
  edges' `SetColorTexture`, so whenever the house paints them they come
  out gold at rest, brighter under the mouse (as far as the house's
  hover has got, `Motion:Value`), bronze's own round a bronze face and
  faded on a button that can't be pressed. A danger button, one waiting
  for its second click, one with an outline and one with a face of its
  own keep the house's edges. The `Widgets.CreateSwitch` wrap
  (`Glass.Switch`) puts out the pill and draws a groove with a diamond
  knob (Blackthornes UI's `knob_off` and `knob_on`), gold up to the knob
  when on; the house still moves the knob and says when it changes. With
  an older Blackthornes UI that has no knob art the house switch stays.
  The switch keeps Blackthornes UI's proportions: the groove a third of
  the track's height (a shade fading down inside its top), the gold a
  fifth, the diamond's art four thirds.
- A button that can't be pressed (the house's `disabled` or the game's
  `IsEnabled`, `Glass.Off`) fades its face, edge, top light line and gold
  words together to `Glass.DIM` (0.42), as Blackthornes UI's: `PaintPlate` keeps the
  main one bronze (`glassBronze` on the face), `Glass.DimWords` takes
  over the label's `SetTextColor` (the house would grey it), and the
  game's own Disable and Enable repaint through `Glass.Repaint`.
- The gems, with Blackthornes UI's `gem_light` and `gem_shine` art: a
  disc in the rim's color with the light in its body over it, a light
  inside the top, round the red one a thin dark ring two pixels out, and
  round a glass one its ring, two pixels wide, just outside it. Gems sit
  `Glass.GEM_GAP` (S(16)) apart, as the mockups', and `Glass.GemRoom`
  follows it.
  Without that art the disc is one flat color, as before.
- No new player words. No saved keys.
- Tested in `tools/test_glasslook.lua` (the same in all five): without
  Blackthornes UI nothing changes; loaded or loadable turns glass on; off,
  not loadable or missing leaves it off; the Blizzard style wins; the
  choice is read once; buttons are Bronze Plate; frames on their own keep
  below the bar; the picked hanging tab is solid; `GemRoom` clears all
  three gems. Butler's `tools/test_glassbags.lua` and Equipment's
  `tools/test_glasssettings.lua` check their windows.

## Goblin Gold's round See-Through button (2026-12-10)

The owner asked for the round See-Through button on the panels used out
in the world (Farmer has it on Grind to 60's mini panel, Kills & Loot and
the Zone Board). Goblin Gold's sits in its top right corner
(`GoldGoalUI.MakeRound`, `GoldGoalUI.round`): a dark disc with its left
half gold, brighter while see-through, hover "See-Through:". A click is
Off, or back to the last level picked (`goldTrackerSeeThroughLast`, never
rename; More until one is). `SetSeeThrough` repaints it, so the Settings
page and `/bts gold transparent` move it too. Tested in
`tools/test_goldgoalclear.lua`.

## Bug pass with a review panel (2026-12-14)

Two reviewers read the auction house, price, vendor and posting code apart
from each other, and each finding was proven in the fake game first. Fixed:

- What a vendor paid in your own sales (`vendorPaid`) keeps the game build
  (`b`); one from another build is not used until a vendor pays again, as
  the item facts since PR 1794.
- A vendor's refusal names only the item offered: the bag slot under the
  mouse when the right button went down (`GLOBAL_MOUSE_DOWN`), or the stack
  Sell Marked sold (`Vendor:NoteOffered`), within `Vendor.OFFER_WAIT`.
  Never the slot under the mouse when the answer comes.
- `Profit:YourCheapest` holds to this character's cheapest one up
  (`Auctions:GetOwnCheapest`) once its auctions are read.
- `AHBuys` keeps every item search answered this visit (`itemKeys`), so a
  buyout is counted whichever search showed it; an auction house error
  drops the oldest ask.
- A row's search stops the wait for a list's Search All answer.
- A buy from your own list's search is counted once (only the other
  account's lists add `last.bought`); `BuyQuantity:OnBought` lowers what a
  search remembered, which Blackthornes UI's Buy tab reads.

Guards for the kinds that kept coming back: `tools/test_guard_ahanswers.lua`
(every listener of an auction house answer that names no request is on its
list with a test) and `tools/test_guard_buildstamp.lua` (saved game facts
keep the build and are read only by their own file).

## Disenchant Results on every character (2026-12-14)

A player asked to see Disenchant Results on characters without Enchanting.
"On Every Character:" is a switch under Disenchant Results on the Tooltips
page, set in like Use My Minimums. Saved as `tooltipDisenchantAllCharacters`
(off by default, never rename). When on, `ItemTooltip:AddDisenchantResults`
skips the `CanDisenchant` check; the line's Off, Shift or Always still
holds. Results don't depend on who disenchants on Forever (any enchanter
breaks any item), so no enchanter's data is read. Tested in
`tools/test_disenchantresults.lua`.

## Key Bindings sections (2026-12-16)

The game's Key Bindings page (a retail engine) makes one titled section per
binding `category`, titled with `_G[category]`, and draws a `header="..."`
line as a blank spacer, never as words. So with every addon on
`category="ADDONS"`, five rows read "Open or close the window" with no name
over them (a player's report). Each Blackthornes addon's Bindings.xml now puts
every key in `category="BINDING_CATEGORY_BLACKTHORNESTS"`, with no `header`, and the
Lua sets `_G.BINDING_CATEGORY_BLACKTHORNESTS` to the addon's name beside
`BINDING_HEADER_BLACKTHORNESTS` (kept). A new key takes the same category.
`tools/test_keysections.lua` builds the page as the client does and checks
it. The same in all five addons; Blackthornes UI has no keys.

## Click the icon for Price History (2026-12-17)

The owner said build it from a mockup. On the drawer's Sell, Buy and Lists
item rows (and the Lists window away from the auction house), a plain click
on the item's icon opens the Prices tab on it, by the row's link so a random
suffix opens as itself (`PricesUI:ShowItem`, as the Sell foot's Price
History button). `Widgets.PriceHistorySpot(row, opts)` makes the spot: the
row's full height from its left edge to where the name starts (25 on Sell
and Buy, 40 on Lists), a 2 px `accentHi` edge round the icon under the
mouse, and the row's own hover with "Click to see its price history" last
(`Widgets.AddPriceHistoryHint`, called from the scroll list's OnEnter and
its tooltip redraw). Each list's updateRow ends with `spot:Follow()`, so the
spot shows only with an item icon and the Prices tab loaded. Shift, Ctrl and
right clicks pass to the row's own OnClick. On Sell the click also picks the
row (never lets it go), and the price box sits a level above the spot so its
click stays. On Buy, "Click to search the auction house" leaves the hover
while the mouse is on the icon (`Widgets.OnPriceHistorySpot`). Blackthornes
UI's auction house puts the drawer away with its mouse off (its Veil walks
the children), so nothing changes there. Tested in
`tools/test_iconpricehistory.lua`.

## Stays shut after a close on leaving (2026-12-17)

A player's video: the one window up on Butler, a vendor opened, Tradeskills
("Open By Itself At: Vendors") turned the window to itself, and when the
vendor closed the window came back on Butler. `SharedWindow.Left` kept
"go back to Butler" and Tradeskills' close came after it, so the go-back
ran anyway. Now any close that is not an addon's own close on leaving
(`Close(true)`) counts up `hub.closes`, and the go-back does nothing when
the count moved since `Left`. `UI/SharedWindow.lua` FILE_VERSION 20, the
same in all five; section 19 of `tools/test_sharedwindow.lua`. In
Tradeskills, `UI:OpenWithShop` also leaves the one window alone when it is
already up (`tools/test_stayclosed.lua`).

## My Crafts sideways bar (2026-12-17)

When the ticked columns on Profit > My Crafts don't all fit, a sideways bar
shows under the rows (`BuildSideways` in UI/Tab_Profit.lua), so every column
can be reached. Left alone the list is drawn as before: the squeeze rule
(`SQUEEZE_ORDER`, tools/test_profitsqueeze.lua) still decides what is set
aside. Moved to column N of the ticked columns left to right, the columns
before it are off to the side, column N always shows, and the rest are
squeezed by the same order. The bar's far right is the first column from
which every column to its right fits. Back at its start, the list is drawn
as before. Shift and the wheel move it over the list; the wheel alone
scrolls the crafts. A sort holds while its column is set aside or off to
the side (`sorter:Sync(keep)` in UI/Widgets.lua). Nothing is saved; the bar
starts over when other columns are ticked or Per Day, All Characters or
Disenchant changes. The arrows are Bronze Plate buttons with the sort arrow
turned on its side; the thumb is dressed by `Widgets.LightThumb`. Tested in
tools/test_profitscroll.lua.

## Columns menu follows the switches (2026-12-31)

A list that shows some columns only while a switch is on tells
`UI/Columns.lua` with `Columns:Follow(id, { wanted, turnOn, redraw })`. The
menu then ticks a column only when the list shows it (`Columns:Ticked`), and
ticking one turns on what it needs, then draws the list once. Only Profit
uses it: Time and A day turn on Per Day, Gold/hr turns on Buy or Make
(`profitGoldAnHour`), Who turns on All Characters. Unticking hides the column
and leaves the switch on. Via and Disenchant have no switch, so the menu
leaves them out (`Columns:Offered`) while the list has no use for them. The
menu's Show All turns the switches on too; Show All in Settings only brings
back hidden columns. Nothing changes until the player clicks. A column set
aside for room stays ticked, since the sideways bar reaches it. Tested in
tools/test_profitscroll.lua.

## Big files map (moved from CLAUDE.md, 2026-12-17)

Reading a huge file whole runs the session out of room. Sizes are
from 2026-11-03 and only grow. Find more with `find . -name '*.lua' | xargs wc -lc | sort -n`.

- Never read a file below whole. Use `grep -n` to find the spot, then read
  about 150 lines at a time (Read with `offset` and `limit`).
- Never read data tables or locale files whole. Grep them for one key.
- CLAUDE.md is big too. Grep it for a heading, then read that part only.
- Generated files (`Data/`) are written by their `tools/` script. Never edit
  them by hand, and never open them to see what they hold.

Data tables (generated, grep only): `Data/RecipeBook.lua` 2113 lines, 206 KB; `Data/ForeverRecipes.lua` 2029 lines, 184 KB; `Data/VendorSpots.lua` 77 KB; `Data/LearnSpots.lua` 69 KB.

Locale (grep one key, never read): `Locale/ruRU` 3348 lines, 321 KB; `frFR`, `esES`, `deDE`, `zhCN` are each about 3345 lines, 235 to 255 KB.

Code over 2000 lines:
- `Logic/Posting.lua` 3242 lines, 138 KB: listing and pricing posts.
- `UI/Widgets.lua` 2702 lines, 105 KB: shared widgets.
- `UI/Main.lua` 2588 lines, 100 KB: main window and tabs.
- `Data/Scanner.lua` 2479 lines, 104 KB: auction scans.
- `UI/CraftPanel.lua` 2344 lines, 97 KB: craft pane.
- `UI/Tab_Profit.lua` 2321 lines, 100 KB: Profit tab.
- `Logic/Queue.lua` 2103 lines, 85 KB: craft queue.
- `UI/PostPanel.lua` 2011 lines, 83 KB: auction house drawer.
- `Logic/Butler.lua` 1969 lines, 90 KB: what Butler asks here.

Over 1000 lines, same rule: `UI/SettingsOnePages.lua` (Tradeskills' pages in the one Settings window; `UI/Tab_Settings.lua` keeps the Settings tab, Set Default, the shared parts and the Join), `Data/Prices.lua`, `Data/Mail.lua`, `Core/Config.lua`, `Logic/Profit.lua`, `Logic/Disenchant.lua`, `Logic/QueueMail.lua`, `UI/Tab_LevelUp.lua`, `UI/Tab_Disenchanting.lua`, `UI/Tab_Sales.lua`, `UI/Tab_Stats.lua`, `UI/Tab_Prices.lua`, `UI/Tab_Queue.lua`, `UI/Tab_Deals.lua`, `UI/Tab_Characters.lua`, `UI/GoldGoal.lua`, `UI/ItemTooltip.lua`, `UI/WhatsNew.lua`, `UI/DealsFavor.lua`, `UI/MailReport.lua`, `UI/RecipeValue.lua`, `Data/Recipes.lua`, `Data/Auctions.lua`, `Logic/RecipeBook.lua`, `tools/test_uifit.lua`, `CHANGELOG.md` (1751 lines).
Over 800 lines: `UI/ShoppingListsView.lua`, `UI/SharedWindow.lua`, `UI/Theme.lua`, `UI/DealsWrits.lua`, `UI/RecipeBookView.lua`, `Logic/Travel.lua`, `Logic/MailHaul.lua`, `Logic/MerchantsFavor.lua`, `Logic/Writs.lua`, `Logic/GoldLog.lua`, `Core/Util.lua`, `tools/test_craftpane.lua`, `tools/test_mail.lua`.

The same file lives in several addons: `Logic/Polestar.lua` (FILE_VERSION 2, the Blackthornes tab in Polestar; see "The Polestar tab (2026-12-05)" in Docs/claude-notes.md), `UI/SharedWindow.lua`, `UI/WhatsNew.lua`, `Logic/Travel.lua`, `UI/TooltipBlock.lua` (not Pets). A fix to one belongs in all.
## Settings polish in glass (2026-12-17)

GlassLook FILE_VERSION 14 and OneSettings FILE_VERSION 7, the same in all
five addons, from the approved glass mockups:

- The Settings window's three columns are wells of their own (`wellDeep`,
  a color only the glass look has, added by `Glass.Apply`). Rows are a
  shade lighter than the well; a picked row has the warm `glassActive`
  fill and its gold edge. A small B (the emblem's `Center` art) sits
  before "Settings", level with the name.
- A pick bar's picked choice has a thin gold line along its foot
  (`Glass.MarkPicked`, wrapped over `CreatePickDropdown` and
  `CreatePickBar`). Hidden when greyed out or when nothing is picked.
- The gold line under an open tab is as wide as its words plus
  `Glass.TAB_LINE_PAD` each side (`Glass.LineUnder`). A strip's gliding
  line (`Glass.ShortLine`) blends the gap it takes off from the old tab's
  to the new one's as the slide goes, so a slide never jumps at its start.
- `Glass.EMBLEM` is 20 (was 26), centred on `Glass.GEM_Y`.
- `Glass.TuckGrip` hides every BACKGROUND and BORDER region of a grip, so
  only its dots stay (the grip's `Theme.TopSheen` line read as a dash).
  Words at a window's foot keep `Glass.GripRoom()` clear of the right
  edge (Pets' version text).

## Easier to read glass (2026-12-18)

`UI/GlassLook.lua` FILE_VERSION 17, the same file in all five, with
Blackthornes UI's `UI/Theme.lua` to match. Every word in glass reads at
4.5 to 1 or more against what is behind it; `tools/test_glassread.lua`
holds that (its first part is the same in all five).

- Darker smoke (`bodyMid` 15,16,18), lighter greys (`muted` 190,183,170,
  `dim` 164,158,147, `mutedSeeThrough` 206,199,186), lighter red (`loss`
  255,124,110), a clearer stripe (`glassAlt` 0.06) and a softer picked
  fill (`glassActive` 0.12).
- The row under the mouse is one near-solid shade (`glassHover` and
  `rowHover` 43,44,46 at 0.95). Its gold wash is `Glass.HOVER_WASH` (0.05)
  in glass, 0.10 in the other looks. A picked row gets no hover light.
  A tint drawn under a row's hover is covered while the mouse is on it.
- Poor, rare and epic item names take a lighter shade (`Glass.QUALITY`)
  only on labels made by `Theme.CreateLabel` in glass: `Glass.LiftLabel`
  wraps SetText (color codes, Forever's named link colors `|cnIQ3:`, and
  the grey codes in `Glass.GREY_CODE`) and SetTextColor (the game's poor,
  rare and epic colors). GetText and GetTextColor answer what was given.
  A label made with CreateFontString directly does not lift. Icon rings,
  game tooltips and chat keep the game's colors.

## Clearer glass: word shadows, lit layers, rim light (2026-12-19)

`UI/GlassLook.lua` FILE_VERSION 18, the same file in all five, with
Blackthornes UI's `UI/Glass.lua` to match. Nothing changes without the
glass look. No new file, so `/reload` is enough.

- Every word from `Theme.CreateLabel` gets a soft black shadow 1 px down
  and right (`Glass.WORD_SHADOW` 0.6; the window's name and gold words
  `Glass.WORD_SHADOW_GOLD` 0.7). Words an addon makes its own way (an edit
  box, a hint) take it through `Glass.ShadeWords(label)`, which does
  nothing outside glass.
- Three steps of glass. `Glass.Sink(frame, opts)` sinks a list or well a
  step (`sunk` black 0.27, a soft shadow inside its top, a faint light at
  its foot unless `opts.lip = false`); every `Theme.Recess` and (where it
  exists) `Widgets.CreateScrollList` sinks; a scroll list's well is drawn
  on its parent (`opts.host`; it shows, hides and moves with the list, and
  sits on the list itself while the list is on a window's own glass), so
  words the parent shows over an empty list stay on top. Rows in a sunk scroll list take
  `sunkAlt`, `sunkHover` and `sunkActive` (`Glass.SinkRows`), and the well
  ends at the last row shown (`Glass.FitWell`). `Glass.Raise(frame, opts)`
  lifts a filter row or a heading row a step (`raised` white 0.036, a light
  line on top, a dark one at its foot unless `opts.foot = false`;
  `opts.to` runs it down to a list's top, `opts.rules` puts out the lines it
  stands in for). `Glass.Bands(toolbar, headings, list, rule, tight)` does
  both for a tab. `Glass.RaiseShown` puts a band out and back (a filter row
  that wrapped beside a pane). A tab strip's hairline is put out while a
  band shows right under it (`Glass.TidyRules`).
- The glass between is a shade darker (`bodyUpper` 17,18,21) under a short
  top fade (`Glass.BODY_FADE`, at most a fifth of the window).
- The gold rim lights the glass just inside it (`rimGlow`, `rimGlowSide`,
  `rimGlowFoot`); at a cut corner the two lights meet on the slant.
- Every new piece joins the window's body (`Glass.Follow2`), so See-Through
  fades it with the glass, and the rim light goes out with the rim inside
  the one window. Each walk up a frame's parents stops after 16 steps. A
  frame's own SetScript drops hooks on it, so the top fade and the bands
  hook through `KeepHook`, which hooks again after each SetScript.
- `tools/test_glassread.lua` holds every word at 4.5 to 1 inside a sunk
  list and on a band too, the sunk stripe at 1.14 and the picked row at
  1.2 against both neighbours. `tools/test_glasslook.lua` checks the new
  pieces, their fade and the tab line.
- Here: the filter row and headings of every list tab sit on bands (`Glass.Bands`), and the search, number and quantity boxes shade their words.

## Gem marks (2026-12-21)

One family of marks on every small round gem, the same in all five
addons and in Blackthornes UI. Each mark is a white picture over the whole
gem, drawn on a grid of 24 squares with one stroke (the close X's weight,
3 squares) and round ends, and tinted by the code: the gem's own dark ink
in the house look, the close X's white (`gemMark`) in the glass look.

- **The art** is written by `tools/make_gem_marks.py` (the same file in
  all five) into `Media/Frame/`: `MarkFold` (the fold bar; stood on its
  end with `HouseKit.Upright` it is the plus's upright), `MarkRing` (the
  See-Through ring), `MarkLockOpen` and `MarkLockShut` (Farmer's panel
  lock: one body, keyhole cut clear, the open shackle lifted with its right
  leg free). Blackthornes UI's `tools/make_glass_art.py` draws its own
  copies from the same numbers. Never draw them by hand, and never give an
  old file name a new meaning: a new state gets a new file.
- **Gaps were measured** at the gem's smallest size: the shut shackle's
  hole stays clear down to a gem 14 px across (`LEG` 3.25), and the open
  lock's gap is clear at every size. Change a number there only after
  measuring again.
- **`HouseKit.HasArt(name)`** asks once whether the client has a file. A
  client not restarted since the art came lacks it, and every caller then
  draws the mark it drew before (the plain bar, the padlock of blocks, the
  half that brightens, the one eye). `HouseKit.Mark(button, name, r, g, b)`
  draws a mark or answers nil.
- **State, not the click.** The lock shows how it is now (shut while
  locked). The See-Through button is an empty ring while off and the ring
  with its left half in `accent` (never `accentHi`; dark ink on the gold
  gem, see the next section) while on
  (`HouseKit.SeeMark` and `HouseKit.PaintSee`; the ring is
  `round.seeRing`, never `round.ring`, which is the glass gem's own edge).
- **In glass** (`UI/GlassLook.lua` FILE_VERSION 19 on) every grey gem gets a
  smoky dark disc just under it (`foldBacking`, black at 0.45, 1 px wider
  each side) so it reads over bright ground; the red close gem has none.
  Old See-Through buttons without `seeRing` keep the thin glass ring.
- **Tests:** `tools/test_gemmarks.lua` (with the art, without it, and in
  glass). The test runner shares one Lua state: a suite that stops halfway
  leaves its fakes behind and others fail after it.
- Here the marks are on a panel's gems, a window's fold gem, the side
  panels' gem (`UI/Collapse.lua`) and Goblin Gold's round button
  (`GoldGoalUI.MakeRound`). This repo's `tools/test_gemmarks.lua` runs on
  its own fake client (there is no `tools/testenv.lua` here).

## The next marks in the family (2026-12-21)

Look only: every mark keeps its box, its spot, its clicks and its colors,
unless a line here says otherwise. The art is written by
`tools/make_gem_marks.py` (the same file in all five) into `Media/Frame/`.
Every caller asks `HouseKit.HasArt` and draws the old mark on a client not
restarted since the art came.

- **`ChevronDown`, `ChevronRight`:** an open V at the family's stroke. The
  down one is every drop-down's arrow (`Widgets.CreateDropdown`, 12 across,
  its middle where the four bars' middle was). Sort and trend triangles stay
  triangles.
- **`MarkSwapJoin`, `MarkSwapSplit`:** the swap gem (`UI/SharedWindow.lua`
  FILE_VERSION 21): one window with its rail filled in, two tall windows.
  Their edges are 2 squares, not 3: at 3 the insides close up at the
  smallest size and the pair reads as 00. No corner is more than 8.5 squares
  from the middle: the mark is 22 across, and the glass gem under it only
  16.3.
- **`MarkLockShutSmall`, `MarkLockOpenSmall`:** the padlock with no keyhole,
  for a gem 17 across or less (Farmer's `PanelLock.SMALL`): the gold gem 16
  across, and every glass gem, 16.3 across. `UI/GlassLook.lua` (FILE_VERSION
  20) asks for the padlock again after it sizes the gem.
- **`UpgradeArrow`:** better gear, or a gain. Never use it for a sorted
  column, and never use the sort triangle for a gain.
- **Open and shut** is one mark in all five: the family's bar in gold while
  open, the same bar stood across it while shut (`HouseKit.FoldMark(parent,
  colorKey)`: a 14 across frame with `:SetFolded(folded)`, nil without the
  art). Every heading or row that folds uses it. A side panel's or a strip's
  arrow, which slides something out, is a chevron, not this.
- **A typed "+", "-" or "x" on a button** is drawn by `HouseKit.Sign`, which
  `Widgets.CreateButton` and the search box's clear x call. The label stays
  and holds the spot and color; give it another word and the word shows. So a
  new button still types the sign, and never measures the label for one.
- **`MarkSearch`** is every search box's glass (`HouseKit.SearchArt`), from
  the same numbers as Blackthornes UI's. **`MarkCheck`** marks a picked line
  in the right-click menu (`UI/RowMenu.lua`). A done check in words is the
  travel arrow's `Media/Arrow/Check`, never the game's.
- **`UpgradeBadge`** is `UpgradeArrow` in a dark edge, for an item's icon
  (`HouseKit.UpgradeBadge(texture, colorKey)`; false without the art).
- **See-Through in the gold look:** a button beside the gold lock and fold
  gems is a gold gem too (`HouseKit.SeeMark(round, size, { gem = true })`,
  `HouseKit.LightSee` for the mouse), its ring and half in their dark ink.
  The half reaches a little under the ring so no light line shows between
  them. The glass look draws its own gem and quiets this one
  (`round.seeGem`).
- **Tests:** `tools/test_iconfixes.lua` pins the new pictures, the old names
  and each fallback; `tools/test_gemmarks.lua` the gems.
- Here `FoldMark` is on the Sales tab, the posting panel's groups, Stats,
  Prices, Shopping Lists, the Snipe Settings heading and the Characters tab's
  realm headings.
  `UI/Collapse.lua` draws the same shape itself, in white, on a side panel's
  button. The better gear arrow (`UI/Theme.lua`) is `UpgradeBadge`, as on
  Equipment's bag squares. The price trend in an item's hover wears
  `SortArrowUp` and `SortArrow`. Goblin Gold's round button is the gold
  See-Through gem. The gold star still means both a skill-up and the
  wishlist.
  This repo's `tools/test_iconfixes.lua` runs on its own fake client.

## Take Materials at the bank (2026-12-21)

`UI/TakeMaterials.lua` is Buy Materials' twin over the bank window: the
same plaque (`UI.MerchantPlaque`), one click, and what the queued crafts
still need comes out of the bank. It never shows with Blackthornes Butler
loaded (`UI.ButlerLoaded`), whose windows have the same button.

- What to take is `Butler:FromBank`, the call Butler reads, so both take
  the same things: this character's own crafts, and what it owes by mail
  for another character's craft.
- Whole stacks, smallest first, as in Butler's `Errands:FromBankSlots`. The
  hover lists what will move, which can be more than the queue needs.
- Unlike Buy Materials it hides when there is nothing to take. A bank is
  opened for many reasons, and a greyed button there is only in the way.
- `Inventory:GetBankBags` is the open bank's containers. Bag -1 is left out
  once the client has bank tabs: it answers with items the game never shows.
- `C_Container.UseContainerItem` eats, wears or opens an item when the bank
  is shut. Each slot is read again just before its stack moves (a shut bank
  reads as empty), and a bank window seen and gone counts as shut.
- It follows `UI:OnInventoryUpdated` and `Queue:Notify`, one look for a
  burst, only while the bank is open. Hidden in a fight.

Tested in `tools/test_takematerials.lua`.

## The Cooldowns page (2026-12-29)

The Characters tab's third page: every character's craft cooldowns in one
list. `UI/CooldownsView.lua` draws what `Logic/Cooldowns.lua` keeps and
saves nothing of its own.

- **Order.** Ready first (the character playing leads), then the shortest
  wait. In a sort by Time Left all ready ones tie, so they keep that order.
- **Who is on it.** This account's characters. Linked characters on another
  account send no cooldowns.
- **Icons.** Crafts that share a cooldown are one row with the icon of the
  lowest spell ID, so it never changes with the materials carried.
- **The clock.** One timer waits until the next time shown reads differently
  and writes only the time cells. The list is drawn again when one comes
  ready or `Cooldowns.version` moves (`CooldownsView.Changed`, once for a
  burst). Hidden, it stops; its OnShow starts it again.
- **Dedicated Study**, a Legacy perk (spell 1225469, 23 hour cooldown), is
  in `Cooldowns.PERKS`. It is no recipe: its entry has no `recipeID` and
  `ReadyList` leaves it out, so Butler never gets a craft step for it. It is
  kept only for a character the game says has it. A "no" later marks the
  entry `lost` (never rename), which hides it and deletes nothing; no answer
  changes nothing. Opening the page reads once, so a perk just learned shows.

Not seen in game yet. Tested in `tools/test_cooldownsview.lua`.

## Crafting tools come out of the bank (2026-12-29)

A player's request: the queue's materials came out of the bank, but the
blacksmith hammer stayed there. `Crafting:QueueTools(selfKey)` returns
`keep` (tools in the bags the character's own queued crafts use) and `take`
(tools in the bank, for a job nothing worn or in the bags does).

- `Butler:FromBank` adds one of each `take`, so Butler's Take From Bank and
  our Take Materials both bring it out, with no change in Butler.
- `Butler:Advise`'s `need` is at least 1 for each `keep`, so Butler keeps it
  while the queue uses it and never says to bank, mail or sell it.
  `QueueMail:GetDeliveries` holds it back from an alt's mail as well.
- Which tool a recipe needs, and which items do its job, comes from the
  client tables: `Book.TOOLS`, `TOOL_NEEDS`, `TOOL_ITEMS` and `RODS` in
  `Data/ForeverRecipes.lua`. A better rod does a lower one's job, and a
  Gnomish Army Knife a hammer's, so nobody gets a second tool. The game's
  `GetRecipeRequirements` gives only a shown name.

Not seen in game yet. Tested in `tools/test_crafttools.lua`.

## Trades with other players count as sales (2026-12-21)

**Not seen in game yet:** the events and the "Trade complete" message are
retail's. If trades never show on the page, run `/bts tradecheck` first.

A player asked for items sold face to face to show in Profit by Method. The
rule table and pictures are in the mockups; `Logic/TradeSales.lua` is the
code.

- **What it reads.** The snapshot is taken at `TRADE_ACCEPT_UPDATE`, because
  the slots are empty once the window closes. A trade is written down only
  when the game says it went through and the character's gold rose by what
  the buyer put in. `/bts tradecheck` prints what the game does.
- **Never written down:** a cancelled trade, one with your own characters,
  gold with no item, an item with no gold, and anything while the GUID or
  the realm can't be read.
- **Saved keys, never rename:** `tradeSales[realm].list` (the fields are
  listed at the top of the file) and the setting `countFairTrades` (on to
  start). `s` is "counted", "out" or nil while it waits; `why` is the reason.
  Kept 400 days, 3000 at most. The buyer's name is kept for the list alone.
  `tradeSales` stays on this account: AccountLink, Transfer and Contribute
  never send it.
- **What counts by itself:** gold no more than 3 times the auction price, at
  least what it cost for something you made, at least half the auction price
  for anything else, and nothing given back. Materials the buyer handed over
  in the last hour come off the cost first (`HandedOff`), and any handed
  back with the goods are not sold. Something bought with no price known now
  waits when the gold is under half what it cost. The rest waits on the Trades page with its reason. Turning
  the switch on counts the fair ones that wait; turning it off changes
  nothing already marked.
- **Where it goes:** Profit by Method, through `TradeSales:EachSale` in
  `MethodProfit:Summary` (`traded` on a group or item, `tradedIn` on the
  total), and so the Stats tab's "Last 30 Days by Method", whose
  `ItemStats:Key` holds `TradeSales.version`. Recent Sales, By Item and prices are the
  auction house's own and leave trades out. Gold In and Out already had the
  gold.
- **At a vendor:** a trade made with the vendor's window open is taken out
  of that visit's bags and gold (`MethodProfit:LeaveOutTrade`), so it is
  never counted as a vendor sale too.
- **The Trades page** is a view of `UI/Tab_Sales.lua`. Its rows share the
  list with the other views, so `SetTradeMode(row, false)` puts back
  everything a trade row moved.
- Left for later: enchants paid for in the trade window and cash on delivery
  mail.

Tests: `tools/test_tradesales.lua` (the rules, event by event) and "The
Trades page" in `tools/test_sales.lua`.

## Tabs are built when first opened (2026-12-21)

`UI:BuildTabs` makes each tab's empty frame at login; `UI:NeedTab(key)`
builds what is in it, once, and `UI:SelectTab` calls it. Login work in the
test game went from about 180 ms to 38 ms, and frames, textures and strings
made at login from 5,387 to 753.

- Code outside a tab's file that reads a tab's widgets calls
  `UI:NeedTab(key)` first. `UI.tabs[key].container` is there from login.
- Nothing may lean on a tab's build having run. The Deals tab's build used
  to fill the Merchant's Favor crates; `MerchantsFavor:GetPlan` does now.
- `tools/test_tabsbuiltlate.lua` opens every tab from every other way in.

## Sales to a vendor (2026-12-21)

Profit by Method used to compare the vendor's buyback list before and after
a sale. The list holds 12, so once it was full of one item a sale looked
like no change. `MethodProfit:Settle` (`Logic/MethodProfit.lua`) now looks
0.4 seconds after the last bag, coin or buyback event at the list, the bags
and the gold together. A full list is made up from what left the bags and
the gold nothing else explains. An item bought back comes off the count.
Tested in `tools/test_vendorsales.lua`.

## Almost There, and Profit's first pick (2026-12-22)

On My Crafts the crafts that almost pay fill the room the paying ones leave,
under the heading "Almost There".

- `Profit.AlmostPays`: loses gold, but under a tenth of its cost. At most
  eight, smallest loss first, whatever heading sorts the crafts that pay.
  Search, the profession and every filter hold for them too.
- `Profit:GetRanked({ near = true })` hands them back as a second list, so
  Queue All, Crafts That Pay and every other caller see paying crafts only.
- `FillList` shows whole rows only, never enough to need a scroll bar, and
  fits them again when the list changes size. With nothing paying and
  minimums hiding crafts that do pay, the message about minimums shows
  instead.
- The heading is a row of the list (`NEAR_HEADING`). `isHeading` in
  `Widgets.CreateScrollList` keeps it from lighting up or taking clicks.
- `Profit.PaysWhen` names the costliest material and the price at which the
  craft breaks even. A shop's price is never named, since it doesn't move.
- The tab opens on its top craft once a session (`state.picked`). From then
  on the pick is the player's. The name under Best Right Now picks that
  craft.

Tested in `tools/test_almostthere.lua`.

## What the Profit tab counts a sale at (2026-12-22)

- SELLS shows the price of one, then "x1.5" when a craft makes more
  (`YieldMark` in `UI/Tab_Profit.lua`), as the craft's pane does. It showed
  the whole craft's sale, which players took for an old price. COST and
  PROFIT stay for the whole craft. `FitSells` widens the column only while
  such a craft is listed. The heading sorts by the price of one.
- An average over the cheapest listing is not counted: with "Profit at
  Average Price:" or "List At: Average Price", `Profit:Analyse` counts
  the cheapest listing when that is lower, for the tab (a method) and for
  the Queue and craft pane (`AnalyseCounted`). What gets listed does not
  change (no method and no `counted`). A price the player set for the item is left
  alone. Where the listing price is not the one counted
  (`analysis.countsCheapest`), the pane says "Sells For:" instead of "You
  Post At:".

Tested in `tools/test_profitaverage.lua` and `tools/test_mycraftsfit.lua`.

## An off switch for every window that opens by itself (2026-12-23)

Anything that comes up by itself has a switch in Settings, on to start with
so nothing changed for players. A new pop-up needs one too.

- `goldGoalWindow`: the Goal reached! window and the new goal window after
  it. Off, the bar still cheers.
- `disenchantNotes`: Learned, Lucky and New find on screen. Chat and sound
  have their own switches.
- `buyMaterialsButton` and `takeMaterialsButton`: the Buy Materials button
  at a vendor and the Take Materials button at the bank.
- One-time cards (Welcome, A New Look) have no switch: they end for good
  once answered.

## Sharing a slice at a time (2026-12-25)

`Core/Serialize.lua` and `Comm.Hash` are the same work in Farmer,
Tradeskills and Equipment; a fix belongs in all three. The text and the
checksum must never change, since other players' copies compare them.
`tools/test_shareslices.lua` (the same file in all three) holds both against
a plain version.

- The encoder makes no function a table and needs no pcall for a plain whole
  number. `Comm.Hash` takes four bytes a round, the same sum.
- `Serialize.InSteps(work, per, wait, done)` runs work over frames;
  `DecodeInSteps` (Farmer, Tradeskills) uses it. Nothing inside the work may
  encode, decode, hash or `Rest` inside a pcall: Lua 5.1 can't stop there.
- Tradeskills and Equipment build the table they offer with
  `Contribute:WithBuilt(done)`: a copy in the first slice, then the encoding
  and the checksum over the next frames. A hello or an ask that comes
  meanwhile waits for the same build. Farmer's records were spread over
  frames already (`Share:Build`).

## Shared speed savings (2026-12-25)

Shared, the same in all five: `Logic/Travel.lua` (FILE_VERSION 13),
`UI/TravelTrail.lua`, `UI/GlassLook.lua` (FILE_VERSION 21) and
`tools/test_sharedspeed.lua`.

- **One copy of the travel tables.** Each addon ships the same
  `TRAVEL_DATA`, `TRAVEL_ZONES` and `TRAVEL_PATHS`. As `Logic/Travel.lua`
  loads, `OneCopy` compares its own with the first loaded addon's (kept in
  `_G.BlackthornesTravel.data`) and takes that one when every value is the
  same, which frees about 77 KB in each addon after the first. An addon with
  other values keeps its own. Read these tables, never write to them.
- **The minimap trail makes nothing to throw away at rest.** It looks ten
  times a second. `TravelTrail:Step` reads the clock only once there is an
  arrow to draw for. `Read` in both travel files passes on the answers of
  pcall without a table, and `Travel.Number` and `Travel.Readable` run
  functions made once. A minute with no arrow up went from 108 KB to clean up
  to none in each addon (fake game).
- **No throwaway functions in glass labels.** Every label in the glass look
  passes through `Glass.LiftColor` and `Glass.LiftText`. The small functions
  they run inside a pcall are now made once, when the file loads. One redraw
  of Pets' Pet tab leaves 90 KB to clean up instead of 142 KB (fake game).

## Lighter and faster, round one (2026-12-25)

The owner asked for less time and less memory with nothing lost. Timed in
the test rig with a big save; the game itself was not timed.

**Prices packed while playing.** Suffix rows were 27 of the 42 MB the price
table took in memory. From `Prices.SUFFIX_PACK_FIRST` seconds after login
`Prices.PackSuffixes` puts each item's rows in one string on
`record.suffixes`, on the frame worker (`SUFFIX_PACK_MS`), never beside a
scan or in a fight. Never read `record.suffixes` as a table: read through
`GetSuffixEntry` (may be a copy), `GetSuffixValue`, `SuffixCount`,
`SuffixRows`, `EachSuffix`, `EachSuffixPrice` or `SuffixTable`, and write
through `LooseSuffixes`. `PackAll` makes them tables again at logout, so
the save keeps its shape. `PackLater(record)` packs a written record again
after `SUFFIX_PACK_AGAIN` seconds. `tools/test_suffixpack.lua`.

**Scans that stay packed.** `Prices.AddReading` and `NoteTrend` add whole
numbers to the packed string (`AddPacked`, `NotePacked`) and
`StockMovement` reads it in place (`PackedMovement`); anything else unpacks
as before. Never read `record.history` or `record.trend` directly.
`Scanner.worker` is nil once a scan ends. `Util.NewWorker{ doneAlone = true }`
runs onDone in a frame with no items. `Util.ResolvePath` keeps a path's
split names, never what it finds. `Mail:SettleHeard` walks the ledger once.
`tools/test_packedadd.lua`, `test_linkfields.lua`, `test_heardwalk.lua`.

**Login and tabs.** Login checks over saved prices make no table for a good
record. Views inside a tab (Stats, the disenchant ledger, Recipes to Learn,
Your Time, Shuffles) are built when first shown; code that reads their
widgets must allow for nil. `Disenchant:GetValueOnly` keeps one value per
table row for a build step; items with their own results are always worked
out in full. An item name arriving ranks Profit over frames; a ranking
under way finishes, then runs once more. `tools/test_loginandtabs.lua`.

**A lighter recipe book.** A merged record (`RecipeBook:GetAll`) holds only
what differs from the usual: `starter` false, `quantityMin` and
`quantityMax` 1 come from one shared fallback (`RECORD`). Read a record by
field, never with `pairs`. Keep it at 16 fields: a 17th doubles its memory,
and a nil inside the braces takes a slot. A recipe only a window showed has
no fallback. `MadeIndex` returns `{ [itemID] = set of Classic lines }`; the
sets are shared, so never write to one (`WithLine` makes the next). Whether
an item is gear is asked of `Demand.Kind`, which keeps it once a session.
`GuildCrafters:Tick` reads the recipes only in a guild. Equipment's
`make_enchants.py` reads `Spots.SKILLS` in `Data/LearnSpots.lua` by its
text: change that shape in both repos. `tools/test_booklight.lua`.

**Hovers and Butler's questions.** Demand's own-sales fold is
`Mail:SoldAndExpired`: the counts of `Mail:GetItems`, without each sale's
profit; change both together. `Recipes:GetAccountKnown(skipDropped)` is
`GetAccountWide` without copies, in the same order:
`{ [recipeID] = { recipe, knownBy } }`. Never write to its recipes.
`Cost:RebuildOutputIndex` asks `IsCooldownCraft` once per recipe and name in
each pass. `tools/test_kepthovers.lua`.

## Lighter and faster, round two (2026-12-25)

**The auction house asks for less.** `Posting:GetPostable` runs inside
`Cost:InOnePass`; nothing in that pass may write to a cost.
`PostPanel.readKey` is the `UI.SellListKey` the drawer was last drawn from;
the next look skips an equal key after `UI.VISIT_SETTLES`. Anything new the
Sell list reads needs a counter in that key. Faded on Buy, the drawer sets
`behind` and draws when its alpha rises (`WatchFade`); never skip Sell,
Blackthornes UI reads it. `SnipeView:FreshOrder` hands out a shared table:
never change it. `tools/test_ahlight.lua`, `test_sellticker.lua`.

**Butler's questions.** `Profit.RiskOf(itemID)` gives `keep, off`: a listing
nets `price * keep - off`. `Profit:Analyse(..., sale)` is the money alone:
its stock, time and skill-up fields mean nothing. Pass `sale.cost` only when
it is what `GetCraftCost(recipeID)` would give. `ChoosePostPrice`'s
`knownCost` stands in for a plain costing unless it is marked `apart`
(made with `made`, `recipe`, or owned materials charged against the setting).
`GetCraftCost`'s `opts.units` shares material prices over calls in one
frame; throw it away after. `kept.enchanting` in Butler is nil until a green
asks. `Recipes:GetCharacters(true)` has no notes or `recipeCount`. Jobs
keeps who can mail whom for one call only. `Butler:Holdings` still gives
fresh tables. `tools/test_butlerfast.lua`.

**Login and rankings.** `Prices:LoginLook` does the scrub, prune and flatten
looks in one walk; keep it in step with the three passes
(`test_loginandtabs`). `RecipeBook:BuildSoon` lays out shipped data only,
over frames; `GetAll` finishes it at once and adds what the save knows.
`Cost:Keeping(pass, fn, ...)` notes material prices for one ranking, dropped
on a price or setting change or after a second; use it only around one row's
work. `VendorPins` indexes own vendors once a frame; `Learn` and
`LearnTrainer` clear it. `GoldLog:NetToday` must match
`Totals(Bins("today")).net`. `tools/test_booksoon.lua`, `test_keptcosts.lua`.

**Ladders and days packed too.** `record.ladder` and `record.daily` are
packed beside suffix rows and are tables again at logout. Never index them:
use `Prices.LadderFirst`, `Ladder` (unpacks in place), `CountAtOrBelow`,
`SoldOn`, `GetDailySales`; `AsSaved(field, value)` gives the saved form.
Ladders under `LADDER_PACK_FROM` numbers stay tables. Materials in
`seenRecipes` are shared with the book: never change one.
`tools/test_suffixpack.lua`, `test_booklight.lua`.

Tried and left out: item facts sharing what their kind says through a
metatable (1.6 MB less). A failed logout step would have saved them without
the shared fields.

## Lighter and faster, round three (2026-12-25)

**Pages made when first shown, and a warm-up.** The Bank page (Characters),
Bought and Gold (Sales) and the Snipe tab are built by their first look
(`ShowView`, `NeedBought`, `NeedGold`, `PostPanel:BuildSnipe`). Code that
reads their widgets must allow for nil. `Cost.WARM_AFTER` and
`Demand.WARM_AFTER` lay out the recipe index and your own sales in two quiet
frames after login, never in a fight. `tools/test_loginandtabs.lua`,
`test_bankview.lua`.

**Prices rows.** A row in `UI/Tab_Prices.lua` holds seven fields, eight with
a name, which is what a Lua table of eight places takes. A ninth, a nil
inside the braces, or setting a field it lacks to nil doubles it, for every
priced item, all session. `age` is worked out when asked and never kept;
`name` (empty unless names are wanted) and a closed `open` come from the
rows' shared fallback: read by field, never with `pairs`. Sort by
`record.seen`. Set the kept rows only through `KeepRows`, which drops the
list of rows with suffixes. The search notes items ruled out by real name
and packed suffixes. `tools/test_tabstall.lua`, `test_pricesearch.lua`.

**Crafting and typing.** `Crafting.landing` is true while a finished craft
changes the queue; `UI:OnQueueUpdated` then leaves a tab with
`refreshPicked` to the bags' redraw. `Queue:KeptProfit(recipeID, method)` is
shared over one `Queue:Keeping`: never write to it. `Cost:Notes()` gives a
pass's notes; `Auctions:GetRoom` keeps the queue there for one frame, so
change the queue only with `Queue.version`. `MakersByOutput` answers by
item: never walk it. Level Up picks Learn Next's rows from the last built
until a price, the bags, a setting or a skill moves.
`tools/test_craftspeed.lua`, `test_learnfilters.lua`.

After a full scan and a visit to the auction house the addon itself holds
about 2 MB more than before it. Tried and left out: reading each item's buys
once in `Mail:GetItems` (1 ms).

## List This Many on the Sell list (2026-12-27)

A player's ask the owner said yes to: one number for how many of each item
a Sell row starts at. "List This Many:" on the Auction House page, saved as
`listAmount` (never rename it). Empty or 0 is all of them, the default.
Keep in Stock (`maxPostedPerItem`) is about restocking and has no part here.

- `Posting:ListAmount()` gives the number, or nil for all.
  `GetChosenQuantity` uses it when the row has no choice of its own, never
  more than can go up. The row's own number still lasts for the session only.
- With it set, "all of them" on a row must be remembered, or the row falls
  back to the number. `ClearChosenQuantity` then keeps `Posting.EVERY`.
  Blackthornes UI's Sell form calls it with the item alone
  (`Read/Tradeskills.lua` there, `KeepQuantity`), so it reads the bags for
  how many there are.
- List Next puts an item up until this visit has listed that many of it (or
  the row's own number), then goes on to the next item
  (`Posting:ListedItsAmount`). Without this, 2 of 10 went up five times over.
  The row stays, and its own List still works. `Posting:CountListed` keeps
  the count; `SaleTotal:NoteListed` calls it, since both auction house
  windows report what went up there. `ForgetChecks` clears it on closing, and
  a new number typed on the row starts it again. Such an item is out of
  Potential Sale Total too (`SaleTotal.Left`). Part of the number up already:
  the row starts at the rest. A listing nobody can confirm counts as up.
- Tested in `tools/test_quantity.lua` and `tools/test_onesettings.lua`.

## One Sell row a random suffix (2026-12-30)

Two swords in the bags, one of Strength and one of the Monkey, made one row
on Sell: `IndexBags` went by item number. Now each suffix is a row, with its
own price, amount, state and listing. Copies of the same suffix stay one row.

- `Posting.RowKey(itemID, link)` is the item number, or "15210:17" for a copy
  with a suffix. A typed price, a chosen amount, Listed, Did not go up,
  Checking, passed over and Shift-click once are all kept under it.
- Calls on a row take the copy last: a link, `false` for a plain copy
  (`Posting.LineCopy(line)`), or nil for the first copy the bags could list
  (older callers). `Request` takes it as `opts.link`.
- Hiding an item, its list, its saved price and Keep on Hand still go by item
  number. A keep is one number for the item, so its rows share it
  (`shared` in `BuildPostable`). `SisterKeeps:Hold` answers "copy" as its
  third value for a keep about that very copy (an upgrade, `HoldCopy`), not
  shared. Keep Listed counts all suffixes, so List Next waits for any copy
  still being confirmed (`line.listLimited`).
- Your auctions are counted by item, so suffixes listed back to back are
  still confirmed together (`pending.copies` says which). When only some went
  up, no row claims it.
- A suffix not placed yet has a stand-in number. `Posting:PlaceSuffix` asks
  the auction house's key for it before the row is made, so its key holds.
- The drawer keeps rows by the same key (`KeepSteady`, `HoldOrder`, the
  picked row).
- Tested in `tools/test_sellsuffixrows.lua`.
