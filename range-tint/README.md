# RangeTint

A World of Warcraft: Forever addon (interface 16001) that turns an action button's icon red while your target is out of that action's range.

- The game's own range indicator only turns the keybind text red. RangeTint colours the whole icon.
- Only actions with a range are tinted. Self-buffs and other actions without a range are left alone.
- An out-of-range icon is red even if the action is also unusable or you're out of mana. Back in range, the icon goes back to the game's own colour: white, blue for no mana, or grey for unusable.
- It checks five times a second, and only while you have a target.
- It works on the main bar and the extra action bars. The pet bar isn't tinted.

## Install

Link or copy the `RangeTint` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **RangeTint**, or `/rangetint options`: turn the tint on or off, and pick its colour.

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
