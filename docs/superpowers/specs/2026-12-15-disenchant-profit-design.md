# DisenchantValue: profit or loss against the item's own price

Approved in chat 2026-12-15.

The Disenchant tooltip line shows how much more (or less) disenchanting gives than
the item itself is worth, coloured green for profit and red for loss.

```
Value                                             24g 68s
Disenchant                             23g 55s  (-1g 13s)
  75%  1-2 Soul Dust                               8g 55s
  ...
Classic odds, vs. Value
```

- The difference is `expected disenchant value - item price`, for one item (never
  multiplied by the stack).
- Colour: the "Disenchant" label and the bracketed difference are green on profit,
  red on loss. The expected value stays white. A difference of 0 is shown as
  `(even)` in the normal colours.
- The sign is always written. If the disenchant value is partial (`+`), the
  difference gets a `+` too: `(+8g 55s+)`.
- No difference (and normal colours) when the disenchant value is `?`, the item has
  no price, or the comparison is off.
- Footer (with the breakdown): `, vs. Value` or `, vs. vendor` is added when a
  difference is shown.
- New option **Compare with** (`compareWith`): `value` (default; the item's sell
  price under the addon's own sell options, the same rule as AuctionTooltip's Value
  line, using AuctionValueAPI.KeyFromLink for the item key when present), `vendor`
  (the merchant price), `off`.
- Pure logic `ns.Compare(value, price)` returns the difference or nil; tested.
