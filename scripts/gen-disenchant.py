#!/usr/bin/env python3
"""Writes disenchant-value/DisenchantValue/Data.lua: which weapons and armor can be
disenchanted, and the ItemDisenchantLoot bracket each one falls in.

Usage: python3 -I scripts/gen-disenchant.py <dir with ItemDisenchantLoot.csv, ItemSparse.csv, Item.csv>
The CSVs come from https://wago.tools/db2/<Table>/csv?build=1.60.1.70938
(download them into an empty scratch directory first).
Also checks that every material in Odds.lua has the item name in its comment.
"""
import csv
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "disenchant-value", "DisenchantValue")
OUT = os.path.join(ROOT, "Data.lua")
ODDS = os.path.join(ROOT, "Odds.lua")


def rows(path):
    with open(path, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def main(d):
    brackets = {}
    for r in rows(os.path.join(d, "ItemDisenchantLoot.csv")):
        brackets[int(r["ID"])] = (int(r["Class"]), int(r["Quality"]), int(r["MinLevel"]), int(r["MaxLevel"]))
    classes = {int(r["ID"]): int(r["ClassID"]) for r in rows(os.path.join(d, "Item.csv"))}
    sparse = {int(r["ID"]): r for r in rows(os.path.join(d, "ItemSparse.csv"))}

    bad = []
    with open(ODDS, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^\s*(\w+) = (\d+), -- (.+)$", line.rstrip("\n"))
            if m:
                name = sparse.get(int(m.group(2)), {}).get("Display_lang")
                if name != m.group(3):
                    bad.append("%s = %s: Odds.lua says %r, Forever says %r" % (m.group(1), m.group(2), m.group(3), name))
    if bad:
        print("\n".join(bad))
        sys.exit(1)

    lists = {}
    unbracketed = []
    # Weapons and armour flagged as never disenchantable. Only the flag comes from here: class,
    # quality and item level are read live in game (many items are missing from ItemSparse).
    never = []
    for item_id, r in sorted(sparse.items()):
        cls = classes.get(item_id)
        if cls not in (2, 4):
            continue
        quality, level = int(r["OverallQualityID"]), int(r["ItemLevel"])
        if (int(r["Flags_0"]) & 0xFFFFFFFF) & 0x8000:
            never.append(item_id)
            continue
        if quality not in (2, 3, 4) or level < 5:
            continue
        for bid, (bc, bq, lo, hi) in sorted(brackets.items()):
            if bc == cls and bq == quality and lo <= level <= hi:
                lists.setdefault(bid, []).append(item_id)
                break
        else:
            unbracketed.append(item_id)
    count = sum(len(v) for v in lists.values())
    lines = [
        "-- Disenchantable weapons and armor: ns.DE_BRACKETS[bracketID] = { class, quality,",
        "-- minLevel, maxLevel }; ns.DE_ITEMS[itemID] = bracketID, used until the client has loaded",
        "-- the item (ns.BracketOf reads class, quality and level live). ns.DE_NEVER[itemID] = true",
        "-- for weapons and armor flagged as never disenchantable.",
        "-- Generated from the ItemDisenchantLoot, ItemSparse and Item DB2s of build",
        "-- 1.60.1.70938 by scripts/gen-disenchant.py; don't edit.",
        "-- Items listed: %d" % count,
        "local _, ns = ...",
        "",
        "ns.DE_BRACKETS = {",
    ]
    for bid in sorted(brackets):
        c, q, lo, hi = brackets[bid]
        lines.append("    [%d] = { class = %d, quality = %d, minLevel = %d, maxLevel = %d }," % (bid, c, q, lo, hi))
    lines += ["}", "", "local LISTS = {"]
    for bid in sorted(lists):
        lines.append('    [%d] = "%s",' % (bid, ",".join(map(str, lists[bid]))))
    lines += [
        "}",
        "",
        "ns.DE_ITEMS = {}",
        "ns.DE_ITEM_COUNT = 0",
        "for bid, list in pairs(LISTS) do",
        '    for id in list:gmatch("%d+") do',
        "        ns.DE_ITEMS[tonumber(id)] = bid",
        "        ns.DE_ITEM_COUNT = ns.DE_ITEM_COUNT + 1",
        "    end",
        "end",
        "",
        "ns.DE_NEVER = {}",
        'for id in ("%s"):gmatch("%%d+") do' % ",".join(map(str, never)),
        "    ns.DE_NEVER[tonumber(id)] = true",
        "end",
    ]
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print("items:", count, "never:", len(never), "no bracket:", len(unbracketed), unbracketed[:10])
    for bid in sorted(lists):
        c, q, lo, hi = brackets[bid]
        print("  bracket %d class %d quality %d %d-%d: %d" % (bid, c, q, lo, hi, len(lists[bid])))


if len(sys.argv) != 2:
    sys.exit(__doc__)
main(sys.argv[1])
