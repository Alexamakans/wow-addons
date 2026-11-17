# RangeTint

A World of Warcraft: Forever addon (interface 16001) that turns an action button's icon red while your target is out of that action's range. The game itself only turns the keybind text red.

- Actions without a range, like self-buffs, are never tinted.
- Red wins over the game's grey (unusable) and blue (no mana). Back in range, the game's colour returns.
- Covers the main bar, the extra bars and stance/form bars, not the pet bar.

## Install

Link or copy the `RangeTint` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **RangeTint**, or `/rangetint options`: turn the tint on or off and pick its colour.

## Commands

| Command | Effect |
|---|---|
| `/rangetint` (`/rtint`) | Show whether the tint is on |
| `/rangetint toggle` (`on`, `off`) | Turn the tint on or off |
| `/rangetint options` | Open the options window |

## Tests

```sh
luajit tests/run.lua   # tinting stubbed action buttons in and out of range
```
