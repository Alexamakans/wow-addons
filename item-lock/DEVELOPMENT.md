# ItemLock: development

For working on ItemLock in this repository. What it does is in [`ItemLock/README.txt`](ItemLock/README.txt), which ships with the addon.

## Install

Link or copy the `ItemLock` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Still to check in game

- The search box (2026-12-16): it has focus when the window opens, typing narrows the list, and the bigger window (552x501) still fits its rows.
- Bank (2026-11-22, from UI source only): padlocks show on locked bank items, and Alt+click on a bank item locks it.
- After the bag code moved to `shared/` as `ns.BagSlots` (2026-11-22): padlocks, the tooltip line and Alt+click still work.
- Alt+click in the bags isn't used for anything else.
- Right-clicking a locked item at a vendor really doesn't sell it.
- With the shield on, hovering still shows the tooltip and left-click still picks the item up.

## Tests

```sh
cd item-lock && luajit tests/run.lua
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon. Lock items in your bags so a right-click at a vendor can't sell them by accident.

- **Alt+click** an item in your bags to lock or unlock it. A lock covers every copy of that item, on all your characters.
- Locked items show a padlock in the corner of their slot, and their tooltip says **Locked: can't be sold**.
- While a vendor window is open, right-clicking a locked item does nothing. Left-click still picks it up, so you can move it.
- `/itemlock` opens the list of locked items, where you can unlock them. The search box at the top narrows it by name (`ns.FuzzyScore`, best match first; an item whose name hasn't loaded matches as "item <id>").

**Not covered:** dragging a locked item onto the vendor window, the vendor's Sell All Junk button (grey items), and bag-replacement addons (only Blizzard's bags are protected).
