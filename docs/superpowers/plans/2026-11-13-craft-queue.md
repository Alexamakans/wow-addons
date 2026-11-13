# Craft Queue Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Queue crafts with amounts in CraftPlanner, then gather everything they need: requests mailed from alts (MailStash), a bank withdraw button, an AH buy panel, and exact buy costs from AuctionValue price ladders.

**Architecture:** One pure Lua "needs" walk in CraftPlanner (`Needs.lua`) runs every queue against a shared stock pool from GlobalInventory. It produces per-character crafts, collects, requests and buys. Everything else displays or acts on that result: the tracker, the AH panel, and MailStash (through a new `CraftPlannerAPI`). AuctionValue only adds data (ladders, `CostFor`); GlobalInventory only adds a read API.

**Tech Stack:** Lua 5.1 / LuaJIT, WoW Forever client (interface 16001, build 1.60.1, modern `Blizzard_Professions` and `Blizzard_AuctionHouseUI`). Offline tests: `luajit tests/run.lua` from each addon folder.

**Spec:** `docs/superpowers/specs/2026-11-13-craft-queue-design.md`

## Global Constraints

- No third-party libraries. Shared code goes in `shared/Common.lua`, then `scripts/sync-shared.sh`; never edit the per-addon `Common.lua` copies.
- No chat output. Windows, frames and tooltips only (errors too).
- Characters are named "First Last": use `ns.FullName` / `ns.PlayerFullName` / `ns.SameName`, never `UnitName` alone.
- AH purchases arrive by mail, never in bags. GlobalInventory already credits them to mail on success; add no bag-side handling.
- Minimal tests: core correctness of pure modules only. UI is checked in game (add items to each README's "Untested in game").
- Commit straight to `main`; one commit per task, message ending with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Every addon must work with its optional partners missing (nil-check `AuctionValueAPI`, `GlobalInventoryAPI`, `CraftPlannerAPI`, and each new function on them).
- UI must look native: Blizzard templates (`UIPanelButtonTemplate`, `InputBoxTemplate`, `ButtonFrameTemplate`/`PortraitFrameTemplate` without portrait as MailStash's panel does), Blizzard fonts (`GameFontNormal`, `GameFontHighlight`, `ObjectiveTrackerHeaderFont`/`ObjectiveFont` where they exist).
- Never press Buy Now, Create or Send for the user (MailStash's existing "Send the next mail by itself" option is the only exception, and it applies unchanged).

## Review Focus

1. **Item names not cached yet** (fresh login, alt's items): tracker, AH panel and MailStash rows must show the name once `ITEM_DATA_LOAD_RESULT`/`GET_ITEM_INFO_RECEIVED` arrives, never "nil" and never a Lua error. Covered by the redraw-on-item-load step in Tasks 7, 8 and 10.
2. **Stock counted twice across two queues, or across levels:** one alt's 10 Light Leather must not satisfy two crafters. Covered by the `needs: two queues share one pool` test in Task 4.
3. **A recipe whose output is also a reagent further down (a cycle), or a recipe removed from the store after queueing:** the walk must skip the entry, not error. Covered by the `needs: unknown recipe is skipped` test in Task 4.
4. **Bags full while withdrawing or splitting:** Withdraw and Send requested must stop with a visible message on the button/panel, leaving the cursor empty. Covered by the `withdraw: no free slot stops with reason` test in Task 11 and the `requested: split needs a free slot` test in Task 10.
5. **Opting out the current character:** its own bags are then not counted, so everything turns into requests/buys, and its own stock is never requested by others. Covered by the `needs: opted-out owner` test in Task 4.

---

## File map

| File | Change | Responsibility |
|---|---|---|
| `global-inventory/GlobalInventory/API.lua` | modify | `Holdings`, `Characters` |
| `auction-value/AuctionValue/DB.lua` | modify | ladder store, `CostFor`, prune, clear |
| `auction-value/AuctionValue/Scanner.lua` | modify | record ladders from full scan and full search results |
| `auction-value/AuctionValue/API.lua`, `Options.lua`, `Core.lua` | modify | `CostFor`, `keepLadders` option |
| `craft-planner/CraftPlanner/Recipes.lua` | modify | `For` also returns the crafter's GUID |
| `craft-planner/CraftPlanner/Queue.lua` | create | pure queue store |
| `craft-planner/CraftPlanner/Needs.lua` | create | pure needs walk |
| `craft-planner/CraftPlanner/Plan.lua` | modify | `ToBuyList`/`ToBuy` use `ctx.costFor` |
| `craft-planner/CraftPlanner/State.lua` | create | live inputs → `Needs`, `CraftPlannerAPI`, craft counting |
| `craft-planner/CraftPlanner/QueueUI.lua` | create | amount box + "Add to queue" on the schematic form |
| `craft-planner/CraftPlanner/Reagents.lua` | modify | have/need on tree rows |
| `craft-planner/CraftPlanner/Tracker.lua` | create | pinned tracker |
| `craft-planner/CraftPlanner/AHPanel.lua` | create | AH buy panel |
| `craft-planner/CraftPlanner/Options.lua`, `Core.lua`, `.toc` | modify | options, defaults, file order |
| `mail-stash/MailStash/Plan.lua` | modify | reservations; `BuildRequested` |
| `mail-stash/MailStash/Split.lua` | create | pure stack picking |
| `mail-stash/MailStash/Run.lua`, `Panel.lua`, `Bags.lua` | modify | requested run, panel section |
| `mail-stash/MailStash/Withdraw.lua`, `Bank.lua` | create | pure withdraw plan; bank button |

---

### Task 1: GlobalInventory holdings API

**Files:**
- Modify: `global-inventory/GlobalInventory/API.lua`
- Test: `global-inventory/tests/run.lua`
- Modify: `global-inventory/README.md` (GlobalInventoryAPI section)

**Interfaces:**
- Produces:
  - `GlobalInventoryAPI.Holdings(itemID) -> { {guid=string, name=string, bags=n, bank=n, mail=n}, ... }`: current group, equipped excluded, missing locations are 0, characters with 0 total omitted.
  - `GlobalInventoryAPI.Characters() -> { {guid=string, name=string}, ... }`: current group, sorted by name.
  - Pure helper `ns.API.HoldingsFrom(store, itemID, group) -> same list` (testable without the global).

- [ ] **Step 1: Write the failing test** `api: holdings per character and location`. Set up a store with A (bags 3, bank 2, equipped 1) and B (mail 5) in G, X in another group (bags 9) for item 100. Assert `#list == 2`, A's entry `bags==3, bank==2, mail==0`, B's `mail==5`, and no X.
- [ ] **Step 2: Run** `cd global-inventory && luajit tests/run.lua`. Expected: FAIL `attempt to call field 'HoldingsFrom'`.
- [ ] **Step 3: Implement** `API.HoldingsFrom` on top of `store:Count(itemID, group)` (its entries already carry `bags`/`bank`/`mail` per location), dropping `equipped`. Add `Holdings` and `Characters` (from `store:Characters(group)` plus the record's full name) to the installed global.
- [ ] **Step 4: Run tests.** Expected: all pass.
- [ ] **Step 5: README:** document both functions. **Commit** `GlobalInventory: Holdings and Characters API`.

---

### Task 2: AuctionValue price ladders and `CostFor`

**Files:**
- Modify: `auction-value/AuctionValue/DB.lua`, `Scanner.lua`, `API.lua`, `Options.lua`, `Core.lua` (default `keepLadders = true`)
- Test: `auction-value/tests/run.lua`
- Modify: `auction-value/README.md`

**Interfaces:**
- Produces:
  - `DB:RecordLadder(group, key, levels, t)`: `levels` is a `{ {unit, qty}, ... }` list in any order. It's stored at `items[key].ladder = { t = t, levels = sorted-by-unit, same-unit merged }`.
  - `DB:ClearLadders(group)`: drops every ladder in the group.
  - `DB:CostFor(group, key, count) -> copper|nil, available`: the cheapest `count` units. When fewer are listed, returns the cost of all of them and `available` = total listed. Returns nil without a ladder. `available` is always returned with the cost.
  - `DB:Prune(now)`: also drops ladders with `t < cutoff`. An item kept only by its ladder still counts as kept.
  - `AuctionValueAPI.CostFor(key, count) -> copper|nil, available`. It returns nil when `keepLadders` is off.

- [ ] **Step 1: Write failing tests:**
  - `db: ladder merges and sorts`: record `{ {5,2}, {3,4}, {5,1} }`. Assert `CostFor(..., 4) == 12`, `CostFor(..., 6) == 22` (12 + 2×5), `select(2, CostFor(..., 6)) == 7`.
  - `db: cost beyond listed`: same ladder, `CostFor(..., 10)` returns `27, 7`.
  - `db: no ladder`: `CostFor` returns nil.
  - `db: prune drops old ladders`: a ladder at `NOW - 8*DAY` is gone after `Prune(NOW)`.
  - `db: clear ladders`: after `ClearLadders(G)`, `CostFor` returns nil.
- [ ] **Step 2: Run** `cd auction-value && luajit tests/run.lua`. Expected: the new tests FAIL.
- [ ] **Step 3: Implement the DB functions.**
- [ ] **Step 4: Run tests.** Expected: all pass.
- [ ] **Step 5: Wire capture in `Scanner.lua`** (no offline test):
  - On a complete (not partial) full scan, with `keepLadders`: `ClearLadders(group)`, then `RecordLadder(group, key, s.lists[key], t)` for every key. Items not in the scan have no ladder, which means "none listed".
  - `COMMODITY_SEARCH_RESULTS_UPDATED(itemID)`: only when `C_AuctionHouse.HasFullCommoditySearchResults(itemID)`, record a ladder from `GetCommoditySearchResultInfo(itemID, i)` (`unitPrice`, `quantity`).
  - `ITEM_SEARCH_RESULTS_UPDATED(itemKey)`: only when `HasFullItemSearchResults(itemKey)`, record a ladder from buyout auctions (`buyoutAmount / quantity`, `quantity`), keyed `ns.Key.Make(itemKey.itemID, itemKey.itemSuffix)`.
  - Partial results are skipped.
  - Call `ns.API.Changed()` after recording.
- [ ] **Step 6: Option** `o:Checkbox("keepLadders", "Keep price ladders", "Remember every price level of the latest scan, so other addons can price buying a given amount exactly.", fn)`. Turning it off calls `ClearLadders` for every group.
- [ ] **Step 7: README:** document ladders, the option and `CostFor`. Untested: ladder recorded after a full scan and after a commodity search; `CostFor` matches the AH's quoted total for a commodity.
- [ ] **Step 8: Commit** `AuctionValue: price ladders and CostFor`.

---

### Task 3: CraftPlanner queue store and crafter GUIDs

**Files:**
- Modify: `craft-planner/CraftPlanner/Recipes.lua` (`For`)
- Create: `craft-planner/CraftPlanner/Queue.lua`
- Modify: `craft-planner/CraftPlanner/CraftPlanner.toc` (add `Queue.lua` after `Recipes.lua`), `Core.lua` (create `ns.queue` in `OnLoaded`)
- Test: `craft-planner/tests/run.lua`

**Interfaces:**
- Produces:
  - `Recipes:For(itemID, group, myGuid) -> recipe|nil, mine, crafterName|nil, crafterGuid|nil`. The 4th value is new: the GUID of `crafterName`, or `myGuid` when `mine`. Existing callers are unchanged.
  - `Queue.New(data) -> queue`, where `data` is `CraftPlannerData`. It uses `data.queues[guid] = { created = t, entries = { {recipeID, remaining}, ... } }` and `data.optOut[guid] = true`.
  - `queue:Add(guid, recipeID, crafts, now)`: adds to an existing entry, else appends. `created` is set the first time.
  - `queue:Set(guid, recipeID, crafts)`: 0 or less removes the entry.
  - `queue:Remove(guid, recipeID)`.
  - `queue:Crafted(guid, recipeID, n)`: lowers `remaining` by n; at 0 or less, removes the entry. A queue with no entries is deleted.
  - `queue:Entries(guid) -> list` (empty table if none).
  - `queue:All() -> { {owner=guid, created=t, entries=...}, ... }`, oldest `created` first, ties by guid.
  - `queue:IsUsable(guid) -> bool`, `queue:SetUsable(guid, on)`.
  - `queue:ForgetChar(guid)`: drops the queue and the opt-out. Hook it where `Recipes:ForgetChar` is called (`Options.lua` `forget`).

- [ ] **Step 1: Write failing tests:**
  - `recipes: For returns the crafter guid` (B knows 20: 4th value `== B`; A knows 30: 4th value `== A`).
  - `queue: add accumulates, crafted counts down and removes` (Add 10, then Add 5 → remaining 15; Crafted 15 → `#Entries == 0` and `data.queues[A] == nil`).
  - `queue: All is oldest first` (B created at t=1, A at t=2 → `All()[1].owner == B`).
  - `queue: usable defaults on` (`IsUsable(A) == true`; `SetUsable(A,false)` → `data.optOut[A] == true`).
- [ ] **Step 2: Run** `cd craft-planner && luajit tests/run.lua`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run tests.** Expected: all pass.
- [ ] **Step 5: Commit** `CraftPlanner: queue store`.

---

### Task 4: The needs walk (pure)

**Files:**
- Create: `craft-planner/CraftPlanner/Needs.lua` (toc: after `Plan.lua`)
- Test: `craft-planner/tests/run.lua`

**Interfaces:**
- Consumes: `Plan.Build(ctx, slots)` (existing), `queue:All()`, the `Recipes:For` 4th value.
- Produces: `Needs.Compute(input) -> result`, where `input` is:
  ```lua
  {
    queues = queue:All(),
    recipe = function(recipeID) -> recipe|nil,          -- store recipe: output, qmin, qmax, slots
    ctxFor = function(ownerGuid) -> ctx,                -- Plan ctx for that owner (recipeFor must return the 4th value)
    holdings = function(itemID) -> GlobalInventoryAPI.Holdings shape,
    usable = function(guid) -> bool,
    unit = function(itemID) -> copper|nil,
    costFor = function(itemID, n) -> copper|nil, available,  -- may be nil
    nameOf = function(guid) -> string,
  }
  ```
  and `result.byChar[guid]` is:
  ```lua
  {
    entries  = { {recipeID, remaining, output} },                  -- owner's own queue
    crafts   = { {itemID, recipeID, crafts, for=guid} },           -- for == guid itself for own crafts
    collect  = { {itemID, count, where="mail"|"bank"} },
    requests = { {itemID, count, from=guid, bags, bank, mail, crafted} },  -- owner's incoming
    sends    = { {itemID, count, to=guid, bags, bank, mail, crafted} },    -- this char's outgoing
    buys     = { {itemID, count, cost=copper|nil, available=n|nil} },
    items    = { [itemID] = {need=n, have=n} },                    -- gross need and owner bag stock, for have/need display
    fromBags = { [itemID] = n },                                   -- what the owner's queue uses from the owner's bags
  }
  ```

**Algorithm (decided here; the tests pin it):**
- The pool is lazily filled per item from `holdings`, skipping `usable(guid) == false`: `pool[itemID][guid] = {bags, mail, bank}`. One pool is shared by every queue and every entry.
- For each queue in order, for each entry: `recipe(recipeID)`; skip if nil. `plan = Plan.Build(ctxFor(owner) with output = recipe.output, recipe.slots)`. Walk each row with `scale = remaining`, the same way `Plan`'s `shortfall` does (ceil whole crafts by `qmin`, children scaled by `crafts * avgYield / node.amount`).
- `take(itemID, need)` order: the owner's bags (counted as "have", records nothing), then the owner's mail (collect "mail"), then the owner's bank (collect "bank"). Then other characters, sorted by their pooled total for the item (highest first, ties by guid), each bags → bank → mail (a request with a per-location breakdown).
- Shortfall after `take`:
  - mode `craft` and the crafter GUID is the owner: record an own craft and recurse into the children;
  - mode `craft` and another crafter: a request `{from=crafterGuid, crafted=true}` for the shortfall, plus a craft on that crafter `{crafts=ceil(short/qmin), for=owner}`, with no recursion (known limit: the alt's own reagents are not planned);
  - otherwise a buy.
- Merge rows: requests by `(owner, from, itemID)`, sends mirror requests, collects by `(itemID, where)`, crafts by `(crafter, itemID, for)`, buys by `itemID`. Buy cost = `costFor(itemID, count)` when that returns a number, else `unit * count`, else nil. Sort buys like `Plan.ToBuyList` (highest cost first, nil last, ties by itemID).
- Top-level outputs are never taken from the pool (`Plan.Build`'s output guard already keeps them out of the rows).

- [ ] **Step 1: Write failing tests.** Fixture: recipe 1 = gloves (output 900, slots `{ {itemIDs={10}, qty=2} (leather, craftable by recipe 2), {itemIDs={20}, qty=1} (elixir) }`); recipe 2 = leather (output 10, slots `{ {itemIDs={30}, qty=3} }`). Owner A queues recipe 1 ×5. Leather is set to craft.
  - `needs: buys what nobody holds`: no stock → A crafts leather ×10, buys item 30 ×30 and item 20 ×5.
  - `needs: own bags, then mail/bank as collect`: A bags 30:10, mail 30:5, bank 30:5 → collect `{30,5,"mail"}` and `{30,5,"bank"}`, buy 30 ×10, `fromBags[30] == 10`.
  - `needs: alts largest first, bags before bank`: B bags 30:4, C bank 30:20 → request from C 20 (bank 20), then B 4 (bags 4), buy 30 ×6. C's `sends` holds `{30,20,to=A}`.
  - `needs: opted-out owner`: `usable(A)=false`, A bags 30:30 → request/buy for all 30; A's bags are never used.
  - `needs: two queues share one pool`: B also queues recipe 2 ×10 (created later). B bags 30:30 → A requests 30 from B; B's own queue then buys 30 ×30. Nothing is counted twice.
  - `needs: alt-only intermediate`: `recipeFor(10)` for A returns crafter B. B bags 10:4 → A requests item 10 ×4 (bags) plus ×6 crafted from B; B's crafts hold `{10, crafts=6, for=A}`; nothing for item 30.
  - `needs: cost uses costFor when given`: `costFor(20, 5)` returns 999 → buy row for 20 has `cost == 999`.
  - `needs: unknown recipe is skipped`: an entry with recipeID 404 → no error, A has no crafts or buys from it.
- [ ] **Step 2: Run tests.** Expected: FAIL `Needs` nil.
- [ ] **Step 3: Implement `Needs.Compute`.** Factor the shared yield/ceil helpers out of `Plan.lua` as `Plan.MinYield`, `Plan.AvgYield` and `Plan.Ceil` rather than copying them.
- [ ] **Step 4: Run tests.** Expected: all pass (including the existing Plan tests).
- [ ] **Step 5: Commit** `CraftPlanner: needs walk across queues, alts and the AH`.

---

### Task 5: Live state, `CraftPlannerAPI`, options, exact To-buy costs

**Files:**
- Create: `craft-planner/CraftPlanner/State.lua` (toc: after `Capture.lua`)
- Modify: `craft-planner/CraftPlanner/Plan.lua` (`ToBuy`, `ToBuyList`), `Reagents.lua` (`ctx` gets `costFor`), `Options.lua`, `Core.lua` (default `tracker = true`)
- Test: `craft-planner/tests/run.lua`

**Interfaces:**
- Consumes: Tasks 1–4.
- Produces:
  - `ns.State.Result() -> result|nil` (the last `Needs.Compute`), `ns.State.Mine() -> result.byChar[myGuid] or empty shape`, `ns.State.OnChange(fn)`, `ns.State.Recompute()` (debounced 0.5 s).
  - Recompute triggers: `GlobalInventoryAPI.OnChange`, `AuctionValueAPI.OnChange`, queue edits, buy/craft toggles (`ns.Refresh` already fires on those; hook `State.Recompute` into `ns.OnRefresh`).
  - Global `CraftPlannerAPI`:
    - `Needed(guid) -> { [itemID] = count }`: the items guid's own queue uses from guid's bags (for MailStash keep).
    - `Sends(guid) -> state.byChar[guid].sends` with `toName` filled in by `nameOf`.
    - `OnChange(fn)`.
  - Craft counting: `UNIT_SPELLCAST_SUCCEEDED("player", _, spellID)`: if spellID is a recipeID in my queue, `queue:Crafted(me, spellID, 1)`. Verify in game that the spell ID equals the recipeID. If it doesn't, use `TRADE_SKILL_ITEM_CRAFTED_RESULT`'s `data` (README untested item).
  - `Plan.ToBuyList` row cost = `ctx.costFor(itemID, amount)` when present and it returns a number, else `unit * amount`. `Plan.ToBuy` = sum of the list's costs (nil if any is nil).
- [ ] **Step 1: Failing test** `plan: to-buy list uses costFor`: a ctx with `costFor = function(id, n) return 7 end` → the row cost is 7, and `ToBuy` is 7 for that single-reagent plan.
- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement the Plan change** and add `costFor` (via `AuctionValueAPI.CostFor` when present) to the `Reagents.lua` ctx.
- [ ] **Step 4: Run tests.** Expected: all pass.
- [ ] **Step 5: Implement `State.lua`** (inputs from the live APIs; without `GlobalInventoryAPI`, `holdings` returns only this character's bags via `C_Item.GetItemCount`).
- [ ] **Step 6: Options:**
  - rename the display choice label `"Shopping list"` → `"Flat list"` (the saved value `"list"` is unchanged, so nothing to migrate) and update its tooltip;
  - add `o:Checkbox("tracker", "Show the craft queue tracker", …)`;
  - add `o:Button("Characters whose items are used", "Choose...", …)`, which opens a `MenuUtil.CreateContextMenu` with `root:CreateCheckbox(name, isSelected, toggle)` per `GlobalInventoryAPI.Characters()` (this character too), backed by `queue:IsUsable`/`SetUsable`;
  - forgetting a character also calls `ns.queue:ForgetChar`.
- [ ] **Step 7: Commit** `CraftPlanner: live needs state, CraftPlannerAPI, exact to-buy costs`.

---

### Task 6: Queueing from the profession window, have/need on tree rows

**Files:**
- Create: `craft-planner/CraftPlanner/QueueUI.lua` (toc: after `Nav.lua`)
- Modify: `craft-planner/CraftPlanner/Reagents.lua` (`drawRow`; slot overlay for basic slots keeps Blizzard's count)

**Interfaces:**
- Consumes: `ns.queue:Add`, `Reagents.Crafts()`, `ns.State.Recompute`.
- [ ] **Step 1: QueueUI.** Anchored to the schematic form's bottom-left, in the row of the Track Recipe checkbox:
  - an `InputBoxTemplate` numeric box (width ~40) with `-`/`+` arrow buttons, styled like Blizzard's `CreateMultipleInputBox` arrows (`UIPanelScrollUpButtonTemplate`-style textures from that box). It accepts integers 1–9999 with no bag clamp, defaults to `Reagents.Crafts()` on recipe change, and the mouse wheel steps by 1;
  - a `UIPanelButtonTemplate` button "Add to queue" that calls `ns.queue:Add(myGuid, form.currentRecipeInfo.recipeID, n, time())` then `ns.Refresh()`;
  - its tooltip says "Queue N crafts. The tracker lists what they still need.";
  - hidden whenever `Reagents`' `shouldDraw` would restore Blizzard's layout (recraft, NPC/guild/linked, minimized). Expose `Reagents.ShouldDraw(form)` for this;
  - it must not overlap the Track Recipe checkbox, the best-quality checkbox or the totals table. If the row is too tight, shift the totals anchor up by the box height.
- [ ] **Step 2: Have/need on sub-rows.** Prefix each sub-row name with `have/need` (have = `C_Item.GetItemCount(id)`, need = `ceil(node.amount * Reagents.Crafts())`), coloured like Blizzard's slot count (red when have < need, white otherwise), followed by `Extra.Suffix(GlobalInventoryAPI.Owned(id, {excludeOwnBags=true}))`. The text is cut with "…" (the existing `SetWordWrap(false)`), never wrapped.
- [ ] **Step 3: Verify offline** that `luajit tests/run.lua` still passes, and load-check the new file: `luajit -e 'assert(loadfile("CraftPlanner/QueueUI.lua"))'`.
- [ ] **Step 4: README:** document queueing and have/need; rename "Shopping list" to "Flat list" everywhere. Untested: box and button placement, no overlap, Add while Blizzard's box shows 0, have/need colours.
- [ ] **Step 5: Commit** `CraftPlanner: add to queue from the profession window, have/need on tree rows`.

---

### Task 7: The pinned tracker

**Files:**
- Create: `craft-planner/CraftPlanner/Tracker.lua` (toc: after `QueueUI.lua`)

**Interfaces:**
- Consumes: `ns.State.Mine()`, `ns.State.OnChange`, `ns.queue:Set/Remove`, `ns.settings.tracker`.
- [ ] **Step 1: Frame.** Build our own frame rather than a module inside `ObjectiveTrackerFrame`: registering an insecure module there taints the tracker (quest item buttons are secure). It is anchored under `ObjectiveTrackerFrame` (or, when that is hidden or empty, at its own default position), uses the same width, and copies the tracker's look: a header row like the tracker's module headers (text "Craft Queue", the collapse button from `ObjectiveTrackerContainerHeaderTemplate` if it exists in the Forever source, else a minus/plus button), block titles in `ObjectiveTrackerHeaderFont`/`GameFontNormal` yellow, lines in `ObjectiveFont`/`GameFontHighlightSmall`, and done lines in Blizzard's `OBJECTIVE_TRACKER_COLOR["Complete"]`.
- [ ] **Step 2: Contents** (empty groups hidden; the frame is hidden when everything is empty or `tracker` is off):
  - One block per own entry: title "‹Item name› ×remaining". Right-click opens a menu: "Change amount…" (`StaticPopup` with an edit box → `queue:Set`) and "Remove" (`queue:Remove`). Left-click on the title calls `C_TradeSkillUI.OpenRecipe(recipeID)` if this character knows it.
  - **To craft**: own crafts, "‹name› ×crafts".
  - **To collect**: "‹name› ×n (mailbox|bank)".
  - **Requested**: "‹name› ×n from ‹First Last›", with " (crafts)" when `crafted`.
  - **To buy**: "‹name› have/need", where have and need come from `items[itemID]` for that item.
  - **To send**: grouped by recipient: "‹name› ×n → ‹First Last›", with " (bank)" when `bank > 0`.
  - **To craft for others**: "‹name› ×crafts for ‹First Last›".
- [ ] **Step 3: Item names.** Use `C_Item.GetItemNameByID`. Unknown names call `C_Item.RequestLoadItemDataByID` and redraw on `ITEM_DATA_LOAD_RESULT` (Review Focus 1).
- [ ] **Step 4: Load-check** the file with luajit `loadfile`, and run the tests.
- [ ] **Step 5: README:** document the tracker. Untested: position under the objective tracker, look, collapse, right-click menu, live count-down on buy/mail/craft, alt view.
- [ ] **Step 6: Commit** `CraftPlanner: craft queue tracker`.

---

### Task 8: AH buy panel

**Files:**
- Create: `craft-planner/CraftPlanner/AHPanel.lua` (toc: last before `Options.lua`)

**Interfaces:**
- Consumes: `ns.State.Mine().buys`, `ns.State.OnChange`.
- [ ] **Step 1: Panel.** On `ADDON_LOADED` of `Blizzard_AuctionHouseUI`, build a frame docked to the right of `AuctionHouseFrame` (`TOPLEFT` to `TOPRIGHT`, x offset like MailStash's panel). Use `ButtonFrameTemplate` with the portrait hidden and the title "Craft Queue". It shows when `AUCTION_HOUSE_SHOW` fires and there are buys, and hides on `AUCTION_HOUSE_CLOSED`. Rows go in a `ScrollBox` with `WowScrollBoxList`: icon, name, "×count still needed", and the cost in `GetMoneyString` (or `?`). When `available < count`, add a red "only N listed" line. A button bar holds `UIPanelButtonTemplate` **Next**.
- [ ] **Step 2: Open an item's buy page.** Do this:
  ```lua
  local key = C_AuctionHouse.MakeItemKey(itemID)
  local info = C_AuctionHouse.GetItemKeyInfo(key)        -- nil until ITEM_KEY_ITEM_INFO_RECEIVED(itemID); retry then
  AuctionHouseFrame:SelectBrowseResult({ itemKey = key, minPrice = 0 })
  ```
  For commodities (`info.isCommodity`), on the next `COMMODITY_SEARCH_RESULTS_UPDATED(itemID)` call `AuctionHouseFrame.CommoditiesBuyFrame.BuyDisplay:SetQuantitySelected(count)`. For items, nothing is filled; the row stays selected (highlighted) so the needed count stays visible.
- [ ] **Step 3: Row click and Next.** A row click opens that row and marks it as current. **Next** opens the first row in display order that isn't the current one; with none left, the button is disabled.
- [ ] **Step 4:** Rows count down and disappear through `State.OnChange` (GlobalInventory credits mail on purchase). Redraw on item-name loads (Review Focus 1).
- [ ] **Step 5: Load-check** and run the tests.
- [ ] **Step 6: README:** document the AH panel. Untested: docking and look, `SelectBrowseResult` with a hand-made result, quantity fill for commodities, item list for non-commodities, Next order, count-down after Buy Now.
- [ ] **Step 7: Commit** `CraftPlanner: auction house buy panel`.

---

### Task 9: MailStash keeps queued and requested items

**Files:**
- Modify: `mail-stash/MailStash/Plan.lua` (`Plan.Build` gains a `reserved` parameter), `Run.lua` (`Run:Plan` passes it), `MailStash.toc` (`## OptionalDeps: CraftPlanner`)
- Test: `mail-stash/tests/run.lua`

**Interfaces:**
- Consumes: `CraftPlannerAPI.Needed(guid)`, `CraftPlannerAPI.Sends(guid)`.
- Produces: `Plan.Build(stacks, lists, settings, isSelf, skipped, unmailable, reserved)`, where `reserved = { [itemID] = {count=n, reason=string} }`. Before rules run, an item's stacks are visited largest first, and stacks are kept with `reason` until the kept total ≥ `count`. Remaining stacks go through the normal rules. This step sits after the unmailable/refundable checks and before `Rules.Decide`.
- `Run:Plan` builds `reserved` from `Needed(me)` (reason "queued for crafting") plus `Sends(me)` summed per item (reason "requested by ‹First Last›", using the first recipient's name when several). With no `CraftPlannerAPI`, `reserved` is `{}`.
- [ ] **Step 1: Failing tests:**
  - `plan: reserved keeps enough stacks`: herb stacks 20, 5 and 10 with `reserved[765] = {count=12, reason="queued for crafting"}` → kept holds the 20-stack with that reason; the 10 and 5 are sent.
  - `plan: reserved beats always-send`: the herb is on the always-send list and reserved with count 1 → one stack is kept.
- [ ] **Step 2: Run** `cd mail-stash && luajit tests/run.lua`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run tests.** Expected: all pass.
- [ ] **Step 5: README:** add to "What stays". Untested: queued reagents show under Kept.
- [ ] **Step 6: Commit** `MailStash: keep reagents the craft queue needs`.

---

### Task 10: MailStash "Send requested"

**Files:**
- Create: `mail-stash/MailStash/Split.lua` (toc: before `Plan.lua`)
- Modify: `mail-stash/MailStash/Plan.lua` (`BuildRequested`), `Run.lua` (requested mode), `Panel.lua` (Requested section and button), `Bags.lua` (`Bags.FreeSlot()`)
- Test: `mail-stash/tests/run.lua`

**Interfaces:**
- Produces:
  - `Split.Pick(stacks, want) -> picked, split`: `stacks` holds stacks of one item. Take whole stacks largest first while the running sum + stack ≤ want. With a remainder r > 0, `split = {stack=<the smallest stack with count > r among those not picked>, count=r}`. With no such stack (not enough in bags), `split = nil` and the shortfall is reported by the caller.
  - `Plan.BuildRequested(stacks, sends) -> { batches, splits, missing }`, where `sends = CraftPlannerAPI.Sends(me)`:
    - `batches` has the same shape as `Plan.Build`'s, `dest = toName`, recipients in name order, 12 stacks per mail;
    - `splits = { {bag, slot, count} }`;
    - `missing = { {itemID, toName, count} }` for what isn't in bags.
    - While `splits` is non-empty, `batches` is empty (split first, then re-plan).
  - Run requested mode: `Run:StartRequested()`. It reuses `LoadNext`/`CheckAttached`/send handling with:
    - `self.mode = "requested"`; `Run:Plan()` calls `BuildRequested` in that mode;
    - subject `Requested %d/%d`; `OURS` also matches `^Requested %d+/%d+$`;
    - before loading, if `plan.splits[1]`, perform one split per bag settle: `C_Container.SplitContainerItem(bag, slot, count)`, then `C_Container.PickupContainerItem(Bags.FreeSlot())`. With no free slot, `ClearCursor()` and go to state `stuck` with `stuckReason = "Needs a free bag slot to split a stack"`. Then wait for `BAG_UPDATE_DELAYED` and re-plan;
    - add `Split`/`PickupTo` to `Run.api` so tests can fake them.
  - Panel: when `Sends(me)` is non-empty, a **Requested** section above the normal list, grouped by recipient: rows "‹name› ×n". Bank-held parts show greyed as "×n in bank — withdraw first". Missing parts not in bank show greyed as "×n not in bags". The button bar gets **Send requested (N mails)**, styled like Mail items, enabled only when the Send Mail tab is up and N > 0. `stuckReason` is shown in the panel's status line, as the existing states are.
- [ ] **Step 1: Failing tests:**
  - `split: exact from whole stacks`: stacks 10, 5, 3, want 8 → picked = {5, 3}, split nil.
  - `split: remainder from the smallest larger stack`: stacks 20, 7, want 9 → picked = {7}, split `{stack=20, count=2}`.
  - `split: not enough`: stacks 3, want 5 → picked = {3}, split nil (the caller reports 2 missing).
  - `requested: plan batches exact stacks per recipient`: sends to "Ana Smith" item 30 ×8 with stacks 5 and 3 → one batch, dest "Ana Smith", 2 stacks.
  - `requested: split needs a free slot`: the fake api has no free slot and a split is needed → the run state is `"stuck"` and `stuckReason` contains "free bag slot".
- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement `Split`, `BuildRequested`, `Bags.FreeSlot`, and Run's requested mode.**
- [ ] **Step 4: Run tests.** Expected: all pass, including the existing Run tests.
- [ ] **Step 5: Panel section and button.** Redraw on `CraftPlannerAPI.OnChange` and on item-name loads.
- [ ] **Step 6: README:** document Send requested. Untested: the split puts exactly n in a free slot; the mail holds exact counts; the request disappears from both trackers after sending; one recipient after another.
- [ ] **Step 7: Commit** `MailStash: send what the craft queue requested`.

---

### Task 11: MailStash "Withdraw requested" at the bank

**Files:**
- Create: `mail-stash/MailStash/Withdraw.lua` (pure), `mail-stash/MailStash/Bank.lua` (toc: both after `Run.lua`)
- Test: `mail-stash/tests/run.lua`

**Interfaces:**
- Produces:
  - `Withdraw.Plan(bankStacks, bagCounts, sends, freeSlots) -> moves, reason`:
    - `bankStacks = { {bag, slot, id, count} }`, `bagCounts = { [id] = n }`, `sends = CraftPlannerAPI.Sends(me)`, `freeSlots` = number of free bag slots;
    - want per item = sum of `sends` − `bagCounts`; per item, `Split.Pick` over the bank stacks;
    - `moves = { {bag, slot, count, split=bool} }`, whole moves first;
    - each move needs one free bag slot (whole stacks may merge, but a free slot is assumed). If moves would exceed `freeSlots`, keep only the first `freeSlots` and return `reason = "Not enough free bag space"`.
  - `Bank.lua`: a `UIPanelButtonTemplate` button **Withdraw requested (N)** on the bank frame (anchored in the bank frame's bottom bar, next to Blizzard's buttons; verify the anchor in the Forever `Blizzard_UIPanels_Game` bank frame source). It shows on `BANKFRAME_OPENED` when `Sends(me)` has items in the bank, and hides on `BANKFRAME_CLOSED`. Click: run moves one per `BAG_UPDATE_DELAYED`.
    - a whole stack: `C_Container.UseContainerItem(bag, slot)`, which moves it to the bags while the bank is open;
    - a split: `SplitContainerItem(bag, slot, count)` then `PickupContainerItem(Bags.FreeSlot())`.
    - When done, the button reads "Withdrawn". `reason` shows as red text under the button and in its tooltip, never in chat. Bank bag IDs come from `C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)` (as GlobalInventory's `Scanner.BankIDs`).
- [ ] **Step 1: Failing tests:**
  - `withdraw: exact amounts, splitting one stack`: sends item 30 ×12, bags have 2, bank stacks 20 and 5 → moves `{5 whole}`, `{20, count=5, split=true}`.
  - `withdraw: nothing when bags cover it`: bags 12 → no moves.
  - `withdraw: no free slot stops with reason`: freeSlots 0 → moves empty, `reason == "Not enough free bag space"`.
- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement `Withdraw.Plan`, then `Bank.lua`.**
- [ ] **Step 4: Run tests.** Expected: all pass.
- [ ] **Step 5: README:** document Withdraw requested. Untested: button placement on the Forever bank frame; `UseContainerItem` moves bank → bags; split lands in a free slot; no taint.
- [ ] **Step 6: Commit** `MailStash: withdraw requested items at the bank`.

---

### Task 12: Full check and docs pass

- [ ] **Step 1:** Run every suite: `for d in craft-planner auction-value global-inventory mail-stash shared; do (cd $d && luajit tests/run.lua) || echo "FAIL $d"; done` (shared: `luajit shared/tests/run.lua` from the root). Expected: no `FAIL` lines.
- [ ] **Step 2:** `bash scripts/sync-shared.sh` and `git diff --stat`. Expected: no changes (no shared edits were needed). If a task did add to shared, the copies must match.
- [ ] **Step 3:** Grep for chat output added by this work: `git diff <the commit that added this plan>..HEAD -- '*.lua' | grep -nE '^\+.*(print|AddMessage|DEFAULT_CHAT_FRAME)'`. Expected: nothing.
- [ ] **Step 4:** Check each README's "Untested in game" list covers this work. Then commit any doc fixes: `Craft queue: docs pass`.
