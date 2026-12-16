VendorFinder
============

Remembers what every vendor you visit sells, and shows you the nearest one
that sells an item.

HOW IT WORKS

- Open a vendor and VendorFinder saves where it is and everything it sells,
  with prices.
- Type /find <item> to search. The window opens on the best match and puts a
  map waypoint (with arrow) on the nearest vendor that sells it.
- Vendors are saved per faction and shared by all your characters of that
  faction.
- "Nearest" is a straight line from where you stand. Vendors on other
  continents come after, then vendors inside instances.

WINDOW

- /find on its own opens it. Type to search.
- Click an item to see its vendors, nearest first, with zone, price and
  distance.
- Click a vendor to put the waypoint on it. Hover it for its coordinates.
- Shift-click an item to link it. Esc closes the window.

FINDING FOR SOMEONE ELSE

Right-click a player and choose Find a vendor for them, or type /find @First
Last <item>.

- If they're in your group, distances are from where they stand. Otherwise
  they're from you.
- Picking a vendor opens a whisper to them with the item and a map pin.
  Nothing is sent until you press Enter.
- Closing the window stops finding for them.

GOOD TO KNOW

- Only the items the vendor window shows are saved. If you've filtered it, the
  rest are saved next time you visit with the filter off.
- Distance ignores walls, water and mountains.
- A vendor that walks around is saved where you met it.

OPTIONS

Esc > Options > AddOns > VendorFinder: turn off Set a waypoint on /find if
you'd rather pick the vendor yourself.

COMMANDS

  /find <item> (also /vf)   Searches and sets a waypoint to the nearest vendor
  /find @First Last <item>  Same, for another player (whispers them the pin)
  /find                     Opens or closes the window

MINIMAP BUTTON

Click the button on the minimap edge to open or close the window. Right-click
it for the options, drag it to move it. To hide it, untick it in
Esc > Options > AddOns > VendorFinder.
