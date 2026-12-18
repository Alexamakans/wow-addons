# ZoneInfo: development

For working on ZoneInfo in this repository. What it does is in [`ZoneInfo/README.txt`](ZoneInfo/README.txt), which ships with the addon.

## Install

Link or copy the `ZoneInfo` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Data

`ZoneInfo/Zones.lua` is generated. To regenerate it, download `UiMap`, `UiMapAssignment`, `AreaTable` and `GroupFinderActivity` from `https://wago.tools/db2/<Table>/csv?build=<build>` into an empty directory, then run:

```sh
python3 -I scripts/gen-zones.py <that directory>   # from the repository root
```

## Tests

```sh
luajit tests/run.lua   # the generated data, and the label against a stubbed map
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon. When you hover a zone on the world map, the name at the top of the map shows the zone's faction and level range, e.g. **Durotar (1 - 14)**.

- The name is coloured by faction: Horde zones red, Alliance zones blue, contested zones yellow. The colours are the same for every character.
- The level range is the one the Group Finder shows under Quests & Zones. Deadwind Pass, Moonglade, Shen'dralas and the capitals have none, so they only get the colour.
