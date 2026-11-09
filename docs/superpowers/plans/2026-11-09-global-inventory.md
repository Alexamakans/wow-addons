# GlobalInventory Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A WoW Forever addon that tracks every character's bags, bank, mail, equipped items and gold, and shows it in item tooltips, the profession window (`(+x)`), and a fuzzy-search window.

**Architecture:** Pure-Lua core modules (`Store`, `Search`, `Craft`, `Format`) hold all logic and are covered by offline luajit tests. Thin client-glue modules (`Scanner`, `Mail`, `Tooltip`, `Professions`, `Window`, `Minimap`) read the game and draw UI, calling the core. The store keeps an in-memory item index rebuilt from saved data at load and updated by diffing on every change.

**Tech Stack:** Lua 5.1 (WoW client, interface 16001), luajit for offline tests, Blizzard UI APIs only. No third-party libraries.

**Spec:** `docs/superpowers/specs/2026-11-09-global-inventory-design.md`. Read it before starting any task.

## Global Constraints

- `## Interface: 16001`. Addon folder `global-inventory/GlobalInventory/`, tests in `global-inventory/tests/run.lua` (run from `global-inventory/`: `luajit tests/run.lua`).
- **No third-party libraries.** Common helpers go in `shared/Common.lua`, synced with `scripts/sync-shared.sh`, never edited in an addon's copy.
- **No chat output to display information.** `ns.Print` only for one-line errors.
- Character key = `UnitGUID("player")`. Group key = `<realmID>-<faction>`, where realmID is the number in `Player-<realmID>-<hex>` and faction is `UnitFactionGroup("player")`. Everything shown is limited to the current character's group.
- Items are matched by item ID only.
- Locations are exactly `"bags"`, `"bank"`, `"mail"`, `"equipped"`.
- Bag containers: `0, 1, 2, 3, 4, 5 (ReagentBag), -1 (Keyring)`, skipping any with 0 slots. Bank containers: every ID in `C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)`. `Enum.BagIndex.Bank` does not exist on this client.
- Reagent row `(+x)` = group-owned minus the current character's bags, excluding equipped. Recipe `(+x)` = `min over required slots(floor(slotOwned / qty)) - C_TradeSkillUI.GetCraftableCount(recipeID)`, where slotOwned = sum over the slot's accepted item IDs of the group-owned count excluding equipped. Shown only when x > 0.
- Fuzzy tiers, best first: exact, prefix, word-start, substring, subsequence. Case-insensitive, ties by name.
- Stale age shown when older than 86400 s, as whole days: `(3d)`.
- Slash `/gi` and `/globalinventory`. Saved variables `GlobalInventorySettings, GlobalInventoryData`.
- All client scans run from a batched flush scheduled with `C_Timer.After(0, ...)`, never directly inside `PLAYER_LOGIN`/`ADDON_LOADED` handlers. The shared stub client's `C_Timer.After` is a no-op, so this keeps `shared/tests/run.lua` from executing scans against magic stubs.
- Use `hooksecurefunc` only for Blizzard functions. Never replace a Blizzard function.
- **Tests are minimal (user rule):** test only the core logic correctness depends on: the listed tests and nothing more. No tests for UI drawing, no exhaustive edge-case suites, no tests of trivial getters.
- Code style: follow `trainer-plan/TrainerPlan/` (4-space indent, `local _, ns = ...`, module tables on `ns`, a header comment saying what the file does).

## Review Focus

1. **Item seen before its info is known.** A newly looted item can return a nil `hyperlink` on the first scan. Expected: it's still counted, and its name and icon fill in on a later scan. It never errors or vanishes from search. Test in Task 6 (scan with nil hyperlink).
2. **Mail sent to a character not in the store, or on another realm/faction** (`"Bob-OtherRealm"`, a friend's name). Expected: silently not recorded, no error. Test in Task 7.
3. **A character with no data in some location** (never opened the bank). Expected: no "bank" in the breakdown, no age shown, totals unaffected. Test in Task 3.
4. **Profession rows refreshed repeatedly** (scrolling recycles row frames, the index changes while the window is open). Expected: the suffix never stacks (`(+3) (+3)`). Task 10 makes the suffix code take the base text, never the current text, and tests that.
5. **Recipe with zero required reagents, or a reagent whose `quantityRequired` is 0.** Expected: no `(+x)`, no division by zero. Test in Task 5.

---

### Task 1: Shared `Options:Button`

The "forget character" control needs a button in the options window, and `shared/Common.lua` has no button control.

**Files:**
- Modify: `shared/Common.lua` (Options section)
- Modify: `shared/tests/run.lua` (stub `CreateSettingsButtonInitializer`, plus a test)
- Modify: `shared/README.md` (list `Button` with the other controls)

**Interfaces:**
- Produces: `ns.Options:Button(label, buttonText, onClick, tooltip)` adds a button row to the options layout via `CreateSettingsButtonInitializer(label, buttonText, onClick, tooltip, true)` and `self.layout:AddInitializer(...)`.

- [ ] **Step 1: Write the failing test** in `shared/tests/run.lua`, next to the other options test. Add `CreateSettingsButtonInitializer = function(name, text, click) settings.button = { name = name, text = text, click = click }; return {} end` to the stubs, and give the `RegisterVerticalLayoutCategory` stub's layout an `AddInitializer` that records `settings.initializers = (settings.initializers or 0) + 1`.

```lua
test("options: buttons are added to the layout and call back", function()
    local ns, _, fire, _, settings = common("Demo", {})
    local clicked = 0
    ns.OnLoaded(function()
        ns.Options:Begin()
        ns.Options:Button("Forget", "Forget...", function() clicked = clicked + 1 end, "tip")
        ns.Options:End()
    end)
    fire("ADDON_LOADED", "Demo")
    eq(settings.button.name, "Forget"); eq(settings.button.text, "Forget...")
    eq(settings.initializers, 1)
    settings.button.click()
    eq(clicked, 1)
end)
```

- [ ] **Step 2: Run** `luajit shared/tests/run.lua` from the repo root. Expected: this test FAILs (`Button` is nil). The others pass.
- [ ] **Step 3: Implement** `Options:Button` in `shared/Common.lua`, and document it in the file's Options comment and in `shared/README.md`.
- [ ] **Step 4: Run** `scripts/sync-shared.sh`, then `luajit shared/tests/run.lua`. Expected: all pass, including "every addon embeds the current Common.lua".
- [ ] **Step 5: Commit** `shared/ */*/Common.lua` with message `shared: add Options:Button`.

---

### Task 2: `Store`: characters, locations, item index

**Files:**
- Create: `global-inventory/GlobalInventory/Store.lua`
- Create: `global-inventory/tests/run.lua` (harness in the `trainer-plan/tests/run.lua` style: `test`, `eq`, final `os.exit`)

**Interfaces:**
- Produces (`ns.Store`, pure: no WoW globals touched):
  - `Store.New(data) -> store`. `data` is the saved table and is mutated in place. It initialises `data.version = 1`, `data.chars = {}`, `data.items = {}` when missing, then builds the in-memory index from `data.chars`.
  - `Store.RealmID(guid) -> number|nil` parses `^Player%-(%d+)%-`.
  - `store:UpdateCharacter(guid, { name, realmName, faction, class })` creates or updates the record and sets `realmID` from the GUID.
  - `store:GroupOf(guid) -> "6951-Alliance"|nil`.
  - `store:SetLocation(guid, loc, items, now)`. `items = { [itemID] = count }` replaces that location. It sets `time = now` and updates the index by diffing old against new.
  - `store:AddToLocation(guid, loc, items, now)` adds counts. It sets `time = now` only if the location had no time.
  - `store:SetGold(guid, copper)`, `store:Forget(guid)`.
  - `store:Characters(group) -> { guid, ... }` sorted by name. `store:AllCharacters() -> { guid, ... }` across all groups, sorted by name.
  - `store:Char(guid) -> record` (`name, realmName, realmID, faction, class, gold, loc = { [loc] = { items = {}, time = n } }`).
  - `store:FindByName(name, group) -> guid|nil`. Case-insensitive. `"Name-Realm"` input matches on the part before `-`.
  - `store:Count(itemID, group) -> total, entries`. Entries are `{ guid=, name=, total=, bags=, bank=, mail=, equipped= }` (missing locations nil), only for characters with total > 0.
  - `store:Owned(itemID, group, bagsOf) -> number`: group total excluding `equipped`, and excluding `bags` of the character `bagsOf` when given.
  - `store:ItemIDs(group) -> { itemID, ... }` with total > 0 in the group.
  - `store:SetItemInfo(itemID, { name, quality, icon, link })` ignores nil fields, so it never overwrites known info with nil. `store:ItemInfo(itemID) -> table|nil`.
  - `store:Gold(group) -> total, { { guid=, name=, gold= }, ... }`.
  - `store:OnChange(fn)` registers a listener. Every mutating method calls listeners with no arguments.

- [ ] **Step 1: Write failing tests** in `global-inventory/tests/run.lua`, loading `assert(loadfile("GlobalInventory/Store.lua"))("GlobalInventory", ns)` into a fresh `ns` per test. Use GUIDs `A = "Player-6951-0000000A"` (Alliance), `B = "Player-6951-0000000B"` (Alliance), `H = "Player-6951-0000000C"` (Horde), `X = "Player-7000-0000000D"` (Alliance, other realm).
  - `store: counts per location, scoped to realm + faction`: A bags `{[2589]=4}`, A bank `{[2589]=8}`, B mail `{[2589]=11}`, H bags `{[2589]=50}`, X bags `{[2589]=60}`. `Count(2589, "6951-Alliance")` gives total 23, A's entry `bags=4, bank=8, total=12`, B's entry `mail=11`, and no entries for H or X.
  - `store: SetLocation replaces, and the index survives a reload`: set A bags `{[2589]=4}` then `{[2592]=1}`. 2589 is gone from `Count` and `ItemIDs`. `Store.New(sameData)` gives the same counts.
  - `store: Owned excludes equipped and the given bags`: A bags 4, A equipped 1, B bank 3. `Owned(id, g, A) == 3`, `Owned(id, g) == 7`.
  - `store: FindByName ignores case and realm suffix, stays in the group`: B is named "Bob". `FindByName("bob-SomeRealm", g) == B`. A same-named character in another group is not returned.
- [ ] **Step 2: Run** `luajit tests/run.lua` from `global-inventory/`. Expected: FAIL (Store.lua missing).
- [ ] **Step 3: Implement `Store.lua`.** The index is `index[itemID][guid][loc] = count`, kept in memory only (never saved). Prune empty tables on removal so `ItemIDs` stays exact.
- [ ] **Step 4: Run tests.** Expected: all pass.
- [ ] **Step 5: Commit** `global-inventory/` with message `GlobalInventory: item store and index`.

---

### Task 3: `Format`: breakdowns, ages, tooltip lines

**Files:**
- Create: `global-inventory/GlobalInventory/Format.lua`
- Modify: `global-inventory/tests/run.lua`

**Interfaces:**
- Produces (`ns.Format`, pure):
  - `Format.Age(seconds) -> string|nil`: nil below 86400, else `floor(seconds/86400) .. "d"`.
  - `Format.Breakdown(entry, char, now, sep) -> string`. Locations in the order bags, bank, mail, equipped, as `"bags 4"`. Bank and mail get `" (3d)"` when `Format.Age(now - char.loc[loc].time)` is non-nil. When exactly one location holds the item, the count is omitted (`"mail"`, `"equipped"`, `"bank (3d)"`). Parts are joined by `sep`.
  - `Format.TooltipLines(total, entries, store, currentGuid, now) -> { { left, right }, ... }`. The first line is `{ "Total", total }`. Then one line per entry: left `"  " .. name`, right `count .. "  (" .. Format.Breakdown(entry, char, now, ", ") .. ")"`. The current character comes first, then by total desc, then name. It returns `{}` when total is 0.

- [ ] **Step 1: Write failing tests:**
  - `format: breakdown`: bags 4 + bank 8 (fresh) gives `"bags 4 · bank 8"`. Mail 11 alone gives `"mail"`. Bank time `now - 3*86400` gives `"bags 4 · bank 8 (3d)"`. A character with `loc.bank == nil` has no bank part (Review Focus 3).
- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement `Format.lua`.**
- [ ] **Step 4: Run tests.** Expected: all pass.
- [ ] **Step 5: Commit** with message `GlobalInventory: formatting helpers`.

---

### Task 4: `Search`: fuzzy matching and window rows

**Files:**
- Create: `global-inventory/GlobalInventory/Search.lua`
- Modify: `global-inventory/tests/run.lua`

**Interfaces:**
- Consumes: `store:ItemIDs`, `store:ItemInfo`, `store:Count` (Task 2), `Format.Breakdown` (Task 3).
- Produces (`ns.Search`):
  - `Search.Score(query, name) -> number|nil`. Higher is better, nil means no match. Tiers: exact 5, prefix 4, word-start 3, substring 2, subsequence 1. You choose any within-tier refinement (e.g. tighter subsequence span scores higher), but it must never cross tiers.
  - `Search.Rows(store, group, query, expanded, now) -> rows`. Rows are `{ kind="item", itemID=, name=, quality=, icon=, link=, total=, expanded=bool }`, followed (when `expanded[itemID]`) by `{ kind="char", itemID=, guid=, name=, total=, text=Format.Breakdown(entry, char, now, " · ") }` for each character, current character ordering not applied here (by count desc, then name). An empty or whitespace query lists every item sorted by name. Otherwise only matches, sorted by score desc then name. Items with no known name use `"item:<id>"` as the name and match against that.

- [ ] **Step 1: Write failing tests:**
  - `search: tiers rank exact > prefix > word-start > substring > subsequence`: `Score("linen cloth","Linen Cloth") > Score("linen","Linen Cloth") > Score("cloth","Bolt of Cloth") > Score("olt","Bolt of Cloth") > Score("lncl","Linen Cloth")`, all non-nil. `Score("htolc","Linen Cloth") == nil`.
  - `search: rows sorted by score then name`: items "Linen Cloth", "Linen Bandage", "Cloth Gloves", "Wool Cloth" with query "cloth". "Cloth Gloves" is first, then "Linen Cloth", then "Wool Cloth". "Linen Bandage" is absent.
- [ ] **Step 2: Run tests.** Expected: the new tests FAIL.
- [ ] **Step 3: Implement `Search.lua`.**
- [ ] **Step 4: Run tests.** Expected: all pass.
- [ ] **Step 5: Commit** with message `GlobalInventory: fuzzy search and rows`.

---

### Task 5: `Craft`: `(+x)` math

**Files:**
- Create: `global-inventory/GlobalInventory/Craft.lua`
- Modify: `global-inventory/tests/run.lua`

**Interfaces:**
- Consumes: `store:Owned(itemID, group, bagsOf)` (Task 2).
- Produces (`ns.Craft`, pure):
  - `Craft.Slots(schematic) -> { { itemIDs = { id, ... }, qty = n }, ... }` from a `C_TradeSkillUI.GetRecipeSchematic` result. It keeps only `reagentSlotSchematics` entries with `required == true` and `quantityRequired > 0`, taking `itemIDs` from `reagents[i].itemID` and skipping nil.
  - `Craft.ReagentExtra(store, group, guid, itemIDs) -> number`: the sum over itemIDs of `store:Owned(id, group, guid)`.
  - `Craft.RecipeExtra(store, group, slots, native) -> number`: `max(0, min over slots(floor(sum Owned(id, group) / qty)) - native)`. Returns 0 when `slots` is empty.

- [ ] **Step 1: Write failing tests:**
  - `craft: reagent extra counts everything but my bags and equipped`: A bags 2, A bank 5, B bags 10, B equipped 1. `ReagentExtra(store, g, A, {id}) == 15`.
  - `craft: recipe extra is the bottleneck minus what I can craft now, never negative`: cloth needs 2, thread needs 1. Group owns 10 cloth and 3 thread. Native 1 gives 2, native 4 gives 0.
  - `craft: optional and zero-quantity slots ignored` (Review Focus 5): a schematic with one `required=false` slot and one `quantityRequired=0` slot gives `Slots == {}` and `RecipeExtra == 0`.
- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement `Craft.lua`.**
- [ ] **Step 4: Run tests.** Expected: all pass.
- [ ] **Step 5: Commit** with message `GlobalInventory: craft math`.

---

### Task 6: Addon scaffold and `Scanner` (bags, bank, equipped, gold)

**Files:**
- Create: `global-inventory/GlobalInventory/GlobalInventory.toc`. File order: `Common.lua, Core.lua, Store.lua, Format.lua, Search.lua, Craft.lua, Scanner.lua, Mail.lua, Tooltip.lua, Professions.lua, Window.lua, Minimap.lua, Options.lua, Commands.lua`. Create later tasks' files now as one-line stubs (`local _, ns = ...`) so the `.toc` loads. `## SavedVariables: GlobalInventorySettings, GlobalInventoryData`. Title, Notes, Author `Alexamakans` and Version `0.1.0` as in the other addons.
- Create: `global-inventory/GlobalInventory/Common.lua` (via `scripts/sync-shared.sh`)
- Create: `global-inventory/GlobalInventory/Core.lua`
- Create: `global-inventory/GlobalInventory/Scanner.lua`
- Create: `global-inventory/GlobalInventory/Options.lua` (minimal: `Begin`, the `tooltips` checkbox, `End`. Task 12 completes it.)
- Create: `global-inventory/GlobalInventory/Commands.lua` (minimal `/gi`, `/globalinventory`. `SlashCmdList.GLOBALINVENTORY` calls `ns.Window:Open(msg)` if it exists. Task 8 completes it.)
- Modify: `global-inventory/tests/run.lua`

**Interfaces:**
- `Core.lua` produces:
  - `ns.DEFAULTS = { tooltips = true, reagentExtra = true, recipeExtra = true, showMinimap = true, minimapAngle = 225, windowPoint = "CENTER", windowX = 0, windowY = 0 }`.
  - `ns.store` (a `Store.New(GlobalInventoryData)`) and `ns.guid`/`ns.group` (current character), set in an `ns.OnLoaded` callback that also calls `store:UpdateCharacter(ns.guid, {...})` from `UnitName`, `GetRealmName`, `UnitFactionGroup`, `UnitClass`.
  - `ns.Now()` returns `time()`.
- `Scanner.lua` produces `ns.Scanner` with:
  - `Scanner.BAGS = { 0, 1, 2, 3, 4, 5, -1 }`.
  - `Scanner.BankIDs() -> { id, ... }` from `C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)` (or `{}`).
  - `Scanner:MarkDirty(loc)` schedules one `C_Timer.After(0, function() Scanner:Flush() end)` per frame.
  - `Scanner:Flush()` rescans each dirty location with `store:SetLocation`. Bags: all `BAGS` with >0 slots. Bank: only while `Scanner.bankOpen`. Equipped: slots 0–19 via `GetInventoryItemID("player", slot)` and `GetInventoryItemCount`. Gold: `store:SetGold(ns.guid, GetMoney())`. Every item seen calls `store:SetItemInfo(id, { name = link and link:match("%[(.-)%]"), quality =, icon =, link = })`.
  - Events: `PLAYER_LOGIN` marks bags, equipped and gold. `BAG_UPDATE(bagID)` marks bags if the ID is in `BAGS`, or bank if it's in `BankIDs()` and the bank is open. `BANKFRAME_OPENED` sets `bankOpen = true` and marks bank. `BANKFRAME_CLOSED` sets `bankOpen = false`. `PLAYERBANKSLOTS_CHANGED` and `BANK_TABS_CHANGED` mark bank. `PLAYER_EQUIPMENT_CHANGED` marks equipped. `PLAYER_MONEY` marks gold.

- [ ] **Step 1: Write failing tests** in `global-inventory/tests/run.lua`. Add a simulated client in the trainer-plan style: `_G` stubs for `C_Container.GetContainerNumSlots/GetContainerItemInfo` backed by a `game.bags[bagID][slot] = { itemID, stackCount, hyperlink, quality, iconFileID }` table, `C_Bank`, `Enum`, `GetInventoryItemID/Count/Link`, `GetMoney`, and a `C_Timer.After` that queues into `timers`. `ns.On` records handlers. Load Store, Format, Scanner.
  - `scanner: bags include keyring and reagent bag, and nil links still count`: items in bags 0, 5 and -1 are all counted. An item with `hyperlink=nil` counts, and its name fills in on a later scan with a link (Review Focus 1).
  - `scanner: bank only read while open, kept after closing`: `BAG_UPDATE(6)` with the bank closed changes nothing. `BANKFRAME_OPENED` records bank. After `BANKFRAME_CLOSED`, a changed stub bank plus `BAG_UPDATE(6)` leaves the stored bank unchanged.
- [ ] **Step 2: Run** `luajit tests/run.lua`. Expected: scanner tests FAIL.
- [ ] **Step 3: Implement** `Core.lua`, `Scanner.lua`, the minimal `Options.lua`/`Commands.lua`, the `.toc` and stub files. Run `scripts/sync-shared.sh` from the repo root.
- [ ] **Step 4: Run** `luajit tests/run.lua` (in `global-inventory/`) and `luajit shared/tests/run.lua` (repo root). Expected: all pass, including `GlobalInventory: loads, builds its options and runs its commands`.
- [ ] **Step 5: Commit** with message `GlobalInventory: addon scaffold and container scanning`.

---

### Task 7: `Mail`: inbox, sent mail, returned mail

**Files:**
- Modify: `global-inventory/GlobalInventory/Mail.lua`
- Modify: `global-inventory/tests/run.lua`

**Interfaces:**
- Consumes: `store:SetLocation/AddToLocation/FindByName/SetItemInfo`, `ns.guid`, `ns.group`, `ns.Now`.
- Produces: `ns.Mail` with event handling and hooks only:
  - `MAIL_INBOX_UPDATE` (only between `MAIL_SHOW` and `MAIL_CLOSED`) replaces the current character's `mail` from `GetInboxNumItems()` and `GetInboxItem(i, a)` (returns `name, itemID, texture, count, quality`) for `a = 1..(ATTACHMENTS_MAX_RECEIVE or 16)`, with links from `GetInboxItemLink(i, a)`.
  - `hooksecurefunc("SendMail", function(recipient) ... end)` records `pending = { recipient, items }` from `GetSendMailItem(a)` for `a = 1..(ATTACHMENTS_MAX_SEND or 12)`. On `MAIL_SEND_SUCCESS`, if `store:FindByName(recipient, ns.group)` returns a GUID other than `ns.guid`, call `AddToLocation(guid, "mail", items, ns.Now())`. `pending` is cleared on success or `MAIL_FAILED`.
  - `hooksecurefunc("ReturnInboxItem", function(i) ... end)` reads `GetInboxHeaderInfo(i)` (sender is the 3rd return) and the attachments before the return goes through, then adds them to the sender's mail if the sender is found in the group. The current character's inbox is corrected by the next `MAIL_INBOX_UPDATE`.

- [ ] **Step 1: Write failing tests** with a stub mailbox (`game.inbox = { { sender=, items = { {itemID, count, name, quality} } } }`, `game.sending = { ... }`) and a `hooksecurefunc` stub that records the hook so the test can call it:
  - `mail: items sent to my own character appear in their mail`: A sends 5 cloth to "Bob" (B, same group). After `MAIL_SEND_SUCCESS`, B's mail count is 5. After `MAIL_FAILED` instead, nothing is recorded.
  - `mail: sending to strangers or other groups records nothing` (Review Focus 2): recipients `"Stranger"` and `"Bob-OtherRealm"` where Bob exists only on realm 7000. No error, no change.
- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement `Mail.lua`.**
- [ ] **Step 4: Run** both test suites. Expected: all pass.
- [ ] **Step 5: Commit** with message `GlobalInventory: mail tracking`.

---

### Task 8: `Tooltip` hook, `Window` (layout A) and `/gi`

**Files:**
- Modify: `global-inventory/GlobalInventory/Tooltip.lua`
- Modify: `global-inventory/GlobalInventory/Window.lua`
- Modify: `global-inventory/GlobalInventory/Commands.lua`
- Create: `global-inventory/GlobalInventory/Bindings.xml`
- Modify: `global-inventory/tests/run.lua`

**Interfaces:**
- Consumes: `store:Count`, `Format.TooltipLines`, `Search.Rows`, `store:Gold`, `ns.settings`.
- Produces:
  - `Tooltip.lua`: `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn)`. It acts only for `GameTooltip`, `ItemRefTooltip` and the shopping tooltips, only when `ns.settings.tooltips` is set, and skips forbidden tooltips. The item ID comes from `TooltipUtil.GetDisplayedItem(tooltip)`, and for `processingInfo.getterName == "GetHyperlink"`/`"GetMerchantItem"` the link is looked up again as Syndicator does (`Tracking/Initialize.lua:144-180` in the reference). Lines are added with `tooltip:AddDoubleLine` from `Format.TooltipLines`, in grey-white, with the total in gold.
  - `ns.Window` with `:Toggle()`, `:Open(query)` (shows the window and sets the search text, `""` for none) and `:Refresh()` (no-op while hidden). The frame is named `GlobalInventoryFrame`, uses `ButtonFrameTemplate` or `PortraitFrameTemplate` (match TrainerPlan's `Window.lua`), and is added to `UISpecialFrames`. It's movable, with its position saved in `windowPoint/windowX/windowY`, and shows about 15 rows in a `WowScrollBoxList` fed by `Search.Rows(...)`. Item names are coloured by quality (`ITEM_QUALITY_COLORS[quality]`), and character sub-rows are indented with `text` on the right. The search box (`SearchBoxTemplate`) refreshes on text change. Clicking an item row toggles `expanded[itemID]` (session only). Item row hover shows `GameTooltip:SetHyperlink(link)` (or `SetItemByID`), and a modified click calls `HandleModifiedItemClick(link)`. The footer shows the group gold via `GetMoneyString`, and hovering it lists each character's gold. The window registers `store:OnChange(function() Window:Refresh() end)`.
  - `Commands.lua`: `/gi` with an empty argument calls `Window:Toggle()`. Any other text calls `Window:Open(text)`. There's no chat help.
  - `Bindings.xml`: binding `GLOBALINVENTORY_TOGGLE` in category `ADDONS` calling `GlobalInventory_Toggle()`. Define the global `GlobalInventory_Toggle`, `BINDING_HEADER_GLOBALINVENTORY = "GlobalInventory"` and `BINDING_NAME_GLOBALINVENTORY_TOGGLE = "Toggle window"` in `Commands.lua`.

- [ ] **Step 1:** No new offline tests for this task. The tooltip and window are client glue over tested core logic.
- [ ] **Step 2: Implement** `Tooltip.lua`, then `Window.lua`, `Commands.lua` and `Bindings.xml`. The window has no offline test beyond the shared harness. Keep all row logic in `Search.Rows` (Task 4).
- [ ] **Step 3: Run** both suites. Expected: all pass. The shared harness calls `/gi ""` and `/gi no-such-command`, which must not error against the stub client.
- [ ] **Step 4: Commit** with message `GlobalInventory: tooltips, search window, /gi`.

---

### Task 9: Minimap button

**Files:**
- Modify: `global-inventory/GlobalInventory/Minimap.lua`

**Interfaces:**
- Consumes: `ns.settings.showMinimap`, `ns.settings.minimapAngle`, `ns.Window:Toggle()`.
- Produces: `ns.Minimap:Refresh()` shows or hides the button and positions it per the settings. It's a 31×31 `Button` parented to `Minimap`, with the standard tracking-border look (`MiniMap-TrackingBorder` overlay plus an icon such as `Interface\Icons\INV_Misc_Bag_10`). Left-click calls `ns.Window:Toggle()`. Its tooltip is `"GlobalInventory"` / `"Click to open the search window. Drag to move."`. Dragging moves it around the minimap edge: on update, compute the angle from the cursor to the minimap centre (`GetCursorPosition() / UIParent:GetEffectiveScale()`), store `minimapAngle` in degrees, and place it at radius `Minimap:GetWidth()/2 + 10`. Created in `ns.OnLoaded`.

- [ ] **Step 1: Implement `Minimap.lua`.** No offline tests.
- [ ] **Step 2: Run** both suites. Expected: all pass.
- [ ] **Step 3: Commit** with message `GlobalInventory: minimap button`.

---

### Task 10: Profession window `(+x)`

**Files:**
- Modify: `global-inventory/GlobalInventory/Professions.lua`
- Modify: `global-inventory/tests/run.lua`

**Interfaces:**
- Consumes: `Craft.Slots`, `Craft.ReagentExtra`, `Craft.RecipeExtra`, `store:OnChange`, `ns.settings.reagentExtra/recipeExtra`.
- Produces:
  - `Professions.Suffix(x) -> string`: `""` when x ≤ 0, else `" |cff7fd47f(+" .. x .. ")|r"`.
  - `Professions.WithReagentSuffix(baseText, x) -> string`: inserts the suffix right after a leading `"%d+/%d+"` have/need count (`"2/6 Linen Cloth"` → `"2/6 (+15) Linen Cloth"`). If there's no leading count, it appends at the end.
  - The hooks are installed when `Blizzard_ProfessionsTemplates` is loaded: on `ADDON_LOADED` with that name, or immediately in `ns.OnLoaded` if `C_AddOns.IsAddOnLoaded("Blizzard_ProfessionsTemplates")`.
    - `hooksecurefunc(ProfessionsRecipeListRecipeMixin, "Init", fn(self, node, hideCraftableCount))`: compute `native = C_TradeSkillUI.GetCraftableCount(recipeID)` and x from `Craft.RecipeExtra(store, group, slotsFor(recipeID), native)`. Set `self.Count` to `" [native] (+x) "` (or `" (+x) "` when native is 0), always derived from those numbers, never from the current text. Show it, and recompute the label width the way Blizzard's `Init` does (`Blizzard_ProfessionsRecipeList.lua` ~line 336–349 in the forever UI source).
    - `hooksecurefunc(ProfessionsReagentSlotMixin, "SetNameText", fn(self, text))`: store `self.giBase = text`, compute x from the slot's schematic (`self:GetReagentSlotSchematic()`, required slots only, item IDs from `.reagents`), and call `self.Name:SetText(Professions.WithReagentSuffix(text, x))` directly. Never call `SetNameText` from inside the hook.
    - `slotsFor(recipeID)` caches `Craft.Slots(C_TradeSkillUI.GetRecipeSchematic(recipeID, false))` per recipe ID for the session.
  - On `store:OnChange` (debounced with `C_Timer.After(0.2, ...)`), if `ProfessionsFrame` is shown, re-run both decorations on visible frames: the recipe list via `ProfessionsFrame.CraftingPage.RecipeList.ScrollBox:ForEachFrame`, and reagent slots by re-applying from `slot.giBase`. Confirm the exact frame paths in `Blizzard_Professions/Camelot/` and `Blizzard_ProfessionsTemplates/`.

- [ ] **Step 1: Write failing tests:**
  - `professions: reagent suffix sits after the count and never stacks` (Review Focus 4): `WithReagentSuffix("2/6 Linen Cloth", 15)` has `"2/6"` before `"(+15)"` before `"Linen Cloth"`. Applying it twice from the same base gives the same string with exactly one `"(+"`. With x = 0 the text is unchanged.
- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement `Professions.lua`.**
- [ ] **Step 4: Run** both suites. Expected: all pass.
- [ ] **Step 5: Commit** with message `GlobalInventory: profession window counts`.

---

### Task 11: Options, forget character, README

**Files:**
- Modify: `global-inventory/GlobalInventory/Options.lua`
- Create: `global-inventory/README.md`

**Interfaces:**
- Consumes: `ns.Options:Button` (Task 1), `store:AllCharacters/Char/Forget`, `ns.Minimap:Refresh()`, `ns.Window:Refresh()`.
- Produces:
  - Options checkboxes: `showMinimap` ("Show minimap button", calls `ns.Minimap:Refresh`), `tooltips` ("Show counts in item tooltips"), `reagentExtra` ("Show (+x) on profession reagents"), `recipeExtra` ("Show (+x) in the recipe list").
  - Button "Forget a character" / "Forget...": `MenuUtil.CreateContextMenu` listing `store:AllCharacters()` except `ns.guid`, labelled `name .. " — " .. realmName .. " (" .. faction .. ")"`. Choosing one shows a `StaticPopupDialogs.GLOBALINVENTORY_FORGET` confirm ("Forget everything GlobalInventory knows about %s?"), and accepting calls `store:Forget(guid)`.
  - README in the style of `trainer-plan/README.md`: what it tracks and when (bank and mail only when opened, sent mail to own characters), the realm + faction scope, tooltips, the profession `(+x)` meanings, the window and fuzzy search, minimap button and key binding, options, the `/gi` commands table, install, and tests.

- [ ] **Step 1: Implement** `Options.lua` and the README.
- [ ] **Step 2: Run** `luajit shared/tests/run.lua` and `luajit tests/run.lua`. Expected: all pass. The harness checks every option key has a matching-type default.
- [ ] **Step 3: Commit** with message `GlobalInventory: options and README`.

---

### Task 12: In-game verification

This needs the user, so the executor hands it over rather than doing it.

- [ ] **Step 1:** Ask the user to link `global-inventory/GlobalInventory` into `_forever_/Interface/AddOns/`, then check and report back on:
  1. `/gi` opens the window, and `/gi` isn't taken by something else.
  2. Bags, bank (after opening it), mail and equipped items show in a bag item's tooltip. Log onto a second character on the same realm and faction and confirm the first one's items appear.
  3. Mailing an item to an alt shows it in the alt's line straight away.
  4. In the profession window: a reagent row shows `2/6 (+x)` when an alt or the bank holds more, and the recipe list shows `[n] (+x)`. Scroll the list and confirm nothing stacks.
  5. The minimap button toggles the window, can be dragged, and its position survives `/reload`.
  6. No Lua errors (`/console scriptErrors 1`).
- [ ] **Step 2:** Fix anything reported, with a failing offline test first where the logic is testable.
