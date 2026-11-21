# RangeTint: development

For working on RangeTint in this repository. What it does is in [`RangeTint/README.txt`](RangeTint/README.txt), which ships with the addon.

## Install

Link or copy the `RangeTint` folder into `_forever_/Interface/AddOns/` and restart the client.

## Tests

```sh
luajit tests/run.lua   # tinting stubbed action buttons in and out of range
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that turns an action button's icon red while your target is out of that action's range. The game itself only turns the keybind text red.

- Actions without a range, like self-buffs, are never tinted.
- Red wins over the game's grey (unusable) and blue (no mana). Back in range, the game's colour returns.
- Covers the main bar, the extra bars and stance/form bars, not the pet bar.
