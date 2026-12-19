# DisenchantValue: Disenchant tab at the auction house

## Intent

Find gear on the auction house that is worth more disenchanted than it costs, and buy it quickly. A new **Disenchant** tab in the auction house window lists disenchantable items by profit, shows the live auctions of the selected item, and buys the cheapest profitable one per click. By default it only lists what this character's Enchanting skill can disenchant; a tick shows everything (for buying on one character and disenchanting on another).

## Goals

- A tab next to Buy / Sell / Auctions, built from what AuctionValue already knows (the latest full scan), sorted by expected profit.
- Live auctions for the selected item, with the profit of each.
- **Buy cheapest**: one click buys one auction. When the item has no profitable auctions left, it moves on to the next item, so buying several is a run of clicks.
- Skill filter on by default, **Show all** to turn it off.

## Non-goals

- Buying several auctions with one click. The game only allows a purchase in direct response to a click (`C_AuctionHouse.PlaceBid` has `HasRestrictions = true` in Forever's API docs; Blizzard calls it from its Buy button).
- Searching the whole auction house live. The list comes from the latest scan; only the selected item is searched live.
- Commodities. Disenchantable gear is weapons and armor, which are never commodities.
- Bids. Buyouts only.

## Anti-goals

- **Breaking Blizzard's own buying or posting through taint.** The tab must never write to `AuctionHouseFrame` fields, its `Tabs` table or `numTabs`, and must never call `AuctionHouseFrame:SetDisplayMode` or `PanelTemplates_SetTab`/`SetNumTabs` on it. After building it, check `Logs/taint.log` and ErrorLog for blocked actions while buying and posting through Blizzard's tabs.
- Results in chat (repo rule).

## Constraints

- WoW Forever only. Nothing in the repo yet calls `C_AuctionHouse.SendSearchQuery` or `C_AuctionHouse.PlaceBid` from addon code (GlobalInventory only hooks `PlaceBid`). Both, and the tab, need checking in game.
- Prices come from AuctionValue through `AuctionValueAPI`. DisenchantValue keeps working without AuctionValue; it just has no tab (`## OptionalDeps: AuctionValue`).
- No disenchant skill requirements in game data: `ItemDisenchantLoot.SkillRequired` is 0 for every row at build 70938.

## Approaches

1. **Live listings and Buy cheapest in the tab (chosen).** Everything happens in the tab: list, live auctions, buying. The search, the purchase and the tab are all new to the repo and unverified on Forever.
2. **The tab lists, Blizzard's buy page buys.** Clicking a row opens the item's buy page (as AuctionValue's Shopping panel does). Proven, but you leave the tab for every item and judge each auction's profit yourself.
3. *(Dropped before choosing)* A panel docked to the left of the auction house: always visible but uses screen width; the user preferred a tab.

The user picked 1.

## Design

### The tab

- A button made with Blizzard's `AuctionHouseFrameTabTemplate` (the plain tab look, not the display-mode one), anchored right of `AuctionHouseFrame.AuctionsTab` like Blizzard anchors its tabs (`x = -15`), labelled **Disenchant**. Created when the auction house UI loads (`Blizzard_AuctionHouseUI` via `ADDON_LOADED`, or at once if `AuctionHouseFrame` exists), only when `AuctionValueAPI` exists.
- Clicking it shows the addon's content frame over the auction house's content area (from below the tabs' top row to above the bottom bar, covering the categories list, search bar and results), with an opaque background and a frame level above Blizzard's subframes. Our tab is drawn selected (`PanelTemplates_SelectTab(ourTab)`), and Blizzard's selected tab drawn deselected (`PanelTemplates_DeselectTab` on that button only).
- Leaving the tab: `HookScript("OnClick")` on `BuyTab`, `SellTab` and `AuctionsTab` hides our frame, deselects our tab and selects the clicked tab's look (Blizzard's `SetDisplayMode` returns early when the mode is unchanged, so it would not redraw it). `hooksecurefunc(AuctionHouseFrame, "SetDisplayMode", ...)` also hides our frame, so Blizzard switching itself (e.g. after selling) shows Blizzard's page. Closing the auction house hides it too.
- Opening the auction house always starts on Blizzard's Buy tab (Blizzard's `OnShow`); our tab is not remembered.

### The list (top part of the tab)

- Rows: every price key in AuctionValue's latest scan for the auction house that is open (neutral or faction), whose item ID is in `ns.DE_ITEMS`, has a current low price (`curLow`), and has an expected disenchant value.
- Needs one new AuctionValue function, documented in `auction-value/DEVELOPMENT.md`: `AuctionValueAPI.CurrentKeys()` returns the keys (strings, suffixed ones included) with a current entry in the open auction house's group, or your faction's group when it's closed, plus a second value `neutral` (true when that group is the neutral one) to pass on to `Price`. The same group as `Price(..., neutral)` would pick for the open auction house: AuctionValue already knows which is open (Scanner's `ahGroup`), so the API answers for that one.
- Per row: icon and name (`ns.ItemName`, quality colour), **Cost** = `curLow` of that key, **Value** = `ns.ExpectedValue(ns.Outcomes(...), priceOf)` as the tooltip computes it (same sell options, AH cut, learned odds, partial `+`; materials are priced as the tooltip prices them, even at a neutral auction house), **Profit** = value - cost, green. Only rows with profit above 0 are listed. Sorted by profit, highest first, then item ID.
- **Skill filter** (on by default): a row is listed only if this character's Enchanting rank (skill line 333, from `GetProfessions()` / `GetProfessionInfo()`, as ProfessionPlan's `Knowledge.lua` does) is at least the item's bracket's required skill. A character without Enchanting sees an empty list with the text "Your character doesn't know Enchanting. Tick Show all to list everything."
- **Show all** tick at the bottom of the tab turns the filter off. Saved as setting `deShowAll` (default false), also in the options panel.
- Footer: how many items are listed and when the scan was (`LastScan`), e.g. "23 items, scan 2 h ago". With no scan: "No scan yet. Scan with AuctionValue's Scan button."
- Redraws on `AuctionValueAPI.OnChange`, `SKILL_LINES_CHANGED`, the tick, and showing the tab.

### Skill requirements

`Skill.lua`, hand-written like `Odds.lua`: required Enchanting rank per bracket, by item level and quality. Values from Warcraft Wiki's Disenchanting page (https://warcraft.wiki.gg/wiki/Disenchanting, "Required Enchanting skill"; no Forever source has them: foreverdb.net/disenchanting lists only materials, and `ItemDisenchantLoot.SkillRequired` is 0). The wiki notes that epics below item level 61 use the uncommon/rare ranges. To be checked in game.

| Item level | Uncommon | Rare | Epic |
|---|---|---|---|
| 5 to 20 | 1 | 25 | 1 |
| 21 to 25 | 25 | 25 | 25 |
| 26 to 30 | 50 | 50 | 50 |
| 31 to 35 | 75 | 75 | 75 |
| 36 to 40 | 100 | 100 | 100 |
| 41 to 45 | 125 | 125 | 125 |
| 46 to 50 | 150 | 150 | 150 |
| 51 to 55 | 175 | 175 | 175 |
| 56 to 60 | 200 | 200 | 200 |
| 61 and up | 225 | 225 | 225 |

(Epics under item level 40 hardly exist; the column follows the wiki's rule.) Keyed by the bracket's `minLevel` and quality, so `ns.SkillFor(bracketID)` is a lookup. Pure logic, tested.

### Live auctions (bottom part of the tab)

- Clicking a row selects it and searches for it: `C_AuctionHouse.SendSearchQuery(itemKey, { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }, true)`, item key from `C_AuctionHouse.MakeItemKey(itemID)` (for a suffixed key, the results are filtered to auctions whose `itemLink` gives the same key with `AuctionValueAPI.KeyFromLink`; whether the plain key's search includes suffixed auctions must be checked in game). If `GetItemKeyInfo` is not ready, wait for `ITEM_KEY_ITEM_INFO_RECEIVED` as AuctionValue's `AHPanel.lua` does.
- Results come from `ITEM_SEARCH_RESULTS_UPDATED` / `ITEM_SEARCH_RESULTS_ADDED` for that key: `C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)`. Listed: auctions with a buyout, not your own (`containsOwnerItem`), each with buyout, time left and profit (value - buyout per item, by `quantity`), cheapest first. Unprofitable ones are shown greyed. Hover shows the item tooltip.
- While waiting: "Searching..." in the list area.

### Buy cheapest

- A button under the auctions: **Buy cheapest** with the price and profit ("Buy 12s 30c, +5s 10c"). Its `OnClick` calls `C_AuctionHouse.PlaceBid(auctionID, buyoutAmount)` for the cheapest profitable auction of the selected item. No confirmation popup: the button shows what it buys.
- Disabled when: no profitable auction, not enough money (`GetMoney()`), a purchase is pending, or a search is in flight.
- After a click it waits for `AUCTION_HOUSE_PURCHASE_COMPLETED` (or `AUCTION_HOUSE_SHOW_ERROR`, or 5 s), then searches the item again. When the item has no profitable auctions left, the next row in list order is selected and searched, so the next click buys from it.
- Purchases arrive by mail (Forever), so nothing in the list counts bags.

### Learned values and the scan

The list uses the scan's `curLow`, which goes stale as you buy. When an item's live search returns, its row's cost becomes the live cheapest buyout (or the row has no cost when nothing is listed), so a bought-out item drops off the list by the normal profit rule. These live costs are kept in memory only and cleared when a newer scan arrives (`LastScan` changes). Live searches also update AuctionValue's ladder for the item (its Scanner already records item searches).

## Left to the builder

- Hooking `Blizzard_AuctionHouseUI` loading: as AuctionValue's Scanner does.
- Layout sizes, column widths, the split between list and auctions (about 60/40), and the exact text.
- File split (suggested: `Skill.lua`, `ProfitList.lua` pure logic, `AHTab.lua` UI) and `.toc` order.
- Tests: `ns.SkillFor`, and the pure row building (filter, profit, sort) with stubbed prices.
- README.txt, DEVELOPMENT.md (new APIs, untested list), CHANGELOG `## Unreleased` entries for DisenchantValue and the AuctionValue API addition.

## Needs checking in game

1. The tab: placement, look, switching both ways, Blizzard tabs still working, no taint (taint log, ErrorLog) when buying and posting through Blizzard's tabs afterwards.
2. `SendSearchQuery` from addon code and its results; suffixed items in a plain-key search.
3. `PlaceBid` from our button's click; `AUCTION_HOUSE_PURCHASE_COMPLETED` firing.
4. The skill thresholds.
5. `GetProfessionInfo` rank for Enchanting.
