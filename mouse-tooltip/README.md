# MouseTooltip

A World of Warcraft: Forever addon (interface 16001) that shows tooltips at the mouse cursor instead of the bottom-right corner.

It moves every tooltip that uses the default position (units in the world, unit frames and many UI buttons). Action bar buttons use the default position when the `UberTooltips` setting is on, so their tooltips move too. Tooltips that always appear next to what they describe, such as bag items, stay where they are.

With **Default position in combat** on, tooltips use the game's default position while you are in combat, and follow the cursor again out of combat. It is off by default.

## Install

Link or copy the `MouseTooltip` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **MouseTooltip**, or `/mtt options`.

## Commands

| Command | Effect |
|---|---|
| `/mtt` | Status |
| `/mtt toggle` (`on`/`off`) | Turn cursor tooltips on/off |
| `/mtt combat` | Turn the default position in combat on/off |
| `/mtt offset 20 0` | Distance from the cursor in pixels (x right, y up; -200 to 200) |
