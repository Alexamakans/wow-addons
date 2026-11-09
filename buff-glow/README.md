# BuffGlow

A World of Warcraft: Forever addon (interface 16001): out of combat, action buttons glow when the buff they cast is missing or running out. No messages, sounds or other notifications, just the glow.

- **What's watched:** buffs your action buttons cast, whether by spell, macro or item (elixirs and the like, by their use effect). There's no setup. BuffGlow learns a buff the first time it's on you while the button that casts it is on your bars. Buffs are matched by name, so any rank counts, including one someone else cast on you.
- **What's never watched:** buffs shorter than a minute (Evasion, shields) and buffs that don't expire (stances, aspects, auras).
- **When it glows:** when the buff is gone, or has 1 minute or less left (**Glow when running out** in the options: 0 to 10 minutes; at 0 it only glows once the buff is gone). Out of combat and while alive only.
- **Blacklist:** hover a button and press **Ctrl+Alt+Shift** to stop it glowing for that buff, for example one of two armour spells you only use one of. The button's tooltip says so. A click isn't used because it would also cast the spell. Or use `/bfg ignore <buff>`.

The glow is the game's own proc glow, drawn on a frame of BuffGlow's own, so the game's proc highlights on the same buttons are unaffected.

## Install

Link or copy the `BuffGlow` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **BuffGlow**, or `/bfg options`.

## Commands

| Command | Effect |
|---|---|
| `/bfg` (`/buffglow`) | Status |
| `/bfg toggle` (`on`/`off`) | Turn the glow on/off |
| `/bfg list` | Watched and ignored buffs |
| `/bfg ignore Frost Armor` | Never glow for a buff |
| `/bfg unignore Frost Armor` | Glow for it again |
| `/bfg forget Frost Armor` | Stop watching a buff until it's on you again |

## Tests

```sh
luajit tests/run.lua   # glows against stubbed action bars and buffs
```
