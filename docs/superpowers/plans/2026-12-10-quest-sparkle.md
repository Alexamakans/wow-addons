# QuestSparkle Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Animated sparkles on the nameplate of the soft-interact world object when it is needed for an unfinished quest objective.

**Architecture:** Soft-target CVars give the faced object a nameplate and a world-cursor tooltip. A pure classifier reads the tooltip lines; a sparkle frame parented to the object's nameplate orbits and twinkles via `OnUpdate`.

**Tech Stack:** Lua (WoW Forever 16001), luajit offline tests.

**Spec:** `docs/superpowers/specs/2026-12-10-quest-sparkle-design.md`

## Global Constraints

- Interface `16001`; no third-party libs; `Common.lua` first in the `.toc`, synced by `scripts/sync-shared.sh`.
- No chat output for results; chat only for the `/questsparkle` toggle confirmation and help.
- CVars while enabled: `SoftTargetInteract` 3, `SoftTargetInteractArc` 2, `SoftTargetInteractRange` 30, `SoftTargetNameplateInteract` 1, `SoftTargetTooltipInteract` 1; originals restored when turned off.

## Review Focus

- Tooltip from a mouseover object, not the faced one: first line must equal `UnitName("softinteract")`, else no sparkle.
- Finished objective `12/12`: no sparkle. Objective without a count: sparkle.
- Secret name or line text: no sparkle, no error.
- Nameplate missing or forbidden: no sparkle, no error.
- Fishing restoring its CVars after unequipping: reapplied by a 2 s ticker.

---

### Task 1: Tooltip classifier

**Files:** Create `quest-sparkle/QuestSparkle/Detect.lua`, `quest-sparkle/tests/run.lua`

**Interfaces:** Produces `ns.Detect.IsQuestObject(lines, name) -> boolean`; `lines` is `C_TooltipInfo` `lines` (`{type, leftText}`), types: 8 QuestObjective.

- [ ] Tests: unfinished `2/12` true; `12/12` false; name mismatch false; no objective line false; objective without count true; nil lines/name false; secret text false (via `ns.IsSecret` stub); several objectives, one unfinished, true.
- [ ] Run `(cd quest-sparkle && luajit tests/run.lua)`: fails, then implement, then passes.

### Task 2: Addon shell, CVars, sparkles, events

**Files:** Create `QuestSparkle.toc`, `Core.lua` (DEFAULTS `enabled = true`, saved `QuestSparkleState.cvars`), `CVars.lua` (`ns.CVars.Apply()`, `ns.CVars.Restore()`), `Sparkle.lua` (`ns.Sparkle.Show(plate)`, `ns.Sparkle.Hide()`), `Main.lua` (`ns.Main.Update()`, events), `Options.lua`, `Commands.lua`, `README.txt`; `DEVELOPMENT.md`.

- Sparkle: one frame, 6 `Interface\Cooldown\star4` textures, ADD blend, gold; `OnUpdate` places them on an ellipse around the plate centre, each twinkling (alpha and size sine, phase offset). Frame shown only while a quest object is faced.
- Main: on `PLAYER_SOFT_INTERACT_CHANGED`, `NAME_PLATE_UNIT_ADDED/REMOVED`, `QUEST_LOG_UPDATE` (plus `C_Timer.After(0.3)` re-check) and on toggle, run `Update()`.
- Tests: CVars applied and restored (originals kept across re-apply).
- [ ] Run all three Done commands; symlink into Forever AddOns; commit.

### Task 3: Notes

- [ ] Add the 2026-12-10 findings to `docs/forever-notes.md`; memory status entry; commit.
