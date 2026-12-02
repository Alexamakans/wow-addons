EnemyCursor
===========

While your mouse is over a player of the other faction, the cursor changes to
one you choose (crosshairs to start with), such as the sword, the magnifying
glass or the skinning knife.

- NPCs and players of your own faction keep the normal cursor.
- Out of range (about 10 yards; changeable in the options) it shows the
  "can't" version of your cursor, as the game does. Not in combat.
- It also changes over an enemy player's portrait (target or party frame).
- Over the world the cursor flickers, because the game keeps putting its own
  cursor back. Tick "No flicker" in the options to stop that: the game then
  draws the cursor itself instead of your graphics driver, which can make it
  lag the mouse slightly at low frame rates.

YOUR OWN CURSOR

Save a square image (32x32 or 64x64, .tga or .blp) as Custom.tga in the
EnemyCursor folder, restart the game, then click "Your image" in the picker.
For an image elsewhere, type its path in the box under the picker and press
Enter, e.g. Interface\AddOns\EnemyCursor\MyCursor (no extension needed).

OPTIONS

Esc > Options > AddOns > EnemyCursor: turn it on or off, choose the cursor,
and switch the ways it sets the cursor on or off. Leave them all on for the
least flicker.

COMMANDS

  /enemycursor (/ecursor)         Opens the cursor picker
  /enemycursor toggle (on, off)   Turns it on or off
  /enemycursor test               Every unit gets it too (testing)
  /enemycursor options            Opens the options
