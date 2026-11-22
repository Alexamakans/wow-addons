# ItemTags: design

## Intent

Players forget what they planned to do with each item in their bags. ItemTags lets them tag
an item with a plan (Crafting, Vendor, AH, or tags they make themselves). A coloured border
around the item's bag slot shows the plan at a glance.

## Goals

- Show a coloured border on every tagged item in Blizzard's bags, all the time the bags are
  open. It shouldn't only show at a vendor or the AH.
- Tag many items quickly after a farming trip with a **paint mode**: choose a tag, then click
  items to tag them.
- Tags are user-configurable: add, rename, recolour and delete them, including the three
  defaults.

## Non-goals

- Acting on tags, e.g. auto-selling Vendor items or posting AH items.
- Bag-replacement addons (only Blizzard's bags, like ItemLock).
- Bank, mail, other windows.
- More than one tag per item.

## Anti-goals

- Clicking an item in paint mode must never pick it up, use it, equip it or sell it.
- Paint mode must not linger unnoticed. It must be obvious when it's on, and it ends by itself.
- Must not break ItemLock, which works in game today.

## Constraints

- Forever only (interface 16001). No third-party libraries. No chat output for results.
- Tags are **account-wide, by item ID**: tagging Linen Cloth tags every stack on every
  character (same model as ItemLock).

## Approaches

Two choices were made, each picked from options.

**How to tag:** (1) Ctrl+Alt+click opens a menu, (2) Ctrl+Alt+click cycles through tags,
(3) a paint mode on the bag window. **Picked: 3.** The user sorts a whole bag in one go, and
plain clicks avoid modifier clashes (Alt+click is ItemLock's, Shift+click links,
Ctrl+click is the dressing room).

**Code reuse with ItemLock:** (1) new addon, with ItemLock's bag-slot code moved into
`shared/Common.lua` and used by both; (2) new addon with its own copy of that code.
**Picked: 1.** It follows the repo rule that code shared between addons lives in `shared/`.
ItemLock needs a recheck in game afterwards. Building ItemTags into ItemLock was dropped,
because locking and planning are separate jobs.

## Design

### Addon

`item-tags/ItemTags/`, SavedVariables `ItemTagsSettings` (via `ns.OnLoaded`) and
`ItemTagsData` (account-wide by default, like ItemLock's).

### Data

```lua
ItemTagsData = {
  tags = {               -- display order
    { id = 1, name = "Crafting", color = "FFFFD100" },
    { id = 2, name = "Vendor",   color = "FFFF2020" },
    { id = 3, name = "AH",       color = "FF20FF20" },
  },
  nextID = 4,            -- tag IDs are never reused
  items = { [itemID] = tagID },
}
```

- Colours are `AARRGGBB` strings, read with `ns.ParseColor`.
- Defaults are created only when `ItemTagsData` doesn't exist. After that, a deleted default
  stays deleted.
- Deleting a tag removes every `items` entry pointing to it.
- An item whose tag ID no longer exists is treated as untagged (and pruned on load).
- The data module is pure logic: get/set/clear an item's tag, add/rename/recolour/delete a tag,
  list tags, change listeners. It's covered by `tests/run.lua`.

### Shared bag-slot helper (moved from ItemLock)

Move from `item-lock/ItemLock/Bags.lua` into `shared/Common.lua`:

- `ns.BagSlots.ItemID(button)`: the item ID in a Blizzard bag button.
- `ns.BagSlots.OnUpdate(fn)`: `fn(button)` runs for every shown bag item button whenever
  Blizzard redraws a bag frame (hook on `UpdateItems` of each frame from
  `ContainerFrameUtil_EnumerateContainerFrames()`, re-scanned for frames not seen before).
- `ns.BagSlots.Refresh()`: run every registered `fn` over every shown bag button now. Also
  runs on `ContainerFrame.OpenBag`, `ContainerFrame.OpenAllBags` and `BAG_UPDATE_DELAYED`.

ItemLock is changed to use it. Its padlock, shield, Alt+click and tooltip behaviour stays the
same. List the helper in `shared/README.md` and run `scripts/sync-shared.sh`.

### Borders

- A 2 px border inside the slot's edges, made of four solid textures
  (`SetColorTexture`) on the item button, layer `OVERLAY`, under ItemLock's padlock.
- Shown in the tag's colour, hidden when the item is untagged or the slot is empty.
- Updated through `ns.BagSlots.OnUpdate`, and on any tag/data change.

### Tooltip

The item tooltip gets a line with the tag's name in the tag's colour, e.g. `Tag: Vendor`,
through `TooltipDataProcessor.AddTooltipPostCall` + `ns.TooltipItemLink` (both proven by
ItemLock).

### The tag dropdown

- A `DropdownButton` with `WowStyle1DropdownTemplate` (proven in Notes and ProfessionPlan),
  anchored just above the top edge of the backpack's bag frame
  (`ContainerFrameUtil_GetShownFrameForID(0)`: the combined bag or the separate backpack).
  Shown only while that frame is shown.
- The button reads `Tag items` when not painting and the tag's name (in its colour) when
  painting.
- Menu, top to bottom:
  - `Not tagging` (radio). This ends paint mode.
  - One radio per tag, its name in its colour.
  - `Remove tag` (radio). Paints "no tag".
  - Divider (`root:CreateDivider()`, proven in MailStash).
  - `Configure tags…` (button). Opens the configure window.
- Picking a tag or `Remove tag` starts paint mode with that brush.

### Paint mode

- While painting, every shown bag slot gets a cover: an invisible `Button` on top of the item
  button that catches left and right clicks (`RegisterForClicks("AnyUp")`, no pass-through) and
  passes mouse motion through (`SetPropagateMouseMotion(true)`) so tooltips still show. This is
  ItemLock's shield, catching both buttons.
- Clicking a covered slot with a tag brush: tags the item. If the item already has that tag,
  the click removes it (toggle). With the `Remove tag` brush: removes the item's tag.
  Empty slots do nothing.
- While painting, the bag frame gets a thin edge in the brush colour.
- Paint mode ends on: choosing `Not tagging`, the backpack frame hiding (bags closed), or
  `PLAYER_REGEN_DISABLED` (entering combat). Covers are created only out of combat; hiding
  them works at any time.
- Opening a vendor does **not** end it: painting at a vendor is a natural time to decide what
  to sell. (Builder's call, changed from an earlier sketch.)

### Configure window

Opened from the dropdown, from `/itemtags`, and from the options page (Esc → Options →
AddOns → ItemTags, via `ns.Options`). Built like the existing windows
(`vendor-finder/VendorFinder/Window.lua`).

- One row per tag: colour swatch, name edit box, item count ("12 items"), delete button.
  - Swatch: opens `ColorPickerFrame:SetupColorPickerAndShow(info)` with `swatchFunc` and
    `cancelFunc` (no opacity). Borders update live while dragging; Cancel restores.
    Blizzard's settings colour swatch calls the same function, and those swatches work in
    game (PartyPlates, RangeTint, ZoneInfo).
  - Name: saved on Enter or focus loss. An empty name restores the old one. Duplicate names
    are allowed.
  - Delete: if the tag is on items, a confirmation (`StaticPopup`) says how many items lose
    it. A tag with no items is deleted at once.
- `Add tag` button at the bottom: adds `New tag` with the next colour from a small built-in
  palette, and focuses its name box.
- If the paint brush's tag is deleted, paint mode ends.

## Left to the builder

- Exact sizes, positions and fonts of the dropdown and window.
- The palette for new tags.
- Whether the configure window scrolls (it should once rows don't fit).
- Module/file split inside the addon.
- Install: symlink into the Forever AddOns folder; CHANGELOG `## Unreleased` entry;
  `DEVELOPMENT.md` and `README.txt` per AGENTS.md.

## To check in game

- The covers block both clicks, and tooltips still show while painting.
- The dropdown sits correctly above both the combined bag and the separate backpack.
- The colour picker opens and updates borders live from an addon window.
- ItemLock still works after moving its bag code into `shared/` (padlock, tooltip, Alt+click,
  vendor shield).
