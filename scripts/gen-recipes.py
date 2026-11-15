#!/usr/bin/env python3
"""Writes profession-plan/ProfessionPlan/RecipeData.lua: every crafting recipe.

Usage: python3 -I scripts/gen-recipes.py <csvdir>
<csvdir> holds these DB2 tables of build 1.60.1.70790, each downloaded from
https://wago.tools/db2/<Table>/csv?build=1.60.1.70790 as <Table>.csv (download them
into an empty scratch directory first):
SkillLineAbility, SpellName, SpellReagents, SpellEffect, ItemEffect, ItemXItemEffect,
ItemSparse, TradeSkillCategory.

Recipes in a top-level category (each profession's "SEASON OF DISCOVERY") or in none
are left out: Forever doesn't have them.
"""
import csv
import os
import sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                   "profession-plan", "ProfessionPlan", "RecipeData.lua")

# Alchemy, Blacksmithing, Enchanting, Engineering, Leatherworking, Tailoring, Cooking, First Aid
PROFESSIONS = {171, 164, 333, 202, 165, 197, 185, 129}
CREATE_ITEM, LEARN_SPELL = 24, 36


def rows(d, table):
    with open(os.path.join(d, table + ".csv"), newline="", encoding="utf-8") as f:
        yield from csv.DictReader(f)


def number(v):
    f = float(v)
    return int(f) if f == int(f) else round(f, 2)


def main(d):
    names = {int(r["ID"]): r["Name_lang"] for r in rows(d, "SpellName")}
    # Categories under a profession's own root category; the roots without a parent
    # are the professions and the Season of Discovery groups.
    categories = {int(r["ID"]) for r in rows(d, "TradeSkillCategory") if int(r["ParentTradeSkillCategoryID"]) > 0}

    recipes = {}
    for r in rows(d, "SkillLineAbility"):
        line, spell = int(r["SkillLine"]), int(r["Spell"])
        y, g = int(r["TrivialSkillLineRankLow"]), int(r["TrivialSkillLineRankHigh"])
        if (line not in PROFESSIONS or g <= 0 or not names.get(spell) or spell in recipes
                or int(r["TradeSkillCategoryID"]) not in categories):
            continue
        recipes[spell] = {"p": line, "n": names[spell], "y": min(y, g), "g": g}

    for r in rows(d, "SpellReagents"):
        rec = recipes.get(int(r["SpellID"]))
        if not rec:
            continue
        reagents = []
        for i in range(8):
            item, count = int(r["Reagent_%d" % i]), int(r["ReagentCount_%d" % i])
            if item > 0 and count > 0:
                reagents += [item, count]
        rec["r"] = reagents

    learn_spells = {}  # a "learn" spell -> the recipe it teaches
    for r in rows(d, "SpellEffect"):
        spell, effect = int(r["SpellID"]), int(r["Effect"])
        rec = recipes.get(spell)
        if effect == CREATE_ITEM and rec and "o" not in rec and int(r["EffectItemType"]) > 0:
            rec["o"] = int(r["EffectItemType"])
            rec["c"] = max(1, number(r["EffectBasePointsF"]))
        elif effect == LEARN_SPELL and int(r["EffectTriggerSpell"]) in recipes:
            learn_spells[spell] = int(r["EffectTriggerSpell"])

    effect_items = {}
    for r in rows(d, "ItemXItemEffect"):
        effect_items.setdefault(int(r["ItemEffectID"]), []).append(int(r["ItemID"]))
    required, sell = {}, {}
    for r in rows(d, "ItemSparse"):
        required[int(r["ID"])] = (int(r["RequiredSkill"]), int(r["RequiredSkillRank"]))
        sell[int(r["ID"])] = int(r["SellPrice"])
    for rec in recipes.values():
        if sell.get(rec.get("o"), 0) > 0:
            rec["v"] = sell[rec["o"]]

    for r in rows(d, "ItemEffect"):
        spell = int(r["SpellID"])
        recipe = spell if spell in recipes else learn_spells.get(spell)
        if not recipe:
            continue
        rec = recipes[recipe]
        for item in effect_items.get(int(r["ID"]), []):
            skill, rank = required.get(item, (0, 0))
            # Only an item of the recipe's profession teaches it (not, say, a crafted
            # item whose use triggers the same spell).
            if skill != rec["p"] or "i" in rec and rec["i"] < item:
                continue
            rec["i"] = item
            if rank > 0:
                rec["l"] = rank

    lines = [
        "-- Every crafting recipe, generated from the DB2 tables of build 1.60.1.70790 by",
        "-- scripts/gen-recipes.py; don't edit. ns.RecipeData[spellID] = { p = skill line,",
        "-- n = name, y = turns yellow, g = turns grey, l = skill needed to learn it (recipe",
        "-- items only), o = item made, c = items per craft, v = what a vendor pays for one,",
        "-- r = { itemID, count, ... }, i = the recipe item that teaches it }.",
        "local _, ns = ...",
        "",
        "ns.RecipeData = {",
    ]
    for spell in sorted(recipes):
        rec = recipes[spell]
        parts = ["p = %d" % rec["p"], "n = %s" % lua_string(rec["n"]), "y = %d" % rec["y"], "g = %d" % rec["g"]]
        for k in ("l", "o", "c", "v", "i"):
            if k in rec:
                parts.append("%s = %s" % (k, rec[k]))
        parts.append("r = { %s }" % ", ".join(str(v) for v in rec.get("r", [])))
        lines.append("    [%d] = { %s }," % (spell, ", ".join(parts)))
    lines.append("}")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    taught = sum(1 for r in recipes.values() if "i" in r)
    print("wrote %d recipes (%d taught by recipe items) to %s" % (len(recipes), taught, os.path.normpath(OUT)))


def lua_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


if __name__ == "__main__":
    main(sys.argv[1])
