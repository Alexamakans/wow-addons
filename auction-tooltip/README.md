# AuctionTooltip

A World of Warcraft: Forever addon (interface 16001) that adds auction house prices to item tooltips. It needs the **AuctionValue** addon, which records the prices and provides them through `AuctionValueAPI`; AuctionTooltip loads after it and has no data of its own.

## What it shows

- **AH now**: the latest scan's low / median / high unit price, with how old the scan is and the quantity seen. If the latest full scan did not see the item it says `none listed` and the scan's age.
- **AH 7d**: the same three figures averaged over the days with data in the last seven, with the number of days.
- **AH value**: one item's value at the 7-day median (the current median if there is no 7-day figure). For a stack of more than one in your bags or bank it reads **AH value ×N** with the stack's value, then the per-item value in grey: `29s (1s 45c each)`.

A `?` means there is no value for that figure. Items with no auction data get no lines.

## Options

Esc > Options > AddOns > AuctionTooltip:

- **Show auction values in item tooltips** (on by default).
- **Show prices**: **Always** (the default), or only while Alt, Ctrl or Shift is held. Without the key, tooltips of items that have prices get a "Hold Alt for details" line instead, and holding the key shows the prices straight away, also on a tooltip opened by clicking an item link in chat. If GlobalInventory uses the same key, the line appears once.

There are no slash commands.

Settings from before the split, when the tooltips were part of AuctionValue, are not carried over: the checkbox starts on, and the price-source and "(+x)" options now live in CraftPlanner with their defaults.
