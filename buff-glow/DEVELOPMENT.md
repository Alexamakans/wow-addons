# BuffGlow: development

For working on BuffGlow in this repository. What it does is in [`BuffGlow/README.txt`](BuffGlow/README.txt), which ships with the addon.

## Install

Link or copy the `BuffGlow` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua   # glows against stubbed action bars and buffs
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon: out of combat, action buttons glow when the buff they cast is missing or running out. No messages, sounds or other notifications, just the glow.

- **What's watched:** buffs your action buttons cast, whether by spell, macro or item (elixirs and the like, by their use effect). There's no setup. BuffGlow learns a buff the first time it's on you while the button that casts it is on your bars. Buffs are matched by name, so any rank counts, including one someone else cast on you.
- **What's never watched:** buffs shorter than a minute (Evasion, shields) and buffs that don't expire (stances, aspects, auras).
- **When it glows:** when the buff is gone, or has 1 minute or less left (**Glow when running out** in the options: 0 to 10 minutes; at 0 it only glows once the buff is gone). Out of combat and while alive only.
- **Blacklist:** hover a button and press **Ctrl+Alt+Shift** to stop it glowing for that buff, for example one of two armour spells you only use one of. The button's tooltip says so. A click isn't used because it would also cast the spell. Or use `/bfg ignore <buff>`.
- **Buff list** (`/bfg list`, Options button): the shared `ns.Filter` window over `BuffGlowData.filter`. Block mode (default): every watched buff glows except listed ones. Allow mode: only listed buffs glow. Candidates are the learned buffs. The old `BuffGlowData.ignored` set is moved into the block list on load. Untested in game: the window (ticks, remove button, add box, mode button).

The glow is the game's own proc glow, drawn on a frame of BuffGlow's own, so the game's proc highlights on the same buttons are unaffected.
