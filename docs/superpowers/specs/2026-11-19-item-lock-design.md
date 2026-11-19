# ItemLock design (2026-11-19)

## Intent

Mark items in the bags as locked so a vendor right-click can't sell them by accident. Blocking the click is enough (user's call).

## Approaches

- **Click shield (picked).** While a merchant is open, an invisible frame over each locked bag slot swallows right-clicks. Simple, prevents the sale outright.
- Buy back after the sale (`BuybackItem`). Catches drags and junk-sellers too, but the item leaves the bags; not needed.
- Cancel the sale in a hook. Impossible: the bag button's click is protected and addons can only post-hook it.

## Design

- **Lock/unlock:** Alt+left-click a bag item. Locks are by item ID, account-wide (`ItemLockSettings`).
- **Visual:** padlock icon in the corner of locked slots; tooltip line "Locked: can't be sold".
- **Shield:** only while `MerchantFrame` is shown. Swallows right-clicks; left-click (moving the item) and hover tooltips still work.
- **Window:** `/itemlock` opens a list of locked items (names via `ns.ItemName`) with unlock buttons, built like other windows in the repo.

## Non-goals

Dragging items onto the merchant, the Sell All Junk button, bag-replacement addons.

## Facts (Forever UI source)

Blizzard_UIPanels_Game loads the Mainline `ContainerFrame.lua` (`[Family]`) plus `Camelot/ContainerFrame.lua` on Forever; both separate and combined bags use `ContainerFrameItemButtonMixin`. Mainline `MerchantFrame` loads (has Sell All Junk).

## Left to the builder / verify in game

How the shield passes left-clicks and hover through (e.g. `SetPropagateMouseClicks`/`SetPropagateMouseMotion`, or `SetMouseClickEnabled`); that Alt+left-click in bags is unused on Forever; that the shield actually stops the sale.
