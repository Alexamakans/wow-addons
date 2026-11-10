# VendorFinder

A World of Warcraft: Forever addon (interface 16001) that remembers what every vendor you visit sells, and points you to the nearest one that sells an item.

## How it works

- **Recording.** Opening a merchant's window records the vendor, where you stand (the map position and the world position), and every item it sells with its price. Items costing something other than gold are marked "special cost".
- **Per faction.** Vendors are kept per faction (Alliance, Horde, or Neutral for a Pandaren who hasn't picked yet), shared by all your characters of that faction on any realm. You only see your own faction's vendors.
- **Revisits** add any new items and move the vendor to where you now stand. Items are never removed.
- **Finding.** `/find <item>` searches the items with the same fuzzy matching as GlobalInventory: exact, then prefix, word start, substring and subsequence. The window opens with the best match expanded, and the map waypoint goes on its nearest vendor. The waypoint is also tracked, so the arrow points at it.
- **Nearest** means the shortest straight line from where you stand, in yards. Vendors on another continent come next ("elsewhere"). Last come vendors with no recorded position, which were seen inside an instance.

## Window

- Before you type anything it lists every item your faction's vendors sell, by name. Typing narrows it down.
- Each item row shows how many vendors sell it, and the distance to the nearest one.
- Click an item to list its vendors, nearest first. Each vendor row shows its zone, the price and the distance.
- Click a vendor to put the waypoint on it. The vendor you are being sent to is highlighted, and the line at the bottom names it.
- Hover a vendor to see its zone and coordinates.
- Shift-click an item to link it.
- Esc closes the window.

## Commands

| Command | Effect |
|---|---|
| `/find <item>` (`/vf`, `/vendorfinder`) | Search, and put the waypoint on the best match's nearest vendor |
| `/find` | Open/close the window |

## Options

Esc → Options → AddOns → **VendorFinder**.

- **Set a waypoint on /find.** When this is off, `/find` only opens the window and you pick the vendor.

## Known limits

- **The merchant window's filter.** Only the items the window lists are recorded. If its class filter hides some, they are recorded on a later visit with the filter set to show everything.
- **Distance is a straight line.** It ignores walls, water, mountains and flight paths. Distances are worked out when the window refreshes, not live as you move.
- **Moving vendors.** A vendor that walks around is recorded where you met it.
- **Vendors on another continent** have no distance. The waypoint can still be set, but the arrow only points within your continent.
- **Item names** come from the merchant window. An item whose name hadn't loaded yet is named once the game loads it, and it isn't searchable until then.

## Untested in game

1. Opening a vendor records it, including items whose names load late.
2. `/find` sets the waypoint and the arrow points to it. Also check a vendor in a city whose map refuses waypoints: the waypoint should go on the parent zone map instead.
3. Distances and the "nearest first" order are correct, and vendors on another continent are listed as "elsewhere".
4. A vendor opened inside an instance shows "no position", and clicking it says so at the bottom.
5. `/find` doesn't clash with another addon's or the game's `/find` command.

## Install

Link or copy the `VendorFinder` folder into `_forever_/Interface/AddOns/` and restart the client.

## Tests

```sh
luajit tests/run.lua          # from vendor-finder/
luajit shared/tests/run.lua   # from the repository root
```
