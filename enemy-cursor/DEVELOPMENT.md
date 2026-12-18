# EnemyCursor: development

For working on EnemyCursor in this repository. What it does is in [`EnemyCursor/README.txt`](EnemyCursor/README.txt), which ships with the addon. Design: `docs/superpowers/specs/2026-11-29-enemy-cursor-design.md`.

## Install

Link or copy the `EnemyCursor` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua   # the enemy check, set/reset, re-entry guard and hook wiring
```

## Detailed behaviour

- Enemy: `UnitIsPlayer("mouseover")` and `UnitFactionGroup("mouseover")` differs from the player's. A nil or secret faction counts as not an enemy. The PvP flag is ignored.
- While hovering an enemy, `SetCursorByMode(Enum.Cursormode[settings.cursor])` runs from each enabled hook. On leaving (or turning it off, or choosing a cursor while not hovering), `ResetCursor()` runs once.
- The game re-picks its world cursor every frame, so a cursor set by an addon flickers (see `docs/forever-notes.md`). To win as many frames as possible, `Hooks.lua` sets it from six places: our frame's `OnUpdate`, a `C_Timer.NewTicker(0)`, `CURSOR_CHANGED`, `UPDATE_MOUSEOVER_UNIT`, a looping animation's `OnUpdate`, and `GameTooltip`'s `OnUpdate` plus the unit tooltip post-call. Each is a `hook*` setting.
- Flicker: with the hardware cursor on, the game's world cursor wins some frames. `HardwareCursor` 0 (the game draws the cursor) removes the flicker entirely, applied at once without a restart (in game, 2026-11-30). The `noFlicker` option sets it (`Swap.ApplyCursorDrawing`: on change, and at login while on; off sets 1 back; skipped if the CVar doesn't exist).
- Clicks: the game clears `mouseover` while a mouse button is down and only brings it back once the mouse moves (in game, 2026-11-30). If ours was showing when a button went down, it stays (the same key, "can't" or not) while the button is held and afterwards until `GetCursorPosition` changes. A unit walking out from under a still mouse, with no click, still resets.
- `CURSOR_CHANGED` is synchronous and may fire inside `SetCursorByMode`; `Swap.Tick` ignores calls made while it is setting the cursor.
- `anyUnit` (testing; Options, `/enemycursor test`): any `mouseover` unit gets the cursor, NPCs and friendlies included.
- "Can't" versions: the picker doesn't offer them (`ns.Listed`); `ns.CANT` maps each cursor to its own (`<X>ErrorCursor` modes, `Unable<file>` images; your image has none). Beyond the `cantRange` distance (`CheckInteractDistance("mouseover", 3)` about 10 yd by default, 4 about 28 yd, 0 never) that version shows, as the game greys its own cursors. Not checked in combat (`InCombatLockdown()`), nor when the check is missing or errors, nor when the game lacks the "can't" image: the normal cursor shows then.
- While a spell is targeting (`SpellIsTargeting()`) or something is held on the cursor (`GetCursorInfo()`), the game's cursor is left alone and ours is reset once.
- A saved cursor name missing from `Enum.Cursormode` does nothing.
- Image cursors: `SetCursor(path)` takes an image path (Blizzard's `VehicleSeatIndicator.lua` sets `Interface\CURSOR\Driver` and `\Gunner` this way; Gunner checked in game over a world unit, 2026-11-30). The picker offers Driver, Gunner and the 31 other `Interface\Cursor\` images in the community listfile (from all WoW versions; no 2x or `crosshair/` copies), each with its `Unable` version, and "Your image", which uses `settings.customPath` (default `Interface\AddOns\EnemyCursor\Custom`). `Custom.*` in the addon folder is git-ignored, and `scripts/package.sh` leaves git-ignored files out of zips.
- The picker hides an image tile when `GetFileIDFromPath(path)` is nil (`ns.Available`). The check is trusted only when the function exists, doesn't error and knows Gunner; otherwise every tile shows.
- The picker lists `ns.CURSORS` (`Cursors.lua`): all 93 `Enum.Cursormode` cursors but NoCursor and CustomCursor, the "can't" (`*ErrorCursor`) versions last. 52 have an `Interface\Cursor\` image (`Unable*` for the error ones); the rest show by name.

## Not yet checked in game

- Which hooks reduce the flicker, and whether all six together beat `OnUpdate` alone.
- That the animation hook and the zero-interval ticker run every frame.
- That every `Interface\Cursor\` image shows in the picker, and that every listed mode name exists in `Enum.Cursormode` (the cursors without an image especially).
- That `GetFileIDFromPath` exists on Forever and knows `Interface\CURSOR\Gunner` (if not, every image tile shows, missing ones blank), and which listfile images Forever has.
- Whether the game's own "can't" cursor over enemy players follows interaction range, and at which distance; whether `CheckInteractDistance` works on enemy players and in combat (it's skipped in combat for now).
- That a custom image works as a cursor: which formats and sizes, whether a new file needs a game restart, and what an unknown path does (probably the default cursor, or none).
- That the path box and "Your image" tile behave (the tile shows the image; Enter picks it).
- That the picker opens in front of the Settings panel (DIALOG strata, raised).
- That `ResetCursor()` after picking something up doesn't hide the held item's icon.
- That `CURSOR_CHANGED` doesn't fire in a loop with the cursor being set.
