# CraftPlanner: "Draw from" with per-character overrides

## Why

The option "Characters whose items are used" has too long a name. Separately,
the user wants a per-character overlay on top of its account-wide choice.

## What changes

- **Name**: the option row becomes **"Draw from"** (button "Choose..."). The
  detail goes in its tooltip: which characters' bags, bank and mail the craft
  queues may use, and which of them may be picked to craft reagents; a name's
  submenu overrides that for the character you're logged in as.
- **Overlay (approach A)**: same single menu. Each character row is a checkbox
  (the account-wide value, as today) with a submenu of three radios for the
  logged-in character:
  - "Account (on)" / "Account (off)": follow the account value (default)
  - "Always"
  - "Never"

  A row with an override set shows it in its label, e.g. `Bob Jones (never)`.

```
Draw from
  [x] Alice Smith          >  (•) Account (on)
  [ ] Bob Jones (never)    >  ( ) Always
                              ( ) Never
```

## Approaches considered

- **A. Submenu per name in one menu (picked).** One place, each name shows its
  effective state, account changes still reach every character.
- B. A separate full list per character that replaces the account list once
  enabled. Rejected: account changes stop reaching those characters, so it is
  a replacement rather than an overlay.
- C. Two option rows (account / this character). Same model as A, but you
  must open both menus to see what applies.

## Design

- Storage stays in the account-wide `CraftPlannerData` (no new
  SavedVariables): `data.overrides[viewerGuid][guid] = true | false`.
  Absent means "follow the account value" (`data.optOut`, unchanged).
- `Queue:IsUsable(guid, viewer)`: the viewer's override if set, else the
  account value. `Queue:Override(viewer, guid)` and
  `Queue:SetOverride(viewer, guid, value or nil)` read and write it; an empty
  viewer table is dropped. Every caller passes `UnitGUID("player")`.
- `Queue:ForgetChar(guid)` also drops that character's own overrides and every
  override about it.
- Tests (`craft-planner/tests/run.lua`): override beats account value both
  ways, clearing it falls back, ForgetChar clears both directions.
- Docs: README.txt and DEVELOPMENT.md use the new name and describe the
  submenu.

## Evidence and in-game checks

- A checkbox description with its own submenu is used by Blizzard code that
  loads on Forever (`Blizzard_GroupFinder_VanillaStyle/
  Blizzard_LFGVanilla_Browse.lua`, `AllowLoadGameType: classic, camelot`).
  Radios in submenus are already used in this repo (MailStash, ProfessionPlan).
- Needs checking in game: clicking the row toggles the account value while
  hovering opens the submenu, and the label updates after a change.

## Left to the builder

Exact tooltip wording; the order of the radios.
