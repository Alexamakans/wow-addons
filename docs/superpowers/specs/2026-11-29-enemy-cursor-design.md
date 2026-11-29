# EnemyCursor design (2026-11-29)

## Intent

While the mouse is over an enemy-faction player, the cursor becomes one of the
game's built-in cursors, picked by the player.

## Findings (in game, 2026-11-29)

- `SetCursor("INSPECT_CURSOR")` from a 30 ms `C_Timer` ticker works over a world
  unit but flickers heavily: the game picks its own world cursor every frame.
- From `OnUpdate`, `SetCursor` and `SetCursorByMode(Enum.Cursormode.InspectCursor)`
  both flicker less; `SetCursorByMode` was best. It still flickers with the mouse
  still.
- Adding a `CURSOR_CHANGED` handler made no visible difference.

No way to fully own the world cursor was found, so the goal is to cover as much
of the frame's flow as possible.

## Approaches

- A. Swap the cursor, accept flicker. **Chosen**, extended to set the cursor from
  many points in the frame loop.
- B. Draw the chosen cursor image beside the real cursor (steady, two cursors).
  Rejected by the user.
- C. Both. Rejected by the user.

## Design

- Enemy: `UnitIsPlayer("mouseover")` and `UnitFactionGroup("mouseover")` differs
  from the player's (PvP flag ignored). Both are readable on mouseover
  (docs/forever-notes.md).
- While hovering an enemy, `SetCursorByMode(mode)` runs from each enabled hook:
  1. `OnUpdate` on our frame
  2. a `C_Timer.NewTicker(0)` ticker
  3. `CURSOR_CHANGED`
  4. `UPDATE_MOUSEOVER_UNIT`
  5. a looping AnimationGroup's `OnUpdate`
  6. `GameTooltip`'s `OnUpdate` and the unit tooltip post-call
- On leaving the enemy, `ResetCursor()` once.
- Settings: enabled, chosen cursor mode, one checkbox per hook (all on) so their
  effect can be compared in game.
- Picker window (`/enemycursor`, and a button in the options): a grid of the
  `Enum.Cursormode` cursors with their `Interface\Cursor\` image; click to pick.
  Cursors without a known image show their name.

## Left to the builder

Which modes to list (skip NoCursor, UI move/resize, gamepad), image path per mode,
window layout following the repo's existing windows.
