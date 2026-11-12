# PartyPlates

A World of Warcraft: Forever addon (interface 16001) that makes your party members' nameplates stand out.

For everyone in your party or raid (not you):

- a **border** around the health bar, gold by default (**Border colour** in the options, or `/pp color`),
- a bigger plate (**Size**, 120% by default), scaled evenly and growing upwards from the plate's bottom edge,
- optionally **class-coloured health bars** (on by default),
- **drawn on top** of everyone else's plates (on by default). Among themselves, party members' plates keep their usual order.

Everyone else's nameplates are left as they are. Plates update as people join and leave the group.

You need friendly nameplates turned on to see your party's plates (Esc → Options → Nameplates, or the default `Shift+V`).

**Instances:** inside dungeons and raids the game doesn't let addons change friendly nameplates, so they look normal there. The game's own nameplate options still apply. If the game hides who a unit is from addons, that plate is left alone too.

## Install

Link or copy the `PartyPlates` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **PartyPlates**, or `/pp options`.

Settings are saved per character.

## Commands

| Command | Effect |
|---|---|
| `/pp` (`/partyplates`) | Status |
| `/pp border` | Toggle the border |
| `/pp color 00ff66` | Border colour as hex (`RRGGBB`) |
| `/pp class` | Toggle class-coloured health bars |
| `/pp top` | Toggle drawing party members' plates on top |
| `/pp size 120` | Party members' plate size in percent (100–300) |
| `/pp options` | Open the options window |
| `/pp debug` | Each nameplate's draw layer (strata and level), for troubleshooting |

## Tests

```sh
luajit tests/run.lua   # styling against stubbed nameplates
```
