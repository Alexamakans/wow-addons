# Changelog

Changes to the packaged addons (`scripts/package.sh`), newest first. Before packaging
a new version, add a `## Version N (date)` section at the top: the package takes its
version from the first one.

## Version 4 (2026-11-15)

**EmoteWheel** (new)
- Hold a key (bind it under Keybindings > EmoteWheel) for a ping-style wheel of emotes, release over one to do it. Tap the key instead and the wheel stays open for a click.
- `/emotewheel`: choose 1 to 16 emotes from all of the game's emotes, and their order.
- With the wheel on a modified key (Shift+Mouse5) and the ping on the plain key (Mouse5), the game does both. `/emotewheel` offers **Fix**: EmoteWheel takes over the ping on Mouse5, only while Shift is up. **Undo** puts the binding back.

**ProfessionPlan** (new)
- `/prof`: the cheapest way to level a crafting profession, step by step, priced from AuctionValue, with the recipes to learn and the ranks to train on the way. Knows every recipe, including the ones you haven't learned.
- A Make money tab: profit per craft for every recipe and how many the auction house lists.
- [Queue] hands crafts to CraftPlanner's queue.
- Reagents you can craft (bolts and the like) cost the cheaper of buying and crafting, and what crafted items sell for is taken off a route's cost (options as in CraftPlanner).
- Crafting a reagent of the same profession counts towards skill: a step crafts its bolts when the extra points make leveling cheaper, and [Queue] has CraftPlanner craft them too.

**CraftPlanner**
- `CraftPlannerAPI` gains `Knows(recipeID)` and `Enqueue(recipeID, count, craftItems)`, for ProfessionPlan.

**FlightETA** (new)
- Shows how long a flight path takes: on the flight map's destination tooltips, and as a countdown bar while flying.
- Learns from your own flights, leg by leg, so a trip with stops is known once each leg has been flown. Accounts for Frequent Flier (20% faster), and picks up a flight where it left off after logging out.

**AuctionTooltip** and **GlobalInventory**
- New option to show their tooltip lines only while Alt, Ctrl or Shift is held (**Show prices** / **Show counts**; the default is still Always). Without the key, the tooltip says "Hold Alt for details", once even when both addons use the same key. Pressing the key while hovering shows the lines straight away.

## Version 3 (2026-11-14)

**MouseTooltip**
- New option, **Default position in combat** (off by default): while you are in combat, tooltips appear in the game's usual place instead of at the cursor. Also `/mtt combat`.

## Version 2 (2026-11-14)

**AuctionValue**
- Full scans no longer try to load thousands of items at once. Most items are now priced straight from the auction data. Only weapons and armor are loaded, since only they can have a random suffix ("of the Bear"), and they load 100 at a time.
  - Fixes the "Loading items" count bouncing up and down near 2,000 and only ending after a 60-second timeout.
  - Fixes scans saved as incomplete because of that timeout.
  - Fixes item tooltips flashing "Retrieving item information" during and after a scan.

## Version 1 (2026-11-14)

First packaged version, with these addons: AuctionTooltip, AuctionValue, BuffGlow,
CraftPlanner, Fishing, Gathering, GlobalInventory, MailStash, MouseTooltip, Notes,
PartyPlates, QuestieQuiet, RankCheck, ThreatPercent, TrackedQuestMap, TrainerPlan and
VendorFinder.

**AuctionValue**
- The Scan button is visible. It was hidden behind the window's border, and now sits under the auction house window, in line with the Buy/Sell/Auctions tabs.
- A progress bar next to the button shows what a scan is doing: waiting for the server, reading auctions, loading items, saving.
- If the server never answers a scan, or the window closes before it does, the next scan is possible after 10 seconds instead of 15 minutes.

**Notes** (new)
- A notepad window, opened with `/notes`, a key binding, or Esc > Options > AddOns > Notes.
- An Account note shared by all your characters, and a note for each character. The Character tab can show and edit any of your characters' notes.
