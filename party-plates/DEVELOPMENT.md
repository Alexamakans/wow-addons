# PartyPlates: development

For working on PartyPlates in this repository. What it does is in [`PartyPlates/README.txt`](PartyPlates/README.txt), which ships with the addon.

## Install

Link or copy the `PartyPlates` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua   # styling against stubbed nameplates
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that makes your party members' nameplates stand out.

For everyone in your party or raid (not you):

- a **border** around the health bar, gold by default (**Border colour** in the options, or `/pplates color`),
- a bigger plate (**Size**, 120% by default), scaled evenly and growing upwards from the plate's bottom edge,
- optionally **class-coloured health bars** (on by default),
- **drawn on top** of everyone else's plates (on by default). Among themselves, party members' plates keep their usual order.

Everyone else's nameplates are left as they are. Plates update as people join and leave the group.

You need friendly nameplates turned on to see your party's plates (Esc → Options → Nameplates, or the default `Shift+V`).

**Instances:** inside dungeons and raids the game doesn't let addons change friendly nameplates, so they look normal there. The game's own nameplate options still apply. If the game hides who a unit is from addons, that plate is left alone too.
