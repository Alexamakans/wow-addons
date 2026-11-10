# CraftPlanner: a craft tree that holds up when it gets deep — design

## Intent
CraftPlanner shows each reagent's price beside Blizzard's reagent slots. Reagents set to "craft" get their sub-reagents as rows underneath.

The user expects this to break once the tree gets a few levels deep:
- every level indents further, squeezing names and prices in the 360 px wide form;
- the column runs out of height above Create, and rows disappear into a `+n more…` row.

When they look at a recipe, the user mainly wants two things:
- **what they still need to buy**;
- **what the whole thing costs**.

Seeing sub-reagent prices is nice to have, but must never cost them those two.

## Goals
- Any depth (up to the existing cap of 4 levels) stays readable, with no overlap, no hidden rows and no text pushed off the edge.
- Cost and To buy are always visible without scrolling.
- The tree is the default view. A flat shopping list is an alternative, chosen in the options.

## Non-goals
- Changing how costs are computed. Plan.lua's cost, the shared bag pool, To buy and the click-through amounts stay as they are.
- A separate window or side panel.
- Optional and finishing reagents beyond keeping them reachable.

## Anti-goals
- Breaking Create, Create All, the amount box, Shift-click linking or the slots' tooltips.
- Any "action blocked" or taint error.

## What the user sees

### The reagent pane scrolls
- The reagent area of the schematic form becomes a **scroll pane**. It holds Blizzard's reagent slots, in one column with the price beside each as today, and our tree rows between them.
- It scrolls with the mouse wheel, and shows a thin scrollbar only when the content is taller than the pane.
- **Fixed, never scrolled:**
  - the recipe header;
  - the breadcrumb bar;
  - the "Reagents:" label with the fold toggle (below);
  - the totals line (Cost, To buy, Value, Profit) just above the Create button row.
- The pane runs from just under the "Reagents:" label down to just above the totals line.
- **Removed, because scrolling replaces them:**
  - the `+n more…` row;
  - the fallback to Blizzard's grid when the slots don't fit in one column.
- **Scroll position:**
  - it goes back to the top when another recipe is shown;
  - it is kept on a refresh of the same recipe (bags, prices, toggles).

### Tree mode (default): a collapsible tree
- A crafted reagent's sub-reagents are rows under it, as today. Each crafted row, whether a Blizzard slot or a sub-row, has a fold arrow, **▸** (folded) or **▾** (open).
- **Branches start folded.**
  - A folded crafted reagent shows one summary row under it: `▸ N reagents … <cost>`.
  - On a sub-row, the arrow sits on the row itself, and its children are hidden.
  - Costs add up whatever is folded, because a folded node's cost is its subtree's cost.
- **The indent stops after 2 levels.** Rows deeper than that are not indented further. They get a grey `›` marker per extra level, so depth is still visible without losing width.
- **Fold state is remembered per item**, account-wide and across sessions, like the buy/craft choice. Opening Bronze Bar opens it wherever it appears.
- **An Unfold all / Fold all toggle sits right after the "Reagents:" label text.**
  - It opens or closes every crafted node in the open recipe.
  - It reads "Unfold all" while anything in the recipe is folded, and "Fold all" otherwise.
  - It is hidden when the recipe has nothing crafted.
- Buy/craft toggles, click-through to a recipe, and the "‹Alt› crafts" marker work on rows as today.

### Shopping list mode (option)
- Choosing `Display: Shopping list` in CraftPlanner's options switches the pane to this mode.
- The pane shows Blizzard's slots, still in one column with their prices and buy/craft toggles, but **no tree rows**. A **To buy** list follows them.
- **To buy** lists the items still to buy for N crafts. These are the bought nodes the shortfall reaches, merged by item across the whole tree, with bags used first by the same shared pool as the To buy total:
  - one row per item: icon, name, amount, cost;
  - sorted by cost, highest first;
  - an unknown price shows `?` and is listed last.
- The rows add up to the To buy total. When there is nothing to buy, the list reads "Nothing to buy".
- Sub-reagent detail in this mode is a tooltip on **our price overlay** beside the slot, not on Blizzard's slot button: the slot's subtree with amounts and prices, as tree mode would show it unfolded.
  - The overlay takes the mouse whenever the node is crafted or navigable.
  - Blizzard's own slot tooltip is untouched.
- Fold arrows and the Unfold all / Fold all toggle are hidden in this mode.
- Clicking a To buy row does nothing; it is a list, not navigation.

### Unchanged
- Breadcrumbs.
- Click-through to a recipe and its amount.
- The "(+x)" counts.
- The totals line's content.
- The prices on/off option: off still restores Blizzard's layout completely.

## Definitions (Claude's calls)
- **Saved data:**
  - `CraftPlannerData.open = { [itemID] = true }` holds the unfolded items. Absent means folded.
  - The new setting is `display = "tree" | "list"`, default `"tree"`.
  - In the options it is a dropdown: "Reagent display: Tree / Shopping list".
- **Fold all / Unfold all** writes to `open` for every crafted item in the open recipe's plan, so it is remembered like individual folds.
- **How the scroll pane holds Blizzard's frames:**
  - **Basic reagent slots are reparented one by one** into our scroll child, after every `Init`.
    - Blizzard sets each slot's parent back to `form.Reagents` on every `Init`, so ours re-applies after it, like the anchors today.
    - The "Reagents:" label is a fontstring inside `form.Reagents` (`ProfessionsReagentContainerTemplate`, anchored TOPLEFT). So the container itself stays where it is, which keeps the label and our toggle fixed.
    - The pane starts just under the label.
  - **The optional and finishing containers** (`form.OptionalReagents`, `form.FinishingReagents`) are reparented whole, labels included, to the bottom of the scroll content.
  - **Our rows** are parented to the scroll child and anchored relative to the slots as today.
  - **Restoring Blizzard's layout** (prices off, recrafting, linked/guild/NPC lists, minimized form) puts back:
    - the slots on `form.Reagents`;
    - the containers on their original parents and anchors.
  - **Before planning,** the builder checks the Camelot form's source for anything else anchored to these frames, and keeps those anchors working.
  - This replaces the earlier rule against reparenting Blizzard frames. The reasons:
    - Blizzard itself re-parents the slots on every `Init`;
    - Create goes through `C_TradeSkillUI.CraftRecipe`, which is not a protected function.
  - It must still be verified in game (see Constraints).
- **Optional and finishing reagents** go at the bottom of the scroll content, below the tree or the To buy list, instead of under the totals line.
- **Sub-row look stays as today:** half a slot's height, with icon, name, amount, unit and cost, and the toggle in the price column.
- **The summary row of a folded node** shows the number of reagent slots of its recipe ("2 reagents") and the node's cost.
- **Plan.lua gains `Plan.ToBuyList(ctx, plan, crafts)`**. It returns `{ { itemID, amount, cost|nil }, ... }`, built by the same walk as `ToBuy`, so the list and the total always agree. Offline tests cover:
  - merging the same item from two branches;
  - bags used once;
  - unknown prices;
  - the sum matching `ToBuy`.

## Constraints
- **Repo rules:**
  - no third-party libraries;
  - common code goes in `shared/`;
  - no chat output;
  - minimal tests, core correctness only;
  - work on `main`.
- **Interface 16001, Forever's Camelot form:** 360 × 484, slots 160 × 50.
- **Blizzard re-runs layout on every `Init`;** ours must re-apply after it every time.
- **Fallback if the reparented containers misbehave in game:** if slots inside the scroll pane break clicking, Shift-click, tooltips or Create, or cause taint, then while CraftPlanner draws:
  - Blizzard's slots are hidden;
  - our own slot rows replace them: icon, "have/need" count, name, tooltip, Shift-click link.
  - **Only the seam is built now.** The pane lays out "slot entries" through one small interface, so own slot rows could be added later without reworking it. They are built only if the in-game check fails.
  - The README's "Untested in game" list says the reparenting is unverified and must be checked first.
- **README:** update the "Known limits" and "Untested in game" lists. Remove the `+n more…` and grid-fallback limits, and add checks for:
  - scrolling;
  - fold state and Fold all;
  - shopping list mode;
  - Create and Shift-click inside the pane.

## Left to the builder
- Exact sizes and textures of the fold arrow, the toggle button and the scrollbar.
- The scroll step.
- Whether the scroll frame is Blizzard's `ScrollFrame` template or a plain scroll frame of our own; either is fine if it doesn't taint.
