# Shared prices and short setting labels

Two clean-ups that come before the DisenchantValue addon, which gets its own design
later and is built on top of these:

1. One way to price items, `ns.Price` in `shared/Common.lua`, used by every addon that
   values items, with the same options in each addon.
2. Setting labels short enough for the options page, enforced by a test.

## 1. Shared prices

### Today

| Addon | Prices | Settings |
|---|---|---|
| AuctionTooltip | "AH value" line | none (7-day median, else current median) |
| LootTracker | looted items (selling) | `priceSource` (vendor/ahMed/ahLow/ahWeek), `vendorWhenHigher`; cut only taken with vendorWhenHigher |
| CraftPlanner | reagents (buying) | `source` (6 AH prices; cheaper of vendor and AH via `AuctionValueAPI.UnitCost`) |
| | crafted item (selling) | `outputSource` (6 AH prices; cut taken in `Plan.lua`, no vendor) |
| ProfessionPlan | reagents (buying) | `reagentSource` (listings + 6 AH prices) |
| | crafted item (selling) | `saleSource` (6 AH prices) + `sellCrafted` (best/ah/vendor/none; cut taken in `Cost.lua`) |

### Choices

One list, the labels matching AuctionTooltip's "AH now" / "AH 7d" lines:

| Value | Label | Sell | Buy |
|---|---|---|---|
| `vendor` | Vendor | yes | no |
| `listings` | Listings | no | yes |
| `curLow` | Now low | yes | yes |
| `curMed` | Now median | yes | yes |
| `curHigh` | Now high | yes | yes |
| `weekLow` | 7d low | yes | yes |
| `weekMed` | 7d median | yes | yes |
| `weekHigh` | 7d high | yes | yes |

`ns.Price.SELL_SOURCES` and `ns.Price.BUY_SOURCES` are the two `{ value, label }` lists.

### Settings

Every addon that sells has the same three settings, saved per addon (never shared):

| Key | Label | Type |
|---|---|---|
| `sellSource` | Sell price | one of SELL_SOURCES |
| `vendorWhenHigher` | Use vendor when higher | boolean, default true |
| `ahCut` | Take off the AH cut | boolean, default true |

Every addon that buys has `buySource`, label "Buy price".

Each addon keeps its current default source, so a new install behaves as it does today:
AuctionTooltip `weekMed`, LootTracker `curMed`, CraftPlanner sell `curLow` / buy `curHigh`,
ProfessionPlan sell `curLow` / buy `listings`. Exception: AuctionTooltip gains the cut and the
vendor check, both on by default, as the user asked for the same options everywhere.

`ns.Price.SellOptions(o, onChange)` and `ns.Price.BuyOptions(o, onChange)` add the
controls (with tooltips) to an options page, in that order. Each addon calls them where its
price settings go. `onChange` is passed through to each control unchanged, like every
other control's: called with no arguments after the setting changes. Each addon passes the
refresh it already uses for its price settings today (none for AuctionTooltip, whose
tooltip is rebuilt every time it shows).

Listings needs AuctionValue's "Keep price ladders" (on by default). With it off, there is
no ladder and Listings prices everything at now high (or the vendor price when cheaper),
as ProfessionPlan does today. The Buy price tooltip says so.

### Rules

**Missing price.** A 7-day price falls back to the same price now (7d median to now median).
A price now has no fallback. "none listed" counts as missing.

**Selling**, `ns.Price.Sell(item, settings, vendor)` returns copper and `"vendor"` or `"ah"`, or nil:

1. `sellSource == "vendor"`: the vendor price.
2. Otherwise the AH price (with the fallback above). With `ahCut`, times 0.95, rounded down.
3. No AH price: the vendor price.
4. With `vendorWhenHigher`, the vendor price when it is higher than the result of step 2.

`vendor` is optional: the caller's vendor sell price (ProfessionPlan's generated `recipe.v`,
LootTracker's cached price). Without it, `select(11, C_Item.GetItemInfo(id))`, as
SellPriceEach and LootTracker already use, remembered for the session.

The logic sits in a pure `ns.Price.PickSell(source, vendorWhenHigher, ahCut, vendor, ah)`
(ah = field -> copper or nil), tested in `shared/tests/run.lua`.

**Buying**, `ns.Price.Buy(item, source, n)` returns copper per unit or nil:

- An AH source: the cheaper of the vendor buy price (`AuctionValueAPI.VendorBuy`) and the AH
  price (with the fallback). This is what `AuctionValueAPI.UnitCost` does today, plus the fallback.
- `listings`: ProfessionPlan's `Prices.ListingUnit` and `LISTING_REST = "curHigh"`, moved to
  shared: buy `n` from the latest scan's listings, the units beyond them at now high, a
  cheaper vendor price wins.

Pure part: `ns.Price.PickBuy` and `ns.Price.ListingUnit`, tested.

Everything returns nil without AuctionValue (`AuctionValueAPI` missing), except Sell, which
can still return the vendor price. `item` is what `AuctionValueAPI.Price` takes (an item ID or
an item key).

### Per addon

**AuctionTooltip.** The "AH value" line becomes **"Value"**, priced by `Sell`. When the vendor
price won, the amount gets a grey "(vendor)". The ×count stack form stays. The "AH now" and
"AH 7d" lines stay as they are. Options: the sell controls below "Show prices".

**LootTracker.** Its `Price.lua` goes; it uses the shared one, passing its stored vendor
price. Migration: `priceSource` vendor/ahMed/ahLow/ahWeek becomes `sellSource`
vendor/curMed/curLow/weekMed. `ahCut` is set to the old `vendorWhenHigher` value, which keeps
values unchanged for existing users: the cut was only ever taken with that option. The
window's price menu lists `SELL_SOURCES` and the two checkboxes.

**CraftPlanner.** `source` becomes `buySource`, `outputSource` becomes `sellSource`
(values unchanged). The crafted item is priced by `Sell`, so the 0.95 in `Plan.lua` goes. It
now also gets the vendor check: a crafted item that sells for more at a vendor is valued at that.
Reagents are priced by `Buy`. CraftPlanner gains "Listings" as a buy choice; it passes the
amount needed as `n`.

**ProfessionPlan.** `reagentSource` becomes `buySource`, `saleSource` becomes `sellSource`.
`sellCrafted` is replaced:

| old `sellCrafted` | new |
|---|---|
| best | `vendorWhenHigher` = true, `countSales` = true |
| ah | `vendorWhenHigher` = false, `countSales` = true |
| vendor | `sellSource` = vendor, `countSales` = true |
| none | `countSales` = false (sell settings from `saleSource`, vendor check on) |

`countSales` is a checkbox, "Routes: count sales", default true: routes take what crafted
items fetch off their cost. Make money always counts sales. `Cost.lua` prices a crafted item
with `Sell` (`recipe.v` as the vendor price); its own cut and best/ah/vendor branches go.
Recipe items keep their own rule (vendor price, else now low): that is about where a
recipe can be bought, not a price choice.

**SellPriceEach.** Unchanged: it shows the vendor price by design.

**AuctionValue.** Unchanged. `UnitCost` stays for other callers.

### Migration

`ns.MergeSettings` drops every saved key not in `ns.DEFAULTS`, and it runs before any
`ns.OnLoaded` callback, so a migration can't run there. `shared/Common.lua` gains a hook: an
addon may set `ns.MigrateSettings = function(saved) ... end`, and the ADDON_LOADED handler
calls it with the raw saved table (when there is one) before merging. The migration writes
the new keys from the old ones; the merge then drops the old keys and fills defaults. A
value it doesn't recognise is left out, so it gets the default. Tests cover each addon's
migration table and that the hook runs before the merge.

## 2. Setting labels

The game gives a setting label 195 px (measured in game: AuctionValue's 47-character label
is cut at 195 px with `FontString:IsTruncated`). Labels are limited to **26 characters**,
which fits 195 px with room for wide letters.

`shared/tests/run.lua` records every label passed to `Options:Checkbox`, `Slider`,
`Dropdown`, `ColorSwatch` and `Button` while each addon loads, and fails on any over 26.
Headers are left out: they span the page. What a shorter label leaves out goes into its tooltip.

| Addon | Now | New |
|---|---|---|
| AuctionValue | Scan automatically when the auction house opens | Scan when the AH opens |
| ProfessionPlan | Make money: include recipes above my skill | Make money: above my skill |
| TrackedQuestMap | Only show tracked quests on the world map | Only tracked quests on map |
| CraftPlanner | Show reagent prices and the craft tree | Show prices and craft tree |
| MailStash | Show the panel with the Send Mail tab | Show panel with Send Mail |
| FlightETA | Show flight masters on the world map | Flight masters on the map |
| EnemyCursor | Change the cursor over enemy players | Cursor over enemy players |
| AuctionTooltip | Show auction values in item tooltips | Show in item tooltips |
| ProfessionPlan | Routes: warn when selling more than | Routes: flood warning |
| ProfessionPlan | Routes: fewer crafts, exact amount | Routes: type fewer crafts |
| EnemyCursor | Every unit, not just enemy players | Any unit, not just enemies |
| Fishing | Put on lures with the fishing key | Lures with the fishing key |
| EnchantConfirm | Skip the replace-enchant question | Skip the replace question |
| FlightETA | Show undiscovered flight masters | Show undiscovered masters |
| EmoteWheel | A quick tap keeps the wheel open | Quick tap keeps it open |
| CraftPlanner | Show (+x) on profession reagents | Show (+x) on reagents |
| ZoneInfo | Show zone info on the world map | Zone info on the map |
| ProfessionPlan | Make money: only recipes I know | Make money: known only |
| MailStash | Fill in the default destination | Auto-fill destination |
| ProfessionPlan | Routes: crafted items are sold | (replaced by Routes: count sales) |
| FlightETA | Show a countdown bar in flight | Countdown bar in flight |
| EnemyCursor | No flicker (game-drawn cursor) | No flicker (game cursor) |
| TrainerPlan | Show what's next in the panel | Show what's next in panel |
| Gathering | Switch tracking automatically | Auto-switch tracking |
| MailStash | Send the next mail by itself | Send next mail by itself |
| LootTracker | Use vendor price when higher | (replaced by the shared controls) |
| GlobalInventory | Show counts in item tooltips | Counts in item tooltips |
| CraftPlanner | Show (+x) in the recipe list | Show (+x) in recipe list |
| CraftPlanner | Show the craft queue tracker | Show craft queue tracker |
| ProfessionPlan | Craft reagents when cheaper | Craft cheaper reagents |
| ProfessionPlan | Routes: use trainer recipes | Routes: trainer recipes |
| MouseTooltip | Show tooltips at the cursor | Tooltips at the cursor |
| GlobalInventory | Gold per character on hover | Character gold on hover |
| FlightETA | Show ETAs on the flight map | ETAs on the flight map |
| CraftPlanner | Reagent price source | (replaced by Buy price) |
| CraftPlanner, ProfessionPlan | Crafted item price source | (replaced by Sell price) |
| ProfessionPlan | Reagent price source | (replaced by Buy price) |
| LootTracker | Value items at | (replaced by Sell price) |

Labels built at run time (in loops or from variables) get caught by the test, not this
table. READMEs that quote a renamed label are updated with it.

## Out of scope

- DisenchantValue (next design).
- Dropdown choice text and window labels other than the options page.
- Changing AuctionValue's API.

## Still to check in game

- That other option rows (dropdown, slider, button) also give the label 195 px.
- The new labels fit, using the same `/run` line.
- Prices and the options pages after the change, in each addon.
