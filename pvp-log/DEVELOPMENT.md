# PvPLog: development

For working on PvPLog in this repository. What it does is in [`PvPLog/README.txt`](PvPLog/README.txt), which ships with the addon. Design: `docs/superpowers/specs/2026-12-13-pvp-log-design.md`.

## Install

Symlink the `PvPLog` folder into `_forever_/Interface/AddOns/` and restart the client.

## Tests

```sh
luajit tests/run.lua   # run from pvp-log/: the log, summary and saved data
```

## Untested in game

- Whether an enemy's target (`unit .. "target"`) is readable in combat.
- The auto-attack check.
- Kills, assists and deaths against what actually happened, in a few real fights; whether assists over-credit in busy fights.
- Late kills (enemy dies to your DoT after the encounter ended).
- Saved data size after a few days.
- The /pvplog window: layout, scrolling, class colours, the m:ss event lines, and that it refreshes when an encounter closes while open.
