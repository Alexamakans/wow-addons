# MouseTooltip: development

For working on MouseTooltip in this repository. What it does is in [`MouseTooltip/README.txt`](MouseTooltip/README.txt), which ships with the addon.

## Install

Link or copy the `MouseTooltip` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that shows tooltips at the mouse cursor instead of the bottom-right corner.

It moves every tooltip that uses the default position (units in the world, unit frames and many UI buttons). Action bar buttons use the default position when the `UberTooltips` setting is on, so their tooltips move too. Tooltips that always appear next to what they describe, such as bag items, stay where they are.

With **Default position in combat** on, tooltips use the game's default position while you are in combat, and follow the cursor again out of combat. It is off by default.
