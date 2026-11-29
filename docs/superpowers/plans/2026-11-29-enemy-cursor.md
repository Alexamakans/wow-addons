# EnemyCursor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A WoW Forever addon that swaps the cursor to a player-chosen game cursor while the mouse is over an enemy-faction player.

**Architecture:** One `Tick(source)` function decides (enemy hovered? → `SetCursorByMode`; just left? → `ResetCursor` once) and is called from six hook points spread over the frame loop, each switchable in the options. A picker window shows the game's cursor images in a grid.

**Tech Stack:** Lua 5.1 (WoW client 16001), the repo's `shared/Common.lua`, luajit for tests.

**Spec:** `docs/superpowers/specs/2026-11-29-enemy-cursor-design.md`

## Global Constraints

- Interface `16001`; no third-party libraries; `Common.lua` copied by `scripts/sync-shared.sh`, first in the `.toc`.
- No chat output for results (slash command status lines like RangeTint's are fine).
- Addon dir `enemy-cursor/EnemyCursor/`; `README.txt` plain text, ≤78 columns; `DEVELOPMENT.md` and `tests/run.lua` next to the folder.
- Symlink `enemy-cursor/EnemyCursor` into `~/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/` (sandbox disabled).
- Commit straight to `main`.

## Review Focus

- `SetCursorByMode` may fire `CURSOR_CHANGED` synchronously: the handler must not recurse (re-entrancy guard in `Tick`).
- A saved cursor name missing from `Enum.Cursormode` (renamed/removed) must do nothing, not error every frame.
- `UnitFactionGroup` returning nil or a secret value must count as not-enemy.
- Turning the addon off while hovering an enemy must reset the cursor once.
- Hovering an enemy player's unit frame also sets `mouseover`; the swap applies there too (accepted, documented).

---

### Task 1: Addon skeleton, cursor list and the swap decision

**Files:**
- Create: `enemy-cursor/EnemyCursor/EnemyCursor.toc` (order: Common, Core, Cursors, Swap, Hooks, Picker, Options, Commands; `## SavedVariables: EnemyCursorSettings`)
- Create: `enemy-cursor/EnemyCursor/Core.lua`, `Cursors.lua`, `Swap.lua`
- Create: `enemy-cursor/tests/run.lua` (stub style of `range-tint/tests/run.lua`: loads Common, Core, Cursors, Swap; fires `ADDON_LOADED`, `PLAYER_LOGIN`)
- Run `scripts/sync-shared.sh` to create `Common.lua`; then symlink the folder into the game.

**Interfaces:**
- Produces:
  - `ns.DEFAULTS = { enabled = true, cursor = "AttackCursor", hookOnUpdate = true, hookTicker = true, hookCursorChanged = true, hookMouseover = true, hookAnimation = true, hookTooltip = true }`
  - `ns.CURSORS`: ordered list of `{ mode = "AttackCursor", label = "Attack", texture = "Interface\\Cursor\\Attack" }`. With image: Attack, Buy, Cast, GatherHerbs→GatherCursor, Innkeeper, Inspect, Interact, Item, LootAll, Mail, Mine, PickLock→LockCursor, Pickup, Point, Quest, QuestRepeatable, QuestTurnIn→QuestTurninCursor, Repair, RepairNPC→RepairnpcCursor, Skin, SkinAlliance, SkinHorde, Speak, Taxi, Trainer, vehichleCursor→VehicleCursor (texture names from `Blizzard_GlueXML/Mainline/Redlist.xml`). Without image (`texture = nil`): Enchant, Stablemaster, Palette, Broom, HoldingHand, GrabbingHand, Ping, MapPin, Campaign/Important/Legendary/Meta/Recurring quest cursors.
  - `ns.Swap.IsEnemy(unit) -> bool`: `UnitIsPlayer(unit)` and its faction is a non-secret, non-nil string different from `UnitFactionGroup("player")`.
  - `ns.Swap.Tick(source)`: `source` is a settings key such as `"hookOnUpdate"`. Re-entrancy guarded.
  - `ns.Swap.Refresh()`: call after settings change (resets if no longer active).

- [ ] **Step 1: Write the failing tests** (stubs: `UnitIsPlayer`, `UnitFactionGroup`, `issecretvalue`, `SetCursorByMode` counting calls, `ResetCursor` counting calls, `Enum.Cursormode = { AttackCursor = 4, InspectCursor = 7 }`)
  - `IsEnemy`: Horde player vs Alliance self → true; same faction → false; NPC → false; nil faction → false; secret faction → false.
  - Hovering an enemy, `Tick("hookOnUpdate")` → `SetCursorByMode` called with 4; with `hookOnUpdate = false` → not called.
  - Enemy gone: first `Tick` → `ResetCursor` once; second `Tick` → still once.
  - `enabled = false` while active, then `Refresh()` → `ResetCursor` once, `SetCursorByMode` not called again.
  - `cursor = "NoSuchCursor"` → `Tick` doesn't error, `SetCursorByMode` not called.
  - Re-entrancy: stub `SetCursorByMode` calls `ns.Swap.Tick("hookCursorChanged")` inside; one outer `Tick` → exactly one `SetCursorByMode` call.
- [ ] **Step 2: Run** `(cd enemy-cursor && luajit tests/run.lua)`: expect failures (Swap missing).
- [ ] **Step 3: Implement** Core.lua, Cursors.lua, Swap.lua per the interfaces.
- [ ] **Step 4: Run** the addon tests and `luajit shared/tests/run.lua`: all pass.
- [ ] **Step 5: Commit** `EnemyCursor: swap the cursor over enemy-faction players`.

### Task 2: Hook points

**Files:**
- Create: `enemy-cursor/EnemyCursor/Hooks.lua`
- Modify: `enemy-cursor/tests/run.lua` (load Hooks; stub `CreateFrame`, `C_Timer.NewTicker`, `GameTooltip`, `TooltipDataProcessor`)

**Interfaces:**
- Consumes: `ns.Swap.Tick(source)`.
- Produces nothing new. Installs on `PLAYER_LOGIN` (via `ns.OnLoaded`):
  1. `hookOnUpdate`: own frame `OnUpdate`.
  2. `hookTicker`: `C_Timer.NewTicker(0, ...)`.
  3. `hookCursorChanged`: `ns.On("CURSOR_CHANGED", ...)`.
  4. `hookMouseover`: `ns.On("UPDATE_MOUSEOVER_UNIT", ...)`.
  5. `hookAnimation`: on a second shown frame, `CreateAnimationGroup()`, `SetLooping("REPEAT")`, an `Animation` child with duration 1 whose `OnUpdate` ticks; `Play()`.
  6. `hookTooltip`: `GameTooltip:HookScript("OnUpdate", ...)` and `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, ...)` (guard both existing, as KillOnSight's Tooltip.lua does).

- [ ] **Step 1: Write the failing test**: after login, firing `CURSOR_CHANGED` and `UPDATE_MOUSEOVER_UNIT` while hovering an enemy each produce one `SetCursorByMode` call.
- [ ] **Step 2: Run** addon tests: fails.
- [ ] **Step 3: Implement** Hooks.lua.
- [ ] **Step 4: Run** addon tests and `luajit shared/tests/run.lua`: pass.
- [ ] **Step 5: Commit** `EnemyCursor: set the cursor from six points in the frame loop`.

### Task 3: Picker window, options, commands, docs

**Files:**
- Create: `enemy-cursor/EnemyCursor/Picker.lua`, `Options.lua`, `Commands.lua`, `README.txt`
- Create: `enemy-cursor/DEVELOPMENT.md` (RangeTint's sections, incl. "Not yet checked in game")
- Modify: `docs/forever-notes.md` (the 2026-11-29 cursor findings from the spec)

**Interfaces:**
- Consumes: `ns.CURSORS`, `ns.settings.cursor`, `ns.Swap.Refresh()`.
- Produces: `ns.Picker.Toggle()`, `ns.Picker.Show()`.

- [ ] **Step 1: Picker.lua**: window built like `vendor-finder/VendorFinder/Window.lua` (title, close button, movable, Esc closes via `UISpecialFrames`). Grid of 6 columns, 40×40 buttons: the cursor's texture, or its label as text when `texture` is nil; tooltip shows the label; the selected one has a highlight border. Click sets `ns.settings.cursor = mode`, redraws, `ns.Swap.Refresh()`. A line under the grid: "Shown over enemy-faction players."
- [ ] **Step 2: Options.lua**: `Checkbox("enabled", ...)`, `Button("Cursor", "Choose...", ns.Picker.Show)`, `Header("Hook points (for testing)")`, one `Checkbox` per hook key; each change calls `ns.Swap.Refresh()`.
- [ ] **Step 3: Commands.lua**: `/enemycursor` (alias `/ecursor`): empty → open the picker; `toggle|on|off`; `options`; anything else → help. Same shape as RangeTint's.
- [ ] **Step 4: README.txt and DEVELOPMENT.md**; mention the flicker is the game's and can't be fully removed.
- [ ] **Step 5: Verify** the three Done checks from AGENTS.md pass, and the symlink exists.
- [ ] **Step 6: Commit** `EnemyCursor: cursor picker, options and docs`.
