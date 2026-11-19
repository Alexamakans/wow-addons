# Changelog

Changes to the packaged addons (`scripts/package.sh`), newest first. Before packaging
a new version, add a `## Version N (date)` section at the top (or rename `## Unreleased`): the package takes its
version from the first one.

## Unreleased

- **ItemLock** (new): Alt+click an item in your bags to lock it. Locked items get a padlock and a tooltip line, and right-clicking one at a vendor does nothing, so it can't be sold by accident. `/itemlock` lists locked items to unlock them.

## Version 7 (2026-11-17)

- **RangeTint** (new): action button icons turn red while your target is out of their range. The colour is set in the options.
- **FlightETA**: route planner. `/flighteta` (or `/feta`) opens a resizable continent map: right-click a flight master for the start, left-click one for the destination. It shows the game's own route, each leg's time, the total and the price, with a [Frequent Flier] link and a check or cross for whether you have it; hover a `~` estimate for why. Routes and your discovered flight masters are learned when you open a flight map. Option to show undiscovered flight masters, greyed out.
- **FlightETA**: the in-flight bar shows `0:48 so far` for a trip not timed yet. Flights are now logged (last 10,000) for features to come.
- **ProfessionPlan**: recipe data updated for the game's 2026-11-13 patch: five bags need one more cloth, 19 recipes turn grey sooner, Tanning Rack is learnable at 125, and new vendor prices.

## Version 6 (2026-11-16)

- **VendorFinder**: fixed a Lua error the first time `/find` opened the window in a session.
- **Notes**: fixed a Lua error the first time the notes window opened in a session.

## Version 5 (2026-11-15)

- **AuctionTooltip**, **GlobalInventory**: pressing the "show only while held" key also updates a tooltip opened by clicking an item link in chat.
- **BuffGlow**, **FlightETA**: no more "Auras cannot be accessed when secret" Lua error when the game hides buffs from addons.
- **EmoteWheel**: **Fix** no longer removes the ping from Mouse5, so pinging unit frames works again. It takes the ping off only while Shift is held, outside combat. An earlier Fix is undone automatically at login.

## Version 4 (2026-11-15)

- **EmoteWheel** (new): hold a bound key for a ping-style wheel of 1 to 16 emotes, chosen with `/emotewheel`. If the key is a modified ping key (Shift+Mouse5), **Fix** in `/emotewheel` stops the ping firing too.
- **ProfessionPlan** (new): `/prof` shows the cheapest way to level a crafting profession, priced from AuctionValue, plus a Make money tab. [Queue] sends crafts to CraftPlanner.
- **FlightETA** (new): flight times on the flight map and a countdown bar while flying, learned from your own flights.
- **AuctionTooltip**, **GlobalInventory**: option to show tooltip lines only while Alt, Ctrl or Shift is held.
- **CraftPlanner**: API additions for ProfessionPlan.

## Version 3 (2026-11-14)

- **MouseTooltip**: option to put tooltips in the default position during combat (`/mtt combat`).

## Version 2 (2026-11-14)

- **AuctionValue**: full scans load far fewer items, fixing the stuck "Loading items" count, scans saved as incomplete, and tooltips flashing "Retrieving item information".

## Version 1 (2026-11-14)

First packaged version: AuctionTooltip, AuctionValue, BuffGlow, CraftPlanner, Fishing,
Gathering, GlobalInventory, MailStash, MouseTooltip, Notes, PartyPlates, QuestieQuiet,
RankCheck, ThreatPercent, TrackedQuestMap, TrainerPlan and VendorFinder.

- **AuctionValue**: the Scan button is visible again, with a progress bar; a scan the server never answers can be retried after 10 seconds.
- **Notes** (new): `/notes` opens a notepad with an account-wide note and one per character.
