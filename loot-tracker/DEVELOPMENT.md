# LootTracker: development

For working on LootTracker in this repository. What it does is in [`LootTracker/README.txt`](LootTracker/README.txt), which ships with the addon. Design: [`docs/superpowers/specs/2026-12-14-loot-tracker-design.md`](../docs/superpowers/specs/2026-12-14-loot-tracker-design.md).

## Untested in game

1. `GetLootSourceInfo(slot)` returns the corpse or object GUID on Forever (no Blizzard caller there). Without it, corpses fall back to a dead target or mouseover, and objects become "unknown".
2. NPC names: learned from target, mouseover and nameplates (`npc:<id>` names), so a corpse you looted without ever targeting or hovering it shows as `npc:<id>`.
3. Object names: the target name of the last `UNIT_SPELLCAST_SENT` (Opening, Herb Gathering, Mining), else the hover tooltip.
4. Skinning / Pick Pocket counted apart (`npc:<id>:<spellID>`): needs a cast that finished up to 1.5 s before the loot window, on a corpse already looted or a live mob.
5. Opened containers (`LOOT_OPENED` `isFromItem`) are named from the last `C_Container.UseContainerItem`; a right-click on a bag item goes through it.
6. Money: the `PLAYER_MONEY` gain while the window is open (and 1 s after), including group split shares.
7. The window layout, the two toggle buttons and the forget popup.

## Install

`LootTracker` is symlinked into the game's `_forever_/Interface/AddOns/`.

## Tests

```sh
luajit tests/run.lua          # from loot-tracker/
luajit shared/tests/run.lua   # from the repository root
```

## Detailed behaviour

- Saved: `LootTrackerDB.chars[<First Last>].sources[<key>] = { loots, copper, first, last, items = { [itemKey] = { n, k } } }` where `n` is the item count and `k` the number of loots it dropped in (drop chance = `k / loots`). `names[key]` labels, `vendor[itemID]` sell prices, `seen[guid]` (30 minutes) so a reopened corpse or a `/reload` isn't counted twice. The session view is the same shape, in memory.
- Source keys (`Source.lua`): `npc:<npcID>`, `npc:<npcID>:<spellID>`, `obj:<entryID>`, `item:<itemID>`, `fish:<zone>`, `unknown`.
- Item keys are `ns.ItemKey` (`"<id>"` or `"<id>:<suffix>"`), the same keys AuctionValue prices by.
- Values (`Price.lua`): vendor sell price (cached when seen), or `AuctionValueAPI.Price(key, field)`; an item without an AH price falls back to vendor. "Best" is `max(vendor, floor(curMed * 0.95))`.
