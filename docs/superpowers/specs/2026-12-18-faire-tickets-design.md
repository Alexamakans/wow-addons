# FaireTickets: design

2026-12-18. An addon that says which Darkmoon Faire turn-in is the cheapest way to get prize tickets, and turns "I want these prizes" into a shopping list.

## Why

The Faire pays tickets for repeatable turn-ins of materials and crafted items, and trades tickets for prizes. Working out which turn-in is cheapest per ticket means pricing every one against the auction house, and against crafting where the item can be crafted. Then you still have to work out how many to buy for the prizes you want. The addon does both.

## Goals

- Learn the Faire's turn-ins (what each asks for, how many tickets it pays) and its prizes (what each costs in tickets at the prize vendors) from what the player sees at the Faire NPCs. Nothing about them is hardcoded.
- Rank every learned turn-in by cost per ticket. Price each item asked for as bought on the auction house, and, where Forever's recipes can make it, as crafted from bought materials. Use the cheaper and say which.
- Take a ticket target, either typed or as the total of the ticked prizes, and make a shopping list that reaches it as cheaply as possible, counting what the player already owns.

## Non-goals

- No built-in list of turn-ins, prizes or rewards from Classic or elsewhere.
- No crafting chains deeper than one level: a recipe's materials are always priced as bought.
- No detecting prizes already bought, no Faire schedule or location, no buying or turning in for the player.
- ProfessionPlan isn't involved: none of its files, data or generator.

## Anti-goals

- A guessed number shown as fact. A turn-in whose reward hasn't been seen, or an item with no price, is shown as unknown, never as zero or a Classic value.
- Chat output for results (repo rule). Everything is in the window.

## Approaches

1. **Standalone addon (chosen).** Optional AuctionValue (prices), CraftPlanner (who knows a recipe) and GlobalInventory (other characters' items). Recipe data comes from a new generator of its own. It works for players without a profession, and it's an errand apart from the profession window.
2. A tab in CraftPlanner: tied to the profession window, and adds Faire code to an addon that players use without the Faire.
3. Standalone, reading ProfessionPlan's recipe data: needs ProfessionPlan installed and changed to share it. The user ruled ProfessionPlan out.

## Design

### Names

Folder `faire-tickets/FaireTickets`, title "FaireTickets", slash `/faire` (no other addon here uses it). Saved: `FaireTicketsSettings` (account-wide, via `ns.DEFAULTS`), `FaireTicketsData` (account-wide: learned turn-ins and prizes), `FaireTicketsChar` (per character: ticked prizes, typed target).

### The ticket

The Darkmoon Faire Prize Ticket is item 19182 in Forever's `Item` table at build 70938 (no `ItemSparse` row: its name loads from the server, so show it through `ns.ItemName`). This ID is how the addon recognises Faire turn-ins and prizes, at any NPC.

### Learning

Turn-ins and prizes are world data, so they're shared by every character on the account (not keyed by `ns.Group()`). Each is keyed by quest ID (`GetQuestID()`), or for a vendor by `merchant:<npcID>:<itemID>`. A record is overwritten each time it's seen again, so changes on Forever replace old data. Each record keeps when it was last seen.

- **Turn-ins** are quests that pay tickets. The quest frame events give:
  - `QUEST_PROGRESS`: required items (`GetNumQuestItems`, `GetQuestItemInfo("required", i)`, `GetQuestItemLink("required", i)` for the ID).
  - `QUEST_DETAIL` and `QUEST_COMPLETE`: rewards (`GetNumQuestRewards`, `GetQuestItemInfo("reward", i)`, `GetQuestItemLink("reward", i)`), plus required items on `QUEST_DETAIL` where the game gives them.

  A quest is a turn-in once a reward of item 19182 has been seen. If Forever only shows rewards on `QUEST_COMPLETE` (open question 1), a turn-in can't be recognised before the player has completed it once. For that case, any quest whose requirements were seen is also kept as a *candidate*, with the NPC (ID from `UnitGUID("npc")`, name from `UnitName("npc")`). The window lists candidates from NPCs that have at least one known turn-in or prize, as "tickets unknown: turn one in once, or type the count". A typed count is marked as typed and replaced by the real one once it's seen. If rewards do show on `QUEST_DETAIL`, candidates are dropped from the build.
- **Prizes** are sold by vendors for tickets (the user is fairly sure of this). On `MERCHANT_SHOW` / `MERCHANT_UPDATE`, every merchant item with 19182 among its costs (`GetMerchantItemCostInfo`, `GetMerchantItemCostItem`) is a prize, with its ticket count, its item ID from `GetMerchantItemID` (or the link) and the vendor. If it turns out prizes are quests instead, learning them from the quest events is a small addition.

What still needs checking in game: which events carry requirements and rewards for these quests on Forever, whether reward info shows before the items are handed in, and the vendor cost API on the prize vendor. Ask the user for a `/run` check before relying on any of it; see Open questions.

### Recipes

`scripts/gen-faire-recipes.py` (new) writes `faire-tickets/FaireTickets/RecipeData.lua` from Forever's DB2 tables at the current build: for every item a crafting recipe makes, its recipes as `{ spellID, profession skill line, count made, reagents { itemID, count, ... } }`. It covers the same recipes `gen-recipes.py` keeps (the same tables, and dropping the "Season of Discovery" and uncategorised ones), but is a separate script with its own output. Any shared logic is copied, not imported, so changing one never changes the other's output. Generated, never hand-edited.

### Pricing

- Bought: `ns.Price.Buy(itemID, settings.buySource, n)`, with `ns.Price.BuyOptions` in the options (vendor wins when cheaper). Without AuctionValue every price is unknown.
- Crafted: per recipe, the sum of its reagents' bought prices divided by count made. The cheapest recipe counts. A recipe with any unpriced reagent has no crafted price.
- Each required item takes the cheaper of bought and crafted, and says which ("buy" / "craft: recipe name"). With CraftPlanner, `CraftPlannerAPI.Knows(recipeID)` (check that CraftPlanner's recipe IDs are these spell IDs before relying on it) names who knows the recipe. With no one, the row still shows the craft price, marked "no one knows this". Crafting's cost doesn't include learning the recipe.
- A turn-in's cost = the sum over its required items of count × the chosen unit price. Cost per ticket = cost / tickets. Unknown if any part is unknown.

### Owned items

Counted for this character with `C_Item.GetItemCount(itemID, true)` (bags and bank). With GlobalInventory, a tick in the window adds `GlobalInventoryAPI.Owned(itemID, { excludeOwnBags = true })` (the rest of the faction/ruleset group). Tickets owned (item 19182, same counting) come off the target.

### Target and shopping list (pure logic, tested)

- Target = the typed number, or the total of ticked prizes, minus tickets owned (never below 0).
- Owned materials come first: turn-ins that owned items fully cover are free. Use the ones with the most tickets per material first, as often as owned items allow.
- The rest of the target is filled at the lowest total cost to reach *at least* the remaining tickets. Each turn-in can be repeated without limit, so this is a min-cost unbounded knapsack over ticket counts, solved exactly with a table up to target + the largest ticket reward. It's small: targets are hundreds at most. Only turn-ins with a known cost and known tickets take part. Owned leftovers (partial cover) come off the amounts to buy, item by item.
- Result: turn-ins to do (× times), and per item: need, have, to buy, how (buy or craft, with a crafted item's reagents to buy instead), cost. Plus the total cost and the tickets it yields (which may be over the target).

### Window

`ns.NewWindow` (resizable, position and size saved) with `ns.ScrollList`s, like VendorFinder's.

```
FaireTickets                                                     [x]
Target: [  120 ] tickets   (ticked prizes: 110)  Have: 10 tickets
[x] count other characters' items
--- Turn-ins, cheapest per ticket ------------------------------------
 Thick Leather ×10      -> 5 tickets   buy      1g 20s /ticket
 Thorium Widget ×6      -> 6 tickets   craft    1g 45s /ticket  (Ana Smith)
 Rugged Leather ×10     -> ? tickets   turn one in once to learn
--- Prizes ------------------------------------------------------------
 [x] Orb of the Darkmoon       50 tickets
 [x] Amulet of the Darkmoon    50 tickets
 [ ] Darkmoon Necklace         ...
--- Shopping list -----------------------------------------------------
 Thick Leather    need 200  have 20  buy 180   21g 60s
 Thorium Bar      need 12   have 0   buy 12     3g 10s   (for 2 Thorium Widget)
                                         total 24g 70s for 122 tickets
```

The exact layout (tabs or sections, columns) is the builder's call within this content. Rows with unknown prices sort last and say why ("no price", "no recipe price"). Hovering an item row shows its item tooltip. Hovering a turn-in shows each required item's buy and craft price. The window refreshes when prices, bags or learned data change.

### Options

`ns.Options`: buy price source (`BuyOptions`), whether to consider crafting (on), and the GlobalInventory tick (also in the window). A minimap button (`ns.MinimapButton`, `showMinimap`) opens the window, as do `/faire` and the options. Default angle 135: the usual 20-degree slots are all taken, and the button can be dragged.

## Left to the builder

- File split, the window's exact layout, refresh throttling.
- How to show a candidate turn-in's NPC (name from `UnitName("npc")` at the time, stored).
- Tests: the target/shopping-list logic and the cost-per-ticket ranking (pure). Learning, pricing glue and the window are verified in game.

## Open questions (to check in game, not blockers)

1. Do the turn-in quests show their ticket reward before the items are handed in (`QUEST_DETAIL`), or only on `QUEST_COMPLETE`?
2. Prize vendors: do `GetMerchantItemCostInfo` / `GetMerchantItemCostItem` report the ticket cost?
3. Is the ticket's name "Darkmoon Faire Prize Ticket" (item 19182) on Forever?
