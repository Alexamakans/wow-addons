# CraftPlanner: development

For working on CraftPlanner in this repository. What it does is in [`CraftPlanner/README.txt`](CraftPlanner/README.txt), which ships with the addon.

## Install

Link or copy the `CraftPlanner` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## CraftPlannerAPI

A global table for other addons (ProfessionPlan uses it).

| Function | Returns |
|---|---|
| `Needed(guid)` | `{ [itemID] = count }`: what that character's own queue takes from its bags |
| `Sends(guid)` | That character's outgoing sends, each with `toName` |
| `Knows(recipeID)` | Full names of this realm and faction's characters who know the recipe, this character first, or nil |
| `Enqueue(recipeID, count, craftItems, info)` | Queues `count` crafts for this character, like the "Add to queue" row; true when queued. `craftItems` (optional): item IDs whose reagent toggle is switched to craft first. `info` (optional, `{ output, qmin, qmax, slots, skillLine }` as recorded): the recipe, for one no character has learned yet; stored without marking anyone as knowing it, and never over recorded data |
| `OnChange(fn)` | Calls `fn()` after the queue's needs are recomputed |

## Untested in game

This has only been checked offline. Things to check in game:

1. Reagent slots inside the scroll pane: click, Shift-click link, tooltip, quality/optional flyouts, Create and Create All, and no "action blocked" or taint error. The reparenting is unverified; if this fails, the fallback in the design is our own slot rows.
2. With AuctionValue and/or GlobalInventory disabled, open a profession and switch recipes: no Lua errors, prices read `?`.
3. A recipe with 5 basic reagents: one column, `need × unit`, `= cost` and any crafter on three lines to the right of each slot, all inside the form's right edge.
4. Set a reagent to craft with the toggle: sub-rows appear, nested crafts are indented and the next slot moves down.
5. Switch from a recipe with many reagents to one with fewer, filter the list, change tab and come back: no duplicated or stale sub-rows, no slots floating out of place.
6. Click Create and Create All after the re-layout: no "action blocked" or taint message.
7. A recipe only an alt knows: grey "‹Alt› crafts" and no error.
8. Change the amount box: totals update about 0.2 s later. The totals table reads cleanly: divider on top, Per item and Total columns lined up, money right-aligned and not cut off, profit green or red, `?` when a price is missing, and one column for a single item.
9. Turn "Show reagent prices" off in `/cp`: Blizzard's grid returns and our frames disappear.
10. Recrafting, guild/linked/NPC crafting and the minimized window show Blizzard's normal layout.
11. Click a craftable reagent's slot, set to buy and then to craft: its recipe opens either way, in another profession too, with the amount box set (clamped by Blizzard if you lack the reagents). Shift-click on the slot still links it.
12. The breadcrumb bar shows at the top of the recipe pane without overlapping the recipe icon or name; clicking an earlier crumb goes back with its amount; closing the window or picking from the list clears it.
13. Clicking a crumb or reagent that switches profession keeps the trail (it may close and reopen the window).
14. A recipe with optional reagents: the "Optional Reagents" box sits under the last reagent row inside the scroll pane (not over any row) and comes back under the reagents when prices are turned off.
15. A reagent costing hundreds or thousands of gold: its price lines and the totals are cut with "…" at the form's edge, never wrapped onto the next row.
16. Click through to a reagent you lack the materials for: the crumb shows ×N, the box is greyed out at 0 (or lower than N), and the totals still show ×N. Click a deeper reagent from there: the crumb keeps ×N. Type an amount into the box: the totals follow the box.
17. On an alt, drop a profession (with CraftPlanner enabled), then log in on another character: the alt no longer shows as a crafter. Forget a character in CraftPlanner's options, and in GlobalInventory's: either one removes its recipes.
18. Wheel scrolling works, and the scrollbar appears only when the column is taller than the pane.
19. The scroll position resets to the top on a new recipe and is kept when the same recipe refreshes.
20. Fold arrows, summary rows and Fold all are remembered across recipes and after a /reload.
21. Flat list mode: the "To buy" rows, the tooltip on a crafted slot's price, and "Nothing to buy" when bags cover everything.
22. Prices off, then on again: Blizzard's layout comes back with the optional reagents in place, and our column returns.
23. The scrollbar's look: it sits over the form's right border.
24. The fold arrow textures point the right way (`▸` closed, `▾` open).
25. The fixed totals line does not overlap the "best quality" checkbox or the track-recipe checkbox at the bottom of the form.
26. Restore works for recraft, salvage, linked/guild/NPC lists and the minimized form.
27. Craft counting: finishing a craft of a queued recipe lowers its remaining count by one. This assumes the UNIT_SPELLCAST_SUCCEEDED spell ID equals the recipeID; if it doesn't, use TRADE_SKILL_ITEM_CRAFTED_RESULT's data instead.
28. Options > "Draw from" opens a menu with a checkbox per character (the account-wide choice), and the choice changes what the queues use. Untested in game: hovering a name opens a submenu (Account / Always / Never) for the logged-in character while clicking it still toggles the checkbox; picking one closes the menu, and on reopening the name shows " (always)" or " (never)".
29. Options > "Show craft queue tracker" is saved (see 34).
30. CraftPlannerAPI.Needed(guid) returns what a character's own queue takes from its bags, and CraftPlannerAPI.Sends(guid) returns its sends with the recipient's name.
31. The "Add to queue" row (box, -/+ arrows, button) in the form's bottom-left: placement, no overlap with the track-recipe or best-quality checkboxes or the totals table (which is lifted above it), hidden for recraft, NPC/guild/linked and the minimized window, and still shown (without overlapping Blizzard's own layout) with "Show reagent prices" off.
32. Add to queue while Blizzard's craft box shows 0 (no reagents): the box defaults to the planned amount, takes 1-9999 with no bag limit, and the wheel steps by 1.
33. Tree sub-rows read `have/need (+x) Name`: red when have is below need, white otherwise, cut with "…" rather than wrapped.
34. Tracker (untested in game): position under the objective tracker (and its default spot when that is hidden), the module-header look, collapse, right-click menu (Change amount..., Remove), left-click opening the recipe, live count-down on buy/mail/craft, the alt view, item names filling in after loading, and the Options checkbox showing/hiding it.
35. AH buy panel (untested in game): the docking and look beside the auction house, `SelectBrowseResult` with a hand-made `{itemKey, minPrice = 0}` result, the quantity fill for commodities (via `CommoditiesQuantitySelectionChanged`, on the commodity search results), the item list for non-commodities, the Next order, and the count-down after Buy Now once the mail arrives.
36. The tracker sits right under the last section the objective tracker shows (Quests, Achievements, ...), following it as quests are added, removed or collapsed, and under "All Objectives" when everything is collapsed. It follows the tracker's layout by hooking its background's `SetPoint` and show/hide; no taint from those hooks.
37. No taint or "action blocked" on Buy Now after pressing Next or clicking a row in the AH buy panel.
38. A queued recipe nobody has learned (from ProfessionPlan) shows in the tracker by its item name with its reagents to buy; clicking it does nothing until learned; after learning it, crafting counts it down.
39. Enchanting: after opening the profession, a queued enchant (no output item) lists its reagents in the tracker and the AH buy panel. Recorded only when `schematic.recipeType == Enum.TradeskillRecipeType.Enchant` with at least one reagent slot.

## Tests

```sh
cd craft-planner && luajit tests/run.lua
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

Prices, a buy/craft tree and "(+x)" counts in the profession window.

### What it shows

- **Reagent prices.** Next to each reagent in the recipe: `need × unit price` and `= cost`, using AuctionValue prices (sub-rows show it on one line).
- **Totals.** A small table fixed above the Create button, below the scrolling reagent pane: **Cost**, **Value** (the sell price from the options: shared `ns.Price.Sell`, so the AH cut and vendor-when-higher follow the settings) and **Profit** (green, or red when negative) per crafted item and in total for the crafts in the amount box, plus what is still left to **buy** after your bags. A recipe that makes several items per craft is counted at its average yield, and the total header says how many items that is. With a single item the table has one column. `?` means a price is missing; hover the table for an explanation.
- **Buy/craft toggle.** A reagent that some character of yours can craft has a small coin/hammer button. Set to craft, it shows the reagent's own reagents indented below it, priced the same way, and the cost of crafting replaces the buying price. The choice is remembered per item. Chains are followed a few levels deep and a recipe that needs itself is priced as buying.
- **Scroll pane and folding.** The reagent slots, their sub-rows and the optional and finishing reagents sit in one scrolling column; the totals stay fixed above the Create button. A crafted reagent's own reagents are folded until you open them: click its fold arrow (or its `▸ N reagents` summary row, which also shows the cost). `Unfold all` / `Fold all` beside the "Reagents:" label opens or folds everything. What is open is remembered across recipes and sessions. Rows indent for 2 levels; deeper ones get one grey `›` per extra level.
- **Queue.** The "Add to queue" row at the bottom of the recipe form queues N crafts (any amount, 1-9999) of the open recipe for this character.
- **Have/need.** Tree sub-rows show `have/need` (red when short) and the "(+x)" held elsewhere.
- **Flat list.** Options > Reagent display > Flat list shows only the slots, then a "To buy" list merged across every level (icon, name ×amount, cost; highest cost first, unknown last), or "Nothing to buy". Hovering a crafted slot's price lists its whole tree.
- **(+x).** Next to a reagent: how many more copies your group owns in this character's bank and mail and in other characters' bags, bank and mail (equipped items are not counted). In the recipe list: how many more crafts your group's stock allows than this character can make. "Group" is the realm and faction.

### Click-through and breadcrumbs

Click a reagent you can craft (its slot, its price or a sub-row, whether it is set to buy or craft) and its recipe opens, switching profession if needed, with the craft amount already set to what the parent recipe needs, less what you hold. For a sub-row, bags are used first at every level above it too, the same way as `To buy`. Shift-click still links the reagent. Only recipes this character knows are opened. A recipe in the open profession is selected straight from the list; one in another profession (or hidden from the list by a search, filter or collapsed category) is asked for from the server. A reagent an alt crafts is marked "‹Alt› crafts" and does nothing when clicked.

The amount you navigated with is kept: while the recipe you clicked through to is shown, the totals and any deeper click use the crumb's amount, even when Blizzard has lowered the amount box or disabled it because you lack the reagents. Changing the box yourself (typing, the arrows or the mouse wheel) switches back to the box's amount.

A breadcrumb bar (`Name ×N › Name ×N`) appears at the top of the recipe pane once you have clicked through. Click a crumb to go back to it with its amount. The trail clears when you close the window or pick a recipe from the list.

### Craft queue tracker

A pinned "Craft Queue" tracker under the objective tracker's last shown section (its own frame, so the objective tracker is not tainted), toggled in Options. It lists one block per queued recipe (`Item ×remaining`; left-click opens the recipe if this character knows it, right-click offers Change amount... and Remove) and the groups To craft, To collect, Requested, To buy (`have/need`; other characters' buys follow as `Item ×count for Name`, since you can buy them here and mail them, leaving out items that bind when picked up and quest items), To send (by recipient) and To craft for others. Empty groups are hidden; the frame hides when nothing is listed. The arrow in the header collapses it.

### Auction house buy list

The queue's buys appear in AuctionValue's Shopping panel (needs AuctionValue; without it nothing shows). `Shopping.lua` registers the "Craft queue" source with `AuctionValueAPI.ShoppingSource`: this character's buys and other characters' (buy here, then mail them; items that bind when picked up and quest items are left out). Each row carries `fromStock` (what the queue already takes from this character's own stock plus what it is to send to other characters' queues, `byChar[guid].fromStock`), so AuctionValue's lists do not count it again; items with stock used but nothing to buy are sent with count 0 and not shown. `ShoppingChanged` is called on `State.OnChange`. The panel shows, per row, the icon, name, `×count` (with ` for Name`, or `(6 for Name)` when part is for another character) and the exact cost (`?` if unpriced); a red "only N listed" line appears when the auction house has fewer than needed. Clicking a row opens that item's buy page (commodities get the needed quantity filled in; for other items the row stays highlighted so the count stays visible). **Next** opens the first row that is not the current one and is disabled when none is left. Purchases arrive by mail, so rows count down once GlobalInventory sees the mail.

### Optional dependencies

- **AuctionValue** for prices (without it prices read `?`) and for the Shopping panel (without it no buys show).
- **GlobalInventory** for the (+x) counts. Without it there is no (+x).

### Known limits

- Recipes are learned by opening each profession once. A recipe only an alt knows (or one never opened) cannot be opened from here.
- Recipe capture is skipped while the recipe list has a search or a filter on; clear them and it records on the next update.
- Forgetting recipes: an unfiltered capture forgets that profession's recipes the character no longer knows, and a profession the character drops is forgotten when it is dropped (CraftPlanner must be enabled on that character at the time). A deleted character is removed with "Forget a character" in the options (forgetting it in GlobalInventory does the same).
- Blizzard clamps the craft amount box to what the reagents you hold allow (or disables it at 0). CraftPlanner keeps planning with the navigated amount, but Create crafts what the box says.
- Concentration (not used on Forever) is anchored to the finishing reagents and may sit outside the pane.
- Blizzard's help-plate tutorial highlight boxes do not match the new column (cosmetic).
- Recrafting, salvaging, guild, linked and NPC crafting, and the minimized window keep Blizzard's layout.
- Settings from before the split are not carried over: AuctionValue's tooltip and price-source options and GlobalInventory's "(+x)" toggles start again at their defaults here and in AuctionTooltip.

### Prices

- Prices come from the shared `ns.Price`: reagents use `buySource` (`ns.Price.Buy`, passed the amount needed and returning the unit price for it; the bulk ladder cost still comes from AuctionValue's `CostFor`), crafted items use `sellSource`, `vendorWhenHigher` and `ahCut` (`ns.Price.Sell`). `Plan.Value` and `Plan.Summary` take the net per-item value and no longer apply the 5% cut themselves. Old `source`/`outputSource` settings are converted by `ns.MigrateSettings` in Core.lua (unknown values fall to the default). Untested in game: the new options and migration on a real saved profile.
