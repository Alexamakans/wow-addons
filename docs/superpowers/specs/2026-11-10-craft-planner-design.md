# CraftPlanner, and splitting AuctionValue — design

## Intent
The AuctionValue crafting side panel works, but it sits outside the profession window. The user wants the prices **on Blizzard's own reagent rows**. They also want to choose, per reagent, whether to **buy it or craft it themselves**. A crafted reagent costs what its own reagents cost, and those reagents appear **directly under it in Blizzard's reagent list** as a tree. Clicking a crafted reagent should take them to its recipe, switching profession if needed, with the craft amount set to what the parent needs and **breadcrumbs** to get back.

The user also wants the addons split by job:
- **AuctionValue** only collects and serves price data.
- The **tooltip** lines become their own addon.
- The crafting features become their own addon, **CraftPlanner**. CraftPlanner also **takes over GlobalInventory's profession-window "(+x)" feature**, so one addon owns that window.

Repo rules carried over:
- No third-party libraries. Code common to several addons goes in `shared/` (synced by `scripts/sync-shared.sh`).
- No chat output; windows and tooltips only.
- Minimal tests, core correctness only.
- Work on `main`, subagent-driven.
- Symlink new addons into `…/battlenet/…/_forever_/Interface/AddOns/`.

The client is WoW Forever, interface 16001, build 1.60.1. It runs the modern `Blizzard_Professions` UI. The UI source is the `forever` branch of `Gethe/wow-ui-source`.

## The split

| Addon | Folder | Owns | SavedVariables |
|---|---|---|---|
| AuctionValue | `auction-value/AuctionValue` | scanning, browse and vendor capture, price store, Scan button, `/av` (options: auto-scan) | `AuctionValueSettings`, `AuctionValueData` (unchanged format) |
| AuctionTooltip | `auction-tooltip/AuctionTooltip` | the "AH now", "AH 7d", "Vendor it" and "AH stack ×N" tooltip lines, moved as they are today | `AuctionTooltipSettings` (`tooltips`, `verdict`) |
| CraftPlanner | `craft-planner/CraftPlanner` | everything in the profession window | `CraftPlannerSettings`, `CraftPlannerData` |

- **Load order:**
  - AuctionTooltip has `## Dependencies: AuctionValue`.
  - CraftPlanner has `## OptionalDeps: AuctionValue, GlobalInventory`. It must work with either missing:
    - without AuctionValue, every price is `?`;
    - without GlobalInventory, "have" counts this character only and there is no "(+x)".
- **Removed:**
  - AuctionValue's `CraftPanel.lua` and `Tooltip.lua`, and the `tooltips`, `verdict`, `craftPanel` and `craftSource` settings.
  - GlobalInventory's `Professions.lua` and `Craft.lua`, and its `reagentExtra` and `recipeExtra` settings.
  - The READMEs and option panels are updated to match.
- **Price logic stays in AuctionValue**, so both front ends agree: `Price.Source`, `Unit`, `Verdict` and the 5% cut. `Price.Recipe` goes away, because CraftPlanner does its own recursive cost.

### Public APIs (new)
Both are global tables set once the addon has loaded its data. Everything is per the current character's realm+faction group, worked out internally. Callers must nil-check the global and treat missing data as unknown.

- **`AuctionValueAPI`:**
  - `Price(key, source) -> copper|nil`. `key` is an item key string (`"123"` or `"123:45"`) or an itemID number. `source` is one of `curLow`, `curMed`, `weekLow`, `weekMed`.
  - `Current(key) -> table|"none"|nil` and `Week(key) -> table|nil`, matching the existing `DB:Current` and `DB:Week` results.
  - `VendorBuy(itemID) -> copper|nil`.
  - `UnitCost(itemID, source) -> copper|nil`: the cheaper of the vendor buy price and the AH price, i.e. today's `Price.Unit`.
  - `Verdict(key, sellPrice) -> kind, diff`: today's `Price.Verdict`.
  - `KeyFromLink(link)`.
  - `AH_CUT = 0.95`.
  - `OnChange(fn)`: fired, debounced, after a scan is saved, after browse results are recorded, and after vendor prices are recorded.
- **`GlobalInventoryAPI`:**
  - `Owned(itemID, opts) -> count`, a thin wrapper over `Store:Owned` and `Store:Count` for the current group. `opts.excludeOwnBags = true` gives everything except this character's bags, which is today's reagent "(+x)" number. The default is the group total including own bags, which is today's recipe-list "(+x)" input. Equipped items stay excluded, as now.
  - `OnChange(fn)`.

## CraftPlanner

### What it shows in the profession window
1. **One column of reagents.** After Blizzard lays out a recipe (`SchematicForm:Init`, hooked), CraftPlanner re-anchors the basic reagent slots into a single column in their original order. This makes room for sub-rows under each one; Blizzard's own grid is 4 per column.
2. **Price on each Blizzard reagent row**, to the right of the slot: `need × unit = cost` (for one craft), with `?` for unknown prices. The unit price is:
   - **buy:** `AuctionValueAPI.UnitCost` with the chosen source;
   - **craft:** the recursive craft cost, below.
3. **Buy/craft toggle** on a row, shown only if some known recipe makes that item. The choice is **per item, account-wide**: marking Heavy Leather "craft" applies in every recipe. The default is buy.
4. **Sub-reagent rows.** When a reagent is set to craft, its recipe's reagents appear directly under it:
   - as compact rows of about half a Blizzard slot's height, indented one step per level;
   - each row shows an icon, the name, the amount needed per one craft of the top recipe, the unit price and the cost, plus its own buy/craft toggle;
   - crafted sub-reagents expand the same way, down to a **depth cap of 4 levels**.
5. **"(+x)" (taken over from GlobalInventory, same behavior and same look):**
   - Reagent rows: `2/6 (+15) Linen`, where x is what the group owns outside this character's bags.
   - Recipe list: ` [n] (+x) `, the extra crafts the group's stock allows.
   - Only required slots count; equipped items are excluded.
   - Both need GlobalInventory; each has its own toggle in CraftPlanner's options.
   - This moves GlobalInventory's existing code (`Professions.lua` and `Craft.lua`) over, nearly as is.
6. **Totals line** under the reagent column, for the selected craft amount N:
   - `Cost`, `To buy` (only what's missing from bags), `Value` (the product's AH price × average output × 0.95) and `Profit`.
   - If anything is unknown, the profit is marked incomplete; never count unknown as 0.
7. **Click-through.** Clicking a reagent row or sub-row that is set to craft, and whose recipe this character knows, calls `C_TradeSkillUI.OpenRecipe(recipeID)`. That selects the recipe and switches profession if needed (allowed for addons, per the API docs: `AllowedWhenUntainted`).
   - **Amount:** once the target recipe's form has initialised, set `ProfessionsFrame.CraftingPage.CreateMultipleInputBox` to the crafts needed. Blizzard clamps this to what you can currently craft, which is accepted.
   - **Rows that can't be navigated:** if only an alt knows the recipe, the row reads "‹Alt› crafts" and doesn't navigate. If nobody known does, there is no toggle at all.
8. **Breadcrumbs.** A bar at the top of the schematic form shows the path, e.g. `Heavy Armor Kit ×3 › Heavy Leather ×12`.
   - Clicking an earlier crumb re-opens that recipe with its amount.
   - Selecting a recipe yourself from the list, or closing the window, clears the trail.
   - Crumbs are session-only.

### Definitions (Claude's calls)
- **Recipe knowledge store.** Whenever a profession is opened on a character, CraftPlanner records every learned recipe:
  - From `C_TradeSkillUI.GetAllRecipeIDs` with `GetRecipeInfo(id).learned`, using the highest learned rank as Blizzard does, and `GetRecipeSchematic(id, false)`.
  - Stored as `recipes[recipeID] = { output = itemID, qmin, qmax, slots = RecipeSlots(...), skillLine }`, `byOutput[itemID] = { recipeID, ... }` and `known[recipeID][guid] = true`.
  - The store is account-wide. Characters (name and realm) are recorded by CraftPlanner itself; it does not rely on GlobalInventory.
  - Navigation and "‹Alt› crafts" consider only characters in the current realm+faction group.
- **Picking the recipe for an item:** prefer one the current character knows, then the lowest recipeID.
- **Craft cost per unit** = `Σ over slots (unit price of slot × qty) / ((qmin + qmax) / 2)`.
  - A slot's unit price is the cheapest of its accepted items, each priced by its own buy/craft choice.
  - Unknown anywhere makes it unknown, and marks it incomplete rather than 0.
  - **Cycles** (A needs B needs A) are treated as buy at the point of repetition.
  - The depth cap does the same: anything below it is priced as buy.
- **Crafts needed when navigating** = `ceil(max(1, needed − in bags) / qmin)`, where `needed = parent crafts × slot qty`. The crumb records it.
- **Product value** uses the AH price of the output with the same source (default 7d median) × average output × 0.95. The output itself is never "crafted" for valuation.
- **Too tall to fit:** if the column plus sub-rows would overflow the reagent area, sub-rows beyond the space collapse into one `+n more…` row whose tooltip lists them. No scroll frame; Blizzard's slots are not reparented.
- **Options** (`/cp` opens them):
  - price source (`curLow`, `curMed`, `weekLow`, `weekMed`; default `weekMed`);
  - show prices on rows;
  - reagent "(+x)";
  - recipe-list "(+x)".
- **Slots accepting several items** (rare on Forever): the row's toggle, sub-rows and click act on the slot's **first accepted item that some known recipe makes**, or the first item if none. When it is set to craft, the slot is priced at that item's craft cost, even if another accepted item would be cheaper to buy. That way the sub-rows shown are always the ones being priced.
- **Bags and cost:**
  - `Cost` and sub-row amounts are the **full requirement**; holdings never shrink them.
  - `To buy` is the recursive shortfall. At each level, what's in bags is used first, and only the remainder is bought (if buy) or crafted, which recurses into its reagents (if craft).
  - Navigation's crafts needed uses the same shortfall.
- **Displayed amounts** are per one craft of the top recipe: `slot qty ÷ average output` of the parent's recipe, multiplied down the tree. Non-integers show with one decimal (most Forever recipes yield 1, so this is rare). Row costs are amount × unit, so rows, sub-rows and Cost add up. The Totals line multiplies by N.
- **Layout:** Blizzard's form size is not changed. Our sub-rows and totals line are drawn in the existing reagent area and below it, down to just above the Create button row. `+n more…` is the only overflow handling.
- **"(+x)" options** default on. On first load, if `GlobalInventorySettings` exists, its `reagentExtra` and `recipeExtra` values are copied over once.
- **The top recipe is computed from the live schematic** (`GetRecipeSchematic` for the open recipe), not the store. Only deeper levels use the store.
- **Refresh** is debounced (0.2 s) on AuctionValueAPI or GlobalInventoryAPI changes, `BAG_UPDATE_DELAYED`, a toggle change and the amount box changing.

### Data (`CraftPlannerData`)
```
{ version = 1,
  craft = { [itemID] = true },                 -- reagents set to "craft"
  chars = { [guid] = { name, realm, group } },
  recipes = { [recipeID] = { output, qmin, qmax, slots = {{itemIDs={...}, qty}}, skillLine } },
  known = { [recipeID] = { [guid] = true } } } -- byOutput is rebuilt on load
```

## Constraints
- Hooks only (`hooksecurefunc`, `HookScript`) and our own frames. Re-anchoring Blizzard's slot frames is allowed; reparenting them or replacing their scripts is not.
- The **Create** button must keep working after re-layout. Verify that no "action blocked" or taint error appears in game.
- Blizzard re-runs layout on every `Init`, so ours must re-apply after it every time.
- Pure-Lua parts are testable offline: the craft-cost recursion (choice, cycles, depth cap, output quantity, unknown propagation), crafts-needed, recipe picking and the moved "(+x)" math.
- Existing users lose no price data. `AuctionValueData` is unchanged; old settings keys are simply ignored.

## Non-goals
- Optional and finishing reagents.
- Recipe quality and ranks beyond picking the highest learned.
- A shopping list.
- Queueing crafts.
- Navigating to alts' professions.
- Persisting breadcrumbs.

## Left to the builder
- Exact anchors and sizes, the toggle's look, and where the breadcrumb bar sits within the form's top area.
- How to detect "the target recipe's form is initialised" after `OpenRecipe`, given that switching profession is asynchronous.
