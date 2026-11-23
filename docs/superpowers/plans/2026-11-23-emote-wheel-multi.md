# EmoteWheel: several wheels, custom lines, Ctrl keys — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Up to 4 named EmoteWheel wheels, each on its own native key binding, whose slices can be game emotes or `/e`, `/say`, `/yell` lines, per account or per character, with the ping guard working for every wheel key (Shift or Ctrl).

**Architecture:** A new `Data.lua` owns saved data (migration, the active per-account/per-character wheel set, add/rename/delete, Keybindings labels). A new `Slices.lua` knows what a slice is (label, sending, whether it needs a key press). `KeyGuard.lua` is generalised from "the first modified key of wheel 1" to "every modified key of every wheel slot". `Wheel.lua` opens a given slot. `Editor.lua` gains wheel tabs, wheel management, the per-character checkbox and a line form.

**Tech Stack:** Lua 5.1 (WoW Forever client 1.60.1, interface 16001), luajit for offline tests. No libraries.

**Spec:** `docs/superpowers/specs/2026-11-23-emote-wheel-multi-design.md`

## Global Constraints

- Forever only: every game API used must already be used in this repo or have a Blizzard caller in Forever's UI source (`git clone --depth 1 -b forever --filter=blob:none --sparse https://github.com/Gethe/wow-ui-source`). See `docs/forever-notes.md`.
- No third-party libraries. Don't edit `EmoteWheel/Common.lua` (it's a synced copy of `shared/Common.lua`).
- No chat output for results; errors go to `UIErrorsFrame:AddMessage(...)` as Wheel.lua does today.
- 4 binding slots: `EMOTEWHEEL_OPEN`, `EMOTEWHEEL_OPEN2`, `EMOTEWHEEL_OPEN3`, `EMOTEWHEEL_OPEN4`, `category="BINDING_HEADER_EMOTEWHEEL"` (never `header=`).
- Up to 16 slices per wheel (`ns.MAX_EMOTES`). Line text max 255 characters. Wheel name 1–24 characters.
- No "…" glyph: use "...". No "→".
- Existing users: old `EmoteWheelData.emotes` and `guard` carry over without action.
- Commit straight to `main`, messages ending with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Done = `luajit shared/tests/run.lua` (repo root), `(cd emote-wheel && luajit tests/run.lua)`, `scripts/sync-shared.sh --check` all pass.

## Review Focus

- **Per-character set with gaps**: a character with its own wheels in slots 1 and 3 while the account has 1, 2, 4. Keybindings labels, `Wheel:Open(2)` ("no wheel") and the editor tabs must all follow the active set. (Task 1 test.)
- **Two wheels on the same plain key** (Shift+Mouse5, Ctrl+Mouse5): Undo on one must keep the guard the other needs; Shift→Ctrl straight across must not put the ping back between. (Task 3 tests.)
- **A wheel bound with two keys**, only the second modified: Conflict/Fix must see the second. (Task 3 test.)
- **Releasing Shift before Mouse5 on a /say slice**: must fall back to a click, not drop the line. (Task 4, checked in game.)
- **Old saved data with `emotes = {}` (empty list)**: still migrates to a wheel named "Emotes" with no slices, not to defaults. (Task 1 test.)

---

### Task 1: Saved data, migration and wheel slots (`Data.lua`)

**Files:**
- Create: `emote-wheel/EmoteWheel/Data.lua`
- Modify: `emote-wheel/EmoteWheel/Core.lua` (drop the `ns.OnLoaded` data block and old binding name; keep `DEFAULTS`, `MAX_EMOTES`, `DEFAULT_EMOTES`; add `ns.MAX_WHEELS = 4`, `ns.WHEEL_ACTIONS`)
- Modify: `emote-wheel/EmoteWheel/EmoteWheel.toc` (add `## SavedVariablesPerCharacter: EmoteWheelCharData`, `Data.lua` after `Core.lua`, version `0.2.0`)
- Test: `emote-wheel/tests/run.lua`

**Interfaces:**
- Produces:
  - `ns.WHEEL_ACTIONS = { "EMOTEWHEEL_OPEN", "EMOTEWHEEL_OPEN2", "EMOTEWHEEL_OPEN3", "EMOTEWHEEL_OPEN4" }`, `ns.MAX_WHEELS = 4`
  - `ns.data` = `EmoteWheelData` (account; KeyGuard keeps using `ns.data.guards`, `.lifted`, `.moved`, `.editorPoint`)
  - `ns.Data.Migrate(account: table) -> nil` — pure: `emotes` (list of tokens) → `wheels[1] = { name = "Emotes", slices = { {emote = t}, ... } }`; `guard = {key, action}` → `guards[key] = action`; removes `emotes`, `guard`; with neither `wheels` nor `emotes`, `wheels[1] = { name = "Emotes", slices = DEFAULT_EMOTES as slices }`; ensures `account.wheels` and `account.guards` are tables. Idempotent.
  - `ns.Data.Load(account: table, char: table) -> nil` — Migrate, keep references (called from `ns.OnLoaded` with `EmoteWheelData`/`EmoteWheelCharData`, creating them if nil), then `UpdateBindingLabels()`.
  - `ns.Data.Wheels() -> table` — the active set (`char.wheels` when `char.own`, else `account.wheels`), indexed by slot with gaps.
  - `ns.Data.Get(n: number) -> wheel|nil`
  - `ns.Data.Add() -> number|nil` — lowest free slot, `{ name = "Wheel " .. n, slices = {} }`; nil when full.
  - `ns.Data.Rename(n, name: string) -> boolean` — trims; false if empty or > 24 chars.
  - `ns.Data.Delete(n) -> nil` — empties the slot; others don't move.
  - `ns.Data.IsCharacterSpecific() -> boolean`; `ns.Data.SetCharacterSpecific(on: boolean) -> nil` — on: deep-copies the account wheels into `char.wheels` if `char.wheels` is nil; off: keeps `char.wheels`.
  - `ns.Data.UpdateBindingLabels() -> nil` — sets `_G["BINDING_NAME_" .. ns.WHEEL_ACTIONS[n]]` to `"Emote wheel: " .. name` or `"Emote wheel: (none) " .. n`. Add, Rename, Delete and SetCharacterSpecific call it.

- [ ] **Step 1: Write failing tests** in `tests/run.lua` (load `Core.lua`-free: give the test `ns` `MAX_EMOTES = 16`, `MAX_WHEELS = 4`, `WHEEL_ACTIONS`, `DEFAULT_EMOTES = {"WAVE","HELLO"}`, a no-op `ns.OnLoaded`, then `loadfile("EmoteWheel/Data.lua")`):

```lua
test("data: old saved format migrates", function()
    local acc = { emotes = { "WAVE", "POKE" }, guard = { key = "BUTTON5", action = "TOGGLEPINGLISTENER" } }
    ns.Data.Load(acc, {})
    eq(acc.wheels[1].name, "Emotes"); eq(acc.wheels[1].slices[2].emote, "POKE")
    eq(acc.guards.BUTTON5, "TOGGLEPINGLISTENER"); eq(acc.emotes, nil); eq(acc.guard, nil)
    ns.Data.Migrate(acc); eq(#acc.wheels[1].slices, 2, "idempotent")
end)
test("data: an empty old list stays empty; no data gets defaults", function()
    local acc = { emotes = {} }; ns.Data.Migrate(acc); eq(#acc.wheels[1].slices, 0)
    acc = {}; ns.Data.Migrate(acc); eq(acc.wheels[1].slices[1].emote, "WAVE")
end)
test("data: slots keep their place; labels follow", function()
    local acc = {}; ns.Data.Load(acc, {})
    eq(ns.Data.Add(), 2); eq(ns.Data.Add(), 3)
    ns.Data.Delete(2)
    eq(ns.Data.Get(3).name, "Wheel 3", "wheel 3 didn't move")
    eq(BINDING_NAME_EMOTEWHEEL_OPEN2, "Emote wheel: (none) 2")
    eq(ns.Data.Add(), 2, "gap filled"); eq(ns.Data.Add(), 4); eq(ns.Data.Add(), nil, "full")
    eq(ns.Data.Rename(1, "  RP lines "), true); eq(BINDING_NAME_EMOTEWHEEL_OPEN, "Emote wheel: RP lines")
    eq(ns.Data.Rename(1, "   "), false); eq(ns.Data.Rename(1, ("x"):rep(25)), false)
end)
test("data: character-specific wheels copy, switch and keep", function()
    local acc, char = {}, {}; ns.Data.Load(acc, char)
    ns.Data.Add() -- account: 1, 2
    ns.Data.SetCharacterSpecific(true)
    ns.Data.Delete(2); ns.Data.Rename(1, "Mine")
    eq(acc.wheels[2].name, "Wheel 2", "account untouched"); eq(ns.Data.Get(2), nil)
    eq(BINDING_NAME_EMOTEWHEEL_OPEN, "Emote wheel: Mine")
    ns.Data.SetCharacterSpecific(false); eq(ns.Data.Get(1).name, "Emotes")
    eq(BINDING_NAME_EMOTEWHEEL_OPEN2, "Emote wheel: Wheel 2")
    ns.Data.SetCharacterSpecific(true); eq(ns.Data.Get(1).name, "Mine", "copy kept")
end)
```

- [ ] **Step 2: Run** `(cd emote-wheel && luajit tests/run.lua)` — expect these 4 to FAIL (Data.lua missing).
- [ ] **Step 3: Implement `Data.lua`** with the interface above; update `Core.lua` and the `.toc`. Remove `BINDING_NAME_EMOTEWHEEL_OPEN` from Core.lua (Data sets it). `Wheel.lua`/`Editor.lua` still read `ns.data.emotes` until Tasks 4–5. The shared load test runs `/emotewheel`, which shows the Editor and lists the slices, so as a stopgap point the Editor's `chosen()` and `Wheel:Open`'s list at `ns.Data.Get(1).slices` mapped to tokens (`slice.emote`), or whatever the smallest change is that keeps both test suites green; Tasks 4–5 replace it.
- [ ] **Step 4: Run** both test suites; expect PASS.
- [ ] **Step 5: Commit** `EmoteWheel: saved wheels by slot, per-character set, migration`.

### Task 2: Slices (`Slices.lua`)

**Files:**
- Create: `emote-wheel/EmoteWheel/Slices.lua` (after `Emotes.lua` in the `.toc`)
- Test: `emote-wheel/tests/run.lua`

**Interfaces:**
- Consumes: `ns.Emotes.Label(token)`, `ns.Emotes.Perform(token)` (Emotes.lua, unchanged).
- Produces:
  - Slice shapes: `{ emote = token }` or `{ chat = "EMOTE"|"SAY"|"YELL", text = string, name = string|nil }`.
  - `ns.Slices.CHAT = { { "EMOTE", "/e" }, { "SAY", "/say" }, { "YELL", "/yell" } }` (editor choices, in this order).
  - `ns.Slices.Short(text: string, max: number = 14) -> string` — whole text if `#text <= max`, else first `max - 3` characters (trailing spaces trimmed) + `"..."`. Don't split a UTF-8 character: back up to a byte < 0x80 or ≥ 0xC0.
  - `ns.Slices.Label(slice) -> string` — emote: `Emotes.Label`; line: `name` if non-empty, else `Short(text)`.
  - `ns.Slices.FullText(slice) -> string|nil` — line: `"/e text"`, `"/say text"`, `"/yell text"`; emote: nil.
  - `ns.Slices.Clean(text: string) -> string|nil` — trimmed, cut to 255 bytes (UTF-8 safe as above), nil if empty.
  - `ns.Slices.NeedsKeyPress(slice) -> boolean` — true for `SAY` and `YELL`.
  - `ns.Slices.Perform(slice) -> nil` — emote: `Emotes.Perform`; line: `C_ChatInfo.SendChatMessage(text, chat)`, else global `SendChatMessage`.

- [ ] **Step 1: Write failing tests:**

```lua
test("slices: labels and shortening", function()
    eq(ns.Slices.Short("Well met"), "Well met")
    eq(ns.Slices.Short("Well met, traveller."), "Well met, t...")
    eq(ns.Slices.Short("Well met traveller", 12), "Well met...", "trailing space trimmed")
    eq(ns.Slices.Short("ééééééééééé", 14) :find("\195$"), nil, "no half character")
    eq(ns.Slices.Label({ chat = "SAY", text = "Well met, traveller.", name = "Greet" }), "Greet")
    eq(ns.Slices.Label({ chat = "SAY", text = "Hi", name = "" }), "Hi")
    eq(ns.Slices.FullText({ chat = "YELL", text = "For the Alliance!" }), "/yell For the Alliance!")
    eq(ns.Slices.Clean("  hi  "), "hi"); eq(ns.Slices.Clean("   "), nil); eq(#ns.Slices.Clean(("a"):rep(300)), 255)
    eq(ns.Slices.NeedsKeyPress({ chat = "EMOTE", text = "x" }), false)
    eq(ns.Slices.NeedsKeyPress({ chat = "SAY", text = "x" }), true)
end)
```

(Stub `ns.Emotes = { Label = function(t) return t end }` before loading.)

- [ ] **Step 2: Run** — FAIL. **Step 3: Implement.** **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `EmoteWheel: slices can be emotes or /e, /say, /yell lines`.

### Task 3: KeyGuard for every wheel key

**Files:**
- Modify: `emote-wheel/EmoteWheel/KeyGuard.lua`
- Test: `emote-wheel/tests/run.lua` (stub: add `ns.WHEEL_ACTIONS`, `IsControlKeyDown` from `game.ctrl`, `IsAltKeyDown` from `game.alt`, `ns.data = { guards = {} }`; update existing tests from `Conflict()`/`Guarded()`/`Fix()`/`Undo()` to the `n` forms below)

**Interfaces:**
- Consumes: `ns.WHEEL_ACTIONS`, `ns.data.guards` (plain key → guarded action), `ns.data.lifted`, `ns.data.moved`.
- Produces (unchanged: `Split`, `ModifiersHeld`, `KeyDown`, `KeyText`):
  - `KeyGuard.Keys(n) -> { key, ... }` — keys bound to `ns.WHEEL_ACTIONS[n]` (`GetBindingKey`), in order.
  - `KeyGuard.OpeningKey(n) -> key|nil` — the first of `Keys(n)` whose modifiers are exactly held (`Split` + `ModifiersHeld`; an unmodified key counts when no modifier is held), else `Keys(n)[1]`.
  - `KeyGuard.Conflict(n) -> base, action, label | nil` — first modified key of wheel n whose plain key's saved action (`savedAction`, counting a lifted one) is non-empty, not any wheel action, and not `guards[base]`.
  - `KeyGuard.Guarded(n) -> action, base | nil` — first modified key of wheel n whose plain key has `guards[base] == savedAction(base)`.
  - `KeyGuard.Fix(n) -> true` — sets `guards[base] = action` for every conflict of wheel n, then `check()`.
  - `KeyGuard.Undo(n) -> ok: boolean, shared: boolean` — for each plain key guarded through wheel n: if a modified key of **another** wheel has the same plain key, leave it (`shared = true`); else put back if lifted (false in combat) and remove the guard.
  - Lift rule: a **wheel key** is any modified key of any slot. `lift()` lifts `base` when some wheel key with `guards[base] == savedAction(base)` has exactly its modifiers held (other conditions as today). `ns.data.lifted` stays one record. `modifiersUp()` becomes "no wheel key with base `lifted.key` has its modifiers exactly held", so Shift→Ctrl on two Mouse5 wheels keeps the lift.
  - Login `repair` turns `moved` into `guards[key] = action` (was `guard = {...}`).

- [ ] **Step 1: Write failing tests** (stub bindings: `SHIFT-BUTTON5 = EMOTEWHEEL_OPEN`, `CTRL-BUTTON5 = EMOTEWHEEL_OPEN2`, `BUTTON5 = TOGGLEPINGLISTENER`):

```lua
test("key guard: Shift and Ctrl wheels on one plain key", function()
    loadKeyGuard(); game.bindings["CTRL-BUTTON5"] = "EMOTEWHEEL_OPEN2"
    eq(ns.KeyGuard.Conflict(2), "BUTTON5"); ns.KeyGuard.Fix(2)
    eq(ns.KeyGuard.Conflict(1), nil, "same guard covers wheel 1")
    game.ctrl = true; fire("MODIFIER_STATE_CHANGED"); eq(game.bindings.BUTTON5, nil, "lifted on Ctrl")
    game.ctrl = false; game.shift = true; tick(); eq(game.bindings.BUTTON5, nil, "kept across Ctrl to Shift")
    game.shift = false; tick(); eq(game.bindings.BUTTON5, "TOGGLEPINGLISTENER")
    local ok, shared = ns.KeyGuard.Undo(1); eq(ok, true); eq(shared, true)
    eq(ns.KeyGuard.Guarded(2), "TOGGLEPINGLISTENER", "wheel 2 still guarded")
    game.bindings["SHIFT-BUTTON5"] = nil; ok, shared = ns.KeyGuard.Undo(2); eq(shared, false)
    eq(ns.KeyGuard.Guarded(2), nil)
end)
test("key guard: Alt isn't a wheel key, so it doesn't lift", function()
    loadKeyGuard(); ns.KeyGuard.Fix(1)
    game.alt = true; fire("MODIFIER_STATE_CHANGED"); eq(game.bindings.BUTTON5, "TOGGLEPINGLISTENER")
end)
test("key guard: a wheel's second key is seen", function()
    loadKeyGuard(); game.bindings["SHIFT-BUTTON5"] = nil
    game.bindings.F7 = "EMOTEWHEEL_OPEN"; game.bindings["SHIFT-BUTTON5"] = "EMOTEWHEEL_OPEN"
    eq(ns.KeyGuard.Conflict(1), "BUTTON5")
end)
test("key guard: the opening key is the one whose modifiers are held", function()
    loadKeyGuard(); game.bindings.F7 = "EMOTEWHEEL_OPEN"
    game.shift = true; eq(ns.KeyGuard.OpeningKey(1), "SHIFT-BUTTON5")
    game.shift = false; eq(ns.KeyGuard.OpeningKey(1), "F7")
end)
```

(Stub `GetBindingKey` must return keys in a stable order: sort them, plain keys first, so `F7` precedes `SHIFT-BUTTON5`.)

- [ ] **Step 2: Run** — new tests FAIL. **Step 3: Implement.** **Step 4: Run** — all PASS (old KeyGuard tests updated, not deleted).
- [ ] **Step 5: Commit** `EmoteWheel: guard the plain key for every wheel key (Shift or Ctrl)`.

### Task 4: Bindings and the wheel per slot

**Files:**
- Modify: `emote-wheel/EmoteWheel/Bindings.xml` — 4 bindings, each `runOnUp="true" category="BINDING_HEADER_EMOTEWHEEL"`, body `EmoteWheel_OnKey(<n>, keystate);`.
- Modify: `emote-wheel/EmoteWheel/Wheel.lua`

**Interfaces:**
- Consumes: `ns.Data.Get(n)`, `ns.Slices.Label/FullText/NeedsKeyPress/Perform`, `ns.KeyGuard.OpeningKey(n)`, `ns.KeyGuard.Conflict(n)`, `ns.KeyGuard.KeyDown`.
- Produces: `Wheel:Open(n)`, `Wheel:OnKey(n, keystate)`, global `EmoteWheel_OnKey(n, keystate)`, `Wheel:IsShown()`.

- [ ] **Step 1: Bindings.xml** as above.
- [ ] **Step 2: Wheel.lua changes:**
  - State `current` (slot open) and `openKey` (`KeyGuard.OpeningKey(n)` at open); `keyHeld()` uses `openKey`.
  - `Open(n)`: no wheel → `UIErrorsFrame` "EmoteWheel: no wheel on this key. Add one in /emotewheel."; no slices → "EmoteWheel: <name> is empty. Add slices in /emotewheel."; conflict message uses `Conflict(n)`. Slices are `Data.Get(n).slices[1..MAX_EMOTES]`; labels via `Slices.Label`.
  - `OnKey(n, "down")` while a different slot is open: close, then open n.
  - `onKeyUp(fromPoll)`: the release poll in `update()` calls `onKeyUp(true)`. If `fromPoll` and the selected slice `NeedsKeyPress`, switch to click mode (`mode = "click"`, `catcher:Show()`), keep the selection, show the hint. Key-up from the binding calls `onKeyUp(false)` as today.
  - In click mode the selection still follows the cursor (as today).
  - Two new font strings: `frame.Hint` in the centre ("Click to say it" / "Click to yell it", shown only in that fallback); `frame.Full` under the wheel showing `Slices.FullText` of the selected slice (hidden for emotes and nothing selected), `GameFontHighlight`, width ≈ the wheel, word-wrapped.
- [ ] **Step 3: Run** `luajit shared/tests/run.lua` and `(cd emote-wheel && luajit tests/run.lua)` — PASS.
- [ ] **Step 4: Commit** `EmoteWheel: four key slots, lines on the wheel, click fallback for say/yell`.

### Task 5: Editor — wheel tabs, management, per-character, line form

**Files:**
- Modify: `emote-wheel/EmoteWheel/Editor.lua`
- Modify: `emote-wheel/EmoteWheel/Options.lua` (button tooltip: "Pick each wheel's slices (also /emotewheel).")

**Interfaces:**
- Consumes: everything from Data (Task 1), Slices (Task 2), KeyGuard `Conflict/Guarded/Fix/Undo/Keys(n)` (Task 3).
- Produces: `ns.Editor:Toggle()`, `ns.Editor:Refresh()` (KeyGuard's `UPDATE_BINDINGS` handler already calls it).

Patterns to copy: tabs as in `kill-on-sight/KillOnSight/Window.lua` (`PanelTabButtonTemplate`, `PanelTemplates_SetNumTabs/SetTab`); text prompt as `KILLONSIGHT_REASON` in `kill-on-sight/KillOnSight/Menu.lua` (`StaticPopupDialogs`, `hasEditBox`); multi-line input as `notes/Notes/Window.lua` (`ScrollingEditBoxTemplate`); confirm as `CRAFTPLANNER_FORGET` in `craft-planner/CraftPlanner/Options.lua`.

- [ ] **Step 1:** `selected` slot (first existing wheel, else nil). Tabs: one per existing wheel in slot order, labelled with its name, plus a "+" tab/button hidden when 4 exist (calls `Data.Add()`, selects it). Rebuild tabs in `Refresh`.
- [ ] **Step 2:** Header row for the selected wheel: name, **Rename** (popup `EMOTEWHEEL_RENAME`, maxLetters 24, rejects via `Data.Rename` returning false), **Delete** (popup `EMOTEWHEEL_DELETE`: "Delete the wheel %s? Its key stays bound to an empty slot."). With no wheels: show "No wheels yet. Click + to add one." and hide the lists.
- [ ] **Step 3:** `UICheckButtonTemplate` **Character-specific wheels**, tooltip "Give <ns.PlayerFullName()> their own wheels. Starts as a copy of your account's wheels." → `Data.SetCharacterSpecific`.
- [ ] **Step 4:** Left list reads `Data.Get(selected).slices`; rows show `Slices.Label`, with a grey prefix `/e`, `/say` or `/yell` for lines; clicking a line row opens the line form on it. Add/move/remove act on that list. Emote duplicates check `slice.emote` only.
- [ ] **Step 5:** **Add line** button above the right list. The line form replaces the right list while open: kind (three radio-style `UICheckButtonTemplate`s from `Slices.CHAT`, default `/e`), name (`InputBoxTemplate`, maxLetters 24, optional), text (`ScrollingEditBoxTemplate`, max 255), **Save** (disabled while `Slices.Clean(text)` is nil or the wheel already has 16 slices for a new line) and **Cancel**. Esc in the form cancels the form, not the window.
- [ ] **Step 6:** Footer per selected wheel: `KeyGuard.Keys(selected)` for the key text, `Conflict(selected)`/`Guarded(selected)` for Fix/Undo. If `Undo` returns `shared`, the Undo tooltip and an `UIErrorsFrame` message say "Still on: another wheel uses this key." Remove the Defaults button.
- [ ] **Step 7:** Run all three Done checks — PASS. Then `/reload`-free sanity: the shared load test runs `/emotewheel`, so the editor's `create()` must not error against the stub.
- [ ] **Step 8: Commit** `EmoteWheel: editor for several wheels, lines and per-character wheels`.

### Task 6: Docs and hand-off

**Files:**
- Modify: `emote-wheel/EmoteWheel/README.txt` (players, ≤78 columns, plain text): wheels (add/name/delete, up to 4, keys in Keybindings named after the wheel), lines (/e, /say, /yell; say/yell outdoors need the key or a click: if you let go of Shift first, click to send), Character-specific wheels, the ping section mentioning Ctrl too.
- Modify: `emote-wheel/DEVELOPMENT.md`: install line says it's symlinked; full behaviour as above; APIs (`C_ChatInfo.SendChatMessage` HasRestrictions, `BINDING_NAME_*` set at runtime); the untested-in-game list from the spec's "To check in game".
- Modify: `docs/forever-notes.md`: add the verified (from source) fact: Keybindings lists only bindings declared in an addon's `Bindings.xml` at load (`Blizzard_SettingsDefinitions_Frame/Keybindings.lua`); no runtime adding or hiding.
- Modify: memory `emote-wheel-status.md` (outside the repo) with the new unverified assumptions.

- [ ] **Step 1:** Write the docs.
- [ ] **Step 2:** Run the three Done checks; confirm the symlink `_forever_/Interface/AddOns/EmoteWheel` still points at `emote-wheel/EmoteWheel` (it does as of 2026-11-23).
- [ ] **Step 3: Commit** `EmoteWheel: docs for several wheels and lines`.
- [ ] **Step 4:** Tell the user what to check in game (spec, "To check in game").
