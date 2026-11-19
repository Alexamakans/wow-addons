# ZoneInfo design (2026-11-19)

## Intent

Hovering a zone on the world map shows its name at the top of the map, but on Forever it shows neither the zone's faction nor its level range. Blizzard's label code asks `C_Map.GetMapLevels`, which has no data on Forever (every zone's `ContentTuningID` is 0). ZoneInfo adds both: **Durotar (1 - 14)**, with the name coloured by faction.

## Goals

- The hover label on the world map shows the zone name coloured by faction: Horde red, Alliance blue, contested yellow. The colours are the same for every character.
- The label shows the level range as ` (min - max)` after the name, in the label's normal colour.
- The level ranges are the Group Finder's "Quests & Zones" ranges, so they match what Forever itself shows.

## Non-goals

- Colours relative to your character (friendly or hostile).
- Labels that stay on the continent map, and tinted zones.
- Subzone labels when you're viewing a zone's own map.

## Data

`scripts/gen-zones.py` generates `zone-info/ZoneInfo/Zones.lua` from the DB2 CSVs of build 1.60.1.70938 (`UiMap`, `UiMapAssignment`, `AreaTable`, `GroupFinderActivity`):

- Zone maps are `UiMap` rows with `Type` 3.
- **Faction:** `UiMapAssignment` links a map to its top-level `AreaTable` row (`ParentAreaID` 0). `FactionGroupMask` 4 is Horde, 2 is Alliance, anything else is contested.
- **Levels:** `GroupFinderActivity` rows of category 116 (`MinLevel`, `MaxLevelSuggestion`). Their `AreaID` is 0, so rows match maps by English name, with the alias "Hinterlands" for "The Hinterlands". Zones without a row get no levels: Deadwind Pass, Moonglade, Shen'dralas and the capitals.
- Each generated entry is `[mapID] = { f = "H"|"A"|"C", min, max }`.

## Runtime

- The addon finds the map's area-label provider in `WorldMapFrame.dataProviders` and post-hooks its label's `EvaluateLabels`.
- When the shown name is the name of a known zone, the addon replaces the text with the coloured name and the range. It gets that name from `C_Map.GetMapInfo(mapID).name`, so other game languages match too.
- The addon never changes Blizzard's stored label data. It only rewrites the shown text, and it skips text it has already decorated.
- Zones the game shows with the same name (Zephras Isle 2521 and 2665) share one entry.

## Options (builder's call)

The approved design had no options. The repo's install text promises that every addon has options, and the shared test loads each addon's options window and slash commands. So ZoneInfo gets:
- an on/off setting,
- a "show level ranges" setting,
- one colour swatch per faction,
- `/zoneinfo` for status, toggle and options.

## Approaches considered

1. **Post-hook the existing label (picked):** small, follows Blizzard's own label behaviour, and changes no Blizzard data.
2. **A separate text next to Blizzard's label:** duplicates the hover logic and can drift out of sync with it.
3. **Replacing the label provider:** taint risk and more code.

Level data could also be read live from `C_LFGList.GetActivityInfoTable`. It isn't proven to work before the Group Finder loads, so the generated table is used.

## Tests

- The generated table: 51 zone maps, factions and levels for known zones.
- The decorated text and the hook: right colours, no range without data, no double decoration, unknown names left alone, settings off.

## Check in game

- The hook takes effect.
- The colours read well against the map.
- How Zephras Isle and the new zones look.
