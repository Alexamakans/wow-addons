# Shopping lists in AuctionValue

2026-12-18. Arbitrary, hand-made shopping lists in the `/av` window, shown at the auction house in the shopping panel that today belongs to CraftPlanner. The panel moves into AuctionValue; CraftPlanner hands it its craft-queue buys.

## Intent

The user wants to make shopping lists of whatever they like ("Raid mats", "Herbs") and buy them at the auction house with the same panel the craft queue already uses: click a row or Next to open the item's buy page, quantity filled in for commodities, rows counting down as purchases arrive by mail. "Arbitrary lists for now": no other addon feeds lists yet beyond CraftPlanner's queue.

## Goals

- Named lists, shared by all characters, made and edited in the `/av` window.
- Each line is "I want to own N of this item".
- The auction house panel lives in AuctionValue and shows ticked lists plus CraftPlanner's craft-queue buys, merged per item.
- CraftPlanner keeps everything its panel did today, through AuctionValue.

## Non-goals

- Lists fed by other addons (FaireTickets and so on). The hand-off API should not prevent it, but nothing beyond CraftPlanner uses it now.
- Vendor-only items (no auction data) in lists. Later.
- Adding items by shift-clicking links from bags or chat. Later.
- Per-character lists, or counting what alts own.

## Anti-goals

- Two panels docked to the auction house at once.
- CraftPlanner's AH behaviour regressing (Next, quantity fill, "only N listed", other characters' buys, count-down by mail).
- Chat output for anything but brief errors.

## Approaches considered

1. **Move the panel into AuctionValue (chosen).** AuctionValue is the auction house addon; it owns the panel and the lists. CraftPlanner hands its buys over through `AuctionValueAPI`. One panel; custom lists work without CraftPlanner. Cost: CraftPlanner's panel code moves and is retitled. CraftPlanner already has `## OptionalDeps: AuctionValue`, so the dependency direction stays.
2. Keep the panel in CraftPlanner and have it read AuctionValue's lists. Least code moved, but lists only appear at the AH while CraftPlanner is on, and the panel stays "Craft Queue".
3. Put the panel in `shared/`. Every addon embeds its own copy, so two addons would dock two panels or need coordination. Rejected.

## Design

### Lists (saved data)

- Kept in `AuctionValueData` (account-wide), e.g. `data.lists = { { name, show = true, items = { { key, want } } } }`, in list order. Lines are keyed by AuctionValue's item key (`"<id>"` or `"<id>:<suffix>"`), like the rest of AuctionValue. Duplicate list names are refused.
- The pure list logic (create, rename, delete, add line, set want, remove line, what's missing per line) goes in its own file, without WoW globals, and gets tests.

### The `/av` window

```
┌ AuctionValue ───────────────────────────────── x ┐
│ [Prices ▾]  ← dropdown: Prices / Raid mats / Herbs / New list…
│ [search…                                       ] │
├──────────────────────────────────────────────────┤
│ (list view)                Want  Have      Cost  │
│ [ico] Mageroyal            [40]    12   3g 20s   │
│ [ico] Elixir of Fortitude  [ 5]     5      done  │
├──────────────────────────────────────────────────┤
│ [x] Show at AH   Rename  Delete   Total: 3g 20s  │
└──────────────────────────────────────────────────┘
```

- A dropdown at the top switches between **Prices** (today's view, unchanged) and each list, plus **New list…** (asks for a name through `ns.Prompt`).
- **Prices view**: right-clicking an item row opens a menu (`MenuUtil.CreateContextMenu`, as in the repo) with "Add to <list>" for each list and "Add to new list…". Adding an item already in the list leaves it alone. Left-click and Shift-click keep their current behaviour.
- **List view**:
  - The search box shows matching items with auction data (the same `Search.Rows` matching). Clicking a match adds it with Want 1 and returns to the list. With the box empty, the list's lines are shown.
  - Rows: icon, name (quality colour, `ns.ItemName`), **Want** (an editable number box; 0 or empty removes the line after a confirm, or the builder may simply clamp to 1, see below), **Have**, **Cost**. A line with Have ≥ Want shows "done" in the cost column.
  - Right-click a row: Remove. Hover: the item tooltip, as in the Prices view.
  - Footer: **Show at AH** tick (per list, on for new lists), **Rename**, **Delete** (with `ns.Confirm`), and the total cost of what's still missing.
- **Have**: what this character owns in bags, bank and mail. Each list's own view counts all of it (the queue's share only matters in the panel). With GlobalInventory loaded, from `GlobalInventoryAPI.Holdings(itemID)` (this character's entry: bags + bank + mail). Without it, the game's own bag + bank count, so purchases only count once they reach the bags and a line bought by mail stays in the panel until then; README.txt says GlobalInventory is needed for that (as CraftPlanner's queue already does). (My call: no purchase tracking of our own.) Redraw on `GlobalInventoryAPI.OnChange` and bag updates.
- **Cost** of a line: buying the missing units (Want − Have, at least 0): `CostFor(key, missing)` from the latest ladder; without a ladder, the per-unit buy price (`ns.Price.Buy`, cheaper vendor wins) × missing; `?` when unknown. Lists price at your faction's auction house; the Neutral AH box applies only to the Prices view.

### The auction house panel (moves from CraftPlanner)

- Moves `craft-planner/CraftPlanner/AHPanel.lua` into AuctionValue, titled **Shopping**. It keeps: docking to the right of `AuctionHouseFrame`, rows (icon, name, count line, cost, red "only N listed"), click to open the buy page, **Next**, commodity quantity fill, the `ITEM_KEY_ITEM_INFO_RECEIVED` retry, building once `Blizzard_AuctionHouseUI` loads, showing only while the AH is open and something is left to buy.
- Rows come from **sources**: AuctionValue's own ticked lists and any registered by other addons (CraftPlanner's queue).
- **Needs add up.** A list and the queue (and two lists) are separate needs: own 10, a list wants 40, the queue buys 36 → 76 to buy. Your stock is counted once: the queue's source reports how much of your stock it already uses (`fromStock`), and what's left is shared out over the ticked lists in list order. Each list line's part is then `want − its share of the stock`, at least 0.
- **Display option** (`shoppingMerge`, in the options and as a toggle on the panel; default consolidated): **Consolidated** merges rows per item: count summed, cost summed (nil if any part is nil), `available` the highest given, and the line under the name names the parts (`×76 (Raid mats 40, queue 36)` or similar). **Separate** gives each source's part its own row, with its own "for …" line; clicking it or Next opens the same buy page with that row's count.
- Random-suffix lines (`"<id>:<suffix>"`) are never merged with the plain item: they get their own row, clicking opens the item's buy page (all suffixes listed), and the quantity isn't filled (they're never commodities). (My call.)
- Sort as today: highest cost first, unpriced last.

### Hand-off API (new in `AuctionValueAPI`)

- `AuctionValueAPI.ShoppingSource(name, fn)`: registers `fn()` returning rows `{ itemID, count, cost, available, note, fromStock }` (`note`: the "for …" text for this source's part; `fromStock`: how many of this character's owned copies the source already counts as used, so lists don't count them again). Registering the same name again replaces it.
- `AuctionValueAPI.ShoppingChanged()`: the source's rows changed; the panel redraws (once per frame).
- Documented in `auction-value/DEVELOPMENT.md` with the other API functions.

### CraftPlanner changes

- `AHPanel.lua` is deleted. CraftPlanner registers a source "Craft queue" that returns `State.ShoppingList(...)` rows with their `needText` as the note and `fromStock` from what its walk took from this character's stock (`Needs` already records it), and calls `ShoppingChanged()` from `State.OnChange` and its refresh. Without AuctionValue there is no panel (CraftPlanner's costs already need AuctionValue).
- CraftPlanner's README.txt and DEVELOPMENT.md point to AuctionValue's panel.

### Commands, README, docs

- `/av` unchanged; `/av list <name>` opens that list (optional; builder's call).
- AuctionValue README.txt gains a SHOPPING LISTS section; DEVELOPMENT.md documents lists, the panel and the API. CHANGELOG entry at release time.

## Constraints

- Forever only (interface 16001); verify any new API per `docs/forever-notes.md`. The panel code is already proven in game, so moving it is low risk; anything new (number edit boxes in scroll rows, context menu on the window's rows) follows patterns already in the repo where possible.
- No third-party libraries; `ns.NewWindow`, `ns.ScrollList`, `ns.Prompt`, `ns.Confirm`, `ns.MoneyText`, `ns.ItemName`.
- Tests minimal: the list logic, the stock share-out and the panel's merge of sources (both display modes).

## Left to the builder

- Exact column widths, the Want box widget, whether Want 0 removes or clamps.
- Exact wording of merged "for …" lines.
- Whether to add `/av list <name>`.

## Check in game afterwards

- Panel still works for CraftPlanner buys after the move (Next, quantity fill, mail count-down).
- Lists' rows appear in the panel, merge with queue buys, and drop out once owned.
- Want boxes and right-click menus in the `/av` window.
