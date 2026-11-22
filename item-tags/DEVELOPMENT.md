# ItemTags: development

For working on ItemTags in this repository. What it does is in [`ItemTags/README.txt`](ItemTags/README.txt), which ships with the addon. Design: `docs/superpowers/specs/2026-11-22-item-tags-design.md`.

## Install

Symlinked into `_forever_/Interface/AddOns/ItemTags`; restart the client after adding new files.

## Still to check in game

- While tagging, the covers catch both left and right clicks (nothing is picked up, used or sold) and hovering still shows the tooltip.
- The dropdown sits above the combined bag and above the separate backpack, and moves when switching between them. With separate bags, it stays on the backpack's frame.
- The colour picker opens from the configure window, borders follow it live, and Cancel restores the old colour.
- Tagging stops on closing the bags and on entering combat.
- At a vendor with ItemLock on, tagging a locked item works and doesn't sell it; padlock and border show together.
- The `|c` colour code in the dropdown's text shows the tag in its colour.

## Tests

```sh
cd item-tags && luajit tests/run.lua
```

The tag store (defaults, paint toggling, deleting, pruning, IDs never reused, renaming), the slot border, and paint mode's covers and how it ends.

## Detailed behaviour

- Data: `ItemTagsData = { tags = { {id, name, color = "AARRGGBB"}, ... }, nextID, items = { [itemID] = tagID } }`, account-wide. The defaults (Crafting `FFFFD100`, Vendor `FFFF2020`, AH `FF20FF20`) are made only when `ItemTagsData` doesn't exist, so deleted ones stay deleted. Tag IDs are never reused. On load, items pointing at a missing tag are dropped.
- Borders: four 2 px textures inside each bag button (`OVERLAY` sublevel 6, under ItemLock's padlock), drawn through the shared `ns.BagSlots`.
- Paint mode (`Paint.lua`): the brush is a tag ID or `Tags.REMOVE` (0). Each bag button gets a cover `Button` at frame level +10 (above ItemLock's shield), `RegisterForClicks("AnyUp")`, `SetPropagateMouseMotion(true)`. Covers are made only out of combat; painting can't start in combat and ends on `PLAYER_REGEN_DISABLED`, on the backpack frame hiding, and when the brush's tag is deleted. Painting at a vendor is allowed.
- Dropdown: `WowStyle1DropdownTemplate` parented to `ContainerFrameUtil_GetShownFrameForID(0)`, placed on that frame's OnShow, the bag-open callbacks and `BAG_UPDATE_DELAYED`. The frame edge while painting is `ns.PlateKit.Border(bagFrame, 2)`.
- Configure window: rename on Enter or focus loss (blank names are refused), colour through `ColorPickerFrame:SetupColorPickerAndShow`, delete asks via `StaticPopup` when the tag is on items.
