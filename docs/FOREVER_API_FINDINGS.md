# WoW: Forever beta — API findings

Captured from the live client by `/bts probe`, not from documentation.
Client `1.60.1` build `69913`, interface `16001`.

## Settled

| Question | Answer | Consequence |
|---|---|---|
| Do SavedVariables persist? | **No.** Written at logout, never handed back: `BlackthornesTSDB` and `BlackthornesTSCharDB` both read `nil` at `ADDON_LOADED`. The `loadCount = 3` that once said otherwise was counting the CVar store, inside one client process | Nothing survives on its own. See *Keeping data between sessions* below. |
| Auction house API | **Modern retail.** 85 functions in `C_AuctionHouse`; all 16 legacy globals absent | Single scanner path. No Classic fallback needed. |
| Commodities? | **Yes.** Linen Cloth, Copper Ore, Peacebloom, Coarse Stone, Silverleaf all `isCommodity = true` | Reagents are region-wide unit-priced pools. Unit price handling differs from per-stack items. |
| `ReplicateItems`? | **Present** | Full sweep is one request + a read loop, not hundreds of throttled pages. |
| Copper granularity | `SupportsCopperValues() = true` | Prices stay copper-exact; no silver rounding needed. |
| Profession API | **Modern.** 146 functions in `C_TradeSkillUI` | Schematic-based recipe model. |
| Reagent quality tiers? | **No.** `qualityTiersObserved = false`; every reagent slot has `reagentChoices = 1` | Cost engine stays flat — no quality-tier permutation logic. Significant simplification. |
| Does a recipe report how hard it is? | **Yes, on `GetRecipeInfo().relativeDifficulty` only.** 60 of 60 recipes read answered, out of 477 visible; `Enum.TradeskillRelativeDifficulty` is present and the values match it by name (`0` = Optimal, `3` = Trivial). `C_TradeSkillUI.GetRecipeDifficulty` is **absent**, and so is the classic `GetTradeSkillInfo` list | Skill-up marking works. Read it through `Logic/SkillUp.lua`, which tries the other three sources too and reports which answered — see `/bts skillup`. |
| Does the game count crafts a legacy perk makes cheaper? | **Not yet seen.** Reagent Economy (spell 1225503) says class abilities no longer need vendor reagents; a rogue made poisons with no vials (Discord 2026-12-14). `GetRecipeInfo().numAvailable` is read while the window is open, inside a pcall, and is not yet confirmed on Forever. | `Profit:GetCraftableCount` takes the larger of the bags and the game's count, and leaves out for the session a reagent the game made more than. |
| Which tooltip API? | **Retail's `TooltipDataProcessor`.** Measured 2026-09-22: `/bts tip` reported `hooks that have fired TooltipDataProcessor (113)` after a session's hovering, with the older `OnTooltipSetItem` script hook and the `hooksecurefunc` setter hooks installed alongside it and never firing | Item tooltips can be decorated. `UI/ItemTooltip.lua` still installs all three shapes and lets the duplicate guard sort it out, since this is one client on one build — see `/bts tip`. |
| Is `GetItemInfo`'s sell price what a vendor pays? | **Not always.** Seen 2026-10-03: Greater Magic Wand (11288) shows `Sell Price: 1c` on its tooltip while the Vendor Flips tab, reading `GetItemInfo`'s 11th return, said 15s 35c (Classic's price). Forever's server changed some sell prices and only the tooltip has the new one | The tooltip's `SellPrice` line (`C_TooltipInfo.GetItemByID`, line type 11, `price`) wins over `GetItemInfo` everywhere (`Util.GetTooltipSellPrice`). `/bts sellprice <item>` prints both. |

## Keeping data between sessions

**Update 2026-09-24: fixed by the game.** From build 1.60.1.70009, both
SavedVariables and SavedVariablesPerCharacter load after a full quit
(`/bts db` read `saved data type: table` and `per-character: table`). The data
addon and macro storage described below were removed; this section is kept
as the history of build 1.60.1.

Three paths, and only one of them crosses a restart.

**SavedVariables are written and never read.** The file on disk is correct and
complete -- `tools\restore.ps1` reads it -- so the data is not lost, it is only
never handed back. That makes the file the recovery point, and the reason the
addon must not be allowed to overwrite a good one with an empty session's
write. WoW keeps exactly one generation in `.bak`, so two empty sessions spend
the backup.

**CVars survive a `/reload` and character select, and nothing more.** Neither
ends the client process, so a value that never leaves memory is
indistinguishable from one the client keeps. Everything that read as proof the
CVar store persisted -- the canary's `loadCount`, the soak test, 1321 prices
carried across -- was measured on one of those two paths. The soak test even
asked for character select in its own instructions, so the control varied the
wrong thing.

`Core/Persist.lua` now stamps `BTS_session` with `time() - GetTime()`, the wall
clock at which the client process started. Same number at the next login means
the same process; a different one means a real restart. `/bts persist` reports
it, so no result depends on anyone remembering which they did.

**Registration order matters on a cold start.** Every CVar read used to happen
after a `RegisterCVar` call carrying a default. Within a process that is a
no-op. On a cold start the name is not registered yet, and registering it with
a default is indistinguishable from writing the default over whatever the
client loaded. The addon now reads raw first, registers second, and puts back
anything registration cleared -- counted, and reported by `/bts persist` as
`registration`, because if it ever counts above zero that is the bug.

**The restart-proof path is a second addon.** `tools\restore.ps1` writes
`Interface\AddOns\Blackthornes_TS_Data` from the game's own saved file, under
the global `BlackthornesTSSnapshot`. Addon files load normally on this client,
so this is the one mechanism known to work. `tools\play.ps1` runs it and then
starts the game, which puts the hand-off in the only gap where it fits.

## How other auction addons keep data

Checked September 2026, because the answer decides whether any of the above
is needed.

**They all use SavedVariables, and none has a second channel.** Some keep
plain Lua tables; others pack scans into long strings or compress them with
LibDeflate and LibSerialize. The client has no compression of its own.

**The one exception is the model this addon now uses.** TSM's desktop
application does not write SavedVariables. It rewrites
`TradeSkillMaster_AppHelper\AppData.lua`, an ordinary Lua source file in the
addon's load order, and the addon reads the global it defines, then nils it.
Other addon authors on this same Forever build reached the same design from
the other direction: they copy the client's written SavedVariables into seed
files that run as addon code before the real addon loads.
`Blackthornes_TS_Data` is that pattern.

**CVars were never going to work.** warcraft.wiki.gg on
`C_CVar.RegisterCVar`: registered CVars "will persist after relogging/
reloading but not after closing the game". Tests by other authors on build
1.60.1 found the same: registered CVars survive `/reload` but never reach
`config-cache.wtf`, even after a clean logout. So the symptom is documented
behaviour, not a Forever bug.

**Macros are the one in-game store that does survive a cold start here**:
server-side since patch 3.0.2, and measured surviving on this build. The
ceiling is small: 255 characters of body, 16 of name, 120 account-wide plus
18 per character, so about 30KB in total, and it spends the player's own
macro slots. Enough for settings, nowhere near enough for a price database.

**Worth ruling out before building anything further:** one report has the
saved global arriving *late* rather than never, with persistence working by
binding it in place at `PLAYER_LOGIN` instead of creating one at
`ADDON_LOADED`, preferring the per-character table.
`Config:CheckLateSavedVariables` now watches for exactly that and says so.
If it ever fires, the CVar store and the data addon both become unnecessary.

Sources: [C_CVar.RegisterCVar](https://warcraft.wiki.gg/wiki/API_C_CVar.RegisterCVar) ·
[Console variables](https://warcraft.wiki.gg/wiki/Console_variables) ·
[CreateMacro](https://warcraft.wiki.gg/wiki/API_CreateMacro)

## Gotchas found in real data

**`GetProfessionInfo` does not exist.** Use `GetProfessionInfoBySkillLineID` or
`GetBaseProfessionInfo`. Enumerate with `GetAllProfessionTradeSkillLines`.

**`GetAllProfessionTradeSkillLines` returns duplicate professions** under two
skill-line ID spaces — a modern one and a legacy one:

| Profession | Modern ID | Legacy ID |
|---|---|---|
| Leatherworking | 2945 | 165 |
| Skinning | 2947 | 393 |
| Alchemy | 2937 | 171 |
| Blacksmithing | 2938 | 164 |
| Enchanting | 2940 | 333 |
| Engineering | 2941 | 202 |
| Herbalism | 2944 | 182 |
| Mining | 2946 | 186 |
| Tailoring | 2948 | 197 |
| Cooking | 2939 | 185 |
| First Aid | 2942 | 129 |
| Fishing | 2943 | 356 |

Both IDs report the same skill level. Deduplicate by profession name or recipes
will be counted twice.

**`Test Profession [DNT]`** (skill lines 2933, 2934) is a Blizzard internal test
entry and must be filtered out of any profession list.

**`GetAllRecipeIDs` returns empty unless a profession window is open.** Recipe
caching has to be opportunistic — harvest when the window opens, persist, and
serve from cache afterwards.

**Bags are not the four bags.** `C_Item.GetItemCount` counts a bag the character
is *wearing* as one of that bag, so the addon walks the containers instead. The
walk then has to know how many containers there are: a reagent bag is a sixth
one sitting past the ordinary four, and a walk of 0–4 never opens it. Reagents
kept where the game most encourages you to keep them counted as reagents you do
not own — the Profit tab said a recipe was unmakeable, and the sell list had
nothing to offer.

The index is read from the client rather than assumed: `Enum.BagIndex.ReagentBag`
first, then `NUM_TOTAL_EQUIPPED_BAG_SLOTS` being larger than `NUM_BAG_SLOTS`, and
nothing if neither says so. The guard matters — on a client laid out the older
way, container 5 is the *first bank bag*, and walking it would report bank
contents as things you can craft with right now.

`Data/Inventory.lua` owns the list (`Inventory:GetCarriedBags`); `Logic/Posting.lua`
and `Data/Scanner.lua` read it rather than keeping ranges of their own, which is
how the count and the sell list came to disagree. `/bts stock <item>` prints the
containers it walked and what each held.

## Sample data

604 recipes visible with Leatherworking open. Sampled schematics:

```
1263079 "Sewing Machine"  -> item 279945, qty 1-1
   1x 273130, 5x 8170 (Rugged Leather), 1x 14341 (Rune Thread)
1263031 "Tanning Rack"    -> item 279941, qty 1-1
   5x 2319 (Medium Leather), 3x 2321 (Fine Thread), 2x 4470 (Simple Wood)
1229432 "Camp Tent"       -> item 279978, qty 1-1
   5x 2318 (Light Leather)
```

All reagent slots are `reagentType = 1` (basic required reagent).
Recipe and output item IDs are in new high ranges (1.2M+ / 279k+), while
reagents are classic-era IDs.

## Posting from an addon: unresolved

`C_AuctionHouse.PostItem` calls are accepted and produce nothing. Symptoms seen,
in order, all of which mislead:

- the call returns without error
- sometimes the server answers "Internal auction error"
- sometimes nothing happens at all
- "Interface action failed because of an AddOn" appeared **once**, from a call
  made in a `C_Timer` callback -- which taints by definition and proves nothing
  about a call made from a real click

Things tried that did not help: every bid/buyout combination, several durations,
posting from a hardware event, and a `SendSellSearchQuery` price quote first.

**`issecurevariable` is not evidence of protection.** It reports whether a
variable is currently untainted, which is true of nearly every Blizzard function
an addon has not overwritten. This was misread as proof that `PostItem` and
`C_TradeSkillUI.CraftRecipe` were protected, and both features were removed on
that basis. They have since been restored.

The realm's auction house was independently found to be broken (see below),
which may account for every posting failure observed. Retest once it recovers.

## List first in the click (2026-12-04)

A player's List in the price editor was refused every time with
ADDON_ACTION_BLOCKED from `C_AuctionHouse.PostItem`, after the click had
let go of the typed box (which saved and drew the lists again) and closed
the window. The Sell row's List button sends the same `PostItem` straight
from its click. Which of those steps spends the click is not known; the
editor and List It now send the listing first and tidy up after
(`tools/test_priceeditorlist.lua`). Not yet seen in game.

## A listing can need a second call (found 2026-11-29)

`C_AuctionHouse.PostItem` and `PostCommodity` return `needsConfirmation`
(the game's own API notes). On `true` nothing is listed: the game fires
`AUCTION_HOUSE_POST_WARNING` and waits for `ConfirmPostItem` or
`ConfirmPostCommodity` with the same arguments. Its Sell tab shows a pop-up
and sends the confirm from its own saved copy of the post, which is empty
for a listing an addon sent. So a listing from here that drew the warning
never went up: chat said "listing 1x ...", then "did not appear in your
auctions", and once a session "Interface action failed because of an AddOn"
(most likely the game's pop-up, opened inside our call). A player reported
it on a book page that sold fine from the game's Sell tab.
`Posting:Post` now sends the confirm inside the same click
(`Posting.ConfirmWithGame`); `tools/test_postneedsyes.lua` covers it. What
draws the warning is not known, and it has not been seen in game by us.

## Realm-side: manual posting can fail

Blizzard's own Sell tab intermittently fails with **"Internal auction error"**
on this beta. Confirmed with the addon **disabled entirely**, so it is not
taint and not caused by any addon.

Worth knowing because it looks exactly like an addon bug, and it was chased
as one: the addon's `IsSellItemValid`, `GetAvailablePostCount` and
`CalculateItemDeposit` calls were suspected of tainting the sell frame and
were removed, then restored once the error reproduced with no addons loaded.

The realm build (`1.60.1.69800`) is older than the client (`69913`), which
may be related.

**Partly explained since.** At least one of these errors was a price with
copper in it on an item auction, which fails silently in exactly this way --
see the whole-silver section below. Whether the earlier addon-disabled
reproductions were the same cause is not known, because the prices used were
not written down.

## The throttled channel is shared, and so is the search state

Two things about `C_AuctionHouse` that the symptoms do not make obvious.

**The throttle allowance is not per-addon.** Blizzard's Sell tab, its Create
Auction button and its search box send down the same throttled channel the
addon does. Going over it produced **"You're doing that too fast"** on the
player's *own* manual listing while the addon was mid-scan. The addon was the
one over budget; the error appeared on Blizzard's button.

**`IsThrottledMessageSystemReady` reserves nothing.** It answers "may I send
one right now". Two callers polling it on their own timers both see `true` in
the same frame and both send, so an addon can look paced at every call site and
still be over budget. Anything that sends has to queue behind one shared gate
(`Core/AHQueue.lua`) rather than ask this question for itself.

Worst offender found: `RequestMoreBrowseResults` fired the instant each page of
results landed, which is one request per server reply for as long as a sweep
ran.

**Browse and search results are one slot of client state, shared with
Blizzard's frame.** Whichever query was sent last owns it. Two consequences:

- Blizzard's list shows its searching indicator for exactly as long as
  `HasFullBrowseResults()` reports `false`, and nothing will ever set it `true`
  if the query it was waiting on got dropped by the throttle. That is the stuck
  spinner -- not a frame bug, a dropped request with nothing left to answer it.
- A targeted `SendSearchQuery` from the addon supersedes the sell tab's own
  search, and vice versa, so a pending search must always be given a timeout.
  There is no event for a request that was dropped.
- The same sharing cuts the other way and is worth having. The results events
  are not addressed to whoever asked: `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED`,
  `ITEM_SEARCH_RESULTS_UPDATED` and `COMMODITY_SEARCH_RESULTS_UPDATED` all fire
  for a search the *player* ran in Blizzard's own box, and `GetBrowseResults`,
  `GetItemSearchResultInfo` and `GetCommoditySearchResultInfo` answer with that
  search's rows. So every search the player makes can be read into the price
  database for no request and no throttle budget at all -- see
  "Passive capture" in `Data/Scanner.lua`. **Inferred from how the shared state
  behaves, not yet measured in game.**

  Two rules make reading them safe. Never send anything in response, or the
  addon pages through the player's search and spends the allowance their own
  posting needs. And never record an *empty* passive result: an empty shared
  set is as likely to be one cleared for the next query as an item nobody has
  listed, and clearing a real rival price on that guess is how the addon would
  list far under value. A passive observation may add a price, never remove
  one. An empty answer to the addon's *own* search is different -- that is a
  real observation and still clears the rival price.

## Owned auctions are readable; the announcement is not dependable

**`OWNED_AUCTIONS_UPDATED` exists on this client and does fire, but not when a
listing needs confirming.** Measured in game on 2026-09-19: `/bts auctions`
reported `announces changes: yes, 4 time(s) this session`.

Two earlier readings of this were wrong, and both mistakes came from the same
place. First the event was written down as absent because `ns.RegisterEvent`
returned true for it -- but registration is wrapped in a `pcall` and succeeds
for nearly anything, so that says nothing either way. Then the corrected
diagnostic was read as proving the event never arrives, when all it showed was
a session in which none had yet. **A check that reports whether a call
succeeded is not evidence about whether the thing happens.** Count real
occurrences.

What is certainly true is the symptom: the addon waited five seconds for an
announcement, gave up, and reported `could not tell whether that listing went
up` after every post, while the auction sat in the player's Auctions tab. So
the event is not a thing to hang a confirmation on, whatever it is doing.

The reads themselves are fine, and that is what the fix uses. Confirmed in game
on 2026-09-19 with two listings up:

```
QueryOwnedAuctions:   yes
GetNumOwnedAuctions:  yes
GetOwnedAuctionInfo:  yes
announces changes:    yes, 4 time(s) this session
count right now:      2
  1: item=117 qty=8 status=0
  2: item=2447 qty=3 status=0
re-querying...
after querying: 2 auction(s)
```

So verification reads the answer back itself, a few times over about five
seconds after the query goes out, rather than waiting to be told. `status=0` is
`Enum.AuctionStatus.Active`, which is what `Data/Auctions.lua` already assumes.

The timing is the part that needs care. The server's reply lands at no knowable
moment, so a read taken too early sees the old count. Only the last read of a
sequence may conclude that a listing failed: saying "it did not go up" when it
did is a worse error than the one being fixed. `/bts auctions` now reports how
many times the client has actually announced a change, so this is counted
rather than inferred.

## Item auctions take whole silver only; commodities take copper

**Update 2026-11-16: Forever takes copper on item auctions now.** The owner
posted gear with copper in its price and it went up, from one silver. Prices
keep their copper (`Util.ItemAuctionPrice`), also after a listing with copper fails to
appear. The notes below are what
was seen before.

**This is Blizzard behaviour, not a Forever quirk**, and it is documented.
Warcraft Wiki on `C_AuctionHouse.PostItem`'s `bid`/`buyout`:

> Amount in copper, only accepts gold and silver and silently fails for
> non-zero copper counts.

Measured on this realm with a Linen Bag, one price per attempt:

| Price | Result |
| --- | --- |
| 2s 50c | refused |
| 2s 99c | refused |
| 3s | listed |
| 4s | listed |

Every listing in the browse window ended in `0` copper, and 252 rivals sat at
exactly 3s with nobody a copper under -- which is what a whole-silver step
looks like from the outside.

**Commodities are not affected on this client.** Linen Cloth has listed at 29c
and 32c. The wiki carries the same sentence on `PostCommodity`'s `unitPrice`,
so either the note is wrong there or this build differs; the observation is
what the addon goes on. `PostCommodity` keeps copper precision, `PostItem`
does not.

**"Silently fails" is the part that costs time.** The call returns, nothing is
listed, and the client shows an internal auction error -- the same symptom as a
realm fault, an addon fault, or a taint problem. See the section above, which
was written before this was understood.

**What the addon does with it.** `Util.RoundToSilver` is the rounding;
`Profit:ChoosePostPrice` is the single place the listing price is decided, and
the Sell tab, the Profit tab and `/bts price` all ask it rather than working
the number out again.

Because a copper undercut does not exist on an item auction, the smallest step
down is a whole silver, which against a 3s market is a third of the price.
So an item auction **matches** the cheapest rival at its silver, and only drops
the extra silver when the sale would still clear the `minProfit` setting. An
item whose cost is unknown matches, since that is where giving gold away is
least defensible. `tools/test_silverstep.lua` covers it.

**Classic is different** and worth not confusing with this: Classic Era and the
Anniversary realms use the older `StartAuction`, which does take copper. The
1-copper undercut people remember from Classic is real there and is not
available here.

**`GetReplicateItemInfo`'s `buyoutPrice` is the whole row's price, commodities
included** (confirmed 2026-09-29 with `/bts verify 2589`: a fresh search gave
Linen Cloth 40c each, the quick scan had stored 83c as the cheapest and a
market 16 times too high). Every row is divided by its count; a commodity row
can be bigger than a stack, so it skips the stack-size guard.

## Disenchant results follow the Classic table, mostly

193 disenchants recorded in game (to 2026-10-01) all fit the built-in Classic
table in `Logic/Disenchant.lua`: green armour of item level 13 to 30 and
green weapons up to 20 gave the dust, essence and shard the table names, at
about its chances (armour 21-25: Strange Dust 76%, Lesser Astral 16%, Small
Glimmering 8%; armour 26-30: Soul Dust 70%, Greater Astral 25%, Large
Glimmering 6%; weapons 16-20: Greater Magic 85%). Wands of item level 12 and
17 broke as the table says too.

A player's Dire Wands (item level 26, needs level 21; the table says Greater
Astral) gave magic essences (2026-10-07). One guide says Forever goes by the
level needed to wear an item rather than its item level, on bands five
lower; on all the items above the two tables give the same answer, so this
data cannot tell them apart, and neither explains magic essence from a Dire
Wand. So an item's own results now win once it has been disenchanted three
times and its most likely result differs from its row
(`Disenchant.ITEM_LEARN_AFTER`, `DisenchantLog:GetItem`).

**Green weapons of item level 21 to 30 give Greater Magic Essence**
(2026-10-09). Twelve Dire Wands (item level 26) gave Greater Magic 7 times
(1-2 each), Soul Dust 3 and Large Glimmering Shard 2; a player's Forester's
Axe (item level 23) gave 2 Greater Magic. The dust and shard are the Classic
row's, only the essence is lower, and armour of the same levels still gives
astral. The table carries this as `weaponEssence` on those two rows. Not yet
seen: a green weapon above item level 30, or a weapon of 21 to 25 giving its
dust or shard.

## Still unverified

- `UnitFactionGroup("npc")` at a goblin auctioneer (Booty Bay, Gadgetzan,
  Everlook) is taken to give no side, which is how Tradeskills tells the
  neutral auction house from your own (`Auctions:CurrentHouse`), for
  listings and, since 2026-12-08, for prices kept apart. Not yet seen in
  game (2026-11-17).
- The goblin houses are taken to keep 15% of a sale and your own side's 5%
  (`Util.AuctionCut`, 2026-12-26), from a player's report and written
  guides. Not yet seen in game: a goblin sale's mail shows the cut
  (`GetInboxInvoiceInfo`, kept as `cut` in the mail ledger).

**Writs are one-time quests (2026-12-08 hotfix).** The reset clock below no
longer shows on the writs list; `IsQuestFlaggedCompleted` still marks writs
turned in with the addon off, and `C_QuestLog.GetTitleForQuestID` names the
camp's new one-time quests ("You're Hired!", "Special Deliveries") so their
IDs are learned.

**The daily reset and quest done flags (added 2026-11-17).** The Deals tab's
Craftsman's Writs mark each order done today and say when new orders come
in. The reset clock reads `C_DateAndTime.GetSecondsUntilDailyReset()`, then
`GetQuestResetTime()`, each inside a pcall; a number from 1 to about a day
counts. Writs turned in with the addon off come from
`C_QuestLog.IsQuestFlaggedCompleted(questID)` (else the old global), read at
login and when the list opens. None of the three is seen on Forever yet:
`/bts probe` prints what each answers under "Writs". If neither reset call
answers, the clock hides and a turn-in counts as done for one day.

**How a profession window can be opened from the addon.** Casting is
protected, so the Queue tab lays a `SecureActionButtonTemplate` button
(type `spell`, the profession's name, or Smelting for Mining) over its craft
button and lets the player's click do the cast (`UI/ProfessionOpener.lua`).
`C_TradeSkillUI.OpenTradeSkill(skillLineID)` does NOT work from addon code:
seen in game 2026-09-25, 2945 opened nothing, and the game then reported
"Interface action failed because of an AddOn" (most likely the 165 try). Registered for key down
(with `ActionButtonUseKeyDown` on), the secure button never cast and the
mouse release fell through to the frame underneath; it now registers
`AnyUp` with `useOnKeyDown` false.

**Selling at a vendor from addon code (added 2026-10-07).** The Warcraft
Wiki marks `C_Container.UseContainerItem` as protected on current retail, so
the vendor's Sell marked button (`UI/SellMarked.lua`) is a secure button: each
click sells one stack through a `/use bag slot` macro line, set only while the
vendor is open and checked again in `PreClick`. Not the template's `item`
type, which equips gear instead of using it. `/bts selltest` (Settings, Test
selling) sells the cheapest grey item from addon code and keeps whether the
item left and gold came in (`sellTest`); `/bts probe` shows it as "sell from
addon". If it works, one click sells every marked stack, up to 12 a visit.

**Addon messages (sharing, added 2026-10-07).** `Core/Comm.lua` assumes
retail's rules: `C_ChatInfo.RegisterAddonMessagePrefix`, 255 bytes per
message, a per-prefix throttle (a short burst, then about one a second,
refused with result 3 when exceeded), WHISPER to one character on the same
realm, GUILD to the guild, and "No player named '%s' is currently playing"
in chat for a whisper to someone offline. Measured 2026-10-07 with `/bts share test`: the prefix registers; a
whisper to the first name alone finds nobody ("No player named
'First' is currently playing"), because Forever lets characters share a
first name, so whispers need the first and last name; a guild message came
back with the sender read as "First Last" (a space, no realm). The client
said "sent" to a 256-byte message and to twelve in a row, so neither the
size limit nor the throttle shows on the sending side; the addon keeps to
255 bytes and paces anyway. Retested 2026-10-07 after whispers moved to the
full name: a whisper to "First Last" arrives, with no "No player named" line,
and all fifteen test messages came back, the 256-byte one, the twelve in a
row and the guild one included, so Forever neither refused 256 bytes nor
throttled twelve. `/bts share test` (Settings, Sharing, Test messages) whispers this
character a full-size and an oversize message and twelve in a row, sends one
to the guild, and says what came back and how the sender's name reads. Also
open: whether a whisper's sender name tells apart two characters with the
same first name, since Forever allows that.

**Snipe's background quotes and bigger batches (added 2026-11-07).**
Snipe asks `C_AuctionHouse.StartCommoditiesPurchase` from a timer, before
the player clicks, so one click can pay. Retail allows that; Forever has not
been seen to. If the call raises, or two quotes never come
(`COMMODITY_PRICE_UPDATED`), Snipe stops trying for the session
(`noAutoStack`) and asks on the click instead. `SearchForItemKeys` batches
now start larger (up to 50 keys) and halve when the queue gives up; how
many Forever takes at once is not yet measured.

**Snipe and stacks (2026-11-23).** Snipe asked
`GetItemCommodityStatus` with an item ID, which Forever refuses (it takes an
item in the bags, see above), so every find read as sold one at a time. A
material's listings answer on `COMMODITY_SEARCH_RESULTS_UPDATED`, which
that path never read: Buy It showed "Asking..." for 13 seconds and let go
without a word. Snipe now asks the scanner's memory, and for an item nobody
knows, the event that answers says what it is (and is kept with
`Scanner:LearnCommodity`). `StartCommoditiesPurchase` is documented as
needing the player's own click, so a clicked buy is planned from the
listings and the next click asks. Not yet seen in game.

**A stack's price is never asked again on a timer (2026-11-28).** After a
click priced a stack, the keep-fresh timer still called
`StartCommoditiesPurchase` again. With the click rule above Forever never
answers that, so the button waited 10 seconds and the buy was dropped. Now,
while `ASK_OUTSIDE_CLICK` is false, the price is marked run out once
`GetQuoteDurationRemaining` reaches 0 and the next click asks again.
`GetQuoteDurationRemaining` itself is not yet seen in game; without it the
price is taken to hold `READY_KEEP` seconds. A browse search can answer in
parts (`HasFullBrowseResults` false, the rest on
`AUCTION_HOUSE_BROWSE_RESULTS_ADDED`); Snipe now waits `PART_WAIT` for the
rest. How often Forever splits an answer is not measured.

## Bank slot events fire with the bank shut

`PLAYERBANKSLOTS_CHANGED` and `PLAYERREAGENTBANKSLOTS_CHANGED` arrive on
Forever when no bank window has been opened (seen 2026-10-10: two characters'
saved bank snapshots were stamped minutes old, one of them empty, after days
away from a banker). A shut bank still reports its slot count, with nothing in
the slots. So `Data/Inventory.lua` reads the bank only between
`BANKFRAME_OPENED` and `BANKFRAME_CLOSED`; the slot events re-read it only
inside that window.

## The bank is in tabs, and bag -1 is not part of it

Butler's probe at a banker (2026-11-26): `Enum.BagIndex.CharacterBankTab_1` is
6 (to `_6` = 11) and `AccountBankTab_1` is 15. Bag -1 still answers with slots
and a few items, but the game's bank shows none of them and a right-click on
one says the spot is empty. `C_Container.UseContainerItem` on a tab's slot,
from addon code, moves the stack to the bags. The frame is `BankFrame`, not
protected. `Inventory:GetBankBags` lists the tabs and leaves bag -1 out.

## Addon messages on a custom chat channel

Probed 2026-10-20 with `/bts share channel`. `JoinTemporaryChannel` joins a
named channel, and its join and leave lines can be kept out of chat with
`ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL_NOTICE", ...)`.
`C_ChatInfo.SendAddonMessage(prefix, text, "CHANNEL", number)` works: the
sender hears its own message back, with the sender read as "First Last",
`channelName` the channel's name and `target` "4. Name". The throttle is
harsh: about eight at once, then result 3, and sends paced every half second
were still refused with result 8. A 256-byte message was said to be sent. So
`Logic/RealmPrices.lua` sends one message every 3 seconds and only when
nothing else of ours is waiting.

A player's report (2026-11-09): the server can refuse sends to the channel,
and each refused send prints "[N. BTSPricesA] That operation is not permitted
in this channel." as a CHAT_MSG_CHANNEL_NOTICE line. Why it refuses for some
players is not known yet (a new or trial account, or a channel someone else
muted, are guesses). The notice key was not read, so Logic/RealmPrices.lua
treats any notice on our channel within a few seconds of a send as a refusal,
hides it, and backs off.

A player's report (2026-11-21): the price channel often took /1 at login,
where General goes. The game's own channels join as you enter the world, and
a channel joined first takes the lowest free number; a channel joined by name
is also remembered for the next login. Logic/RealmPrices.lua now waits until
another channel is in (`GetChannelList`), never joins inside an instance, and
moves ours behind the game's channels (named by `EnumerateServerChannels`)
with `C_ChatInfo.SwapChatChannelsByChannelIndex`, as the chat settings'
channel order does. These three come from the retail client and are not yet
seen on Forever; `/bts share channel` now prints whether each exists. With no
swap, ours leaves for the session so General keeps its number.

## The one window's docking

`UI/SharedWindow.lua` (2026-10-30) docks the one window beside the game's
own windows by screen position only; it never moves, hides or writes a
Blizzard frame. What it expects of Forever's retail engine, from the
retail client: `AUCTION_HOUSE_SHOW`/`AUCTION_HOUSE_CLOSED`
with `AuctionHouseFrame`, `MAIL_SHOW`/`MAIL_CLOSED` with `MailFrame`,
`MERCHANT_SHOW`/`MERCHANT_CLOSED` with `MerchantFrame`, and
`TRAINER_SHOW`/`TRAINER_CLOSED` with `ClassTrainerFrame`. The retail
client can close these through `PLAYER_INTERACTION_MANAGER_FRAME_HIDE`
(its argument an `Enum.PlayerInteractionType`: MailInfo 17, Merchant 5,
Trainer 7, Auctioneer 21) without the old close event, so that event
undocks too. Every event is registered inside a pcall.

## GetRealmName differs between one player's accounts (2026-11-05)

A player's two accounts on one realm got different answers from
`GetRealmName`: "CAMWOW US2 Realm 7 PvE" on one and "CAMWOW US2 Realm 3
PvE" on the other (the GUIDs' server numbers differ too, 6933 and 6929),
though the game shows them as the same realm. Within one account the
answer stays the same. So a realm is compared by a key with spaces, case
and the "Realm N" part left out (`RealmKey`, in Tab_Characters, Queue,
QueueMail, Butler, GoldGoal and GoldLog), never by the raw name.

## A random suffix is a bonus ID in the link, another number in the auction key (2026-11-19)

Read from saved links and saved suffix prices, not from a probe.

- A link leaves the old suffix field empty and carries a bonus ID after
  the count of bonuses: `item:15012::::::::18:1485:::1:12722` is "Lupine
  Slippers of the Bear", `item:14123::::::::10:1486:::1:12733` "Ritual
  Cape of Power". Bonus IDs seen run from about 12719 to 12920, and more
  than one can share a name.
- The auction house's item key names the suffix with `itemSuffix`, a
  different number: every one saved was 14298 to 14473.
- Nothing in the client is known to turn one into the other, so
  Tradeskills joins them as it sees a link beside its key
  (`Prices:LearnSuffix`) or by the name's tail (`Prices:LearnKeyName`).
- Still unverified: that `C_AuctionHouse.GetItemKeyInfo(key).itemName`
  carries the suffix, and that it answers with the auction house shut.

- `C_AuctionHouse.GetItemKeySampleLink(itemKey)` gives the link of one
  auction under a key, its random stats in it, or nil. The game's own
  window draws its results' tooltips from it (read in the game's interface
  code for 1.60.1.71619, 2026-12-28; not yet called by us in game).

## Arcane Salvager (2026-11-24)

- Item 279985, placed with spell 1263056 (needs Enchanting 140 and a
  campfire). The game does not publish how much more it gives.
- Seen in game 2026-11-24: standing near one gives the buff "Boosted
  Disenchanting" (spell 1283701); a campfire gives "Campfire Nearby"
  (1283391). Placing it did not fire spell 1263056 as the player's
  UNIT_SPELLCAST_SUCCEEDED; the buff is what Salvager mode reads now.

## Crafting specialties (2026-11-25)

- Road to 300 and Learn Next read the character's specialty by Classic's
  spell numbers (Armorsmith 9788, Weaponsmith 9787, Master Swordsmith
  17039, Hammersmith 17040, Axesmith 17041, Dragonscale 10656, Elemental
  10658, Tribal 10660, Gnomish 20219, Goblin 20222) through
  `IsPlayerSpell`, `IsSpellKnown` and `C_SpellBook.IsSpellKnown`, then by
  name through `C_Spell.GetSpellInfo`.
- Which recipes need one: a recipe item's tooltip ("Requires Armorsmith",
  `ITEM_REQ_SKILL`) and a trainer line's `GetTrainerServiceAbilityReq`
  (ability name first, then whether it is met).
- The probe's "specialties" line shows each name in the client and
  whether the character has it. Still to see: that Forever keeps these
  spell numbers and that its trainers list the specialty as an ability
  requirement.

## The stack split pop-up's layer (2026-11-28)

- Not read from the client yet. Blizzard's own UI files for retail and
  Classic both build `StackSplitFrame` at strata `HIGH`, toplevel, and
  leave `MerchantFrame` at the default, `MEDIUM`. Forever runs a retail
  engine, so it most likely matches.
- So the one window, `HIGH` and toplevel too, covered the pop-up whenever
  it was raised last. Docked at the vendor it now takes the vendor
  window's layer (read in a pcall; `MEDIUM` when that fails or is not under
  `HIGH`). See "Vendor pop-ups on top" in Docs/claude-notes.md.
- To check in game at a vendor: `/dump StackSplitFrame:GetFrameStrata()`
  and `/dump MerchantFrame:GetFrameStrata()`.

## Blizzard's auction house rows (2026-12-09, not yet probed)

"Show Percent of Value:" (UI/PercentOfValue.lua) reads Blizzard's own
lists as retail builds them: `AuctionHouseFrame.BrowseResultsFrame.ItemList`,
`CommoditiesBuyFrame.ItemList` and `ItemBuyFrame.ItemList`, each with a
`ScrollBox` whose row frames carry `rowData` (or `GetRowData`, or an index
for the list's `getEntry`) and a price cell in `cells` holding a
`MoneyDisplay`. Not yet seen on Forever. `/bts probe` at the auction house,
after a search and after picking an item, prints a "percent of value" line
saying for each list whether rows, data and the price cell were found.

## Snapping glass lines to whole pixels (2026-12-19, not yet probed)

The glass look's one-pixel lines (UI/GlassLook.lua, the edges of a sunk
list and a raised band, FILE_VERSION 18) call `Texture:SetSnapToPixelGrid(true)`
and `Texture:SetTexelSnappingBias(0)`, as retail does for thin lines, so a
line stays one sharp pixel at any UI scale. Not yet seen on Forever. Both
calls run inside a pcall: a client without them draws the same line,
perhaps a little soft at some scales, and nothing breaks.

## Files loaded by language (probed 2026-12-22)

A TOC line can name the languages its file is for:
`Locale\deDE.lua [AllowLoadTextLocale deDE]`, or two with a comma,
`[AllowLoadTextLocale esES, esMX]`. The names are those `GetLocale()`
returns. Tested on 1.60.1 (build 71542) in an English game with two marked
files: the one marked `enUS` loaded and the one marked `deDE` did not. The
comma form was not tested in the game; retail's documents give it.

## A Legacy perk's cooldown (probed 2026-12-29)

On a character that had used Dedicated Study (spell 1225469) that day,
`C_Spell.GetSpellCooldown` gave a duration of 82800 (23 hours) and a start
on the game's clock, both readable, and `IsPlayerSpell` was true. Not
probed: what `IsPlayerSpell` says on a character without the perk, and
whether `UNIT_SPELLCAST_SUCCEEDED` names the same spell when it is used.
