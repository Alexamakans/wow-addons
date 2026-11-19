# ItemLock

A World of Warcraft: Forever addon (interface 16001). Lock items in your bags so a right-click at a vendor can't sell them by accident.

- **Alt+click** an item in your bags to lock or unlock it. A lock covers every copy of that item, on all your characters.
- Locked items show a padlock in the corner of their slot, and their tooltip says **Locked: can't be sold**.
- While a vendor window is open, right-clicking a locked item does nothing. Left-click still picks it up, so you can move it.
- `/itemlock` opens the list of locked items, where you can unlock them.

**Not covered:** dragging a locked item onto the vendor window, the vendor's Sell All Junk button (grey items), and bag-replacement addons (only Blizzard's bags are protected).

## Install

Link or copy the `ItemLock` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **ItemLock**, or `/itemlock options`: turn the protection on or off, and open the locked items list.

## Commands

| Command | Effect |
|---|---|
| `/itemlock` | Show or hide the locked items window |
| `/itemlock options` | Open the options window |

## Still to check in game

- Alt+click in the bags isn't used for anything else.
- Right-clicking a locked item at a vendor really doesn't sell it.
- With the shield on, hovering still shows the tooltip and left-click still picks the item up.
- The padlock icon (`Interface\PetBattles\PetBattle-LockIcon`) shows.
