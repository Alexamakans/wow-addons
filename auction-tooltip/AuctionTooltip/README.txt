AuctionTooltip
==============

Adds auction house prices to item tooltips. Needs the AuctionValue addon,
which records the prices when you scan the auction house.

WHAT IT SHOWS

- AH now: low / median / high price per item from your latest scan, how old
  the scan is and how many were listed. none listed means the last full scan
  didn't find any.
- AH 7d: the same prices averaged over the last seven days.
- Value: what one item is worth to you, set by the three options below. For
  a stack it shows the stack's value, then the price each in grey:
  29s (1s 45c each). When the vendor price is the one used, the line ends
  with (vendor) in grey.

? means there's no price yet. Items that have never been seen at the auction
house get no lines.

OPTIONS

Esc > Options > AddOns > AuctionTooltip:

- Turn the prices on or off.
- Show prices: always (the default), or only while you hold Alt, Ctrl or
  Shift. Without the key, the tooltip says "Hold Alt for details" (or Ctrl,
  or Shift).
- Sell price: where Value comes from: Vendor, or an auction price (Now low,
  median or high, or the same over 7 days). The default is 7d median. A
  7-day price that is missing falls back to the current one, and an auction
  price that is missing falls back to the vendor price.
- Use vendor when higher: use the vendor price when it beats the auction
  price (on by default).
- Take off the AH cut: subtract the 5% auction house cut from auction
  prices (on by default).
