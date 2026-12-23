# QuestMap (TrackedQuestMap): development

For working on QuestMap in this repository. What it does is in [`TrackedQuestMap/README.txt`](TrackedQuestMap/README.txt), which ships with the addon.

Players see it as **QuestMap** (`## Title`, `ns.TITLE`), but the folder, `.toc` and saved variables are still `TrackedQuestMap`. Renaming the folder would reset everyone's settings (saved variables are stored per folder name) and, since unzipping a package never deletes the old folder, leave both copies installed and fighting over the same pins. Keep the folder name.

## Install

Link or copy the `TrackedQuestMap` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua   # the filter, toggles, zoomed-out markers and /way against a stubbed world map
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

### Quests on zoomed-out maps (on by default)

Blizzard's quest provider (`QuestDataProviderMixin`, `Blizzard_SharedMapDataProviders/QuestDataProvider.lua`) shows no quest markers on continent, world or cosmic maps (`MapUtil.ShouldMapTypeShowQuests`), except the super-tracked quest on continents. On those maps the addon, in a post-hook on the provider's `RefreshAllData`:

- lists every zone below the shown map (`C_Map.GetMapChildrenInfo(mapID, Enum.UIMapType.Zone, true)`) and where each sits on it (`C_Map.GetMapRectOnMap(zoneID, mapID)`), kept per map;
- gets each zone's quests (`C_QuestLog.GetQuestsOnMap`; never Blizzard's `GetQuestsOnMapCached`: filling its cache from here tainted it, and Blizzard's own quest pins were then blocked in combat, 2026-12-18), keeps the ones Blizzard's provider would show on a zone map (not map-indicator, world or bonus quests; only the focused quest while one is focused; quest data loaded), and moves each position onto the shown map;
- adds them through the provider's own `AddQuest`, handed a stand-in for the provider whose `GetPinTemplate` gives `"QuestPinTemplate, TrackedQuestMapPinTemplate"`. So they are `QuestPinTemplate` pins (same look, tooltip with objectives, click to follow) from a pool of their own. `TrackedQuestMapPinTemplate` (`Pin.xml`) only adds a mixin whose `CheckMouseButtonPassthrough` does nothing. The map calls that on every pin it hands out, and it calls the restricted `SetPassThroughButtons`, which was blocked from here ("Interface action failed because of an AddOn", 2026-12-18). The pool's frame type is set to `Button` with `WorldMapFrame:SetPinTemplateType`. Right-clicking one of these markers therefore doesn't fall through to zoom the map out, and quest-log hover highlights don't reach them (the provider only looks at `QuestPinTemplate` pins). A quest Blizzard already pinned there (the super-tracked one) isn't added again, and one quest's markers in the same spot from two overlapping zones become one;
- spreads close markers apart with its own `WorldMapPOIQuantizerMixin` (75 cells high, like the provider's), leaving the provider's own quantizer alone.

A post-hook on the provider's `RemoveAllData` (first thing in every refresh) removes these pins along with its own. With **Only tracked quests** on, untracked quests get no zoomed-out marker at all. Nothing shows while the `questPOI` CVar is off, as with Blizzard's markers.

### Only tracked quests (on by default)

- A quest's markers (its number or "?" turn-in marker and its waypoint) show when the quest is on your watch list (the objective tracker), when it's the quest you're following (super-tracked), or when it's selected in the map's quest log. Every other quest's markers are hidden.
- Track or untrack a quest and the map updates straight away.
- The shaded objective areas already only show for the quest you're following, selected or hovering, so they're left alone. They never show on zoomed-out maps.
- Quest givers ("!") aren't quests you've accepted, so they still show.

### /way

`Way.lua`. `/way [zone] x y` sets the game's own user waypoint and super-tracks it (the arrow). Without a zone it uses the shown world map, else the player's zone. A zone is matched by name with `ns.FuzzyScore` (letters-in-order matches are refused, apostrophes don't matter) or given as `#<map ID>`. `45.2,63.8`, `45,2 63,8` and brackets work, and text after the coordinates is ignored. A map that refuses pins hands it up to its parent map, as in VendorFinder. `/way clear` removes the pin. Chat only shows errors. TomTom also uses `/way`: with both on, only one of them gets it.

### Turning things on and off

On the world map: open the filter menu (the dropdown at the top right of the map) and tick **Quests on zoomed-out maps** or **Only tracked quests** at the bottom. If this client's map has no filter menu, the addon puts an **Only tracked quests** checkbox in the map's top right corner instead (the other setting is then only in the options).

Also in Esc → Options → AddOns → **QuestMap**, or with `/qm toggle` and `/qm zoomed` (`/questmap` works too, and the old `/tqm` still does). `/qm debug` shows what the hooks found, and for the shown map how many zones it covers and how many markers were added.

## Untested in game

- Whether `GetQuestsOnMap(zoneID)` gives quests outside the player's current zone, and whether `GetMapChildrenInfo` / `GetMapRectOnMap` place the zones on Forever's continent and world maps.
- Pins added from addon code through the provider's `AddQuest`: no taint errors (clicking a marker to follow its quest, the map in combat). The combined template: that `CreateFrame` accepts it from the map's pool, and that the "Interface action failed" warning is gone.
- `/way`: the pin and arrow, a zone by name (that `GetMapChildrenInfo` from the top map lists every zone), a city whose map refuses pins, and `/way clear`.
