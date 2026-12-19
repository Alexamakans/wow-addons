AuctionValue
============

Records auction house prices from your own scans, plus vendor prices. Other
addons use them: AuctionTooltip shows them in tooltips, and CraftPlanner and
ProfessionPlan use them for crafting costs. It also keeps shopping lists, and
shows what you still need to buy in a panel at the auction house, together
with what CraftPlanner's craft queue needs.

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

SHOPPING LISTS

- Pick a list at the top of the /av window (the drop-down left of the search
  box). Choose New list... to make one. Choose Prices to go back to prices.
- To add an item: right-click it in the Prices view and pick Add to <list>,
  or open the list and type part of the item's name, then click the item.
- A list shows each item's Want (click the number to change it, Enter
  confirms), Have (what this character owns) and Cost (to buy what is
  missing). The total is at the bottom. Right-click a line to remove it.
- Rename and Delete are at the bottom of a list.
- Tick Show at AH to have the list's missing items appear in the Shopping
  panel at the auction house. Untick it to keep the list out of the panel.
- The Shopping panel sits to the right of the auction house window. Click a
  row, or press Next, to open that item's buy page. Items needing a quantity
  have it filled in for you.
- Merge (bottom left of the panel) shows one row per item, adding up
  everything that needs it. Untick it for a separate row per list and for the
  craft queue.
- Lists and the craft queue add up: what you own is counted once, the craft
  queue first, then your lists in order.
- Have counts bags, bank and mail when GlobalInventory is installed.
  Without it, only your bags count, so purchases waiting in the mail do not
  count yet.

YOUR AUCTIONS

- In the auction house's Auctions tab, left of Cancel Auction, a line adds
  up your auctions: Sold (money on its way to your mail), Listed (still up
  for sale, at their buyout) and Total.

OPTIONS

Esc > Options > AddOns > AuctionValue: scan automatically when the auction
house opens, keep price ladders (how many are listed at each price, used by
CraftPlanner), and merge rows per item in the Shopping panel (also the Merge
tick on the panel).

COMMANDS

  /av          Opens or closes the search window
  /av <text>   Opens it and searches for <text>
  /av scan     Starts a full scan (at the auction house)
  /av list <n> Opens the shopping list named <n>
  /av options  Opens the options

MINIMAP BUTTON

Click the button on the minimap edge to open or close the window. Right-click
it for the options, drag it to move it. To hide it, untick it in
Esc > Options > AddOns > AuctionValue.
