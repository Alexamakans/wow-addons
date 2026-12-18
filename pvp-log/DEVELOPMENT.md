# PvPLog: development

For working on PvPLog in this repository. What it does is in [`PvPLog/README.txt`](PvPLog/README.txt), which ships with the addon. Design: `docs/superpowers/specs/2026-12-13-pvp-log-design.md`.

## Install

Symlink the `PvPLog` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua   # run from pvp-log/: the log, summary and saved data
```

## Untested in game

- Whether an enemy's target (`unit .. "target"`) is readable in combat.
- The auto-attack check, including Shoot (spell 5019) for wand auto-attack: `C_Spell.IsAutoRepeatSpell(5019)`.
- `date()` on Forever (no other addon in the repo uses it).
- Whether `PLAYER_ENTERING_WORLD`'s `isInitialLogin` arrives on Forever (true on login, false on /reload). Without it, a saved open encounter is still closed at its last entry if idle over 60 s or recorded by another character, and otherwise continues as after a /reload.
- Kills, assists and deaths against what actually happened, in a few real fights; whether assists over-credit in busy fights.
- Late kills (enemy dies to your DoT after the encounter ended).
- Saved data size after a few days.
- Per ruleset and faction: an encounter stores `group = ns.Group()`; tallies are `PvPLogDB.tallies[group][guid]` and the tooltip and window show the current group only (plus old encounters whose group can't be worked out, `"?"`). Encounters from before have their group worked out from the recorder GUID's realm and its faction, else the opposite of the enemies' faction (`Summary.GroupOf`). Rules version 2 rebuilds the tallies from the saved encounters on first load: nothing is lost. Check the tooltip and window on characters of each faction.
- The /pvplog window: layout, scrolling, class colours, the m:ss event lines, and that it refreshes when an encounter closes while open.
