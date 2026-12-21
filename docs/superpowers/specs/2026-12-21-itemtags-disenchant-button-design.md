# ItemTags: Disenchant next tagged item (design)

## Intent

Tag items you mean to disenchant, then press one macro or key over and over to
disenchant them one by one, without hunting through bags. Disenchanting only
for now; a general "spell X on first item with tag Y" may come later, so keep
the target-finding code tag- and spell-agnostic where it costs nothing.

## Goals / non-goals

- Goal: `/click ItemTagsDisenchant` in a macro, or a key binding, disenchants
  the first bag item carrying the disenchant tag.
- Goal: never harm an item when the cast fails (moving, casting, at a vendor):
  no equipping (binds it), no selling.
- Non-goal: other spells or tags, an on-screen button, bank items.

## Approaches

- **A. Hidden secure button + macro/binding (picked).** One button, the tag
  chosen in options.
- B. On-screen button by the bag tag button: clutter, still wants a key.
- C. One button per tag, spell in the user's macro: awkward names for tags
  with spaces, and loses the safe targeting below.

## Design

- `ItemTagsDisenchant`: a `SecureActionButtonTemplate` button, `type=spell`,
  `spell=13262` (Disenchant), plus `target-bag`/`target-slot` of the target
  item. Forever's `SecureTemplates.lua` (`OnActionButtonClick`) only uses that
  slot when `SpellCanTargetItem()` after the cast, so a failed cast leaves the
  item alone. Registered for down and up clicks like `FishingKeyButton`.
- No target: clear `type` so a press does nothing.
- Retarget out of combat on `BAG_UPDATE_DELAYED`, tag changes, setting
  changes, and `PLAYER_REGEN_ENABLED`; skip while `InCombatLockdown()`.
- Target = first slot, bags 0 to 4 in slot order, whose item has the
  disenchant tag, is not locked by ItemLock (read `ItemLockItems` global if
  present: no dependency), is not locked by the client (mid-cast), and looks
  disenchantable: weapon or armour, quality uncommon to epic (live
  `C_Item.GetItemInfo` / `GetItemInfoInstant`).
- Setting `disenchantTag` (tag ID) in ItemTagsSettings, a dropdown in the
  options panel listing every tag plus "None". Unset: the tag named "DE"
  (case-insensitive) if one exists. If the chosen tag is deleted, fall back
  the same way.
- `Bindings.xml`: "Disenchant next tagged item" bound as
  `CLICK ItemTagsDisenchant:LeftButton`.
- README.txt: how to make the macro / binding.

## Left to the builder

Module file name and placement, test coverage of the slot-picking function
(pure logic, worth a test), option label wording.

## Needs checking in game

`/click` and the CLICK binding reaching the secure button on Forever; Disenchant
landing on the targeted item; ItemLock skip; nothing happening on a failed cast.
