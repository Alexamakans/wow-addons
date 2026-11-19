# ZoneInfo

A World of Warcraft: Forever addon (interface 16001). When you hover a zone on the world map, the name at the top of the map shows the zone's faction and level range, e.g. **Durotar (1 - 14)**.

- The name is coloured by faction: Horde zones red, Alliance zones blue, contested zones yellow. The colours are the same for every character.
- The level range is the one the Group Finder shows under Quests & Zones. Deadwind Pass, Moonglade, Shen'dralas and the capitals have none, so they only get the colour.

## Install

Link or copy the `ZoneInfo` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **ZoneInfo**, or `/zoneinfo options`:
- turn it on or off;
- hide the level ranges;
- pick each faction's colour.

## Commands

| Command | Effect |
|---|---|
| `/zoneinfo` | Show whether it's on |
| `/zoneinfo toggle` (`on`, `off`) | Turn it on or off |
| `/zoneinfo options` | Open the options window |

## Data

`ZoneInfo/Zones.lua` is generated. To regenerate it, download `UiMap`, `UiMapAssignment`, `AreaTable` and `GroupFinderActivity` from `https://wago.tools/db2/<Table>/csv?build=<build>` into an empty directory, then run:

```sh
python3 -I scripts/gen-zones.py <that directory>   # from the repository root
```

## Tests

```sh
luajit tests/run.lua   # the generated data, and the label against a stubbed map
```
