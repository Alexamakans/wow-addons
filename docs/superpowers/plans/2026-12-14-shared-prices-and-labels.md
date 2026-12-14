# Shared Prices and Short Labels Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One shared `ns.Price` (sell/buy pricing with the same options in every addon) and setting labels of at most 26 characters, enforced by a test.

**Architecture:** Pricing logic and its options helpers live in `shared/Common.lua` (synced into every addon). LootTracker, AuctionTooltip, CraftPlanner and ProfessionPlan drop their own source lists and cut maths and call `ns.Price`. A pre-merge `ns.MigrateSettings` hook carries old saved settings over.

**Tech Stack:** Lua 5.1 (WoW client, tests under LuaJIT), no libraries.

**Spec:** `docs/superpowers/specs/2026-12-14-shared-prices-and-labels-design.md`

## Global Constraints

- WoW Forever only (interface 16001). Use only APIs the repo already calls; the ones used here (`AuctionValueAPI.*`, `C_Item.GetItemInfo` select 11, `Settings.*`) all are.
- Edit only `shared/Common.lua`; run `scripts/sync-shared.sh` after every change to it.
- No third-party libraries. No chat output for results.
- AH cut is 0.95, applied as `math.floor(price * 0.95)`.
- Choice values and labels exactly: `vendor` Vendor, `listings` Listings, `curLow` Now low, `curMed` Now median, `curHigh` Now high, `weekLow` 7d low, `weekMed` 7d median, `weekHigh` 7d high.
- Setting keys exactly: `sellSource` "Sell price", `vendorWhenHigher` "Use vendor when higher" (default true), `ahCut` "Take off the AH cut" (default true), `buySource` "Buy price", ProfessionPlan `countSales` "Routes: count sales" (default true).
- Option labels at most 26 characters.
- Commit straight to `main`, one commit per task, ending with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Done for every task: `luajit shared/tests/run.lua`, the touched addon's `(cd <dir> && luajit tests/run.lua)`, and `scripts/sync-shared.sh --check` all pass.

## Review Focus

- A saved setting from the old version (including an unknown value) must survive migration as the matching new value or fall to the default, never error: Tasks 3, 5, 6 test their tables, including an unknown value.
- An item with only a 7-day price missing, or "none listed" now, must fall back as the spec says, not price at 0: Task 2 `PickSell`/`PickBuy` tests.
- AuctionValue not loaded: every addon still loads and Sell still returns the vendor price: Task 2 test with `AuctionValueAPI` nil.
- A vendor price of 0 (unsellable item) must not win "vendor when higher" or be shown as a price: Task 2 test (vendor 0 is treated as no vendor price).
- A brand-new install (no saved table) must not call the migration with nil: Task 1 test.

---

### Task 1: Pre-merge settings migration hook

**Files:**
- Modify: `shared/Common.lua` (the `ADDON_LOADED` handler after `ns.MergeSettings`, ~line 636)
- Test: `shared/tests/run.lua` (next to "settings: defaults filled in…")

**Interfaces:**
- Produces: an addon may set `ns.MigrateSettings = function(saved) end`; called with the raw saved table before `ns.MergeSettings`, only when a saved table exists.

- [ ] **Step 1: Write the failing tests** `settings: MigrateSettings sees old keys before the merge` — defaults `{ new = "d" }`, saved `{ old = "x" }`, hook sets `saved.new = saved.old`; after ADDON_LOADED `eq(ns.settings.new, "x")`, `eq(ns.settings.old, nil)`. And `settings: MigrateSettings isn't called without saved settings` — saved global nil, hook errors if called; ADDON_LOADED fires without error and `ns.settings.new == "d"`.
- [ ] **Step 2: Run** `luajit shared/tests/run.lua` — expect the two FAILs.
- [ ] **Step 3: Implement** in the handler: `if _G[global] and ns.MigrateSettings then ns.MigrateSettings(_G[global]) end` before the merge.
- [ ] **Step 4: Run** `scripts/sync-shared.sh` then `luajit shared/tests/run.lua` — PASS; `scripts/sync-shared.sh --check` passes.
- [ ] **Step 5: Commit** "Common: MigrateSettings hook before settings merge".

### Task 2: Shared `ns.Price`

**Files:**
- Modify: `shared/Common.lua` (new "Prices" section after "Options window"; it uses `ns.Options`)
- Test: `shared/tests/run.lua`

**Interfaces:**
- Consumes: `AuctionValueAPI.Price(item, field)`, `.VendorBuy(item)`, `.CostFor(item, n)` -> cost, available.
- Produces:
  - `ns.Price.SELL_SOURCES`, `ns.Price.BUY_SOURCES`: `{ { value, label }, ... }` in the Global Constraints order (sell: vendor + 6 AH; buy: listings + 6 AH).
  - `ns.Price.AH_CUT = 0.95`
  - `ns.Price.PickSell(source, vendorWhenHigher, ahCut, vendor, ah)` -> copper, "vendor"|"ah" | nil. `ah(field)` -> copper or nil.
  - `ns.Price.PickBuy(source, vendor, ah)` -> copper or nil (AH sources only).
  - `ns.Price.ListingUnit(n, cost, available, rest, vendor)` -> copper per unit or nil (moved verbatim from `profession-plan/ProfessionPlan/Prices.lua`).
  - `ns.Price.VendorSell(itemID)` -> copper or nil (`select(11, C_Item.GetItemInfo(id))`, session cache, 0 -> nil).
  - `ns.Price.Sell(item, settings, vendor)` -> copper, "vendor"|"ah" | nil. `settings` has sellSource, vendorWhenHigher, ahCut. `vendor` optional; nil -> `VendorSell(itemID of item)`.
  - `ns.Price.Buy(item, source, n)` -> copper per unit or nil.
  - `ns.Price.SellOptions(o, onChange)`, `ns.Price.BuyOptions(o, onChange)`.
  - `ns.Price.Valid(list, value)` -> boolean (for migrations).

- [ ] **Step 1: Write failing tests** (one `test` each, using `common("Demo", {})` to get `ns`):
  - `price: PickSell` with `ah = function(f) return ({ curMed = 100, weekLow = 80 })[f] end`:
    `PickSell("curMed", false, false, nil, ah) == 100, "ah"`; `PickSell("curMed", false, true, nil, ah) == 95`;
    `PickSell("weekMed", false, false, nil, ah) == 100` (7d falls back to now);
    `PickSell("weekLow", false, false, nil, ah) == 80`; `PickSell("curHigh", false, true, 30, ah) == 30, "vendor"` (no AH price);
    `PickSell("curMed", true, true, 96, ah) == 96, "vendor"`; `PickSell("curMed", true, true, 95, ah) == 95, "ah"` (tie stays AH);
    `PickSell("vendor", true, true, 30, ah) == 30, "vendor"`; `PickSell("curMed", true, true, 0, ah) == 95, "ah"`;
    `PickSell("curHigh", true, true, nil, ah) == nil`; `PickSell("curMed", true, true, 50, nil) == 50, "vendor"` (no AuctionValue).
  - `price: PickBuy`: `PickBuy("curMed", nil, ah) == 100`; `PickBuy("curMed", 60, ah) == 60`; `PickBuy("weekMed", nil, ah) == 100`; `PickBuy("curHigh", 60, ah) == 60`; `PickBuy("curHigh", nil, ah) == nil`.
  - `price: ListingUnit` — move ProfessionPlan's existing ListingUnit test cases here unchanged.
  - `price: Sell and Buy read AuctionValueAPI` — `env.AuctionValueAPI = { Price = ..., VendorBuy = ..., CostFor = ... }` stub; `Sell(5, { sellSource = "curMed", vendorWhenHigher = true, ahCut = true }, 10) == 95`; `Buy(5, "listings", 3)` equals `ListingUnit(3, cost, available, Price(5,"curHigh"), VendorBuy(5))`; with `env.AuctionValueAPI = nil`, `Sell(5, settings, 10) == 10` and `Buy(5, "curMed") == nil`.
  - `price: options add the shared controls` — `ns.DEFAULTS = { sellSource = "curMed", vendorWhenHigher = true, ahCut = true, buySource = "curHigh" }`, after Begin/SellOptions/BuyOptions/End, `settings.sellSource`, `settings.vendorWhenHigher`, `settings.ahCut`, `settings.buySource` are registered (follow the "options: setting types follow the defaults" test's pattern).
- [ ] **Step 2: Run** `luajit shared/tests/run.lua` — FAIL on the new tests.
- [ ] **Step 3: Implement.** "Missing" = nil, or not a number (AuctionValue returns nil for "none listed"; guard with `type(v) == "number"`). Fallback map `{ weekLow = "curLow", weekMed = "curMed", weekHigh = "curHigh" }`. Vendor 0 counts as nil. `ah` calls go through `pcall` as LootTracker does. Item ID from an item key: `tonumber(tostring(item):match("^(%d+)"))`. Options tooltips:
  - Sell price: "What an item is worth when you sell it. Now: the latest scan. 7d: the 7-day average; without one, the same price now. High is what three quarters of the listed quantity sells at or below."
  - Use vendor when higher: "Use what a merchant pays when that is more than the auction price."
  - Take off the AH cut: "Count auction prices after the auction house's 5% cut."
  - Buy price: "What buying an item costs (a vendor price is used when cheaper). Listings: buying the amount needed from the latest scan's listings, cheapest first; more than are listed cost Now high. Listings needs AuctionValue's Keep price ladders; without it everything costs Now high."
- [ ] **Step 4: Run** `scripts/sync-shared.sh && luajit shared/tests/run.lua` — PASS.
- [ ] **Step 5: Commit** "Common: shared ns.Price for selling and buying".

### Task 3: LootTracker on ns.Price

**Files:**
- Delete: `loot-tracker/LootTracker/Price.lua` (and its `.toc` line)
- Modify: `loot-tracker/LootTracker/Core.lua` (DEFAULTS, migration), `Options.lua`, `Window.lua:145-180` (price menu), callers of `ns.Price.Of` / `Price.Vendor`
- Test: `loot-tracker/tests/run.lua`

**Interfaces:**
- Consumes: Task 1 hook, Task 2 `ns.Price.Sell`, `SELL_SOURCES`, `SellOptions`, `Valid`.
- Produces: `ns.Value(itemKey)` -> copper or nil in `Core.lua` (replaces `ns.Price.Of`): `ns.Price.Sell(itemKey, ns.settings, storedVendor(itemKey))`, where storedVendor keeps today's `ns.store:VendorPrice` cache behaviour.

- [ ] **Step 1: Write failing test** `settings migrate from priceSource` — call `ns.MigrateSettings` on: `{ priceSource = "ahMed", vendorWhenHigher = true }` -> `sellSource "curMed", ahCut true`; `{ priceSource = "ahLow", vendorWhenHigher = false }` -> `curLow`, `ahCut false`; `ahWeek` -> `weekMed`; `vendor` -> `vendor`; `"best"` -> `curMed`; `"junk"` -> `sellSource nil`. Replace the existing `Price.Pick` / `Price.Migrate` tests (now covered in shared).
- [ ] **Step 2: Run** `(cd loot-tracker && luajit tests/run.lua)` — FAIL.
- [ ] **Step 3: Implement.** DEFAULTS: drop `priceSource`, add `sellSource = "curMed"`, `ahCut = true`, keep `vendorWhenHigher = true`. Migration only when `saved.priceSource ~= nil`. Options: `ns.Price.SellOptions(o, ns.Refresh-equivalent used today)`. Window menu: radio list over `SELL_SOURCES` on `sellSource`, then checkboxes "Use vendor when higher" and "Take off the AH cut" (both disabled when `sellSource == "vendor"`), same refresh as today.
- [ ] **Step 4: Run** the loot-tracker tests and `luajit shared/tests/run.lua` — PASS.
- [ ] **Step 5:** Update `loot-tracker/LootTracker/README.txt` and `loot-tracker/DEVELOPMENT.md` option names. Commit "LootTracker: shared sell price options".

### Task 4: AuctionTooltip value line on ns.Price

**Files:**
- Modify: `auction-tooltip/AuctionTooltip/Core.lua` (DEFAULTS), `Options.lua`, `Tooltip.lua:100-110`, `README.txt`, `auction-tooltip/DEVELOPMENT.md`

**Interfaces:**
- Consumes: `ns.Price.Sell`, `SellOptions`.

- [ ] **Step 1:** DEFAULTS gain `sellSource = "weekMed"`, `vendorWhenHigher = true`, `ahCut = true` (no migration: nothing was saved before).
- [ ] **Step 2:** Replace the `med` line: `local value, from = ns.Price.Sell(key, ns.settings)`. Label "Value" (stack: "Value ×N", "(X each)" unchanged). When `from == "vendor"`, append `GREY .. "  (vendor)|r"` after the amount (after "each" on stacks). Keep the existing early return so items never seen at the AH still get no lines.
- [ ] **Step 3:** Options: `ns.Price.SellOptions(o)` after the "Show prices" dropdown.
- [ ] **Step 4: Run** `luajit shared/tests/run.lua` (AuctionTooltip loads, options have defaults) — PASS.
- [ ] **Step 5:** README: the "AH value" paragraph becomes "Value", describing the three options. Commit "AuctionTooltip: Value line uses the shared sell options".

### Task 5: CraftPlanner on ns.Price

**Files:**
- Modify: `craft-planner/CraftPlanner/Core.lua:6` (DEFAULTS + migration), `Options.lua` (drop local SOURCES, lines ~100-104), `Reagents.lua:138` and `:589`, `State.lua:28`, `Plan.lua:7,215-233`
- Test: `craft-planner/tests/run.lua`

**Interfaces:**
- Consumes: `ns.Price.Buy`, `Sell`, `BuyOptions`, `SellOptions`, `Valid`.
- Produces: `Plan.Value(price, qmin, qmax)` and `Plan.Summary(costPerCraft, price, ...)` now take the **net** per-item value (already cut) and no longer multiply by 0.95.

- [ ] **Step 1: Write failing tests:** migration `{ source = "curLow", outputSource = "weekMed" }` -> `buySource "curLow"`, `sellSource "weekMed"`; `{ source = "junk" }` -> `buySource nil`. Update existing `Plan.Value`/`Plan.Summary` tests so they expect no 0.95 factor.
- [ ] **Step 2: Run** `(cd craft-planner && luajit tests/run.lua)` — FAIL.
- [ ] **Step 3: Implement.** DEFAULTS: `buySource = "curHigh"`, `sellSource = "curLow"`, `vendorWhenHigher = true`, `ahCut = true`; drop `source`, `outputSource`. Reagent buy: `ns.Price.Buy(id, ns.settings.buySource, n)` where the ctx's buy gets the needed amount when the caller knows it (else 1). Output: `ns.Price.Sell(schematic.outputItemID, ns.settings)`. Options: `ns.Price.BuyOptions(o, refresh)` then `ns.Price.SellOptions(o, refresh)` where the two dropdowns were.
- [ ] **Step 4: Run** craft-planner tests and `luajit shared/tests/run.lua` — PASS.
- [ ] **Step 5:** Update README.txt/DEVELOPMENT.md. Commit "CraftPlanner: shared buy and sell price options".

### Task 6: ProfessionPlan on ns.Price

**Files:**
- Modify: `profession-plan/ProfessionPlan/Core.lua:6-20` (DEFAULTS + migration), `Options.lua` (drop `ns.SOURCES`, `REAGENT_SOURCES`, `SELL_CHOICES`; controls), `Prices.lua` (Reagent/Sale/ReagentSource via ns.Price; ListingUnit removed), `Cost.lua:20-170` (Value/SoldTo), `Window.lua:50-51, 560-562` (ctx, MoneySell)
- Test: `profession-plan/tests/run.lua`

**Interfaces:**
- Consumes: `ns.Price.Buy`, `Sell`, `PickSell`, `BuyOptions`, `SellOptions`, `Valid`.
- Produces: Cost ctx: `sell = function(recipe) -> copper, "vendor"|"ah" | nil` (per one item) and `countSales = boolean`, replacing `sale` + `sell` string. `Cost:Value(recipe, count)` -> `sell(recipe) * (recipe.c or 1)` or 0 when not counted or nil; `Cost:SoldTo(recipe, count)` -> the second result. `count` overrides `ctx.countSales` (Make money passes true). Window builds `sell` as `function(r) return ns.Price.Sell(r.o, ns.settings, r.v) end`.

- [ ] **Step 1: Write failing tests:** migration table from the spec — `sellCrafted` best/ah/vendor/none with `saleSource = "weekMed"`, `reagentSource = "listings"`: best -> `vendorWhenHigher true, countSales true, sellSource "weekMed", buySource "listings"`; ah -> `vendorWhenHigher false`; vendor -> `sellSource "vendor"`; none -> `countSales false, vendorWhenHigher true`; unknown `reagentSource` -> `buySource nil`. Update the Cost tests (`tests/run.lua:205, 236`) to the new ctx: `sell = function(r) return sale[r.o] and math.floor(sale[r.o] * 0.95), "ah" end`, `countSales = true`; a `countSales = false` case gives Value 0 and SoldTo nil; `Value(recipe, true)` counts even with `countSales = false`. Move the ListingUnit tests out (now in shared).
- [ ] **Step 2: Run** `(cd profession-plan && luajit tests/run.lua)` — FAIL.
- [ ] **Step 3: Implement.** DEFAULTS: `buySource = "listings"`, `sellSource = "curLow"`, `vendorWhenHigher = true`, `ahCut = true`, `countSales = true`; drop `reagentSource`, `saleSource`, `sellCrafted`. `Prices.Reagent(id, n)` = `ns.Price.Buy(id, ns.settings.buySource, n)`. `Prices.ReagentSource` keeps its rule using `buySource`. `Prices.RecipeItem` unchanged. Options: replace the two source dropdowns with `BuyOptions`/`SellOptions`, and `sellCrafted` with `o:Checkbox("countSales", "Routes: count sales", "Take what the crafted items fetch off a route's cost, so it picks recipes that sell well. Make money always counts them.", refresh)`. Anything that showed `sellCrafted` (Window.MoneySell, tooltips) reads the new settings.
- [ ] **Step 4: Run** profession-plan tests and `luajit shared/tests/run.lua` — PASS.
- [ ] **Step 5:** Update README.txt/DEVELOPMENT.md. Commit "ProfessionPlan: shared buy and sell price options".

### Task 7: Short labels and the label test

**Files:**
- Modify: `shared/tests/run.lua` (stub `Settings.RegisterAddOnSetting` / `CreateSettingsButtonInitializer` record labels), every `*/*/Options.lua` in the spec's label table, READMEs quoting them
- Modify: `docs/forever-notes.md`

**Interfaces:**
- Consumes: the spec's label table (copy the "New" column verbatim).

- [ ] **Step 1: Write the failing test** inside the per-addon load test: every label recorded while the addon loads (setting labels from `RegisterAddOnSetting`'s label argument, button labels from `CreateSettingsButtonInitializer`'s `name`) has `#label <= 26`, else error `"<Addon>: label too long (N): <label>"`. Headers excluded.
- [ ] **Step 2: Run** `luajit shared/tests/run.lua` — FAILs list the long labels.
- [ ] **Step 3:** Rename each label per the spec table; move what a shortened label drops into its tooltip when the tooltip doesn't already say it. Fix any extra label the test reports that the table missed with a ≤26 rewording in the same style.
- [ ] **Step 4:** `grep -rn` each old label in `*/*/README.txt` and `*/DEVELOPMENT.md`; update. Add to `docs/forever-notes.md`: "Settings panel: a setting's label gets 195 px (checkbox row, measured 2026-12-14 with `FontString:IsTruncated`, which exists on Forever). Labels are capped at 26 characters by `shared/tests/run.lua`."
- [ ] **Step 5: Run** `luajit shared/tests/run.lua`, every `*/tests/run.lua`, `scripts/sync-shared.sh --check` — PASS. Commit "Shorten option labels to 26 characters, with a test".
