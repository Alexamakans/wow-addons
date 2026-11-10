# CraftPlanner and the AuctionValue split — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Split AuctionValue into a data addon (with a public API), a tooltip addon (AuctionTooltip) and a profession-window addon (CraftPlanner). CraftPlanner shows reagent prices on Blizzard's rows, a buy/craft tree, click-through with breadcrumbs, and the "(+x)" counts moved from GlobalInventory.

**Architecture:**
- **Shared helpers:** each addon keeps its own namespace and loads the shared `Common.lua` (`ns.On`, `ns.OnLoaded`, `ns.Options`, `ns.RealmID`, `ns.TooltipItemLink`, `ns.RecipeSlots`).
- **Cross-addon reads:** these go only through two new globals, `AuctionValueAPI` and `GlobalInventoryAPI`.
- **Pure logic:** CraftPlanner's recipe store, cost tree and "(+x)" math are pure Lua with offline tests. The UI files only gather inputs and draw.

**Tech Stack:** WoW Forever (interface 16001) Lua, with `Blizzard_Professions` and `Blizzard_ProfessionsTemplates`. Offline tests run with `luajit tests/run.lua` (or `lua`) from each addon's top folder.

**Spec:** `docs/superpowers/specs/2026-11-10-craft-planner-design.md`. Read it before any task. It is the authority on behaviour, and its "Definitions (Claude's calls)" section fixes every formula.

## Global Constraints
- **Interface and format:**
  - `## Interface: 16001` in every toc, with `## Author: Alexamakans` and `## Version: 0.1.0` for new addons.
  - The first toc file is `Common.lua`, copied by `scripts/sync-shared.sh`. Never hand-edit an addon's `Common.lua`.
- **No third-party libraries.** Code needed by several addons goes into `shared/Common.lua`, documented in `shared/README.md`, then synced.
- **No chat output** (`print`, `ns.Print`) in normal use.
- **Hooks only:** `hooksecurefunc` and `HookScript`, plus our own frames.
  - Never `SetScript` on a Blizzard frame. Never reparent Blizzard frames.
  - Re-anchoring Blizzard reagent slots (`ClearAllPoints` / `SetPoint`) is allowed.
- **Load order:**
  - AuctionTooltip: `## Dependencies: AuctionValue`.
  - CraftPlanner: `## OptionalDeps: AuctionValue, GlobalInventory`. It must run with either missing, nil-checking both globals at call time.
- **Price sources** are exactly `curLow`, `curMed`, `weekLow`, `weekMed`. The default is `weekMed`. The AH cut is `0.95`.
- **Data compatibility:** `AuctionValueData`'s saved format is unchanged.
- **Tests:** minimal, core correctness only. Each task keeps every existing suite green:
  - `cd shared && lua tests/run.lua`
  - `cd global-inventory && lua tests/run.lua`
  - `cd auction-value && lua tests/run.lua`
  - `cd craft-planner && lua tests/run.lua` (from Task 4)
  - `scripts/sync-shared.sh --check`
- **Commits:** directly on `main`. Each message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- **Installing:** new addon folders are symlinked into `/home/alex/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/`. This needs the sandbox disabled; the controller does it, not implementers.
- **Blizzard UI source** (forever branch) is the git repo at `/tmp/claude-1000/-home-alex-code-github-com-Alexamakans-wow-addons/23a7e135-ed77-4b12-a214-78bd3bd6f3ca/scratchpad/ui`. Files are not checked out; use `git -C <repo> grep -n <pat> HEAD -- Interface` and `git -C <repo> show HEAD:<path>`.

## Review Focus
1. **CraftPlanner with AuctionValue or GlobalInventory disabled** must open the profession window without Lua errors. It shows `?` prices or no "(+x)". Task 6 guards every API access, and Task 4 tests a nil-price context.
2. **Recipe cycles and deep chains** (A needs B, B needs A; or 6 levels deep) must terminate. They are priced as buy at the repeat or at the cap, and nothing recurses forever. Tested in Task 4.
3. **Blizzard re-running `SchematicForm:Init`** happens when you switch recipe, filter, change tab and come back, or after `OpenRecipe`. It must not leak frames or leave stale or duplicated sub-rows, and must not leave slots anchored to our frames when the next recipe has fewer reagents. Task 6 uses frame pools that are released on every Init.
4. **Output quantity above 1, and partial bags** (e.g. 2 per craft with 3 in bags) must give whole crafts when navigating and consistent fractional per-craft amounts. Tested in Task 4.
5. **A recipe only an alt knows, or one never recorded**: no navigation and no Lua error. The row says "‹Alt› crafts". Tested in Task 4 (recipe store `For`), drawn in Task 6.

---

### Task 1: AuctionValue becomes data-only, with `AuctionValueAPI`

**Files:**
- Create: `auction-value/AuctionValue/API.lua`
- Delete: `auction-value/AuctionValue/CraftPanel.lua`, `auction-value/AuctionValue/Tooltip.lua`
- Modify: `AuctionValue.toc` (drop the two deleted files, add `API.lua` after `Price.lua`, and rewrite `## Notes` as data-only), `Core.lua` (`ns.DEFAULTS = { autoScan = true }`), `Price.lua` (delete `Price.Verdict` and `Price.Recipe`), `Options.lua` (only the autoScan checkbox), `Scanner.lua` and `Vendor.lua` (call `ns.API.Changed()` after recording), `README.md`
- Test: `auction-value/tests/run.lua` (delete the verdict and recipe tests, add the API test)

**Interfaces:**
- Produces the global `AuctionValueAPI`, assigned in an `ns.OnLoaded` callback once `ns.db` exists. All functions use `ns.Group()` internally:
  - `Price(key, source) -> copper|nil`. `key` is a string item key or an itemID number (`tostring`'d).
  - `Current(key) -> table|"none"|nil`, `Week(key) -> table|nil` (same shapes as `DB:Current` / `DB:Week`, using `ns.Now()`).
  - `LastScan() -> t|nil` (the group's `lastScan`).
  - `VendorBuy(itemID) -> copper|nil`.
  - `UnitCost(itemID, source) -> copper|nil` (= `Price.Unit`).
  - `KeyFromLink(link) -> key|nil`.
  - `AH_CUT = 0.95`.
  - `OnChange(fn)`.
- Internal: `ns.API.Changed()` debounces with `C_Timer.After(0.5, …)`, a single pending call, then calls every `OnChange` listener.

- [ ] **Step 1: Write the failing test** `api: price by item id or key, unit cost prefers cheaper vendor`.
  - Stub `C_Timer = { After = function(_, f) f() end }` and `time`.
  - Load `Common` (with the `CreateFrame` stub the GI suite uses), `Core`, `Key`, `Stats`, `DB`, `Price` and `API`.
  - Set `ns.db = ns.DB.New({})` and `ns.Group = function() return "g" end`, then call the API's setup (expose it as `ns.API.Install()` so tests can call it without `OnLoaded`).
  - Record a scan where key `"7"` has stats `{l=10,m=20,h=30,q=5}` at time `NOW`, and `db:SetVendor(7, 15)`.
  - Assert:
    - `AuctionValueAPI.Price(7, "curMed") == 20`
    - `AuctionValueAPI.Price("7", "curLow") == 10`
    - `AuctionValueAPI.UnitCost(7, "curMed") == 15`
    - `AuctionValueAPI.VendorBuy(7) == 15`
    - `AuctionValueAPI.Price(8, "curMed") == nil`
    - a listener added with `OnChange` runs once after `ns.API.Changed()`.
- [ ] **Step 2:** Run `cd auction-value && lua tests/run.lua`. Expect FAIL: `API.lua` is missing.
- [ ] **Step 3:** Implement `API.lua` and the deletions and edits listed above. Remove every `ns.CraftPanel` and `ns.settings.tooltips/verdict/craftSource/craftPanel` reference (`grep -rn "CraftPanel\|craftSource\|verdict\|Tooltip" auction-value/AuctionValue` must only hit `Common.lua`). In the README, document the API and point to AuctionTooltip and CraftPlanner.
- [ ] **Step 4:** Run all suites (Global Constraints). Expect all PASS, with `luac -p auction-value/AuctionValue/*.lua` clean.
- [ ] **Step 5:** Commit `AuctionValue: data only, public AuctionValueAPI`.

### Task 2: AuctionTooltip addon

**Files:**
- Create: `auction-tooltip/AuctionTooltip/AuctionTooltip.toc`, `Core.lua`, `Tooltip.lua`, `Options.lua`
- Create: `auction-tooltip/README.md`
- `Common.lua` comes from `scripts/sync-shared.sh`, which picks up `*/*/*.toc` automatically.

**Interfaces:**
- Consumes `AuctionValueAPI` (Task 1): `Current`, `Week`, `LastScan`, `Price`, `KeyFromLink`.
- Settings: `AuctionTooltipSettings` with `ns.DEFAULTS = { tooltips = true }`.

- [ ] **Step 1:** Write the toc (`## Dependencies: AuctionValue`, `## SavedVariables: AuctionTooltipSettings`, files `Common.lua`, `Core.lua`, `Tooltip.lua`, `Options.lua`). Run `scripts/sync-shared.sh`.
- [ ] **Step 2:** Port `Tooltip.lua` from `git show 6d76b0f:auction-value/AuctionValue/Tooltip.lua`, i.e. the pre-Task-1 file, but **without the verdict block** (spec: the "Vendor it" line is removed entirely).
  - Lines kept: "AH now" (including `none listed` with the age of `LastScan()`), "AH 7d", and "AH stack ×N" (weekMed, falling back to curMed).
  - Every `ns.db` / `ns.Price` / `ns.Key` / `ns.Group` use becomes an `AuctionValueAPI` call.
  - Return early if `AuctionValueAPI` is nil.
- [ ] **Step 3:** In `Options.lua`, a single checkbox "Show auction values in item tooltips". There are no slash commands. The README covers what it shows and that it needs AuctionValue.
- [ ] **Step 4:** Run `luac -p auction-tooltip/AuctionTooltip/*.lua`, `scripts/sync-shared.sh --check` and all suites. Expect clean. (No offline test: this addon is glue only.)
- [ ] **Step 5:** Commit `AuctionTooltip: tooltip lines split out of AuctionValue`.

### Task 3: GlobalInventory gives up the profession window, gains `GlobalInventoryAPI`

**Files:**
- Create: `global-inventory/GlobalInventory/API.lua`
- Delete: `global-inventory/GlobalInventory/Professions.lua`, `Craft.lua`
- Modify: the toc (drop both deleted files, add `API.lua` after `Store.lua`), `Core.lua` (remove `reagentExtra` and `recipeExtra` from `ns.DEFAULTS`), `Options.lua` (remove both checkboxes and `refreshProfessions`), `README.md` (point to CraftPlanner)
- Test: `global-inventory/tests/run.lua`. Delete the three `craft:` tests and the `professions:` test (Task 4 recreates them in CraftPlanner) and add the API test.

**Interfaces:**
- Produces the global `GlobalInventoryAPI`, set in `ns.OnLoaded` after `ns.store` exists (Core's callback runs first):
  - `Owned(itemID, opts) -> count`. `opts.excludeOwnBags = true` gives `store:Owned(itemID, ns.group, ns.guid)`. Otherwise it gives `store:Owned(itemID, ns.group)` (group total including own bags, excluding equipped).
  - `OnChange(fn)` (= `ns.store:OnChange(fn)`).
- Expose `ns.API.Install()` for tests, as in Task 1.

- [ ] **Step 1: Write the failing test** `api: owned with and without my bags`.
  - Using the suite's `newStore` and `load` helpers, set `ns.store`, `ns.group = G` and `ns.guid = A`, then `ns.API.Install()`.
  - A has bags 2, bank 5 and equipped 1; B has bags 10.
  - Assert `GlobalInventoryAPI.Owned(id) == 17` and `GlobalInventoryAPI.Owned(id, { excludeOwnBags = true }) == 15`.
- [ ] **Step 2:** Run it. Expect FAIL.
- [ ] **Step 3:** Implement the API and the deletions. `grep -rn "Professions\|Craft\|reagentExtra\|recipeExtra" global-inventory/GlobalInventory` must hit nothing outside `Common.lua`.
- [ ] **Step 4:** Run all suites. Expect PASS.
- [ ] **Step 5:** Commit `GlobalInventory: public GlobalInventoryAPI; profession window moves to CraftPlanner`.

### Task 4: CraftPlanner pure core: recipe store, cost tree, "(+x)" math

**Files:**
- Create: `craft-planner/CraftPlanner/CraftPlanner.toc`, `Core.lua`, `Recipes.lua`, `Plan.lua`, `Extra.lua`
- Create: `craft-planner/tests/run.lua`
- The toc lists: `Common.lua`, `Core.lua`, `Recipes.lua`, `Plan.lua`, `Extra.lua`, then later tasks append theirs.
  - `## OptionalDeps: AuctionValue, GlobalInventory`.
  - `## SavedVariables: CraftPlannerSettings, CraftPlannerData`.
- `Core.lua`:
  - `ns.DEFAULTS = { prices = true, reagentExtra = true, recipeExtra = true, source = "weekMed", migrated = false }`.
  - `ns.Now = time`.
  - Lazy `ns.Group()` (copy AuctionValue's).
  - `ns.OnLoaded`: create `CraftPlannerData` and `ns.recipes = ns.Recipes.New(CraftPlannerData)`.

**Interfaces (produced, used by Tasks 5–7):**
- `Recipes.New(data) -> store`. It fills missing `data.craft`, `data.chars`, `data.recipes` and `data.known` tables, sets `version = 1` and rebuilds `byOutput`.
- `store:SetChar(guid, { name, realm, group })`.
- `store:Record(guid, recipeID, { output, qmin, qmax, slots, skillLine })`: overwrites the recipe, marks `known[recipeID][guid] = true` and updates `byOutput`.
- `store:For(itemID, group, myGuid) -> recipe|nil, mine:boolean, crafterName|nil`.
  - `recipe` has `recipeID` set.
  - The choice prefers a recipe `myGuid` knows, then the lowest recipeID known by any character in `group`.
  - `crafterName` is the first (sorted) name of a group character who knows it, used when `mine` is false.
  - Returns nil when no group character knows any recipe for the item.
- `store:IsCraft(itemID) -> bool` and `store:SetCraft(itemID, bool)` (on false, store nil, not false).
- `Plan.Build(ctx, slots) -> { rows = {node...}, cost = copper|nil, complete = bool }`. This is per one craft of the top recipe.
  - `ctx`:
    - `recipeFor(itemID) -> recipe|nil, mine, crafterName`;
    - `isCraft(itemID) -> bool`;
    - `buy(itemID) -> copper|nil`;
    - `have(itemID) -> count` (bags of the current character);
    - `maxDepth = 4`.
  - Node fields:
    - `itemID`, `amount` (per one top craft; may be fractional), `unit`, `cost` (`amount × unit` or nil);
    - `mode` (`"buy"` or `"craft"`), `recipe`, `mine`, `crafter`, `canCraft` (a recipe exists);
    - `children` (only when `mode == "craft"`), `depth` (top rows are 1).
  - **Slot item choice** follows the spec: the first accepted item with a recipe, else the first item. In buy mode a multi-item slot uses its cheapest known buy price; in craft mode it uses that item's craft cost.
  - **Craft unit** = `Σ child cost / ((qmin+qmax)/2)`, where child amounts are `parent amount × slot qty / avg yield`.
  - A node is priced as buy, with `mode = "buy"` even though `isCraft` is true, when its item already appears on the path (a cycle) or `depth > maxDepth`.
- `Plan.ToBuy(ctx, plan, crafts) -> copper|nil`: the spec's recursive shortfall for N crafts. At each node, `need = amount × crafts`, then `short = max(0, need − have)`.
  - buy: `short × unit`.
  - craft: whole crafts `ceil(short / qmin)`, recursing into the children with their per-craft quantities × those crafts.
  - Returns nil if anything is unknown.
- `Plan.CraftsNeeded(needed, have, qmin) -> integer` = `ceil(max(1, needed − have) / qmin)`.
- `Plan.Value(price, qmin, qmax) -> copper|nil` = `price × (qmin+qmax)/2 × 0.95`.
- `Extra.Suffix(x)`, `Extra.WithReagentSuffix(baseText, x)`: moved verbatim from GI `Professions.lua`.
- `Extra.ReagentExtra(owned, itemIDs)` and `Extra.RecipeExtra(owned, slots, native)`. `owned(itemID)` is a callback; these are the GI `Craft.lua` functions reworked from `store, group, …` to the callback.

- [ ] **Step 1: Write the failing tests** in `craft-planner/tests/run.lua`. Copy the harness style from `global-inventory/tests/run.lua`: `test`, `eq`, and a `load` that stubs `CreateFrame` and loads `Common.lua` first. Use a `ctx` built from plain tables.
  - `recipes: For prefers my recipe, else lowest id in group, else nil`:
    - Recipe 20 known by alt B and recipe 10 by alt X in another group, both making item 5.
    - `For(5, G, A)` gives recipe 20, `mine == false` and crafter `"Bob"`.
    - After `Record(A, 30, …)`, `For(5, G, A)` gives 30 and `mine == true`.
    - `For(6, G, A) == nil`.
    - `SetCraft(5, true)`, then `IsCraft(5) == true`, then `SetCraft(5, false)` leaves `data.craft[5] == nil`.
  - `plan: buy vs craft cost, fractional yield`:
    - Top slots: `{ {itemIDs={1}, qty=2}, {itemIDs={2}, qty=1} }`.
    - Item 1 has a recipe making 2 per craft (`qmin=qmax=2`) from `{ {itemIDs={3}, qty=3} }`.
    - Buy prices: 1 = 100, 2 = 10, 3 = 20.
    - All buy: `cost == 210`.
    - With `isCraft(1)`: the row 1 unit is `30` (3×20/2), its child amount is `3` (2×3/2), its child cost is `60`, and `cost == 70`.
  - `plan: cycles and depth cap price as buy, unknown propagates`:
    - Item 1 is made from item 2 and item 2 from item 1, both set to craft. The build terminates, and the innermost repeat has `mode == "buy"`.
    - A chain of 6 crafted levels has no node with `depth > 4` in craft mode.
    - With `buy(2) == nil`, `cost == nil` and `complete == false`.
  - `plan: to-buy uses bags first and whole crafts`:
    - Same as the yield test with craft on and crafts = 3, so item 1 needs 6.
    - `have(1) == 3` gives short 3, ceil(3/2) = 2 crafts, so item 3 needs 6, which costs 120. Plus item 2: need 3, have 0, cost 30. `ToBuy == 150`.
    - `CraftsNeeded(6, 3, 2) == 2` and `CraftsNeeded(4, 9, 1) == 1`.
  - `extra: reagent and recipe extra, suffix after the count` (ported from GI's three `craft:` tests and the `professions:` test, adapted to the callback).
- [ ] **Step 2:** Run `cd craft-planner && lua tests/run.lua`. Expect FAIL.
- [ ] **Step 3:** Implement `Core.lua`, `Recipes.lua`, `Plan.lua` and `Extra.lua`. They are pure: no WoW globals at call time, except that `Core.lua` touches them in `OnLoaded`. Run `scripts/sync-shared.sh` for `Common.lua`.
- [ ] **Step 4:** Run all suites and `sync-shared --check`. Expect PASS.
- [ ] **Step 5:** Commit `CraftPlanner: recipe store, cost tree and (+x) math`.

### Task 5: CraftPlanner capture, "(+x)" in the window, options and `/cp`

**Files:**
- Create: `craft-planner/CraftPlanner/Capture.lua`, `Options.lua`, `Commands.lua`
- Modify: `craft-planner/CraftPlanner/Extra.lua` (append the client part below the pure functions, as GI's file was laid out)
- Modify: the toc (append `Capture.lua`, then `Options.lua` and `Commands.lua` last)

**Interfaces:**
- Consumes `GlobalInventoryAPI.Owned` and `GlobalInventoryAPI.OnChange` (Task 3), and the `Recipes` store (Task 4).
- Produces:
  - `ns.Refresh()`: a 0.2 s debounced redraw that every UI file registers into via `ns.OnRefresh(fn)`. Define both in `Core.lua`.
  - `ns.Capture.Now()`: records the open profession.

- [ ] **Step 1: Capture.**
  - On `TRADE_SKILL_LIST_UPDATE` and `TRADE_SKILL_SHOW`, but only in local crafting mode (`not C_TradeSkillUI.IsTradeSkillLinked()` and not guild or NPC; use `Professions.InLocalCraftingMode()` when it exists), record every learned recipe from `C_TradeSkillUI.GetAllRecipeIDs()`.
    - Use the highest learned rank and skip unlearned ones.
    - `output = schematic.outputItemID`, `qmin`/`qmax` from the schematic, `slots = ns.RecipeSlots(schematic)`, `skillLine = C_TradeSkillUI.GetProfessionInfoByRecipeID(id).parentProfessionID` (or the field the forever docs show; check `TradeSkillUIDocumentation.lua`).
    - Skip recipes with no output item.
    - Spread the work over frames, 50 recipes per frame, so large books don't hitch.
  - `SetChar` the player on load. Its group is `ns.Group()`.
- [ ] **Step 2: "(+x)".** Move GI's client half of `Professions.lua` (`git show 6d76b0f:global-inventory/GlobalInventory/Professions.lua`, the version before Task 3) into `Extra.lua`'s client section:
  - It uses `GlobalInventoryAPI.Owned` through `Extra.ReagentExtra` and `Extra.RecipeExtra`.
  - It does nothing when `GlobalInventoryAPI` is nil.
  - Gate it on `ns.settings.reagentExtra` and `ns.settings.recipeExtra`.
  - Register `GlobalInventoryAPI.OnChange(ns.Refresh)` if present.
  - Keep the original hook points: `ProfessionsRecipeListRecipeMixin.Init`, and `ProfessionsReagentSlotMixin` `SetNameText` and `Update`.
- [ ] **Step 3: Options and `/cp`.**
  - Options: checkboxes for `prices` ("Show reagent prices and the craft tree"), `reagentExtra` and `recipeExtra` (GI's label and tooltip text), and the `source` dropdown (the same four labels AuctionValue used). Changing any of them calls `ns.Refresh`.
  - Migration in `OnLoaded`: if `not ns.settings.migrated and GlobalInventorySettings`, copy `reagentExtra` and `recipeExtra` when they are boolean, then set `migrated = true`. This works because the GI toc is an OptionalDep and loads first, so its saved variables exist.
  - `SLASH_CRAFTPLANNER1 = "/cp"` opens the options.
- [ ] **Step 4:** Run `luac -p`, all suites and sync check.
- [ ] **Step 5:** Commit `CraftPlanner: recipe capture, (+x), options`.

### Task 6: CraftPlanner reagent column, prices, toggles, sub-rows, totals

**Files:**
- Create: `craft-planner/CraftPlanner/Reagents.lua` (append it to the toc before `Options.lua`)

**Interfaces:**
- Consumes:
  - `Plan.Build`, `Plan.ToBuy`, `Plan.Value` and the `Recipes` store (Task 4).
  - `AuctionValueAPI.UnitCost`, `AuctionValueAPI.Price` and `AuctionValueAPI.OnChange` (Task 1).
  - `ns.Refresh` / `ns.OnRefresh` (Task 5).
- Produces:
  - `ns.Reagents.OnRowClick(fn)`: Task 7 registers here. `fn(node, topRecipeID, crafts)` runs when a row or sub-row whose `node.mode == "craft"` is clicked.
  - `ns.Reagents.Crafts()`: the current amount from `CreateMultipleInputBox:GetValue()`, minimum 1.

The spec's sections "What it shows" items 1–4, 6 and the Definitions are the requirements.

- [ ] **Step 1:** Load-on-demand hook. Install when `Blizzard_Professions` is loaded, either already or via `ADDON_LOADED`:
  - `hooksecurefunc(ProfessionsFrame.CraftingPage.SchematicForm, "Init", …)` then redraw.
  - Also redraw on `ns.OnRefresh` while the form `IsVisible()`.
  - Do nothing for recrafts and for non-local crafting modes, and when `ns.settings.prices` is off. In those cases restore Blizzard's anchors by calling Blizzard's own `Professions.LayoutReagentSlots(basicSlots, form.Reagents, 5, -5, 4, GridLayoutMixin.Direction.TopLeftToBottomRightVertical)`, the same call Init makes, and hide our frames.
- [ ] **Step 2: Layout.**
  - Re-anchor the basic slots (`form:GetSlotsByReagentType(Enum.CraftingReagentType.Basic)`) in a single column from `form.Reagents` `TOPLEFT (1, -20)`.
  - After each slot, anchor that slot's sub-rows (from `Plan.Build` with the top slots = `ns.RecipeSlots(C_TradeSkillUI.GetRecipeSchematic(recipeID, false))` mapped to their Blizzard slots by `slotIndex`/order). The next slot anchors below the last sub-row.
  - Sub-rows come from a frame pool (`CreateFramePool`) released on every redraw. Each has: indent `14 × (depth−1)` px, icon 14 px, name, amount, `unit` and `cost`, a toggle when `canCraft`, and "‹crafter› crafts" in grey when `not mine`.
  - Compute the space available, from the top of `form.Reagents` down to `ProfessionsFrame.CraftingPage.CreateButton`'s top. Rows that would cross it collapse into one `+n more…` row whose `OnEnter` tooltip lists them.
- [ ] **Step 3: Prices, toggles and totals.**
  - **Blizzard slot rows:** one FontString per slot (pooled), anchored to the slot's `RIGHT`: `need × unit = cost`, `?` for unknown, using `GetMoneyString(x, true)`. A small toggle button (pooled, our frame) sits beside it when `canCraft`.
    - Toggle textures: buy is `Interface\\Icons\\INV_Misc_Coin_01`, craft is `Interface\\Icons\\Trade_BlackSmithing`.
    - Click calls `ns.recipes:SetCraft(id, not IsCraft)` and then `ns.Refresh()`.
    - Its tooltip is "Buy" / "Craft (‹recipe name›)".
  - **Totals line** under the column: `Cost  To buy  Value  Profit` for N = `Crafts()`.
    - Value comes from `Plan.Value(AuctionValueAPI.Price(outputItemID, source), qmin, qmax)`.
    - The profit is red when negative, and reads `incomplete` (grey) when any price is unknown.
  - **ctx:**
    - `buy = function(id) return AuctionValueAPI and AuctionValueAPI.UnitCost(id, ns.settings.source) end`;
    - `have = C_Item.GetItemCount(id)` (bags only; Forever can't craft from the bank);
    - `recipeFor = function(id) return ns.recipes:For(id, ns.Group(), UnitGUID("player")) end`.
  - **Refresh triggers:** register `AuctionValueAPI.OnChange(ns.Refresh)` if present, plus `BAG_UPDATE_DELAYED`, and `HookScript("OnTextChanged")` on `CreateMultipleInputBox` (via `ns.Refresh`).
  - **Click hookup:** clicking a sub-row in craft mode, or `HookScript("OnMouseUp")` on our price/toggle overlay for a Blizzard row in craft mode, calls the `OnRowClick` listeners. Never hook `slot.Button`'s OnClick: Blizzard `SetScript`s it on every Init.
- [ ] **Step 4:** Run `luac -p`, all suites and sync check. In-game behaviour is verified by the user; list what to check in the report.
- [ ] **Step 5:** Commit `CraftPlanner: prices, buy/craft tree in the reagent list`.

### Task 7: Click-through and breadcrumbs, README

**Files:**
- Create: `craft-planner/CraftPlanner/Nav.lua` (in the toc after `Reagents.lua`) and `craft-planner/README.md`

**Interfaces:**
- Consumes `ns.Reagents.OnRowClick` and `ns.Reagents.Crafts` (Task 6), and `Plan.CraftsNeeded` (Task 4).

- [ ] **Step 1: Click-through.** For a clicked node with `node.recipe` and `node.mine`:
  - `needed = node.amount × crafts`, rounded up to a whole number.
  - `target = Plan.CraftsNeeded(needed, C_Item.GetItemCount(node.itemID), node.recipe.qmin)`.
  - Push the current `{ recipeID = top, crafts = current }` crumb, if it isn't already the last one, and the target `{ recipeID, crafts = target }`.
  - Set `pending = target` and call `C_TradeSkillUI.OpenRecipe(node.recipe.recipeID)`.
  - When `pending` is set and the crafting page's recipe matches `pending.recipeID`, set `CreateMultipleInputBox:SetValue(pending.crafts)`. Do it after Blizzard's own `SetupMultipleInputBox`, which runs from `ValidateControls` after `SelectRecipe`, so hook `ProfessionsFrame.CraftingPage` `ValidateControls` or defer one frame after `SchematicForm:Init`. Then clear `pending`.
  - Blizzard clamps the value; this is accepted (spec).
- [ ] **Step 2: Breadcrumbs.**
  - Our bar sits at the top of the schematic form, above the output icon area, and is hidden when there are fewer than 2 crumbs.
  - Buttons read `Name ×N`, separated by ` › `.
  - Clicking crumb i truncates the trail to i and opens it the same way (pending amount).
  - The trail is cleared on `TRADE_SKILL_CLOSE`, and when `SchematicForm:Init` runs for a recipe that is not the pending one and not on the trail. That means the user picked from the list. A recipe that is on the trail truncates the trail to it.
- [ ] **Step 3: README.** Cover what it shows, the buy/craft toggle, click-through and breadcrumbs, "(+x)", the options and `/cp`, the optional dependencies, and the known limits from the spec (alts' recipes, the amount clamp, `+n more…`).
- [ ] **Step 4:** Run `luac -p`, all suites and sync check.
- [ ] **Step 5:** Commit `CraftPlanner: click-through and breadcrumbs`.

### Task 8: Show first name + surname wherever a character name appears

User request (mid-plan): WoW Forever characters now have a first name and a surname; every entry that shows a character name must show both.

Forever facts (from the forever UI source, `Blizzard_FrameXMLUtil/Camelot/NameUtil.lua`):
- `UnitName(unit)` returns `name, surname`; `UnitNameUnmodified` likewise. `surname` is nil/"" for characters without one.
- Blizzard joins them with `Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR` via `NameUtil.GetFullNameWithoutRealm(first, surname)` (returns `first` alone when either part is empty).

**Files:**
- Modify: `shared/Common.lua` (+ `shared/README.md`, then `scripts/sync-shared.sh`)
- Modify: `global-inventory/GlobalInventory/Core.lua`, `Store.lua`, and every display site (`Format.lua`, `Window.lua`, `Options.lua`, `Search.lua`), `Mail.lua` only if needed
- Modify: `craft-planner/CraftPlanner/` wherever a character name is recorded or shown (the "‹Alt› crafts" crafter name, `Recipes:For`'s crafterName)
- Test: `shared/tests/run.lua`, `global-inventory/tests/run.lua`

**Interfaces:**
- `ns.FullName(first, surname) -> string`: `first .. SEP .. surname` when both are non-empty, else `first`. SEP is `Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR` when that global exists, else `" "`. Pure; tests stub `Constants`.
- `ns.PlayerFullName() -> string`: `ns.FullName(UnitNameUnmodified("player"))` (fall back to `UnitName` if `UnitNameUnmodified` is nil).
- GlobalInventory character records gain `surname`. `UpdateCharacter` stores it on every login, so existing records fill in on the next login of each character. Every display site shows `ns.FullName(rec.name, rec.surname)`. Sorting uses the full name.
- `Store:FindByName(name, group)` (mail matching) matches, case-insensitively and after stripping any realm suffix the current code already strips, either the full name or the first name. A first-name-only match counts only when exactly one character in the group has that first name.
- CraftPlanner's recorded chars store `name` as `ns.PlayerFullName()`.

- [ ] **Step 1: Write failing tests.**
  - shared `common: FullName joins with the separator, drops empty surname`: with `Constants` stubbed to separator `" "`, `FullName("Ana","Smith") == "Ana Smith"`, `FullName("Ana",nil) == "Ana"` and `FullName("Ana","") == "Ana"`.
  - GI `store: FindByName matches full name, and first name only when unique`.
  - GI `format: breakdown shows first and last name`.
- [ ] **Step 2:** Run the tests and expect FAIL.
- [ ] **Step 3:** Implement. `grep -rn "\.name" global-inventory/GlobalInventory` must show no character-name display that bypasses `ns.FullName`.
- [ ] **Step 4:** Run all suites and the sync check.
- [ ] **Step 5:** Commit `Show first and last names for characters`.
