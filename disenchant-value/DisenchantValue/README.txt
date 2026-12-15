DisenchantValue
===============

Shows what a weapon or armor piece is expected to be worth if you
disenchant it. It needs the AuctionValue addon for auction prices; without
it only vendor prices are known.

WHAT IT SHOWS

- Disenchant: the expected value of one disenchant, from the chance of each
  material, how many drop, and what each is worth to you.
- + after the value means some materials have no price yet. They count as
  nothing, so the real value is higher.
- ? means no material has a price.
- After the value, in brackets: how much more (green, +) or less (red, -)
  disenchanting gives than selling the item. The Disenchant label turns
  green or red too. "even" means the same.
- The breakdown lists each material: its chance, the amount, and its price
  each. A grey line says where the odds come from.

WHERE THE ODDS COME FROM

At first the odds are Classic community estimates. Every disenchant you do
is recorded by kind (type, quality and item level range). Once you have
disenchanted enough of one kind (10 by default), your own results are used
for it instead, and the grey line says "Your 25 disenchants".

OPTIONS

Esc > Options > AddOns > DisenchantValue:

- Show in item tooltips, and whether it needs a key held (Alt, Ctrl or
  Shift).
- Show the breakdown: the material lines under the value.
- Compare with: what disenchanting is weighed against. The item's sell
  price (the default, worked out with the sell options below), its vendor
  price, or nothing.
- Sell price: where prices come from (Vendor, or Now / 7d low, median or
  high), whether the vendor price is used when higher, and whether the
  auction house cut is taken off.
- Use mine after: how many disenchants of a kind before your own odds
  replace the Classic ones. The slider moves in tens; Type a number takes
  any whole number from 1 to 99999.
- Forget my disenchants: deletes everything recorded.
