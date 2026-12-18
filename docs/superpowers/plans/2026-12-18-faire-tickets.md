# FaireTickets Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A WoW Forever addon that learns the Darkmoon Faire's ticket turn-ins and prize vendors, ranks turn-ins by cost per ticket (bought or crafted), and turns a ticket target or ticked prizes into the cheapest shopping list.

**Architecture:** Learned data goes into account-wide saved variables (`Learn.lua`). A pure planning module (`Plan.lua`) prices and fills targets, with prices and counts injected. `Glue.lua` connects it to `ns.Price`, `C_Item.GetItemCount`, GlobalInventory and CraftPlanner. The window draws the result. Recipe data comes from a new generator.

**Tech Stack:** Lua 5.1 (WoW Forever, interface 16001), LuaJIT for offline tests, Python 3 for the generator.

**Spec:** `docs/superpowers/specs/2026-12-18-faire-tickets-design.md`

## Global Constraints

- Forever only: interface `16001`. Verify any API not already used in the repo against Forever's UI source (`AGENTS.md`, `docs/forever-notes.md`).
- No third-party libraries. `FaireTickets/Common.lua` is a copy made by `scripts/sync-shared.sh`, listed first in the `.toc`, never edited.
- No chat output for results.
- Ticket item ID: `19182`. Show every item name through `ns.ItemName`.
- Folder `faire-tickets/FaireTickets`, slash `/faire`, saved variables `FaireTicketsSettings`, `FaireTicketsData` (account) and `FaireTicketsChar` (per character, `## SavedVariablesPerCharacter`).
- ProfessionPlan, its `RecipeData.lua` and `scripts/gen-recipes.py` are not touched.
- Unknown values are shown as unknown, never as 0 or a guess.
- Minimap button default angle `135`.
- Windows via `ns.NewWindow` (saved position and size) and `ns.ScrollList`.
- Done means: `luajit shared/tests/run.lua`, `(cd faire-tickets && luajit tests/run.lua)` and `scripts/sync-shared.sh --check` pass, and the addon is symlinked into `~/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/`.

## Review Focus

1. **Tickets already owned ≥ target, or target 0:** an empty list and "nothing to buy", no error. (Task 2: `fill: target already met`)
2. **No turn-in with a known cost:** the result says how many tickets can't be covered; it never loops or errors. (Task 2: `fill: nothing priced`)
3. **A turn-in with unknown or 0 tickets:** ranked last with a reason, left out of filling, no division by zero. (Task 2: `rank: unknown tickets last`)
4. **The same item needed by two turn-ins:** one shopping line, with owned items counted once. (Task 2: `fill: shared item counted once`)
5. **A recipe making several items per craft:** crafts = ceil(items / made), and the reagents scale with crafts. (Task 2: `fill: craft yield rounds up`)

---

### Task 1: Recipe generator and scaffold

**Files:**
- Create: `scripts/gen-faire-recipes.py`
- Create: `faire-tickets/FaireTickets/RecipeData.lua` (generated)
- Create: `faire-tickets/FaireTickets/FaireTickets.toc`, `Core.lua`
- Copy: `faire-tickets/FaireTickets/Common.lua` via `scripts/sync-shared.sh`

**Interfaces:**
- Produces: `ns.Recipes[itemID] = { { spellID, skillLine, made, reagentID, count, reagentID, count, ... }, ... }`: every recipe that makes `itemID`, flattened.
- Produces: `ns.TICKET = 19182`, `ns.DEFAULTS` (Task 5 adds its keys), and the `.toc` file order: `Common.lua, RecipeData.lua, Core.lua, Plan.lua, Learn.lua, Glue.lua, Window.lua, Options.lua, Commands.lua`.

- [ ] **Step 1: Write `scripts/gen-faire-recipes.py`.** Usage `python3 -I scripts/gen-faire-recipes.py <csvdir>`, same docstring style as `gen-recipes.py`. Copy (don't import) its selection logic: the professions `{171, 164, 333, 202, 165, 197, 185, 129}`, the `SkillLineAbility` filter (in a profession, `TrivialSkillLineRankHigh > 0`, named, in a non-top-level `TradeSkillCategory`), reagents from `SpellReagents` (8 slots), and output + count from `SpellEffect` effect 24 (`max(1, EffectBasePointsF)`). Group by output item, sort by itemID then spellID, and write `faire-tickets/FaireTickets/RecipeData.lua` with a "generated from build 1.60.1.70938 by scripts/gen-faire-recipes.py; don't edit" header. The build is a constant `BUILD = "1.60.1.70938"` used in the header and docstring.
- [ ] **Step 2: Download the tables** (`SkillLineAbility, SpellName, SpellReagents, SpellEffect, TradeSkillCategory`) from `https://wago.tools/db2/<Table>/csv?build=1.60.1.70938` into an empty scratch directory and run the script. Expected: it reports the number of items and recipes written. Spot-check: item `2302` (Handstitched Leather Boots) is there with spell `2149`, made 1, reagents `2318, 2, 2320, 1`.
- [ ] **Step 3: Write the `.toc`** (`## Interface: 16001`, `## Title: FaireTickets`, `## Notes`, `## Author: Alexamakans`, `## Version: 0.1.0`, `## SavedVariables: FaireTicketsSettings, FaireTicketsData`, `## SavedVariablesPerCharacter: FaireTicketsChar`). Write `Core.lua` with `ns.TICKET`, `ns.COLOR`, `ns.DEFAULTS` (Task 5's keys) and an `ns.OnLoaded` that makes `FaireTicketsData = { turnIns = {}, prizes = {}, candidates = {} }` and `FaireTicketsChar = { prizes = {}, target = nil }` when missing. Create empty stubs for the other `.toc` files so it loads. Run `scripts/sync-shared.sh`.
- [ ] **Step 4: Run** `luajit shared/tests/run.lua`. Expected: all pass, including FaireTickets loading.
- [ ] **Step 5: Commit** ("FaireTickets: recipe generator and scaffold").

### Task 2: Plan.lua (pure pricing, ranking, filling)

**Files:**
- Create: `faire-tickets/FaireTickets/Plan.lua`
- Test: `faire-tickets/tests/run.lua` (VendorFinder's test style: `test`, `eq`, load `Common.lua` + `Plan.lua` into a fresh `ns`)

**Interfaces:**
- Consumes: `ns.Recipes` (Task 1 shape).
- Produces, all pure (no game API calls):
  - `ctx = { buy = function(itemID, n) -> copper per unit | nil, recipes = ns.Recipes, craft = bool, owned = function(itemID) -> count }`
  - `Plan.ItemCost(itemID, ctx) -> { unit = copper|nil, how = "buy"|"craft", spellID = id|nil, made = n|nil, buyUnit = copper|nil, craftUnit = copper|nil }`. Crafted unit = Σ(reagent buy unit × count) / made, cheapest recipe; nil if any reagent unpriced. The cheaper of the two wins; a tie goes to buy.
  - `Plan.Rank(turnIns, ctx) -> rows`, where `turnIns` is a list of `{ key, name, needs = { {itemID, count}, ... }, tickets = n|nil }` and each row is `{ turnIn, parts = { {itemID, count, cost = ItemCost result} }, cost = copper|nil, perTicket = copper|nil, reason = nil|"tickets unknown"|"no price" }`. Sorted: perTicket ascending, then rows with a reason (tickets unknown before no price), then by name.
  - `Plan.Fill(rows, target, ctx) -> { uses = { {row, times}, ... }, tickets = n, cost = copper, short = n, shopping = { {itemID, need, have, buy, how, spellID, crafts, cost}, ... } }`. Crafted lines add their reagents as lines with `forItem = itemID`.

- [ ] **Step 1: Write the failing tests** with a fake ctx (`buy` from a table, `owned` from a table, a small `recipes`):
  - `itemcost: craft cheaper wins`: item 1 bought at 100; recipe makes 2 from 3 × item 2 at 10 → `unit == 15`, `how == "craft"`.
  - `itemcost: unpriced reagent means buy`: same, item 2 unpriced → `how == "buy"`, `unit == 100`, `craftUnit == nil`.
  - `rank: cheapest per ticket first`: A needs 10 × item 3 (at 5) for 5 tickets (10/ticket), B needs 1 × item 4 (at 30) for 1 ticket (30/ticket) → order A, B.
  - `rank: unknown tickets last`: C has `tickets = nil` → last, `reason == "tickets unknown"`, `perTicket == nil`. D has `tickets = 0` → treated the same.
  - `fill: cheapest total reaches target`: A = 5 tickets for 50, B = 3 tickets for 20, target 6 → two B (6 tickets, 40), not A + B (70) or two A (100). `short == 0`.
  - `fill: target already met`: target 0 → `uses` empty, `shopping` empty, `cost == 0`.
  - `fill: nothing priced`: only C/D rows, target 10 → `short == 10`, `uses` empty.
  - `fill: owned items used first`: owning 10 × item 3 covers one A for free; target 8 → A from owned (5 tickets), then the cheapest for 3 more. The shopping line for item 3 has `have == 10`, and `buy` only counts what's still needed.
  - `fill: shared item counted once`: E and F both need item 5; owning 4 → one line for item 5, `need` = the sum of both, `have == 4`.
  - `fill: craft yield rounds up`: a needed item crafted at 2 per craft, 3 needed → `crafts == 2`, reagent lines for 2 crafts.
- [ ] **Step 2: Run** `(cd faire-tickets && luajit tests/run.lua)`. Expected: FAIL (Plan missing).
- [ ] **Step 3: Implement `Plan.ItemCost`, `Plan.Rank`, `Plan.Fill` in `Plan.lua`.** Fill's algorithm, which the signatures don't fix:
  1. Owned first: go through the rows with known tickets, most tickets first. Use each as many times as owned items fully cover, without going past the target, deducting from a working copy of owned counts.
  2. Remaining R > 0: over the rows with known cost and tickets, `dp[t]` = minimum cost for exactly t tickets, t = 0 to R + max tickets, with the row last used kept for rebuilding. Take the cheapest t ≥ R. If there is none, set `short = R`.
  3. Shopping: total need per item over all uses. `have` = `ctx.owned(itemID)`; `buy = max(0, need - have)`. For a crafted item, `crafts = ceil(buy / made)`, and each reagent gets a line (`forItem`) with need = crafts × count, its own `have` and `buy`. Line cost = buy × unit. Totals: `cost` = Σ line costs (a crafted item's cost is its reagents', counted once), `tickets` = Σ times × tickets.
- [ ] **Step 4: Run the tests.** Expected: all pass.
- [ ] **Step 5: Commit** ("FaireTickets: pricing, ranking and target filling").

### Task 3: Learn.lua (turn-ins, candidates, prizes)

**Files:**
- Create: `faire-tickets/FaireTickets/Learn.lua`
- Test: add to `faire-tickets/tests/run.lua`

**Interfaces:**
- Produces:
  - `Learn.Quest(data, info)`: pure. `info = { questID, title, npcID, npcName, required = { {itemID, count} } | nil, rewards = { {itemID, count} } | nil, time }`. With a reward of `ns.TICKET`, it writes `data.turnIns[questID] = { key, name, npcID, npcName, needs, tickets, seen }`. It keeps `needs` from an earlier sighting when this one has none, and drops any candidate with that ID. A quest with required items but no ticket reward seen goes to `data.candidates[questID]`, unless already a turn-in.
  - `Learn.Typed(data, questID, tickets)`: sets a candidate's typed ticket count. It's listed like a turn-in, with `typed = true`.
  - `Learn.Prize(data, info)`: pure. `info = { npcID, npcName, itemID, tickets, time }` → `data.prizes["merchant:" .. npcID .. ":" .. itemID]`.
  - `Learn.TurnIns(data) -> list`: turn-ins, plus typed candidates and candidates whose `npcID` has a known turn-in or prize, in `Plan.Rank`'s input shape. Untyped candidates have `tickets = nil`.
  - `Learn.changed`: a list of functions called after any change.
  - Event glue (not unit-tested): `QUEST_DETAIL`, `QUEST_PROGRESS` and `QUEST_COMPLETE` read `GetQuestID()`, `GetTitleText()`, `UnitGUID("npc")` (NPC ID is the 6th `-` field of a `Creature-`/`Vehicle-` GUID), `UnitName("npc")`, required items via `GetNumQuestItems()` + `GetQuestItemLink("required", i)` + `GetQuestItemInfo("required", i)` (count is the 3rd return), and rewards via `GetNumQuestRewards()` + the `"reward"` variants. `MERCHANT_SHOW`/`MERCHANT_UPDATE` read, for `i = 1, GetMerchantNumItems()`, `GetMerchantItemCostInfo(i)` and, for each cost, `GetMerchantItemCostItem(i, j)` (texture, count, link): a cost whose link's item ID is `ns.TICKET` makes a prize with `GetMerchantItemID(i)`. Skip any secret value (`ns.IsSecret`). Before writing this, confirm each function exists in Forever's UI source or the generated API docs, and note any that don't in `DEVELOPMENT.md` for an in-game `/run` check.

- [ ] **Step 1: Write the failing tests:**
  - `learn: ticket reward makes a turn-in`
  - `learn: later sighting without required keeps needs`
  - `learn: no ticket reward makes a candidate, listed only at a Faire NPC`
  - `learn: typed count is listed and replaced by the real one`
  - `learn: prize keyed by vendor and item`
- [ ] **Step 2: Run the tests.** Expected: FAIL.
- [ ] **Step 3: Implement** the pure functions, then the event glue with `ns.On`.
- [ ] **Step 4: Run the tests and `luajit shared/tests/run.lua`.** Expected: all pass.
- [ ] **Step 5: Commit** ("FaireTickets: learn turn-ins and prizes at the Faire").

### Task 4: Glue.lua (game-side ctx)

**Files:**
- Create: `faire-tickets/FaireTickets/Glue.lua`

**Interfaces:**
- Consumes: `ns.Price.Buy`, `C_Item.GetItemCount`, `GlobalInventoryAPI.Owned`, `CraftPlannerAPI.Knows` (recipe IDs are the craft spell IDs, as in `C_TradeSkillUI`).
- Produces: `Glue.Context() -> ctx` (Task 2 shape), with `buy = function(id, n) return ns.Price.Buy(id, ns.settings.buySource, n) end`, `craft = ns.settings.craft`, and `owned` = `C_Item.GetItemCount(id, true)` plus, with `ns.settings.otherChars` and GlobalInventory loaded, `GlobalInventoryAPI.Owned(id, { excludeOwnBags = true })`. `Glue.Knows(spellID) -> names | nil` (nil without CraftPlanner). `Glue.Target() -> n`: `FaireTicketsChar.target`, or the sum of the ticked prizes' tickets, minus owned tickets, at least 0. `Glue.Result() -> rows, fill`.

- [ ] **Step 1: Implement** the above.
- [ ] **Step 2: Run** `luajit shared/tests/run.lua`. Expected: pass (no undeclared lowercase globals).
- [ ] **Step 3: Commit** ("FaireTickets: prices and owned counts").

### Task 5: Window, options, commands, docs, install

**Files:**
- Create: `faire-tickets/FaireTickets/Window.lua`, `Options.lua`, `Commands.lua`, `README.txt`
- Create: `faire-tickets/DEVELOPMENT.md`
- Modify: `README.md` (addon table row, alphabetical), `docs/forever-notes.md` (anything verified while building)

**Interfaces:**
- Consumes: `Glue.Result`, `Glue.Target`, `Glue.Knows`, `Learn.TurnIns`, `Learn.Typed`, `Learn.changed`, `FaireTicketsData.prizes`, `FaireTicketsChar`.
- Produces: `ns.DEFAULTS` keys `buySource = "curMed"` (check that it's a `BUY_SOURCES` value), `craft = true`, `otherChars = true`, `showMinimap = true`, `minimapAngle = 135`, `windowPoint = "CENTER"`, `windowX = 0`, `windowY = 0`, `windowWidth = 560`, `windowHeight = 560`. `ns.Window:Toggle()`, `ns.Window:Refresh()`.

- [ ] **Step 1: Window** (`ns.NewWindow`, name `FaireTicketsFrame`, `save = "window"`, resizable): a target box (numeric; empty = use the ticked prizes) showing the prizes' total and owned tickets; the other-characters tick (shown only with GlobalInventory); three `ns.ScrollList` sections (turn-ins, prizes with tick boxes, shopping list) as in the spec's sketch, with a total line. Turn-in rows say "buy" or "craft" (with a known crafter, or "no one knows this"), and their reason when unknown. A candidate row has a box to type its tickets (`Learn.Typed`). Item rows have item tooltips; turn-in rows show each part's buy and craft price. Refresh on `Learn.changed`, `BAG_UPDATE_DELAYED`, an `ns.ItemName` load and option changes, throttled to once per frame.
- [ ] **Step 2: Options** (`BuyOptions`, a `craft` checkbox, an `otherChars` checkbox, `ns.MinimapButton.Checkbox`, an "Open" button) and **Commands** (`/faire` toggles the window; `ns.MinimapButton.Setup` with icon `Interface\Icons\INV_Misc_Ticket_Darkmoon_01`, after confirming it in `ManifestInterfaceData` at 70938; else another ticket icon from it).
- [ ] **Step 3: Docs.** `README.txt` (plain text, ≤ 78 columns: what it does, learning at the Faire, `/faire`, options, optional addons). `DEVELOPMENT.md` (install, tests, behaviour, generator command, "Not yet checked in game": the open questions in the spec and each API from Task 3's check). A `README.md` row: `| FaireTickets | Cheapest Darkmoon Faire turn-ins per ticket, and a shopping list for the prizes you want | - | AuctionValue (prices), CraftPlanner (who can craft), GlobalInventory (other characters' items) |`.
- [ ] **Step 4: Install.** Symlink `faire-tickets/FaireTickets` into the Forever AddOns folder (sandbox disabled).
- [ ] **Step 5: Run all three Done checks.** Expected: all pass.
- [ ] **Step 6: Commit** ("FaireTickets: window, options and docs").
