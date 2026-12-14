BuffGlow
========

Action buttons glow when the buff they cast is missing or about to run out.
Only out of combat and while you're alive.

- No setup: a button is watched once its buff has been on you while the button
  is on your bars. Spells, macros and items (like elixirs) all work. Any rank
  counts, also when someone else cast it on you.
- Not watched: buffs shorter than a minute and buffs that don't run out
  (stances, aspects, auras).
- When it glows: when the buff is gone or has 1 minute or less left. Change
  the time in the options (0 to 10 minutes; 0 means only when it's gone).
- Stop a button glowing: hover it and press Ctrl+Alt+Shift, or use /bfg ignore
  <buff>. Handy when you only use one of two armour spells.
- The buff list (/bfg list, or the button in the options) shows every watched
  buff with a tick: untick one to stop it glowing, tick it to glow again. You
  can type a buff's name to add it. Switch the mode to "only the ticked ones"
  to have just the buffs you pick glow.

OPTIONS

Esc > Options > AddOns > BuffGlow.

COMMANDS

  /bfg                       Shows whether it's on
  /bfg toggle (on, off)      Turns it on or off
  /bfg list                  Opens the buff list
  /bfg ignore Frost Armor    Never glow for that buff
  /bfg unignore Frost Armor  Glow for it again
  /bfg forget Frost Armor    Stop watching it until it's on you again
  /bfg options               Opens the options
