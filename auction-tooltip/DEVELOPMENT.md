# AuctionTooltip: development

For working on AuctionTooltip in this repository. What it does is in [`AuctionTooltip/README.txt`](AuctionTooltip/README.txt), which ships with the addon.

## Install

Link or copy the `AuctionTooltip` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that adds auction house prices to item tooltips. It needs the **AuctionValue** addon, which records the prices and provides them through `AuctionValueAPI`; AuctionTooltip loads after it and has no data of its own.

### What it shows

- **AH now**: the latest scan's low / median / high unit price, with how old the scan is and the quantity seen. If the latest full scan did not see the item it says `none listed` and the scan's age.
- **AH 7d**: the same three figures averaged over the days with data in the last seven, with the number of days.
- **Neutral now** and **Neutral 7d**: the same two lines for the realm's neutral auction house (`AuctionValueAPI.Current(key, true)`, `Week(key, true)`), only when it has data. AH now and AH 7d are your faction's; Value uses your faction's prices only.
- **Value**: one item's value from `ns.Price.Sell(key, ns.settings)`, using the shared sell options (`sellSource` default `weekMed`, `vendorWhenHigher`, `ahCut`; `ns.Price.SellOptions` in the options window). For a stack of more than one in your bags or bank it reads **Value ×N** with the stack's value, then the per-item value in grey: `29s (1s 45c each)`. `  (vendor)` in grey is appended when the vendor price was used. Items never seen at the AH still get no lines.

A `?` means there is no value for that figure. Items with no auction data get no lines.
