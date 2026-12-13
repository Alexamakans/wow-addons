# CraftPlanner "Draw from" Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rename the option to "Draw from" and add per-character overrides of its account-wide choice.

**Architecture:** Overrides live in `CraftPlannerData.overrides[viewer][guid]`; `Queue:IsUsable(guid, viewer)` resolves them. The options menu gives each checkbox a submenu of three radios.

**Tech Stack:** Lua 5.1 (WoW addon), luajit tests.

**Spec:** `docs/superpowers/specs/2026-12-13-craftplanner-draw-from-design.md`

## Global Constraints

- WoW Forever only; no third-party libraries; no chat output.
- Done = `luajit shared/tests/run.lua`, `(cd craft-planner && luajit tests/run.lua)`, `scripts/sync-shared.sh --check` all pass.

## Review Focus

- Override set to `false` must win over account "on" (a `false` value is easy to lose with `or`).
- A character forgotten while it has overrides, or is the target of others' overrides: no stale entries.
- Clearing the last override of a viewer leaves no empty table behind.
- Callers that forget to pass the viewer must still get the account value.

---

### Task 1: Queue overrides

**Files:** Modify `craft-planner/CraftPlanner/Queue.lua`; Test `craft-planner/tests/run.lua`

**Produces:** `Queue:IsUsable(guid, viewer) -> bool`, `Queue:Override(viewer, guid) -> true|false|nil`, `Queue:SetOverride(viewer, guid, value)` (`nil` clears), `ForgetChar` also clears overrides by and about `guid`.

- [ ] Test `queue: per-character override beats the account value`: account on + override false -> false; account off + override true -> true; `SetOverride(viewer, A, nil)` -> back to account value and `data.overrides[viewer] == nil`; `IsUsable(A)` without viewer ignores overrides.
- [ ] Test `queue: ForgetChar clears overrides both ways`: overrides[A][X] and overrides[X][A] set, `ForgetChar(A)` -> `data.overrides[A] == nil`, `q:Override(X, A) == nil`.
- [ ] Run, see them fail; implement; run, see them pass; commit.

### Task 2: Callers and menu

**Files:** Modify `CraftPlanner/State.lua`, `CraftPlanner/Tracker.lua`, `CraftPlanner/Options.lua`, `CraftPlanner/README.txt`, `DEVELOPMENT.md`

- [ ] Every `ns.queue:IsUsable(g)` call passes `UnitGUID("player")`.
- [ ] Options row "Draw from", button "Choose...", tooltip explains items + crafters + the submenu. Menu title "Draw from". Checkbox toggles the account value; label gets " (always)"/" (never)" for the logged-in character's override; submenu radios "Account (on)"/"Account (off)", "Always", "Never".
- [ ] README/DEVELOPMENT use the new name; DEVELOPMENT lists the submenu as untested in game.
- [ ] Run the three Done commands; commit.
