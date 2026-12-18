# SellPriceEach: development

For working on SellPriceEach in this repository. What it does is in [`SellPriceEach/README.txt`](SellPriceEach/README.txt), which ships with the addon.

## Install

Link or copy the `SellPriceEach` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Still to check in game

- The game's sell price line is one text line, `Sell Price: <money>`, already added when item tooltip post-calls run, so its text can be extended. (UI source: `GameTooltip_OnTooltipAddMoney`, from the `SellPrice` line post-call in `TooltipDataRules.lua`; that file is tagged `[AllowLoadGameType mainline]`, yet the line shows on Forever.)
- The item tooltip data's `SellPrice` line has `price` (the stack's), and `C_Item.GetItemInfo`'s 11th result is one item's sell price.

## Tests

```sh
cd sell-price-each && luajit tests/run.lua
```

## Detailed behaviour

In an item tooltip post-call, the stack price comes from the tooltip data's `SellPrice` line and the price of one item from `C_Item.GetItemInfo(link)` (11th result). When the stack price is a whole multiple of at least 2, the tooltip line starting with `SELL_PRICE .. ":"` gets ` (<count> x <one item>)` appended in faded grey (`|cffaaaaaa`), formatted with `GetMoneyString(copper, true)`, and the tooltip is re-shown so it widens.

Left alone: single items, items without a sell price, shopping (comparison) tooltips, and the min/max form of the line (`Sell Price:` on its own with Minimum/Maximum lines below).
