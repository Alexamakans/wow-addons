ItemTags
========

Tag items with what you plan to do with them: Crafting, Vendor, AH, or tags
you make yourself. A tagged item gets a border in the tag's colour in your
bags and bank, so you can see your plan at a glance.

- A tag covers every copy of that item on all your characters.
- An item has one tag at most. Its tooltip shows it, e.g. Tag: Vendor.

TAGGING ITEMS

Open your bags and click the note button next to the sort button:

- Pick a tag, then click items to give them that tag. Clicking an item that
  already has the tag removes it. While tagging, clicks don't pick items up,
  use them or sell them, and the bag and the button show the tag's colour.
- Clear tag: click items to take their tag off.
- Esc stops tagging. Closing your bags or entering combat also stops.

While tagging, a label next to the cursor shows which tag you're using.

CONFIGURING TAGS

Configure tags... at the bottom of that menu, or /itemtags, opens the
list of tags. Click a colour to change it, type to rename a tag, Add tag to
make a new one. Delete asks first, then removes the tag from every item
that has it. The three starting tags can be deleted too.

Items in the bank show their borders too, and can be tagged while your bags
are open. Not covered: bags and banks from other addons.

DISENCHANTING TAGGED ITEMS

Make a tag named DE and tag what you want to disenchant. Then either make a
macro with this line:

/click ItemTagsDisenchant

or bind a key under Key Bindings > AddOns > Disenchant next tagged item.
Each press disenchants the first green, blue or purple weapon or armour in
your bags that has the tag. To use another tag, pick it under Disenchant tag
in the options. Items locked with ItemLock are skipped. If the cast fails
(moving, already casting), nothing happens to the item. In combat it can't
move on to the next item until combat ends.

OPTIONS

Esc > Options > AddOns > ItemTags: show or hide the tag borders and the
tooltip line separately, pick the disenchant tag, and open the tag list.

MINIMAP BUTTON

Click the button on the minimap edge to open or close the window. Right-click
it for the options, drag it to move it. To hide it, untick it in
Esc > Options > AddOns > ItemTags.
