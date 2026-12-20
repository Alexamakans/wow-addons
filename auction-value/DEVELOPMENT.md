# AuctionValue: development

For working on AuctionValue in this repository. What it does is in [`AuctionValue/README.txt`](AuctionValue/README.txt), which ships with the addon.

## AuctionValueAPI

A global table for other addons. Everything answers for the current realm and faction, and returns nil when there is no data. `Price`, `Current`, `Week` and `LastScan` take an optional last argument `neutral`: `true` answers for the realm's neutral auction house instead. `UnitCost` and `CostFor` are always your faction's.

| Function | Returns |
|---|---|
| `Price(key, source)` | Unit price in copper. `key` is an item key string (`"15215:588"`) or an item ID. `source` is `curLow`, `curMed`, `curHigh`, `weekLow`, `weekMed` or `weekHigh` (high: the quantity-weighted 75th percentile). |
| `Current(key)` | The latest scan's entry `{l, m, h, q, t}` (plus `seen`), `"none"` if the latest scan missed the item, or nil |
| `Week(key)` | The 7-day averages `{l, m, h, n}`, or nil |
| `LastScan()` | Time of the latest complete scan |
| `VendorBuy(itemID)` | The recorded vendor buy price |
| `UnitCost(itemID, source)` | The lower of the vendor price and the auction price from `source` |
| `CostFor(key, count)` | Copper to buy the cheapest `count` units from the latest ladder, and how many units are listed. When fewer are listed the cost covers all of them. nil without a ladder, or when **keepLadders** is off |
| `CurrentKeys()` | The keys (suffixed ones included) the latest data lists for the open auction house, or your faction's when it's closed, leaving out items the latest scan missed; second value: whether that is the neutral auction house (pass it on to `Price`) |
| `KeyFromLink(link)` | The item key of an item link |
| `Summarize(levels)` | `{ l, m, h, q }` of `{ unit, qty }` auction levels, the way a scan computes them (low, quantity-weighted median and 75th percentile, quantity) |
| `AH_CUT` | `0.95` |
| `OnChange(fn)` | Calls `fn()` after new prices are recorded (a scan, browsing, a merchant), at most once per half second |
| `ShoppingSource(name, fn)` | Registers (or replaces, by name) a shopping source. `fn()` returns rows `{itemID, count, cost, available, note, fromStock}` |
| `ShoppingChanged()` | Asks the shopping panel to redraw, at most once per frame |

## Install

Link or copy the `AuctionValue` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua          # from auction-value/
luajit shared/tests/run.lua   # from the repository root
```

Not checked in game: prices from a neutral auction house landing in the neutral group, and the window's Neutral AH box. Not covered by tests: a ladder recorded after a full scan and after a commodity search, and `CostFor` matching the auction house's quoted total for a commodity. Also unchecked in game, for the shopping lists: the Shopping panel after its move from CraftPlanner (Next, the commodity quantity fill, rows counting down once the mail is seen), list rows in the panel and merging with the craft queue's buys, the Merge tick's placement, the view picker, the Want boxes in scroll rows (focus, committing on Enter and focus lost), the right-click menus, and Have counts from GlobalInventory's `Holdings`. Also unchecked in game: the auction totals line (its place left of Cancel Auction, hiding with the All Auctions list, updating on `OWNED_AUCTIONS_UPDATED` and after a cancel), and how a sold auction won by a bid, or a listed bid-only auction, reports its price. Check those in game.

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that records auction house prices from your own scans and vendor buy prices. It has a search window of its own; the tooltip lines live in the **AuctionTooltip** addon and the profession window costs in **CraftPlanner**. Both read the data through `AuctionValueAPI`.

### What it records

- Full scans. A **Scan** button sits under the auction house window on the right, in line with the Buy/Sell/Auctions tabs. It is disabled during the cooldown, which is assumed to be 15 minutes, and shows the time left. If the server never sends the auctions (60 s), or the window closes before it does, the cooldown is only 10 seconds. While a scan runs, a progress bar left of the button shows what it is doing: waiting for the server, reading auctions, loading items, saving.
- Items the game hasn't loaded are priced by item ID without loading them. Only weapons and armor are loaded first, since only they can have a random suffix ("of the Bear") that is priced separately. They load 100 at a time: loading thousands at once overflows the game's item cache, which drops items again (your bag items' tooltips then flash "Retrieving item information"). An item that doesn't load within 10 seconds is left out of the scan. A scan can also start with `/av scan`, or automatically when the auction house opens (the **autoScan** option). Auctions without a buyout price are ignored. Each item gets the cheapest unit price, the quantity-weighted median and the quantity-weighted 75th percentile. A full scan also keeps one summary per day: the last scan of each day.
- Browse results. Prices you see while searching are recorded too, as the current low only.
- Price ladders (the **keepLadders** option, on by default). Each item also keeps every price level of the latest scan: how many units are listed at each unit price. A complete full scan replaces all ladders, so an item the scan didn't list has none. Searching for one item at the auction house also records its ladder, but only when the client has the full result list (commodities, and items by buyout price). Ladders older than 7 days are removed. Turning the option off clears them.
- Vendor buy prices. Opening a merchant records the gold price of items with unlimited stock. Items with limited stock or an extended cost (tokens, honor and so on) are skipped.

Prices are grouped by realm ID plus faction, so each realm and faction has its own data. A neutral auction house (Booty Bay, Gadgetzan, Everlook) has its own group, `<realm id>-Neutral`, shared by both factions. Which one is open is read when the window opens: `UnitFactionGroup("npc")` is nil at a neutral auctioneer and the faction at a faction one (both checked in game, see `docs/forever-notes.md`). Without an `npc` unit it assumes your faction's. Scans, browse results and ladders go to that group, and the scan cooldown is kept per group. Prices recorded before this split (2026-12-15) stay in the faction group, neutral ones included. Auction data older than 7 days is removed; vendor prices are kept indefinitely.

### Values

- **Low** is the cheapest unit price (buyout divided by stack size).
- **Med** is the quantity-weighted median unit price.
- **High** is the quantity-weighted 75th percentile.
- **7-day** figures are the average of the daily values over the days that have data, out of the last seven. The tooltip shows how many days that was, like "(3d)".
- **none listed** means the latest full scan did not see the item.
- A `?` means there is no value for that figure.

### Search window

`/av`, or `/av <text>` to open it with a search. It works like GlobalInventory's and VendorFinder's windows.

- It lists every item with auction data for this realm and faction, by name. The **Neutral AH** box at the bottom right lists the realm's neutral auction house instead (not saved; it starts unticked). Typing narrows it down with the same fuzzy matching (exact, prefix, word start, substring, subsequence), best match first.
- Each row shows the current **Low** and **Median** and the **7-day median**. "none listed" means the latest full scan didn't see the item.
- Hover an item for its tooltip (with AuctionTooltip's price lines when that addon is on). Shift-click links it.
- The footer counts the items listed and says when the last full scan was.
- Names are saved from the auctions a scan reads, when the game has the item loaded. Other items get their names from the game as it loads them, so they show up a moment after the window opens. Until then they're listed as `item:<id>` at the bottom, and only when the search box is empty.
- Esc closes it; drag the title to move it.

### Shopping lists

Saved in the addon's data as `lists = { { name, show, items = { { key, want } } } }`, in list order (`Lists.lua`, pure logic). `key` is the item ID as text, or `<id>:<suffix>` for a random-suffix item. Names are unique and not empty; `want` is a whole number of 1 or more; an item is on a list once. `show` (default true) decides whether the list feeds the Shopping panel.

The `/av` window has a picker at the top: **Prices**, each list, and **New list...**. The view is not saved. In a list view the columns are **Want**, **Have** and **Cost**.

- Add from the Prices view by right-click (Add to a list, or Add to new list...). In a list view, typing in the search box shows the matching items instead of the lines; clicking one adds it with a want of 1 and clears the box.
- **Want** is an edit box in the row. It is committed on Enter or when it loses focus: a number of 1 or more is saved (rounded down), anything else puts the old value back. Redraws are deferred while it has focus, so typing is not interrupted, and one runs when it lets go.
- **Have** is this character's count: `GlobalInventoryAPI.Holdings(itemID)` bags + bank + mail for this character's GUID when GlobalInventory is installed, else `C_Item.GetItemCount(itemID)` (bags only). A suffixed key counts by its item ID. **Cost** is for what is missing (want - have), from `AuctionValueAPI.CostFor(key, count)`, else `Price.Buy(key, "curLow") * count`; nothing when unpriced. When a ladder lists fewer than wanted, the shortfall is priced at `Price.Buy(key, "curLow")` (unpriced if that is unknown). The total shows a grey `?` when any line is unpriced.
- Right-click a line to remove it. **Rename** and **Delete** (with confirmation) are at the bottom; **Show at AH** sets `show`. `/av list <name>` opens a list's view (case-insensitive).

### Shopping panel

Docked to the right of the auction house (`AHPanel.lua`), shown only when there are rows. Rows come from the registered shopping sources (`AuctionValueAPI.ShoppingSource`; CraftPlanner's "Craft queue" is one) and from the shown lists.

- **Stock share-out.** What this character owns is shared out once per item. A source row's `fromStock` (copies the queue already takes from stock) is taken off first, but only for plain keys. Then the shown lists are walked in list order and each line takes what is left, up to its want; the rest is the line's count to buy. Suffixed keys are not reduced by `fromStock`.
- **Rows.** Source rows have a count, optional cost, `available` and note. List rows have the key, the count still to buy, and the list as source. A row with count 0 only reserves stock. List row costs come from the same cost lookup as the window.
- **Consolidated or separate** (`shoppingMerge` setting, default on; the Merge tick on the panel and the option both set it). Consolidated: one row per key, counts and costs added (cost is unknown if any part is), `available` the largest seen, and the parts kept for the "x4 (Craft queue 3, Armor 1)" text. Separate: one row per source and list. A row's id is its key when consolidated, else the key plus the source, so the current row survives redraws. Rows are sorted by cost, highest first, unpriced last, then by item ID.
- **Opening an item.** Clicking a row, or **Next** (the first row that is not the current one; disabled when none is left), opens the item's buy page with `SelectBrowseResult`. If the game lacks the item's key info it waits for `ITEM_KEY_ITEM_INFO_RECEIVED`. A commodity has the row's count filled in on its search results, through Blizzard's `CommoditiesQuantitySelectionChanged`. A suffixed key opens the plain item and never fills a quantity.
- **Redraws** on: shopping source changes (`ShoppingChanged`), list edits, `AuctionValueAPI` data changes, GlobalInventory changes, `BAG_UPDATE_DELAYED`, opening or closing the auction house, and the auction house UI loading. Only `ShoppingChanged` is throttled (at most one redraw per frame); the others redraw directly. A deleted or renamed list just disappears from the next redraw. Purchases arrive by mail, so rows count down once GlobalInventory sees the mail.

`fromStock` (from CraftPlanner) counts the stock this character's queue uses plus what it is to send to other characters' queues.

### Auction totals

One line in Blizzard's Auctions tab (`AuctionTotals.lua`), a font string of the All Auctions list anchored left of Cancel Auction, so it shows only with that list. It reads `C_AuctionHouse.GetOwnedAuctions()` and shows **Sold**, **Listed** and **Total** (`Owned.AuctionTotals`). A listed auction's price is per unit, so it counts buyout (else its current bid) times quantity; a sold auction's price is already the whole sale (Blizzard shows it as the incoming amount), counted as is. Amounts are before the auction house cut. It updates on `OWNED_AUCTIONS_UPDATED`, a frame after `AUCTION_CANCELED`, and when the list is shown. Nothing of Blizzard's is written.
