AuctionTooltip
==============

Adds auction house prices to item tooltips. Needs the AuctionValue addon,
which records the prices when you scan the auction house.

WHAT IT SHOWS

- AH now: low / median / high price per item from your latest scan, how old
  the scan is and how many were listed. none listed means the last full scan
  didn't find any.
- AH 7d: the same prices averaged over the last seven days.
- AH value: what one item is worth (the 7-day median, or the current one if
  there's no 7-day price). For a stack it shows the stack's value, then the
  price each in grey: 29s (1s 45c each).

? means there's no price yet. Items that have never been seen at the auction
house get no lines.

OPTIONS

Esc > Options > AddOns > AuctionTooltip:

- Turn the prices on or off.
- Show prices: always (the default), or only while you hold Alt, Ctrl or
  Shift. Without the key, the tooltip says "Hold Alt for details" (or Ctrl,
  or Shift).
