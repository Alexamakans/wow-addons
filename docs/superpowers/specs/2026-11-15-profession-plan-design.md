# ProfessionPlan — design

## Intent

Inspired by the Forever addon Crafter's Journal, the user wants its two core functions
in this repository's style:

1. **Leveling:** the cheapest way to take a crafting profession from its current skill
   to a target, step by step, priced from the user's own auction house data.
2. **Make money:** what is profitable to craft right now.

Both must see **every recipe**, not only the ones a character has learned, so the addon
ships a recipe database generated from the game's DB2 tables.

## Goals

- A new addon, **ProfessionPlan** (`/prof`), with one window and two tabs: **Level** and
  **Make money**. Esc closes it, the title drags it (like AuctionValue's window).
- Professions: Alchemy, Blacksmithing, Enchanting, Engineering, Leatherworking,
  Tailoring, Cooking, First Aid. A profession dropdown defaults to the current
  character's first crafting profession.
- **Level tab**
  - From/to skill boxes. From defaults to the character's current skill in that
    profession (1 if they don't have it); to defaults to the end of the current rank
    (75/150/225/300). Max 300.
  - The route: rows of steps, consecutive skill points on the same recipe merged:
    `112-125  Brown Linen Pants ×16  (yellow)  1g 10s  [Queue]`.
    Learn steps sit before the first craft of a recipe that must be learned:
    `Learn: Pattern: Gray Woolen Robe (vendor 50s)` or `Train: Gray Woolen Robe (1s)`.
  - A total at the top, and a "to buy" total that subtracts what's in the character's
    bags (the route choice itself uses market prices; owned reagents are worth that).
  - The step containing the character's live skill is highlighted, and the window
    refreshes on skill change and on `AuctionValueAPI.OnChange`.
  - A **Recipe items** checkbox (on by default, saved): whether the route may use
    recipes taught by a recipe item.
  - Right-click a step → **Exclude this recipe** (saved, account-wide; a reset button
    in options). This is the escape hatch for recipes in the data that Forever doesn't
    actually offer.
- **Make money tab**
  - Rows sorted by profit per craft, best first:
    icon, name, profit per craft (green/red), number listed, `[Queue]`.
  - Profit per craft = sale price × `AH_CUT` × average items per craft − reagent cost.
  - Listed = the latest scan's quantity (`AuctionValueAPI.Current(key).q`); `none`
    when the scan missed it.
  - Recipes the character doesn't know are dimmed and show how to get them and the
    cost (train / recipe item price), and "known by <alt>" when an alt knows it.
  - A minimum-profit filter (dropdown: none, 10s, 25s, 50s, 1g, 2g 50s, 5g, 10g;
    saved). Rows with a missing price show `?` and sort last.
  - Recipes that create no item (enchants) are left out; they can't be sold.
- **[Queue]** calls `CraftPlannerAPI.Enqueue(recipeID, count)` (count = step crafts,
  or 1 on Make money, adjustable through CraftPlanner's tracker). Hidden when
  CraftPlanner isn't loaded or this character doesn't know the recipe yet.
- Hover a row: the crafted item's tooltip plus a reagent breakdown (need × unit price,
  source AH/vendor/?).

## Non-goals / anti-goals

- No shopping list, calculator or AH buy panel of its own: CraftPlanner's queue,
  tracker and AH panel already do that. Building a second one would be a failure.
- No chat output for results (repo rule): everything is in the window.
- No gathering professions (Mining smelting, Herbalism, Skinning, Fishing).
- No inventory-selling advice, recipe collection journal, waypoints, minimap button,
  or third-party libraries.
- Don't route through recipes the user can't realistically get: item-taught recipes
  are only used when a price for the recipe item is known (option b, below).

## Constraints

- Forever, interface 16001, build 1.60.1.70790. No third-party deps; shared code in
  `shared/Common.lua`, synced into the addon.
- Every item name through `ns.ItemName`.
- Minimal tests: only core correctness. Commit to main.

## Approaches

- **A. New addon, optional deps on AuctionValue and CraftPlanner** (picked). Ships
  the generated recipe data and owns both tabs; prices through `AuctionValueAPI`;
  CraftPlanner gains `Knows` and `Enqueue` on `CraftPlannerAPI`. Matches the repo's
  one-job-per-addon split and works (without Queue / alt knowledge) when CraftPlanner
  is off.
- B. Fold it into CraftPlanner. No new API, but CraftPlanner is already large and
  would carry the data file for everyone.
- C. No database, learned recipes only. Ruled out: can't show unknown recipes.

Which recipes a route may use was also decided: **(b)** recipes known or trainable,
plus item-taught recipes whose item has a known price (vendor or AH).

## Recipe data (generated)

`scripts/gen-recipes.py` (like `gen-taxi-nodes.py`) downloads DB2 CSVs from
`https://wago.tools/db2/<Table>/csv?build=1.60.1.70790` and writes
`profession-plan/ProfessionPlan/RecipeData.lua`.

Checked against the 1.60.1 tables:

- **SkillLineAbility** (SkillLine in the eight IDs 171, 164, 333, 202, 165, 197, 185,
  129): `Spell` is the recipe, `TrivialSkillLineRankLow` = yellow,
  `TrivialSkillLineRankHigh` = grey; green starts at their midpoint. Rows with
  High = 0 (the profession spell itself, etc.) are dropped. Duplicate spells merge.
  `MinSkillLineRank` is almost always 1 and is **not** the learn skill.
- **SpellReagents**: reagents and counts per spell.
- **SpellEffect** Effect 24 (create item): `EffectItemType` = output item,
  `EffectBasePointsF` = count (a die-sides field, if present, gives the range → use
  the average yield).
- **Recipe items**: an item whose ItemEffect spell teaches the recipe (directly, or
  through an Effect 36 learn spell whose `EffectTriggerSpell` is the recipe).
  `ItemSparse.RequiredSkillRank` on that item is the recipe's learn skill.
- Spell names (SpellName) are baked in for display, since an unlearned recipe has no
  in-game info. Recipes without a name are dropped.

Per recipe: `{ prof, yellow, grey, learn = skill or nil, output, yield, reagents =
{ {itemID, count}, ... }, item = recipeItemID or nil }`.

## Runtime knowledge (learned in game, saved account-wide)

- **Profession trainers:** on `TRAINER_SHOW` for a profession trainer, record each
  service's recipe spell, its required skill and its cost (TrainerPlan's capture is
  the model; it skips profession trainers today). This fills `learn` and the train
  cost for trainer recipes.
- Recipe item prices come from AuctionValue: `VendorBuy(itemID)` (it already records
  merchants' unlimited-stock gold prices) or the AH price.
- Known recipes: the character's open profession window (`C_TradeSkillUI`), and alts
  through `CraftPlannerAPI.Knows(recipeID)`.

## Leveling planner

- **Usable at skill s:** the recipe isn't excluded, `s < grey`, `s ≥ learn skill`, and
  it's known, or trainer-taught (not item-taught), or item-taught with a known item
  price while **Recipe items** is on. Reagents must all be priced (`UnitCost`; a
  reagent with neither AH nor vendor price makes the recipe unusable for routes).
- **Learn skill when unknown** (trainer recipe never seen at a trainer): estimate it
  as `yellow − (grey − yellow)`, clamped to ≥ 1, shown with `~`. Classic trainer
  recipes are orange for as long as they are yellow and green together (Rough
  Sharpening Stone 1/15/55, Coyote Steak 50/90/130). The first trainer visit replaces it.
- **Trainer recipes Forever doesn't offer:** once trainers of a profession have been
  read, a trainer recipe they didn't list whose estimated learn skill is at or below
  the highest requirement they listed is not used.
- **Skill-up chance:** 1 below yellow (orange); `(grey − s) / (grey − yellow)` from
  yellow to grey. Expected crafts for one point = 1 / chance.
- **Cost of a point** with recipe r = expected crafts × r's reagent cost (per-unit
  prices; the reagent source setting; default "listings": the cost of buying the amount the route needs from the latest scan's listings, the route re-planned at the amounts it buys until they settle).
- **Learn cost** (train cost, or recipe item price) counts once per route. Planner:
  dynamic programming over skill points from → to; the learn cost of a recipe is
  added at the point where the path first uses it. *(Builder's choice of exact
  method, as long as a learn cost is never charged twice in a shown route and
  switching back and forth between recipes is avoided.)*
- **Rank caps:** reaching 75/150/225 needs the next rank from a trainer; the route
  shows `Train Journeyman (cost if seen)` rows at those points. Rank training
  cost comes from the trainer capture when available, else is left out (`?`).
- Recipes a character needs a specialization for can't be detected from the data;
  the Exclude action covers them.

## Make money pricing

- Sale price: crafted item price source, default current low (same settings as
  CraftPlanner: current/7-day low/median/high).
- Reagent cost: reagent source, default listings (one craft at the cheapest listings); `UnitCost` (cheaper of vendor
  and AH).
- Learn cost is shown, not subtracted from profit.

## CraftPlanner changes

`CraftPlannerAPI` gains:
- `Knows(recipeID)` → list of full names of this group's characters who know it
  (current character first), or nil.
- `Enqueue(recipeID, count)` → adds `count` crafts for this character, the same as
  the "Add to queue" row.

README update for both.

## Settings (`ProfessionPlanSettings`)

Recipe items on/off, minimum profit, reagent source, sale source, excluded recipes,
window position. Trainer captures in `ProfessionPlanData`.

## Tests

`profession-plan/tests/run.lua`: skill-up chance and expected crafts; the planner on
a small fake recipe set (picks the cheaper route, charges learn cost once, respects
learn skill, grey and exclusions, inserts rank training); data loader sanity
(every recipe has yellow < grey). Plus the shared loader test picks the addon up.

## Left to the builder

- Exact planner algorithm (within the constraints above).
- Window layout details, row widths, colors (follow AuctionValue's window).
- How trainer services map to recipe spells on Forever (verify with the UI source;
  the service's spell may need a tooltip lookup, as in TrainerPlan).
- Listing the addon in packaging, CHANGELOG (Version 4) and an "Untested in game"
  list in the README.
