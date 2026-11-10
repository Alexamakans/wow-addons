# Deep craft tree display Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** CraftPlanner's reagent area becomes a scroll pane holding a collapsible tree (default) or a flat shopping list, with Cost/To buy always visible.

**Architecture:** The pure parts are offline-tested:
- a `Plan.ToBuyList` walk;
- a fold-state store in `Recipes`;
- a new `Tree.lua` that turns a plan plus fold state into display entries.

The client parts:
- a new `Pane.lua`: our scroll frame, which adopts Blizzard's slots and optional/finishing containers;
- `Reagents.lua`, which draws entries into the pane and keeps the totals fixed above Create.

**Tech Stack:** Lua 5.1 (WoW Forever, interface 16001, Camelot profession UI). Offline tests run under `lua`/`luajit`.

**Spec:** `docs/superpowers/specs/2026-11-10-deep-tree-display-design.md`

## Global Constraints

- **Repo rules:**
  - no third-party libraries;
  - code common to several addons goes in `shared/` (none expected here);
  - no chat output;
  - minimal tests, core correctness only;
  - commit straight to `main`, never push;
  - end commit messages with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- **Blizzard frames:**
  - Hooks only (`hooksecurefunc`, `HookScript`) and our own frames. Never `SetScript` on Blizzard frames.
  - Reparenting is allowed only for:
    - basic reagent slots, re-applied after every `SchematicForm:Init`;
    - `form.OptionalReagents` and `form.FinishingReagents`.
  - `form.Reagents` itself is never reparented or moved; its "Reagents:" label stays fixed.
- **Restore:** turning prices off, recrafting, salvage, linked/guild/NPC lists and the minimized form must put every adopted frame back and restore Blizzard's layout exactly.
- **Forever geometry:** schematic form 360 × 484, basic slots 160 × 50, slots start 28 px into the form.
- **Fold state:** `CraftPlannerData.open = { [itemID] = true }`. Absent means folded.
- **Display setting:** `display`, `"tree"` (default) or `"list"`. In the options: dropdown "Reagent display" with choices "Tree" / "Shopping list".
- **Indent:** stops after 2 levels. Deeper rows get one grey `›` per extra level.
- **Folded summary row:** `▸ N reagents` (N = the folded node's child count) and the node's cost.
- **Fold toggle:**
  - sits right after the "Reagents:" label text (`form.Reagents.Label`);
  - reads "Unfold all" while anything crafted in the recipe is folded, else "Fold all";
  - hidden when nothing is crafted, and in list mode.
- **To buy list:**
  - one row per item: icon, name, amount, cost;
  - sorted by cost, highest first; unknown cost (`?`) last; ties by itemID ascending;
  - reads "Nothing to buy" when empty.
- **Scroll position:** resets to top when a different recipe is shown; kept on a refresh of the same recipe.
- **Run tests:**
  - `cd craft-planner && lua tests/run.lua`
  - `luajit shared/tests/run.lua` (from the repo root)
  - `bash scripts/sync-shared.sh --check`
  - `luac -p craft-planner/CraftPlanner/*.lua && rm -f luac.out`

## Review Focus

1. **Turning prices off, or opening a recraft or a linked list, after the pane has been used:** every slot and both optional containers go back to Blizzard's parent and layout. Nothing stays clipped or invisible.
2. **A recipe with no crafted reagents:** no fold toggle, no summary rows, no arrows. The pane holds only slots, and no scrollbar appears when the content fits.
3. **A folded crafted node:** its cost still counts in its parent and in Cost. An unknown price inside it shows `?` on the summary row, not 0. (Covered by the Task 1 tree tests via `node.cost`.)
4. **Shopping list:**
   - the same item from two branches is one row;
   - bags are used once;
   - the rows add up to To buy;
   - nothing to buy gives the empty message. (Task 1 tests.)
5. **Switching recipes rapidly or refreshing mid-scroll:** no duplicated rows, no slot left anchored to a stale frame, and the scroll position follows the reset/keep rule.

---

### Task 1: Pure core — To buy list, fold store, tree entries

**Files:**
- Modify: `craft-planner/CraftPlanner/Plan.lua`
- Modify: `craft-planner/CraftPlanner/Recipes.lua`
- Create: `craft-planner/CraftPlanner/Tree.lua` (pure; add to the toc after `Plan.lua`)
- Modify: `craft-planner/CraftPlanner/CraftPlanner.toc`
- Test: `craft-planner/tests/run.lua`

**Interfaces:**
- Consumes:
  - `Plan.Build` nodes: `{ itemID, amount, depth, mode = "buy"|"craft", unit, cost, recipe, mine, crafter, canCraft, children }`;
  - the existing `shortfall`/`walk` with the shared `stock` pool.
- Produces:
  - `Plan.ToBuyList(ctx, plan, crafts) -> { { itemID, amount, cost|nil }, ... }`:
    - built by the same walk as `ToBuy`, with an extra callback for every bought shortfall;
    - merged by itemID; a nil unit anywhere makes that item's cost nil;
    - nodes with no itemID are skipped;
    - sorted as in Global Constraints.
  - `Recipes:IsOpen(itemID) -> bool` and `Recipes:SetOpen(itemID, on)`. `Recipes.New` initialises `data.open = data.open or {}`.
  - `Tree.Entries(slots, rest, isOpen) -> entries`:
    - `slots` is an ordered array `{ { slot = <opaque>, node = node|nil }, ... }`; `rest` is an array of nodes with no slot; `isOpen(itemID) -> bool`.
    - Entries, in display order, are one of:
      - `{ kind = "slot", slot, node, arrow }`;
      - `{ kind = "row", node, level, extra, arrow }`;
      - `{ kind = "summary", node, count, level }`.
    - `arrow` is `"open"`/`"closed"` for a node with `mode == "craft"`, else nil.
    - A row's `level = math.min(node.depth - 1, 2)` and `extra = math.max(0, node.depth - 3)`.
    - A crafted slot node or `rest` node that is closed is followed by one summary row (`count = #node.children`, `level = 1` for a slot, `level = math.min(node.depth, 2)` for a rest node).
    - A crafted sub-row that is closed shows no children and no summary; its arrow is on the row itself.
    - An open crafted node is followed by its children, recursively by the same rules.
    - `rest` nodes come after all slots, as rows at their own depth.
  - `Tree.Crafted(plan) -> { itemID, ... }`: the unique itemIDs of every `mode == "craft"` node in the plan, depth first.
  - `Tree.FoldState(plan, isOpen) -> nil|"unfold"|"fold"`: nil when nothing is crafted, `"unfold"` when any crafted node is closed, else `"fold"`.

- [ ] **Step 1: Write the failing tests** (append to `craft-planner/tests/run.lua`, after the existing plan tests; `ctxOf`, `load`, `eq` already exist)

```lua
test("plan: to-buy list merges items across branches, bags once, sorted, sums to ToBuy", function()
    local ns = load("Plan")
    -- Top needs 2 C and 1 B; B is crafted from 2 C and 1 D; 1 C in bags; D has no price.
    local recipes = { [2] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 3 }, qty = 2 }, { itemIDs = { 4 }, qty = 1 } } } }
    local ctx = ctxOf(recipes, { [2] = true }, { [3] = 10, [5] = 50 }, { [3] = 1 })
    local plan = ns.Plan.Build(ctx, { { itemIDs = { 3 }, qty = 2 }, { itemIDs = { 2 }, qty = 1 }, { itemIDs = { 5 }, qty = 1 } })
    local list = ns.Plan.ToBuyList(ctx, plan, 1)
    eq(#list, 3)
    eq(list[1].itemID, 5); eq(list[1].amount, 1); eq(list[1].cost, 50)
    eq(list[2].itemID, 3); eq(list[2].amount, 3); eq(list[2].cost, 30)
    eq(list[3].itemID, 4); eq(list[3].cost, nil)
    -- With every price known the rows add up to ToBuy.
    ctx = ctxOf(recipes, { [2] = true }, { [3] = 10, [4] = 1, [5] = 50 }, { [3] = 1 })
    plan = ns.Plan.Build(ctx, { { itemIDs = { 3 }, qty = 2 }, { itemIDs = { 2 }, qty = 1 }, { itemIDs = { 5 }, qty = 1 } })
    local sum = 0
    for _, r in ipairs(ns.Plan.ToBuyList(ctx, plan, 2)) do sum = sum + r.cost end
    eq(sum, ns.Plan.ToBuy(ctx, plan, 2))
    -- Everything in bags: empty list.
    ctx = ctxOf(recipes, {}, { [3] = 10, [2] = 5, [5] = 50 }, { [3] = 9, [2] = 9, [5] = 9 })
    plan = ns.Plan.Build(ctx, { { itemIDs = { 3 }, qty = 2 }, { itemIDs = { 2 }, qty = 1 }, { itemIDs = { 5 }, qty = 1 } })
    eq(#ns.Plan.ToBuyList(ctx, plan, 1), 0)
end)

test("recipes: fold state is per item and saved", function()
    local ns = load("Recipes")
    local data = {}
    local store = ns.Recipes.New(data)
    eq(store:IsOpen(5), false)
    store:SetOpen(5, true); eq(store:IsOpen(5), true)
    eq(ns.Recipes.New(data):IsOpen(5), true)
    store:SetOpen(5, false); eq(data.open[5], nil)
end)

test("tree: folded summary, open children, indent cap, rest rows, fold state", function()
    local ns = load("Plan", "Tree")
    -- Top: slot 1 = A (craft) <- B (craft) <- C (craft) <- D (buy); slot 2 = E (buy).
    local recipes = {
        [1] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 2 }, qty = 1 } } },
        [2] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 3 }, qty = 1 } } },
        [3] = { qmin = 1, qmax = 1, slots = { { itemIDs = { 4 }, qty = 1 } } },
    }
    local ctx = ctxOf(recipes, { [1] = true, [2] = true, [3] = true }, { [4] = 7, [5] = 1 })
    local plan = ns.Plan.Build(ctx, { { itemIDs = { 1 }, qty = 1 }, { itemIDs = { 5 }, qty = 1 } })
    local slots = { { slot = "s1", node = plan.rows[1] }, { slot = "s2", node = plan.rows[2] } }
    local open = {}
    local isOpen = function(id) return open[id] == true end
    -- All folded: slot, summary, slot.
    local e = ns.Tree.Entries(slots, {}, isOpen)
    eq(#e, 3)
    eq(e[1].kind, "slot"); eq(e[1].arrow, "closed")
    eq(e[2].kind, "summary"); eq(e[2].count, 1); eq(e[2].level, 1); eq(e[2].node, plan.rows[1])
    eq(e[3].kind, "slot"); eq(e[3].arrow, nil)
    eq(ns.Tree.FoldState(plan, isOpen), "unfold")
    -- A open, B closed: B's row carries the arrow, no summary under it.
    open[1] = true
    e = ns.Tree.Entries(slots, {}, isOpen)
    eq(#e, 3); eq(e[2].kind, "row"); eq(e[2].node.itemID, 2); eq(e[2].arrow, "closed"); eq(e[2].level, 1)
    -- Everything open: D is depth 4 -> level 2, one extra marker.
    open[2], open[3] = true, true
    e = ns.Tree.Entries(slots, {}, isOpen)
    eq(#e, 5)
    eq(e[3].node.itemID, 3); eq(e[3].level, 2); eq(e[3].extra, 0)
    eq(e[4].node.itemID, 4); eq(e[4].level, 2); eq(e[4].extra, 1); eq(e[4].arrow, nil)
    eq(ns.Tree.FoldState(plan, isOpen), "fold")
    local crafted = ns.Tree.Crafted(plan)
    eq(#crafted, 3); eq(crafted[1], 1); eq(crafted[3], 3)
    -- A node with no slot comes after the slots as a row.
    e = ns.Tree.Entries({}, { plan.rows[2] }, isOpen)
    eq(#e, 1); eq(e[1].kind, "row"); eq(e[1].level, 0)
    -- Nothing crafted: no fold state.
    plan = ns.Plan.Build(ctxOf({}, {}, { [5] = 1 }), { { itemIDs = { 5 }, qty = 1 } })
    eq(ns.Tree.FoldState(plan, isOpen), nil)
end)
```

- [ ] **Step 2: Run the tests and check they fail**

Run: `cd craft-planner && lua tests/run.lua`
Expected: the three new tests FAIL (`ToBuyList`, `IsOpen` and `Tree` are nil); the 12 existing tests pass.

- [ ] **Step 3: Implement** `Plan.ToBuyList`, `Recipes:IsOpen`/`SetOpen`, and `Tree.lua` per the Interfaces above.
  - `Plan.ToBuyList` must reuse `walk`/`shortfall` (add an optional `onBuy(node, short)` argument next to `visit`). Do not write a second walk.
  - `Tree.lua` starts with the same header style as the other pure files (`local _, ns = ...`, `ns.Tree = Tree`) and touches no WoW globals.
  - Add `Tree.lua` to `CraftPlanner.toc` after `Plan.lua`.

- [ ] **Step 4: Run all checks** (the Global Constraints commands)
Expected: all CraftPlanner tests pass (15), shared 21 pass, sync check silent, `luac -p` silent.

- [ ] **Step 5: Commit**

```bash
git add craft-planner
git commit -m "CraftPlanner: to-buy list, fold store and tree entries (pure)"
```

---

### Task 2: Scroll pane and the collapsible tree in the window

**Files:**
- Create: `craft-planner/CraftPlanner/Pane.lua` (client; add to the toc before `Reagents.lua`)
- Modify: `craft-planner/CraftPlanner/Reagents.lua`
- Modify: `craft-planner/CraftPlanner/CraftPlanner.toc`
- Modify: `craft-planner/tests/run.lua` (remove the `Reagents.Fit` test; `Fit` is deleted)

**Interfaces:**
- Consumes: Task 1's `Tree.Entries`, `Tree.Crafted`, `Tree.FoldState`, `ns.recipes:IsOpen`/`SetOpen`, and the existing `Reagents.RowsBySlot`, `Reagents.Flatten`, `Reagents.Amount`, `rowClicked`/`navigable`, `hookSlot`, `drawOverlay`, `drawRow` and `drawTotals` in `Reagents.lua`.
- Produces: `ns.Pane`, a module with one pane per form:
  - `Pane.Get(form) -> pane`: creates it once. The pane is a `ScrollFrame` parented to `form` with a scroll child; mouse wheel scrolls; a thin scrollbar shows only when the content is taller than the pane.
  - `pane.child`: the parent for our rows and overlays.
  - `pane:Begin(recipeID)`: shows the pane and positions it:
    - TOPLEFT at `form.Reagents` TOPLEFT `(1, -20)`;
    - width = the existing `columnWidth(form)`;
    - BOTTOM 4 px above the totals frame.
    - Scrolls to top if `recipeID` differs from the previous `Begin`.
  - `pane:Adopt(frame)`: reparents a Blizzard frame into `pane.child`, recording its parent from before the first adoption so `Release` can return it.
  - `pane:Finish(height)`: sets the scroll child's height; clamps the scroll offset; shows the scrollbar only if needed.
  - `pane:Release()`: puts every adopted frame back on its recorded parent and hides the pane.
    - The basic slots go back to `form.Reagents`.
    - `form.OptionalReagents` goes back to `form` and to Blizzard's XML anchor: TOPLEFT to `form.Reagents` BOTTOMLEFT, `(0, -20)`.
    - `form.FinishingReagents` goes back to `form`, anchored as Blizzard's `Init` does: TOPLEFT `form.OptionalReagents` TOPLEFT `(186, 0)` if optional is shown, else TOPLEFT `form.Reagents` BOTTOMLEFT `(0, -20)`.
  - **Slot-entry seam (spec):** the layout code positions a slot entry only through `frame:ClearAllPoints()`, `frame:SetPoint(...)` and `frame:GetHeight()`, so own slot rows could be swapped in later. Do not build those rows now.

- [ ] **Step 1: Remove the `Fit` test** (`"reagents: overflow keeps slots, cuts later sub-rows into one row"`) from `tests/run.lua`, and delete `Reagents.Fit`, `moreRow`, `available()`, `moveOptional`/`restoreOptional` and the grid fallback branch in `draw` (`MIN_PRICE_W`, `GRID_TEXT_X` and the `priceW == nil` overlay branch). `regrid` stays; `restore` uses it.

- [ ] **Step 2: Write `Pane.lua`** per the Interfaces. The scrollbar is left to you (spec): Blizzard's `MinimalScrollBar` with `ScrollUtil.InitScrollFrameWithScrollBar`, or a plain slider, if it doesn't taint.

- [ ] **Step 3: Rewrite the layout in `Reagents.lua`** for tree mode:
  - **Building entries:** `draw` builds `{ slot, node }` pairs from `basicSlots(form)` and `RowsBySlot` as today, then calls `ns.Tree.Entries(slots, rest, function(id) return ns.recipes:IsOpen(id) end)`.
  - **Laying out the entries** top to bottom inside `pane.child`:
    - `"slot"`: `pane:Adopt(slot)`; anchor it under the previous entry with `SLOT_GAP` (the first at child TOPLEFT `(0, 0)`); `drawOverlay`, now parented to `pane.child`; `hookSlot` as today.
    - `"row"`: `drawRow`, with the indent `INDENT * level` and `extra` grey `›` characters before the name.
    - `"summary"`: a sub-row showing `▸ N reagents` in the name column and `money(node.cost)` in the price column; clicking it opens the node.
  - **Fold arrows:**
    - every entry with `arrow` gets a small arrow button (▸ closed / ▾ open);
    - on slots, it goes on the overlay, left of the buy/craft toggle;
    - on rows, it goes left of the icon, after the indent;
    - clicking it calls `ns.recipes:SetOpen(node.itemID, arrow == "closed")` then `ns.Refresh()`.
  - **Optional reagents:** after the last entry, `pane:Adopt(form.OptionalReagents)` and `pane:Adopt(form.FinishingReagents)`. Anchor OptionalReagents 20 px under the last entry when shown; FinishingReagents keeps Blizzard's anchor to it.
  - **Height:** `pane:Finish(total content height)`.
  - **Totals** become fixed: LEFT on `form.Reagents` LEFT `+1`, and BOTTOM 6 px above `page().CreateButton` TOP. Width = `columnWidth(form)`.
  - **Fold toggle:** our button anchored LEFT on `form.Reagents.Label`, at x = `Label:GetStringWidth() + 6`, vertically centred. Its text and visibility follow `Tree.FoldState(plan, isOpen)`. Clicking it sets every `Tree.Crafted(plan)` item to open (`"unfold"`) or closed (`"fold"`), then `ns.Refresh()`.
  - **`restore(form)`** must:
    - release our frames;
    - hide the fold toggle;
    - `pane:Release()`;
    - `regrid(form)`.
  - **Every `Init`:** Blizzard reparents the slots to `form.Reagents` on every `Init`; the existing `Init` hook redraws, so adoption re-applies.

- [ ] **Step 4: Run all checks** (the Global Constraints commands)
Expected: CraftPlanner 14 pass (one test removed), the rest as before, `luac -p` silent.

- [ ] **Step 5: Commit**

```bash
git add craft-planner
git commit -m "CraftPlanner: scrolling reagent pane with a collapsible tree"
```

---

### Task 3: Shopping list mode

**Files:**
- Modify: `craft-planner/CraftPlanner/Core.lua` (`ns.DEFAULTS.display = "tree"`)
- Modify: `craft-planner/CraftPlanner/Options.lua`
- Modify: `craft-planner/CraftPlanner/Reagents.lua`

**Interfaces:**
- Consumes: `Plan.ToBuyList` (Task 1); the pane, entry layout, overlays and totals (Task 2).
- Produces: `display = "list"` behaviour, and the options dropdown.

- [ ] **Step 1: Add the setting and the dropdown.**
  - In `Options.lua`, after the price source: `o:Dropdown("display", "Reagent display", { { "tree", "Tree" }, { "list", "Shopping list" } }, "Tree shows each crafted reagent's own reagents under it, folded until opened. Shopping list shows only what you still need to buy, merged across every level.", ns.Refresh)`.

- [ ] **Step 2: List mode in `draw`.** When `ns.settings.display == "list"`:
  - **Entries** are only the `"slot"` entries (no rows, summaries or arrows), and the fold toggle is hidden.
  - **After the slots:**
    - a "To buy" header row (gold);
    - one row per `Plan.ToBuyList(c, plan, Reagents.Crafts())` item: icon, `name ×amount`, cost (`?` if nil);
    - or one grey "Nothing to buy" row when the list is empty.
  - **Then** the optional containers and `pane:Finish`, as in tree mode.
  - **Overlay tooltip:**
    - the slot's price overlay takes the mouse when its node is crafted or navigable;
    - on enter it shows the node's whole subtree (`Reagents.Flatten(node)`, ignoring fold state): one line per node, indented two spaces per depth, with `priceText(node)`;
    - Blizzard's slot tooltip is not touched.
  - **To buy rows** do not respond to clicks.

- [ ] **Step 3: Run all checks** (the Global Constraints commands)
Expected: all pass, `luac -p` silent.

- [ ] **Step 4: Commit**

```bash
git add craft-planner
git commit -m "CraftPlanner: shopping list display option"
```

---

### Task 4: README

**Files:**
- Modify: `craft-planner/README.md`

- [ ] **Step 1: Update the README.**
  - **Feature description:** scroll pane, folding, Unfold all / Fold all beside "Reagents:", indent cap, and the Reagent display option.
  - **Known limits:**
    - remove the `+n more…` and grid-fallback items;
    - add: "Concentration (not used on Forever) is anchored to the finishing reagents and may sit outside the pane".
  - **Untested in game:** replace items about `+n more…` and the grid. Add, as **item 1**: "Reagent slots inside the scroll pane: click, Shift-click link, tooltip, quality/optional flyouts, Create and Create All, and no 'action blocked' or taint error. The reparenting is unverified; if this fails, the fallback in the design is our own slot rows." Then add checks for:
    - wheel scrolling and the scrollbar appearing only when needed;
    - the scroll position resetting on a new recipe and kept on a refresh;
    - fold arrows, summary rows and Fold all being remembered across recipes and a /reload;
    - shopping list mode, its tooltip and "Nothing to buy";
    - prices off, then on, restoring Blizzard's layout with optional reagents back in place.

- [ ] **Step 2: Commit**

```bash
git add craft-planner/README.md
git commit -m "CraftPlanner: README for the scroll pane, folding and shopping list"
```
