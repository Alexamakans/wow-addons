# ItemTags Disenchant Button Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `/click ItemTagsDisenchant` (or a key binding) disenchants the first bag item with the disenchant tag.

**Architecture:** New `ItemTags/Disenchant.lua`: pure `TagID`/`FindTarget`, plus a `SecureActionButtonTemplate` button retargeted out of combat. `Bindings.xml` adds a CLICK binding; Options gets a tag dropdown.

**Tech Stack:** Lua 5.1 (WoW Forever 16001), luajit tests.

**Spec:** `docs/superpowers/specs/2026-12-21-itemtags-disenchant-button-design.md`

## Global Constraints

- Spell 13262. Button global name `ItemTagsDisenchant`. Attributes only changed out of `InCombatLockdown()`.
- `useOnKeyDown = false`: `/click Name` sends an up click (`SlashCommands.lua`, `down` defaults false), so the button must act on up.
- No dependency on ItemLock: read the `ItemLockItems` global if present.

## Review Focus

- Chosen tag deleted: falls back to a tag named "DE" (test in Task 1).
- Item locked by the client mid-cast: skipped (test in Task 1).
- Secret values from container info: treated as no item (guard with `ns.IsSecret`).
- No target: `type` cleared, a press does nothing (test in Task 2).
- Combat: changes deferred to `PLAYER_REGEN_ENABLED` (test in Task 2).

---

### Task 1: Target picking

**Files:** Create `item-tags/ItemTags/Disenchant.lua`; modify `ItemTags.toc` (after `Tags.lua`), `Core.lua` (`disenchantTag = 0`); test `item-tags/tests/run.lua`.

**Interfaces — Produces:** `ns.Disenchant.AUTO = 0`, `NONE = -1`; `Disenchant.TagID() -> tagID|nil` (from `ns.settings.disenchantTag`); `Disenchant.FindTarget(tagID) -> bag, slot | nil`.

- [ ] Tests: `TagID` auto finds "de" case-insensitively; chosen tag wins; deleted chosen tag falls back; NONE gives nil. `FindTarget` skips untagged, ItemLock'd, client-locked, white-quality and non-weapon/armour items, returns bags 0..4 in slot order.
- [ ] Implement; run `cd item-tags && luajit tests/run.lua`; PASS.

### Task 2: Secure button, binding, option

**Files:** `Disenchant.lua`, new `ItemTags/Bindings.xml`, `Options.lua`; tests in `item-tags/tests/run.lua`.

- [ ] Button: `type=spell`, `spell=13262`, `target-bag`/`target-slot`; no target clears `type`. `Disenchant.Update()` defers in combat. Events: `BAG_UPDATE_DELAYED`, `ITEM_LOCK_CHANGED`, `PLAYER_REGEN_ENABLED`, `Tags:OnChange`, setting change.
- [ ] Binding `CLICK ItemTagsDisenchant:LeftButton`, label via `_G["BINDING_NAME_CLICK ItemTagsDisenchant:LeftButton"]`.
- [ ] Dropdown "Disenchant tag": Automatic (tag named DE), every tag, None.
- [ ] Tests: attributes set / cleared; in combat nothing changes until regen.

### Task 3: Docs and checks

- [ ] README.txt section, DEVELOPMENT.md, CHANGELOG `## Unreleased`, forever-notes (`/click` up-click fact from source).
- [ ] Run the three Done checks; commit.
