# DisenchantValue Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A new addon, DisenchantValue, that adds the expected disenchant value of an item to its tooltip, priced with the shared sell options, with Classic odds that your own disenchants replace.

**Architecture:** A generator writes `Data.lua` (which items can be disenchanted, and their bracket) from Forever DB2 data. A hand-written `Odds.lua` gives each bracket's outcomes. `Core.lua` holds pure logic (odds lookup, expected value, recording). `Learn.lua` watches Disenchant casts and loot windows. `Tooltip.lua` and `Options.lua` follow AuctionTooltip.

**Tech Stack:** Lua 5.1 (WoW client, tests under LuaJIT); Python 3 for the generator. No libraries.

**Spec:** `docs/superpowers/specs/2026-12-15-disenchant-value-design.md`

## Global Constraints

- WoW Forever only (interface 16001). Use only APIs the repo already calls: `TooltipDataProcessor.AddTooltipPostCall`, `ns.TooltipItemLink`, `ns.ModifierHeld`/`AddModifierHint`/`RefreshTooltipOnModifier`, `ns.ItemName`, `ns.Price.Sell`/`SellOptions`, `hooksecurefunc(C_Container, "UseContainerItem")`, `C_Container.GetContainerItemID`, `SpellIsTargeting`, `UNIT_SPELLCAST_SENT`/`SUCCEEDED`, `LOOT_OPENED`, `GetNumLootItems`, `GetLootSlotType`, `GetLootSlotLink`, `GetLootSlotInfo`, `GetMoneyString` (see `loot-tracker/LootTracker/Loot.lua`, `auction-tooltip/AuctionTooltip/Tooltip.lua`).
- Disenchant is spell 13262 (checked in Forever's SpellName at 1.60.1.70938).
- Addon dir `disenchant-value/DisenchantValue/`; `.toc` lists `Common.lua` first. `## SavedVariables: DisenchantValueSettings, DisenchantValueDB`. Never hand-edit `Common.lua` copies; run `scripts/sync-shared.sh` to create/refresh it.
- Setting keys and labels exactly: `tooltips` "Show in item tooltips" (true), `tooltipModifier` "Show prices" (`"none"`), `breakdown` "Show the breakdown" (true), `ns.Price.SellOptions(o)` (defaults `sellSource = "weekMed"`, `vendorWhenHigher = true`, `ahCut = true`), `learnMin` "Use mine after" (10; slider 10-1000 step 10, plus a "Type a number" button for any whole number 1-99999), button "Forget my disenchants". Labels at most 26 characters.
- Learned odds replace Classic odds for a bracket at `n >= ns.settings.learnMin` (default 10).
- No chat output for results. README.txt plain text, lines at most 78 columns.
- Commit straight to `main`, one commit per task, message ending `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Done for every task: `luajit shared/tests/run.lua` (repo root), `(cd disenchant-value && luajit tests/run.lua)`, `scripts/sync-shared.sh --check`.

## Review Focus

- Expected value with a missing material price must count it as 0 and mark the value partial; no prices at all gives nil (`?`), never 0: Task 3 tests.
- Learned odds take over at exactly the set number, not one below: Task 3 test (10 and 25).
- Every bracket's chances add up to 1 (within 0.001) and every DB2 bracket has odds: Task 1 test.
- A loot window not caused by a Disenchant cast (a corpse, a chest) must never be recorded: Task 4 (logic reviewed by reading; client-only).
- Material item IDs in `Odds.lua` match Forever's item names: Task 2 generator check.

---

### Task 1: Addon skeleton and Classic odds

**Files:**
- Create: `disenchant-value/DisenchantValue/DisenchantValue.toc`, `Core.lua` (defaults only for now), `Odds.lua`
- Create: `disenchant-value/tests/run.lua` (pattern: `loot-tracker/tests/run.lua`)
- Run: `scripts/sync-shared.sh` (creates `DisenchantValue/Common.lua`)

**Interfaces:**
- Produces: `ns.MAT[name] = itemID`; `ns.ODDS[class][quality][minLevel] = { { chance, itemID, min, max }, ... }` (class 2 weapon, 4 armor; quality 2, 3, 4).

`.toc`:
```
## Interface: 16001
## Title: DisenchantValue
## Notes: Shows what an item is expected to be worth disenchanted.
## Author: Alexamakans
## Version: 0.1.0
## SavedVariables: DisenchantValueSettings, DisenchantValueDB

Common.lua
Core.lua
Odds.lua
Data.lua
Learn.lua
Tooltip.lua
Options.lua
```
Until Tasks 2-5 add them, create `Data.lua`, `Learn.lua`, `Tooltip.lua`, `Options.lua` as stubs containing only `local _, ns = ...` so the root load test passes.

`Core.lua` defaults: `ns.COLOR = "a335ee"` and `ns.DEFAULTS` per Global Constraints.

`Odds.lua`: a material table, one per line in exactly this form (Task 2's generator parses it): `    strangeDust = 10940, -- Strange Dust`. IDs: Strange Dust 10940, Soul Dust 11083, Vision Dust 11137, Dream Dust 11176, Illusion Dust 16204; Lesser Magic Essence 10938, Greater Magic Essence 10939, Lesser Astral Essence 10998, Greater Astral Essence 11082, Lesser Mystic Essence 11134, Greater Mystic Essence 11135, Lesser Nether Essence 11174, Greater Nether Essence 11175, Lesser Eternal Essence 16202, Greater Eternal Essence 16203; Small Glimmering Shard 10978, Large Glimmering Shard 11084, Small Glowing Shard 11138, Large Glowing Shard 11139, Small Radiant Shard 11177, Large Radiant Shard 11178, Small Brilliant Shard 14343, Large Brilliant Shard 14344; Nexus Crystal 20725.

Odds (Classic 1.12 community table; header comment says they are community estimates, not Forever data). Green ARMOR (quality 2, class 4), by minLevel:

| min | dust | essence | shard |
|---|---|---|---|
| 5 | 80% 1-2 Strange | 20% 1-2 Lesser Magic | none |
| 16 | 75% 2-3 Strange | 20% 1-2 Greater Magic | 5% 1 Small Glimmering |
| 21 | 75% 4-6 Strange | 15% 1-2 Lesser Astral | 10% 1 Small Glimmering |
| 26 | 75% 1-2 Soul | 20% 1-2 Greater Astral | 5% 1 Large Glimmering |
| 31 | 75% 2-5 Soul | 20% 1-2 Lesser Mystic | 5% 1 Small Glowing |
| 36 | 75% 1-2 Vision | 20% 1-2 Greater Mystic | 5% 1 Large Glowing |
| 41 | 75% 2-5 Vision | 20% 1-2 Lesser Nether | 5% 1 Small Radiant |
| 46 | 75% 1-2 Dream | 20% 1-2 Greater Nether | 5% 1 Large Radiant |
| 51 | 75% 2-5 Dream | 20% 1-2 Lesser Eternal | 5% 1 Small Brilliant |
| 56 | 75% 1-2 Illusion | 20% 1-2 Greater Eternal | 5% 1 Large Brilliant |
| 61 | 75% 2-5 Illusion | 20% 2-3 Greater Eternal | 5% 1 Large Brilliant |

Green WEAPONS (class 2): same rows with the dust and essence chances swapped (amounts stay with their material), e.g. min 5: 20% 1-2 Strange Dust, 80% 1-2 Lesser Magic Essence; min 21: 15% 4-6 Strange Dust, 75% 1-2 Lesser Astral Essence, 10% shard.

Blue (quality 3), both classes, 1 shard: min 5, 16, 21 Small Glimmering; 26 Large Glimmering; 31 Small Glowing; 36 Large Glowing; 41 Small Radiant; 46 Large Radiant; 51 Small Brilliant; 56 and 61: 99.5% Large Brilliant + 0.5% 1 Nexus Crystal. Others 100%.

Purple (quality 4), both classes: min 40 2-4 Small Radiant; 46 2-4 Large Radiant; 51 2-4 Small Brilliant; 56 1 Nexus Crystal; 61 1-2 Nexus Crystal. 100%.

Build the weapon and both-class tables with small loops/helpers, not 54 hand-copied rows, as long as the result is the table above.

- [ ] **Step 1: Write failing tests** in `disenchant-value/tests/run.lua` (loads `DisenchantValue/Common.lua`, `Core`, `Odds`): "every bracket's chances add up to 1" (for each class/quality/min, `math.abs(sum - 1) < 0.001`); "odds cover every DB2 bracket": the 54 (class, quality, min) triples — green and blue mins 5,16,21,26,31,36,41,46,51,56,61; purple 40,46,51,56,61; for classes 2 and 4 — all exist; "weapons swap dust and essence": `ODDS[2][2][5]` has 0.8 on 10938.
- [ ] **Step 2: Run** `(cd disenchant-value && luajit tests/run.lua)`: FAIL.
- [ ] **Step 3: Implement** toc, stubs, Core defaults, Odds.lua; run `scripts/sync-shared.sh`.
- [ ] **Step 4: Run** the three done checks: PASS.
- [ ] **Step 5: Commit** "DisenchantValue: skeleton and Classic odds".

### Task 2: Generator and Data.lua

**Files:**
- Create: `scripts/gen-disenchant.py` (pattern: `scripts/gen-taxi-nodes.py`, run with `python3 -I`)
- Create (generated): `disenchant-value/DisenchantValue/Data.lua`
- Modify: `disenchant-value/tests/run.lua`

**Interfaces:**
- Consumes: `ItemDisenchantLoot.csv`, `ItemSparse.csv`, `Item.csv` from `https://wago.tools/db2/<Table>/csv?build=1.60.1.70938`, downloaded into an empty scratch directory. Columns: ItemDisenchantLoot `ID, Subclass, Quality, MinLevel, MaxLevel, SkillRequired, ExpansionID, Class`; ItemSparse `ID`, `Display_lang` (name), `Flags_0`, `ItemLevel`, `OverallQualityID`; Item `ID`, `ClassID`.
- Produces: `ns.DE_BRACKETS[bracketID] = { class, quality, minLevel, maxLevel }`; `ns.DE_ITEMS[itemID] = bracketID` (expanded at load from `local LISTS = { [bracketID] = "id,id,..." }`); `ns.DE_ITEM_COUNT`.

Usage: `python3 -I scripts/gen-disenchant.py <dir with the three CSVs>`.

Rules: an item is listed when `ClassID` is 2 or 4, `OverallQualityID` 2-4, `ItemLevel >= 5`, `int(Flags_0) & 0x8000 == 0`, and a bracket with that class and quality has `MinLevel <= ItemLevel <= MaxLevel`. Flags may be negative signed ints in the CSV; mask with `& 0xFFFFFFFF` first.

Material check: parse `disenchant-value/DisenchantValue/Odds.lua` lines matching `^\s*(\w+) = (\d+), -- (.+)$`; for each, ItemSparse's `Display_lang` for that ID must equal the comment name, else print every mismatch and exit 1 without writing.

Header lines: what it is, "Generated from the ItemDisenchantLoot, ItemSparse and Item DB2s of build 1.60.1.70938 by scripts/gen-disenchant.py; don't edit.", the item count. Print the count (expect about 5,500).

- [ ] **Step 1: Write failing test** "DE_ITEMS gives the bracket": `ns.DE_ITEM_COUNT > 4000`; for 20 entries of `DE_ITEMS`, `DE_BRACKETS[b]` exists; plus one concrete item the implementer picks from ItemSparse before writing the test (state its ID, class, quality and item level in the report) maps to the bracket with that class, quality and range.
- [ ] **Step 2: Run**: FAIL (Data.lua is a stub).
- [ ] **Step 3: Implement** the generator; download the CSVs; run it; confirm the material check passes (fix `Odds.lua` IDs only if Forever's data says otherwise, and report any change).
- [ ] **Step 4: Run** the three done checks: PASS.
- [ ] **Step 5: Commit** "DisenchantValue: generated disenchantable items" (script + Data.lua + test).

### Task 3: Odds lookup, expected value, recording (pure logic)

**Files:**
- Modify: `disenchant-value/DisenchantValue/Core.lua`
- Modify: `disenchant-value/tests/run.lua`

**Interfaces:**
- Consumes: `ns.ODDS`, `ns.DE_BRACKETS`, `ns.DE_ITEMS`, `ns.Price.Sell(itemID, settings)`.
- Produces:
  - `ns.BracketOf(itemID)` -> bracketID or nil.
  - `ns.Outcomes(bracketID, learned, learnMin)` -> list of `{ chance, itemID, min, max, avg }` sorted by chance descending, and source `"classic"` or `"learned"`, plus `n` when learned. `learned` is `DisenchantValueDB.learned` (may be nil); learned odds are used when `n >= learnMin`. Learned: `chance = times / n`, `avg = total / times`, `min`/`max` the smallest/largest single amount seen. Classic: `avg = (min + max) / 2`.
  - `ns.ExpectedValue(outcomes, priceOf)` -> `value, partial` where `priceOf(itemID)` returns copper or nil. Unpriced outcomes count 0 and set `partial = true`; if none is priced, returns nil. Value is `math.floor` of the sum.
  - `ns.Record(learned, bracketID, drops)` where `drops = { [itemID] = quantity }`: `n += 1`; per item `times += 1`, `total += quantity`, `lo`/`hi` updated. Saved shape: `learned[bracketID] = { n = 0, drops = { [itemID] = { times, total, lo, hi } } }` (named fields).

- [ ] **Step 1: Write failing tests**: "classic expected value" (a bracket with priceOf returning fixed prices; check exact copper); "missing price is partial" (one material nil gives value from the others and `partial == true`); "no prices gives nil"; "learned odds take over at learnMin, not one below" (learnMin 10: 9 casts classic, 10th learned with chances from counts; learnMin 25: 24 classic, 25 learned); "record tracks amounts" (two records, `avg`, `min`, `max`).
- [ ] **Step 2: Run**: FAIL.
- [ ] **Step 3: Implement** in `Core.lua`. Also in `ns.OnLoaded`: `DisenchantValueDB = DisenchantValueDB or {}; DisenchantValueDB.learned = DisenchantValueDB.learned or {}`.
- [ ] **Step 4: Run** the three done checks: PASS.
- [ ] **Step 5: Commit** "DisenchantValue: odds, expected value and learned results".

### Task 4: Learning from your own disenchants

**Files:**
- Modify: `disenchant-value/DisenchantValue/Learn.lua`

**Interfaces:**
- Consumes: `ns.BracketOf`, `ns.Record`, `DisenchantValueDB.learned`.

Behaviour (client-only, no tests; mirror `loot-tracker/LootTracker/Loot.lua`, including its `clean()` for secret values via `ns.IsSecret`):
1. `hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot) ... end)`: if `SpellIsTargeting()` and a Disenchant cast is pending (see 2), set `pending.itemID = C_Container.GetContainerItemID(bag, slot)`.
   - Order on Forever is unknown: the click may come before or after `UNIT_SPELLCAST_SENT`. Handle both: remember the last targeting click `{ itemID, time }` and the last Disenchant sent; pair them if within 2 s.
2. `UNIT_SPELLCAST_SENT(unit, target, castGUID, spellID)`: player and spellID 13262: `pending = { castGUID, name = clean(target), time }`.
3. When both an item ID and a name are known, `C_Item.GetItemInfo(itemID)`'s name (if loaded) must equal `name`, else drop the pending cast.
4. `UNIT_SPELLCAST_SUCCEEDED` with the same castGUID: `done = { itemID, time = GetTime() }`, `pending = nil`. `UNIT_SPELLCAST_FAILED`/`INTERRUPTED` for it: `pending = nil`.
5. `LOOT_OPENED`: only if `done` and `GetTime() - done.time <= 1.5` and `ns.BracketOf(done.itemID)`: read every slot with `GetLootSlotType(slot) == Enum.LootSlotType.Item`, item ID from `GetLootSlotLink` (`ns.ItemKeyFromLink` or a `item:(%d+)` match) and quantity from `GetLootSlotInfo` (3rd return); call `ns.Record(DisenchantValueDB.learned, bracket, drops)` once; `done = nil`. Empty drops: don't record.

- [ ] **Step 1: Implement** as above.
- [ ] **Step 2: Run** the three done checks (the root load test loads it against the stub client).
- [ ] **Step 3: Self-review** against Review Focus (no recording without a matching Disenchant cast).
- [ ] **Step 4: Commit** "DisenchantValue: learn from your own disenchants".

### Task 5: Tooltip, options, docs, install

**Files:**
- Modify: `Tooltip.lua`, `Options.lua`
- Create: `disenchant-value/DisenchantValue/README.txt`, `disenchant-value/DEVELOPMENT.md`
- Modify: `docs/forever-notes.md` (Disenchant is spell 13262 at 1.60.1.70938; ItemDisenchantLoot brackets; no per-item disenchant column in ItemSparse)
- Symlink: `disenchant-value/DisenchantValue` into `~/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/` (needs the sandbox disabled)

Tooltip (pattern: `auction-tooltip/AuctionTooltip/Tooltip.lua`):
- `addLines(tooltip)`: return unless `ns.settings.tooltips`; link via `ns.TooltipItemLink`; item ID from the link; `bracket = ns.BracketOf(id)`, return if nil. Then the modifier check exactly as AuctionTooltip (`ns.ModifierHeld` / `ns.AddModifierHint`).
- `outcomes, source, n = ns.Outcomes(bracket, DisenchantValueDB and DisenchantValueDB.learned, ns.settings.learnMin)`; `value, partial = ns.ExpectedValue(outcomes, function(m) return (ns.Price.Sell(m, ns.settings)) end)`.
- Line 1: `AddDoubleLine("Disenchant", money(value) .. (partial and "+" or ""))` or `"?"`; label colour and white value like AuctionTooltip. `money` = `GetMoneyString(c, true)` as AuctionTooltip does.
- If `ns.settings.breakdown`: per outcome a double line, left `"  " .. pct .. "  " .. amount .. " " .. name` (pct: whole percent, or one decimal under 1%; amount `min` or `min-max`, learned uses rounded min-max; name from `ns.ItemName(itemID)` or `"?"`), right the price each or `"?"`. Then a grey line: `"Classic odds"` or `"Your " .. n .. " disenchants"`.
- `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addLines)` and `ns.RefreshTooltipOnModifier(...)`.

Options (pattern: AuctionTooltip `Options.lua`): `tooltips`, `tooltipModifier` (`ns.MODIFIER_CHOICES`), `breakdown`, `ns.Price.SellOptions(o)`, `local learn = o:Slider("learnMin", "Use mine after", tooltip, 10, 1000, 10, fmt)` then `o:Button("Type a number", ...)` opening a StaticPopup `DISENCHANTVALUE_LEARNMIN` copied from `craft-planner/CraftPlanner/Tracker.lua` (`hasEditBox`, `SetNumeric(true)`, `maxLetters = 5`, prefilled with the current value; accept sets `learn:SetValue(n)` for 1 <= n <= 99999, ignores anything else), then `o:Button("Forget my disenchants", fn, tooltip)` where fn empties `DisenchantValueDB.learned`. Tooltips explain: odds are Classic community estimates until you have this many disenchants of a kind (the slider moves in tens, the button takes any number); the `+` means some materials have no price.

README.txt: what it shows (value, breakdown, `+`, `?`, where odds come from), that it needs AuctionValue for prices, options. Plain text, at most 78 columns.

DEVELOPMENT.md (pattern: `auction-tooltip/DEVELOPMENT.md` / `loot-tracker/DEVELOPMENT.md`): install for development, tests, regenerate data (download commands + generator usage), APIs used, full behaviour, and "Untested in game": the 0x8000 flag, the loot window, the bag-click hook while targeting and its order versus UNIT_SPELLCAST_SENT, the SENT target being the item name, real odds versus Classic, tooltip/option fit, the slider showing a typed value that isn't a multiple of 10.

- [ ] **Step 1: Implement** Tooltip, Options, README, DEVELOPMENT, forever-notes.
- [ ] **Step 2: Run** the three done checks: PASS (the root test also enforces label length).
- [ ] **Step 3: Symlink** into the Forever AddOns folder; `ls -l` it to confirm.
- [ ] **Step 4: Commit** "DisenchantValue: tooltip lines and options".
