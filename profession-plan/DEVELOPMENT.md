# ProfessionPlan: development

For working on ProfessionPlan in this repository. What it does is in [`ProfessionPlan/README.txt`](ProfessionPlan/README.txt), which ships with the addon.

## Install

Link or copy the `ProfessionPlan` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Regenerating the recipe data

```sh
# into an empty scratch directory: SkillLineAbility, SpellName, SpellReagents, SpellEffect,
# ItemEffect, ItemXItemEffect, ItemSparse and TradeSkillCategory as <Table>.csv from
# https://wago.tools/db2/<Table>/csv?build=1.60.1.70938
python3 -I scripts/gen-recipes.py <that directory>
```

## Tests

```sh
luajit tests/run.lua          # from profession-plan/: skill maths, the planner, Make money
luajit shared/tests/run.lua   # from the repository root
```

## Untested in game

Only checked offline. To check in game:

1. `/pp` opens the window; the profession dropdown (200 wide, so `Leatherworking (178)` fits), the tabs, the skill boxes, Reset, the checkboxes and the minimum-profit dropdown all work and don't overlap.
2. Opening a profession window records known recipes (a known recipe loses its Learn row).
3. Opening a profession trainer records costs and skill requirements: Learn rows show `Train (cost)`, and rank rows show their cost. Check that `GetTrainerServiceSkillReq` gives the profession's name and that rank services ("Journeyman" etc.) are recognised.
4. [Queue] adds the crafts to CraftPlanner's tracker, unlearned recipes too: the tracker names one by its item and lists its reagents to buy; once learned, crafting it counts down the entry.
5. The current-skill row highlight follows skill-ups.
6. Right-click → Exclude takes a recipe out of the route, and the Level tab's Excluded (N) button counts it (the shown profession's only). That button lists the shown profession's excluded recipes, Options → Excluded recipes → Choose... every profession's (`Name (Profession)`), A–Z as ticked checkboxes; unticking one lets routes use it again without closing the menu, and Clear all lets back in everything listed.
7. Lock (Level tab, top right) keeps the shown route: price scans, skill-ups and newly known recipes don't change it, the skill boxes, Reset, the recipes dropdown and Excluded are greyed out (text too), right-click Exclude is greyed with an "Untick Lock" note, Lock itself is greyed when there is no route to keep (e.g. no prices), the summary starts with `Locked ·`, and it survives `/reload`. Unticking plans live again. Locks are per character and per profession.
8. Money columns fit large amounts without cutting them off.
9. The scroll button right of the chat-link button in the profession window (`ProfessionsFrame.CraftingPage.LinkButton`) looks like it (frame in BACKGROUND, `INV_Scroll_03` icon above it, hover and pressed atlases swapped by hand), doesn't overlap the search box or the close button, hides with the rank bar and for gathering professions (Mining, Herbalism, Skinning, Fishing), and opens the window on the open profession (`C_TradeSkillUI.GetBaseProfessionInfo`); a second click closes it.
10. The recipes dropdown's menu stays open while ticking Trainer recipes / Recipe items, and the button text (set with `SetSelectionText`, not used elsewhere in the repo yet) follows the ticks. Settings from the three-choice dropdown carry over (migration 3).
11. Options → Routes: fewer crafts: the slider label shows coin icons (`GetMoneyString`), dragging and the steppers work, and Type amount... opens the popup, sets the slider and survives `/reload`. The window is now 768 wide with 20 rows: check it fits on small screens.
12. The redesigned window: the portrait shows the profession's icon (`GetProfessionInfo`'s, or `ICONS` in Window.lua for unlearned ones: check those paths exist), the tabs under the window switch and look selected, the column headings line up with the row columns on both tabs, the stripes are subtle, Lock sits top right clear of the close button, and every control shows its tooltip, disabled ones too (`SetMotionScriptsWhileDisabled`, not used elsewhere in the repo).
13. Settings from before the shared price options carry over (`ns.MigrateSettings` in Core.lua): Reagent price source becomes Buy price, Crafted item price source becomes Sell price, and "Routes: crafted items are sold" becomes Use vendor when higher (Best: on, On the auction house: off), Sell price Vendor (To a vendor) or Routes: count sales off (Not counted).
14. Total cost, Sold at, Crafted value and Profit (2026-12-16): the headings line up with the row columns in the wider (1090) window, step names still fit, Profit's +/- colours, `none` for enchants.
15. Locked route learn steps (2026-12-16): learn a recipe a locked route asks for, and its Learn row goes and the totals drop by its cost.

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon for crafting professions: the cheapest way to level one, and what is profitable to craft right now. Prices come from **AuctionValue**; **[Queue]** buttons hand crafts to **CraftPlanner**'s queue, whose tracker and auction house panel do the buying.

It ships every crafting recipe of Alchemy, Blacksmithing, Cooking, Enchanting, Engineering, First Aid, Leatherworking and Tailoring (generated from the game's DB2 tables), so it shows recipes you don't know yet, not only the ones you have.

### Window

`/pp` opens it, and so does the scroll button next to the chat-link button in the profession window: that one opens it on the open profession (or closes it when it already shows that one; for a profession the plan doesn't cover it just toggles). Pick a profession at the top left: only the character's own, with its skill (every profession when it has none, or before its skills load); the portrait shows its icon. Tabs (Level up, Make money) hang under the window. The first line holds the profession, the skill range and Lock (top right); the second the tab's own controls. The list has column headings and striped rows. Every control has a hover tooltip; disabled ones still show it (`SetMotionScriptsWhileDisabled`) and say to untick Lock when that is why. Drag the title to move it; Esc closes it.

### Level

The cheapest route from **Skill** to **to**. Skill starts at your current skill (1 without the profession) and the target at the end of your current rank (75, 150, 225 or 300). Type other values to plan ahead; **Reset** goes back to your own.

- Each row is a stretch of skill made with one recipe: `112-125  Brown Linen Pants ×16 (yellow)  1g 10s  [Queue]`. The craft count is what you can expect to need: orange recipes always give a point; from yellow to grey the chance falls to nothing, as `(grey − skill) / (grey − yellow)`.
- **Learn** rows come before the first craft of a recipe you don't know: from a trainer (with its cost once a trainer has been visited) or a recipe item (its vendor or auction price).
- **Train Journeyman/Expert/Artisan** rows come at 75, 150 and 225 when you haven't trained the next rank yet.
- The row your current skill is in is highlighted.
- **Reagents you can craft** (a bolt of cloth, say) cost the cheaper of buying them and crafting them from their own reagents, any number of levels down, as long as this character knows the recipe. Hover a step: such reagents say `(craft)`.
- **Reagent prices:** the shared **Buy price** option (`buySource`, `ns.Price.Buy` in Common.lua); by default Listings, what buying them right now costs, from the latest AuctionValue scan's listings (AuctionValue keeps them unless "Keep price ladders" is off). The more a route buys of something, the further up the listings it goes, so the route is planned again at the amounts it buys until those settle. **To buy** is the exact listing cost of what isn't in your bags. Make money prices one craft at the cheapest listings.
- **Sales are naive:** a route or Make money row counts every crafted item as sold at the **Sell price** today: no undercutting, no lost deposits, nothing left unsold. Hover the total at the bottom (`(?)`) for this. A route step whose items are counted as sold on the auction house gets a warning icon when it makes more than 25% of what the latest scan listed (or any when none are listed); the share is **Routes: flood warning** in options (Off, 10-100%). Steps that sell to a vendor never warn.
- **Skill from crafted reagents:** a reagent of the same profession that isn't grey yet gives skill when you craft it, so a step may craft it even where buying is a little cheaper, when the extra points make each point cheaper overall. The step's crafts then count the bolts' points, and it gets a fold arrow: click it to list what it crafts along the way (`Bolt of Linen Cloth ×172 (for skill)`, or `(cheaper to craft)` once it's grey), and hover those for their own reagents and what crafting them costs against buying them at your Buy price. [Queue] also switches those reagents to craft in CraftPlanner, so its queue makes them.
- **Selling what you craft:** what the crafted items fetch is taken off the cost, priced by the shared sell options (`ns.Price.Sell` with the recipe's generated vendor price `v`): **Sell price** (`sellSource`, default Now low), **Use vendor when higher** and **Take off the AH cut** (both on by default). **Routes: count sales** (`countSales`, default on) turns this off for routes; Make money always counts sales. A step's cost is net of that; one that sells for more than it costs shows a green `+` (a profit), as Make money does. A craft that sells for more than it costs counts as free when choosing recipes, not as a gain, so the route never grinds extra crafts for profit.
- Each step shows the colours it goes through (`orange-green`).
- The summary (bottom right) shows the route's cost (or profit), what you spend and what the crafts sell for, and what you still have to buy after your bags, with crafted reagents broken down into what they're made of.
- **Recipes dropdown** (also in Options as two checkboxes, `useTrainer` and `useItems`): known recipes are always used; ticking *Trainer recipes* adds recipes to learn from a trainer (with Learn rows), ticking *Recipe items* adds recipes taught by a recipe item a vendor or the auction house has been seen selling (by AuctionValue). Both are ticked by default. The button reads *Known recipes only*, *Known + trainer*, *Known + recipe items* or *Known + trainer + recipe items*. Old settings move over: Recipe items off became *Known + trainer* (migration 2), and the three-choice dropdown's choice becomes the matching ticks (migration 3).
- **Lock** keeps the shown route as it is (saved per character and profession in `ProfessionPlanData.locked`, recipes stored by id through `Plan.Freeze`/`Plan.Thaw`). Prices, skill-ups, newly known recipes and exclusions no longer re-plan it; the current-skill highlight, flood warnings and "to buy" still follow the live game. Learn steps aren't saved (`Plan.Freeze` drops them and their cost): `Plan.Learns` derives them from the craft steps each time, before a recipe's first craft step when the character doesn't know it now (`Knowledge.Known`), so a recipe learned since locking loses its Learn row and its cost leaves the totals. Live routes get their learn steps from the same function. If a later data update drops one of its recipes, the window asks to untick it.
- **Level tab columns**: Total cost is the step's `spend` (reagents bought, crafted reagents' materials included; frozen in a locked route), Sold at is where that value comes from (`Cost:Sale(recipe, true)`'s second result: `Vendor`, or the `sellSource` label from `ns.Price.SELL_SOURCES` for an auction price; `none`/`?` as for the value), Crafted value is crafts × `Cost:Value(recipe, true)` at today's Sell price whether or not routes count sales (`none` for recipes without an item, `?` unpriced), Profit is value − total cost with `gainMoney`: amount and sign green with + or red with −. Learn and rank rows show their cost as a loss under Profit. The window is 1090 wide for the three columns.
- Hover a row for the item, its skill colours and the reagents with their prices. Right-click a step to keep that recipe out of routes (the **Excluded (N)** button next to the recipes dropdown, or Options → Excluded recipes, lets them back in one at a time or all). Use it for recipes you can't get, such as a specialization's.

The planner looks at the whole route: it charges a recipe's learn cost once, and switches recipes where that is cheaper overall. Every craft counts as costing 1 copper more, so among equally cheap routes the one with fewer crafts wins; **Routes: fewer crafts** in the options raises that: a slider from Off to 10g (10c steps), and **Type amount...** next to it takes an exact amount (`1g 50s`, `75s`, `20c`; a number alone is silver; capped at 10g; unreadable text changes nothing). The old dropdown's values carry over; Off moved from 1 to 0 (migration 4), and the planner still counts at least 1c a craft.

### Make money

Every recipe that makes an item, best profit per craft first: what the crafted items fetch (by the sell options, as in routes, even when Routes: count sales is off), less its reagents (crafted ones at the cheaper of buying and crafting). The row shows the profit, how many the latest scan listed, the reagent cost and **[Queue]** (queues 1 craft; change the amount in CraftPlanner's tracker). Recipes you don't know are greyed out with how to get them, or which of your characters knows them. By default it lists recipes you know and those your current skill can learn (a trainer recipe's learn skill is estimated until a trainer has been visited); tick **Above my skill** for the rest. **Minimum profit** and **Only recipes I know** narrow the list further. Enchants make no item and aren't listed.

### What it learns as you play

- **Known recipes:** opening a profession window records what this character knows. Through CraftPlanner, it also knows which of your other characters know a recipe.
- **Profession trainers:** opening one reads everything it teaches (its filters are switched on for the read and put back), with the skill each recipe needs and its cost, and the cost of the next rank. Until then, a trainer recipe's learn skill is estimated as `yellow − (grey − yellow)`, which is how long classic trainer recipes stay orange.
- **Recipes Forever doesn't teach:** the game data has recipes Forever doesn't offer. Season of Discovery recipes are left out of the data. Once trainers of a profession have been read, a trainer recipe they didn't list is no longer used, up to the highest skill they asked for. Above that, exclude it with a right-click.

The data is account-wide.

### Optional dependencies

- **AuctionValue** for prices. Without it everything reads `?` and there is no route.
- **CraftPlanner** for [Queue] and for what your other characters know. [Queue] works on recipes nobody has learned yet: it passes the recipe from our data (`Data.PlannerInfo`) to `CraftPlannerAPI.Enqueue`, which stores it for the queue. Enchants (no item made) can only be queued once known.
