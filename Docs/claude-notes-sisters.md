# Claude notes: sister addons

Moved verbatim from CLAUDE.md (what Farmer, Equipment and Butler call here, and what Tradeskills calls there). Grep a heading, then read about 150 lines at a time.

## What the Farmer project did here

- **Release setup (PR #77, merged 2026-09-25).** Pushing a `vX.Y.Z` tag on
  `main` runs `.github/workflows/release.yml`: `tools/check_release.py`
  (CHANGELOG.md must open with `## X.Y.Z`), the tests, a packager build with
  nothing uploaded, `tools/check_package.py` (the clear-to-post scan), then the
  upload of that same checked folder. The TOC version is `@project-version@`
  and is never typed by hand. Details are in the README under Releasing.
- **CurseForge.** Project IDs: Tradeskills **1710638**, Farmer **1710618**.
  The upload uses the `CF_API_KEY` repository secret, which the owner set himself;
  never ask him to paste a token anywhere. The hand-uploaded original counts
  as 0.1.0.
- **v0.2.0 was tagged and uploaded to CurseForge on 2026-09-25.** Nothing has
  changed here since, so there is no newer release yet.
- **The CurseForge page.** The Farmer project wrote the Tradeskills
  description and its animated GIF and screenshots. They are not in this repo;
  The owner pasted and uploaded them on CurseForge himself. Description rules
  below.

## How Farmer uses Tradeskills

Farmer prices mob drops (worth per kill, rankings, fishing and gathering
value) from Tradeskills' auction data when both addons are loaded. It reads,
at runtime, inside a pcall and read only:

```lua
_G.BlackthornesTS.Prices:GetValue(itemID)   -- no second argument: "market"
```

It expects a copper number, or nil when there is no price. Since
2026-10-06 `GetValue` also follows a price the player set on the Prices tab
(`Prices:GetMine`, saved in `myPrices`): "use" replaces the scanned price,
"floor" lifts it, and "rival" stays the auction house's. `GetScanValue` is
the scans alone. It copies no data,
writes nothing, and has no TOC dependency; without Tradeskills it falls back to
vendor prices. So keep all three stable: the `_G.BlackthornesTS` global
(`Core/Init.lua`), `ns.Prices` on it, and `Prices:GetValue(itemID)` defaulting
to the smoothed market value (`Data/Prices.lua`). If one has to change, change
Farmer's `Logic/Value.lua` in the same breath and tell the owner both need
updating.

Farmer's top farm alert (2026-10-14) also asks to hear when a scan
finishes, inside a pcall:

```lua
_G.BlackthornesTS.Prices:WatchScans(fn)   -- fn({ items, at }) after each scan that wrote prices
```

`Prices:ScanFinished(result)` (from `UI:OnScanComplete`, only for a scan
that recorded prices) calls each watcher in a pcall and moves
`Prices.scanCount`. Keep `WatchScans` stable; if it changes, change
Farmer's `Logic/TopFarm.lua` too. Tested in `tools/test_scanwatch.lua`.

## How Tradeskills uses Farmer

The Gather tab's **Set goal** button (`Logic/FarmerGoals.lua`) turns a
material the queue still needs into a Farmer gathering goal. It shows only
when Farmer is loaded (`## OptionalDeps: Blackthornes_Farmer` in the TOC) and
calls, inside a pcall:

```lua
_G.BlackthornesFarmer.Goals:Find(name)            -- optional, to say "updated"
_G.BlackthornesFarmer.Goals:Set(name, amount)     -- goal table, or nil and why
_G.BlackthornesFarmer.GoalsUI:Show()              -- opens Farmer's Goals panel
_G.BlackthornesFarmer.Goals:Remove(name)          -- the queue no longer needs it
```

`name` is the item's plain name and `amount` the row's NEED. A goal made
with Set goal follows the queue (the owner, 2026-10-11): `FarmerGoals:Remember` keeps it in
`farmerGoalsFromQueue[characterKey][itemID] = { name, target }` (never
rename it), and a second after a burst of `Queue:Notify` calls
`FarmerGoals:Follow` sets it to the shopping list's new `needed`, or
removes it when nothing queued needs it or the bags already hold enough.
A goal whose target the player changed in Farmer, or that finished or was
removed, is let go and never touched again. "Goals follow the queue"
(`farmerGoalsFollowQueue`, on unless unticked) on the Queue page. Farmer's goals
belong to the character that set them, so `Find` and `Set` act on the
character playing. Farmer's `CLAUDE.md` asks its side to keep these stable;
if one changes, change `Logic/FarmerGoals.lua` in the same breath.

## Craft or farm (the Your time view)

The owner said yes (2026-10-15, from a mockup): the Profit tab's switch
reads MY CRAFTS, YOUR TIME, RECIPES TO LEARN (`RecipeBookView.WithSwitch`
takes `extras`). `Logic/CraftOrFarm.lua` works out, for each craft the
character playing knows, three ways: farm the materials and craft (gold an
hour), farm them and sell them as they are (gold an hour), and buy them
and craft (the Profit tab's profit for one craft, never an hour, since a
craft takes seconds). Farming time is the player's own, from Farmer,
inside a pcall, read only:

```lua
_G.BlackthornesFarmer.Pace:ForItem(itemID)
  -- { seconds, kind, source, zone, samples, perAction }, or nil and { samples }
```

Crafting time is `CraftTime:GetCast` for every cast in the tree. A
material a vendor keeps in stock is bought on every way; one a craft of
the player's makes, with no pace of its own, is followed down to what it
is made from (`DEPTH`). Without Farmer, or with under 20 of the player's
own kills or gathers behind a material, the farm ways stay "--", never
guessed from drop tables. Walking and selling are not counted. Built a few
crafts a frame (`BUDGET`), kept `KEEP` seconds, nothing saved.
`UI/YourTimeView.lua` draws it (columns `yourtime`; right-click or Queue 1
queues one). Farmer's material tooltip asks:

```lua
_G.BlackthornesTS.CraftOrFarm:ForMaterial(itemID)
  -- { name, recipeID, perHour, rawPerHour } when crafting beats selling, or nil
```

Keep both calls stable; if one changes, change Farmer's `Logic/Pace.lua`
or `UI/ItemTooltip.lua` too. Tested in `tools/test_craftorfarm.lua` and
`tools/test_yourtimeview.lua`.

## How Tradeskills uses Equipment

Gear that **Blackthornes_Equipment** (`Blackthornes/Blackthornes_Equipment`)
calls an upgrade for the character playing gets the green arrow on its icon,
everywhere Tradeskills draws item icons (`Theme.SetItemIcon` asks
`Logic/Upgrades.lua`). Equipment is optional (`## OptionalDeps` in the TOC);
without it nothing is drawn. It calls, inside a pcall and read only:

```lua
_G.BlackthornesEquipment.Compare:IsUpgrade(item)   -- item ID or link; true or false
```

Most windows ask by item ID. Bag rows on the Disenchanting tab pass the carried copy's link (`Theme.SetItemIcon(icon, itemID, link)`),
so random-suffix gear ("of the Monkey") is judged as that copy; Equipment's
`CLAUDE.md` already promises links. Answers are kept per item ID, or per
item string for a link, and forgotten on gear, level, talent and
item-info events. Setting: `showUpgradeArrows`. Equipment's `CLAUDE.md` asks
its side to keep the call stable; if it changes, change `Logic/Upgrades.lua`
in the same breath.

Enchants for your gear (a player asked, the owner said build it,
2026-10-16): an enchanting recipe makes no item, so the Level Up tab shows
its spell's icon (`Theme.SetSpellIcon`), and when Equipment says it beats
what is on the gear worn, the green arrow and "For you: Chest +3%" on the
row, the detail pane, the row's tooltip, "Best for you" on the Learn next
pane and on the enchant's own tooltip (`UI/EnchantTooltip.lua`). It
follows `showUpgradeArrows` and asks, inside a pcall, kept per recipe and
forgotten with the item answers (`Upgrades:EnchantFor`, `EnchantText`):

```lua
_G.BlackthornesEquipment.Enchants:ForRecipe(recipeID)
  -- { slot, slotID, gain, current, best }, or nil
```

Equipment's Enchants view in Where to get upgrades calls back, inside a
pcall, besides `Queue:Ensure` and `Queue:EnsureBuy`:

```lua
ns.LearnNext:WhereFor(recipeID)       -- { kind, name, zone, x, y, price } or nil, a fresh table
ns.LearnNext:ShowTheWayFor(recipeID)  -- Show the way by recipe ID; true when a pin was set
```

Keep these stable; if one changes, change Equipment's `Logic/Enchants.lua`
too. Tested in `tools/test_enchantsforyou.lua` and
`tools/test_learnnext.lua`.

Equipment calls back one way: when a player changes their own stat weights
in Equipment's weights window, or picks a spec there, it calls, inside a
pcall:

```lua
_G.BlackthornesTS.Upgrades:RedrawSoon()   -- forget kept answers, redraw what shows arrows
```

So keep `ns.Upgrades` on the global and `Upgrades:RedrawSoon()` stable too;
if it changes, change Equipment's `Weights:Changed` (`Logic/Weights.lua`).

Equipment's upgrade finder also lists crafted gear (who can make it, what
the materials cost). Its `Logic/Crafting.lua` reads, inside a pcall and read
only:

```lua
ns.Recipes:GetAccountWide(true)        -- recipes by ID (= spell ID), each with knownBy
ns.Recipes:GetShortCharacterName(key)  -- an alt's short name
ns.Config:GetCharacterKey()            -- the character playing
ns.db.characters[key].faction          -- to leave out the other faction's alts
ns.Prices:GetValue(itemID)             -- material and auction prices
ns.RecipeBook:GetSkill(recipeID)       -- the skill a recipe needs on Forever, or nil
```

`GetSkill` (added 2026-10-09, after a player found Forever had moved some
Leatherworking patterns to lower skills) answers what the recipe item's
own tooltip says (`Logic/RecipeBook.lua`, `RecipeBook:LearnSkill`, kept
account wide in `recipeSkills[recipe item ID]`, never rename it), then
the players' reports in `FOREVER_SKILLS`, then Classic's book.

Keep these stable as well; if one changes, change Equipment's
`Logic/Crafting.lua` in the same breath.

Auction house upgrades (the owner said build it from a mockup, 2026-11-26):
Equipment's Find Upgrades lists gear on the auction house from the scans
this addon already made, never a scan of its own. It reads, inside a pcall
and read only, `ns.Prices:OnSale()` (`Data/Prices.lua`): `{ [itemID] = {
price, count, seen, rolls } }` for items seen listed within
`staleAfterSeconds`, and `GetLastScan()`'s time. `rolls` holds random
suffixes with a link of their own (`Prices.SuffixLink`). It also listens
through `Prices:WatchScans(fn)` to read again after a scan. Keep both
stable; if one changes, change Equipment's `Logic/AuctionGear.lua`.
Tested in `tools/test_onsale.lua`.

Equipment's **Queue it** button (a player asked on Discord, the owner agreeing
2026-10-10; on crafted rows in Where to get upgrades and the Upgrade
quest's Crafted tab) calls, inside a pcall, through its
`Logic/TradeskillsQueue.lua`:

```lua
ns.Queue:Ensure(recipeID, quantity)         -- at least that many queued; true, or nil and why
ns.Queue:EnsureBuy(itemID, count, forItem, forRecipe)  -- that many on the list to buy for forItem; true, or nil and why
ns.Queue:ForUpgrade(itemID, recipeID)       -- "craft", "buy" or nil: what the queue holds for the gear
ns.Queue:ShowQueue()                        -- opens the window on the Queue tab
```

Gear the character or an alt can make is queued; gear it still has to
learn has its materials put on the list to buy; gear nobody makes goes on
the list itself. Since 2026-11-07 a pattern's materials come with
`forRecipe` (`crafts = 1`), so learning it queues the craft
(`QueueLearned`), `Queue:Ensure` drops lines for that recipe
(`DropBoughtFor`), and `ForUpgrade(itemID, recipeID)` finds them by
recipe. Tested in `tools/test_queuebuys.lua`. The list to buy is `queueBuys` (account wide, each line
kept for its `owner`, never rename it). A line goes when the gear's craft
is queued (`Queue:Add`), when the gear is owned or worn, with its row's x
on the Queue tab, or with Clear all. Keep these four stable; if one
changes, change Equipment's `Logic/TradeskillsQueue.lua` too.

Equipment's **Who Makes It** steps (a player asked, the owner said build
it, 2026-12-03) read one more, inside a pcall, through the same file:

```lua
ns.Queue:TripFor(itemID, recipeID)          -- a table, or nil: the trip a crafted upgrade takes from an alt
```

It hands off to `Butler:TripFor` in `Logic/Butler.lua`, which says what
the table holds: `stage` ("before", "queued", "made", "mailed"),
`crafter` and `crafterName` (full name), `skill`, `mine`, `unread`,
`ready`, `inMail`, and `mats` (to mail the crafter, with `from`), `sent`
(on its way, from `QueueMail:InFlightFrom`) and `short` (nobody has
them). Read only, from what `Jobs`, `Holder` and QueueMail's `owed` and
`sent` records already work out. Only alts on this account, realm and
side, never one left out in Butler (`Verdicts:AltsLeftOut`), never gear
that binds on pickup. Tested in `tools/test_tripfor.lua`. Keep it stable;
if it changes, change Equipment's `Logic/TradeskillsQueue.lua` and
`UI/FindUpgrades.lua` too.

## What Butler calls here

**Blackthornes_Butler** (`Blackthornes/Blackthornes_Butler`, the owner's
new addon, 2026-10-10) tells the player what to do with each item in the
bags. It asks Tradeskills one thing, through its `Logic/Sisters.lua`,
inside a pcall, read only, with no TOC dependency:

```lua
_G.BlackthornesTS.Butler:Advise(item)   -- item ID or the bag copy's link; a table, or nil; never raises
```

Butler keeps each answer until told something moved, so Tradeskills calls
`_G.BlackthornesButler.Verdicts:Changed()` (in a pcall) when the craft
queue changes (`Queue:Notify` through `Queue:TellButlerSoon`, once per
burst, since 2026-12-06; tested in `tools/test_queuetellsbutler.lua`),
when the alts' roads move and when a craft is ignored. Forget Character on
the Characters tab calls `_G.BlackthornesButler.Jobs:ForgetCharacter(key)`
(in a pcall, `Recipes:TellButlerForgot`, once ours is forgotten, since
2026-12-15), so Butler lets go of what it keeps under that GUID; tested in
`tools/test_forgetbutler.lua`.

A link (2026-10-15; `Butler.TAKES_LINK` says it can) prices a random suffix ("of the Monkey") as that
suffix sells: `auction` and `auctionNow` read `Prices:GetLinkValue`, which
answers the suffix's own price when one is recent, else the item's.

`Logic/Butler.lua` answers with a fresh table, any field nil when unknown:

- `auction`: copper for one sold on the auction house, after the cut and
  the deposit (`Profit:NetFromListing` on `Prices:GetValue(itemID,
  "market")`), never below 0. nil for greys (vendor only), gear that binds
  when picked up, and items never priced.
- `auctionNow`: the same, at the cheapest listing that is not the
  player's own (`Prices:GetScanValue(itemID, "rival")`), only while the
  scan is fresh (`Prices:IsStale`); nil without `auction`. Butler holds
  an item back when it is well below `auction` (2026-10-13).
- `belowCost`: copper one costs to make, when the Sell list's price for it
  (`Posting:GetChosenPrice`, else `GetPostPrice`) is under that and
  Posting would refuse it (`Posting:BelowCost`, or `BelowCraftedCost` with
  "Never below what I paid" on); nil for anything not crafted, a price that
  covers it, or "Recommend selling at a loss" ticked. Butler holds such an
  item back instead of saying Auction (2026-10-13).
  The price is the asked copy's own, by random suffix. A price typed on the
  Sell list tells Butler to judge again (`Butler:PriceTyped`, 2026-12-31).
- `fast`: `Demand:Get` "high" is true, "low" false, "some" or no reading nil.
- `disenchant`: `Disenchant:GetValue`, copper for one; nil when it cannot
  be broken or its material has no price.
- `canDisenchant`: the character playing knows Disenchant
  (`Disenchanter:Knows`) and has the Enchanting the item needs; false for
  anything that cannot be disenchanted, nil while the item is not loaded.
- `enchanter`: only when the character playing cannot: the disenchanter
  typed in Settings (`QueueMail:GetDisenchanter`, up to its quality), else
  the alt on this account (not `linkedFrom`, `Queue:CanMail`) with the most
  Enchanting that is enough. The full name.
- `disenchanter`: the disenchanter typed in Settings (full name) when the
  item is gear the Mail page sends there (`QueueMail:GoesToDisenchanter`:
  green up to the quality picked, can be disenchanted, does not bind when
  picked up, not crafted (`RecipeBook:IsCrafted`: any recipe makes it)
  unless the craft queue marked it Disenchant (`QueueMail:MarkedToBreak`,
  2026-12-30; `disenchanterCount` then says how many copies go, nil for
  other gear, and a mail to the disenchanter takes its marks off),
  no upgrade for the character playing; the owner asked 2026-10-11 for
  Butler to follow that setting, for "disenchantable, non-crafted items").
  With the box empty it is the one picked for the player
  (`QueueMail:GuessDisenchanter`, 2026-10-11): the alt on this account, same realm and side (`Queue:CanMail`,
  not `linkedFrom`), with the most Enchanting, if more than the character
  playing; "Pick one for me" on the Mail page (`disenchanterGuess`, on
  unless unticked, never rename it) turns that off, and then it is nil.
  `GetDisenchanter` returns the name and `true` when it was picked; the box
  shows the pick where "Character name" sits. A typed name always wins.
  `GetDisenchantDelivery` uses the same rule, so the two never disagree.
- `need`: what this character's own queued crafts use from its bags (use,
  less what it makes, less its bank), as `QueueMail:GetDeliveries` keeps back.
  A tool in the bags those crafts use counts as 1 (2026-12-29).
- `mailTo`, `mailCount`: the alt `GetDeliveries` would send the most of it
  to, full name, and how many. Since 2026-11-07 it can be a linked
  account's character (Share Craft Queue ticked on both accounts, same
  realm by `RealmKey` and side), and `Jobs()` can give the character
  playing a mail step to one. Never a craft, pickup or Log out step for a
  linked character; `FillMail` already takes its full name.
- `bought`: how many the account bought on the auction house to
  disenchant (`DisenchantBuys:Count`), nil for none.
- `forEnchanting` (the owner asked 2026-10-13): a green the character
  playing can disenchant, not crafted (`RecipeBook:IsCrafted`), whose
  likely material (chance at least `Butler.LIKELY_OUTCOME`, 0.15) its own
  Enchanting still lacks for the crafts that give a point every time:
  `{ recipe, material, materialName, short, yield }`. The orange recipes
  it knows (the profession window's reading at this skill, else up to the
  book's `yellow`) are taken cheapest first, each for the points the ones
  before do not reach, and what it owns (bags, bank, mailbox) comes off,
  so it stops once there is enough. Kept in the lookup. Butler then says
  Disenchant. Tested in `tools/test_butlerenchanting.lua`.
- `youDisenchant` (the owner asked 2026-10-14): true when the character
  playing is the disenchanter (`QueueMail:IsDisenchanterPlaying`: the name
  typed on the Mail page, else, with the box empty and "Pick one for me"
  on, this character when it has Enchanting and no character it can mail
  has more), nil otherwise; kept in the lookup. `crafted`: true for a
  green some recipe makes, asked only then. Butler's "Disenchant greens
  here" (off unless ticked) reads both. Tested in
  `tools/test_butlerenchanting.lua` and `tools/test_disenchantmail.lua`.

Bought to disenchant (the owner asked 2026-10-11): `Logic/DisenchantBuys.lua`
marks an auction house buy that follows a search sent from the
Disenchanting tab (`Intend`, then `OnBought` from `AHBuys:Confirm`, within
15 minutes). Marks are account wide, by item and count, in
`boughtToDisenchant[itemID] = { count, at }` (never rename it), so mailing
or banking keeps them; they only shrink on a disenchant
(`DisenchantLog:Record` calls `Used`) or when the account holds fewer
(`Settle`: every character's bags, bank and mail, mail on its way, auction
buys in the mail; once per burst of bag events, never while the mailbox is
open). The tab's bags list puts them first, tagged, and picks them first
for its Disenchant button; a right-click there marks or unmarks. Butler's
menu calls, inside a pcall:

```lua
_G.BlackthornesTS.Butler:SetBoughtToDisenchant(itemID, on, count)  -- true, or false and why
```

Butler asks once per bag item, a hundred in a burst, so the queue plan,
the deliveries and the characters' Enchanting are read once into a lookup,
kept until `Queue.version` (moved by `Queue:Notify`) or
`Inventory.changes` moves, or two seconds pass, and built again only on
the next question. Keep the call and the fields stable; if one has to
change, change Butler's `Logic/Sisters.lua` in the same breath.

Butler's All characters list (a player asked, the owner agreeing
2026-10-10) asks once each time that list is built, never per item:

```lua
_G.BlackthornesTS.Butler:Holdings()   -- a list, or nil; never raises; reads only
```

One entry per character on record, in `Recipes:GetCharacters`' order (the
character playing first): `key`, `name`, `short`, `realm`, `faction`,
`isCurrent`, `playing` (the character playing under any of its records,
`Characters:IsPlaying`; added 2026-10-11, never mail it), `linked` (the
character it came through, for another account of the owner's), and `bags`, `bank`, `mail` as fresh `{ [itemID] = count }`
copies with `bagsAt`, `bankAt`, `mailAt` (`time()`, nil when never read),
and `gold`, `goldAt` (copper as last seen with the bags' snapshot, live for
the character playing; nil when never recorded; added 2026-10-11 for
Butler's gold top-ups).
The playing character's bags are live (`Inventory:GetBagCounts`), the rest
the saved snapshots (`inventory`, `bank`, `mail` on its record). Keep it
stable too; Butler's `Logic/Everyone.lua` reads it.
Since 2026-11-26 (Butler's search that knows words) each entry also has
`auctions`, a fresh `{ [itemID] = count }` of what the character has up at
this realm's auction houses (`Auctions:GetListings`, listings not yet
ended), and `auctionsAt`, when that was last read (nil when never).
Butler counts them as "on auction" in All Characters. Tested in
`tools/test_butler.lua`.

Mail running out (the owner said build it from a mockup, 2026-11-09, for
Butler's "Mail Running Out"): each inbox read (`Mail:Read`) saves
`record.mailExpiry = { count, soonest, soon, returns, gone }` on the
character's record (never rename it; `Mail.Expiry`): how many mails the
box showed, the soonest `daysLeft` of any, how many run out within
`Mail.SOON_DAYS` (3) and of those how many go back to the sender
(`Mail.GoesBack`: the game's `InboxItemCanDelete` when it has one, else a
player's mail with money or items not sent back once already) or are
gone for good. `Holdings()` entries carry them as `mailCount`,
`mailSoonest`, `mailSoonCount`, `mailReturns` and `mailGone` (nil until
read this way), as of `mailAt`; Butler counts the days since. Tested in
`tools/test_mailrunsout.lua` and `tools/test_butler.lua`.
If they change, change Butler's `Logic/MailRunsOut.lua` too.

Clear Items and stale alts (a player's report, the owner said build it
from a mockup, 2026-11-10: Butler's jobs mailed items long gone and gold
already collected). Each inbox read saves `record.mailMoney` (copper the
box held), and `Holdings()` entries carry `mailMoney` and `clearedAt`, so
Butler's gold notes can tell gold was picked up. The Characters tab has
**Clear Items** left of Forget character (armed, "Confirm", never the
character playing): `Recipes:ClearItems(key)` (`Recipes.CLEARED_FIELDS`)
forgets that character's saved bags, bank, mail and gold, keeps
`seenAt`, sets `clearedAt`; nothing else on the record changes. Butler's
own menu calls `Butler:ClearHoldings(key or full name)` (true and the full
name, or false and "playing", "unknown" or "error"). The job holder skips
an alt whose bags are older than `Butler.STALE_DAYS` (30;
`Butler.Stale`). Tested in `tools/test_clearitems.lua` and
`tools/test_butler.lua`.

At a mailbox and the bank (the owner said start, 2026-10-11), Butler's
`Logic/Errands.lua` calls two more, inside a pcall:

```lua
_G.BlackthornesTS.Butler:FillMail(name, items, money)  -- true, or false and why; never raises
_G.BlackthornesTS.Butler:FromBank()             -- { [itemID] = count }, or nil; reads only
```

`FillMail` fills the Send Mail page through `QueueMail:Fill` for one of
the player's characters (`name` as Advise gave it, resolved with
`QueueMail:FindCharacter` and `MailName`; `items` a list of `{ itemID,
count, link }`, where a link (since 2026-11-28) sends only that version
of the item, through `QueueMail.OnlyLink`, the same as Butler's
MailFill; subject "From Blackthornes Butler"; `money`, optional copper,
goes in the gold boxes through `QueueMail.PutMoney`, gold alone being a
mail of its own, never with COD ticked and never more than the purse less
postage); the player presses Send and
QueueMail's own SendMail hook writes down what went. What did not fit
or could not be split goes in chat (`Butler.FillDone`), since Butler's
window covers the mail panel that says it; a split goes in the stack's own
bag first, then an ordinary bag, then a profession bag made for the item
(2026-10-13, herbs in a herb bag were left out). It never fills a mail
to the character playing, under any record of it (`QueueMail:IsPlaying`:
its key, a record carrying its GUID, or the old name-realm record left
beside the GUID one; a player found Butler filling one, 2026-10-11), and
answers false and "that's the character you're on"; filled, its third
return is the full name it went to, for Butler's chat line. Deliveries,
the enchanter and `FindCharacter` leave those records out too. `FromBank` is what
the playing character's own queued crafts use, less what it makes and
carries, no more than its bank holds, plus the `bank` count of its Jobs
mail for another character's craft (so Butler opens at the bank and
takes it out; 2026-10-11). Keep both stable too.

A craft step for the character playing also carries `slots` (the bag slots
making it frees, `Crafting:SlotsFreed`; nil with "Craft what frees bag space
first" off), which Butler's `Jobs.Order` sorts its plain crafts by (the
owner, 2026-10-15). Keep it stable.

Butler's step list for jobs on other characters (2026-10-11: craft on
another character, then send it back) calls
two more, inside a pcall:

```lua
_G.BlackthornesTS.Butler:Jobs()            -- a list, or nil; never raises; reads only
_G.BlackthornesTS.Butler:Craft(recipeID)   -- true and "crafting" or "opened", or false and why
_G.BlackthornesTS.Butler:Profession(recipeID)  -- { name, spell, open }, or nil
```

`Jobs` is one entry per character with something to do in the queue (the
character playing first, then by name; only characters it can mail, never
`linkedFrom`): `key`, `name` (full), `isCurrent`, `steps`. A step is a
craft (`kind = "craft"`, `recipeID`, `itemID`, `name`, `count` made,
`crafts`, `forNames` in full, `ready`, `missing = { { itemID, count } }`
from `Queue:HeldBy`) or a mail (`kind = "mail"`, `to` in full, `items`,
`crafts`): the playing character's `QueueMail:GetDeliveries`, the others'
`QueueMail:GetOwedBy(key)` (made for someone, not yet mailed). A craft
held up for materials another character carries or banks names it as
that missing item's `from`, and that character gets a mail step to the
crafter first (`forCraft = true`), so Butler can send the player there
before the craft (the owner, 2026-10-11: a sub-craft whose materials are
on hand goes to the top). The character playing counts too, read live,
its item's `bank` saying how many to take out of the bank first, and the
same item in its deliveries joins that mail rather than making a second
(a player logged in on the holder and the mail step was gone,
2026-10-11). An old name-realm record of the
crafter (`SameCharacter`) counts as the crafter's own. Each missing
material carries `vendor`, the copper for one when a vendor sells it
(`Vendor:GetUnitPrice`), so Butler lists it under Buy from a vendor and
the rest under Buy or gather (the owner, 2026-10-13). Records of one
character (its GUID one and an old name-realm one) are one entry, named
by the GUID record, and no step mails a character to itself under any
of its records (a player was told to log out for the character they were
on, 2026-10-11). `Craft`
runs the playing character's queued craft of that recipe from Butler's
click: `Crafting:Start` when the profession window shows it, else
`Queue:ShowQueue()` so the Open button opens the profession. Mail
waiting for a character (the owner, 2026-10-13) is a `pickup` step put first on its line (`items`,
`forCraft`): materials its crafts count on (`Queue:HeldBy`) that are not in
its bags or bank, so sit in its mailbox or are on their way, and anything
else mailed to it and not yet seen arrive (`QueueMail:InFlightItems`).
`Profession` (2026-10-15) names the profession a recipe is made in and the
spell that opens its window (`ProfessionOpener:ProfessionFor`), with `open`
while the window shows the recipe, so Butler's Craft button can open the
profession through a secure button of its own and craft on the next click.
Tested in `tools/test_butlerjobs.lua`. Keep all three stable; Butler's
`Logic/Jobs.lua` reads them.

Butler takes over the mailbox (the owner picked it, 2026-10-11): its
window comes up at every mailbox, and while it is up there it calls

```lua
_G.BlackthornesTS.Butler:Mailbox(covered)   -- true: the mail panel steps aside; false: it comes back
```

`UI/QueueMailPanel.lua` stays hidden while `coveredByButler` is set
(cleared on `MAIL_CLOSED`), so closing Butler's window brings it back.
Butler's Always mail list names characters from `Holdings()` (same realm
and faction). Keep `Mailbox` stable; Butler's `Logic/Errands.lua` calls it.

Butler's gold goals (the owner said build it, 2026-10-13) ask what the
trainers' recipes the character playing could learn now would cost:

```lua
_G.BlackthornesTS.Butler:LearnCost()   -- { [Classic skill line] = { skill, count, cost, recipes } }, or nil
```

`recipes` (2026-10-22, a player asked which recipe it meant) is `{ {
recipeID, name, cost } }`, cheapest first; Butler names them on the goal's
hover and a click calls `LearnNext:ShowTheWayFor(recipeID)`.

Recipes with a trainer's price in the book, reached by the skill, not
learned and not grey (`LearnNext.Tier`), by profession; a profession
whose recipes were never read is left out. Kept 30 s, or until the
character's `recipesCachedAt` moves. Tested in `tools/test_learnnext.lua`.
Keep it stable; Butler's `Logic/GoldGoals.lua` reads it.

Butler's Buy from a vendor row (the owner asked 2026-10-14 for the Buy
materials button in Butler too) has the same button, calling, inside a
pcall:

```lua
_G.BlackthornesTS.Butler:VendorOffer()     -- { count, cost, items, cheaperElsewhere, buying }, or nil
_G.BlackthornesTS.Butler:BuyFromVendor()   -- true, or false and why; never raises
```

`VendorOffer` is `Vendor:GetNeeded`'s answer (nil while no vendor is open
or its list is not read), `BuyFromVendor` the button's own click
(`Vendor:BuyNeeded`, then `UI:UpdateMerchantButton`). Tested in
`tools/test_butlervendor.lua`. Keep both stable; Butler's `Logic/Jobs.lua`
reads them. From 2026-10-18 the Buy materials button over the vendor
window hid while Butler was loaded with `openAtVendor` on, trusting Butler's
Buy row; but that row is out of sight when Butler's window is shut, folded
or on All Characters, and players lost Buy. Since 2026-11-21 (the owner
said yes) the button stays at `MerchantFrame`'s top right
whether Butler is loaded or not; with Butler loaded (`UI.ButlerLoaded`) it
only hides when this vendor has nothing the queue needs, instead of the
grey "Nothing needed here". Butler's own bar shows a "Buy %d" button at
the vendor too, through the same two calls. When the button comes or goes
it places Sell marked again (`SellMarked:Update`). `UI.ButlerBuysHere`
stays for the Wishlist card. Tested in `tools/test_merchantbutton.lua`.

Butler's tooltip line "Vendors sell it for 25c" (a player asked, the
owner said build it, 2026-10-22) asks what a vendor charges for one,
inside a pcall, read only:

```lua
_G.BlackthornesTS.Butler:VendorPrice(itemID)   -- copper, or nil
```

`Vendor:GetUnitPrice`'s answer (a price seen at a merchant, else
`Data/VendorPrices.lua`); nil for anything no vendor is known to sell.
Tested in `tools/test_butlervendor.lua`. Keep it stable; Butler's
`Logic/VendorPrices.lua` reads it.

Butler's "For your quests" line (a player asked 2026-10-14, the owner said
build it: buy what open quests need) has a Search button at the auction
house, calling, inside a pcall:

```lua
_G.BlackthornesTS.Butler:SearchAuctions(items)   -- { { itemID, count } }: true and "all" or "one", or false and why
```

Several items go in one `ShoppingLists:SearchMany` ("all"); where the game
takes one a search, the first goes through `UI:SearchAuctionHouse` with its
count for the buy box ("one"), and Butler sends the rest on the next click.
Tested in `tools/test_butlersearch.lua`. Keep it stable; Butler's
`Logic/Quests.lua` calls it.

Butler's bank alt (a player asked, the owner said build it, 2026-10-14)
can take everything on one of the player's shopping lists, so it reads
them, inside a pcall:

```lua
_G.BlackthornesTS.Butler:Lists()   -- { { name, id, items = { [itemID] = want } } }, ShoppingLists.version; or nil
```

`id` (2026-10-19) is the list's stable id (see "List rules"); Butler's
Lists page keeps its own Mail To and Keep Here for a list by it.

The player's own lists only (`ShoppingLists:Readable`), never the craft
queue's, fresh tables each time; nothing is written. Tested in
`tools/test_butlerlists.lua`. Keep it stable; Butler's `Logic/BankAlt.lua`
reads it.

Butler's "Cheapest Skill-Up" line in Jobs (a player asked, the owner said
build it, 2026-10-19; off unless ticked in Butler) shows the Level Up
tab's top pick for each profession, inside a pcall:

```lua
_G.BlackthornesTS.Butler:NextSkillUp()      -- { { profession, skill, max, recipeID, itemID, name, tier, cost, queued, toBuy } }, or nil
_G.BlackthornesTS.Butler:QueueSkillUp(id)   -- one in the queue: true, or false and why
```

The first row of each profession in `LevelUp:GetRanked`'s order that is a
sure or likely point with a priced cost (`cost` is REAL COST, below 0 when
the craft pays). A profession at its max for now (2026-10-20, the owner:
Butler names the next trainer) comes as `{ profession, english, skill, max,
capped = true }` with no recipe, from the rows and from the saved read
(`Recipes:GetLearnedProfessions`); an older Butler skips it. Kept 30 s, or
until the queue, bags, a scan, the recipes, the purse or "Can afford"
move. `toBuy` (2026-10-22) is copper to buy what the bags and bank lack
(`LevelUp.ToBuy`), and Butler shows the same red note when it is more
than the purse; with "Can afford" ticked the pick skips crafts the purse
can't cover. Tested in `tools/test_butlerskillup.lua` and
`tools/test_canafford.lua`. Keep both stable; Butler's `Logic/Jobs.lua`
reads them.

Butler's "Keep Level Up Materials:" on its Keep page (a player asked, the
owner said build it, 2026-11-17; off unless ticked in Butler) keeps what
the Level Up list still needs, inside a pcall:

```lua
_G.BlackthornesTS.Butler:LevelUpMaterials()   -- { [itemID] = profession name }, or nil
```

Every material of a recipe the character playing knows (not a dropped
profession) while the craft is orange or yellow (`optimal` or `medium`,
the same tiers as `NextSkillUp`), Cooking and First Aid too (their names
from the Professions book, through `ProfessionOf`). Read straight from
`Recipes:GetAll` and `SkillUp:GetForRecipe`, not `LevelUp:GetRanked`, so
no prices are worked out and it stays cheap. An item two professions use
names the first by name. Kept 60 s or until the recipes are read again; a
fresh table each time. Tested in `tools/test_butlerlevelupmats.lua`. Keep
it stable; Butler's `Logic/Sisters.lua` reads it.

Butler's recipe wishlist row (the owner said build it, 2026-11-17, from
a mockup with the words he approved) reads the starred recipes the open
vendor or trainer teaches, inside a pcall, read only:

```lua
_G.BlackthornesTS.Butler:WishlistHere()
  -- { { recipeID, name, itemID, price, needs, short, kind = "vendor" or "trainer", index } }, or nil
```

nil with "Recipe Wishlist:" off or nothing open; an empty list when the
window teaches nothing starred. `itemID` is the recipe item (vendor only),
`price` copper for one, `needs` the skill it asks for, `short` that skill
when the character playing is short of it, `index` its place in the
vendor's or trainer's list now (nil for a trainer line it can't teach yet).
Butler adds a "Buy a recipe on your wishlist" or "Learn a recipe on your
wishlist" row per recipe and buys (`BuyMerchantItem(index, 1)`) or trains
(`BuyTrainerService(index)`) by index itself, one a click; it never changes
the wishlist. While `_G.BlackthornesButler.Wishlist` exists and Butler's
window comes up at the vendor (`UI.ButlerBuysHere`), Tradeskills' own card
under the window stays hidden (`WishlistCard.ButlerShows`), so an older
Butler leaves the card showing. Tested in `tools/test_wishlist.lua`. Keep
it stable; Butler's `Logic/Wishlist.lua` reads it.

Butler's Set Up Butler card (the owner said build it, 2026-11-26, from
a mockup) reads and types the disenchanter on the Mail page, inside a
pcall:

```lua
_G.BlackthornesTS.Butler:Disenchanter()        -- the typed name, trimmed, or nil
_G.BlackthornesTS.Butler:SetDisenchanter(name) -- true, or false
```

`Disenchanter` is only what is typed in the box (`disenchanterName`),
never the one "Pick One for Me:" picks; the card shows only while the box
is empty. `SetDisenchanter` writes the box as the Mail page does and
redraws the mail panel; nil or "" empties it; the character playing
(`QueueMail:IsPlayingName`) is refused and nothing is written. Tested in
`tools/test_butlerdisenchanter.lua`. Keep both stable; Butler's
`UI/QuickSetup.lua` calls them.

Butler's "Craft When It Pays More" (a player asked, the owner said build
it, 2026-10-19; off unless ticked in Butler) asks, only while it is on,
inside a pcall:

```lua
_G.BlackthornesTS.Butler:CraftFor(item, carried)
  -- { recipeID, name, itemID (what it makes), per, crafts, perItem, needs = { { itemID, count } },
  --   others = { { itemID, count } } }, or nil
_G.BlackthornesTS.Butler:QueueCraft(recipeID, crafts)   -- Queue:Ensure; true, or false and why
```

Only recipes the character playing knows (not a dropped profession) that
use the item. Each is valued by `Profit:Analyse` "best" after the cut and
deposit (a slow auction at `Butler.SLOW`, a derived or uncontested price
never), less the other materials (`Cost:GetCraftCost`, owned at their
worth); `perItem` is that over how many one craft uses. `needs` is what
the bags lack for those crafts; `others` (2026-11-14, for Butler's "Craft
Details:" tooltip, the owner said build it) is every other material they
use, carried or not, so Butler can say "With Tin Bar." Kept in the
lookup. Tested in `tools/test_butlercraft.lua`. Keep both stable; Butler's
`Logic/Sisters.lua` reads them.

Crafts ignored on the Profit tab (`Profit:IsIgnored`) are left out of
`CraftFor` (a player's report, 2026-12-04: Butler still said to make an
ignored craft): the next best craft answers, or nil, so Butler sells the
item. Asked on every call, never kept in the lookup. `Profit:SetIgnored`
calls Butler's `Verdicts:Changed()` (in a pcall) so its rows follow at
once. Tested in `tools/test_butlercraft.lua` and `tools/test_ignorecrafts.lua`.


### Who can make it (Butler's restock list, 2026-11-26)

`Butler:MakersOf(itemID)` answers Butler's restock list: the recipe on
this account that makes the item and is known by the most characters,
`{ recipeID, name, per, makers = { { key, name, short, playing } } }`, or
nil. Linked characters (another account) and dropped professions are left
out. Read only, inside a pcall, never raises. Butler shows "NAME can make
them." and a Queue button that calls `QueueCraft`. Tested in
`tools/test_butlercraft.lua`.

## Mats and recipes to alts (2026-11-27)

A player asked, the owner said build it (2026-11-27, from a mockup whose
words he approved). Two Butler boxes, both off unless ticked in Butler,
read two calls here (`Logic/Butler.lua`, worked out in
`Logic/AltLevelUp.lua`):

- `Butler:AltLevelUp()` for "Send Level Up Materials to Alts:":
  `{ [itemID] = { to, count, profession } }`. For each alt the one playing
  can mail (`Characters:CanMail`, never itself, never `linkedFrom`, each
  once by `Characters:Same`; nobody with no GUID for the one playing), each
  profession under 300 gets a Road to 300 (`RoadPlan:Plan`) from only the
  recipes it knows (`RoadPlan:KnownCandidates`, `RoadPlan.LineFor`, no
  places to learn, no cooldown crafts). What the steps still want less its
  bags, bank, mail and `QueueMail:InFlight` is the count; an item two alts
  need goes to the one needing most. Kept by a key (the alts' saved
  times, sent mail, scans, Pick By, skips, the queue), priced
  `AltLevelUp.BUDGET` recipes a frame; nil while the first answer is
  worked out, then `_G.BlackthornesButler.Verdicts:Changed()` (pcall)
  when a new answer differs.
- `Butler:RecipeFor(itemID)` for "Mail Recipes to Who Can Learn Them:":
  `{ to, profession, skill, has, now }` for a recipe item nobody on the
  account knows, that the one playing can't learn now, and that the alt
  doesn't already hold; the alt is `AltLevelUp:CanLearn`'s first (can
  learn now first, then higher skill).
- `Butler:LearnerFor(itemID, leaveOut)` for Butler's "Recipes You Can
  Learn:" (always on, 2026-12-05: a 225 tailor was told to sell a 250
  Tailoring recipe): `{ me = true, ... }` when the one playing has the
  profession and doesn't know it (`AltLevelUp:PlayingCouldLearn`, any
  skill, right specialty), else `{ to, ... }` for `CanLearn`'s first alt
  that holds no copy; both with profession, skill, has, now. Butler keeps it.
- The recipe tooltip's "Can Learn:" line (`RecipeBook:CanLearnText`):
  "%s (%s %d)" or "%s at %s %d (has %d)", with the recipe lines.
- The Sell list holds the alt's count (`SisterKeeps.AltHold`) while
  Butler's `Verdicts:AltLevelUpOn()` or `AltRecipesOn()` says so, the
  rest still sells; held whether or not "Keep What Other Addons Need" is
  ticked, as Butler's own lists are.

Both calls take an optional `leaveOut` (`{ [key] = true }`, since
2026-11-27): the alts the player unticked under Butler's "Characters That
Get Them:" (`Verdicts:AltsLeftOut()`, which the Sell list reads too). The
roads are kept per alt and profession, so leaving one out only picks the
next alt again. `Butler:Holdings()` entries carry `professions` (`{ { name,
skill } }`) for that list's rows.

Nothing new is saved. Tested in `tools/test_altlevelup.lua`,
`tools/test_recipebook.lua` and `tools/test_sisterkeeps.lua`.

## Gear held for an alt (2026-12-23)

Butler's "Mail Upgrades Within:" keeps an upgrade until the alt is close to
its level. `SisterKeeps:Work` asks `Verdicts:HeldForAlt(itemID, bag, slot)`
(inside the usual pcall, once per item, kept with the other answers) and
holds that many back from the Sell list, List All and List Next, with
Butler's own words, whether or not "Keep What Other Addons Need" is
ticked. An item that comes in versions ("of the Bear") holds every copy.
Blackthornes UI's auction house lists through the same path. Tested in
`tools/test_sisterkeeps.lua`.

## What Butler keeps, slot by slot (2026-12-29)

Sell Marked and Disenchant Next ask `Verdicts:KeepsCopy(itemID, bag, slot)`
(`SisterKeeps:KeepsCopy`, inside the usual pcall) for each copy they could
use, and leave every copy it says true for: any kind of keep, also one Butler
adds later. An older Butler has no such call; then `Verdicts:KeptForNow`,
`Learning:Get` with `Verdicts:RuleOn("buyback")`, and `Verdicts:InSet` answer
for Keep For Now, a buyback and equipment sets. Tested in
`tools/test_queueactions.lua`.

Equipment can keep game gear sets of its own ("BT - Fury", 2026-12-30).
`SisterKeeps.SetCopiesInBags` asks `_G.BlackthornesEquipment.GearSets:LetsGo(setID,
itemID)`, inside the usual pcall: true means the set is Equipment's and a
better piece has taken the item's place, so that set keeps no copy. Keep the
name stable; Butler asks it too. Tested in `tools/test_sisterkeeps.lua`.

## Common gear Butler sells to a vendor (2026-12-23)

With Butler's "Sell Common Gear Drops:" on, common gear the player looted
goes under Sell there. `SisterKeeps:Work` asks
`Verdicts:DropsToVendor(itemID, bag, slot)` (inside the usual pcall, once per
item, kept with the other answers) and holds that many copies back from the
Sell list, List All and List Next, as "Sell to a vendor", whether or not
"Keep What Other Addons Need" is ticked. The number counts the copies in an
equipment set and the ones Butler keeps or holds for an alt besides,
whichever slot is asked about, so the biggest hold wins and they are never
added up. A copy listed at auction leaves Butler's drops counted. A click
on a held row still lists it. Blackthornes UI's auction house lists through
the same path. Tested in `tools/test_sisterkeeps.lua`.

## Butler Says Wait on the auction house drawer

The owner said build it from a mockup (2026-11-14). Butler folds an item
away as Wait for a Better Price when today's price is well under its usual
one, or when it costs more to make than it sells for. The drawer
(`UI/PostPanel.lua`) shows the same: `Posting:GetPostable` puts
`line.butlerWait` (`{ short, reason, cost, now, usual }`) on a bag copy
Butler says waits, read through `SisterKeeps:ButlerWait(itemID, held)`,
which calls, inside a pcall, read only,
`_G.BlackthornesButler.Verdicts:Waiting(itemID, bag, slot)`. The row reads
"Butler Says Wait" and its button Sell Anyway
(`SisterKeeps:SellAnyway(itemID)`, calling Butler's `Verdicts:SellAnyway`,
which lasts until the auction house closes). List Next and the summary
pass waiting rows over. "Show Waiting" (`postShowWaiting`, account wide, on
unless unticked, never rename it), "Waiting: N" and Sell All Waiting sit in
a strip under the summary, shown only while something waits. Without
Butler nothing waits. Tested in `tools/test_butlerwait.lua`. If Butler
changes those calls, change `Logic/SisterKeeps.lua` too.

Butler also reads `_G.BlackthornesTS.Prices.changes` (with rawget, no
call) and judges again when it moves, so its Wait prices follow a new
scan (Butler's `Verdicts:PricesMoved`, 2026-11-25). Keep `Prices.changes`
a number that grows with every price written; never rename it.

## Keep Kept Items Out of Crafts (2026-11-30)

The owner asked for it, off by default: while it's on, this character's own
crafts leave its keep alone ("Keep on This Character", Tradeskills' or
Butler's, the bigger), as mail to another character already does.
`KeepHere:ForCrafts` asks `KeepHere:Spare` then (the bank's keep first, then
the bags). Every craft count goes through `ForCrafts`: the shopping list
(`Queue`), `Butler:FromBank` (so Butler's Take from bank follows) and
`Butler:CraftFor`. Off, 2026-11-29's rule stands: a keep only stops an item
leaving.

One switch in both addons (Queue page here, the Keep page in Butler). Each
saves `keepOutOfCrafts` and `keepOutOfCraftsAt` in its account save (never
rename) and reads the other's, the newest winning:

```lua
_G.BlackthornesTS.KeepHere:OutOfCraftsSaved()      -- on, when set (0 for never)
_G.BlackthornesButler.KeepHere:OutOfCraftsSaved()  -- the same, Butler's
```

Tested in `tools/test_keepbanked.lua` (Tradeskills) and Butler's
`tools/test_keepoutofcrafts.lua`.

## Keep Counts the Bank (2026-12-22)

The owner said yes, on by default: what this character's bank holds comes
off its Keep on This Character number, so with 10 banked a keep of 10 holds
none in the bags. The Sell list's hold asks `KeepHere:InBags` (the number
less `KeepHere:Banked`, the bank as last walked; never seen counts as
empty; Keep All is never less). Butler's `KeepHere:Effective` has the bank
off it already and answers nil when the bank holds it all, so `Count` is
only asked of a Butler with no `Effective`. The hold asks Butler's
`KeepHere:InBag(itemID, bag, slot)` first: the same for one bag slot (0 for
none, nil when it can't be read), but the whole number for copies Butler
would only bank, which Butler keeps in the bags. The row still says the whole
number. Mail to another character is unchanged: `Kept` and `Spare` weigh
bags and bank against the whole number. `KeepHere:Count` stays the
player's own number in both addons.

One switch in both addons (Queue page here, the Keep page in Butler). Each
saves `keepCountsBank` (nil reads as on) and `keepCountsBankAt` in its
account save (never rename) and reads the other's, the newest winning:

```lua
_G.BlackthornesTS.KeepHere:CountsBankSaved()      -- on, when set (0 for never)
_G.BlackthornesButler.KeepHere:CountsBankSaved()  -- the same, Butler's
```

Tested in `tools/test_sisterkeeps.lua`, `tools/test_setdefault.lua` and
Butler's `tools/test_keepbank.lua`.

## Clear a job at its source (2026-12-03)

A player could not clear a Butler job with a right-click. The owner
approved a mockup: new top rows in Butler's job menu, armed red "Confirm"
on the first click. Butler calls, each inside a pcall, each answering true
and a name for the chat line, or false and why ("unknown", "nothing",
"error"):

- `Butler:Unqueue(recipeID, crafter)` (Take Off Queue): `Queue:Unqueue`
  takes off that character's craft queued by hand. A sub-craft would come
  back on the next rebuild, so the crafts it is made for go instead, and
  the names returned are theirs.
- `Butler:ForgetOwed(fromKey, toKey, items)` (Forget This Mail on a mail of
  finished crafts): `QueueMail:ForgetOwed` drops those items from
  `queueMail.owed`, every record of either character counted.
- `Butler:ForgetInFlight(toKey, items)` (Forget This Mail on a mailbox
  visit): `QueueMail:ForgetInFlight` drops those items from
  `queueMail.sent`.
- `Butler:ClearQueueFor(who)` (Clear Their Queue, key or full name):
  `Queue:ClearFor` takes off every craft queued by hand that the character
  makes or asked for, and `QueueMail:ForgetOwedBy` forgets what it owes.

Jobs steps carry the keys: craft `crafter`, mail `fromKey` and `toKey`,
pickup `toKey`. A pickup step is `inFlight` when some of it is noted as on
its way (mail already in the mailbox has no note for ForgetInFlight to
drop), and each job is `canClear` when ClearQueueFor would find a craft or
an owed mail (2026-12-04: Butler offers those two rows only then). The bug found on the way: what a character owed only went
down when a mail went out, so a craft made for someone and then sold, used,
traded or deleted was owed for good. `QueueMail:TrimOwed(changed)` holds
what the character playing owes to what it still owns (bags, bank and
mailbox), for the items a bag read moved; `Data/Inventory.lua` calls it
after each snapshot that read the bags. Tested in
`tools/test_butlerclearjob.lua`.

## What Blackthornes UI calls here (the Sell tab's price graph, 2026-12-10)

Blackthornes UI (its own repo, the sixth addon) reads Tradeskills through
its `Read/Tradeskills.lua`, every call inside a pcall. Most of what it
reads (the drawer's Sell rows, Posting, AHQueue, the scan) is listed at the
top of that file. For the price graph under Total on its auction house's
Sell tab (the owner said build it, 2026-12-10) it calls:

- `PriceGraph:Window(itemID, seconds, now, link)` (UI/PriceGraph.lua):
  the points to draw over the last `seconds`, up to thirty days
  (`PriceGraph.MAX_SECONDS`). Returns a new table: `points` ({ t, p,
  market } oldest first, hourly for a kept item with the daily prices
  before them, else the daily prices and the last scans, as
  `PriceGraph.SeriesFor` gives), `kind` ("hourly", "market" or nil),
  `tracked`, `prices` (how many prices the span holds: 1 means "one price
  so far"), `listed` ({ t, q } by hour, hourly only), `seconds`, `now`. A
  random suffix in `link` draws that suffix's own prices.
- Words through `L`: "7 Day", "14 Day", the short day names ("Mon" to
  "Sun"), "One price so far. Scan again later to draw the line." and the
  "No scans in the last 7 days/14 days..." lines.

Keep `Window` and its fields stable; a change goes to both repos. It needs
the daily prices kept thirty days (`Prices.TREND_KEEP`, see "A lighter
save" in Docs/claude-notes.md).

A list's search (2026-12-13): Blackthornes UI wraps
`ShoppingLists:SearchMany` to hear which search is the player's, and takes
that search as its own for its `AuctionSearch.LIST_CLAIM_WAIT` (35 s), a
little over `ShoppingLists.SEARCH_WAIT` (30 s, how long the search may wait
its turn here). Change both together. A search sent again
(`ShoppingLists:SendAgain`) goes through `SearchMany`, so they hear it
again; keep it that way.

Upgrades Only (2026-12-17): the Buy tab's Filter menu in Blackthornes UI
has an "Upgrades Only" switch while Equipment is loaded. For a random suffix
row it asks Equipment about that suffix's own copy, with the link
`Prices.SuffixLink(itemID, suffix)` builds (Data/Prices.lua; a plain
function called with a dot, not a method). Nil while no bonus is known for
that suffix: they leave the row out until the next search results come.
Keep the name, the `(itemID, suffix)` shape and the string it returns;
a change goes to both repos.

Snipe's random suffixes (2026-12-28): the Snipe tab in Blackthornes UI reads
a find's `suffix`, `Prices.SuffixName(itemID, suffix)` for its row and
`Snipe.LinkOf(find)` for its hover (plain functions, called with a dot).
Keep the names and shapes; a change goes to both repos.

The mouse wheel (2026-12-11, the owner picked it): with "Mouse Wheel" on,
Blackthornes UI's Sell tab posts the item picked in its own form with a
turn. Tradeskills still holds the wheel there (the drawer stays on its Sell
view behind theirs), so they put a wrapper, once, around
`AuctionWheel:Turn(up)` (`TS:WheelFirst` in their Read/Tradeskills.lua):
their check is asked first, and when it answers true the turn is theirs and
`Turn` does nothing more; false or an error runs ours as always. Both wheel
buttons must keep calling `AuctionWheel:Turn` through the module table
(`AuctionWheel:List()` and `:Cancel()` as now), and `Turn` keeps its
`(self, up)` shape. Renaming it only loses their picked-item post; the
wheel then lists the next stack, as before. They also read
`AuctionWheel.GAP`. Their faded drawer takes no turn of the wheel: their
UI/Veil.lua turns the wheel off on its pieces, and covers it again after
each `PostPanel:SetView`, since `AuctionWheel:PassLists(false)` turns the
lists' wheel back on.

The Sell form's bait guard (2026-12-21, the owner picked it): Blackthornes
UI's own Sell form uses Ready to Sell's checks on the price in its form. It
calls:

- `Prices:Summarise(listings, reference)` for its sixth value, the lone
  low listing's price (`IsLoneLow`), with `listings` built as the scanner
  builds a search's ({ unitPrice, quantity, isOwn }, a shared commodity
  level split in two) and `reference` from
  `Prices:GetScanValue(itemID, "market")`. Its Price Each passes over that
  listing.
- `Posting:GetPriceFloor(itemID, true)` (floor, why, kind: "vendor" is the
  one it reads), `Posting:FarUnderUsual(itemID, price, false)`,
  `Posting:PostsAnyway()` (no item) and the third value of
  `Posting:MarketAndLowest(itemID)` (the market copper). Under the vendor
  floor or far under, its Post asks first; a price typed there says how far
  under market it is.
- Words through `L`: "Far under its usual price", "A vendor pays more: %s
  each." and "Your own price, %d%% under market value.".

Keep these names, their arguments and the order of their values; a change
goes to both repos. A missing call only turns that check off there.

Since 2026-12-30 Sell has a row for each random suffix, so Blackthornes UI
also hands over the copy's link, as the last argument, to
`Posting:RowState`, `AskingFor`, `FarUnderUsual`, `GetPriceFloor`,
`MarketAndLowest`, `SetChosenPrice(itemID, price, link)`,
`SetChosenQuantity(itemID, quantity, link)`,
`ClearChosenQuantity(itemID, most, link)` and
`SaleTotal:NoteListed(itemID, quantity, unitPrice, link)`, as `opts.link` to
`Posting:Request`, and reads `Posting.RowKey(itemID, link)`.

## Calls between addons (moved from CLAUDE.md, 2026-12-17)

All read only, inside a pcall, no TOC dependency unless noted. If one changes, change the other repo in the same breath.

- **Farmer reads here:** `_G.BlackthornesTS.Prices:GetValue(itemID)` (copper or nil), `Prices:WatchScans(fn)`, `CraftOrFarm:ForMaterial(itemID)`.
- **Tradeskills reads Farmer:** `_G.BlackthornesFarmer` `Goals:Find/Set/Remove(name[, amount])`, `GoalsUI:Show()`, `Pace:ForItem(item)`, `DisenchantFarm:Best/DroppedBy/Show`, `Looted:Has(item)`, `Stats:KillsAndLoot(7)`, `Butler:Advise(itemID)`, `Value:Contents(name)`.
- **Tradeskills reads Equipment:** `Compare:IsUpgrade(item)`, `Enchants:ForRecipe(recipeID)`, `Butler:Advise(link, bag, slot)`. Equipment calls back `Upgrades:RedrawSoon()`, `Queue:Ensure/EnsureBuy/ForUpgrade/ShowQueue/TripFor` (TripFor since 2026-12-03), `LearnNext:WhereFor/ShowTheWayFor`, and reads `Recipes:GetAccountWide(true)`, `GetShortCharacterName`, `Config:GetCharacterKey()`, `Prices:GetValue`, `RecipeBook:GetSkill`, `Prices:OnSale()` and `Prices:WatchScans` (auction house upgrades, since 2026-11-26), and `Characters:InReach(key)` (crafted upgrades, since 2026-12-05).
- **Tradeskills reads Pets and Butler:** `_G.BlackthornesPets.Butler:Advise(itemID)`, `_G.BlackthornesButler.Verdicts:Choice/InSet`, `Verdicts:Waiting(itemID, bag, slot)` and `Verdicts:SellAnyway/SoldAnyway` (the drawer's Butler Says Wait, through `SisterKeeps:ButlerWait/SellAnyway`), `Quests:Reason`, `Verdicts:AltLevelUpOn/AltRecipesOn/AltsLeftOut` (Sell list holds), `Verdicts:HeldForAlt(itemID, bag, slot)` (gear kept until an alt is close to its level: count, why, name; Sell list holds, since 2026-12-23), `Verdicts:DropsToVendor(itemID, bag, slot)` (common gear Butler sells to a vendor: count, why; Sell list holds, since 2026-12-23), `Verdicts:KeepLevelUpOn()` and `KeepHere:Effective(itemID)` (Sell list holds, since 2026-11-30) and `Verdicts:Changed()` (told when the alts' needs move, since 2026-11-27, when the craft queue changes, since 2026-12-06, and when a Keep on Hand number changes, since 2026-12-08), and `Jobs:ForgetCharacter(guid)` (Forget Character, since 2026-12-15).
- **Butler reads here (`_G.BlackthornesTS.Butler`):** `Advise(item)`, `SetBoughtToDisenchant`, `FillMail(name, items, money)`, `FromBank()`, `Jobs()`, `Craft(recipeID)`, `Profession(recipeID)`, `Mailbox(covered)`, `Holdings()` (with `mailSoonest`, `mailSoonCount`, `mailReturns`, `mailGone`, `mailCount` since 2026-11-09, `auctions`, `auctionsAt` since 2026-11-26), `LearnCost()`, `VendorOffer()`, `BuyFromVendor()`, `VendorPrice(itemID)`, `SearchAuctions(items)`, `Lists()`, `NextSkillUp()`, `QueueSkillUp(id)`, `LevelUpMaterials()` (since 2026-11-17), `CraftFor(item, carried)` (with `others` since 2026-11-14), `QueueCraft(recipeID, crafts)`, `WishlistHere()` (since 2026-11-17), `Disenchanter()` and `SetDisenchanter(name)` (since 2026-11-26), `MakersOf(itemID)` (since 2026-11-26), `AltLevelUp(leaveOut)` and `RecipeFor(itemID, leaveOut)` (since 2026-11-27, `Logic/AltLevelUp.lua`; Holdings `professions` too); `LearnerFor(itemID, leaveOut)` (since 2026-12-05); `Unqueue(recipeID, crafter)`, `ForgetOwed(fromKey, toKey, items)`, `ForgetInFlight(toKey, items)` and `ClearQueueFor(who)` (the job menu's clear rows, since 2026-12-03; Jobs steps carry `crafter`, `fromKey`, `toKey`); also `_G.BlackthornesTS.KeepHere:Count(itemID)`, `KeepOnHand:Here(itemID)` and `KeepOnHand:KeptHere(itemID)` (since 2026-12-08), `KeepHere.IsAll(count)` and `KeepHere:OutOfCraftsSaved()` (Keep Kept Items Out of Crafts, since 2026-11-30; Tradeskills reads Butler's the same way).
- **Blackthornes UI reads here** (its auction house, `Read/Tradeskills.lua` there): the drawer's Sell rows, Posting, AHQueue and the scan (listed at the top of that file), and `PriceGraph:Window(itemID, seconds, now, link)` for its Sell tab's price graph (since 2026-12-10, needs `Prices.TREND_KEEP` 30). It also wraps `AuctionWheel:Turn(up)` once, so a turn on its Sell tab posts the item picked in its form (since 2026-12-11): keep `Turn` and its `(self, up)` shape. It wraps `ShoppingLists:SearchMany` too, and takes a list's search as its own for a little over `ShoppingLists.SEARCH_WAIT` (since 2026-12-13): change that wait in both repos. Its Buy tab's Upgrades Only switch reads `Prices.SuffixLink(itemID, suffix)` (a plain function, since 2026-12-17): keep its name and shape. Its Buy tab's percent of value reads `Util.UnitPriceFromStack(itemID, buyout, count)` (a plain function, since 2026-12-22): keep its name and shape. Its Value and its first Price Each for a random suffix read `Prices:GetLinkValue(link, which)`, the suffix in the link's old field (`item:ID:0:0:0:0:0:SUFFIX`), and its hovers call `Prices:LearnSuffix(link, suffix)` (both since 2026-12-28): keep their names and shapes. Its Sell form's bait guard reads `Prices:Summarise`, `Prices:GetScanValue`, `Posting:GetPriceFloor`, `Posting:FarUnderUsual`, `Posting:PostsAnyway` and `Posting:MarketAndLowest` (since 2026-12-21): keep their shapes and the order of their values. See "What Blackthornes UI calls here" in Docs/claude-notes-sisters.md.
- **Tradeskills reads the daily price list** (the Blackthornes Prices addon, since 2026-12-03, `Logic/DailyPrices.lua`): `_G.BlackthornesPrices:Get(itemID)` and `:Trends(itemID)` (week, month, soldPerDay, days, at), asked last in `Prices:GetValue` and filling the tooltip and the Sell row's last line. See "The daily price list" in Docs/claude-notes.md.
- **Public price API for other authors:** `_G.BlackthornesTS_API` (`version`, `GetPrice`, `GetPriceAge`); never rename or change.
- **Sharing:** `Core/Serialize.lua` and the wire in `Core/Comm.lua` are the same in Farmer (prefix `BTSshare` vs `BFRshare`); a fix to them belongs in both, and in Equipment's copies. See "Sharing code" in `Docs/change-checklist.md` for the parts that differ. The recipient name lists in `Logic/Contribute.lua` match Farmer's and Equipment's; change all three together.
- **Shared files** the same in all five Forever addons (a fix belongs in all): `Logic/Polestar.lua` (FILE_VERSION 2, the Blackthornes tab in Polestar; see "The Polestar tab (2026-12-05)" in Docs/claude-notes.md), `UI/SharedWindow.lua`, `UI/SharedMinimap.lua`, `UI/WhatsNew.lua`, `UI/About.lua`, `UI/HouseKit.lua`, `UI/TooltipShift.lua`, `UI/FoldWindow.lua`, `UI/OneSettings.lua` (FILE_VERSION 4, see "One Settings window (2026-12-04)" in Docs/claude-notes.md), `UI/BlizzardLook.lua`, `UI/SharedChoices.lua` (Mute All Sounds lives there: every sound goes through `ns.PlaySound` or `ns.PlaySoundFile` in `Core/Init.lua`, and `check_house_rules.py` flags one that does not; see "Mute All Sounds" in Docs/claude-notes.md), `Core/SisterNote.lua`, `Logic/Travel.lua`, `UI/GlassLook.lua` (FILE_VERSION 9, the glass look when Blackthornes UI is loaded; see "The glass look with Blackthornes UI (2026-12-10)" in Docs/claude-notes.md; this repo has its own `tools/test_glasslook.lua` on its own fake client). `UI/Veil.lua` is the same as Butler's and Equipment's (Enchant by the Sheet, since 2026-12-08).
- **Shelves and dock places** (`UI/SharedWindow.lua` FILE_VERSION 20, stays on screen, stays shut after a close on leaving, with the round button (`foldedWindows`, never rename) and the swap gem; nothing places the one window while it is dragged): floating pieces with no saved spot start on `SharedWindow.ShelfPlace`, and the craft pane and mail list become the one window's Crafting and Mail tabs. See "Shelves, dock places and the All Addons page" in Docs/claude-notes.md.