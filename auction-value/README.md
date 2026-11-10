# AuctionValue

A World of Warcraft: Forever addon (interface 16001) that records auction house prices from your own scans and shows them in item tooltips, with a keep-or-vendor verdict and a crafting cost panel.

## What it records

- Full scans. A **Scan** button sits in the auction house title bar, next to the close button. It is disabled during the cooldown, which is assumed to be 15 minutes, and shows the time left. A scan can also start with `/av scan`, or automatically when the auction house opens (the **autoScan** option). Auctions without a buyout price are ignored. Each item gets the cheapest unit price, the quantity-weighted median and the quantity-weighted 75th percentile. A full scan also keeps one summary per day: the last scan of each day.
- Browse results. Prices you see while searching are recorded too, as the current low only.
- Vendor buy prices. Opening a merchant records the gold price of items with unlimited stock. Items with limited stock or an extended cost (tokens, honor and so on) are skipped.

Prices are grouped by realm ID plus faction, so each realm and faction has its own data. Auction data older than 7 days is removed; vendor prices are kept indefinitely.

## Values

- **Low** is the cheapest unit price (buyout divided by stack size).
- **Med** is the quantity-weighted median unit price.
- **High** is the quantity-weighted 75th percentile.
- **7-day** figures are the average of the daily values over the days that have data, out of the last seven. The tooltip shows how many days that was, like "(3d)".
- **none listed** means the latest full scan did not see the item.
- A `?` means there is no value for that figure.

## Tooltips

Item tooltips get these lines:

- **AH now**: low / med / high from the latest scan, with its age and the quantity on sale. For an item only seen while browsing, only the low is known.
- **AH 7d**: the 7-day low / med / high.
- A verdict, using the 7-day median (or the current median if there is no history). The auction house takes a 5% cut, so the median is multiplied by 0.95 and compared with the item's vendor sell price. It reads "Sell on AH" with the gain per item, or "Vendor it" with the loss per item if sold on the AH. Items with no sell price show "AH only (no vendor price)".
- **AH stack ×n**: the value of the stack, only for items in your bags and only if the stack holds more than one.

Tooltips and the verdict can each be turned off.

## Crafting panel

A panel beside the profession window lists each reagent of the selected recipe with:

- **have/need**. "Have" counts this character's bags and bank. It is red when you have too little.
- The unit price. This is the lower of the vendor price and the auction price from the chosen source.
- The cost for the needed quantity.

Below the rows:

- **Total**: the cost of all reagents.
- **To buy**: the cost of only what you are missing.
- **Value (after cut)**: the crafted item's price from the same source, times the average output quantity, times 0.95.
- **Profit**: value minus total.

A price that is unknown shows `?`, and the totals that depend on it are `?` too. A reagent slot that accepts several items uses the cheapest one that has a price.

The price source is an option: current low, current median, 7-day low or 7-day median (the default).

## Install

Link or copy the `AuctionValue` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **AuctionValue**.

- Show auction values in item tooltips.
- Show keep-or-vendor advice.
- Scan automatically when the auction house opens.
- Show reagent costs in the profession window.
- Crafting price source.

## Commands

| Command | Effect |
|---|---|
| `/av` (`/auctionvalue`) | Open the options |
| `/av scan` | Start a full scan (only at the auction house, and only when the cooldown is over) |

## Tests

```sh
luajit tests/run.lua          # from auction-value/
luajit shared/tests/run.lua   # from the repository root
```
