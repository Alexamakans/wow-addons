# Disenchant tab Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A **Disenchant** tab in the auction house that lists disenchantable items by profit, shows the selected item's live auctions, and buys the cheapest profitable one per click.

**Architecture:** AuctionValue gains `AuctionValueAPI.CurrentKeys()`. DisenchantValue gains pure logic (`Skill.lua`, `Profit.lua`, tested offline) and one UI file (`AHTab.lua`) that never writes Blizzard auction house state: it overlays its own frame and draws tab looks itself.

**Tech Stack:** Lua 5.1 (WoW Forever client, interface 16001), luajit for offline tests.

**Spec:** `docs/superpowers/specs/2026-12-19-disenchant-ah-tab-design.md`

## Global Constraints

- WoW Forever only (interface `16001`). Read `docs/forever-notes.md` before any game API; no third-party libraries.
- `shared/Common.lua` is the only copy edited (not needed here); use its helpers: `ns.On`, `ns.OnLoaded`, `ns.ItemName`, `ns.MoneyText`, `ns.GainText`, `ns.Ago`, `ns.ScrollList`, `ns.Price.Sell`, `ns.Options`.
- Never write to `AuctionHouseFrame` fields, its `Tabs` table or `numTabs`; never call `AuctionHouseFrame:SetDisplayMode`, `PanelTemplates_SetTab` or `PanelTemplates_SetNumTabs` on it.
- No chat output for results. No confirmation popup on Buy cheapest.
- Only rows with profit above 0 are listed.
- Without `AuctionValueAPI.CurrentKeys` the tab is not created; DisenchantValue's `.toc` gets `## OptionalDeps: AuctionValue`.
- Commit straight to `main`. Done means: `luajit shared/tests/run.lua`, `(cd disenchant-value && luajit tests/run.lua)`, `(cd auction-value && luajit tests/run.lua)`, `scripts/sync-shared.sh --check` all pass, and `CHANGELOG.md` `## Unreleased` has the entries.

## Review Focus

1. A character without Enchanting, or before professions load (`GetProfessions` returning nothing): an empty list with the "doesn't know Enchanting" text, never an error. Test in Task 2.
2. A suffixed price key (`"15215:588"`): grouped as its item ID for the bracket and value, kept as its own row with its own cost. Test in Task 3.
3. An item with no material prices (value nil) or a partial value: nil never listed; partial is listed with `partial = true`. Test in Task 3.
4. Live auctions that are your own, have no buyout, or are a stack (`quantity` > 1): own and no-buyout skipped, profit per item times quantity compared with the buyout. Test in Task 3.
5. Buying the last profitable auction of the last row: no next row, the button disables instead of erroring. Test in Task 3 (`ns.NextRow` returns nil).

---

### Task 1: AuctionValueAPI.CurrentKeys

**Files:**
- Modify: `auction-value/AuctionValue/Scanner.lua` (add `Scanner.OpenGroup`)
- Modify: `auction-value/AuctionValue/API.lua` (add `CurrentKeys` to the global table)
- Modify: `auction-value/DEVELOPMENT.md` (API table row)
- Test: `auction-value/tests/run.lua`

**Interfaces:**
- Consumes: `ns.db:Keys(group)` (existing, `DB.lua`), `ns.MarketGroup`, `ns.NeutralGroup`.
- Produces: `AuctionValueAPI.CurrentKeys() -> keys: string[] | nil, neutral: boolean`. The open auction house's group (`Scanner.OpenGroup()`, the `ahGroup` local set on `AUCTION_HOUSE_SHOW`), else `ns.Group()`. Only keys whose `ns.db:Current(group, key)` is a table (not `"none"`, not nil). `neutral` is true when the group is `ns.NeutralGroup()`. nil when there is no group.

- [ ] **Step 1: Write the failing test** `api: current keys skip items the scan missed` in `auction-value/tests/run.lua`, set up like `api: price by item id or key...` (`ns.Group = function() return "g" end`, `ns.Scanner = { OpenGroup = function() return nil end }` or load Scanner if it loads cleanly). Record a scan with `"7"` and `"9:5"`, then a later full scan with only `"9:5"`: assert `CurrentKeys()` returns exactly `{"9:5"}` (sort before comparing) and `neutral == false`. Then set `OpenGroup` to return `ns.NeutralGroup()` (stub `ns.MyRealmID = function() return 1 end`), record a scan of `"3"` in that group, and assert keys `{"3"}`, `neutral == true`.
- [ ] **Step 2:** Run `(cd auction-value && luajit tests/run.lua)`. Expected: the new test FAILs (`CurrentKeys` nil).
- [ ] **Step 3:** Add `function Scanner.OpenGroup() return ahGroup end` in `Scanner.lua`, and `CurrentKeys` in `API.lua` reading `ns.Scanner and ns.Scanner.OpenGroup()`.
- [ ] **Step 4:** Run the AuctionValue tests and `luajit shared/tests/run.lua`. Expected: all pass.
- [ ] **Step 5:** Add the row to the API table in `auction-value/DEVELOPMENT.md`: "`CurrentKeys()` | The keys (suffixed ones included) the latest data lists for the open auction house, or your faction's when it's closed, and whether that is the neutral one. Leaves out items the latest scan missed". Commit `AuctionValue: AuctionValueAPI.CurrentKeys`.

### Task 2: Skill requirements

**Files:**
- Create: `disenchant-value/DisenchantValue/Skill.lua` (after `Data.lua` in the `.toc`)
- Modify: `disenchant-value/DisenchantValue/DisenchantValue.toc`
- Test: `disenchant-value/tests/run.lua` (load `"Skill"` in the shared `load` call)

**Interfaces:**
- Produces: `ns.SkillFor(bracketID) -> number|nil` (nil for an unknown bracket); `ns.EnchantingRank() -> number|nil` (nil without Enchanting or before professions load; skill line `ns.ENCHANTING = 333`, via `GetProfessions()` / `GetProfessionInfo(i)` 3rd return rank, 7th skill line, as `profession-plan/ProfessionPlan/Knowledge.lua` `Knowledge.Skill`); `ns.CanDisenchant(bracketID, rank) -> boolean` (false when either is nil).
- Values: the spec's table, keyed by bracket `minLevel` band and quality. Item level bands by `minLevel`: `<= 20` -> 1 (rare 25), `21` -> 25, `26` -> 50, `31` -> 75, `36` -> 100, `41` -> 125, `46` -> 150, `51` -> 175, `56` -> 200, `>= 61` -> 225. Epics use the uncommon column (the epic bracket starting at 40 counts as the 36 band: 100). Note on top of the file: source Warcraft Wiki, unverified on Forever.

- [ ] **Step 1: Write failing tests**: `skill: thresholds by bracket`: for every `ns.DE_BRACKETS` entry `SkillFor` is non-nil; bracket 4 (armor uncommon 5-15) -> 1; bracket 338 (weapon rare 5-15) -> 25; bracket 9 (armor rare 21-25) -> 25; bracket 44 (armor rare 56-60) -> 200; bracket 50 (armor rare 61-99) -> 225; bracket 38 (armor epic 40-45) -> 100; bracket 48 (armor epic 56-60) -> 200; `SkillFor(99999)` nil. `skill: can disenchant`: `CanDisenchant(44, 199)` false, `(44, 200)` true, `(44, nil)` false. `skill: enchanting rank`: stub `GetProfessions = function() return 1, 2 end`, `GetProfessionInfo` returning line 164 for 1 and rank 210 / line 333 for 2: `EnchantingRank() == 210`; stub `GetProfessions` returning nothing: nil.
- [ ] **Step 2:** Run `(cd disenchant-value && luajit tests/run.lua)`. Expected: FAIL (`SkillFor` nil).
- [ ] **Step 3:** Implement in `Skill.lua`; add it to the `.toc` after `Data.lua`.
- [ ] **Step 4:** Run the DisenchantValue tests and `luajit shared/tests/run.lua`. Expected: all pass.
- [ ] **Step 5:** Commit `DisenchantValue: disenchant skill thresholds`.

### Task 3: Profit rows and live auctions (pure)

**Files:**
- Create: `disenchant-value/DisenchantValue/Profit.lua` (after `Skill.lua`)
- Modify: `.toc`
- Test: `disenchant-value/tests/run.lua`

**Interfaces:**
- Consumes: `ns.BracketOf`, `ns.Outcomes`, `ns.ExpectedValue`, `ns.LearnMin`, `ns.CanDisenchant` (Task 2).
- Produces:
  - `ns.ValueOf(bracketID, priceOf) -> value|nil, partial` (Outcomes with `DisenchantValueDB and DisenchantValueDB.learned` and `ns.LearnMin()`, then ExpectedValue). `Tooltip.lua` switches to it.
  - `ns.ProfitRows(keys, costOf, valueOf, rank, showAll) -> rows`. `keys` string list; `costOf(key) -> copper|nil` (the caller applies live overrides); `valueOf(bracketID) -> value|nil, partial` (caller memoises per bracket). Row: `{ key, itemID, bracket, cost, value, partial, profit }`. Skips keys whose item ID (`tonumber(key:match("^%d+"))`) has no bracket, no cost, nil value, profit `<= 0`, or (unless `showAll`) `not ns.CanDisenchant(bracket, rank)`. Sorted by profit descending, then item ID, then key.
  - `ns.LiveAuctions(results, value) -> list`. `results` are `GetItemSearchResultInfo` tables; keeps those with `buyoutAmount > 0` and not `containsOwnerItem`; entry `{ auctionID, buyout, quantity, link, timeLeft, profit = value * quantity - buyout }`; sorted by buyout per item ascending, then auctionID.
  - `ns.CheapestProfitable(list) -> entry|nil`: the first with `profit > 0`.
  - `ns.NextRow(rows, key) -> row|nil`: the row after the one with `key`; nil at the end or if `key` isn't listed (then the caller takes `rows[1]`).

- [ ] **Step 1: Write failing tests** (`profit: ...`): with a fake bracket `ns.DE_ITEMS[900001] = 4` and keys `{"900001", "900001:7", "12345"}` (12345 not in `DE_ITEMS`): costs 100 / 50, value 120 -> rows `900001:7` (profit 70) then `900001` (20); cost 200 drops the row; `valueOf` returning nil drops it; partial is carried through; `showAll=false, rank=nil` gives `{}`; `showAll=true, rank=nil` gives both. `LiveAuctions`: own auction skipped, no-buyout skipped, quantity 2 buyout 150 with value 100 has profit 50 and sorts after a single at 60; `CheapestProfitable` skips a profit-0 entry. `NextRow`: middle -> next, last -> nil, unknown -> nil.
- [ ] **Step 2:** Run the DisenchantValue tests. Expected: FAIL.
- [ ] **Step 3:** Implement `Profit.lua`; point `Tooltip.lua`'s value at `ns.ValueOf(bracket, priceOf)`.
- [ ] **Step 4:** Run the DisenchantValue tests and `luajit shared/tests/run.lua`. Expected: all pass.
- [ ] **Step 5:** Commit `DisenchantValue: profit rows and live auction logic`.

### Task 4: The Disenchant tab

**Files:**
- Create: `disenchant-value/DisenchantValue/AHTab.lua` (last in the `.toc`)
- Modify: `.toc` (`## OptionalDeps: AuctionValue`), `Core.lua` (`deShowAll = false` in `ns.DEFAULTS`), `Options.lua` (Checkbox `deShowAll`, "Disenchant tab: show all", tooltip "List items your Enchanting skill is too low for too, at the auction house's Disenchant tab."), `README.txt`, `disenchant-value/DEVELOPMENT.md`, `CHANGELOG.md`

**Interfaces:**
- Consumes: `AuctionValueAPI.CurrentKeys`, `.Price(key, "curLow", neutral)`, `.LastScan(neutral)`, `.OnChange`, `.KeyFromLink`; `ns.ProfitRows`, `ns.ValueOf`, `ns.LiveAuctions`, `ns.CheapestProfitable`, `ns.NextRow`, `ns.EnchantingRank`.

Behaviour is the spec's "The tab", "The list", "Live auctions", "Buy cheapest" and "Learned values and the scan" sections; decisions not spelled out there:

- Build once: on `ADDON_LOADED` `"Blizzard_AuctionHouseUI"`, or at file load if `AuctionHouseFrame` exists; only if `AuctionValueAPI and AuctionValueAPI.CurrentKeys`.
- Tab: `CreateFrame("Button", "DisenchantValueAHTab", AuctionHouseFrame, "AuctionHouseFrameTabTemplate")`, text "Disenchant", `SetPoint("LEFT", AuctionHouseFrame.AuctionsTab, "RIGHT", -15, 0)`, `PanelTemplates_DeselectTab(tab)` initially. Its `OnClick`: `PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)`, show the content frame, `PanelTemplates_SelectTab(tab)`, `PanelTemplates_DeselectTab` on Buy/Sell/Auctions tabs.
- Leaving: `HookScript("OnClick")` on the three Blizzard tabs and `hooksecurefunc(AuctionHouseFrame, "SetDisplayMode")`: if shown, hide the content frame, `PanelTemplates_DeselectTab(tab)`, `PanelTemplates_SelectTab` on Blizzard's tab for its current mode (`AuctionHouseFrame:GetDisplayMode()` is Buy-like -> BuyTab, Sell-like -> SellTab, Auctions -> AuctionsTab: compare with `AuctionHouseFrameDisplayMode.*`, reading only). Hide on `AUCTION_HOUSE_CLOSED`.
- Content frame: child of `AuctionHouseFrame`, `SetPoint("TOPLEFT", 4, -60)` / `SetPoint("BOTTOMRIGHT", -4, 28)` (adjust in game), `SetFrameLevel(AuctionHouseFrame:GetFrameLevel() + 20)`, opaque background (`SetColorTexture(0.05, 0.05, 0.05, 1)`), `EnableMouse(true)`. Top 60%: profit list (`ns.ScrollList`, columns Item / Cost / Value / Profit; partial value shows `+`). Bottom: live auctions (`ns.ScrollList`, columns Price / Time left / Profit, unprofitable greyed), then Buy cheapest (`UIPanelButtonTemplate`), the Show all checkbox (`UICheckButtonTemplate`, bound to `ns.settings.deShowAll`), and the footer text.
- Footer/empty texts, exactly: `"%d items, scan %s"` (`ns.Ago(now - LastScan, true)`); `"No scan yet. Scan with AuctionValue's Scan button."`; `"Your character doesn't know Enchanting. Tick Show all to list everything."` (when `EnchantingRank()` is nil and not show all); `"Searching..."`.
- Live costs: a session table `live[key] = copper|false` (false: nothing profitable or nothing listed), cleared when `LastScan` changes; `costOf(key)` returns `live[key]` if set (false -> nil), else `Price(key, "curLow", neutral)`. A search result sets `live[key]` to the cheapest buyout per item among the shown auctions (whole list, not only profitable), false when none.
- Search: `C_AuctionHouse.MakeItemKey(itemID)`; if `C_AuctionHouse.GetItemKeyInfo(key)` is nil, wait for `ITEM_KEY_ITEM_INFO_RECEIVED` with that item ID. `C_AuctionHouse.SendSearchQuery(itemKey, { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }, true)`. Results on `ITEM_SEARCH_RESULTS_UPDATED`/`_ADDED` whose `itemKey.itemID` matches; read with `GetNumItemSearchResults`/`GetItemSearchResultInfo`; for a suffixed row keep results whose `AuctionValueAPI.KeyFromLink(r.itemLink)` equals the row key. A searching flag clears on results or after 5 s.
- Buy cheapest: label `"Buy " .. ns.MoneyText(buyout) .. "  " .. ns.GainText(profit)`, or `"Buy cheapest"` when disabled. Enabled only with a cheapest profitable auction, `GetMoney() >= buyout`, no pending purchase, no search in flight. `OnClick`: `C_AuctionHouse.PlaceBid(auctionID, buyout)`, pending = true. Pending clears on `AUCTION_HOUSE_PURCHASE_COMPLETED`, `AUCTION_HOUSE_SHOW_ERROR` or after 5 s; then search the item again. When a search shows no profitable auction, select `ns.NextRow(rows, key)` and search it (none: leave the button disabled).
- Redraw the list on `AuctionValueAPI.OnChange`, `SKILL_LINES_CHANGED`, the tick, and showing the content frame. Row hover: `GameTooltip:SetHyperlink("item:" .. itemID)` (list) or the auction's `itemLink`.

- [ ] **Step 1:** Write `AHTab.lua` and the `.toc`, `Core.lua` and `Options.lua` changes; guard every Blizzard global so the stub client loads it.
- [ ] **Step 2:** Run `luajit shared/tests/run.lua`, `(cd disenchant-value && luajit tests/run.lua)`, `(cd auction-value && luajit tests/run.lua)`, `scripts/sync-shared.sh --check`. Expected: all pass.
- [ ] **Step 3:** Docs. `README.txt` (78 columns, plain text): a "AT THE AUCTION HOUSE" section (tab, Show all, Buy cheapest buys one auction per click and moves to the next item; prices from AuctionValue's last scan; purchases arrive by mail) and the new option. `DEVELOPMENT.md`: new APIs (`SendSearchQuery`, `GetItemSearchResultInfo`, `PlaceBid`, `PanelTemplates_SelectTab`/`DeselectTab`, `GetProfessions`/`GetProfessionInfo`), behaviour, and untested items 8 to 12 (the spec's "Needs checking in game" list). `CHANGELOG.md` `## Unreleased`: a **DisenchantValue** entry for players (the tab, the skill filter and Show all, Buy cheapest) and an **AuctionValue** line ("other addons can list the items in the last scan").
- [ ] **Step 4:** Commit `DisenchantValue: Disenchant tab at the auction house`.
