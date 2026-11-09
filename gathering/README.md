# Gathering

A World of Warcraft: Forever addon (interface 16001) that automatically rotates **Find Herbs**, **Find Minerals** and **Find Treasure** (if your character knows it).

- Switches only out of combat, never while casting, looting, dead or on a flight path.
- Tracking types the client lets stay on together are detected and kept on instead of rotated.
- `C_Minimap.SetTracking` is not a protected function in this build's API docs, so switching runs on a timer. If the game ever refuses it, the addon falls back to switching on key presses while you're moving (keys are passed through to the game), and tells you.

## Install

Link or copy the `Gathering` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **Gathering**, or `/gath options`.

## Commands

| Command | Effect |
|---|---|
| `/gath` | Status |
| `/gath toggle` (`on`/`off`) | Turn switching on/off (put it in a macro to bind it to a key) |
| `/gath interval 5` | Seconds between switches (2–60) |
| `/gath moving` | Only switch while moving |
| `/gath track herb\|ore\|treasure` | Include/exclude a tracking spell from the rotation |
| `/gath debug` | Debug messages |

## Tests

```sh
luajit tests/run.lua   # switcher logic against a simulated tracking API
```
