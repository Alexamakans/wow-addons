# KillOnSight: development

For working on KillOnSight in this repository. What it does is in [`KillOnSight/README.txt`](KillOnSight/README.txt), which ships with the addon.

## Install

Link or copy the `KillOnSight` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua   # the store, codec and sync logic
```

## Not yet checked in game (ruleset/faction split)

- `ns.Group()` is known at `ADDON_LOADED` on a normal login (else it's picked at `PLAYER_LOGIN`).
- `C_BattleNet.GetGameAccountInfoByID(senderID)` and `gameAccountInfo.factionName` ("Alliance"/"Horde") on Forever: documented, no Blizzard caller.
- The old list shows up on the first character logged in after the update; `/kos import-old` on another.

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that tags players as kill on sight and makes them impossible to miss.

- **Nameplate:** a tagged player's plate gets a bright border (red by default), a pulsing glow and a bigger size.
- **Warning sound and raid-warning text** ("KoS: First Last", then a line per list that has them: "by you: reason", "by Bob Jones: reason"; the frame shows 5 lines at most) when one shows up, at most once per player per cooldown (60 s by default).
- **Tooltip:** who tagged them and why, their level, race and class, and where and when they were last seen.
- **Right-click menu:** tag or untag a player from any unit menu (asks for a reason).
- **List window** (`/kos`): your tags, and the lists other players share with you.

### Sharing

Your list is shared automatically with your Battle.net friends and your guildmates who also run KillOnSight, and theirs with you. Sightings are shared too, so a name you have never met still shows where it was last seen.

**One list per ruleset and faction.** `KillOnSightDB.groups[ns.Group()]` (`"<realm id>-<faction>"`, see `docs/forever-notes.md`) holds `owner, rev, list, sources, overlay, sightings`. Each group has its own owner ID. Until the group is known (no GUID or faction yet) the store is a scratch list; `Store:Select` runs at `ADDON_LOADED`, `PLAYER_LOGIN` (before Sync starts) and `PLAYER_ENTERING_WORLD`.

Saves from before the split had those fields at the top level. They move to `KillOnSightDB.legacy` and stay there. The first group to load adopts a copy, owner ID and rev included, so peers who knew the list keep syncing it. `/kos import-old` (`Store:ImportLegacy`) copies the legacy own list and its sightings into the current group, keeping what is already there. Shared lists aren't copied: their owners re-share them.

Mixed versions: the `KOS1` wire format didn't change. An old-version peer still sends one list from all its characters, which lands in whatever group we're on. Battle.net friends whose game account shows the other faction (`gameAccountInfo.factionName`) aren't sent to and aren't listened to; an unreadable faction lets them through, as before. Ruleset isn't checked over Battle.net, since realm IDs also differ between connected realms of one ruleset. Guild messages need no check: a guild is one realm and faction.

Lists you receive are kept until you press **Forget** on the **Sources** tab. Each source and each of its entries has a checkbox to switch it off for you without deleting it.
