# CraftPlanner

Prices, a buy/craft tree and "(+x)" counts in the profession window.

## What it shows

- **Reagent prices.** Each reagent in the recipe shows `need × unit price = cost`, using AuctionValue prices.
- **Totals.** Under the reagents: the cost of the crafts in the amount box, what is still left to buy after your bags, the value of the result (after the 5% AH cut) and the profit.
- **Buy/craft toggle.** A reagent that some character of yours can craft has a small coin/hammer button. Set to craft, it shows the reagent's own reagents indented below it, priced the same way, and the cost of crafting replaces the buying price. The choice is remembered per item. Chains are followed a few levels deep and a recipe that needs itself is priced as buying.
- **(+x).** Next to a reagent: how many more copies your group owns in this character's bank and mail and in other characters' bags, bank and mail (equipped items are not counted). In the recipe list: how many more crafts your group's stock allows than this character can make. "Group" is the realm and faction.

## Click-through and breadcrumbs

Click a reagent set to craft and its recipe opens, switching profession if needed, with the craft amount already set to what the parent recipe needs, less what you hold. Only recipes this character knows are opened. A reagent an alt crafts is marked "‹Alt› crafts" and does nothing when clicked.

A breadcrumb bar (`Name ×N › Name ×N`) appears at the top of the recipe pane once you have clicked through. Click a crumb to go back to it with its amount. The trail clears when you close the window or pick a recipe from the list.

## Options and commands

`/cp` or Esc > Options > AddOns > CraftPlanner:

- Show reagent prices and the craft tree
- Show (+x) on profession reagents
- Show (+x) in the recipe list
- Price source: current low, current median, 7-day low, 7-day median (default)

## Optional dependencies

- **AuctionValue** for prices. Without it prices read `?`.
- **GlobalInventory** for the (+x) counts. Without it there is no (+x).

## Known limits

- Recipes are learned by opening each profession once. A recipe only an alt knows (or one never opened) cannot be opened from here.
- Blizzard clamps the craft amount to what the reagents you hold allow, so the amount set by click-through can come out lower than needed.
- When the tree does not fit above the Create button, later sub-rows collapse into one `+n more…` row; hover it for the list.
- Recrafting, salvaging, guild, linked and NPC crafting, and the minimized window keep Blizzard's layout.

## Untested in game

This has only been checked offline. Things to check in game:

1. With AuctionValue and/or GlobalInventory disabled, open a profession and switch recipes: no Lua errors, prices read `?`.
2. Reagents form one column with the price text to the right. Check it fits inside the form; long gold amounts may run past the edge.
3. Set a reagent to craft with the toggle: sub-rows appear, nested crafts are indented and the next slot moves down.
4. Switch from a recipe with many reagents to one with fewer, filter the list, change tab and come back: no duplicated or stale sub-rows, no slots floating out of place.
5. Click Create and Create All after the re-layout: no "action blocked" or taint message.
6. A recipe only an alt knows: grey "‹Alt› crafts" and no error.
7. A tall tree shows `+n more…` above the Create button row and its tooltip lists the hidden rows.
8. Change the amount box: totals update about 0.2 s later. Profit is red when negative and grey "incomplete" when a price is missing.
9. Turn "Show reagent prices" off in `/cp`: Blizzard's grid returns and our frames disappear.
10. Recrafting, guild/linked/NPC crafting and the minimized window show Blizzard's normal layout.
11. Click a crafted reagent: its recipe opens, in another profession too, with the amount box set (clamped by Blizzard if you lack the reagents).
12. The breadcrumb bar shows at the top of the recipe pane without overlapping the recipe icon or name; clicking an earlier crumb goes back with its amount; closing the window or picking from the list clears it.
13. Clicking a crumb or reagent that switches profession keeps the trail (it may close and reopen the window).
