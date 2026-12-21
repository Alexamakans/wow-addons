# Farming QoL: gold per hour, sell and repair, disenchant moves (design)

## Intent

Make a gold-farming session cheaper to run and easy to judge, without adding
clutter: see what the session is earning per hour, get rid of junk and repair
in one click at a vendor, and keep ItemTags to tagging only.

Three pieces of work, done in this order:

1. ItemTags gets a small public API; the disenchant button moves to
   DisenchantValue.
2. New addon SellAndRepair (uses that API for the Vendor tag).
3. LootTracker gets a gold-per-hour bar.

## Goals, non-goals, anti-goals

- Goal: one glance tells the session's gold per hour and free bag slots.
- Goal: one click at a vendor sells greys and Vendor-tagged items; repairs are
  automatic.
- Goal: ItemTags only stores and shows tags; actions on tags live in the addons
  that act.
- Non-goal: bag-full sounds, node respawn timers, guild-bank repairs, selling
  from the bank.
- Anti-goal: selling something the player wanted. ItemLock always wins, nothing
  is sold without a click unless the player opts in, and the player can see
  what a click will sell before clicking.
- Anti-goal: chat output (repo rule). Results show on the merchant window and
  the bar.

## Approaches

**Selling** (picked by the user: B, with A as an option)
- A. Sell automatically when the merchant opens. Least effort, but the
  merchant's buyback keeps only the last 12 sales: anything sold earlier is gone.
- B. A "Sell junk" button on the merchant window whose label and tooltip show
  what it will sell. One click, and no surprises. **Picked**, with an option
  to sell automatically.

**Where the disenchant button lives** (agreed): ItemTags -> DisenchantValue,
which reads tags through a new `ItemTagsAPI`. Reading `ItemTagsData` directly
was rejected: it ties DisenchantValue and SellAndRepair to ItemTags' saved
layout.

**Where the sell/repair feature lives** (agreed): a new small addon rather
than inside ItemTags (keeps ItemTags to tagging) or AuctionValue (unrelated).

**Gold per hour data** (my call): the bar keeps its own LootTracker store,
fed by the same loot hooks as the all-time and session stores. Rejected:
using the window's "This session" store with a baseline, because Reset on the
bar would then also have to clear, or confuse, the window's session view.

## 1. ItemTagsAPI and the disenchant move

### ItemTagsAPI (ItemTags)

A global table, available once ItemTags has loaded its saved data:

- `ItemTagsAPI.Tags()` -> list of `{ id, name, color }`, in the tag list's order.
- `ItemTagsAPI.ItemTag(itemID)` -> `{ id, name, color }` or nil.
- `ItemTagsAPI.FindTag(name)` -> tag with that name (case-insensitive) or nil.
- `ItemTagsAPI.OnChange(fn)` -> calls `fn()` whenever tags or tagged items change.

Returned tables are copies, so callers can't change ItemTags' data.

### Disenchant button (DisenchantValue)

`item-tags/ItemTags/Disenchant.lua` moves to DisenchantValue, unchanged in
behaviour (see `2026-12-21-itemtags-disenchant-button-design.md`), except:

- Button `DisenchantValueNext`: `/click DisenchantValueNext`. Binding under a
  DisenchantValue header, "Disenchant next tagged item". The old name has not
  shipped (only under Unreleased), so no alias. The user's own macro must be
  changed.
- Tags come from `ItemTagsAPI`. `## OptionalDeps: AuctionValue, ItemTags`.
  Without ItemTags the button does nothing and the option says it needs
  ItemTags.
- Setting `disenchantTag` moves to `DisenchantValueSettings`, the dropdown to
  DisenchantValue's options. On first load, if DisenchantValue has no
  choice yet and `ItemTagsSettings.disenchantTag` exists, take it over.
- ItemTags loses `Disenchant.lua`, `Bindings.xml` (if nothing else is in it),
  the option and the README section; DisenchantValue's README gains it.
- The Unreleased changelog entry is rewritten as a DisenchantValue entry.

## 2. SellAndRepair (new addon)

`sell-and-repair/SellAndRepair/`, `## OptionalDeps: ItemTags, ItemLock`.

### What counts as junk

A bag item (bags 0 to 4) is sold when all of these hold:
- it is grey (quality 0), or it has the sell tag (via `ItemTagsAPI`);
- it has a vendor sell price above 0, and is not locked by the client;
- it is not locked with ItemLock (read `ItemLockItems` like the disenchant
  button does).

The sell tag: the tag named "Vendor" (case-insensitive), or the one picked in
the options ("None" sells greys only). Without ItemTags, greys only.

### Selling

- A **Sell junk** button on `MerchantFrame` (exact spot is the builder's
  call: near the repair buttons, not covering Blizzard's). Its label shows
  the count and total, "Sell junk (14): 3g 20s", disabled when there is
  nothing. Its tooltip lists each item with count and value, most valuable
  first.
- Click: sells the items one at a time with `C_Container.UseContainerItem`,
  a short gap between each (builder's call, about 0.2 s), and stops if the
  merchant closes or an item in the list moved or changed.
- Option **Sell automatically** (off by default): the same thing happens when
  the merchant opens.
- Result line under the button: "Sold 14 items for 3g 20s". No chat.

### Repairing

- When the merchant opens and `CanMerchantRepair()` and the cost from
  `GetRepairAllCost()` is above 0 and affordable, `RepairAllItems()` (own
  money, never the guild's). The result line adds "Repaired for 1g 5s", or
  says when you couldn't afford it.
- Option **Repair automatically** (on by default).

### Options

Esc > Options > AddOns > SellAndRepair: Sell automatically, Repair
automatically, Sell tag (dropdown of every tag, plus None; hidden or disabled
without ItemTags).

## 3. LootTracker gold-per-hour bar

- A small one-line window made with `ns.NewWindow`, draggable, remembering
  where it was put:
  `Gold/hour 12g 30s   Session 25g 10s   42m   Bags 12 free   [Pause] [Reset]`
- Session value = money you took plus items **you got** (not others' drops in a
  group), priced with `ns.Value` (the same prices the window uses), leaving
  out what the window's Filter hides.
- The bar's own store (same shape as the session store), fed from the loot
  hooks in `Loot.lua` while not paused. Reset empties it and the clock.
- The clock counts only time logged in and not paused, starting at the first
  loot after a reset (standing in town before farming doesn't lower the
  rate). Pause stops the clock and the counting; the Pause button reads
  Resume while paused.
- Kept across `/reload` and logout in `LootTrackerDB` (store plus seconds
  counted so far), so a reload mid-farm doesn't reset it.
- Bags: free slots in bags 0 to 4 that take anything (bag family 0). Turns
  orange at 5 or fewer, red at 0.
- Shown or hidden by an option and `/lt bar` (hidden by default, so updating
  doesn't put a new bar on everyone's screen). Value and rate refresh on each
  loot and every few seconds for the clock.

## Constraints

- Forever only; APIs from Forever's UI source (`forever` branch, 1.60.1.71542):
  `GetRepairAllCost`, `CanMerchantRepair`, `RepairAllItems` (Blizzard's
  merchant frame calls them), `C_Container.UseContainerItem` (documented, no
  restriction listed). `C_MerchantFrame.SellAllJunkItems` exists but would
  not include tagged items; not used.
- No libraries; shared helpers from `shared/Common.lua`; windows with
  `ns.NewWindow`.

## Left to the builder

File layout inside each addon; button placement on the merchant frame; the
gap between sales; option wording; which pure logic gets tests (junk picking,
the bar's rate and clock maths, the settings takeover are good candidates).

## Needs checking in game

- An addon selling with `UseContainerItem` from a button click and from
  `MERCHANT_SHOW`, and `RepairAllItems` from `MERCHANT_SHOW`, not blocked.
- Which merchant frame Forever loads (Vanilla or Mainline layout) for button
  placement.
- `/click DisenchantValueNext` and its binding still work after the move.
- The bar's numbers against a real farming session.
