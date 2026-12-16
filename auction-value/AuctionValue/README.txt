AuctionValue
============

Records auction house prices from your own scans, plus vendor prices. Other
addons use them: AuctionTooltip shows them in tooltips, and CraftPlanner and
ProfessionPlan use them for crafting costs.

SCANNING

- Click Scan under the auction house window (right side). It scans every
  auction. The game only allows a full scan every 15 minutes or so; the button
  shows the time left.
- You can also scan automatically whenever you open the auction house
  (option), or type /av scan.
- Prices you see while searching are recorded too.
- Opening a vendor records what it sells for gold.

Each realm and faction has its own prices. The neutral auction houses
(Booty Bay, Gadgetzan, Everlook) are kept apart from your faction's, and
both factions' characters on a realm share their prices. Auction prices
older than 7 days are deleted.

PRICES

- Low: the cheapest price per item.
- Med: the typical (median) price per item.
- High: the price most items are at or below (75th percentile).
- 7-day: the average over the last seven days that had a scan.
- none listed: the last full scan didn't find any.
- ?: no price yet.

SEARCH WINDOW

/av opens it, /av <text> opens it with a search.

- Lists every item with prices, with the current low and median and the 7-day
  median. Tick Neutral AH (bottom right) for the neutral auction houses'.
- Type to search. Hover an item for its tooltip, Shift-click to link it.
- The bottom shows how many items there are and when you last did a full scan.

OPTIONS

Esc > Options > AddOns > AuctionValue: scan automatically when the auction
house opens, and keep price ladders (how many are listed at each price, used
by CraftPlanner).

COMMANDS

  /av          Opens or closes the search window
  /av <text>   Opens it and searches for <text>
  /av scan     Starts a full scan (at the auction house)
  /av options  Opens the options

MINIMAP BUTTON

Click the button on the minimap edge to open or close the window. Right-click
it for the options, drag it to move it. To hide it, untick it in
Esc > Options > AddOns > AuctionValue.
