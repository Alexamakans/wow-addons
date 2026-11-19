#!/usr/bin/env python3
"""Writes zone-info/ZoneInfo/Zones.lua: each world map zone's faction and level range.

Usage: python3 -I scripts/gen-zones.py <csv-dir>
<csv-dir> holds UiMap.csv, UiMapAssignment.csv, AreaTable.csv and GroupFinderActivity.csv
from https://wago.tools/db2/<Table>/csv?build=1.60.1.70938 (download them into an empty
scratch directory first).

- Zones are UiMap rows of Type 3.
- Faction: the map's top-level AreaTable row (ParentAreaID 0) via UiMapAssignment.
  FactionGroupMask 4 is Horde, 2 Alliance, anything else contested.
- Levels: the Group Finder's "Quests & Zones" activities (category 116), MinLevel and
  MaxLevelSuggestion. Their AreaID is 0, so they match maps by name.
- A map without area data takes the entry of another map with the same name.
"""
import csv
import os
import sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "zone-info", "ZoneInfo", "Zones.lua")
QUESTS_AND_ZONES = "116"
FACTIONS = {"4": "H", "2": "A"}
# Group Finder name -> world map name, where they differ.
ALIASES = {"Hinterlands": "The Hinterlands"}


def rows(directory, table):
    with open(os.path.join(directory, table + ".csv"), newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def main(directory):
    areas = {r["ID"]: r for r in rows(directory, "AreaTable")}
    maps = {int(r["ID"]): r["Name_lang"] for r in rows(directory, "UiMap") if r["Type"] == "3"}

    faction = {}
    for a in rows(directory, "UiMapAssignment"):
        map_id, area = int(a["UiMapID"]), areas.get(a["AreaID"])
        if map_id in maps and area and area["ParentAreaID"] == "0" and map_id not in faction:
            faction[map_id] = FACTIONS.get(area["FactionGroupMask"], "C")

    levels = {}
    for r in rows(directory, "GroupFinderActivity"):
        if r["GroupFinderCategoryID"] == QUESTS_AND_ZONES:
            name = ALIASES.get(r["FullName_lang"], r["FullName_lang"])
            levels[name] = (int(r["MinLevel"]), int(r["MaxLevelSuggestion"]))
    unmatched = set(levels) - set(maps.values())
    if unmatched:
        sys.exit("Group Finder zones with no map: " + ", ".join(sorted(unmatched)))

    # A map without area data borrows the faction of a same-named map.
    by_name = {}
    for map_id in sorted(faction):
        by_name.setdefault(maps[map_id], faction[map_id])

    lines = [
        "-- World map zones: ns.Zones[uiMapID] = { f = faction, min, max }. f is \"H\" (Horde),",
        "-- \"A\" (Alliance) or \"C\" (contested); min and max are the Group Finder's level range,",
        "-- absent when it has none. Generated from the DB2s of build 1.60.1.70938 by",
        "-- scripts/gen-zones.py; don't edit.",
        "local _, ns = ...",
        "",
        "ns.Zones = {",
    ]
    no_levels = []
    for map_id in sorted(maps):
        name = maps[map_id]
        f = faction.get(map_id) or by_name.get(name, "C")
        entry = 'f = "%s"' % f
        if name in levels:
            entry += ", min = %d, max = %d" % levels[name]
        else:
            no_levels.append(name)
        lines.append("    [%d] = { %s }, -- %s" % (map_id, entry, name))
    lines.append("}")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print("wrote %d zones to %s" % (len(maps), os.path.normpath(OUT)))
    print("no levels: " + ", ".join(no_levels))


if __name__ == "__main__":
    main(sys.argv[1])
