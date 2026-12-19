# SkyborneNodes: development

For working on SkyborneNodes in this repository. What it does is in [`SkyborneNodes/README.txt`](SkyborneNodes/README.txt), which ships with the addon. Design: `docs/superpowers/specs/2026-11-24-skyborne-nodes-design.md`.

## Install

Symlinked into `_forever_/Interface/AddOns/`; restart the client after adding files.

## Tests

```sh
luajit tests/run.lua   # from skyborne-nodes/: pin geometry, node matching, hover range, buff check
```

## Detailed behaviour

- **Who:** Skyborne characters only (race ID 95 High Order, 96 Windshaper). Alliance learns and sees leylines, Horde elemental convergences. Data is account-wide (`SkyborneNodesData`), per faction.
- **Positions** are world yards from `C_Map.GetWorldPosFromMapPos` on the player's map position (as VendorFinder does). Pins convert back with `C_Map.GetMapPosFromWorldPos(instance, pos, mapID)` and show on zone maps when they land inside the map.
- **Hover:** every 0.2 s, while `GameTooltip` is shown, the mouse is over the 3D world (`GetMouseFoci()` gives no frame, which on Forever means the world; `WorldFrame` also counts, so map pins and the nearby buff's tooltip don't count) and there's no mouseover unit, the tooltip's first line is read. When it changes to the faction's node name (`Elemental Convergence`; Alliance guessed `Leyline`), that's one hover: a circle of the hover range around the player.
- **Racial:** on the player's `UNIT_SPELLCAST_SUCCEEDED` for Read Leyline (1259705) or Skysight (1259686), the addon looks for Attuned (1259691) or Charged (1270893) that started at the cast and lasts at least 60 s. Off a node the racial gives only a 5 s buff. Auras are secret in combat, so a cast in combat is checked when combat ends. A hit is a 30 yd circle.
- **Nodes:** a node is the overlap of its circles; its pin is the point deepest inside all of them (`Geometry.lua`). A new circle joins a node when all the circles still overlap (2 yd tolerance); a hover prefers a confirmed node, then the nearest pin. A hover within 10 yd of one the node already has is ignored. A node keeps at most 20 observations, dropping the oldest hover first. `Store.Match` is the one place that decides which node a sighting is, so an object GUID could replace it.
- **Hover range:** 80 yd (setting) until there are 5 samples: each time a racial confirms a node, the distances from its hovers to the cast are saved (newest 50). Then it's the largest sample + 10, between 40 and 150. Hover circles always use the current range, so all pins are redone when it changes.
- **Pins:** a `MapCanvasDataProviderMixin` provider on `WorldMapFrame` with `SkyborneNodesPinTemplate`, atlas `MagePortalAlliance`, dimmed when unconfirmed. The tooltip says confirmed or seen nearby and the number of sightings. Right-click: Forget this node. The mixin's `CheckMouseButtonPassthrough` does nothing: Blizzard's calls the restricted `SetPassThroughButtons`, which was blocked in combat from here (taint.log, 2026-12-19); a new pin passes no clicks through, so right-clicks stay on it.

## Untested in game

- The pins: the provider, the atlas, positions matching the world.
- The Alliance node's tooltip name.
- Racial confirmation in and out of combat, and the spell/buff IDs (taken from game data and SLLCM).
- Whether nodes ever sit so close that hovers merge them in practice.
- Whether `GameTooltip:GetTooltipData().guid` is readable and stable for a node (would make matching exact).
