# LootTracker: development

For working on LootTracker in this repository. What it does is in [`LootTracker/README.txt`](LootTracker/README.txt), which ships with the addon. Design: [`docs/superpowers/specs/2026-12-14-loot-tracker-design.md`](../docs/superpowers/specs/2026-12-14-loot-tracker-design.md).

## Untested in game

1. `GetLootSourceInfo(slot)` returns the corpse or object GUID on Forever (no Blizzard caller there). Very likely works, even in dungeons: Stratholme corpses were keyed by NPC ID (2026-12-18), and there the target/mouseover fallback would have been secret. Without it, corpses fall back to a dead target or mouseover, and objects become "unknown".
2. NPC names: learned from target, mouseover and nameplates (`npc:<id>` names), so a corpse you looted without ever targeting or hovering it shows as `npc:<id>`.
3. Object names: the target name of the last `UNIT_SPELLCAST_SENT` (Opening, Herb Gathering, Mining), else the hover tooltip.
4. Skinning / Pick Pocket counted apart (`npc:<id>:<spellID>`): needs a cast that finished up to 1.5 s before the loot window, on a corpse already looted or a live mob.
5. Opened containers (`LOOT_OPENED` `isFromItem`) are named from the last `C_Container.UseContainerItem`; a right-click on a bag item goes through it.
6. Money: the `PLAYER_MONEY` gain while the window is open (and 1 s after), including group split shares.
7. Received items: `CHAT_MSG_LOOT` lines matching `LOOT_ITEM_SELF_MULTIPLE` / `LOOT_ITEM_SELF` ("You receive loot: %sx%d" / "%s" at 70938, GlobalStrings DB2), counted for the newest window (up to 15 minutes back) that dropped that item and hasn't given that many yet. Matching works in game (2026-12-20: non-zero "got" counts seen). Whether the text is readable inside a dungeon, and whether a won roll gives "You receive loot", is unchecked.
8. Dungeon names: on dungeon/raid maps `UnitGUID`/`UnitName` of NPCs are secret (`SecretWhenUnitIdentityRestricted`, API docs; matches every Stratholme source being unnamed, 2026-12-18), so names come from `ns.NpcName` (Core.lua): the tooltip of a made-up `unit:Creature-0-0-0-0-<id>-...` link, verified outside the dungeon; tried at loot time and when the window shows the source, saved when found, else `<zone>: mob <id>` from `data.where`. `GetRealZoneText` being readable there is assumed.
9. The window layout, the two toggle buttons and the forget popups (a source, or one item from a source via `Store:ForgetItem`, which keeps the loot count).
10. The Filter and Price menus: nested `CreateCheckbox` submenus, `CreateRadio`, and `SetEnabled(function)` on the vendor tick (all from Forever's UI source). Labels such as "(partly)" only update when the menu is reopened.
11. Filter tree: `C_AuctionHouse.GetAuctionItemSubClasses` away from the AH (pcall; empty falls back to the generated list), and the `AUCTION_CATEGORY_*`/`AUCTION_SUBCATEGORY_*` labels (used by the Camelot AH, English fallback). Filter names: `C_Item.GetItemClassInfo`, `GetItemSubClassInfo` (callers in `Blizzard_AuctionHouseUI/Shared`), `GetItemInventorySlotInfo` (`Camelot/Blizzard_AuctionData.lua`), and `C_Item.GetItemInventoryTypeByID` (`DressUpModelFrameMixin.lua`). Quality is saved from `GetLootSlotInfo` (5th return) when looted; items from before that use `C_Item.GetItemQualityByID`, nil while uncached (they then pass the quality filter).
12. Gold per hour bar (`Bar.lua`, `Clock.lua`): its numbers against a real farming session, the layout at 660x62 (the line ends at Pause and is cut short past it) (title, the line, Pause and Reset fitting), the bag colours, `C_Container.GetContainerNumFreeSlots` families, `PLAYER_LOGOUT` firing on `/reload` (the clock's last Tick before it), and the close button turning `showBar` off while a logout doesn't.

## Install

`LootTracker` is symlinked into the game's `_forever_/Interface/AddOns/`.

## Tests

```sh
luajit tests/run.lua          # from loot-tracker/
luajit shared/tests/run.lua   # from the repository root
```

## Detailed behaviour

- Saved: `LootTrackerDB.chars[<First Last>].sources[<key>] = { loots, copper, first, last, items = { [itemKey] = { n, k, g } } }` where `n` is the item count, `k` the number of loots it dropped in (drop chance = `k / loots`) and `g` how many you received (nil before 2026-12-18; `Store.Value(s, valueOf, true)` values only those plus money). `where[key]` the zone it was last looted in. `names[key]` labels, `vendor[itemID]` sell prices, `seen[guid]` (30 minutes) so a reopened corpse or a `/reload` isn't counted twice. The session view is the same shape, in memory.
- Source keys (`Source.lua`): `npc:<npcID>`, `npc:<npcID>:<spellID>`, `obj:<entryID>`, `item:<itemID>`, `fish:<zone>`, `unknown`.
- Item keys are `ns.ItemKey` (`"<id>"` or `"<id>:<suffix>"`), the same keys AuctionValue prices by.
- Values (`ns.Value` in `Core.lua`, on the shared `ns.Price.Sell`): vendor sell price (cached in the store when seen), or `AuctionValueAPI.Price(key, field)` for the `sellSource` (Now/7d low, median, high; a 7d price missing falls back to the same one now); an item without an AH price falls back to vendor. With `vendorWhenHigher` (default on) the vendor price wins when it beats the AH price; `ahCut` (default on) takes `floor(ah * 0.95)` off AH prices. Old `priceSource` migrates in `ns.MigrateSettings`: ahMed/best -> curMed, ahLow -> curLow, ahWeek -> weekMed, vendor -> vendor, unknown -> default; `ahCut` takes the old `vendorWhenHigher` (the cut used to apply only with it).
- Filters (`ItemFilter.lua`, pure, saved in `LootTrackerDB.filter`): items sit in the AH's category tree, `AHTree.lua`, a copy of `Blizzard_AuctionHouseUI/Camelot/Blizzard_AuctionData.lua` (same groups, filters and order; keep them in step). An item files under the deepest node whose filter matches (cloth cloaks match Cloth and Miscellaneous > Cloak; Cloak wins). Sub-class lists the AH asks `C_AuctionHouse.GetAuctionItemSubClasses` for come from it too, else from `ItemTree.lua` (`ns.ITEM_KINDS`, every { class, subclass, invType } in the game, generated by `scripts/gen-item-tree.py`). Items with no AH category go under an extra Other root by class. Node ids are paths (`armor/s2/t1`); `hidden[node]` true/false: the deepest rule on a node's path decides; setting a node clears the rules under it. `quality[q]`, `kinds[kind]` (`npc`, `spell`, `obj`, `item`, `fish`, `unknown`) and `money` sit beside it. `filter.tree = 2` marks rules in AH ids; `ItemFilter.Migrate` carries older rules (the "Equippable" tree) over kind by kind, hiding the highest nodes whose every kind was hidden. `ItemFilter.Apply` copies sources with only the shown items; loot counts stay.
- Gold per hour bar (`Bar.lua`, design `docs/superpowers/specs/2026-12-21-farming-qol-design.md`): its own saved store `LootTrackerDB.bar.store` (same shape as the others), fed through `ns.LiveStores()` by every loot hook while the clock isn't paused, and a clock `LootTrackerDB.bar.clock = { seconds, started, paused }` (`Clock.lua`). The clock starts on the first `LOOT_OPENED` after a reset, adds `GetTime()` deltas between Ticks (every refresh, every 5 s while shown, and `PLAYER_LOGOUT`), and skips the gap across a login or reload. Value: `Store.Value(s, ns.Value, true)` (money plus received items) of the bar store's sources for this character after `ItemFilter.Apply`. Rate shows from one minute counted. Free bags: bags 0 to 4 with family 0. `showBar` (off by default), `/lt bar`; position `barPoint/barX/barY`.
