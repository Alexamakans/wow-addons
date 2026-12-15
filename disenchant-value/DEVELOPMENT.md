# DisenchantValue: development

For working on DisenchantValue in this repository. What it does is in [`DisenchantValue/README.txt`](DisenchantValue/README.txt), which ships with the addon. Design: [`docs/superpowers/specs/2026-12-15-disenchant-value-design.md`](../docs/superpowers/specs/2026-12-15-disenchant-value-design.md).

## Untested in game

1. The `0x8000` item flag used to decide what can be disenchanted (`Data.lua`).
2. The loot window after a Disenchant: `LOOT_OPENED`, `GetLootSlotInfo`/`GetLootSlotLink` quantities.
3. The bag-click hook (`C_Container.UseContainerItem`, always remembered) and its order versus `UNIT_SPELLCAST_SENT`; `Learn.lua` pairs them within a 0.5 second window. Without a target name only a click before the cast is accepted; the click is used up by every SENT.
4. The `UNIT_SPELLCAST_SENT` target being the item's name for an item (used to reject a mismatched click), and the cast GUID possibly being secret (GUIDs are compared only when both are known).
   Disenchanting an equipped item is not recorded (no bag click).
5. Real odds versus the Classic estimates in `Odds.lua`.
6. Tooltip and options fit: line widths, the `+`, the breakdown, the coloured difference and the green or red label.
7. A typed value persisting (`learnMinExact`) while the slider shows the nearest ten, and moving the slider clearing it.

## Install

`DisenchantValue` is symlinked into the game's `_forever_/Interface/AddOns/`.

## Tests

```sh
luajit tests/run.lua          # from disenchant-value/
luajit shared/tests/run.lua   # from the repository root
```

## Regenerate data

`Data.lua` (which items can be disenchanted and their bracket) is generated. Download the tables into an empty scratch directory, then run the generator:

```sh
d=$(mktemp -d)
for t in ItemDisenchantLoot ItemSparse Item; do
  curl -L -o "$d/$t.csv" "https://wago.tools/db2/$t/csv?build=1.60.1.70938"
done
python3 -I scripts/gen-disenchant.py "$d"
```

The generator also checks that every material in `Odds.lua` has Forever's item name in its comment. `Odds.lua` is hand-written Classic odds per bracket.

## APIs used

- `TooltipDataProcessor.AddTooltipPostCall`, `C_Item.GetItemInfoInstant`, `GetMoneyString`.
- `ns.Price.Sell`/`SellOptions`, `ns.ModifierHeld`, `ns.AddModifierHint`, `ns.RefreshTooltipOnModifier`, `ns.TooltipItemLink`, `ns.ItemName` (shared).
- Learning: `hooksecurefunc(C_Container, "UseContainerItem")`, `C_Container.GetContainerItemID`, `UNIT_SPELLCAST_SENT`/`SUCCEEDED`, `LOOT_OPENED`, `GetNumLootItems`, `GetLootSlotType`, `GetLootSlotLink`, `GetLootSlotInfo`.
- Options: `StaticPopupDialogs` / `StaticPopup_Show` (as in CraftPlanner).

## Detailed behaviour

- Disenchant is spell 13262 (Forever's SpellName, build 70938).
- `ns.DE_ITEMS[itemID]` gives the bracket (an `ItemDisenchantLoot` row) of a disenchantable item. `ns.ODDS[class][quality][minLevel]` lists `{ chance, itemID, min, max }` rows, each bracket's chances adding up to 1.
- `ns.Outcomes` uses your recorded disenchants for a bracket once it has `learnMin` or more (exactly that number, not one more), else Classic odds. Learned data is keyed by `ItemDisenchantLoot` IDs, which must stay stable across builds. Saved in `DisenchantValueDB.learned[bracket] = { n, drops = { [itemID] = { times, total, lo, hi } } }`.
- `ns.ExpectedValue`: sum of `chance * average amount * price`. A material without a price counts 0 and marks the value partial (`+`); with no prices at all it is nil (`?`).
- Prices use the shared sell options (`sellSource` default `weekMed`, `vendorWhenHigher`, `ahCut`).
- A loot window is recorded only after a finished Disenchant cast on a known item (within 1.5 s), so corpses and chests are never counted.
- Tooltip: the `Disenchant` line, then with `breakdown` one line per material (`pct  amount name`, price each) and a grey `Classic odds` or `Your N disenchants`. Learned amounts are rounded.
- Profit or loss: `compareWith` (`value` default, `vendor`, `off`). `value` is `ns.Price.Sell` of one item under the sell options, keyed by `AuctionValueAPI.KeyFromLink` when present (as AuctionTooltip's Value line); `vendor` is `ns.Price.VendorSell`. `ns.Compare(value, price)` is the difference, shown as ` (+X)` in green or ` (-X)` in red after the value, with the `Disenchant` label coloured the same; 0 is `(even)`. A partial value adds `+` to the difference. Nothing when either side is unknown. The grey footer gets `, vs. Value` or `, vs. vendor`.
- Options: `learnMin` slider 10 to 1000 in tens; "Type a number" accepts 1 to 99999 and stores it in `learnMinExact` (0 = unset) while moving the slider to the nearest ten; moving the slider away clears it; `ns.LearnMin()` is the effective value; "Forget my disenchants" empties `learned`.
