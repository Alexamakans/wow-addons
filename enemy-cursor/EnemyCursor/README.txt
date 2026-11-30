EnemyCursor
===========

While your mouse is over a player of the other faction, the cursor changes to
one you choose, such as the sword, the magnifying glass or the skinning knife.

- NPCs and players of your own faction keep the normal cursor.
- Out of range (about 10 yards; changeable in the options) it shows the
  "can't" version of your cursor, as the game does. Not in combat.
- It also changes over an enemy player's portrait (target or party frame).
- The game puts its own cursor back many times a second, so over the world
  the cursor flickers a little. That can't be fully stopped by an addon.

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
