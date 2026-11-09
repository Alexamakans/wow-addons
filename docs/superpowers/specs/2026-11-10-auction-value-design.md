# AuctionValue — design

## Intent
When I'm out in the world with an item in my bags, I want to know whether to keep it (and sell it on the auction house) or vendor it. When I'm crafting, I want to know what each reagent costs and whether a craft is worth it. This is an addon for WoW Forever (interface 16001, build 1.60.1). The client has the modern auction house (`C_AuctionHouse`, using the Camelot category data).

The user decided:
- Show auction values as **low / median / high**, two ways: the **current** values and a **7-day moving average**. The 7-day figure uses however many days of data exist, if fewer than 7.
- Assume the full auction-house scan (`C_AuctionHouse.ReplicateItems`) has a **15-minute cooldown** on Forever.
- **Disenchant values are out.**
- Build it subagent-driven, with sensible defaults (the "Claude's call" items below).

Repo rules carried over:
- No third-party libraries. Code that is common to several addons goes into `shared/`.
- Show information in windows and tooltips, not chat output.
- Keep tests minimal: only the core logic that correctness depends on.
- Work directly on `main`.

## Goals
1. **Price data, per realm + faction group.** The group key is `<realmID from UnitGUID>-<faction>`, the same grouping GlobalInventory uses.
2. **Full scan** at the auction house:
   - A **Scan** button on the auction house frame shows a cooldown countdown and the scan progress.
   - An optional auto-scan runs when the auction house is opened and the cooldown is ready (default **on**).
3. **Passive capture.** Every browse or search result page records the lowest price and the quantity of each item key it shows.
4. **Vendor buy prices.** Opening a merchant records the unit price of each item it sells for gold in unlimited supply. These prices are account-wide.
5. **Tooltips** on any item, anywhere:
   - `AH now: low / med / high` with the age of the scan and the quantity listed. If the latest full scan didn't see the item, this reads `none listed`.
   - `AH 7d: low / med / high` with the number of days that have data.
   - A one-line keep-or-vendor verdict that compares the AH median after the 5% auction cut with the vendor sell price.
   - All values are per unit. When the hovered stack is larger than one, a `stack ×N` median total is added.
6. **Crafting panel** in the profession window, for the selected recipe:
   - Each required reagent with the quantity needed, how many you have, the unit price and the line cost. Unknown prices show as `?`.
   - Totals: the total cost, the cost to buy only what's missing, the product's value (×average output quantity, after the 5% cut), and the profit.
   - If any price is unknown, the profit is marked incomplete.
7. **Options:**
   - Toggles for the tooltip lines, the verdict, auto-scan and the crafting panel.
   - A **price source** setting for the crafting panel: current low, current median, 7d low or 7d median. The default is **7d median**.

## Non-goals / anti-goals
- Disenchant values.
- Posting, undercutting or buying automation.
- Sales history.
- Cross-realm data.
- Any chat output.
- Taint: use only `hooksecurefunc` and our own frames.
- Freezing the client on a scan: process results in chunks across frames.

## Definitions (Claude's calls)
- **Unit price** = `buyoutPrice / count`. Bid-only auctions (buyout 0) are ignored.
- **Snapshot stats** for a single scan, over that item's auctions, quantity-weighted:
  - `low` = the minimum unit price.
  - `med` = the weighted median.
  - `high` = the weighted 75th percentile. The absolute maximum is usually a joke listing.
  - `qty` = the total quantity.
- **Item key.** Use `itemID`, or `"itemID:suffixID"` when the item has a random suffix (suffix ≠ 0). In a hyperlink the suffix is the 7th field after `item:`, as in `item:id:enchant:g1:g2:g3:g4:suffix:...`. In browse results it is `itemKey.itemSuffix`. Random-suffix greens ("of the Bear") differ a lot in price, so they are kept apart.
- **Day buckets.** The day number is `floor(time() / 86400)` in UTC. Each day keeps the stats of the **last full scan** of that day. Days older than 7 are pruned (`today - 6` .. `today` are kept).
- **7d values** = the mean of each of `low`, `med` and `high` over the day buckets that are present, plus the count of days.
- **Current values:**
  - They come from the latest full scan that saw the item, with that scan's time.
  - If a browse result is newer than that scan, its `minPrice` becomes the current `low`, and the browse `qty` is shown. `med` and `high` stay from the scan.
  - If the group's latest full scan is newer than the item's current record, the item is **not listed now**.
- **Verdict.** Use the AH median, 7d if it exists and current otherwise, × 0.95. If that is greater than the vendor sell price (`select(11, C_Item.GetItemInfo)`), show `Sell on AH (+X each)`. Otherwise show `Vendor it`. Items that can't be vendored (sell price 0) show `AH only`. With no AH data there is no verdict line.
- **Crafting unit price** = the minimum of the known vendor buy price and the chosen AH source. For a slot that accepts several items, use the cheapest one with a known price. "Have" is `C_Item.GetItemCount(id, true)` for the current character (bags + bank).
- **Product value** = the AH source price of the output × `(quantityMin + quantityMax) / 2` × 0.95.
- **Commands:**
  - `/av` opens the options.
  - `/av scan` starts a full scan if the auction house is open and the cooldown is ready. Otherwise it does nothing visible apart from the scan button's state.
- **Scan cooldown** is tracked from our own last `ReplicateItems` call and persisted, so it survives a reload.

## Data (SavedVariables `AuctionValueData`)
```
{ version = 1,
  vendor = { [itemID] = unitBuyPrice },
  groups = { ["6951-Alliance"] = {
      lastScan = t, lastScanRequest = t,
      items = { [key] = { cur = {l,m,h,q,t}, seen = {l,q,t}, days = { [dayNum] = {l,m,h,q} } } } } } }
```

## Left to the builder
- The frame layout and the exact anchors.
- How to wait for item info during a scan. Links may be nil until the item is cached; use `ContinuableContainer` and `Item:CreateFromItemID`, as the Blizzard UI does.
- Chunk sizes.
