LeashList
=========

A list of the mobs chasing you, with about how many seconds until each one
gives up and runs home. The mob with the most time left is on top, so the
first number is how long you still have to run.

- The number goes from red (10 seconds or more) through yellow (5) to green
  (about to give up).
- A dimmed mob is out of nameplate range. It stays until its time runs out.
- A mob still on you at 0 stays there: the estimate was too short.
- Hidden when nothing is chasing you, and off in dungeons, raids and
  battlegrounds.

Move the list in Edit Mode (Esc > Edit Mode).

IT'S AN ESTIMATE

The game doesn't tell addons when a mob will give up. LeashList uses the times
players measured in Classic: 11 seconds for mobs up to level 29, rising to 15
from level 50. The time starts over when the mob is hit, and when it hits you
while you stand still. Mobs you pulled together share this.

- Hits by other players start it over too.
- Mobs don't give up close to where they spawned, whatever the list says.
- Only mobs that have had a nameplate on screen are listed, so keep enemy
  nameplates on.

OPTIONS

Esc > Options > AddOns > LeashList: on or off, text size and how many mobs to
show.

COMMANDS

  /leashlist          Turns the list on or off
  /leashlist options  Opens the options
