# QuestSparkle design (2026-12-10)

## Intent

Make world objects you still need for a quest (crates, plants, barrels) easy to
spot: animated sparkles around the object you are facing, only when it is a
quest object, so it stands out from chairs and mailboxes.

## Findings (in game, 2026-12-10)

With `SoftTargetInteract` 3, `SoftTargetNameplateInteract` 1 and
`SoftTargetIconGameObject` 1, facing "Pupellyverbos Port" (a quest object):

- `UnitName("softinteract")` gives the name, `UnitIsGameObject` true,
  `C_NamePlate.GetNamePlateForUnit("softinteract")` gives `NamePlate7`, not
  forbidden. The game's cogwheel interact icon shows on it.
- `UnitHasLootInteraction("softinteract")` is false even for this quest object.
- `UnitGUID` is `GameObject-0-5896-0-8370228-2068-F216901B0E`.
- `C_TooltipInfo.GetUnit("softinteract")` returns nothing.
- With `SoftTargetTooltipInteract` 1, `C_TooltipInfo.GetWorldCursor()` returns
  lines: type 0 "Pupellyverbos Port", type 17 (QuestTitle) "Whiskey Slim's Lost
  Grog", type 8 (QuestObjective) "2/12 Pupellyverbos Port".
- `SoftTargetInteractRange` stores any value, but the real reach is about 20-25
  yards.

Addons cannot see world objects any other way, so only the one soft-interact
object can be marked.

## Approaches

- A. Sparkles on the soft-interact object's nameplate, quest status from the
  world-cursor tooltip. **Chosen**: the only route that works.
- B. Mark every quest object in view. Impossible: no API lists world objects.
- C. Detect quest objects by name against quest log objectives. Rejected:
  objective names often differ from the object's name.

## Design

- Addon `QuestSparkle` in `quest-sparkle/QuestSparkle/`.
- While enabled, sets `SoftTargetInteract` 3, `SoftTargetInteractArc` 2,
  `SoftTargetInteractRange` 30 (Fishing's values), `SoftTargetNameplateInteract`
  1 and `SoftTargetTooltipInteract` 1. Original values are saved on first change
  and restored when turned off. Re-applied every 2 s, since
  Fishing restores its own saved values when a pole comes off.
- On `PLAYER_SOFT_INTERACT_CHANGED`, `NAME_PLATE_UNIT_ADDED/REMOVED`,
  `QUEST_LOG_UPDATE` (and shortly after, as the tooltip may update late): read
  `C_TooltipInfo.GetWorldCursor()`. It counts as a quest object when its first
  line equals `UnitName("softinteract")` (so a mouseover tooltip is not mistaken
  for it) and it has a QuestObjective line that is not finished: `x/y` with
  x < y, or no count at all. Secret values are treated as "not quest".
- Sparkles: a frame on the object's nameplate (not changing Blizzard's frame)
  with a handful of `Interface\Cooldown\star4` stars (additive blend, gold) that
  orbit and twinkle, driven by `OnUpdate`. Hidden when the target changes or
  the plate goes away.
- `/questsparkle` toggles on/off (also `on`, `off`); options window has the
  same checkbox.
- Pure logic tested offline: the tooltip classification.

## Left to check in game

- How the sparkles look and where they sit relative to the cogwheel.
- `star4` loads on Forever (Blizzard uses it in Cooldown and heirloom XML).
- Finished objectives (12/12) are not sparkled; the tooltip updates after
  looting.
- Fishing and QuestSparkle together keep soft interact on.
