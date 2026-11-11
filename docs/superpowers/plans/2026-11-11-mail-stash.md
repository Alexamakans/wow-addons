# MailStash Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A new addon, MailStash, that adds a ▾ destination picker, a "Stash" button and a docked preview panel to the native Send Mail tab. Together they mail every mailable bag item that the keep rules don't hold back to the bank alt (or to a routed destination), in batches of 12 stacks.

**Architecture:**
- **Pure core:** the keep/route decision (`Rules.lua`) and the plan/batching (`Plan.lua`) are pure Lua over plain tables, with offline tests.
- **Game layer:** `Bags.lua` turns bag slots into those plain "stack" tables. `Run.lua` drives the attach → Send → next batch cycle from mail events. `Panel.lua` and `MailUI.lua` draw.
- **No dependencies on other addons.**

**Tech Stack:** WoW Forever (interface 16001) Lua and Blizzard_MailFrame. Offline tests: `luajit tests/run.lua` from `mail-stash/`, plus `luajit shared/tests/run.lua` from the repo root.

**Spec:** `docs/superpowers/specs/2026-11-11-mail-stash-design.md`. Read it before any task. It is the authority on behaviour, including the rule precedence and the name format.

## Global Constraints
- **Toc:** `## Interface: 16001`, `## Author: Alexamakans`, `## Version: 0.1.0`, `## SavedVariables: MailStashSettings, MailStashData`. `Common.lua` comes first and is copied by `scripts/sync-shared.sh`. Never hand-edit it.
- **No third-party libraries.** No chat output (`print`, `ns.Print`) in normal use.
- **Hooks only:** `hooksecurefunc` and `HookScript` on Blizzard frames, plus our own frames. Never `SetScript` on, replace or reparent a Blizzard frame or function.
- **Nothing is attached or sent in combat.** Check `InCombatLockdown()` before attaching. On `PLAYER_REGEN_DISABLED` mid-run, stop loading. On `PLAYER_REGEN_ENABLED`, resume the run if the mailbox is still open.
- **Recipient strings** are full names: `ns.FullName(first, surname)`, which gives `"<first> <last>"` or just `"<first>"`. "Is this the current character" means a case-insensitive compare with `ns.PlayerFullName()`.
- **Batch size** is `ATTACHMENTS_MAX_SEND` (12) **stacks**. The subject is `Stash n/m`, numbered per destination.
- **Tests:** minimal and pure-logic only. Every task keeps `luajit tests/run.lua` (from `mail-stash/`) and `luajit shared/tests/run.lua` (from the root) green, plus `scripts/sync-shared.sh --check`.

## Review Focus
1. **The native reset after sending.** On `MAIL_SEND_SUCCESS`, Blizzard runs `SendMailFrame_Reset()`, which empties the name and subject boxes. Loading the next batch inside our own `MAIL_SEND_SUCCESS` handler would be wiped. The next batch has to load after the bags settle (Task 4 test: `run: next batch waits for bags to settle`).
2. **Our own edits must not cancel the run.** Filling the name box and attaching items fire the same hooks a user's edit does, so a guard flag has to tell them apart (Task 4 test: `run: own edits don't cancel, user edits do`).
3. **Items that fail to attach** (conjured, quest-ish, a server refusal) must not loop forever or stall the run. An itemID whose attach fails is marked unmailable for the session and dropped from the plan (Task 4 test: `run: an item that won't attach is dropped, not retried`).
4. **No default destination, or the default is this character.** The Stash button is disabled with an explaining tooltip, and nothing errors (Task 2 test: `plan: no destination / self destination sends nothing`).
5. **Unticked items and the bags changing mid-run.** Unticks persist for the whole run, across the rebuild before each batch, and are forgotten when the mailbox closes (Task 2 test: `plan: skipped items stay out after a rebuild`).

---

### Task 1: Addon skeleton and the keep/route rules

**Files:**
- Create: `mail-stash/MailStash/MailStash.toc`, `mail-stash/MailStash/Core.lua`, `mail-stash/MailStash/Rules.lua`, `mail-stash/tests/run.lua`, `mail-stash/README.md`
- Run: `scripts/sync-shared.sh` (creates `mail-stash/MailStash/Common.lua`)

**Interfaces:**
- Produces:
  - Toc file order (later tasks append theirs before `Options.lua`): `Common.lua, Core.lua, Rules.lua, Plan.lua, Bags.lua, Run.lua, Panel.lua, MailUI.lua, Options.lua`. Add each file to the toc in the task that creates it.
  - `ns.DEFAULTS = { destination = "", autofill = true, keepPotions = true, keepElixirs = true, keepFlasks = true, keepFood = true, keepBandages = true, keepReagents = true, keepAmmo = true, keepTools = true, autoSend = false }`
  - `ns.data`: `MailStashData` with `keep = {}`, `send = {}`, `routes = {}`, `chars = {}` (filled in when missing). Set in `ns.OnLoaded`.
  - `ns.GroupKey() -> string`: `ns.RealmID(UnitGUID("player")) .. "-" .. (UnitFactionGroup("player") or "Neutral")`.
  - `ns.IsSelf(name) -> bool`: compares with `ns.PlayerFullName()`, case-insensitive. nil or `""` → false.
  - On `PLAYER_LOGIN`: `ns.data.chars[ns.GroupKey()][ns.PlayerFullName()] = true`.
  - `ns.Rules.Decide(item, lists, settings, isSelf) -> action, detail`
    - `item = { id, classID, subClassID }`
    - `lists = { keep = {[id]=true}, send = {[id]=true}, routes = { {item=id, to=name} | {class=c, subclass=s|nil, to=name} } }`
    - `settings`: the toggles above plus `destination`
    - `isSelf(name) -> bool`
    - Returns `"keep", reason` (where `reason` is one of `"keep list"`, `"route to self"`, `"potion"`, `"elixir"`, `"flask"`, `"food"`, `"bandage"`, `"reagent"`, `"ammo"`, `"tool"`) or `"send", destinationName`.
  - `ns.Rules.Route(item, routes) -> rule|nil`: an item-ID rule first, then the first matching category rule. A category rule with no subclass matches the whole class.
  - `ns.Rules.TOOLS = { [itemID] = true }` and `ns.Rules.CATEGORY = { {class, subclass, settingKey, reason}, ... }`

- [ ] **Step 1: Write the failing tests** in `mail-stash/tests/run.lua`, following `vendor-finder/tests/run.lua` (a `load(...)` helper that runs `Common.lua` and then the named modules into a fresh `ns`). Use `local S = { destination = "Bank Alt" }` plus every toggle `true`, `isSelf = function(n) return n == "Me Self" end`, `HERB = {id=765, classID=7, subClassID=9}`, `POTION = {id=118, classID=0, subClassID=1}`, `PICK = {id=2901, classID=7, subClassID=11}`:
  - `rules: plain item goes to the default destination`: `Decide(HERB, {keep={},send={},routes={}}, S, isSelf)` → `"send", "Bank Alt"`.
  - `rules: default categories keep`: POTION → `"keep","potion"`; PICK → `"keep","tool"`; `{classID=6}` → `"keep","ammo"`; `{classID=5}` → `"keep","reagent"`. With `S.keepPotions=false`, POTION → `"send","Bank Alt"`.
  - `rules: keep list beats everything`: `keep={[765]=true}` plus a route `{item=765,to="X"}` → `"keep","keep list"`.
  - `rules: always-send beats a default category`: `send={[118]=true}` → POTION `"send","Bank Alt"`.
  - `rules: a route beats a default category`: route `{class=0, subclass=1, to="Pot Alt"}` → POTION `"send","Pot Alt"`.
  - `rules: item route beats category route`: routes `{ {class=7, to="A"}, {item=765, to="B"} }` → HERB `"send","B"`. A subclass rule `{class=7, subclass=9, to="C"}` listed before `{class=7, to="A"}` → `"send","C"`.
  - `rules: route to self keeps, even always-send`: `send={[765]=true}` with route `{item=765,to="Me Self"}` → `"keep","route to self"`.
- [ ] **Step 2: Run** `cd mail-stash && luajit tests/run.lua`. Expected: the FAILs above (Rules is missing).
- [ ] **Step 3: Implement** `Core.lua` (the Interfaces above, with `ns.COLOR` left at its default) and `Rules.lua`. The order in `Decide` is the spec's: keep list → route to self → always-send or a matching route (destination = the route's `to`, else `settings.destination`) → default category (only when its toggle is on) → send to `settings.destination`. Default categories:
  - class 0: subclass 1 potion (`keepPotions`), 2 elixir, 3 flask, 5 food, 7 bandage
  - class 5: reagent (`keepReagents`)
  - class 6: ammo (`keepAmmo`)
  - class 2 subclass 20 (fishing pole) or `TOOLS[id]`: tool (`keepTools`)

  `TOOLS` starts as `2901` Mining Pick, `7005` Skinning Knife, `5956` Blacksmith Hammer, `6219` Arclight Spanner, `10498` Gyromatic Micro-Adjustor, `6218, 6339, 11130, 11145, 16207` enchanting rods. Check these IDs and the class/subclass numbers against wago.tools `ItemSparse` / `ItemSubClass` at build `1.60.1.70790` and fix any that differ.
- [ ] **Step 4: Write the toc** (Global Constraints, `## Title: MailStash`, `## Notes: Stash button in the Send Mail tab: mails everything this character isn't using to your bank alt.`). Run `scripts/sync-shared.sh`. Write a stub `README.md` (title, one paragraph, Install, Tests). Task 6 finishes it.
- [ ] **Step 5: Run** `cd mail-stash && luajit tests/run.lua` → all pass. Also run `luajit shared/tests/run.lua` from the root → all pass (MailStash loads in the stub client).
- [ ] **Step 6: Commit** `MailStash: skeleton and keep/route rules`.

### Task 2: Send plan and batching

**Files:**
- Create: `mail-stash/MailStash/Plan.lua`
- Modify: `mail-stash/tests/run.lua`, `MailStash.toc`

**Interfaces:**
- Consumes: `ns.Rules.Decide`.
- Produces: `ns.Plan.Build(stacks, lists, settings, isSelf, skipped, unmailable) -> plan`
  - `stacks`: a list of `{ bag, slot, id, count, classID, subClassID, name, icon }`. Only mailable stacks are passed in. Bound items are filtered out by Bags.lua.
  - `skipped`: `{[id]=true}`, this run's unticks. `unmailable`: `{[id]=true}`, this session's failed attaches. Both may be nil.
  - `plan = { dests = { {name, lines = { {id, name, icon, count, stacks} } } }, kept = { {id, name, icon, count, reason} }, skippedLines = { {id, name, icon, count, dest} }, batches = { {dest, index, total, stacks = {stack...}} }, stackCount, mailCount }`
    - The default destination comes first in `dests`, the others sorted by name. Lines are summed per item ID and sorted by name.
    - Skipped items appear in `skippedLines` (so the panel can show them unticked) and not in any batch.
    - Unmailable items are dropped entirely.
    - `stackCount` counts the stacks across the batches. `mailCount` is `#batches`.
  - If the default destination is `""` or self, then items decided `"send"` to it are left out. `ns.Plan.Blocked(settings, isSelf) -> nil | "no destination" | "self"` reports why.

- [ ] **Step 1: Write the failing tests:**
  - `plan: 30 stacks across two destinations → 12/12/6 for A, then B`: 26 herb stacks (default "Bank Alt") and 4 stacks routed to "Cloth Alt". Expect batches `Bank Alt 1/3 (12)`, `Bank Alt 2/3 (12)`, `Bank Alt 3/3 (2)`, `Cloth Alt 1/1 (4)`, `mailCount == 4`, `stackCount == 30`, and `dests[1].name == "Bank Alt"`.
  - `plan: lines sum stacks per item; kept items listed with reason`: two stacks of 765 (20 + 14) → one line with count 34. A potion stack → `kept[1].reason == "potion"`.
  - `plan: skipped items stay out after a rebuild`: `skipped = {[765]=true}` → no batch contains 765, `skippedLines[1].id == 765`. Building again with the same `skipped` gives the same result.
  - `plan: unmailable items are dropped`: `unmailable = {[765]=true}` → 765 appears nowhere.
  - `plan: no destination / self destination sends nothing`: `destination = ""` → `Blocked == "no destination"` and no batch goes to `""`. A route to "Cloth Alt" still batches. With `destination = "Me Self"` → `Blocked == "self"`.
- [ ] **Step 2: Run** the tests. Expected: they FAIL.
- [ ] **Step 3: Implement** `Plan.lua` (pure). Add it to the toc.
- [ ] **Step 4: Run** both suites. Expected: they pass.
- [ ] **Step 5: Commit** `MailStash: send plan and batching`.

### Task 3: Reading the bags

**Files:**
- Create: `mail-stash/MailStash/Bags.lua`
- Modify: `MailStash.toc`

**Interfaces:**
- Produces: `ns.Bags.Read() -> stacks`
  - Reads bags `0..NUM_BAG_SLOTS` (Backpack through bag 4) plus the reagent bag (`Enum.BagIndex.ReagentBag`, if it exists). The keyring is excluded.
  - Uses `C_Container.GetContainerItemInfo(bag, slot)` and skips nil, `isBound` and `isLocked` stacks. Class and subclass come from `C_Item.GetItemInfoInstant(itemID)`. The name comes from `C_Item.GetItemNameByID(itemID)` (or falls back to the hyperlink text).
  - Quest items (classID 12) are skipped here.

- [ ] **Step 1: Implement** `Bags.lua` and add it to the toc. No offline test (it's a thin game read).
- [ ] **Step 2: Run** `luajit shared/tests/run.lua` from the root. Expected: it passes.
- [ ] **Step 3: Commit** `MailStash: read mailable bag stacks`.

### Task 4: The run — attach, send, next batch

**Files:**
- Create: `mail-stash/MailStash/Run.lua`
- Modify: `mail-stash/tests/run.lua`, `MailStash.toc`

**Interfaces:**
- Consumes: `ns.Bags.Read`, `ns.Plan.Build`, `ns.Plan.Blocked`, `ns.data`, `ns.settings`, `ns.IsSelf`.
- Produces: `ns.Run` with
  - `ns.Run:Plan() -> plan`: builds from the live bags with this run's `skipped` and the session's `unmailable`.
  - `ns.Run:Start()`: what the Stash button does. Clears the current attachments (`ClickSendMailItemButton(i, true)` for each filled slot, or `ClearSendMail()` if it exists on Forever), rebuilds, and loads batch 1.
  - `ns.Run:Toggle(id, on)`: sets or clears `skipped[id]`. If a batch is loaded, re-plans and reloads it.
  - `ns.Run:Cancel()`, `ns.Run.active` (bool), `ns.Run.state` (`"idle" | "loaded" | "sending" | "waiting" | "failed" | "done"`)
  - `ns.Run.OnChange(fn)`: callbacks for the panel and button whenever the state or the plan changes.
- Behaviour:
  - **Loading a batch:** set `SendMailNameEditBox` to the batch's `dest`. Set the subject (only if it's empty or matches `^Stash %d+/%d+$`) to `Stash index/total`. Then call `C_Container.UseContainerItem(bag, slot)` for each stack while the Send Mail tab is shown. Everything runs inside `self.loading = true … false`.
  - **Hooks:** `hooksecurefunc("SendMail", …)` sets `"sending"`. On `MAIL_SEND_SUCCESS`, set `"waiting"`. On the next `BAG_UPDATE_DELAYED`, or `C_Timer.After(1, …)` as a fallback, whichever fires first and only once, re-plan. If batches remain, load the first one. Otherwise set `"done"`. On `MAIL_FAILED`, set `"failed"` (the panel shows it, and the Stash button restarts).
  - **Auto-send:** if `ns.settings.autoSend` and the state reaches `"loaded"` because of a `"waiting"` → load, call `SendMailFrame_SendMail()`.
  - **Cancel on user edits:** `HookScript("OnTextChanged", fn(_, userInput))` on `SendMailNameEditBox`, plus `hooksecurefunc("SendMailAttachmentButton_OnClick")` and `hooksecurefunc("ClickSendMailItemButton")`. Any of these firing while `active and not loading` (and with `userInput` true, for the name box) → `Cancel()`.
  - **Failed attach:** after loading, check each slot with `GetSendMailItem(i)` on the next `MAIL_SEND_INFO_UPDATE` (or `C_Timer.After(0.3)`). Every planned itemID that is missing gets `unmailable[id] = true`. Then re-plan and reload once. A second miss of the same id isn't possible because it's now excluded.
  - **Combat:** see Global Constraints.
  - `MAIL_CLOSED` → `Cancel()` and wipe `skipped`. `unmailable` lives until `/reload`.
- The test seam: `Run.lua` reads every game function through a local table `api` (`api.UseContainerItem`, `api.SetName`, `api.After`, …) that the tests can replace with `ns.Run._api = fake`. Keep the seam that small.

- [ ] **Step 1: Write the failing tests** with a fake `api` and fake bags. The fake `api.UseContainerItem` records calls. `api.SendMailItem(i)` returns what was "attached", unless the id is in a `refuse` set.
  - `run: start loads batch 1 with name and subject`: 14 herb stacks → 12 attach calls, name `"Bank Alt"`, subject `"Stash 1/2"`, state `"loaded"`.
  - `run: next batch waits for bags to settle`: after `MAIL_SEND_SUCCESS`, no new attach calls and state `"waiting"`. After `BAG_UPDATE_DELAYED` (with the fake bags now holding the 2 remaining stacks), 2 attach calls and subject `"Stash 1/1"`. (After a rebuild, numbering restarts from what is left. The spec's `n/m` is per plan, which is fine.)
  - `run: own edits don't cancel, user edits do`: during load, the name-box hook fires with `userInput=false` and the attach hook fires → still active. The name-box hook with `userInput=true` after load → `active == false`.
  - `run: an item that won't attach is dropped, not retried`: `refuse = {[765]=true}` → after the info update, `unmailable[765] == true`, it is reloaded without 765, and there are no further attach calls for 765.
  - `run: MAIL_CLOSED forgets unticks`: `Toggle(765, false)`, fire `MAIL_CLOSED`, then `Plan()` includes 765 again.
- [ ] **Step 2: Run** the tests. Expected: they FAIL.
- [ ] **Step 3: Implement** `Run.lua`. Add it to the toc.
- [ ] **Step 4: Run** both suites. Expected: they pass.
- [ ] **Step 5: Commit** `MailStash: attach/send/next-batch run`.

### Task 5: Send Mail tab UI — ▾, Stash button, preview panel

**Files:**
- Create: `mail-stash/MailStash/MailUI.lua`, `mail-stash/MailStash/Panel.lua`
- Modify: `MailStash.toc`

**Interfaces:**
- Consumes: `ns.Run` (all of it), `ns.data`, `ns.settings`, `ns.GroupKey`, `ns.IsSelf`, `ns.Plan.Blocked`.
- Produces: `ns.Panel:Show()`, `ns.Panel:Hide()`, `ns.Panel:Refresh(plan)`.

**MailUI.lua:**
- **▾ button:** a small `UIPanelButtonTemplate` (or the dropdown-arrow button the Forever UI uses), anchored right of `SendMailNameEditBox`. Clicking it opens `MenuUtil.CreateContextMenu`:
  1. Destinations used by routes and the default, marked "(default)".
  2. A divider, then the other names in `ns.data.chars[ns.GroupKey()]` except self.
  3. A divider, then "Set '<box text>' as default destination" (disabled when the box is empty or holds self).

  Clicking a name sets the box text.
- **Autofill:** `hooksecurefunc("MailFrameTab_OnClick", …)` for tab 2. If `ns.settings.autofill`, the box is empty and the run isn't active, set the box to `ns.settings.destination`.
- **Stash button:** a `UIPanelButtonTemplate`, parented to `SendMailFrame` and anchored left of `SendMailMailButton`. Its label is `Stash (N)` with `N = plan.stackCount`, refreshed on `MAIL_SHOW`, on `BAG_UPDATE_DELAYED` while the Send Mail tab is shown, and on `Run.OnChange`.
  - It is disabled when `N == 0` or when `Blocked(...)` is set. The tooltip then says "Set a default destination with the ▾ next to To:" or "This character is the default destination".
  - Click → `ns.Run:Start()` and `ns.Panel:Show()`.

**Panel.lua:**
- **The frame:** a `PortraitFrameTemplate`-style frame (match what `MailFrame.xml` inherits on Forever), about 240×`MailFrame` height. `TOPLEFT` is anchored to `MailFrame`'s `TOPRIGHT`. It hides on `MAIL_CLOSED`.
- **Contents:** the title `To send — N items, M mails`, then a `ScrollBox` list (use `CreateScrollBoxListLinearView`, as GlobalInventory's `Window.lua` does) of:
  - per destination, a header `→ Name` and lines (check box, icon, name, count). Unticked (skipped) lines are shown under their destination, unchecked.
  - a collapsible "Kept" header with the kept lines in grey and their reason on the right.
  - a status line: `Mail 2/3 sent` / `Failed — press Stash to retry` / `All sent`.
- **Line interactions:**
  - The check box → `ns.Run:Toggle(id, checked)`.
  - Hover → `GameTooltip:SetItemByID(id)`.
  - Right-click → a context menu. On send lines: "Always keep" (`ns.data.keep[id]=true`, and clear `send[id]`), plus "Send to…" with a submenu of the known characters (adds `{item=id,to=name}` to `routes`, replacing an existing item rule for that id). Add also "Send all <subclass name> to…", which adds `{class=c, subclass=s, to=name}` and replaces an existing rule for that class/subclass. The subclass name comes from `C_Item.GetItemSubClassInfo(c, s)`. On kept lines: "Always send", which clears `keep[id]` when the reason was "keep list" and otherwise sets `send[id]=true`.
  - After any list edit, re-plan through the run (`ns.Run:Toggle` covers it, or expose `ns.Run:Refresh()`).

- [ ] **Step 1: Implement** both files and add them to the toc.
- [ ] **Step 2: Run** `luajit shared/tests/run.lua` from the root. Expected: it passes (the stub client must load these files without errors, since `MailFrame` etc. are "magic" stubs).
- [ ] **Step 3: Commit** `MailStash: Send Mail tab button, picker and preview panel`.

### Task 6: Options, README, in-game checklist

**Files:**
- Create: `mail-stash/MailStash/Options.lua`
- Modify: `mail-stash/README.md`, `MailStash.toc`

- [ ] **Step 1: Options** (`ns.Options`, in `ns.OnLoaded`):
  - A Header "Destination".
  - A `Dropdown("destination", …)` with choices `{"", "(none)"}` plus the known characters of this group at load time. Tooltip: "Also settable from the ▾ next to To:".
  - `Checkbox("autofill", …)`.
  - A Header "Always keep", then a checkbox for each `keep*` toggle.
  - A Header "Lists", then three `Button` rows: "Keep list", "Always-send list" and "Routing rules". Each opens a context menu listing the entries (item name, or "Herb → Name" for a route). Clicking an entry removes it. Follow GlobalInventory's "Forget a character" button in `global-inventory/GlobalInventory/Options.lua`.
  - `Checkbox("autoSend", …)` with the tooltip "Sends the next mail without a click. Only works if the game allows it."
- [ ] **Step 2: README:** what it does, how to use it (▾, Stash, panel, right-click), the rule precedence in one list, an **Untested in game** list, Install and Tests. The untested list:
  1. `UseContainerItem` attaches to the Send Mail tab.
  2. The next batch loads after Send.
  3. Auto-send works or doesn't (if not, remove the option).
  4. Recipients with surnames arrive.
  5. A conjured/unmailable item is dropped.
  6. Manually editing the name or attachments cancels the run.
  7. The panel docks cleanly next to the mailbox.
  8. The subclass and tool IDs are right.
- [ ] **Step 3: Run** both suites and `scripts/sync-shared.sh --check`. Expected: all pass.
- [ ] **Step 4: Commit** `MailStash: options and README`.
