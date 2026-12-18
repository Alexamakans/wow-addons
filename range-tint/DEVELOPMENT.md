# RangeTint: development

For working on RangeTint in this repository. What it does is in [`RangeTint/README.txt`](RangeTint/README.txt), which ships with the addon.

## Install

Link or copy the `RangeTint` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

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
- Covers Bartender4's bars: every LibActionButton-1.0 button in `LibStub("LibActionButton-1.0").buttonRegistry`. Those have no `UpdateUsable`, so the tint is put back from a hook on the icon's `SetVertexColor`, and removed with `button:UpdateAction(true)`. A button with an action slot uses the slot's range like Blizzard's; others ask `button:IsInRange()`.
- The tint follows the same event as the red keybind (`ACTION_RANGE_CHECK_UPDATE`), so both change together; between events it polls `C_ActionBar.IsActionInRange` five times a second. A slot's saved event answer is dropped when its range check is turned off (button swapped to another slot) or the slot changes.

## Not yet checked in game

- That the icon now turns red at the same moment as the keybind.
- Everything Bartender4: that it and LibActionButton-1.0 load on Forever, that `buttonRegistry` and `IsInRange` behave as assumed, and that the tint stays put through Bartender's own icon updates.
