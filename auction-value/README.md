# AuctionValue

A World of Warcraft: Forever addon (interface 16001) that records auction house prices from your own scans and vendor buy prices. It has no tooltip or crafting window of its own: the tooltip lines live in the **AuctionTooltip** addon and the profession window costs in **CraftPlanner**. Both read the data through `AuctionValueAPI`.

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

## AuctionValueAPI

A global table for other addons. Everything answers for the current realm and faction, and returns nil when there is no data.

| Function | Returns |
|---|---|
| `Price(key, source)` | Unit price in copper. `key` is an item key string (`"15215:588"`) or an item ID. `source` is `curLow`, `curMed`, `curHigh`, `weekLow`, `weekMed` or `weekHigh` (high: the quantity-weighted 75th percentile). |
| `Current(key)` | The latest scan's entry `{l, m, h, q, t}` (plus `seen`), `"none"` if the latest scan missed the item, or nil |
| `Week(key)` | The 7-day averages `{l, m, h, n}`, or nil |
| `LastScan()` | Time of the latest complete scan |
| `VendorBuy(itemID)` | The recorded vendor buy price |
| `UnitCost(itemID, source)` | The lower of the vendor price and the auction price from `source` |
| `KeyFromLink(link)` | The item key of an item link |
| `AH_CUT` | `0.95` |
| `OnChange(fn)` | Calls `fn()` after new prices are recorded (a scan, browsing, a merchant), at most once per half second |

## Install

Link or copy the `AuctionValue` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **AuctionValue**.

- Scan automatically when the auction house opens.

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
