# DisenchantValue design

Date: 2026-12-15. Status: draft, waiting for approval. Builder check done.

## Goal

An item tooltip line showing what an item is expected to be worth if you
disenchant it, priced with the shared sell options (`ns.Price`, see
`2026-12-14-shared-prices-and-labels-design.md`).

The user has no enchanter, so two things are assumed, not verified:

- ItemSparse flag `0x8000` in `Flags_0` means "can't be disenchanted", and
  every other green, blue or purple weapon or armor with item level 5 or more
  can be.
- Disenchanting opens a normal loot window that lists the materials.

## Where it lives

`disenchant-value/DisenchantValue/`, embedding `Common.lua` first in its
`.toc`. Dependencies: none required. With AuctionValue missing, the materials
still show and the value shows `?` (vendor prices for dust and essences are
tiny, so `Price.Sell` falls back to them only when the user allows it).

Files:

- `Data.lua`: generated. Which items can be disenchanted and their bracket.
- `Odds.lua`: hand-written. What each bracket gives, from the Classic
  community table.
- `Core.lua`: defaults, saved variables, odds lookup, expected value.
- `Learn.lua`: records your own disenchants.
- `Tooltip.lua`: the tooltip lines.
- `Options.lua`: the options page.
- `README.txt`, plus `../DEVELOPMENT.md` and `../tests/run.lua`.

## Generated data (`scripts/gen-disenchant.py`)

Reads wago.tools DB2 CSVs at build `1.60.1.70938` (the build in AGENTS.md):
`ItemDisenchantLoot`, `ItemSparse`, `Item` (for `ClassID`).

- Brackets come from `ItemDisenchantLoot`: one row per class (2 weapon,
  4 armor), quality (2, 3, 4) and item level range (`MinLevel`..`MaxLevel`).
  54 rows today.
- An item is listed when its class is 2 or 4, quality 2-4, item level ≥ 5,
  it lacks flag `0x8000`, and its class, quality and item level fall in a
  bracket. About 5,500 items.
- Output, compact like the other generated files:
  - `ns.DE_BRACKETS[id] = { class, quality, minLevel, maxLevel }`
  - `ns.DE_ITEMS`, item ID to bracket ID. Written as one string per bracket
    of comma-separated item IDs, expanded once at load, to keep the file
    small.
- The script also checks every material ID in `Odds.lua` against
  ItemSparse's name and fails if one is missing or named differently. That
  is how the hand-written IDs get verified against Forever's data.
- The header says the build it was generated from.

## Odds (`Odds.lua`)

Hand-written from the Classic community table. Keyed by class, quality and
the bracket's `minLevel`, so it lines up with the generated brackets. Each
bracket lists outcomes: `{ chance, itemID, min, max }`. Chances in a bracket
add up to 1.

Shape of the table (the plan writes out every row):

- Green armor: about 75% dust, 20% essence, 5% shard. Weapons swap dust and
  essence.
- Blue: one shard type per bracket (a small chance of Nexus Crystal from
  item level 56).
- Purple (from 40): 2-4 shards below 56, Nexus Crystal from 56.
- Materials: Strange, Soul, Vision, Dream and Illusion Dust; Lesser and
  Greater Magic, Astral, Mystic, Nether and Eternal Essence; Small and Large
  Glimmering, Glowing, Radiant and Brilliant Shard; Nexus Crystal.

Where a DB2 bracket doesn't match the community table's ranges exactly (for
example the blue 5-15 and 16-20 brackets), the plan picks the community row
that covers it and notes the choice in `Odds.lua`.

These numbers are community estimates for Classic, not Forever's. The
tooltip says where its odds came from.

## Learning from your own disenchants (`Learn.lua`)

Same approach as LootTracker's `Loot.lua`:

1. `UNIT_SPELLCAST_SENT` with Disenchant (spell 13262) remembers the cast.
2. The item: `hooksecurefunc(C_Container, "UseContainerItem")` records the
   bag item clicked while `SpellIsTargeting()` (LootTracker already hooks
   this on Forever). The `target` argument of `UNIT_SPELLCAST_SENT` is the
   item's name; when both are known they must agree, else the cast is
   ignored.
3. `UNIT_SPELLCAST_SUCCEEDED` for that cast, then `LOOT_OPENED` within 1.5 s:
   every slot's item ID and quantity is recorded under the item's bracket.

Saved account-wide in `DisenchantValueDB.learned[bracketID] =
{ n = casts, drops = { [itemID] = { times, total } } }`: chance = times / n,
average amount = total / times. Disenchant results don't depend on the
character, faction or ruleset, so it is not split by `ns.Group()`.

Once a bracket has at least the set number of your own disenchants (default
10, see Options), those replace the Classic odds for that bracket. Below that, the Classic odds are used.

Nothing here can be tested without an enchanter. It does nothing until one
disenchants.

## Value

Expected value of a bracket = sum over outcomes of
`chance × average amount × Price.Sell(material, ns.settings)`, where average
amount is `(min + max) / 2` for Classic odds and the learned average
otherwise.

Missing prices: a material without a price counts as 0 and the value gets a
trailing `+` (`1g 20s+`, "at least this"). Only when no material in the
bracket has a price is the value `?`. Low-volume materials shouldn't make
the whole line useless.

A stack shows the value of one item (you disenchant one at a time).

## Tooltip

Hooked with `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, ...)`
and `ns.TooltipItemLink`, like AuctionTooltip. Only items in `ns.DE_ITEMS`
get lines.

Behind its own "Show" key setting, exactly like AuctionTooltip and
GlobalInventory: `tooltipModifier` (default "none") with `ns.ModifierHeld`,
`ns.AddModifierHint` and `ns.RefreshTooltipOnModifier`. Not shared with
other addons.

```
Disenchant        1g 20s
  75%  1-2 Soul Dust       8s
  20%  1-2 Greater Astral  45s
   5%  1 Large Glimmering  1g 10s
  Classic odds
```

- First line: label and expected value (`?` without prices).
- One line per outcome, when "Show the breakdown" is on: chance, amount,
  material name (via `ns.ItemName`), price each (`?` if none). Names that
  haven't loaded yet show as `?` until they do.
- Last line, grey: "Classic odds" or "Your 34 disenchants".

## Options

Esc > Options > AddOns > DisenchantValue. Labels 26 characters or fewer.

- Show in tooltips (`tooltips`, on)
- Show prices (`tooltipModifier`, default `"none"`, which the dropdown
  shows as Always)
- Show the breakdown (`breakdown`, on)
- `ns.Price.SellOptions(o)`: Sell price (`sellSource`, default `weekMed`,
  like AuctionTooltip), Use vendor when higher (on), Take off the AH cut (on)
- Use mine after (`learnMin`, default 10): how many of your own disenchants
  of a kind replace the Classic odds. A slider from 10 to 1000 in steps of
  10, plus a button row "Type a number" that opens a popup with a numeric
  box (the CraftPlanner `Tracker.lua` StaticPopup pattern) taking any whole
  number from 1 to 99999; it sets the slider's setting, so the slider
  shows the typed value.
- Button: Forget my disenchants (clears `learned`)

## Decisions from the builder check

- **Which items:** flag `0x8000` plus class, quality and item level, as
  above. Forever's ItemSparse has no per-item disenchant column (checked:
  no column mentions disenchanting), so there is nothing better to
  cross-check against. A few wrong items are acceptable and are on the
  in-game list.
- **Item level:** the base `ItemSparse.ItemLevel`. Classic items don't
  scale, and random-suffix variants share the base item's ID, so the
  tooltip looks the item ID up in `ns.DE_ITEMS` and ignores the suffix.
- **Odds numbers:** written from the commonly published Classic (1.12)
  table and marked in `Odds.lua` as community estimates. Every outcome has
  an explicit chance (Nexus Crystal from blues: 0.5%, taken from the
  shard's share); a test checks each bracket sums to 1 within 0.001. A DB2
  bracket uses the community row covering its `minLevel`; brackets are not
  split.
- **Spell:** 13262 is "Disenchant" in Forever's SpellName at build
  1.60.1.70938 (checked).
- **Learning:** the item is resolved when the cast is sent (from the bag
  click), since it is gone by the time the loot window opens. `n` is
  counted only when the loot window for that cast opens, so a cast with no
  window doesn't lower the chances. If the click doesn't go through
  `C_Container.UseContainerItem` (a macro, say), or the target name is
  secret and no click was seen, that disenchant is not recorded. No other
  fallback.
- **Prices:** `ns.Price.Sell` and `ns.Price.SellOptions` exist in
  `shared/Common.lua` (shipped in the shared prices work).

## Tests (minimal)

- Expected value of a bracket from Classic odds, and with a missing price.
- Learned odds replace Classic odds at the set number, not one below it
  (checked at 10 and at a typed value such as 25).
- `DE_ITEMS` expansion gives the right bracket for a known item.
- Every bracket's chances add up to 1 within 0.001.
- A missing material price gives the `+` value; no prices gives `?`.

## Not doing

- Comparing with vendor or auction price of the item itself.
- Learning from group loot rolls ("Disenchant" button in a roll).
- Showing anything for items that can't be disenchanted.

## Still to check in game (needs an enchanter)

- The `0x8000` flag is right on Forever.
- Disenchanting opens a loot window, and the bag click goes through
  `C_Container.UseContainerItem` while targeting.
- The `UNIT_SPELLCAST_SENT` target is the item's name.
- Forever's real odds versus the Classic table.
- Tooltip lines and options fit.
