# TrackedQuestMap: development

For working on TrackedQuestMap in this repository. What it does is in [`TrackedQuestMap/README.txt`](TrackedQuestMap/README.txt), which ships with the addon.

## Install

Link or copy the `TrackedQuestMap` folder into `_forever_/Interface/AddOns/` and restart the client.

## Tests

```sh
luajit tests/run.lua   # the filter and toggles against a stubbed world map
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that shows world map quest markers only for the quests you track.

- A quest's markers (its number or "?" turn-in marker and its waypoint) show when the quest is on your watch list (the objective tracker), when it's the quest you're following (super-tracked), or when it's selected in the map's quest log. Every other quest's markers are hidden.
- Track or untrack a quest and the map updates straight away.
- The shaded objective areas already only show for the quest you're following, selected or hovering, so they're left alone.
- Quest givers ("!") aren't quests you've accepted, so they still show.

### Turning it on and off

On the world map: open the filter menu (the dropdown at the top right of the map) and tick **Only tracked quests** at the bottom. If this client's map has no filter menu, the addon puts an **Only tracked quests** checkbox in the map's top right corner instead.

Also in Esc → Options → AddOns → **TrackedQuestMap**, or with `/tqm toggle`.
