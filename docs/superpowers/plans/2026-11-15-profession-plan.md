# ProfessionPlan Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A new addon, ProfessionPlan (`/pp`), with a Level tab (cheapest skill-up route) and a Make money tab (profit per craft and number listed), over a recipe database generated from DB2.

**Architecture:** A Python generator bakes DB2 recipes into `RecipeData.lua`. Pure-Lua modules (Skill, Plan, Money) do the maths against injected price/knowledge functions so they test offline. Thin game modules capture trainers and known recipes, read prices through `AuctionValueAPI`, draw the window and queue through `CraftPlannerAPI.Enqueue`.

**Tech Stack:** Lua 5.1 (WoW Forever, interface 16001), luajit for tests, Python 3 for the generator.

**Spec:** `docs/superpowers/specs/2026-11-15-profession-plan-design.md`

## Global Constraints

- Interface 16001; build 1.60.1.70790 for DB2 downloads (`https://wago.tools/db2/<Table>/csv?build=1.60.1.70790`).
- No third-party libraries. `Common.lua` is a synced copy of `shared/Common.lua` (`scripts/sync-shared.sh`), listed first in the `.toc`.
- Every item name through `ns.ItemName(itemID, redraw)`; fallback `"item <id>"`.
- No chat output for results; everything in the window.
- Professions (skill line IDs): Alchemy 171, Blacksmithing 164, Enchanting 333, Engineering 202, Leatherworking 165, Tailoring 197, Cooking 185, First Aid 129. Max skill 300; rank caps 75/150/225 (Journeyman, Expert, Artisan).
- Minimal tests: core correctness only. Commit straight to main.

## Review Focus

- No AuctionValue loaded / no scan yet: window opens, prices read `?`, the route says it can't be priced instead of erroring. (Task 3 test: `Plan.Route` with an all-nil price function returns `nil, "noprice"`.)
- Character without the profession: from = 1, route still computed from trainer-taught recipes. (Task 3 test: from 1 with nothing known.)
- Target unreachable (no usable recipe for some skill point): route stops there and says so. (Task 3 test: gap → `route.stuck == skill`.)
- from ≥ to: empty route, no error. (Task 3 test.)
- A recipe yielding 0 or nil output count (enchant) never appears in Make money. (Task 4 test.)

---

### Task 1: Recipe data generator

**Files:**
- Create: `scripts/gen-recipes.py`
- Create (generated): `profession-plan/ProfessionPlan/RecipeData.lua`

**Interfaces:**
- Produces: `ns.RecipeData = { [spellID] = { p = skillLine, n = "Name", y = yellow, g = grey, l = learnSkill|nil, o = outputItemID|nil, c = avgYield|nil, r = { itemID, count, itemID, count, ... }, i = recipeItemID|nil } }` and `ns.RecipeItems = { [recipeItemID] = spellID }`.

- [ ] **Step 1:** Write `scripts/gen-recipes.py <csvdir>` reading SkillLineAbility, SpellName, SpellReagents, SpellEffect, ItemEffect, ItemSparse CSVs from `<csvdir>` (doc string says how to download them, like `gen-taxi-nodes.py`). Rules: SkillLine in the 8 IDs; TrivialSkillLineRankHigh > 0; name present; dedupe by spell. Output from SpellEffect Effect 24 (`EffectItemType`, count `EffectBasePointsF`, average with die sides if a column exists). Recipe item: ItemEffect.SpellID equals the recipe spell, or equals a spell with an Effect 36 whose `EffectTriggerSpell` is the recipe; `l` = that item's `RequiredSkillRank` when > 0. Sorted output, one recipe per line, header "generated; don't edit".
- [ ] **Step 2:** Download the CSVs into the scratchpad and run it. Expected: roughly 1,500–2,500 recipes; spot-check Rough Sharpening Stone (2660: y 15, g 55, output 2862) and a recipe item (e.g. Pattern: Gray Woolen Robe teaches 2403, l = 70ish).
- [ ] **Step 3:** Commit.

### Task 2: Addon skeleton, Skill maths, data indexes

**Files:**
- Create: `profession-plan/ProfessionPlan/ProfessionPlan.toc` (`## SavedVariables: ProfessionPlanSettings, ProfessionPlanData`, `## OptionalDeps: AuctionValue, CraftPlanner`; order Common, Core, RecipeData, Data, Skill, Plan, Money, Prices, Knowledge, Options, Window, Commands)
- Create: `Core.lua`, `Data.lua`, `Skill.lua`, `Commands.lua` (stub `/pp`, `/pp options`), `Options.lua`
- Create: `profession-plan/tests/run.lua`
- Copy: `Common.lua` via `scripts/sync-shared.sh`

**Interfaces:**
- `ns.PROFESSIONS` = ordered list `{ {id=171, name="Alchemy"}, ... }`.
- `ns.Data.ForProf(skillLine) -> { recipe, ... }` (each recipe table gets `.id = spellID`), cached.
- `ns.Skill.Chance(recipe, skill, learn) -> 0..1` (1 for learn ≤ skill < y; `(g - skill)/(g - y)` for y ≤ skill < g; 0 at/above g or below learn).
- `ns.Skill.Color(recipe, skill) -> "orange"|"yellow"|"green"|"grey"` (green from `floor((y+g)/2)`).
- `ns.Skill.LearnSkill(recipe, trainerReq) -> skill, estimated` (trainerReq or `recipe.l`, else `max(1, y - 10)`, true).

- [ ] **Step 1:** Tests in `tests/run.lua` (loader runs Core/RecipeData/Data/Skill/Plan/Money with a stub `ns`): chance 1 at orange; 0.5 at midpoint of y..g; 0 at g; color boundaries; LearnSkill estimate `y-10`, clamp to 1; every RecipeData entry has `y < g` or `y == g`... assert `y <= g` and `p` in PROFESSIONS.
- [ ] **Step 2:** Run `luajit tests/run.lua` from `profession-plan/` → fails; implement; passes.
- [ ] **Step 3:** `luajit shared/tests/run.lua` from repo root passes (addon loads, options build, `/pp` runs). Commit.

### Task 3: Leveling planner (pure)

**Files:** Create `profession-plan/ProfessionPlan/Plan.lua`; extend `tests/run.lua`.

**Interfaces:**
- `ns.Plan.Route(opts) -> route | nil, reason`. `opts = { recipes = list, from, to, maxRank, price = fn(itemID) -> copper|nil, usable = fn(recipe) -> ok, learnCost(copper|nil), learnSkill, estimated, known = fn(recipe)->bool, rankCost = fn(cap) -> copper|nil }`.
- `route = { steps = { {kind="craft", recipe, from, to, crafts, cost, color} | {kind="learn", recipe, cost, how="train"|"item"} | {kind="rank", cap, cost} }, total, stuck = skill|nil, unknownCost = bool }`.

Algorithm (point-wise DP, state = (skill, recipe in use)):
```
best[s][r]: cheapest cost to have reached skill s with the last point made by r
point cost pc(r,s) = (1 / Chance(r,s,learn_r)) * craftCost(r)   (craftCost = sum reagent price*count; nil -> recipe unusable)
best[s+1][r] = min( best[s][r] + pc(r,s),                        -- keep going
                    minAll[s] + switch(r) + pc(r,s) )            -- switch to r
switch(r) = 1 copper tie-break, + learnCost(r) when r is not known (nil learn cost counts 0, marks unknownCost)
crossing a rank cap c (from < c < to, maxRank <= c): add rankCost(c) (nil -> 0, unknownCost) once at s == c
```
Backtrack, merge consecutive points of the same recipe into one craft step (`crafts = ceil(sum 1/chance)`, `cost = crafts * craftCost`), insert a learn step before a recipe's first craft step when not known, a rank step at each cap; recompute `total` from steps, charging each learn once.

- [ ] **Step 1:** Tests with a fake recipe set (prices from a table): picks the cheaper of two recipes over a range; switches when the cheap one turns grey; a known recipe is preferred over an unknown one when the learn cost outweighs the saving; learn step appears once even if the path uses a recipe in two separate stretches; respects learn skill (a recipe isn't used below it); excluded/unusable recipes skipped; rank step inserted at 75 when maxRank 75 and to 100, not when maxRank 150; from ≥ to → empty steps; gap → `stuck`; all prices nil → `nil, "noprice"`.
- [ ] **Step 2:** Fail → implement → pass. Commit.

### Task 4: Make money rows (pure)

**Files:** Create `profession-plan/ProfessionPlan/Money.lua`; extend tests.

**Interfaces:**
- `ns.Money.Rows(opts) -> { {recipe, profit|nil, cost|nil, value|nil, listed = number|"none"|nil, known, learnCost, how} }` sorted by profit desc, nil last. `opts = { recipes, cost = fn(itemID), sale = fn(itemID), listed = fn(itemID), known = fn(recipe), learn = fn(recipe) -> cost, how, minProfit }`.
- profit = `sale * 0.95 * c - craftCost`. Recipes with no output or `c` nil/0 are skipped. Rows with profit known and < minProfit are dropped; nil-profit rows kept only when minProfit is 0.

- [ ] **Step 1:** Tests: profit maths with yield 2; sort order with a nil last; enchant skipped; minProfit filter. Fail → implement → pass. Commit.

### Task 5: Prices and knowledge (game side)

**Files:** Create `Prices.lua`, `Knowledge.lua`; modify `craft-planner/CraftPlanner/State.lua` (API) and `craft-planner/README.md`.

**Interfaces:**
- `ns.Prices.Reagent(itemID)` = `AuctionValueAPI.UnitCost(itemID, settings.reagentSource)`; `ns.Prices.Sale(itemID)` = `AuctionValueAPI.Price(itemID, settings.saleSource)`; `ns.Prices.Listed(itemID)` = `Current(itemID)`: table → `.q`, `"none"` → `"none"`; `ns.Prices.RecipeItem(itemID)` = `VendorBuy` or `Price(itemID,"curLow")`. All nil without AuctionValue.
- `ns.Knowledge.Known(recipe) -> bool` (current char: `ProfessionPlanData.known[guid][spellID]`, captured on `TRADE_SKILL_LIST_UPDATE`/`TRADE_SKILL_SHOW` from `C_TradeSkillUI.GetAllRecipeIDs` + `GetRecipeInfo(id).learned`, skipped for linked/guild/NPC).
- `ns.Knowledge.Alts(recipe) -> { fullName, ... } | nil` via `CraftPlannerAPI.Knows`.
- `ns.Knowledge.Trainer(recipe) -> { skill, cost } | nil` and `ns.Knowledge.RankCost(skillLine, cap)`, from `ProfessionPlanData.trainer[spellID] = {s, c}` / `.ranks[skillLine][cap] = cost`, captured on `TRAINER_SHOW` when `IsTradeskillTrainer()`: all filters on (restore after, as TrainerPlan does), for each service `GetTrainerServiceInfo`, `GetTrainerServiceCost`, `GetTrainerServiceSkillReq(i)` (→ skillName, rank). Map service to recipe by name within the profession's recipes (`ns.Data.ByName(skillLine, name)`); names "Journeyman <Prof>" / "Expert" / "Artisan" are rank services (cap 75/150/225).
- `ns.Knowledge.Skill(skillLine) -> rank, maxRank` from `GetProfessions()` + `GetProfessionInfo(i)` (7th return = skill line).
- CraftPlanner: `CraftPlannerAPI.Knows(recipeID)` (full names of this group's characters who know it, current first, nil if none) and `CraftPlannerAPI.Enqueue(recipeID, count)` (same as the Add to queue row; returns true).

- [ ] **Step 1:** Implement; README for CraftPlanner's API.
- [ ] **Step 2:** `luajit shared/tests/run.lua` and `luajit craft-planner/tests/run.lua` pass. Commit.

### Task 6: Window, options, commands, docs

**Files:** Create `Window.lua`; finish `Options.lua`, `Commands.lua`; create `profession-plan/README.md`; modify `CHANGELOG.md` (Version 4, new addon).

- Window like AuctionValue's (ButtonFrameTemplate, ScrollBox list, UISpecialFrames, saved position). Top: profession dropdown, two tab buttons. Level: from/to edit boxes, "Recipe items" checkbox, total + to-buy line, rows `from-to  Name ×crafts  (color)  cost  [Queue]`, learn/rank rows, current-skill row highlighted, stuck/noprice message line. Right-click craft row → "Exclude this recipe". Make money: min-profit dropdown, rows icon/name/profit/listed/[Queue], unknown dimmed with "Train 1s" / "Recipe 50s" / "Known by X". Hover: item tooltip + reagent lines (`need × unit`, source). Refresh on `AuctionValueAPI.OnChange`, `SKILL_LINES_CHANGED`, `TRAINER_SHOW` capture, known-recipe capture, coalesced to once per 0.2 s.
- DEFAULTS: `recipeItems = true, minProfit = 0, reagentSource = "curHigh", saleSource = "curLow", excluded = {} (saved separately), windowPoint/X/Y`.
- Options: Recipe items, minimum profit, reagent/sale source dropdowns, "Clear excluded recipes" button.
- Commands: `/pp` toggle, `/pp options`.

- [ ] **Step 1:** Implement; both test suites pass; `scripts/sync-shared.sh --check` passes.
- [ ] **Step 2:** README with "Untested in game" list; CHANGELOG. Commit.
