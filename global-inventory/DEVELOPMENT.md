# GlobalInventory: development

For working on GlobalInventory in this repository. What it does is in [`GlobalInventory/README.txt`](GlobalInventory/README.txt), which ships with the addon.

## GlobalInventoryAPI

A global table for other addons.

- `Owned(itemID, opts)` returns how many copies the current group owns, in bags, bank and mail across your characters. Equipped items are never counted. With `opts.excludeOwnBags = true` this character's bags are left out.
- `Holdings(itemID)` returns `{ {guid, name, bags, bank, mail}, ... }`, one entry per character in the current group that holds the item (missing locations are 0, equipped items are left out, characters with none are omitted).
- `Characters()` returns `{ {guid, name}, ... }` for every character in the current group, sorted by name.
- `OnChange(fn)` calls `fn()` whenever the stored inventory changes.
- `OnForget(fn)` calls `fn(guid)` after a character is forgotten in the options.

## Install

Link or copy the `GlobalInventory` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua          # from global-inventory/
luajit shared/tests/run.lua   # from the repository root
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that shows what all your characters own: in item tooltips and in a search window.

### What it tracks

- Bags 0–4, the reagent bag and the keyring. They are read whenever they change.
- The bank (character bank tabs). It can only be read while the bank is open, so it is as old as your last visit.
- Mail. It is read when the mailbox is open. Mail you send to your own characters is credited to them immediately. Returned mail is credited back to the sender. Auction house purchases (buyouts and commodities) are credited to this character's mail as soon as the purchase succeeds; bids count only once won, when the mailbox is next opened. Only the mails the mailbox shows (about 50) are read. Attachments in mail beyond that are not counted until the inbox shrinks.
- Equipped items and gold.

Characters are grouped by realm ID (taken from the character GUID) plus faction. You only see characters in your own group. Nothing from another realm or faction is shown, and mail sent to those characters is ignored. Guild banks are not tracked.

### Tooltips

Item tooltips get a line with the count for each character, with the location breakdown. Bank and mail entries older than a day show their age, like "(3d)". Turn this off with the **Counts in item tooltips** option. With **Show counts** set to a key (Alt, Ctrl or Shift), the counts only show while that key is held; tooltips of items you own get a "Hold Alt for details" line instead. Pressing the key updates the tooltip you are hovering and one opened by clicking an item link in chat. If AuctionTooltip uses the same key, the line appears once.

### Professions

The "(+x)" counts in the profession window (reagent rows and the recipe list) now come from the **CraftPlanner** addon, which reads this addon's stock through `GlobalInventoryAPI`.

### Search window

- The search box has focus when the window opens.
- Fuzzy search. Exact matches rank highest, then prefix, word-start, substring and subsequence matches.
- Click an item to expand per-character rows.
- A footer shows the group's total gold. Hover it to see each character's gold.
- **Alts' soulbound items** (bottom right, off by default): other characters' soulbound items are left out of the list unless this is ticked. Yours are always listed, and account-bound items count as tradeable. Items in a character's bags or bank count as soulbound once that character has logged in (or visited the bank) with this version. Worn items always count as soulbound, except account-bound ones. Tooltips and `GlobalInventoryAPI` still count everything.
- Shift-click an item to link it, ctrl-click to preview it.
- Esc closes it.

Gold in the bags (`BagGold.lua`): every Blizzard bag frame with a `MoneyFrame` (`ns.BagSlots.Frames()`: the combined bags and `ContainerFrame1`) gets `HookScript` OnEnter/OnLeave on its Gold/Silver/Copper buttons that show every character's gold and the total (setting `bagGoldTooltip`). No label in the bag itself: the money box is only as wide as the coins, so an "All:" label overlapped them (seen in game 2026-12-06). Totals cover the trade group (`ns.group`, realm + faction), A to Z, with this character's gold read live from `GetMoney()` (`ns.GroupGold`). The search window's footer uses the same numbers.

There is a draggable minimap button (`ns.MinimapButton` in `shared/Common.lua`), and a key binding under Key Bindings → AddOns.

## Untested in game

- Gold in the bags: that the combined bags and the backpack's `MoneyFrame` (from `Blizzard_UIPanels_Game/Mainline/ContainerFrame.xml`) exist on Forever with `GoldButton`/`SilverButton`/`CopperButton` (the tooltip showed in game 2026-12-06, combined bags), and that hooking the coin buttons doesn't stop clicking them from picking up money.
