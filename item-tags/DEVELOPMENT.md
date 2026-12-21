# ItemTags: development

For working on ItemTags in this repository. What it does is in [`ItemTags/README.txt`](ItemTags/README.txt), which ships with the addon. Design: `docs/superpowers/specs/2026-11-22-item-tags-design.md`.

## Install

Symlinked into `_forever_/Interface/AddOns/ItemTags`; restart the client after adding new files.

## Still to check in game

- Disenchant button (2026-12-21, from UI source only): `/click ItemTagsDisenchant` in a macro and the "Disenchant next tagged item" binding both disenchant the first tagged item; it moves to the next after each disenchant; a failed cast (moving, mid-cast) leaves the item alone (not equipped, not sold at a vendor); ItemLock'd items are skipped; the binding shows under Key Bindings > AddOns with its label; the Disenchant tag dropdown lists every tag.
- Blocked right-click fixed (2026-11-23): right-clicking an item in bags 1-4 after opening all bags (B, a vendor, the bank) no longer says ItemTags was blocked. Cause, from `Logs/taint.log`: ItemTags' `HookScript("OnShow")` on the bag frames tainted Blizzard's open-all-bags code, so the bags opened after the backpack stored tainted `bagID`s and `UseContainerItem` was blocked. Also check: the tag button still appears on both bag layouts, and closing the bags (combined or separate) stops tagging.
- The tinted quest border: colours read clearly (desaturating the gold texture may darken them, blue especially), it lines up on bag and bank slots, and a tagged quest item still looks fine.
- Bank (2026-11-22, from UI source only): borders show on bank slots, follow tag changes and switching bank tabs; with the bags open, tagging works on bank slots and doesn't pick items up.
- While tagging, the covers catch both left and right clicks (nothing is picked up, used or sold) and hovering still shows the tooltip.
- The tag button's slot frame (`Interface\Buttons\UI-Quickslot2` at 1.65x the 22 px icon) lines up with the sort button.
- The tag button sits left of the sort button on both the combined bag and the separate backpack, the narrowed search box doesn't overlap it, and it moves when switching between them. The icon (`Interface\Icons\INV_Misc_Note_01`) shows. Its tooltip shows and the menu opens on click.
- The colour picker opens from the configure window, borders follow it live, and Cancel restores the old colour.
- Tagging stops on closing the bags, on entering combat, and on Esc. Esc while tagging leaves the bags open and doesn't open the game menu; other keys (movement) still work while tagging.
- While tagging, the label (colour square + tag name, or "Clear tag") follows the cursor smoothly, sits just below-right of it, and disappears when tagging stops.
- Deleting a tag always asks first; the dialog names how many items lose it.
- At a vendor with ItemLock on, tagging a locked item works and doesn't sell it; padlock and border show together.
- Renaming: type a new name, then click another row's Delete or Add tag without pressing Enter first. The typed name goes to the tag you were editing.
- The `|c` colour codes in the menu show each tag in its colour.

## Tests

```sh
cd item-tags && luajit tests/run.lua
```

The disenchant target (which tag, which slot, waiting out combat) and the tag store (defaults, paint toggling, deleting, pruning, IDs never reused, renaming), the slot border, and paint mode's covers and how it ends.

## Detailed behaviour

- Data: `ItemTagsData = { tags = { {id, name, color = "AARRGGBB"}, ... }, nextID, items = { [itemID] = tagID } }`, account-wide. The defaults (Crafting `FFFFD100`, Vendor `FFFF2020`, AH `FF20FF20`) are made only when `ItemTagsData` doesn't exist, so deleted ones stay deleted. Tag IDs are never reused. On load, items pointing at a missing tag are dropped.
- Borders: Blizzard's quest item border (`Interface\ContainerFrame\UI-Icon-QuestBorder`), placed as on bag slots (from the top, 1 px past the bottom), `SetDesaturated(true)` and tinted with `SetVertexColor` in the tag's colour. `OVERLAY` sublevel 3: above the real quest border (2), under ItemLock's padlock (7). Drawn through the shared `ns.BagSlots`. Four flat 2 px edges were the first version.
- Paint mode (`Paint.lua`): the brush is a tag ID or `Tags.REMOVE` (0). Each bag button gets a cover `Button` at frame level +10 (above ItemLock's shield), `RegisterForClicks("AnyUp")`, `SetPropagateMouseMotion(true)`. Covers are made only out of combat; painting can't start in combat and ends on `PLAYER_REGEN_DISABLED`, on the backpack frame hiding, on Esc, and when the brush's tag is deleted. Esc: a keyboard frame shown only while painting, `SetPropagateKeyboardInput(true)` except for the Esc it handles (KillOnSight's pattern); hidden a frame after stopping so that Esc is still held back.  Cursor label: a TOOLTIP-strata `BackdropTemplate` frame moved to `GetCursorPosition() / UIParent:GetEffectiveScale()` every frame. A `SetCursor("Interface\Cursor\Cast")` cursor, re-set after the item buttons' `OnUpdate`/`UpdateTooltip`, was tried first: in game it flickered slightly (2026-11-22), and a cursor image can't show which tag is active. Painting at a vendor is allowed.
- Tag button: a template-less `DropdownButton` (24 px icon, a strip in the brush colour) parented to `ContainerFrameUtil_GetShownFrameForID(0)`, anchored left of `BagItemAutoSortButton`. A `hooksecurefunc(frame, "UpdateSearchBox", ...)` hook narrows `BagItemSearchBox` by 28 px after Blizzard sets its width. Placed on the frame's OnShow, the bag-open callbacks and `BAG_UPDATE_DELAYED`. A dropdown above the bag (the first version) was hidden under stacked bags and stuck out of the frame. The frame edge while painting is `ns.PlateKit.Border(bagFrame, 2)`.
- Configure window: rename on Enter or focus loss (blank names are refused), colour through `ColorPickerFrame:SetupColorPickerAndShow`, delete always asks via `StaticPopup`, with the number of items that lose it.
- Disenchant button (`Disenchant.lua`, design `docs/superpowers/specs/2026-12-21-itemtags-disenchant-button-design.md`): a `SecureActionButtonTemplate` button `ItemTagsDisenchant`, `type=spell`, `spell=13262`, `target-bag`/`target-slot`. Blizzard's `OnActionButtonClick` uses the slot only when `SpellCanTargetItem()` after the cast. `useOnKeyDown=false` because `/click` sends an up click. No target clears `type`. Target: bags 0 to 4 in slot order, tag from `disenchantTag` (0 = a tag named "DE" in any case, also when the chosen tag was deleted; -1 = none), skipping `ItemLockItems[itemID]`, client-locked items, and anything but quality 2 to 4 weapons (class 2) and armour (class 4). Retargeted out of combat on tag changes, the option, `BAG_UPDATE_DELAYED`, `ITEM_LOCK_CHANGED` and `PLAYER_REGEN_ENABLED`. Locking an item in ItemLock retargets only at the next bag change. Binding `CLICK ItemTagsDisenchant:LeftButton` in `Bindings.xml`.
