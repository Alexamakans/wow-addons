# LeashList: development

What it does is in [`LeashList/README.txt`](LeashList/README.txt), which ships with the addon. The rules and their sources are in [the design](../docs/superpowers/specs/2026-12-24-leash-list-design.md).

## Install

Link the `LeashList` folder into `_forever_/Interface/AddOns/`, then restart the game.

## Tests

```sh
luajit tests/run.lua   # leash timing, and tracking on simulated nameplates
```

## Files

- `Leash.lua`: timing rules and the list of mobs, no game calls.
- `Track.lua`: reads nameplates every 0.2 s in combat, and `UNIT_COMBAT`, `UNIT_DIED` and your casts.
- `List.lua`: the frame, with samples in Edit Mode.

## Untested in game

Everything. In particular:

- The leash lengths. The number a mob shows when it turns back is the error: 0 is right, 3 means 3 seconds too long, and staying at 0 means too short.
- Whether a pack shares its timer (hit one of two mobs pulled together, then run) and separate pulls don't.
- Whether being hit while running extends the leash. Sources disagree; here it doesn't.
- Whether `UNIT_COMBAT` arrives for nameplate units, not only the target.
- Whether `UnitThreatSituation` is readable in combat and goes nil when a mob turns back.
- Whether wand shots count: they need `UNIT_SPELLCAST_SUCCEEDED` per shot, or they look like damage-over-time ticks.
