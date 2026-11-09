# AuctionValue Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A WoW Forever addon that records auction-house prices (full scans, browsing, vendors) and shows current and 7-day low/med/high values in tooltips with a keep-or-vendor verdict, plus a reagent-cost and profit panel in the profession window.

**Architecture:** Pure-Lua core modules (`Key`, `Stats`, `DB`, `Price`) hold all the price logic and are tested with luajit. Thin client modules (`Scanner`, `Vendor`, `Tooltip`, `CraftPanel`, `Options`, `Commands`) feed the DB and read from it. Price data is keyed by realm + faction group, as in GlobalInventory.

**Tech Stack:** Lua 5.1 (WoW), luajit for offline tests, the shared stub harness in `shared/tests/run.lua`.

**Spec:** `docs/superpowers/specs/2026-11-10-auction-value-design.md`

## Global Constraints

- `## Interface: 16001`. The addon folder is `auction-value/AuctionValue/`. Tests are in `auction-value/tests/run.lua`; run them from `auction-value/` with `luajit tests/run.lua`. The shared suite runs from the repo root with `luajit shared/tests/run.lua`.
- **No third-party libraries.** Common helpers go in `shared/Common.lua`, synced with `scripts/sync-shared.sh`. Never edit an addon's copy.
- **No chat output to display information.** `ns.Print` is only for one-line errors.
- Group key = `ns.RealmID(UnitGUID("player")) .. "-" .. UnitFactionGroup("player")`.
- Item key = `tostring(itemID)`, or `itemID .. ":" .. suffix` when the suffix is not 0.
- Unit price = `buyoutPrice / count`. Auctions with `buyoutPrice == 0` are ignored. Snapshot stats are quantity-weighted: `l` = min, `m` = weighted median, `h` = weighted 75th percentile, `q` = total quantity.
- Day number = `math.floor(t / 86400)`. Keep days `today-6 .. today`. Each day stores the last full scan of that day.
- AH cut = 5%, so the factor is `0.95`. The full-scan cooldown is 900 s.
- Money is shown with `GetMoneyString(copper, true)` or `C_CurrencyInfo.GetCoinTextureString`. Round to whole copper.
- SavedVariables are `AuctionValueSettings` and `AuctionValueData`. The slash commands are `/av` and `/auctionvalue`.
- Use `hooksecurefunc` only for Blizzard functions, and only on our own frames. Never replace a Blizzard function.
- Client work at load is deferred with `C_Timer.After(0, ...)`. The stub harness's timer is a no-op.
- **Tests are minimal (user rule):** write only the tests listed here. No UI-drawing tests.
- Code style follows `global-inventory/GlobalInventory/`: 4-space indent, `local _, ns = ...`, module tables on `ns`, and a header comment saying what each file does.
- Commit on `main`, one commit per task.

## Review Focus

1. **A scan where many items have no cached info** (nil link). Expected: the scan still completes, every auction is counted under the right key, and it never errors. Task 4 waits on item data before reading links.
2. **An item missing from the newest full scan.** Expected: the tooltip says `none listed`, and stale "now" prices are never shown. Task 2 `DB:Current` tests this.
3. **Fewer than 7 days of data, or a gap in the days.** Expected: the averages use only the days present, and the tooltip shows the day count. Task 2 tests this.
4. **A reagent with no price data, or a slot that accepts several items.** Expected: the cost shows `?` and the profit is marked incomplete, never computed as 0 copper. A multi-item slot uses its cheapest priced option. Task 3 tests this.
5. **Huge scans (tens of thousands of auctions).** Expected: no client freeze, because the work is chunked across frames. Task 4, checked in review.

---

### Task 1: Shared `ns.RealmID`

**Files:**
- Modify: `shared/Common.lua`, `shared/README.md`, `shared/tests/run.lua`
- Modify: `global-inventory/GlobalInventory/Store.lua` (delegate to it)
- Run: `scripts/sync-shared.sh`

**Interfaces:**
- Produces: `ns.RealmID(guid) -> number|nil`. It returns the realm number from `"Player-<realm>-<hex>"`, and nil for anything else, including non-strings.
- `Store.RealmID` in GlobalInventory stays as a function, but its body becomes the same parse, done by calling a local copy. Store is pure and is loaded without Common in its tests, so keep `Store.RealmID` self-contained. **Skip the delegation** if it would make Store depend on Common. In that case leave a comment pointing to `ns.RealmID`.

- [ ] Step 1: Add the shared test `common: RealmID parses player GUIDs`. `"Player-6951-01214A99"` gives 6951, `"Creature-0-1"` gives nil, and nil gives nil. Run it and see it fail.
- [ ] Step 2: Implement it in `shared/Common.lua`, document it in `shared/README.md`, then run `scripts/sync-shared.sh`.
- [ ] Step 3: Both suites pass: `luajit shared/tests/run.lua`, and `luajit tests/run.lua` in `global-inventory/`.
- [ ] Step 4: Commit with the message `shared: add RealmID`.

### Task 2: Core: `Key`, `Stats`, `DB`

**Files:**
- Create: `auction-value/AuctionValue/Key.lua`, `Stats.lua`, `DB.lua`
- Create: `auction-value/tests/run.lua`, using the same harness shape as `global-inventory/tests/run.lua`. Name its module-loading helper `loadModules`, not `load`.

**Interfaces (all pure Lua, no WoW globals):**
- `Key.FromLink(link) -> key|nil`. It parses `item:<id>:<enchant>:<g1>:<g2>:<g3>:<g4>:<suffix>`. Empty fields count as 0.
- `Key.Make(itemID, suffix) -> key`.
- `Stats.Summarize(list) -> {l,m,h,q}|nil`. `list` is `{ {unit=, qty=}, ... }`. It returns nil when the list is empty.
- `DB.New(data) -> db`. It initialises `data.version = 1`, `data.vendor` and `data.groups`.
- `db:RecordScan(group, byKey, t)`, where `byKey` is `{ [key] = {l,m,h,q} }`.
  - It sets `items[key].cur = {l,m,h,q,t}`.
  - It writes `days[floor(t/86400)] = {l,m,h,q}`.
  - It sets `group.lastScan = t`.
  - It prunes days older than `today-6` on every item it touches.
- `db:RecordSeen(group, key, low, qty, t)` sets `items[key].seen = {l,q,t}`.
- `db:SetVendor(itemID, unit)` and `db:Vendor(itemID)`.
- `db:Current(group, key) -> {l,m,h,q,t}|"none"|nil`. The rules:
  - It returns nil when the item was never seen.
  - It returns `"none"` when `group.lastScan > cur.t` and there's no newer `seen` record.
  - Otherwise it returns `cur`. If `seen.t > cur.t`, the returned copy has `seen.l` as `l`, `seen.q` as `q` and `seen.t` as `t`.
  - With only `seen` and no `cur`, it returns `{l=seen.l, q=seen.q, t=seen.t}`.
- `db:Week(group, key, now) -> {l,m,h,n}|nil`. It returns the means over the day buckets present in `today-6..today`, with `n` the number of days. It returns nil when none are present.
- `db:Prune(now)` drops old days across all items, and drops items left with no `cur`, `seen` or `days` within 7 days. It is called once at load.
- `db:LastScanRequest(group)` and `db:SetLastScanRequest(group, t)`.

- [ ] Step 1: Write the failing tests:
  - `key: link with and without suffix`. `"|cff1eff00|Hitem:15215::::::588:...|h[x]|h|r"` gives `"15215:588"`, and `"item:2589::::::::"` gives `"2589"`.
  - `stats: weighted low/median/p75`. `{ {unit=10,qty=1}, {unit=20,qty=2}, {unit=100,qty=1} }` gives l=10, m=20, h=20, q=4. A single auction `{unit=5,qty=3}` gives 5/5/5.
  - `db: current says none when the latest scan missed the item` (Review Focus 2). Item A is in the scan at t=1000. A second scan at t=2000 doesn't include A. Then `Current(A) == "none"`, and a `RecordSeen` at t=2100 makes `Current(A).l` the seen low.
  - `db: week averages only present days` (Review Focus 3). Scans fall on day 0 and day 2, with `now` on day 2. The result is n = 2 and the means are correct. A scan 8 days earlier is pruned.
- [ ] Step 2: Run the tests and see them fail.
- [ ] Step 3: Implement the three modules.
- [ ] Step 4: The tests pass.
- [ ] Step 5: Commit with the message `AuctionValue: price keys, stats and store`.

### Task 3: Core: `Price` (sources, verdict, recipe cost)

**Files:**
- Create: `auction-value/AuctionValue/Price.lua`
- Modify: `auction-value/tests/run.lua`

**Interfaces (pure):**
- `Price.Source(db, group, key, source, now) -> copper|nil`. `source` is one of `"curLow"`, `"curMed"`, `"weekLow"` or `"weekMed"`. It returns nil when no data exists, and also when Current is `"none"` for the `cur*` sources.
- `Price.Unit(db, group, itemID, source, now) -> copper|nil`. It returns the minimum of `db:Vendor(itemID)` and `Source(key = tostring(itemID))`, ignoring nils. Reagents never have suffixes.
- `Price.Verdict(db, group, key, sellPrice, now) -> kind, diff`. It uses the AH median, 7d if present and current otherwise, as `ah = med * 0.95`.
  - It returns nil when there is no AH data.
  - It returns `"ahonly"` when `sellPrice` is 0 or nil.
  - It returns `"ah", floor(ah - sellPrice)` when `ah > sellPrice`.
  - Otherwise it returns `"vendor", floor(sellPrice - ah)`.
- `Price.Recipe(db, group, slots, output, have, source, now) -> result`.
  - `slots` is `{ {itemIDs={...}, qty=n}, ... }`, required slots only.
  - `output` is `{itemID, qmin, qmax}`, or nil for enchants and other recipes with no item.
  - `have(itemID)` returns a count.
  - The result has these fields:
    - `rows = { {itemID, qty, have, unit|nil, cost|nil} }`. Each row picks the cheapest priced accepted item. `have` is the sum over the accepted items.
    - `total|nil`: nil when any unit price is unknown.
    - `toBuy|nil`: the sum of `max(0, qty - have) * unit`.
    - `value|nil`: the output source price × `(qmin+qmax)/2` × 0.95.
    - `profit|nil`: `value - total`, when both are known.
    - `complete`: a bool.

- [ ] Step 1: Write the failing tests:
  - `price: verdict ah vs vendor`. A 7d median of 100 with sell price 50 gives `"ah", 45`. A median of 40 with sell price 50 gives `"vendor", 12`. Sell price 0 gives `"ahonly"`. No data gives nil.
  - `price: recipe cost picks cheapest, flags unknown` (Review Focus 4). Slot 1 accepts items 1 and 2, with AH prices of 30 and 20 respectively, needs qty 2, and has 1. Slot 2 is item 3 with only a vendor price of 5, needs qty 4, and has 0. The output has a 7d median of 200 with qmin = qmax = 1.
    - Expect `total = 2*20 + 4*5 = 60`, `toBuy = 1*20 + 4*5 = 40` and `value = 190`.
    - Expect `profit = 130` and `complete = true`.
    - Removing item 3's vendor price gives `total = nil`, `profit = nil` and `complete = false`.
- [ ] Step 2: Run the tests and see them fail.
- [ ] Step 3: Implement.
- [ ] Step 4: The tests pass.
- [ ] Step 5: Commit with the message `AuctionValue: price sources, verdict, recipe cost`.

### Task 4: Addon scaffold, `Scanner` and `Vendor`

**Files:**
- Create: `auction-value/AuctionValue/AuctionValue.toc`, `Common.lua` (copied by `scripts/sync-shared.sh`; check whether the script discovers addons automatically, and extend its list if not), `Core.lua`, `Scanner.lua`, `Vendor.lua`, and stub files for `Tooltip.lua`, `CraftPanel.lua`, `Options.lua` and `Commands.lua`.
- The toc order is: Common, Core, Key, Stats, DB, Price, Scanner, Vendor, Tooltip, CraftPanel, Options, Commands.

**Interfaces:**
- **Core:**
  - `ns.DEFAULTS = { tooltips = true, verdict = true, autoScan = true, craftPanel = true, craftSource = "weekMed" }`.
  - `ns.db = DB.New(AuctionValueData)`, created in `ns.OnLoaded`. Write back to the global if it was nil. Call `db:Prune(time())`.
  - `ns.Group()` returns the group key; compute it lazily, because the GUID can be nil very early.
  - `ns.Now = time`.
- **Scanner:**
  - A **Scan button** is created on `AUCTION_HOUSE_SHOW`, parented to `AuctionHouseFrame`, at the top right inside the frame. The plain-text "Scan" button is a `UIPanelButtonTemplate`.
  - While the cooldown is running, the button is disabled and reads `Scan (mm:ss)`, updated once per second. During a scan it reads `Scanning… n%`.
  - Starting a scan calls `C_AuctionHouse.ReplicateItems()` and records `SetLastScanRequest`.
  - On `REPLICATE_ITEM_LIST_UPDATE`:
    1. Read `C_AuctionHouse.GetNumReplicateItems()`.
    2. Process the indices in chunks of 500 per `C_Timer.After(0)`.
    3. For each index, read `GetReplicateItemInfo` and use `count`, `buyoutPrice` and `itemID`.
    4. Get the key from `Key.FromLink(C_AuctionHouse.GetReplicateItemLink(i))`. If the link is nil (`hasAllInfo` is false), wait on `Item:CreateFromItemID(itemID)` with a `ContinuableContainer`, then read it again.
    5. Collect per-key lists, then `Stats.Summarize` each and call `db:RecordScan(group, byKey, time())`.
  - Ignore repeat `REPLICATE_ITEM_LIST_UPDATE` events while a scan is being processed.
  - Auto-scan: on `AUCTION_HOUSE_SHOW`, when `ns.settings.autoScan` is on and the cooldown has passed, start a scan after `C_Timer.After(1)`.
  - Passive capture: on `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` and `..._ADDED`, iterate `C_AuctionHouse.GetBrowseResults()` and call `db:RecordSeen(group, Key.Make(r.itemKey.itemID, r.itemKey.itemSuffix), r.minPrice, r.totalQuantity, time())`. Check the event names against the UI source.
  - `ns.Scanner:Start()` is public, for `/av scan`.
- **Vendor:** on `MERCHANT_SHOW` (and `MERCHANT_UPDATE`), loop `i = 1..GetMerchantNumItems()`.
  - Use `C_MerchantFrame.GetItemInfo(i)` or `GetMerchantItemInfo(i)`, whichever exists in the forever source.
  - Only items with `numAvailable == -1` (unlimited), no extended cost, and `price > 0` are recorded.
  - The item ID comes from `GetMerchantItemID(i)`.
  - Record `db:SetVendor(id, floor(price / stackCount))`.

- [ ] Step 1: Implement. There are no new offline tests. The shared harness must load the addon, so add realistic stubs only where load-time code needs them.
- [ ] Step 2: Both suites pass, and `scripts/sync-shared.sh --check` passes.
- [ ] Step 3: Commit with the message `AuctionValue: scaffold, full scan, browse and vendor capture`.

### Task 5: Tooltip

**Files:** Modify `auction-value/AuctionValue/Tooltip.lua`.

**Interfaces:**
- Use `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn)`. Apply it to the same tooltips GlobalInventory's `Tooltip.lua` handles, and follow its forbidden checks and link re-lookup.
- The key comes from `Key.FromLink(link)`. Only act when `ns.settings.tooltips` is on.
- Lines are `tooltip:AddDoubleLine(left, right)`, with the label in grey-white and the values in white:
  - `AH now`: `low / med / high` plus a grey `  (2h, 14)`, giving the age and the quantity. Ages show `<1h`, `Nh` or `Nd`. When the item isn't listed, the line reads `none listed` plus the age of the last scan.
  - `AH 7d`: `low / med / high` plus a grey `  (5d)`.
  - The verdict, only when `ns.settings.verdict` is on:
    - `"ah"`: green `Sell on AH (+X each)`.
    - `"vendor"`: orange `Vendor it (AH −X each)`.
    - `"ahonly"`: grey `AH only (no vendor price)`.
  - Stack: when the hovered item's stack count is greater than 1, add `AH stack ×N` with the median total. Read the count from the bag slot via `tooltip:GetPrimaryTooltipData()`/`processingInfo`, or skip it when it can't be read.
- With no data at all, add nothing.
- Money uses `C_CurrencyInfo.GetCoinTextureString` (check that it exists) or `GetMoneyString`.

- [ ] Step 1: Implement. There are no new offline tests.
- [ ] Step 2: Both suites pass.
- [ ] Step 3: Commit with the message `AuctionValue: tooltip values and verdict`.

### Task 6: Crafting panel

**Files:** Modify `auction-value/AuctionValue/CraftPanel.lua`.

**Interfaces:**
- When `Blizzard_Professions` loads (or if it is already loaded), create a frame `AuctionValueCraftPanel`. It is parented to `ProfessionsFrame.CraftingPage.SchematicForm` and anchored to the right of `ProfessionsFrame`, outside it, using a `BackdropTemplate` or a template like `TooltipBackdropTemplate`.
- It updates on recipe selection, using `EventRegistry:RegisterCallback("ProfessionsRecipeListMixin.Event.OnRecipeSelected", ...)`, or a `hooksecurefunc` on `SchematicForm:Init`; confirm which in the forever source. It also updates on `BAG_UPDATE_DELAYED` while shown.
- The recipe data comes from `C_TradeSkillUI.GetRecipeSchematic(recipeID, false)`:
  - Required slots only. Build `slots` the same way as GlobalInventory's `Craft.Slots`.
  - `output = { schematic.outputItemID, schematic.quantityMin, schematic.quantityMax }`.
- Call `Price.Recipe(db, group, slots, output, function(id) return C_Item.GetItemCount(id, true) end, ns.settings.craftSource, time())`.
- Rows show the icon, the name, `have/need` (red when short), the unit price and the line cost. A missing price shows a grey `?`.
- Footer lines: `Total`, `To buy`, `Value (after cut)` and `Profit` (green or red). When the result is incomplete, add a grey note `Some prices unknown`.
- A header shows which price source is in use.
- The panel is hidden when `ns.settings.craftPanel` is off or there is no recipe.

- [ ] Step 1: Implement. There are no new offline tests.
- [ ] Step 2: Both suites pass.
- [ ] Step 3: Commit with the message `AuctionValue: crafting cost panel`.

### Task 7: Options, commands, README

**Files:** Modify `Options.lua` and `Commands.lua`. Create `auction-value/README.md`.

**Interfaces:**
- Checkboxes:
  - `tooltips`: "Show auction values in item tooltips".
  - `verdict`: "Show keep-or-vendor advice".
  - `autoScan`: "Scan automatically when the auction house opens".
  - `craftPanel`: "Show reagent costs in the profession window".
- Dropdown `craftSource`, "Crafting price source", with the options `curLow` "Current low", `curMed` "Current median", `weekLow` "7-day low" and `weekMed` "7-day median". Check `shared/README.md` for the Dropdown signature.
- The commands:
  - `/av` (also `/auctionvalue`) opens the options with `ns.Options:Open()`.
  - `/av scan` calls `ns.Scanner:Start()` and does nothing if the auction house isn't open.
- The README follows the style of `global-inventory/README.md`. It covers:
  - What is recorded and when.
  - The definitions of the values: low, weighted median and 75th percentile; the 7-day average; and `none listed`.
  - The verdict rule and the 5% cut.
  - The crafting panel and its price source.
  - The scan cooldown (assumed to be 15 minutes).
  - Commands, install and tests.

- [ ] Step 1: Implement.
- [ ] Step 2: Both suites pass. The harness checks that every option key has a default of the matching type.
- [ ] Step 3: Commit with the message `AuctionValue: options, commands and README`.
