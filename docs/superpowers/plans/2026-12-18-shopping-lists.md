# Shopping lists in AuctionValue: implementation plan

Spec: docs/superpowers/specs/2026-12-18-shopping-lists-design.md. Each task ends with the three "Done means" checks passing and a commit to main.

## Task 1: list store (pure, tested)
- New `AuctionValue/Lists.lua`, after DB.lua in the .toc: `ns.Lists.New(data)` keeps `data.lists = { {name, show, items = { {key, want} }} }`.
- Methods: `Create(name)` (nil + reason on a duplicate or empty name), `Rename`, `Delete`, `Get(name)`, `All()`, `Add(name, key, want)` (no-op if the key is already there), `SetWant(name, key, n)` (n < 1 clamps to 1; removing is done with Remove), `Remove(name, key)`, `SetShown(name, bool)`.
- Tests in `auction-value/tests/run.lua`: duplicate names refused, rename keeps the lines, an added duplicate is ignored, want clamps.

## Task 2: needs and merge (pure, tested)
- New `AuctionValue/Shopping.lua` with `ns.Shopping.ListRows(lists, have, fromStock)`. Stock left after the queue's `fromStock` is shared out over the shown lists in list order. It returns `{ key, itemID, count, source = listName }` for each line with count > 0.
- `ns.Shopping.Merge(rows, consolidated)`: consolidated merges by key (count and cost summed, cost nil if any part is nil, `available` the highest given, `parts` = {source, count}). Separate keeps the rows as they are. Both sort by cost, highest first, with unpriced rows last.
- Tests: own 10, list 40, queue 36 with fromStock 10 → 76. Two lists share stock in list order. A suffix key is never merged with its plain ID. Rows reach Separate mode unmerged.

## Task 3: source API
- In API.lua: `AuctionValueAPI.ShoppingSource(name, fn)` and `ShoppingChanged()`. Rows are `{itemID, count, cost, available, note, fromStock}`. Redraws are queued to at most one per frame.
- New `shoppingMerge = true` default. Add an options checkbox for "Merge shopping rows per item". DEVELOPMENT.md gets an API table entry.

## Task 4: move the AH panel
- `git mv` craft-planner/CraftPlanner/AHPanel.lua to auction-value/AuctionValue/AHPanel.lua and retitle it "Shopping".
- Its rows now come from the sources plus the shown lists, through Shopping.Merge. List-line cost: `CostFor(key, count)`, else `ns.Price.Buy(key, "curLow")` × count.
- Have: this character's entry in `GlobalInventoryAPI.Holdings` (bags + bank + mail), else `C_Item.GetItemCount(id, true)`. Redraw on GI's OnChange and BAG_UPDATE_DELAYED.
- Add a Merge toggle in the panel's button bar, bound to `shoppingMerge`.
- Suffix rows open the plain item's buy page and skip the quantity fill. All other behaviour stays as it is.
- AuctionValue.toc gets `## OptionalDeps: GlobalInventory`.

## Task 5: CraftPlanner hands over its buys
- Expose this character's stock used per item (from the `actual` pass in Needs.lua) as `byChar[guid].fromStock`. Add a test in craft-planner/tests.
- New `CraftPlanner/Shopping.lua` registers the "Craft queue" source: State.ShoppingList rows, with the needText as the note and fromStock filled in. It calls ShoppingChanged on State.OnChange.
- Remove AHPanel from the .toc. Update README.txt and DEVELOPMENT.md to point at AuctionValue's panel.

## Task 6: /av window list views
- Window.lua gets a dropdown at the top: Prices / each list / "New list…" (ns.Prompt).
- In the list view, the search box shows matches (Search.Rows); clicking one adds it. Columns: Want (numeric EditBox), Have, Cost or "done". Right-click a row to Remove it.
- Footer: Show at AH tick, Rename, Delete (ns.Confirm), Total.
- In the Prices view, right-clicking a row gives "Add to <list>" and "Add to new list…".
- `/av list <name>` opens that list.

## Task 7: docs and install
- AuctionValue README.txt gets a SHOPPING LISTS section, including the GlobalInventory note. DEVELOPMENT.md gets the full behaviour and what's untested in game.
- docs/forever-notes.md gets anything verified along the way.
- Run all three Done checks. Confirm that both addons' symlinks still exist.

## Review focus
- A list deleted or renamed while the AH panel is open: the panel redraws without errors.
- Want typed as non-digits or left empty: the box keeps the old value.
- CraftPlanner loaded without AuctionValue: it doesn't error and shows no panel.
