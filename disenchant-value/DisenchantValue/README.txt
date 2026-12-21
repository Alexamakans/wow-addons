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
- Profit worst / best: the profit if the disenchant gives the least it
  can (the poorest material, fewest of it) and the most it can. Without a
  comparison it reads Worst / best and shows the value itself.
- The breakdown lists each material: its chance, the amount, and its price
  each. A grey line says where the odds come from.

WHERE THE ODDS COME FROM

At first the odds are Classic community estimates. Every disenchant you do
is recorded by kind (type, quality and item level range). Once you have
disenchanted enough of one kind (10 by default), your own results are used
for it instead, and the grey line says "Your 25 disenchants".

AT THE AUCTION HOUSE

With AuctionValue installed, the auction house gets a Disenchant tab next
to Buy, Sell and Auctions. It lists the items from AuctionValue's last
scan that are worth more disenchanted than they cost, most profit first:
what the cheapest one costs, what disenchanting it is expected to give, and
the difference. Worst and Best are the profit from the poorest and the
richest disenchant it can give.

- Only items your Enchanting skill can disenchant are listed. Tick Show
  all to see everything (to buy for another character, say).
- Click the Profit, ROI, Worst or Best heading to sort by it. Worst puts
  the safest buys first. ROI is the profit as a
  share of the price: +50% means you get back what you paid and half again.
- Click an item to see its auctions right now, with the profit of each.
- Buy cheapest buys the cheapest auction that makes a profit, one per
  click. When an item has none left, it moves on to the next item, so you
  can keep clicking. Purchases arrive by mail.
- Prices in the list are from the last scan, so they can be out of date
  until you click an item. Scan again with AuctionValue's Scan button, or
  click Refresh: it searches every listed item and every material they
  disenchant into, one at a time, so the list's costs and values are from
  right now. Click it again (Stop) to stop. Refreshed material prices are
  used in tooltips too, until your next scan.

DISENCHANTING TAGGED ITEMS

Needs the ItemTags addon. Make a tag named DE in ItemTags and tag what you
want to disenchant. Then either make a macro with this line:

/click DisenchantValueNext

or bind a key under Key Bindings > AddOns > Disenchant next tagged item.
Each press disenchants the first green, blue or purple weapon or armour in
your bags that has the tag. To use another tag, pick it under Disenchant tag
in the options. Items locked with ItemLock are skipped. If the cast fails
(moving, already casting), nothing happens to the item. In combat it can't
move on to the next item until combat ends.

OPTIONS

Esc > Options > AddOns > DisenchantValue:

- Show in item tooltips, and whether it needs a key held (Alt, Ctrl or
  Shift).
- Show the breakdown: the material lines under the value.
- Compare with: what disenchanting is weighed against. The item's sell
  price (the default, worked out with the sell options below), its vendor
  price, or nothing.
- Disenchant tab: show all: the same as the tab's Show all tick.
- Disenchant tag: the ItemTags tag the Disenchant macro and key use.
- Sell price: where prices come from (Vendor, or Now / 7d low, median or
  high), whether the vendor price is used when higher, and whether the
  auction house cut is taken off.
- Use mine after: how many disenchants of a kind before your own odds
  replace the Classic ones. The slider moves in tens; Type a number takes
  any whole number from 1 to 99999.
- Forget my disenchants: deletes everything recorded.
