# KillOnSight

A World of Warcraft: Forever addon (interface 16001) that tags players as kill on sight and makes them impossible to miss.

- **Nameplate:** a tagged player's plate gets a bright border (red by default), a pulsing glow and a bigger size.
- **Warning sound and raid-warning text** ("KoS: First Last") when one shows up, at most once per player per cooldown (60 s by default).
- **Tooltip:** who tagged them and why, their level, race and class, and where and when they were last seen.
- **Right-click menu:** tag or untag a player from any unit menu (asks for a reason).
- **List window** (`/kos`): your tags, and the lists other players share with you.

## Sharing

Your list is shared automatically with your Battle.net friends and your guildmates who also run KillOnSight, and theirs with you. Sightings are shared too, so a name you have never met still shows where it was last seen.

Lists you receive are kept until you press **Forget** on the **Sources** tab. Each source and each of its entries has a checkbox to switch it off for you without deleting it.

## Install

Link or copy the `KillOnSight` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **KillOnSight**, or `/kos options`: border colour, glow, plate size, warning sound, warning text and their cooldown. Settings are saved for your whole account.

## Commands

| Command | Effect |
|---|---|
| `/kos` (`/killonsight`) | Open or close the list window |
| `/kos add First Last [reason]` | Tag a player |
| `/kos options` | Open the options window |

## Tests

```sh
luajit tests/run.lua   # the store, codec and sync logic
```
