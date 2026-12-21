# Farming QoL Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A gold-per-hour bar in LootTracker, a new SellAndRepair addon, and the disenchant button moved from ItemTags to DisenchantValue.

**Architecture:** ItemTags exposes a read-only global `ItemTagsAPI`; a shared helper turns a "which tag" setting into a tag ID through it. DisenchantValue (disenchant button) and SellAndRepair (sell tag) both use that helper. LootTracker feeds a third store, saved, from its existing loot hooks, and a pure clock times the session.

**Tech Stack:** Lua 5.1 (WoW Forever, interface 16001), luajit for offline tests, no libraries.

**Spec:** `docs/superpowers/specs/2026-12-21-farming-qol-design.md`

## Global Constraints

- WoW Forever only: `## Interface: 16001`; APIs only as listed in the spec's Constraints or already used in the repo.
- No third-party libraries. `shared/Common.lua` is the only copy edited; run `scripts/sync-shared.sh` after, and document new helpers in `shared/README.md`.
- No chat output for results; chat only for brief errors.
- Windows via `ns.NewWindow` with `save`; options via `ns.Options`; money via `ns.MoneyText`; item names via `ns.ItemName`.
- `README.txt` plain text for players, lines at most 78 columns. `DEVELOPMENT.md` next to the addon folder.
- Changelog entries under `## Unreleased`, written for players, sorted by **AddonName** prefix.
- Commit straight to `main`, ending messages with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Done means: `luajit shared/tests/run.lua`, `(cd <addon-dir> && luajit tests/run.lua)` for each touched addon, `scripts/sync-shared.sh --check` all pass.

## Review Focus

- ItemTags not installed: DisenchantValue's button and SellAndRepair must load and work (greys only, button inert) without errors. Test in Tasks 2 and 3.
- A tag picked in a setting is later deleted: fall back to the tag named "DE" / "Vendor". Test in Task 1.
- The bag changes while selling (item moved, stack split, player picks it up): the sale skips that slot rather than selling whatever is there now. Test in Task 4 (`Sell.StillThere`).
- An item with no vendor price (`hasNoValue`, or price 0/unknown) never shows in the junk list or the total. Test in Task 3.
- Bar clock across `/reload`: time while logged out isn't counted, paused stays paused, and the clock doesn't start until the first loot after Reset. Test in Task 5.

---

### Task 1: ItemTagsAPI and the shared tag-setting helper

**Files:**
- Create: `item-tags/ItemTags/API.lua` (in the `.toc` after `Tags.lua`)
- Modify: `shared/Common.lua`, `shared/README.md`, `shared/tests/run.lua`
- Test: `item-tags/tests/run.lua`

**Interfaces:**
- Produces (global, ItemTags): `ItemTagsAPI.Tags() -> { {id, name, color}, ... }` (copies, list order); `ItemTagsAPI.ItemTag(itemID) -> {id, name, color} | nil`; `ItemTagsAPI.FindTag(name) -> {id, name, color} | nil` (case-insensitive); `ItemTagsAPI.OnChange(fn)`. All return empty/nil before ItemTags' data has loaded.
- Produces (shared): `ns.TagSetting = { AUTO = 0, NONE = -1 }`; `ns.TagSetting.Resolve(value, defaultName) -> tagID | nil` (NONE -> nil; an existing chosen ID -> it; else the tag named `defaultName`, else nil; nil without `ItemTagsAPI`); `ns.TagSetting.Choices(defaultName) -> list of {value, label}` for `Options:Dropdown`: `{AUTO, 'Automatic (a tag named "<defaultName>")'}`, every tag `{id, name}`, `{NONE, "None"}`; `ns.TagSetting.ItemTagID(itemID) -> tagID | nil`; `ns.TagSetting.Available() -> bool`.

- [ ] **Step 1: Write failing tests** in `item-tags/tests/run.lua` loading `API`: `ItemTagsAPI.Tags()` lists Crafting, Vendor, AH; changing a returned table doesn't change `Tags:List()`; `FindTag("vendor").name == "Vendor"`; `ItemTag(itemID)` after `Tags:SetItemTag` returns that tag and nil for untagged; `OnChange` callback fires on `Tags:Add`.
- [ ] **Step 2: Write failing tests** in `shared/tests/run.lua` with a fake `ItemTagsAPI` (tags `{1,"Vendor"}`, `{5,"de"}`): `Resolve(0,"DE") == 5`; `Resolve(1,"DE") == 1`; `Resolve(9,"DE") == 5` (deleted choice falls back); `Resolve(-1,"DE") == nil`; with `ItemTagsAPI = nil`, `Resolve(0,"DE") == nil` and `Available() == false`; `Choices("Vendor")` first label `'Automatic (a tag named "Vendor")'`, last `{ -1, "None" }`, length 4.
- [ ] **Step 3: Run both** (`cd item-tags && luajit tests/run.lua`; `luajit shared/tests/run.lua`). Expected: the new tests FAIL.
- [ ] **Step 4: Implement** `API.lua` over `ns.Tags` (`List`, `ItemTag`, `OnChange`), and `ns.TagSetting` in `shared/Common.lua`; document it in `shared/README.md`; `scripts/sync-shared.sh`.
- [ ] **Step 5: Run both again and `scripts/sync-shared.sh --check`.** Expected: PASS.
- [ ] **Step 6: Commit** `ItemTags: ItemTagsAPI for other addons to read tags`.

### Task 2: Move the disenchant button to DisenchantValue

**Files:**
- Create: `disenchant-value/DisenchantValue/Disenchant.lua` (from `item-tags/ItemTags/Disenchant.lua`), `disenchant-value/DisenchantValue/Bindings.xml`
- Delete: `item-tags/ItemTags/Disenchant.lua`, `item-tags/ItemTags/Bindings.xml`
- Modify: `item-tags/ItemTags/{ItemTags.toc,Core.lua,Options.lua,README.txt}`, `item-tags/DEVELOPMENT.md`, `disenchant-value/DisenchantValue/{DisenchantValue.toc,Core.lua,Options.lua,README.txt}`, `disenchant-value/DEVELOPMENT.md`, `docs/forever-notes.md` (the line pointing at `item-tags/ItemTags/Disenchant.lua`), `CHANGELOG.md`
- Test: move the four disenchant tests from `item-tags/tests/run.lua` to `disenchant-value/tests/run.lua`

**Interfaces:**
- Consumes: `ns.TagSetting.Resolve(value, "DE")`, `ns.TagSetting.ItemTagID(itemID)`, `ns.TagSetting.Choices("DE")`, `ItemTagsAPI.OnChange`.
- Produces: secure button global `DisenchantValueNext`; `ns.Disenchant.FindTarget(tagID) -> bag, slot | nil`, `ns.Disenchant.Update()`, `ns.Disenchant.TagID()`; setting `disenchantTag = 0` in DisenchantValue's `ns.DEFAULTS`; binding `CLICK DisenchantValueNext:LeftButton`, header `DISENCHANTVALUE` ("DisenchantValue"), label "Disenchant next tagged item".

- [ ] **Step 1: Move the tests** into `disenchant-value/tests/run.lua`, using a fake `ItemTagsAPI` instead of `ns.Tags`, button name `DisenchantValueNext`. Add: with no `ItemTagsAPI` the button has no `type` after `Update()`; settings takeover: `ItemTagsSettings = { disenchantTag = 7 }` and no saved DisenchantValue choice -> `ns.settings.disenchantTag == 7` after load; a saved DisenchantValue choice is kept.
- [ ] **Step 2: Run** `cd disenchant-value && luajit tests/run.lua`. Expected: new tests FAIL.
- [ ] **Step 3: Move the code.** `Disenchant.lua` keeps its logic; tags through `ns.TagSetting`; `ItemTagsAPI.OnChange(ns.Disenchant.Update)` registered in `ns.OnLoaded` when available. Takeover in an `ns.OnLoaded` in `Core.lua`: when `DisenchantValueSettings` had no `disenchantTag` before defaults filled it (check the raw saved table before `OnLoaded` fills defaults, or keep a `disenchantTagTaken` flag) and `ItemTagsSettings.disenchantTag` is a number, copy it. `.toc`: `## OptionalDeps: AuctionValue, ItemTags`, `Disenchant.lua` after `Core.lua`. Options: a "Disenchant tag" dropdown with `ns.TagSetting.Choices("DE")`, tooltip naming `/click DisenchantValueNext`; tooltip says it needs ItemTags when `not ns.TagSetting.Available()`.
- [ ] **Step 4: Remove from ItemTags**: file, `Bindings.xml`, `disenchantTag` default, the dropdown, README section, DEVELOPMENT lines; move them to DisenchantValue's README/DEVELOPMENT (macro `/click DisenchantValueNext`).
- [ ] **Step 5: Changelog**: replace the Unreleased **ItemTags** disenchant entry with a **DisenchantValue** one (same text, new macro name, "a tag named DE in ItemTags", option under DisenchantValue); keep alphabetical order.
- [ ] **Step 6: Run** `luajit shared/tests/run.lua`, both addons' tests, `scripts/sync-shared.sh --check`. Expected: PASS.
- [ ] **Step 7: Commit** `DisenchantValue: the disenchant button moves here from ItemTags`.

### Task 3: SellAndRepair: addon skeleton and junk picking

**Files:**
- Create: `sell-and-repair/SellAndRepair/{SellAndRepair.toc,Common.lua (sync),Core.lua,Junk.lua,README.txt}`, `sell-and-repair/DEVELOPMENT.md`, `sell-and-repair/tests/run.lua`
- Modify: `scripts/sync-shared.sh` only if it lists addons by hand (check)

**Interfaces:**
- Consumes: `ns.TagSetting.Resolve(value, "Vendor")`, `ns.TagSetting.ItemTagID`, `ns.Price.VendorSell(itemID)`.
- Produces: `ns.DEFAULTS = { autoSell = false, autoRepair = true, sellTag = 0 }`; `ns.Junk.Pick(slots, sellTagID, tagOf, locks) -> list, total` where `slots` is a list of `{ bag, slot, itemID, quality, count, price, locked, noValue }` (`price` per item or nil), `tagOf(itemID) -> tagID|nil`, `locks` = ItemLock's `{[itemID]=true}` or `{}`; `list` holds the picked slot tables with `value = price * count`, sorted by value descending then bag, slot; `total` copper. `ns.Junk.Scan() -> slots` reads bags 0 to 4 with `C_Container.GetContainerItemInfo` (`stackCount`, `quality`, `isLocked`, `hasNoValue`, skipping secret values like ItemTags does) and `ns.Price.VendorSell`. `ns.Junk.Current() -> list, total` = Pick(Scan(), Resolve(settings.sellTag,"Vendor"), ItemTagID, ItemLockItems or {}).

- [ ] **Step 1: Write failing tests** for `Junk.Pick`: a grey with price picked; a white untagged not picked; a white with the sell tag picked; an ItemLock'd grey not picked; client-locked not picked; `noValue` or `price` nil/0 not picked; `sellTagID` nil sells greys only; order by value then bag/slot; `total` sums `price*count`.
- [ ] **Step 2: Run** `cd sell-and-repair && luajit tests/run.lua`. Expected: FAIL.
- [ ] **Step 3: Implement** `.toc` (`## Interface: 16001`, `## Title: SellAndRepair`, `## Notes: A Sell junk button at merchants for greys and Vendor-tagged items, and automatic repairs.`, `## OptionalDeps: ItemTags, ItemLock`, `## SavedVariables: SellAndRepairSettings`, files Common, Core, Junk), `Core.lua`, `Junk.lua`; `scripts/sync-shared.sh`.
- [ ] **Step 4: Run** the addon's tests and `luajit shared/tests/run.lua`. Expected: PASS.
- [ ] **Step 5: Commit** `SellAndRepair: new addon, picking what to sell`.

### Task 4: SellAndRepair: merchant button, selling, repairing, options

**Files:**
- Create: `sell-and-repair/SellAndRepair/{Sell.lua,Merchant.lua,Options.lua}` (add to `.toc` in that order after Junk)
- Modify: `sell-and-repair/SellAndRepair/README.txt`, `sell-and-repair/DEVELOPMENT.md`, `sell-and-repair/tests/run.lua`, `CHANGELOG.md`
- Install: symlink `sell-and-repair/SellAndRepair` into `~/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/` (sandbox off)

**Interfaces:**
- Consumes: `ns.Junk.Current()`, `ns.TagSetting.Choices("Vendor")`, `ns.TagSetting.Available()`.
- Produces: `ns.Sell.StillThere(entry, info) -> bool` (pure: `info` is a fresh `GetContainerItemInfo` result; true only when it has the same `itemID` and `stackCount` and isn't locked); `ns.Sell.Start(list, onDone(soldCount, copper))`, `ns.Sell.Stop()`, `ns.Sell.Busy() -> bool`; `ns.Repair.Run() -> cost | nil, reason` where reason is `"cant"`/`"none"`/`"money"`.

- [ ] **Step 1: Write failing tests** for `Sell.StillThere`: same item and count -> true; nil info, other itemID, other count, or `isLocked` -> false.
- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement `Sell.lua`**: sells one entry every 0.2 s with `C_Timer.NewTicker`, re-reading the slot and skipping it unless `StillThere`; adds `price*count` of what it sold; stops on `MERCHANT_CLOSED` or when done, then `onDone`. Repair: `CanMerchantRepair()`, `GetRepairAllCost()` (`cost, canRepair`), `GetMoney()`, then `RepairAllItems()` with no argument (never guild money).
- [ ] **Step 4: Implement `Merchant.lua`**: a button `SellAndRepairButton` parented to `MerchantFrame`, created on the first `MERCHANT_SHOW` (MerchantFrame exists by then), placed near the repair buttons without covering Blizzard's (inspect both `Vanilla` and `Mainline` `MerchantFrame.xml` in the UI source for a free spot). Label `Sell junk (N): <money>` or disabled `No junk`; refresh on `MERCHANT_SHOW`, `BAG_UPDATE_DELAYED`, tag changes. Tooltip: each item (`ns.ItemName`, fallback `"item <id>"`) with `xN` and value. A result `FontString` below it: `Sold 14 items for <money>`, `Repaired for <money>`, `Couldn't afford repairs (<money>)`, joined with two spaces; cleared on `MERCHANT_SHOW`. On `MERCHANT_SHOW`: repair when `autoRepair`, then sell when `autoSell`. The button is hidden on the buyback tab if Blizzard's layout changes there (builder checks `MerchantFrame.selectedTab`).
- [ ] **Step 5: Implement `Options.lua`**: Checkbox `autoSell` "Sell automatically", tooltip warning that the merchant buys back only your last 12 sales; Checkbox `autoRepair` "Repair automatically"; Dropdown `sellTag` "Sell tag" with `ns.TagSetting.Choices("Vendor")` (tooltip says it needs ItemTags when unavailable).
- [ ] **Step 6: README.txt** (what's sold, the button, the options, ItemLock and ItemTags optional), **DEVELOPMENT.md** (install, tests, APIs, untested in game: selling from a click and from `MERCHANT_SHOW`, `RepairAllItems` from `MERCHANT_SHOW`, button placement), **CHANGELOG** `**SellAndRepair**` entry, **symlink**.
- [ ] **Step 7: Run** all three done-means commands. Expected: PASS.
- [ ] **Step 8: Commit** `SellAndRepair: Sell junk button and automatic repairs`.

### Task 5: LootTracker: session clock and bar store

**Files:**
- Create: `loot-tracker/LootTracker/Clock.lua` (`.toc` after `Store.lua`)
- Modify: `loot-tracker/LootTracker/{Core.lua,Loot.lua}`, `loot-tracker/tests/run.lua`

**Interfaces:**
- Produces: `ns.Clock.New(saved) -> clock` over saved `{ seconds = 0, paused = false, started = false }` (fills missing keys); `clock:Start(now)` (no-op when paused or started); `clock:Tick(now)` adds `now - last` to `seconds` while started and not paused (first Tick after `New` only sets `last`, so logged-out time isn't counted); `clock:Pause(now)`, `clock:Resume(now)`, `clock:Reset()` (seconds 0, started false, paused false); `clock:Seconds(now) -> number`; `clock:Counting() -> bool` (not paused). `ns.Clock.Rate(copper, seconds) -> copper per hour | nil` (nil under 60 s). `now` is `GetTime()`.
- Produces: `ns.bar = { store = Store, clock = clock }` from `LootTrackerDB.bar = { store = {}, clock = {} }` in `Core.lua`'s `OnLoaded`; `ns.BarReset()` empties the store (`LootTrackerDB.bar.store = {}`, new `Store.New`) and resets the clock; `ns.LiveStores() -> { ns.store, ns.session[, ns.bar.store] }` (bar store only while `ns.bar.clock:Counting()`).

- [ ] **Step 1: Write failing tests**: Tick before Start adds nothing; Start at 100, Tick at 160 -> 60; Pause at 160, Tick at 200 -> 60; Resume at 200, Tick at 230 -> 90; a new clock from the same saved table, Tick at 5000 then 5010 -> 100 (logged-out gap skipped); Reset -> 0 and Start works again; Start while paused does nothing; `Rate(1000, 30) == nil`, `Rate(1000, 3600) == 1000`, `Rate(500, 1800) == 1000`.
- [ ] **Step 2: Run** `cd loot-tracker && luajit tests/run.lua`. Expected: FAIL.
- [ ] **Step 3: Implement** `Clock.lua`, the `Core.lua` saved bar, `ns.LiveStores`; in `Loot.lua` replace the three `{ ns.store, ns.session }` loops with `ns.LiveStores()`, and in `record` call `ns.bar.clock:Start(GetTime())` before recording.
- [ ] **Step 4: Run** tests and `luajit shared/tests/run.lua`. Expected: PASS.
- [ ] **Step 5: Commit** `LootTracker: a session clock and store for the gold per hour bar`.

### Task 6: LootTracker: the gold-per-hour bar

**Files:**
- Create: `loot-tracker/LootTracker/Bar.lua` (`.toc` after `Window.lua`)
- Modify: `loot-tracker/LootTracker/{Core.lua,Window.lua,Options.lua,Commands.lua,Loot.lua,README.txt}`, `loot-tracker/DEVELOPMENT.md`, `loot-tracker/tests/run.lua`, `CHANGELOG.md`

**Interfaces:**
- Consumes: `ns.bar`, `ns.BarReset`, `ns.Clock.Rate`, `ns.ItemFilter.Apply`, `ns.Store.Value(s, valueOf, true)`, `ns.Value`.
- Produces: `ns.Window.ItemInfo(itemKey)` (the window's existing `itemInfo`, exported); `ns.Bar.Value(sources, valueOf) -> copper` (pure: sum of `Store.Value(s, valueOf, true)`); `ns.Bar.BagColor(free) -> "ff4040" | "ff9900" | nil` (0 red, 1 to 5 orange, more nil); `ns.Bar:Refresh()`, `ns.Bar:Toggle()`; settings `showBar = false`, `barPoint = "CENTER"`, `barX = 0`, `barY = 0`.

- [ ] **Step 1: Write failing tests**: `Bar.Value` counts copper plus only received (`g`) items; `BagColor(0) == "ff4040"`, `BagColor(5) == "ff9900"`, `BagColor(6) == nil`.
- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement `Bar.lua`**: `ns.NewWindow({ title = "Gold per hour", width = ~420, height = ~70, save = "bar" })` with no `name` (Esc doesn't close it); one line `Gold/hour <money or "-">   Session <money>   <42m>   Bags <N> free` (bag count coloured with `BagColor`; free = sum of `C_Container.GetContainerNumFreeSlots(bag)` over bags 0 to 4 where family is 0); buttons Pause/Resume and Reset (Reset asks through `ns.Confirm`). Value: `ItemFilter.Apply(ns.filter, ns.bar.store:Sources(ns.PlayerFullName()), ns.Window.ItemInfo)` then `Bar.Value` with a cached `ns.Value`. Refresh on loot (`Loot.lua` calls `ns.Bar:Refresh()` where it calls the window's), `BAG_UPDATE_DELAYED`, AuctionValue `OnChange`, and every 5 s while shown (`C_Timer.NewTicker`), each refresh calling `clock:Tick(GetTime())`. Also Tick on `PLAYER_LOGOUT` so seconds are saved. Shown on load when `showBar`.
- [ ] **Step 4: Options and command**: Checkbox `showBar` "Show the gold per hour bar" (toggles it); `/lt bar` toggles it and the setting. Update the `/lt` comment and help.
- [ ] **Step 5: README.txt** (a GOLD PER HOUR section: what counts, the clock rule, Pause, Reset, kept across reloads, `/lt bar`), **DEVELOPMENT.md** (untested in game: bar numbers against a real session, bag colours), **CHANGELOG** `**LootTracker**` entry.
- [ ] **Step 6: Run** all three done-means commands. Expected: PASS.
- [ ] **Step 7: Commit** `LootTracker: gold per hour bar`.

### Task 7: Wrap-up

**Files:** `docs/forever-notes.md`, memory files

- [ ] **Step 1:** Run every done-means command once more, plus `(cd item-tags && luajit tests/run.lua)`, `(cd disenchant-value && luajit tests/run.lua)`, `(cd sell-and-repair && luajit tests/run.lua)`, `(cd loot-tracker && luajit tests/run.lua)`. Expected: all pass.
- [ ] **Step 2:** Confirm `CHANGELOG.md` Unreleased has DisenchantValue, LootTracker, SellAndRepair entries in that order, and no ItemTags disenchant entry.
- [ ] **Step 3:** Update memory (ItemTags status: disenchant moved; new SellAndRepair status; LootTracker status: bar).
- [ ] **Step 4:** Tell the user what to check in game (spec's "Needs checking in game") and to change their macro to `/click DisenchantValueNext`.
