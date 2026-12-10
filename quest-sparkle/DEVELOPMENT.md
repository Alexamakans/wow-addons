# QuestSparkle development

Design: `docs/superpowers/specs/2026-12-10-quest-sparkle-design.md`.

## Install for development

Symlinked into `~/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/QuestSparkle`.

## Tests

```sh
luajit tests/run.lua   # from quest-sparkle/
```

They cover the tooltip classification and saving/restoring the CVars.

## How it works

- While enabled it sets `SoftTargetInteract` 3, `SoftTargetInteractArc` 2,
  `SoftTargetInteractRange` 30, `SoftTargetNameplateInteract` 1 and
  `SoftTargetTooltipInteract` 1 (`CVars.lua`). Originals are saved in
  `QuestSparkleState.cvars` when first changed and restored when turned off.
  A 2 s ticker re-applies them, since Fishing restores its own saved values
  when a pole comes off. The arc matters: with the default arc the game only
  picks an object once you are in interact range.
- `Main.lua`: on soft-interact changes, nameplate add/remove and quest log
  updates (plus a 0.3 s re-check) it reads `C_TooltipInfo.GetWorldCursor()`.
  `Detect.IsQuestObject` says true when the first line is the object's name
  and a QuestObjective line (type 8) is unfinished (`x/y` with x < y, or no
  count); nil when the tooltip is for something else (the mouse is over it),
  then the last answer for that GUID is used.
- `Sparkle.lua`: one frame parented to the object's nameplate, six
  `Interface\Cooldown\star4` textures (ADD blend, gold) placed by `OnUpdate`.

## Verified in game (2026-12-10)

See `docs/forever-notes.md` (soft interact on game objects).

## Not yet checked in game

- How the sparkles look and where they sit relative to the cogwheel.
- `Interface\Cooldown\star4` loads on Forever.
- A finished objective stops sparkling right after looting.
- Fishing and QuestSparkle together keep soft interact on.
- Turning the addon off restores the CVars.
