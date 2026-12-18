# Gathering: development

For working on Gathering in this repository. What it does is in [`Gathering/README.txt`](Gathering/README.txt), which ships with the addon.

## Install

Link or copy the `Gathering` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua   # switcher logic against a simulated tracking API
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that automatically rotates **Find Herbs**, **Find Minerals** and **Find Treasure** (if your character knows it).

- Switches only out of combat, never while casting, looting, dead or on a flight path.
- Tracking types the client lets stay on together are detected and kept on instead of rotated.
- `C_Minimap.SetTracking` is not a protected function in this build's API docs, so switching runs on a timer. If the game ever refuses it, the addon falls back to switching on key presses while you're moving (keys are passed through to the game), and tells you.
