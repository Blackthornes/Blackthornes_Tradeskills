# Change checklist

Things we got wrong before, each with what sets it off. Before a PR, run
`python tools/checklist_for_change.py` and it prints only the items this
change touches (usually a handful). Make sure of each one, or say in the PR
why it does not apply.

When something slips through anyway (a fix that passed the tests but not the
game, a reviewer's catch), add an item here in the same PR as the fix, if the
miss can be spotted from a diff. Take an item out when the code it guards is
gone. Keep each item short: the full story lives in Docs/claude-notes.md.

Fields: `Files` is matched against each changed path, `Lines` against each
added or removed line (both are regular expressions; either one matching is
enough). `Check` is what to make sure of. `Why` is the miss behind it.

## A file shared by all five addons
Files: ^(UI/(SharedWindow|WhatsNew|SharedMinimap|About|HouseKit|TooltipShift|FoldWindow|BlizzardLook|SharedChoices|TravelMap|GlassLook|OneSettings|TravelCard|TooltipBlock)|Logic/(Travel|ClassTraining|Polestar)|Core/SisterNote)\.lua$
Check: Make the same change in each sister addon that has this file, and bump
  FILE_VERSION when the file has one. The number lives in the file only.
Why: Fixes landed in one addon only, and the newest copy loaded first won.

## Dragging or placing a window
Lines: StartMoving|StopMovingOrSizing|ClearAllPoints|KeepSpot|SetUserPlaced|OnDragStart|OnDragStop
Check: Nothing places the window while it is dragged, a spot is saved only
  on the drop, and it stays on screen. The fake game cannot show a drag, so
  the PR says "Not checked: dragging in game".
Why: The one window snapped back under the cursor mid-drag (2026-11-16),
  with every test green.

## The one window's size or place
Files: ^tools/test_windowonscreen\.lua$
Lines: SharedWindow\.(Fit|Room|Reach|KeepOnScreen|Settle)|one:SetHeight|one:SetWidth|OnSizeChanged
Check: All of the one window stays on screen: its height is capped to
  `SharedWindow.Room` and `KeepOnScreen` moves it up when its bottom would
  leave the screen. Keep the `OnSizeChanged` hook and the move in `Fit`;
  `tools/test_windowonscreen.lua` must pass.
Why: The window hung off the bottom four times (last 2026-12-01). Each
  fix capped only the height, so a low saved top, or an addon that grew it
  without asking, ran it off the screen again.

## A saved key
Lines: muteSounds|muteSoundsAt|windowSpots|oneWindowDockSpots|formerCharacters|retiredInto|SavedVariables
Check: Never rename or drop a saved key. Old saves must still load: read the
  old shape, write the new one, delete nothing.
Why: Renamed keys lost players' data; old records are kept on purpose.

## Who is playing
Lines: UnitName\(\s*"player"|GetUnitName|GetRealmName|UnitGUID
Check: A character is its GUID, never a name. A GUID that will not read
  means write nothing and offer nothing for an alt. Use the one test for
  "same character" in this addon, and refuse an errand aimed at the one
  playing.
Why: Errands were sent to the character playing, and a reload wiped alts'
  saved gear (2026-10-11).

## A sound
Lines: PlaySound
Check: Every PlaySound and PlaySoundFile asks ns.Muted() first, fallbacks too.
Why: Mute All Sounds must quiet every sound in all five addons.

## Reading the client
Lines: \bC_[A-Za-z]+\.[A-Za-z]+\(|\bGet[A-Z][A-Za-z]+Info\(
Check: Client values are read inside a pcall. Inside an instance some come
  back as secret values that raise when touched. Never assume an API exists
  on Forever: note what the probe shows in docs/FOREVER_API_FINDINGS.md.
Why: Forever is a retail engine with classic rules; several calls are
  missing or locked in dungeons.

## Events, timers and redraws
Lines: RegisterEvent|OnUpdate|C_Timer\.(After|NewTicker|NewTimer)
Check: Register through ns.RegisterEvent. Coalesce bag, loot, cast and skill
  bursts. Nothing on a timer rebuilds a whole list when one thing moved, and
  hidden windows skip the work.
Why: Hitches while crafting and a once-a-second minimap redraw (2026-10-09).

## Walking a table that may change
Lines: \bpairs\(
Check: If anything inside the loop can add to or clear the table being
  walked, walk a copy instead.
Why: "invalid key to next" when a worker started another worker (2026-11).

## Player words
Lines: L\[\s*"|L\.Format\(
Check: Plain, warm, sixth grade, no em-dashes, hype or questions
  (`python tools/check_house_rules.py`). New words need the owner's yes. deDE and
  the other locales change with the English.
Why: The writing rule holds for every word a player reads.

## A call between the addons
Lines: _G\.Blackthornes|BlackthornesTS_API
Check: Calls between addons stay stable and run inside a pcall. A change to
  one is made in both repos together, after reading its section in
  Docs/claude-notes.md.
Why: A sister addon reading an old name breaks silently.

## The TOC, or a file added, removed or renamed
Files: \.toc$
Check: The reply says the game needs a full restart, not /reload. A new
  file is listed in the TOC in the right load order.
Why: A /reload does not pick up new files.

## A release version
Lines: RELEASED_VERSION|^## \d+\.\d+\.\d+
Check: ns.RELEASED_VERSION in Core/Init.lua matches the newest version in
  CHANGELOG.md (`python tools/check_release.py`).
Why: A checkout must show the real version number.

## Generated data
Files: ^Data/
Check: Data files are written by their tools/ script, never by hand.
Why: Hand edits were lost at the next fold-in.

## Recipes read from the client tables
Files: ^tools/make_(forever_recipes|enchants)\.py$|^Data/(ForeverRecipes|Enchants)\.lua$
Check: Every recipe kept makes and takes only items with an ItemSparse row, read after the server updates are laid in (the private `apply_hotfixes.py`, which looks up recipe items one by one).
Why: The tables hold recipes from other seasons; Glowing Chitin Armor Kit, whose items the game lacks, was offered as an upgrade (2026-12-18).

## Defaults and settings
Lines: [Dd]efaults?\s*=|DEFAULTS
Check: Big new features start off. Never change a setting the player
  already chose.
Why: Standing rule from the owner.

## Sharing code (Tradeskills)
Files: ^Core/(Comm|Serialize)\.lua$|^Logic/Contribute\.lua$
Check: Core/Serialize.lua matches Farmer's but for its header. In
  Core/Comm.lua the wire matches (names, sending, the queue and its pacing,
  the chunks). Tradeskills' own: the prefix, the last-name lookup through
  Config, the share test, the channel check, the channel name and target
  handed to handlers, and OnEnable where Farmer has Start/Stop. Equipment
  has copies too (slower pacing, no DecodeInSteps). A fix to a shared part
  belongs in all three. The recipient lists in Logic/Contribute.lua match
  Farmer's and Equipment's.
Why: The two copies drifted and shared data stopped reading.

## The public price API (Tradeskills)
Lines: BlackthornesTS_API|GetPriceAge
Check: Never rename or change _G.BlackthornesTS_API, GetPrice or GetPriceAge.
Why: Other authors read it.

## Prices (Tradeskills)
Lines: GetValue|VendorPrice|SellPrice|quality\s*==\s*0
Check: Grey items are priced at vendor only; everything else is
  max(auction, vendor).
Why: Standing rule from the owner.

## A setting read by price source (Tradeskills)
Lines: TSM|Auctionator|DBRecent|DBMarket
Check: The setting is read where the number is shown, and the fallback stays
  quiet. Try the tooltip line in game: the fake TSM in tests answers whatever
  it is told, so the PR says "Not checked: real TSM in game".
Why: TSM Sold a Day (2026-11-16) passed tests before anyone saw it in game.

## A price read from the scans alone (Tradeskills)
Lines: GetScanValue
Check: A number shown as the item's value asks `Prices:PreferredTSM` first,
  as `Prices:GetValue` does, so "Prefer TSM Prices:" reaches it, and drops
  the scan's age when TSM's price stands in.
Why: The tooltip's Auction Value read the scan alone and showed a 9 day old
  price with Prefer TSM Prices ticked (2026-12-09).

## Same character (Tradeskills)
Lines: Characters:(Same|IsPlaying|Canonical)|GetCharacterKey
Check: Ask Characters:Same, :IsPlaying or :Canonical, never compare by hand
  (tools/test_onecharacter.lua).
Why: One key per character.

## The fenced feature (Tradeskills)
Lines: ownAuctionHouse
Check: It stays off and out of releases until the owner says it is done.
Why: the owner's call.

## A tooltip's SetText with colours
Lines: GameTooltip:SetText\(
Check: Colours go text, r, g, b, alpha, wrap. With a wrap, put the alpha in
  too (`1, 1, 1, 1, true`); never `1, 1, 1, true`.
Why: The Profit tab's "Each craft makes" hover left out the alpha, so the
  wrap landed in the alpha slot and the game raised on every hover.

## Column headings that hide or step aside
Lines: Columns:Squeeze|Columns:Place\(.*headings|SortableHeadings
Check: The sorter's `Sync()` runs after every heading layout, not only when
  the set of hidden headings changes, and once right after the sorter is made.
Why: Recipes to Learn synced only on a change. The game laid the headings
  out while the sorter was being made, so hidden headings kept their clicks
  at their old spots, and a click on SKILL sorted by DISENCHANT.

## The game's pop-up box
Lines: StaticPopup_Show|StaticPopup_Hide|StaticPopupDialogs
Check: Never show, hide or add to the game's pop-ups from addon code. Ask in
  a window of our own (UI/PostConfirm.lua). `tools/test_gamepopup.lua` fails
  if a loaded file calls them.
Why: The List It question used the game's pop-up. The game lent the same box
  to "replace your weapon's enchant" later, and a Spellstone from the bags
  was blocked: "Blackthornes_TS has been blocked from an action only
  available to the Blizzard UI" (2026-11-19).

## An item link in a test
Files: tools/test_.*\.lua
Lines: Hitem:
Check: A test that reads a link uses Forever's shape too
  (`item:15012::::::::18:1485:::1:12722`): the old suffix field is empty
  and the suffix is a bonus ID. Copy a real link, never make one up.
Why: Suffix prices were tested with Classic links only
  (`item:1076::::::612`), so they passed while no copy in the game was
  ever matched to its suffix (2026-11-19).

## A flag whose meaning changes
Lines: counted|likely|breakdown\.outcomes
Check: When a field on a returned table comes to mean something else (or
  is now set on every row), grep every reader of it across Logic/ and UI/
  and change each one, and make the test stubs hand back the new shape.
Why: Disenchant value became an average and `counted` went true on every
  outcome; the Profit tab still picked the age's material by it and read
  the rarest one, while its test stub kept the old shape (2026-11-20).


## Two values from one call
Lines: local \w+, \w+ = [^,]+ and [\w.:]+\(
Check: `local x, y = thing and Call()` keeps only the first value, so `y` is
  always nil. Declare the locals, then `if thing then x, y = Call() end`.
Why: The trip line never drew on the world map: y was nil and the draw
  raised inside its pcall, in all five addons (2026-11-20).


## A client call that hands back more than one value
Lines: GetTrainerServiceSkillReq|GetTrainerServiceInfo|GetProfessionInfo|GetSkillLineInfo
Check: Read the value you want from the place the game gives it, not the
  first return, and make the test's fake hand back every value in the
  game's order. `GetTrainerServiceSkillReq` gives the skill's name first,
  then the number, then whether it is met.
Why: The trainer's skill was read from the name, so nothing was kept and
  Road to 300 offered Rugged Armor Kit at 211 while the trainer asked 225;
  the test's fake gave the number first (2026-11-21).

## Is it sold in stacks
Check: Ask `ns.Scanner:GetCommodityStatus(itemID)` (true, false or nil), never
  `C_AuctionHouse.GetItemCommodityStatus` with an item ID: Forever takes an
  item in the bags there and raises on an ID. Handle nil, and make the
  test's fake raise on an ID as the game does.
Why: Snipe asked with an ID, read every material as sold one at a time and
  waited on the wrong event, so Buy It sat on "Asking..." and bought
  nothing (2026-11-23).

## A listing's price divided by its count
Lines: buyout\w*\s*/|/\s*(quantity|qty)\b|UnitPriceFromStack|NeverStacks|GetMaxStackSize
Check: The count beside a listing may not be a stack. Ask
  `Util.UnitPriceFromStack`, and never divide the price of gear, a bag or a
  recipe (`Util.NeverStacks`), also while the client has not loaded its stack
  size. `tools/test_onepiece.lua` holds it.
Why: A belt listed at 84s could be offered at 1s (2026-12-22).

## A piece of ours inside a game window
Lines: CreateFrame\([^)]*(ProfessionsFrame|RecipeList|SchematicForm|AuctionHouseFrame|MerchantFrame|MailFrame|CharacterFrame|SettingsPanel)|RegisterCanvasLayoutCategory
Check: A button or box we put inside a game window gets
  `Compat.KeepOffGamepad(frame)`, so the gamepad's window cursor skips it.
  The mouse works on it as before.
Why: The gamepad cursor left our Upgrades Only box as the profession window
  closed, our code ran inside the game's close steps, and the game blocked
  its next one 14 times ("SetPreferredGamepadInteractTarget()"); the
  gamepad stopped working right (2026-11-22).

## An auction house buy event
Lines: COMMODITY_PURCHASE_(SUCCEEDED|FAILED)|COMMODITY_PRICE_(UPDATED|UNAVAILABLE)|AUCTION_HOUSE_PURCHASE_COMPLETED|AHBuys[.:]Record
Check: These come for every buy at the auction house, the player's own
  too. A handler acts only while its own buy waits on that answer (Snipe:
  `OwnStackBuy`; My Lists: the row is `buying`). Nothing but AHBuys writes
  a buy down as waiting in the mail: it hooks `PlaceBid` and
  `ConfirmCommoditiesPurchase` itself.
Why: Snipe took any stack buy going through as its own readied buy, and
  wrote its own stack buys down a second time, so My Lists counted twice
  what was on the way (2026-11-26).

## Two buys at once
Files: Logic/AHBuys\.lua
Check: A player can click a second buy before the first one's answer or
  gold comes. Each ask waits on its own: an item's answer names its auction,
  a commodity's is the oldest commodity asked, and gold that leaves goes to
  the buy whose price it is. `tools/test_ahbuys.lua` "two buys close
  together" holds both orders.
Why: One slot held the ask, so a buyout clicked while a stack's answer was
  on its way took the stack's gold, and "Bought For:" showed it (a player's
  report, 2026-12-12).


## Gold that leaves in parts
Files: Logic/AHBuys\.lua
Check: A buy's gold can leave in more than one change, one for each seller
  of a commodity bought from several. A part never settles the whole buy:
  the buyout or the quote is what is due, and the rest is waited for.
  `tools/test_ahbuys.lua` "gold that leaves in parts" holds it.
Why: A commodity's ask settled on its first copper and the answer took the
  first part as the price, so three cards read "Bought For:" at a third of
  what they cost (a player's report, 2026-12-19).
## Item data asked for in a big loop
Lines: GetItemInfo|GetMaxStackSize|GetSellPrice|StackOf\(
Check: A loop over thousands of items (a scan's rows, the price book) asks
  the client for item data only when the answer is used. Each item the
  client hasn't cached is fetched from the server and comes back as a
  GET_ITEM_INFO_RECEIVED event, which every addon hears.
Why: A quick scan asked every row's stack size, rows of one too, and the
  flood of item data that came back made the game stutter for a few
  seconds (2026-11-27).

## Measuring text before a label holds it
Lines: Theme\.TextWidth|Theme\.MeasureText
Check: Here `Theme.TextWidth(label)` takes a label and `Theme.MeasureText(size,
  text)` takes words. The sister addons' `Theme.TextWidth(size, text)` is
  the second one: code copied from them must ask `MeasureText`. A test
  that loads the real `UI/Theme.lua` (not a stub) checks the call.
Why: Settings pick bars copied from the sisters asked `TextWidth("small",
  text)`, got 0 for every choice, and drew all the words on top of each
  other (2026-11-29), with every test green on a stubbed Theme.

## A width or height worked out before the save is read
Lines: Theme\.MeasureText|Theme\.sizes\.|^local [A-Z_]+ = .*(Width|Height|MeasureText)
Check: A file loads before the save says which Text Size to draw at, so
  anything measured or read from `Theme.sizes` then is Normal's. Work out
  sizes when the window is built (as the drawer's `LayMetrics` does) and
  measure with `Theme.MeasureText(size, text)`, or with the control's own
  label. Check it at Larger text in the fake game or a render.
Why: The auction house drawer's header, item names and price boxes were cut
  or ran over each other at Larger text (2026-12-18): its widths and row
  lines were set at load, and `Theme.MeasureText`'s label had been made at
  Normal's size.

## A lookup asked once a recipe or item
Lines: VendorPins:Known\(|RecipeSellers|SeenAt\(|RecipeBook:List\(
Check: A helper asked inside a loop over every recipe or item builds
  nothing whole (no copy of every vendor, recipe or price) on each ask.
  Build the lookup once and keep it while its source stands. A list made
  from every recipe is kept while what it reads stands, not made again on
  each show.
Why: Learn Next and Road to 300 asked VendorPins for each of 2,350 recipes,
  and each ask copied every shipped vendor: about 200 ms and 97 MB of junk
  each time the view showed (2026-12-02), with every test green.

## A tab drawn as a window opens
Lines: SelectTab\(|DrawTab\(|:Refresh\(\)
Check: Work done as a window opens is for what the player will see. A tab
  that another takes over a frame later (Crafting at the profession window,
  Auction House at the auction house), or a window out of sight, draws
  nothing. Rows worked out a moment ago are shown again while what they rest
  on stands (`CraftPanel:RowStamp`), not worked out once more.
Why: Opening a profession window built the tab used last (Disenchanting
  priced every deal) under the Crafting tab, and the craft pane worked out
  every row three times in half a second: about 220 ms over three frames
  with a real save (2026-12-03), with every test green.

## Two numbers divided or compared
Lines: SellsIn|SoldPerDay|soldPerDay|DailyPrices
Check: Both numbers count the same thing over the same place. Your own
  scan counts one auction house; the daily price list counts the whole
  region. Pair yours with yours and the list's with the list's
  (`DailyPrices.SellsInFor`), and test the case where each comes from a
  different place.
Why: Sells In divided your auction house's Listed Now by the region's Sold
  a Day: about 2 days for what takes 15 (2026-12-04). Every test gave both
  numbers from one place.

## A specialty test
Lines: HasAnySpecialty|HasSpecialty|NeedsSpecialty|SPECIALTIES
Check: A specialty built on another (Master Swordsmith on Weaponsmith) is
  tried too: with only the first one, with a different master, and with
  none.
Why: Recipes to Learn hid every master smith recipe from a Weaponsmith with
  no master pick, since "has a specialty of this line" read as "picked
  another" (2026-12-04). The tests had flat specialties only.

## A list redrawn for something the game did
Lines: RefreshActiveTab|OnInventoryUpdated|PLAYER_MONEY|BAG_UPDATE|MAIL_INBOX_UPDATE|refreshPicked
Check: A redraw nobody clicked for (loot, coins, mail, a first showing)
  works a long list out over frames, old rows kept, and works nothing out
  while its window is shut. Count it in `tools/test_smoothplay.lua`, with
  the whole addon loaded.
Why: With the Profit or Level Up tab up, every loot and coin ranked the
  whole list in one frame, and login ranked both with the window shut
  (2026-12-04). Each tab's own test passed: they drove one tab alone.

## Words two places set on one button
Lines: ApplyWaitLabel|waitingLabel|LabelPost|PostLabel
Check: A button whose words a ticker also sets gets them from one function,
  called by the redraw and the ticker alike. Test a redraw while the wait is
  on, and a row reused for another item.
Why: Each redraw of the Sell list put "List" over "wait", and the label
  ticker put "wait" back up to a quarter second later, so every row flashed
  through a scan (2026-12-28).

## A click that lists, buys or crafts (Tradeskills)
Lines: Posting:Request|Posting:Post|:AcceptConfirm|PostItem|PostCommodity|PlaceBid|StartCommoditiesPurchase|CraftRecipe
Check: The click sends the game call first. Closing a window, letting go of
  a box's keyboard, saving or drawing lists again all come after it.
  `tools/test_priceeditorlist.lua` holds the price editor and List It to it.
Why: The price editor's List closed itself, let go of the typed box and
  drew everything again before listing; the game refused every listing with
  ADDON_ACTION_BLOCKED (a player's report, 2026-12-04).

## Hiding the Buy Materials button at a vendor
Lines: ShowMerchantButton|ButlerLoaded|AttachToMerchant|ReadOpenVendor|READ_AGAIN
Check: The button hides only when this vendor sells nothing the queue is
  short of. A material that is cheaper at the auction house is still
  offered, live, never greyed, and the hover says it is cheaper there. The
  vendor is read again while its list
  or a link is not there yet, and an error while reading never stops the
  button being put up. `tools/test_merchantmissing.lua` walks each one.
Why: With Butler loaded the button hid when the auction house was cheaper,
  and a vendor list read too early left no button for the visit; players
  took it for gone (2026-12-04). The button's own test drove it alone,
  with a list that was always ready.

## A shared file calling this addon's widgets
Lines: OneSettings|NewKit|Kit:
Check: Every widget a shared file calls takes the same arguments in this
  addon as in the addon the shared file was written in. Act the control
  out in this addon's own test (type and press Enter, click), not only the
  sister's.
Why: The one Settings window's typing rows never saved in Tradeskills:
  the kit passed its save as the fourth argument of CreateSearchBox, which
  Tradeskills' box did not take (2026-12-04). Each addon's tests built
  the rows but never typed in one.

## Grouping recipes by profession
Lines: skillLineID|SKILL_LINE_PROFESSIONS|ProfessionOf
Check: Every skill line a recipe can carry has a name in
  `Recipes.SKILL_LINE_PROFESSIONS`, Cooking's 2939 and First Aid's 2942 as
  well as the nine main lines. Test with a recipe saved under the second
  line, not only the classic one.
Why: Recipes read in Forever's Cooking window carry 2939, which the table
  left out, so Cooking never showed under Keep in Stock by Profession
  (a player's report, 2026-12-05). Every test used 185.

## Giving a window back to UIParent
Lines: SetParent\(UIParent\)
Check: Right after `SetParent(UIParent)`, set the window's own strata
  again and `SetToplevel(true)`. The game hands a frame its new parent's
  strata, and UIParent's is MEDIUM. The test's fake `SetParent` must copy
  the parent's strata too.
Why: Split out of the one window, the main window sat on MEDIUM under the
  HIGH craft queue and a click could not bring it forward (a player's
  report, 2026-12-05). The craft queue, mail list and sell list already set
  theirs back.
## Running a game window's own click handler
Lines: MailFrameTab_OnClick|_OnClick\(|:Click\(\)|\.Click,
Check: Our code never runs a game window's tab or button handler when that
  window already shows what we want, and never in controller mode: those
  handlers hand the controller's focus over, and from our code that focus
  carries our name. `tools/test_mailgamepad.lua` holds the Send Mail tab to it.
Why: Filling a mail clicked the Send Mail tab for the player; with a
  controller, jump and interact stopped once the mailbox closed (2026-12-05).
## Reaching the one Settings window from an addon
Lines: OneSettings\.Window|OneSettings and ns\.OneSettings
Check: The window belongs to the copy of OneSettings.lua that draws it
  (`OneSettings.Drawer().api`), often another addon's. Ask that copy's
  Window, never this addon's own, and test it with another copy drawing.
Why: Picking a longer list under Your Lists grew the page but not the
  scroll when Butler drew the window, so the last rows could not be
  reached (Discord, 2026-12-05). Tests had only one copy loaded.

## One price and many of it (Tradeskills)
Check: When Prices:GetValue changes whose price wins, the cost of many (Prices:GetCostFor) and the age shown beside it follow the same pick. Test a craft that needs two or more of the material.
Why: With TSM's or a guildmate's newer price in use, one cost that price and two or more went up your own older book (2026-12-06).

## A run of crafts priced up the listings
Files: ^Logic/(Queue|Cost)\.lua$
Check: Only the units still to buy go up the auction listings (Cost:CostOfMany, Prices:GetCostFor). Owned ones cost what they do in one craft. Test ten crafts with everything in the bags and a listing at hundreds of gold past the fair ones.
Why: The Queue tab priced owned materials up the listings into a joke one and showed a loss of 11,979g (2026-12-27).

## A price written after the auction house shuts
Files: ^Data/(Scanner|Auctions)\.lua$
Lines: AtNeutralHouse|GetPriceTable|GetPriceKey|isAuctionHouseOpen|CancelScan|ReadWaitingSnapshot
Check: A scan stopped by closing the house keeps its rows after
  `isAuctionHouseOpen` is false. They go to the house the scan was sent at
  (`Scanner.scanHouse`, held as `keepingHouse` while the house shuts), and
  a quick scan's snapshot asked for at another house is never read
  (`Scanner:SnapshotFromElsewhere`). `tools/test_goblinclosed.lua` must pass.
Why: A goblin house's scan cut short by closing was written into your
  side's prices (a bug pass, 2026-12-10).

## Opening a window at a place
Lines: _SHOW"|UI:Show\(|OpenWithShop|WindowAt|StaysClosed|DockedHere
Check: Anything that opens Tradeskills, its drawer, craft pane or mail list
  at the auction house, a profession or the mailbox asks `UI.WindowAt` for
  that place first, and Stay Closed means nothing of ours shows there, even
  with another setting on or the one window docked there on another addon.
  `tools/test_stayclosed.lua` and `tools/test_queuemaildock.lua` must pass.
Why: "Open By Itself At:" Vendors opened the window at the auction house
  past Stay Closed, and the mail list showed beside the one window opened
  on Butler at the mailbox (a player's report, 2026-12-10).

## Something in a window's top right corner
Lines: "TOPRIGHT"|SetRoom\(
Check: In the glass look the gems sit inside the window's top right
  corner, not on its rim. A button or tab there starts
  `Glass.GemRoom(frame)` in from the right edge (in line with the gems at
  `Glass.GEM_Y` for a button), and goes back where it was when the gems
  are put away inside the one window.
Why: The glass gems sat over Butler's Bags button and Equipment's Settings
  tab (2026-12-10).

## A see-through color out over the world
Lines: "header"|hanging
Check: In the glass look `header`, rows and hovers are faint tints made to
  lie on a window. A piece that hangs outside the window (a hanging tab)
  needs a solid key such as `window` under any tint.
Why: The picked hanging tab was painted `header`, and the world showed
  through Butler's Your Bags tab (2026-12-10).

## A wrapper over a game call
Lines: \.SetClampRectInsets = |\.Set[A-Z][A-Za-z]+ = function
Check: Code that wraps a frame's Set call so it changes what the game gets
  also wraps the matching Get, so the Get answers what the Set was given.
  Read, changed and set back, the value must stay the same.
Why: The glass look added the bar's room to every clamp inset set, but
  the game's GetClampRectInsets answered with the bar in it. Butler reads
  the insets and sets them back, so each visit to Butler moved the one
  window's highest spot one bar further down (2026-12-10).

## An event taken as proof of what the player did
Lines: ITEM_LOCK_CHANGED|GetMouseFoc|UI_ERROR_MESSAGE
Check: An event the game fires for many things (an item lock, an error
  line) says one of them happened only with a second witness from the same
  moment: the spell that went out, the button under the mouse, our own
  button's click. Where the mouse is read, our own buttons are thought of
  too: they are not bag buttons.
Why: An item locked by a move was taken as a Disenchant's target, and a
  refusal a few seconds later marked it as never disenchantable for good.
  A refusal after a click on the tab's own Disenchant button was never
  learned, because the mouse was on our button (2026-12-12). A vendor's
  "doesn't want that item" saved the slot under the mouse when the answer
  came, after the mouse moved or during Sell Marked's run; now the item is
  noted at the click (`Vendor:NoteOffered`, 2026-12-14).

## A quiet search that fills the browse results
Lines: SearchForItemKeys|SendBrowseQuery|SearchForFavorites
Check: The game keeps one set of browse results. A search nobody clicked
  for stays home while results the player is looking at are on show: a
  search of their own, or the favourites the Buy tab brings up as the
  auction house opens (`CheckAhead:KeepsResults`).
Why: The quiet check of the whole Sell list replaced a list's Search All,
  and then the favourites on the Buy tab (2026-12-12).

## Something of Blackthornes UI's read as a frame shows
Lines: rawget\(_G, Glass\.BAR\)|BlackthornesUIBar
Check: Blackthornes UI loads after the five, so its bar is not built when
  a panel open at login is. What is read from the bar is read again once
  the world comes in, and when the bar shows, hides, changes size or is
  moved (Unlock Bar: a drag ends in SetPoint and fires no OnSizeChanged).
  Only a bar along the screen's top keeps windows below it.
Why: Panels open at login were built before the bar, so nothing held them
  below it until they were closed and opened again (2026-12-12).

## A player's search refused for a scan
Lines: isScanning|SearchWouldCutShort
Check: A search the player clicks waits only for a scan it would cut short
  (`Scanner:SearchWouldCutShort`): a page-by-page sweep, or the Scan
  button's scan, which can turn into one. The auto scan's quiet quick scan
  reads its own rows, so a search goes out beside it.
Why: A list's Search All was refused all through the quiet quick scan,
  with a chat line only, so the Buy tab stayed empty on the first visit of
  a session (2026-12-13).

## A search the player clicked for
Lines: SearchForItemKeys|SendBrowseQuery|key = "ui-search"|SEARCH_WAIT|ANSWER_WAIT
Check: A search sent for a click waits its turn longer than the pause after
  the game drops a request (10 s), and is watched until its answer comes
  (`ShoppingLists.awaiting`): sent again, a few times at most, when the game
  drops a request, another search goes out first or nothing answers. A
  search that goes out later is the player's own and stays. One item's
  search (a row's Search, an Alt-click) is watched the same way
  (`ShoppingLists:Await`). Blackthornes UI's `AuctionSearch.LIST_CLAIM_WAIT` stays over
  `ShoppingLists.SEARCH_WAIT`. A row's search stops the wait for a list's
  answer (`ShoppingLists:StopAwaiting`): both queue as "ui-search", so a
  list's search sent again took the player's newer click's place.
Why: A list's Search All was sent once and never looked at again, and
  showed nothing until the auction house was opened again (2026-12-13).
  Sent again, it replaced a row's search clicked after it (2026-12-14).
  One item's search was still sent once and never looked at (2026-12-14).

## An auction house answer that names no request
Lines: ITEM_SEARCH_RESULTS_(UPDATED|ADDED)|COMMODITY_SEARCH_RESULTS_(UPDATED|ADDED)|AUCTION_HOUSE_BROWSE_(RESULTS_UPDATED|RESULTS_ADDED|FAILURE)|AUCTION_HOUSE_SHOW_ERROR|AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED|lastItemKey
Check: These answer every addon's and the game's own requests. Ask what
  happens when the answer is someone else's, comes late, twice or never.
  Results are read under the key they came for (AHBuys keeps every item
  search of the visit); an error is for the oldest ask still open.
  `tools/test_guard_ahanswers.lua` fails for a new listener until it is
  on its list with a test.
Why: A buyout went uncounted when another item's search answered between
  opening its listings and the click, and an error dropped the newest buy
  instead of the refused one (2026-12-14). The same kind as PRs 1781,
  1790, 1792 and 1797.

## What the game says about an item, saved
Files: Data/Vendor\.lua|Logic/Disenchant\.lua
Lines: vendorPaid|itemFacts|GetBuildInfo|ClientBuild
Check: A value the game gave (a sell price, what a vendor paid) keeps the
  build it came under (`b`), and one from another build is not used until
  it is seen again. Only its own file reads the saved table.
  `tools/test_guard_buildstamp.lua` holds both.
Why: Vendor prices from before build 71346 kept making losing vendor
  flips: the item facts first (PR 1794), then what a vendor paid in your
  own sales (2026-12-14).

## A name the game gave, saved
Lines: GetItemInfo|GetLocale|KnownName|ItemName
Check: An item name kept in the account-wide save keeps the language it
  was read in, and one from another language gives way to the game's own
  name once the client has it. `tools/test_itemnamelocale.lua` holds it.
Why: The Disenchanting tab showed French item names in an English game:
  the saved name was used before the game's (2026-12-21).

## Your own auctions up now
Lines: ownMin|GetOwnMinPrice|GetOwnCheapest|YourCheapest
Check: What is up now comes from this character's last reading of its
  auctions at this house (`Auctions:GetOwnCheapest`), not the scan's
  `ownMin` and not another character's reading (`GetOwnMinPrice`).
Why: A new listing was held to a cheaper one of yours that had sold or
  was cancelled while a dearer one stayed up (2026-12-14).

## A buy counted toward a list
Lines: OwnedWithBuys|last\.bought|BuyQuantity[.:]OnBought|View:OnBought
Check: A buy is counted once. Your own lists and the craft queue count a
  buy on its way to the mail (`AHBuys.OwnedWithBuys`); only the other
  account's lists add it in the view. What the buy box remembers from a
  search goes down with each buy (`BuyQuantity:OnBought`).
Why: Buying 12 of 20 from a list's Search All dropped the item while 8 were
  still needed, and Blackthornes UI's Buy tab offered 20 more after all 20
  were bought (2026-12-14).

## Tradeskills laid into the one window
Lines: TSTabs:(LayIn|HangStrips|Grow|Enter)|One\.Watch|glassTabsInside
Check: Every way in (the rail, Route, the swap gem's join, at the auction
  house or not) hears the one window dock (`TSTabs:HearDocks`), so the
  Auction House tab and the drawer follow a dock that comes after the
  window is in. In the glass look the tabs sit inside the one window
  (`TSTabs.GlassHang`), never hung below its foot.
Why: Joined with the swap gem from Full Window's own window at the auction
  house, the one window docked without the Auction House tab, and in the
  glass look the tabs and their glass hung off its bottom (2026-12-19).

## Reading a tab's widgets from outside its file
Lines: UI\.tabs\b|UI\.tabs\[|widgets\.\w+List
Check: A tab is built when it is first opened (`UI:NeedTab`), so code that
  reaches into one calls `UI:NeedTab(key)` first, and nothing leans on a
  tab's build having run at login.
Why: The Merchant's Favor crates were filled by the Deals tab's build, so
  building tabs late would have left Favors without them (2026-12-21).

## How many a craft makes, in words
Files: \.lua$
Lines: [Yy]ield.*Format|Format.*[Yy]ield|Each craft makes
Check: A yield is often an average (1.5 with Master Chef). Put it in words
  with `Profit.YieldText` and `%s`, never `%d`, which cuts 1.5 to 1.
Why: The Profit tab's hover said "Each craft makes 1." under a price marked
  x1.5, and SELLS was taken for an old price (2026-12-19).

## A scan's price that is held back
Lines: BrowseLow|FollowUpOwned|MAX_\w*FOLLOW_UP|REDRAW_TABS
Check: A price a scan holds back is searched afterwards, crafts and their
  materials first, and the open tab is redrawn when the answer comes. A
  limit on those searches never leaves the same items out every time.
Why: Only eight held items were searched after a page-by-page scan, so
  crafts kept old prices scan after scan (2026-12-22).

## A number guessed once and used for hours
Files: ^(Logic/Travel\.lua|Data/Travel\.lua|tools/make_travel\.py)$
Check: A guessed length (a ship's loop, a respawn) is never run forward for
  hours, since a small miss grows each time round. Take it from the client's
  tables, or stop using it after a while. A spot that stands for a thing (a
  sign for its ship) is checked against where the thing itself is.
Why: A zeppelin's loop was guessed at 270 seconds for 356, so its wait was
  wrong within the hour and sent a player the long way round (2026-12-23).

## A wait that checks only a row's state
Lines: \bAfter\(|NewTimer\(
Check: A timer on something that can be tried again checks which try it
  belongs to (a number or a table of its own), not only the state: the next
  try has the same state. A wait for a search's answer also ends when the
  auction house closes, since a search dropped there never answers.
Why: A refused buy's timer reset the row while the next try was being paid
  for, and Check Places stayed stuck after leaving mid-run (2026-12-25).

## A look at part of an item
Lines: ITEM_SEARCH_RESULTS|RecordPassive|Prices:Record\(|RecordEmpty|itemSuffix
Check: Listings found by one suffix's key or name are that suffix's alone.
  They never replace the item's count or average, its cheapest only moves
  for that suffix's own listings, and what they leave out is not sold.
Why: A check of one "of the Wolf" copy read as the whole item (2026-12-25).

## One field, one use
Lines: self\.[a-z]\w* = (self\.\w+ or )?\{
Check: Before a module keeps a table on itself, grep the file for that name.
  Two features that share one field break each other.
Why: The realm price notice and the list of who shared a scan both used
  `RealmPrices.heard`, so with the notice on, prices raised an error or the
  list was wiped (2026-12-25).

## Room above the Profit pane's price lines
Lines: SummarySkipped|LayoutSummary|ReagentRoom|summaryRoom|summaryOrder|summary:GetTop
Check: Measure to the first price line that shows, not to the top of the
  summary: hidden lines leave their room empty there. Draw the materials
  after the lines and the graph are settled.
Why: The default window listed no materials, only "+3 more materials", over
  several empty lines (2026-12-27).

## A random suffix in an auction key
Lines: SetItemKey|itemKey\.itemID|browseResult|minPrice|GetPrice\(|:Price\(|SearchForItemKeys|MakeItemKey
Check: "of the Monkey" is part of the key (`itemSuffix`), so a price asked by
  item ID alone is every suffix's together: ask by the suffix too. A key's
  own card (`SetItemKey`) leaves the random stats out: show the card of
  `C_AuctionHouse.GetItemKeySampleLink(itemKey)`, as the game does. A list
  of finds goes by the suffix too, and a search by a suffix's key is no look
  at the whole item (`Scanner:KeySearchSent`).
Why: Every suffix showed one mixed value, and our auction house's hovers had
  no stats (2026-12-28).

## Selling or using up what the bags hold
Lines: UseContainerItem|/use %d|QueueActions:Slots|GetMarks\(
Check: Anything that sells, breaks or mails bag items leaves what the player
  keeps, by list (`QueueActions:ButlerKeeps`), by number
  (`SisterKeeps:NumberHeld`) and by bag slot (`SisterKeeps:KeepsCopy`), aims
  at a slot that may go, and its words count stacks as stacks.
Why: Sell Marked asked only Butler's lists, so it offered 11 bandages while
  Butler kept 20, and called one stack of 11 "11 stacks". It also missed
  Keep For Now, equipment sets and buybacks (2026-12-29).

## A row or a price kept by item number
Lines: IndexBags|PostPanel\.(KeepSteady|HoldOrder)|RowKey|LineCopy|GetChosenPrice
Check: Copies of one item with different random suffixes are different rows.
  What a Sell row keeps goes under `Posting.RowKey(itemID, link)`, and a call
  for a row takes its copy (`Posting.LineCopy`). A keep is one number for the
  item, shared by its rows. When a call starts to take a copy, every file
  that calls it is changed too.
Why: Two swords, of Strength and of the Monkey, showed as one row, and a price
  typed for one was used for the other (2026-12-30). Then Logic/Butler.lua
  still asked for the typed price by item number and missed it (2026-12-31).

## A list column that only shows with a switch on
Lines: \w+Only = true
Check: The Columns menu knows the rule too (`Columns:Follow` in
  UI/Columns.lua), so it never ticks a column the list leaves out, and a
  tick turns on what the column needs.
Why: Time, A day and Gold/hr were ticked in the Profit tab's Columns menu
  with their switches off, and ticking them did nothing (2026-12-31).
