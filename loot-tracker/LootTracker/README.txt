LootTracker
===========

Keeps every loot window you open, forever: what dropped from each mob, chest,
herb, ore vein, fishing spot or opened container, how often, and what it was
worth.

HOW IT WORKS

- Each loot window is counted once, when it opens. Every item in it counts
  as a drop, whether you take it or not. Money counts when you take it.
- Mobs are grouped by type, so all "Defias Thug" corpses add up together.
- Skinning, Herb Gathering or Mining a corpse, and Pick Pocket, are counted
  apart from looting the corpse itself.
- Fishing in open water is grouped by zone. Fishing pools count as their own
  source.
- Each character keeps their own loot; the window can also show all your
  characters added together.

WINDOW

- /lt opens it. /lt <text> opens it searching for <text>.
- The left list holds every source, most valuable first. Type to search by
  mob, chest or item name: an item match shows its drop chance on the row.
- Click a source to see its loot on the right: how many of each item, the
  chance per loot, and the value. Hover an item for details, shift-click it
  to link it.
- Right-click a source to forget it.
- The buttons at the top switch between this character and all characters,
  and between all time and this session.

FILTER

The Filter button hides loot you don't care about. Hidden items leave the
lists and the totals; drop chances of the rest stay the same, and a source
with nothing left goes from the list.

- Item types, sorted like the auction house. Every type in the game is
  listed, looted or not: weapons by one-handed, two-handed, ranged and
  miscellaneous, then kind; armor by slot then material,
  and every other class by sub-type. Untick Equippable to hide all gear,
  Armor to hide just armor, or Armor > Head and Legs for just those.
  Inside a hidden group you can tick parts back on: hide Equippable, then
  tick Armor to see only armor.
- Quality: hide grey junk, say.
- Sources: creatures, skinning and gathering, objects, containers, fishing.
- Money: leave coin out of the values.
- Show everything turns every filter off.

The button reads "Filter *" while a filter is on.

VALUE

The Price button, or Esc > Options > AddOns > LootTracker, chooses how items
are valued: vendor price, or an auction price (median now, lowest now,
weekly median). "Use vendor price when higher" weighs the auction price,
less the 5% auction house cut, against the vendor price and takes the
higher; the Price button shows +V when it's on. Auction prices need the
AuctionValue addon and a scan at the auction house; items without one use
their vendor price.

COMMANDS

/lt          open or close the window
/lt <text>   search for a mob, chest or item
