# CraftPlanner

Prices, a buy/craft tree and "(+x)" counts in the profession window.

## What it shows

- **Reagent prices.** Next to each reagent in the recipe: `need × unit price` and `= cost`, using AuctionValue prices (sub-rows show it on one line).
- **Totals.** Under the reagents: the cost of the crafts in the amount box, what is still left to buy after your bags, the value of the result (after the 5% AH cut) and the profit.
- **Buy/craft toggle.** A reagent that some character of yours can craft has a small coin/hammer button. Set to craft, it shows the reagent's own reagents indented below it, priced the same way, and the cost of crafting replaces the buying price. The choice is remembered per item. Chains are followed a few levels deep and a recipe that needs itself is priced as buying.
- **(+x).** Next to a reagent: how many more copies your group owns in this character's bank and mail and in other characters' bags, bank and mail (equipped items are not counted). In the recipe list: how many more crafts your group's stock allows than this character can make. "Group" is the realm and faction.

## Click-through and breadcrumbs

Click a reagent you can craft (its slot, its price or a sub-row, whether it is set to buy or craft) and its recipe opens, switching profession if needed, with the craft amount already set to what the parent recipe needs, less what you hold. For a sub-row, bags are used first at every level above it too, the same way as `To buy`. Shift-click still links the reagent. Only recipes this character knows are opened. A recipe in the open profession is selected straight from the list; one in another profession (or hidden from the list by a search, filter or collapsed category) is asked for from the server. A reagent an alt crafts is marked "‹Alt› crafts" and does nothing when clicked.

The amount you navigated with is kept: while the recipe you clicked through to is shown, the totals and any deeper click use the crumb's amount, even when Blizzard has lowered the amount box or disabled it because you lack the reagents. Changing the box yourself (typing, the arrows or the mouse wheel) switches back to the box's amount.

A breadcrumb bar (`Name ×N › Name ×N`) appears at the top of the recipe pane once you have clicked through. Click a crumb to go back to it with its amount. The trail clears when you close the window or pick a recipe from the list.

## Options and commands

`/cp` or Esc > Options > AddOns > CraftPlanner:

- Show reagent prices and the craft tree
- Show (+x) on profession reagents
- Show (+x) in the recipe list
- Price source: current low, median or high, or 7-day low, median (default) or high. High is the quantity-weighted 75th percentile.

## Optional dependencies

- **AuctionValue** for prices. Without it prices read `?`.
- **GlobalInventory** for the (+x) counts. Without it there is no (+x).

## Known limits

- Recipes are learned by opening each profession once. A recipe only an alt knows (or one never opened) cannot be opened from here.
- Recipe capture is skipped while the recipe list has a search or a filter on; clear them and it records on the next update.
- Forgetting recipes: an unfiltered capture forgets that profession's recipes the character no longer knows, and a profession the character drops is forgotten when it is dropped (CraftPlanner must be enabled on that character at the time). A deleted character is removed with "Forget a character" in the options (forgetting it in GlobalInventory does the same).
- Blizzard clamps the craft amount box to what the reagents you hold allow (or disables it at 0). CraftPlanner keeps planning with the navigated amount, but Create crafts what the box says.
- When the tree does not fit above the Create button, later sub-rows collapse into one `+n more…` row; hover it for the list.
- When the reagent slots alone do not fit in one column (usually 6 or more basic reagents), Blizzard's own grid stays: each slot shows its cost along its bottom edge, with no sub-rows and no `+n more…`. The totals are still shown.
- Recrafting, salvaging, guild, linked and NPC crafting, and the minimized window keep Blizzard's layout.
- Settings from before the split are not carried over: AuctionValue's tooltip and price-source options and GlobalInventory's "(+x)" toggles start again at their defaults here and in AuctionTooltip.

## Untested in game

This has only been checked offline. Things to check in game:

1. With AuctionValue and/or GlobalInventory disabled, open a profession and switch recipes: no Lua errors, prices read `?`.
2. A recipe with 5 basic reagents: one column, `need × unit`, `= cost` and any crafter on three lines to the right of each slot, all inside the form's right edge.
3. Set a reagent to craft with the toggle: sub-rows appear, nested crafts are indented and the next slot moves down.
4. Switch from a recipe with many reagents to one with fewer, filter the list, change tab and come back: no duplicated or stale sub-rows, no slots floating out of place.
5. Click Create and Create All after the re-layout: no "action blocked" or taint message.
6. A recipe only an alt knows: grey "‹Alt› crafts" and no error.
7. A tall tree shows `+n more…` above the Create button row and its tooltip lists the hidden rows.
8. Change the amount box: totals update about 0.2 s later. Profit is red when negative and grey "incomplete" when a price is missing.
9. Turn "Show reagent prices" off in `/cp`: Blizzard's grid returns and our frames disappear.
10. Recrafting, guild/linked/NPC crafting and the minimized window show Blizzard's normal layout.
11. Click a craftable reagent's slot, set to buy and then to craft: its recipe opens either way, in another profession too, with the amount box set (clamped by Blizzard if you lack the reagents). Shift-click on the slot still links it.
12. The breadcrumb bar shows at the top of the recipe pane without overlapping the recipe icon or name; clicking an earlier crumb goes back with its amount; closing the window or picking from the list clears it.
13. Clicking a crumb or reagent that switches profession keeps the trail (it may close and reopen the window).
14. A recipe with 6 or more basic reagents: if the column does not fit, Blizzard's two-column grid stays, each slot shows its cost along its bottom under the name, no sub-rows, totals under the grid, nothing past the form's edge.
15. A recipe with optional reagents: the "Optional Reagents" box sits under our totals line (not over our rows) and comes back under the reagents when prices are turned off.
16. A reagent costing hundreds or thousands of gold: its price lines and the totals are cut with "…" at the form's edge, never wrapped onto the next row.
17. Click through to a reagent you lack the materials for: the crumb shows ×N, the box is greyed out at 0 (or lower than N), and the totals still show ×N. Click a deeper reagent from there: the crumb keeps ×N. Type an amount into the box: the totals follow the box.
18. On an alt, drop a profession (with CraftPlanner enabled), then log in on another character: the alt no longer shows as a crafter. Forget a character in CraftPlanner's options, and in GlobalInventory's: either one removes its recipes.
