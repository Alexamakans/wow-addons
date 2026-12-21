# DisenchantValue: development

For working on DisenchantValue in this repository. What it does is in [`DisenchantValue/README.txt`](DisenchantValue/README.txt), which ships with the addon. Design: [`docs/superpowers/specs/2026-12-15-disenchant-value-design.md`](../docs/superpowers/specs/2026-12-15-disenchant-value-design.md).

## Untested in game

1. The `0x8000` item flag used to decide what can't be disenchanted (`ns.DE_NEVER` in `Data.lua`), and that brackets from live item info (`ns.BracketOf`: `C_Item.GetItemInfoInstant` class, `C_Item.GetItemInfo` quality and item level) match what disenchanting gives, for items missing from ItemSparse such as Cadet Vest of the Wolf.
2. The loot window after a Disenchant: `LOOT_OPENED`, `GetLootSlotInfo`/`GetLootSlotLink` quantities.
3. The bag-click hook (`C_Container.UseContainerItem`, always remembered) and its order versus `UNIT_SPELLCAST_SENT`; `Learn.lua` pairs them within a 0.5 second window. Without a target name only a click before the cast is accepted; the click is used up by every SENT.
4. The `UNIT_SPELLCAST_SENT` target being the item's name for an item (used to reject a mismatched click), and the cast GUID possibly being secret (GUIDs are compared only when both are known).
   Disenchanting an equipped item is not recorded (no bag click).
5. Real odds versus the Classic estimates in `Odds.lua`.
6. Tooltip and options fit: line widths, the `+`, the worst / best line, the Disenchant tab's Worst and Best columns fitting beside the item name, the breakdown, the coloured difference and the green or red label.
7. A typed value persisting (`learnMinExact`) while the slider shows the nearest ten, and moving the slider clearing it.
8. The Disenchant tab (`AHTab.lua`): its place right of Auctions and its look, switching to it and back to Blizzard's tabs (Blizzard's tab looks redrawn by `PanelTemplates_UpdateTabs`), the page's native look (auction house atlases `auctionhouse-background-index`/`-auctions`, `auctionhouse-rowstripe-1`/`-2`, `auctionhouse-ui-row-highlight`/`-select`, `auctionhouse-itemicon-small-border`, `auctionhouse-ui-sortarrow` and `ColumnDisplayButtonShortTemplate` headers, all from Forever's AH source but not seen in our own frames yet; whether the sort arrow points the right way for most-first), Blizzard's pages faded to alpha 0 and back when leaving the tab or closing the auction house (and the window title switching to Disenchant and back), the page (strata HIGH, frame level +500) taking every click over Blizzard's invisible pages, the Buy page's favourite stars included, redraws batched 0.1 s after item names load or AuctionValue data changes (each walks every scanned item; brackets are cached once an item has loaded), and no taint: after using the tab, buy and post through Blizzard's tabs and check `Logs/taint.log` and ErrorLog for blocked actions.
9. `C_AuctionHouse.SendSearchQuery` from addon code and `ITEM_SEARCH_RESULTS_UPDATED`/`_ADDED`; whether a plain item key's search lists random-suffix auctions (suffixed rows keep only auctions whose link gives their key).
10. `C_AuctionHouse.PlaceBid` from the Buy cheapest click, and `AUCTION_HOUSE_PURCHASE_COMPLETED` (or `AUCTION_HOUSE_SHOW_ERROR`) arriving so the next click is allowed (else after 5 s).
11. The skill thresholds in `Skill.lua` (Wowpedia's Classic values; Forever's `ItemDisenchantLoot.SkillRequired` is 0).
12. `GetProfessionInfo`'s rank for Enchanting (skill line 333).
13. Refresh: `C_AuctionHouse.IsThrottledMessageSystemReady` and `AUCTION_HOUSE_THROTTLED_SYSTEM_READY` pacing addon searches (Blizzard's sell frame uses both; a 0.5 s retry backs the event up), materials answering with `COMMODITY_SEARCH_RESULTS_UPDATED`/`HasFullCommoditySearchResults` (non-commodity results are handled too), a refresh and a clicked row's search not getting in each other's way, and how long a refresh of a long list takes.
14. Disenchant button: worked in game under its old name `ItemTagsDisenchant` (2026-12-21, "seems to work well"). After the move to `DisenchantValueNext`: `/click DisenchantValueNext` and the binding (now under the DisenchantValue header) still work; then, one by one: a failed cast (moving, mid-cast) leaves the item alone (not equipped, not sold at a vendor); ItemLock'd items are skipped; the Disenchant tag dropdown lists every ItemTags tag.

## Install

`DisenchantValue` is symlinked into the game's `_forever_/Interface/AddOns/`.

## Tests

```sh
luajit tests/run.lua          # from disenchant-value/
luajit shared/tests/run.lua   # from the repository root
```

## Regenerate data

`Data.lua` (which items can be disenchanted and their bracket) is generated. Download the tables into an empty scratch directory, then run the generator:

```sh
d=$(mktemp -d)
for t in ItemDisenchantLoot ItemSparse Item; do
  curl -L -o "$d/$t.csv" "https://wago.tools/db2/$t/csv?build=1.60.1.70938"
done
python3 -I scripts/gen-disenchant.py "$d"
```

The generator also checks that every material in `Odds.lua` has Forever's item name in its comment. `Odds.lua` is hand-written Classic odds per bracket.

## APIs used

- Disenchant button (`Disenchant.lua`, design `docs/superpowers/specs/2026-12-21-itemtags-disenchant-button-design.md`, moved from ItemTags in `2026-12-21-farming-qol-design.md`): a `SecureActionButtonTemplate` button `DisenchantValueNext`, `type=spell`, `spell=13262`, `target-bag`/`target-slot`. Blizzard's `OnActionButtonClick` uses the slot only when `SpellCanTargetItem()` after the cast. `useOnKeyDown=false` because `/click` sends an up click. No target clears `type`. Target: bags 0 to 4 in slot order, tag from `disenchantTag` through `ns.TagSetting` (ItemTags' `ItemTagsAPI`; 0 = a tag named "DE" in any case, also when the chosen tag was deleted; -1 = none; nothing without ItemTags), skipping `ItemLockItems[itemID]`, client-locked items, and anything but quality 2 to 4 weapons (class 2) and armour (class 4). Retargeted out of combat on tag changes, the option, `BAG_UPDATE_DELAYED`, `ITEM_LOCK_CHANGED` and `PLAYER_REGEN_ENABLED`. Locking an item in ItemLock retargets only at the next bag change. Binding `CLICK DisenchantValueNext:LeftButton` in `Bindings.xml`.

- Disenchant tab: `AuctionValueAPI.CurrentKeys`/`Price`/`LastScan`/`OnChange`/`KeyFromLink`, `C_AuctionHouse.MakeItemKey`, `GetItemKeyInfo`, `SendSearchQuery`, `GetNumItemSearchResults`, `GetItemSearchResultInfo`, `PlaceBid`, `AuctionHouseFrameTabTemplate`, `PanelTemplates_TabResize`/`SelectTab`/`DeselectTab`/`UpdateTabs`, `GetProfessions`/`GetProfessionInfo`.

- `TooltipDataProcessor.AddTooltipPostCall`, `C_Item.GetItemInfoInstant`, `GetMoneyString`.
- `ns.Price.Sell`/`SellOptions`, `ns.ModifierHeld`, `ns.AddModifierHint`, `ns.RefreshTooltipOnModifier`, `ns.TooltipItemLink`, `ns.ItemName` (shared).
- Learning: `hooksecurefunc(C_Container, "UseContainerItem")`, `C_Container.GetContainerItemID`, `UNIT_SPELLCAST_SENT`/`SUCCEEDED`, `LOOT_OPENED`, `GetNumLootItems`, `GetLootSlotType`, `GetLootSlotLink`, `GetLootSlotInfo`.
- Options: `StaticPopupDialogs` / `StaticPopup_Show` (as in CraftPlanner).

## Detailed behaviour

- Disenchant is spell 13262 (Forever's SpellName, build 70938).
- `ns.BracketOf(itemID)` gives the bracket (an `ItemDisenchantLoot` row) of a disenchantable item, worked out live from the client's item info the way the generator works it out from the game data: weapon or armour (class 2 or 4), green to epic, item level 5 or more, then the bracket for that class, quality and level. Items in `ns.DE_NEVER` (flagged never disenchantable in ItemSparse) are never disenchantable; that flag has no live source. Until the client has loaded the item, the generated `ns.DE_ITEMS[itemID]` answers. Live first because ItemSparse at build 70938 lacks 11231 of Item's 19079 weapons and armour, and can disagree with the server (Cadet Belt is white there). `ns.ODDS[class][quality][minLevel]` lists `{ chance, itemID, min, max }` rows, each bracket's chances adding up to 1.
- `ns.Outcomes` uses your recorded disenchants for a bracket once it has `learnMin` or more (exactly that number, not one more), else Classic odds. Learned data is keyed by `ItemDisenchantLoot` IDs, which must stay stable across builds. Saved in `DisenchantValueDB.learned[bracket] = { n, drops = { [itemID] = { times, total, lo, hi } } }`.
- `ns.ExpectedValue`: sum of `chance * average amount * price`. A material without a price counts 0 and marks the value partial (`+`); with no prices at all it is nil (`?`).
- `ns.ValueRange`: the least (smallest `min * price`) and most (largest `max * price`) one disenchant gives, treating outcomes as exclusive (Classic gives one material per disenchant; learned data is read the same way, so a learned disenchant that gave two materials at once is not summed). An unpriced material counts 0, so the least is 0; no prices at all is nil. Tooltip: `  Profit worst / best` (least and most minus the compared price) or, without a comparison, `  Worst / best`; `+` when partial. Disenchant tab: `Worst` and `Best` columns (`worst = lo - cost`, `best = hi - cost`, copper hidden).
- Prices use the shared sell options (`sellSource` default `weekMed`, `vendorWhenHigher`, `ahCut`).
- A loot window is recorded only after a finished Disenchant cast on a known item (within 1.5 s), so corpses and chests are never counted.
- Tooltip: the `Disenchant` line, then with `breakdown` one line per material (`pct  amount name`, price each) and a grey `Classic odds` or `Your N disenchants`. Learned amounts are rounded.
- Profit or loss: `compareWith` (`value` default, `vendor`, `off`). `value` is `ns.Price.Sell` of one item under the sell options, keyed by `AuctionValueAPI.KeyFromLink` when present (as AuctionTooltip's Value line); `vendor` is `ns.Price.VendorSell`. `ns.Compare(value, price)` is the difference, shown as ` (+X)` in green or ` (-X)` in red after the value, with the `Disenchant` label coloured the same; 0 is `(even)`. A partial value adds `+` to the difference. Nothing when either side is unknown. The grey footer gets `, vs. Value` or `, vs. vendor`.
- Options: `learnMin` slider 10 to 1000 in tens; "Type a number" accepts 1 to 99999 and stores it in `learnMinExact` (0 = unset) while moving the slider to the nearest ten; moving the slider away clears it; `ns.LearnMin()` is the effective value; "Forget my disenchants" empties `learned`.
- Disenchant tab (`AHTab.lua`, logic in `Profit.lua` and `Skill.lua`): built when `Blizzard_AuctionHouseUI` loads and `AuctionValueAPI.CurrentKeys` exists. Never writes Blizzard's auction house state (no `SetDisplayMode`, no change to `Tabs`, `numTabs` or `selectedTab`): its page is an addon frame in the window (strata HIGH, so it is above the Buy page's strata HIGH favourite stars; no background of its own), Blizzard's display-mode frames (every name in `AuctionHouseFrameDisplayMode`) are set to alpha 0 while it shows and back on its OnHide (alpha runs no Blizzard code, unlike `Hide`), the window title's text is set to Disenchant and put back unless Blizzard has set its own meanwhile, the tab's parent is an addon frame (the tab template's `parentArray="Tabs"` would otherwise add it to `AuctionHouseFrame.Tabs`), and hooks on Blizzard's tab clicks and on `SetDisplayMode` hide it again.
- List: `ns.ProfitRows` over `CurrentKeys()`: a key's item must have a bracket; cost is the key's `curLow` at the open auction house (or the live cheapest buyout per item once searched; these are dropped when `LastScan` changes); value is `ns.ValueOf` (the tooltip's value); only profit above 0, most profit first, or with `deSort = "roi"` (the ROI heading; Profit sets it back) highest `roi = profit / cost` first, `"worst"`/`"best"` (the Worst and Best headings) highest `worst`/`best` first with rows lacking it last, ties by profit; an unknown `deSort` sorts by profit. Without `deShowAll` only brackets `ns.CanDisenchant(bracket, ns.EnchantingRank())`.
- Skill: `ns.SkillFor(bracket)` by the bracket's lowest item level: up to 20 needs 1 (rares 25), 21 to 25 needs 25, then 25 more per 5 levels to 200 at 56 to 60, and 225 from 61. Epics use the same values.
- Refresh (`AHTab.lua`, queue and fields in `Profit.lua`): `ns.RefreshQueue(rows, outcomesOf)` lists every material the listed rows' brackets can give, then every listed item, each once. They are searched one at a time with `SendSearchQuery` (waiting for the throttle and `GetItemKeyInfo`, `SEARCH_TIMEOUT` per entry, then skipped). A material's full results become `ns.liveMats[itemID] = AuctionValueAPI.Summarize(levels)` (`{ l, m, h, q }`, the scan's own statistics; nothing listed keeps the scan's price); an item's set `live[key]`, the cheapest buyout per item not yours, for each of its rows (suffixed rows their own suffix's). `ns.MatPrice` (tooltip and tab) uses a live material through `Price.PickSell` with `ns.LiveField` mapping the sell source to low, median or high now. Both are dropped when `LastScan` changes. The button reads Stop while running and the footer shows progress; closing the auction house ends it.
- Auctions: clicking a row runs `SendSearchQuery`; an empty first results event is ignored until `HasFullItemSearchResults`, and `ns.AfterSearch` decides when to move on sorted by buyout; `ns.LiveAuctions` keeps buyouts that aren't yours, cheapest per item first. Buy cheapest calls `PlaceBid(auctionID, buyout)` on the first profitable one (no popup), waits for the purchase (or 5 s) and searches again. When a search finds nothing profitable the next row is selected and searched.
