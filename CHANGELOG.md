# Changelog

Changes to the packaged addons (`scripts/package.sh`), newest first. Before packaging
a new version, add a `## Version N (date)` section at the top (or rename `## Unreleased`): the package takes its
version from the first one.

## Unreleased

- **CraftPlanner**: queued enchants now list their reagents to buy, collect and send. Enchanting recipes weren't remembered before because they don't make an item; open Enchanting once to pick them up.
- **DisenchantValue**: disenchant your tagged items one press at a time. Tag them with a tag named **DE** in ItemTags, then make a macro with `/click DisenchantValueNext`, or bind a key under Key Bindings > AddOns > Disenchant next tagged item: each press disenchants the first green, blue or purple weapon or armour in your bags with that tag (pick another tag under Esc > Options > AddOns > DisenchantValue > Disenchant tag). Items locked with ItemLock are skipped, and if the cast fails the item is left alone. It can't move on to the next item during combat. Needs ItemTags.
- **DisenchantValue**: the auction house's Disenchant tab hid items above your Enchanting skill by Classic's rules, but in WoW Forever any enchanter can disenchant any item. It now lists every profitable item, and the **Show all** tick and its option are gone.
- **KillOnSight**: the mid-screen warning now says who tagged the player and why, one line per list that has them ("by you: ganked me at the flight path").
- **LeashList**: a new addon. A list of the mobs chasing you, with about how many seconds until each one gives up. The most time left is on top, so the first number is how long to keep running, and numbers go from red through yellow to green as a mob gets close to giving up. Move it in Edit Mode. The game doesn't share the real timer, so it's an estimate from the times players measured in Classic.
- **LootTracker**: a **gold per hour** bar for farming: what this session has earned per hour and in total (money plus the items you received), at auction prices and if you sold every item to a vendor, how long you've been at it, and your free bag slots, orange when nearly full and red when full. It's a small panel with icon buttons, moved in Edit Mode, where it snaps to the grid and to other frames like Blizzard's own. The clock starts with your first loot, pause stops it for a break, reset starts over, and the count survives a /reload. Turn it on with `/lt bar` or in Esc > Options > AddOns > LootTracker.
- **QuestMap**: type `/way 45.2 63.8` to put the map pin at those coordinates, with the arrow pointing to it. It goes on the world map you have open, or else in the zone you're in; name a zone to use that one (`/way Westfall 45 63`). `/way clear` removes it.
- **SellAndRepair**: a new addon. A **Sell junk** button below every merchant window sells your grey items, and items tagged **Vendor** in ItemTags, in one click; hover it to see what it will sell. Items locked with ItemLock are never sold. Repairs happen on their own when you open a merchant who repairs. Esc > Options > AddOns > SellAndRepair can make selling automatic too (off at first: a merchant buys back only your last 12 sales), turn off the repairs, or pick another tag to sell.

## Version 22 (2026-12-20)

- **DisenchantValue**: the auction house's Disenchant tab now looks like part of the auction house instead of a dark panel laid over it: the window's own background, auction house lists with striped rows and column headings, the window title reads Disenchant, and Show all and Buy cheapest sit on the bottom row beside your money.
- **DisenchantValue**: green weapons of item level 21 to 30 were valued as if they disenchanted into Lesser or Greater Astral Essence; they give Greater Magic Essence. Green weapons from item level 51 also had slightly wrong dust and shard chances. Your own recorded disenchants were not affected.
- **DisenchantValue**: shows the worst and best a single disenchant can turn out: a **Profit worst / best** line in the tooltip (just **Worst / best** values when nothing is compared), and **Worst** and **Best** columns in the auction house's Disenchant tab. Click either heading to sort by it: Worst puts the safest buys first.
- **DisenchantValue**: a **Refresh** button in the auction house's Disenchant tab. It searches every listed item and every material they disenchant into, one at a time, so costs, values and profits are from right now instead of your last scan. Click **Stop** to stop. Refreshed material prices also show in tooltips until your next scan.

## Version 21 (2026-12-20)

- **DisenchantValue**: many items had no disenchant lines in their tooltip and never showed in the Disenchant tab, such as Cadet Vest of the Wolf, because the game files the addon was built from leave them out. What an item disenchants into is now worked out from the item itself in game.
- **AuctionValue**: the auction house's Auctions tab shows what your auctions add up to, left of Cancel Auction: **Sold** (on its way to your mail), **Listed** (still up, at their buyout) and **Total**.
- **DisenchantValue**: a **Disenchant** tab at the auction house (needs AuctionValue). It lists what is worth more disenchanted than it costs, most profit first, from your last scan. Click an item to see its auctions right now with the profit of each, and **Buy cheapest** buys the cheapest profitable one, one per click, moving on to the next item when one runs out. Click the **Profit** or **ROI** heading to sort by most profit or by best return on what you pay. Only what your Enchanting skill can disenchant is listed; tick **Show all** for everything.
- **AuctionValue**: other addons can now list the items in your last scan (DisenchantValue's Disenchant tab uses this).
- **SkyborneNodes**: opening the world map in combat gave "Interface action failed because of an AddOn". Fixed.
- **ErrorLog**: keeps the game's taint log on, so the cause of every "Interface action failed because of an AddOn" is written to Logs\taint.log in the game folder for whoever fixes it. **Keep the taint log on** in the options (on by default) turns this off.
- **QuestMap**: "Interface action failed because of an AddOn" could still show up, mostly in combat, after you had looked at the continent or world map. QuestMap's zoomed-out markers no longer upset the map's own quest markers.
- **LootTracker**: in a group, items others won counted as drops, with no way to see what you got yourself. Now what you actually received (items you took and rolls you won) is counted apart: the bottom line, each source and its tooltip show "you got", and an item shows "(got 2)" when you received fewer than dropped. Counted from this version on.
- **LootTracker**: the window is 20% bigger, and its totals read more easily: "Dropped" and "You got" side by side with the loot count apart on the right, at the bottom and above a source's loot (its per-loot value is in the source's tooltip).
- **LootTracker**: mobs looted in dungeons and raids showed as "npc:10812", because the game hides their names from addons there. Their names are now looked up from the game's own memory of mobs you've seen, old entries included; a name it can't find shows where it was looted, like "Stratholme: mob 10812".
- **QuestieQuiet**: the game doesn't let addons hide single chat bubbles in dungeons and raids, so Questie's bubbles still showed there.
  - **New controls**:
    - **No bubbles in dungeons** in the options (off by default): turns party and raid chat bubbles off while you're in a dungeon or raid, and back on when you leave.
- **AuctionValue**: shopping lists. Make named lists of whatever you want to buy, with how many of each you want; each line shows how many you have and what the rest would cost. Lists are shared by all your characters.
  - The panel that docks to the auction house is now AuctionValue's **Shopping** panel (it was CraftPlanner's "Craft Queue" panel). It lists your lists' items together with CraftPlanner's craft queue buys: click a row or **Next** to open its buy page, as before. A list and the craft queue add up, what you own counts once, and a merged row costs what buying them all at once does.
  - Purchases waiting in the mail only count with GlobalInventory on.
  - **New controls**:
    - A picker at the top of the `/av` window: **Prices**, each list, or **New list…**. In a list: type an item's name to add it, type how many you want, right-click a line to remove it; **Show at AH**, **Rename** and **Delete** at the bottom.
    - Right-click an item in **Prices** to add it to a list.
    - `/av list <name>` opens a list.
    - **Merge rows per item** in the options and as a **Merge** tick on the Shopping panel (on by default): one row per item, or a row for each list and the craft queue.
- **CraftPlanner**: the craft queue's buys now show in AuctionValue's Shopping panel at the auction house, so AuctionValue is needed for it.

## Version 20 (2026-12-16)

- **Fixed**: two addon windows open at once (say LootTracker and KillOnSight) showed through each other. Every addon window now comes to the front when you open or click it.
- **Fixed**: after CraftPlanner's "Change amount" or DisenchantValue's typed "Use mine after", other popups' text boxes (the game's and other addons') could only take digits until the next reload. All addons now ask their questions through one shared popup that resets this.
- **Money and times look the same in every addon.** An unknown price is always a grey "?", gains and losses are green "+" / red "-" (CraftPlanner's profit now shows the "+"), and "how long ago" reads the same way everywhere ("5 minutes ago"; "5m" in AuctionTooltip's brackets).
- **Windows remember where you drag them** in every addon: now also ItemLock, ItemTags' tag list, TrainerPlan, the FlightETA map, EnemyCursor's cursor picker and the BuffGlow and RankCheck lists. All addon windows are now built by one shared piece of code, so they look and behave the same.
- **Minimap buttons** for every addon with its own window: AuctionValue, EmoteWheel, FlightETA, GlobalInventory, ItemLock, ItemTags, KillOnSight, LootTracker, Notes, ProfessionPlan, PvPLog, TrainerPlan and VendorFinder. Click to open or close the window, right-click for the options, drag to move it round the minimap. Each starts at its own spot so they don't overlap. FlightETA's shows the flight master pin from its world map, PvPLog's your faction's crest.
  - **New controls**:
    - **Show minimap button** in each of those addons' options (on by default).
- **GlobalInventory**: the minimap button is redrawn: a round icon, centred in its ring, on a dark backing.
- **ItemLock**: the locked items window is bigger and has a search box.
- **ProfessionPlan**: the Level tab has **Total cost** (gold for the step's materials), **Sold at** (vendor or which auction price) and **Crafted value** (what the crafted items sell for) columns, and the cost column is now **Profit** (green + or red -). A locked route no longer asks you to learn recipes you've learned since locking it. The window is wider.

## Version 19 (2026-12-15)

- **MailStash**: after you send a mail, the To: box keeps the name you just mailed (selected, so typing a new name replaces it).
  - **New controls**:
    - **Keep last recipient** in the options (on by default).

## Version 18 (2026-12-15)

- **QuestMap** (was TrackedQuestMap; the folder keeps its old name, so your settings carry over): quest markers now show on the continent maps and the map of the whole world too, not only on zone maps. Hover one for its objectives, click it to follow the quest. With **Only tracked quests** on, only those quests get markers there too.
  - **New controls**:
    - **Quests on zoomed-out maps** in the world map's filter menu and the options (on by default).
    - `/qm` replaces `/tqm` (which still works); `/qm zoomed` toggles the new option.
- **DisenchantValue**: the Disenchant line shows how much more or less disenchanting gives than selling the item, e.g. `(-1g 13s)`. The label and the difference are green for profit and red for loss.
  - **New controls**:
    - **Compare with** option: the item's sell price (the default, using the addon's sell options), its vendor price, or nothing.
- **AuctionValue**: the neutral auction houses (Booty Bay, Gadgetzan, Everlook) keep their own prices, apart from your faction's.
  - **New controls**:
    - **Neutral AH** tick, bottom right of the `/av` window, shows the neutral prices.
- **AuctionTooltip**: Neutral now and Neutral 7d lines, once you've scanned or searched at a neutral auction house.

## Version 17 (2026-12-15)

- **DisenchantValue** (new): shows what an item is expected to be worth if you disenchant it, in its tooltip. Hold the details key for each material's chance, amount and price. A `+` means some materials have no price yet; `?` means none do. Odds start as Classic's community table and switch to your own results once you've disenchanted enough items of a kind. Prices come from AuctionValue.
  - **New controls**:
    - Options: **Show in item tooltips**, **Show prices** (always, or only while Alt, Ctrl or Shift is held), **Show the breakdown**, and the price options below.
    - **Use mine after**: how many of your own disenchants of a kind before your results replace the Classic odds (10 to 1000 in tens). **Type a number** sets any number.
    - **Forget my disenchants** clears what it has learned.
- **Prices, every addon that values items**: AuctionTooltip, LootTracker, CraftPlanner and ProfessionPlan now offer the same price options. Your old choices carry over.
  - **New controls**:
    - **Sell price**: vendor, or the auction house's current or 7-day low, median or high.
    - **Use vendor when higher** and **Take off the AH cut** (both on by default). With the cut on, auction values are 5% lower than before.
    - **Buy price** (CraftPlanner, ProfessionPlan): the same auction prices, or the actual listings for the amount you need. CraftPlanner gains the listings choice.
    - **Routes: count sales** (ProfessionPlan) replaces the old "crafted items are sold" choice.
- **AuctionTooltip**: the "AH value" line is now "Value" and follows the price options above (it used to always be the 7-day median). A grey "(vendor)" shows when the vendor price is used.
- **Options pages**: long option names were shortened so the game no longer cuts them off with "...". The full explanation is in each option's tooltip.

## Version 16 (2026-12-14)

New controls are listed under **New controls** in each addon's entry.

- **LootTracker** (new): keeps every loot window you open, per mob, chest, herb, fishing spot or container, with item counts, drop chances and value (vendor or AuctionValue prices). Filter by item type (the auction house's own categories, every one listed, plus Other for items it has none for), quality, source kind and money, and weigh any auction price against the vendor price.
  - **New controls**:
    - `/lt` opens the window. Search by source or item in its search box.
    - Filter menus for item type, quality, source kind and money, and a price-source menu, in the window.
    - **Right-click a source** to forget it.
    - **Right-click an item** to remove it from that source's drops.
- **BuffGlow**: a buff list. Untick buffs that shouldn't glow, or switch to glowing only for the ones you pick. Buffs you ignored before carry over.
  - **New controls**:
    - `/bfg list`, or the **Buff list** button in Options, opens the list.
    - In the list: a **Glow** tick per buff, a name box with an **Add** button (Enter works too; a pasted spell link is fine), a **Remove** button per name, and a button switching between "all except unticked" and "only ticked".
- **RankCheck**: a spell list. Leave spells unchecked, or check only the ones you pick.
  - **New controls**:
    - `/rankcheck spells`, or the button in Options, opens the list. It works like BuffGlow's (tick, Add, Remove, mode button).
- **FlightETA**: flight masters on the world map's continent and zone maps. Undiscovered ones show greyed out when "Show undiscovered flight masters" is on. Druids also see Nighthaven's druid-only flight masters, in orange. Stops the game lists with no flight master to discover (the Eastern Plaguelands towers, and Nighthaven for non-druids) are left out.
  - **New controls**:
    - **Show flight masters on the world map** option (on by default).
    - **Hover a pin** for its name, and whether it's undiscovered or druid-only.
- **KillOnSight**: one list per ruleset and faction. Your old list goes to the first character you log in with. Battle.net friends on the other faction no longer swap lists with you. Works alongside friends still on older versions.
  - **New controls**:
    - `/kos import-old` copies the old list to another character.
- **PvPLog**: kills, deaths and assists, and the log window, are per ruleset and faction. Past fights are sorted into theirs automatically.
- **Notes**: same-named characters on different rulesets no longer share a character note. Existing notes carry over.

## Version 15 (2026-12-13)

- **PvPLog** (new): keeps a log of your world PvP fights. Hover an enemy player to see your kills, deaths and assists against them and when you last fought; `/pvplog` opens the log. Nothing is recorded inside instances.
- **EnchantConfirm** (new): a "Skip confirm?" tick left of the Enchant button in the profession window. Tick it to replace an item's enchant without the "replace this enchant?" question.

## Version 14 (2026-12-13)

- **CraftPlanner**: the "Characters whose items are used" option is now called **Draw from**. Hover a character's name in it to choose Always or Never for just the character you're logged in as, instead of the account-wide tick.
- **ProfessionPlan**: `/pp` opens the window (`/prof` still works).
- **PartyPlates**: its short command is now `/pplates` (`/partyplates` still works), since `/pp` went to ProfessionPlan.

## Version 13 (2026-12-06)

- **ProfessionPlan**:
  - A scroll button next to the chat-link button in the profession window opens the plan on that profession.
  - The profession list shows only your character's professions, and is wider.
  - [Queue] also works on recipes you haven't learned yet, so CraftPlanner can buy the reagents first.
  - An **Excluded** button lists the open profession's excluded recipes: untick one to let routes use it again (Options has every profession's).
  - A **Lock** tick keeps the shown route as it is, so new prices, skill-ups and exclusions don't re-plan it.
  - Two ticks choose which recipes routes may use besides the ones you know: trainer recipes and recipe items.
  - The "fewer crafts" setting is a slider from Off to 10g, and you can also type an amount.
  - The window is larger and redone: profession icon, Level up / Make money tabs, column headings, striped rows, clearer messages, and a tooltip on every control.
  - Fixed errors when the skill is maxed or no recipe can be used.
- **GlobalInventory**: hovering the gold in your bags lists each character's gold (same realm and faction) with the total; the search window's gold total counts the same characters. Can be turned off in Options.
- **MailStash**: the default "To:" is saved per character instead of being shared, so each character keeps its own.
- **CraftPlanner**, **GlobalInventory**, **MailStash**, **Notes**: character lists are sorted A to Z everywhere. MailStash now sends to its destinations in that order.

## Version 12 (2026-12-02)

- **EnemyCursor** (new): while the mouse is over a player of the other faction (in the world or on their portrait), the cursor changes to one you pick, crosshairs by default, or another such as the sword, the magnifying glass or your own image. Out of range it shows the "can't" version, as the game does. A "No flicker" option lets the game draw the cursor itself (`/enemycursor`).

## Version 11 (2026-11-28)

- **RangeTint**: the icon turns red at the same moment as the keybind, instead of a moment later. Also tints the buttons of Bartender4 and other bar addons built on LibActionButton-1.0.

## Version 10 (2026-11-28)

- **SkyborneNodes** (new): for Skyborne characters, puts leylines (Alliance) and elemental convergences (Horde) on the zone maps. It learns them as you play: hovering a node marks it as seen nearby (a dimmed pin), and Read Leyline or Skysight confirms it. Right-click a pin to forget it (`/skyborne`).
- **EmoteWheel**: up to 4 wheels, each with its own key (Shift or Ctrl). A slice can now be a `/e`, `/say` or `/yell` line as well as an emote. A character can have its own wheels instead of the shared ones.
- **ItemTags**, **ItemLock**: fixed right-clicking bag items being blocked (at the bank, too) after ItemTags was loaded.
- **Notes**: Ctrl+Backspace stops at a line break instead of deleting across lines. Opening the window from a key or macro no longer types that key into the note.

## Version 9 (2026-11-22)

- **ItemTags** (new): tag items with a plan (Crafting, Vendor, AH, or your own tags) and they get a border in the tag's colour in your bags and bank. Click the note button beside the bag sort button, pick a tag and click items to tag them. Tags can be renamed, recoloured, added and deleted (`/itemtags`).
- **ItemLock**: padlocks and Alt+click also work in the bank. Its bag code now lives in the shared helpers.
- **SellPriceEach** (new): for a stack, the tooltip's vendor sell price also shows the price of one item, faded, e.g. `Sell Price: 1s 20c (20 x 6c)`.

## Version 8 (2026-11-20)

- **KillOnSight** (new): tag players as kill on sight. A tagged player's nameplate gets a bright border, a pulsing glow and a bigger size, with a warning sound and raid-warning text when they show up. Their tooltip says who tagged them and why, and where and when they were last seen. Tag or untag from any player's right-click menu or `/kos add`. Lists are shared with Battle.net friends and guildmates who run it; `/kos` opens the list window.
- **ItemLock** (new): Alt+click an item in your bags to lock it. Locked items get a padlock and a tooltip line, and right-clicking one at a vendor does nothing, so it can't be sold by accident. `/itemlock` lists locked items to unlock them.
- **ZoneInfo** (new): hovering a zone on the world map shows its level range next to its name, e.g. **Durotar (1 - 14)**, coloured by faction (Horde red, Alliance blue, contested yellow).
- **CraftPlanner**: the tracker and the auction house shopping list include what your other characters need to buy, leaving out soulbound items. The price sits on the item name's line so it no longer overlaps.
- **MailStash**: the mail panel's two send buttons are full width, labelled "Send to <name> (mails)", with a one-line status.
- **CraftPlanner**, **Notes**: arrows that the game font can't draw are replaced.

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
