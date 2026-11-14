#!/usr/bin/env python3
"""Writes flight-eta/FlightETA/Nodes.lua: every flight path stop's world position.

Usage: python3 -I scripts/gen-taxi-nodes.py <TaxiNodes.csv>
The CSV comes from https://wago.tools/db2/TaxiNodes/csv?build=1.60.1.70790
(download it into an empty scratch directory first).
"""
import csv
import os
import sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "flight-eta", "FlightETA", "Nodes.lua")


def main(path):
    rows = []
    with open(path, newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            x, y = float(r["Pos_0"]), float(r["Pos_1"])
            if x == 0 and y == 0:
                continue
            rows.append((int(r["ID"]), int(r["ContinentID"]), x, y, r["Name_lang"]))
    rows.sort()
    lines = [
        "-- Flight path stops: ns.Nodes[nodeID] = { c = continent, x, y } in world yards.",
        "-- x and y are UnitPosition(\"player\")'s first two values. Generated from the",
        "-- TaxiNodes DB2 of build 1.60.1.70790 by scripts/gen-taxi-nodes.py; don't edit.",
        "local _, ns = ...",
        "",
        "ns.Nodes = {",
    ]
    for node_id, continent, x, y, name in rows:
        lines.append("    [%d] = { c = %d, x = %.1f, y = %.1f }, -- %s" % (node_id, continent, x, y, name))
    lines.append("}")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print("wrote %d nodes to %s" % (len(rows), os.path.normpath(OUT)))


if __name__ == "__main__":
    main(sys.argv[1])
