LootTracker
===========

Keeps every loot window you open, forever: what dropped from each mob, chest,
herb, ore vein, fishing spot or opened container, how often, and what it was
worth.

HOW IT WORKS

- Each loot window is counted once, when it opens. Every item in it counts
  as a drop, whether you take it or not. Money counts when you take it.
- In a group, items others win count as drops too. What you received
  yourself (taken, or a roll you won) is counted apart: "you got" in the
  window. Counted from version 21 on.
- Dungeons and raids hide mob names from addons, so those are looked up
  from the game's memory of mobs you've seen. If that doesn't know it, the
  mob shows as where it was looted and its number ("Stratholme: mob
  10812").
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
  chance per loot, and the value. An item shows "(got 2)" when you
  received fewer than dropped. Hover an item for details, shift-click it
  to link it.
- The bottom line adds up what dropped and what you got; the source above
  its loot shows the same.
- Right-click a source to forget it.
- Right-click an item on the right to remove it from that source's drops
  (say, a quest item that no longer drops). The source keeps its loot
  count, so the other drop chances don't change.
- The buttons at the top switch between this character and all characters,
  and between all time and this session.

FILTER

The Filter button hides loot you don't care about. Hidden items leave the
lists and the totals; drop chances of the rest stay the same, and a source
with nothing left goes from the list.

- Item types: the auction house's own categories, in its order, all of
  them whether looted or not (Weapons > One-Handed > Swords, Armor >
  Leather > Head, Consumables, Trade Goods...). Items the auction house
  has no category for (keys, reagents...) sit under Other. Untick Armor
  to hide all armor, or Leather > Head and Legs for just those. Inside a
  hidden group you can tick parts back on: hide Armor, then tick Leather
  to see only leather. Filters set before this version carry over.
- Quality: hide grey junk, say.
- Sources: creatures, skinning and gathering, objects, containers, fishing.
- Money: leave coin out of the values.
- Show everything turns every filter off.

The button reads "Filter *" while a filter is on.

VALUE

The Price button, or Esc > Options > AddOns > LootTracker, chooses the Sell
price: Vendor, or an auction price (Now or 7d; low, median or high).
"Use vendor when higher" takes the vendor price when it beats the auction
price; the Price button shows +V when it's on. "Take off the AH cut" counts
auction prices after the 5% auction house cut. Auction prices need the
AuctionValue addon and a scan at the auction house; items without one use
their vendor price.

GOLD PER HOUR

A small bar with what your farming session earns: gold per hour in large
text, the Session total, how long you've been at it, and how many bag slots
are free. The Vendor line shows the same if you sold every item to a vendor:
gold per hour, and the session's Total.

- It counts money you took and items you received yourself (not what
  others won), at the window's prices, leaving out what the Filter hides.
  The Vendor line counts the same money and items, at vendor prices.
- The clock starts at your first loot after a Reset, so time spent in town
  before you start doesn't lower the rate. Time logged out isn't counted.
- The pause button stops the clock and the counting, for a break or a trip
  to town. The play button carries on.
- The circular arrow (Reset) starts over. It doesn't touch the window's
  "This session".
- The count is kept through /reload and logging out.
- Bag slots turn orange at 5 free and red when your bags are full.

/lt bar or Esc > Options > AddOns > LootTracker shows or hides it. Move it in
Edit Mode (Esc > Edit Mode), where it snaps like Blizzard's frames when Snap
is ticked; the X hides it.

COMMANDS

/lt          open or close the window
/lt <text>   search for a mob, chest or item
/lt bar      show or hide the gold per hour bar

MINIMAP BUTTON

Click the button on the minimap edge to open or close the window. Right-click
it for the options, drag it to move it. To hide it, untick it in
Esc > Options > AddOns > LootTracker.
