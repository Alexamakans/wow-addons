# SellAndRepair: development

For working on SellAndRepair in this repository. What it does is in [`SellAndRepair/README.txt`](SellAndRepair/README.txt), which ships with the addon. Design: [`docs/superpowers/specs/2026-12-21-farming-qol-design.md`](../docs/superpowers/specs/2026-12-21-farming-qol-design.md).

## Install

`SellAndRepair` is symlinked into the game's `_forever_/Interface/AddOns/`.

## Tests

```sh
luajit tests/run.lua          # from sell-and-repair/
luajit shared/tests/run.lua   # from the repository root
```

What gets picked (`Junk.Pick`) and the check that a slot still holds the picked item (`Sell.StillThere`).

## Untested in game

1. Selling with `C_Container.UseContainerItem` from the button's click, and from `MERCHANT_SHOW` (Sell automatically), not being blocked; 0.2 s between sales being enough for the server.
2. `RepairAllItems()` from `MERCHANT_SHOW` not being blocked; `GetRepairAllCost()` returning `cost, canRepair` as Blizzard's merchant frame reads it.
3. The button's place below `MerchantFrame` (TOPLEFT to its BOTTOMLEFT): not overlapping anything on Forever's merchant layout, and the result line fitting.
4. `hasNoValue` in `C_Container.GetContainerItemInfo` for items merchants refuse.

## APIs used

- `C_Container.GetContainerNumSlots`, `GetContainerItemInfo` (`itemID`, `quality`, `stackCount`, `isLocked`, `hasNoValue`), `UseContainerItem`; `ns.Price.VendorSell` (`C_Item.GetItemInfo` sell price).
- `CanMerchantRepair`, `GetRepairAllCost`, `RepairAllItems` (no argument: never guild money), `GetMoney` (all called by Blizzard's merchant frame on Forever).
- ItemTags through `ns.TagSetting` (`ItemTagsAPI`), ItemLock through its saved `ItemLockItems`: both optional.

## Detailed behaviour

- Junk: greys (quality 0) and items with the sell tag (`sellTag`: 0 = a tag named "Vendor", -1 = none, else a tag ID; a deleted tag falls back to "Vendor"), with a vendor price above 0, not `hasNoValue`, not client-locked, not in `ItemLockItems`. Most valuable first, then bag and slot.
- Selling: one entry every 0.2 s (`C_Timer.NewTicker`); each slot is re-read and skipped unless it holds the same item and count, unlocked. Stops on `MERCHANT_CLOSED` or when `MerchantFrame` isn't shown (a use away from a merchant would use or equip the item).
- `MERCHANT_SHOW`: repair first (when `autoRepair`), then sell (when `autoSell`). The result line clears on each visit.
