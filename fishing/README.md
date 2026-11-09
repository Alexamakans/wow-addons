# Fishing

A World of Warcraft: Forever addon (interface 16001) for one-key fishing: the same key casts, puts on a lure and reels in.

- **One key.** While a fishing pole is equipped and you're out of combat, the fishing key (`F` by default) casts Fishing. Once the line is out, the same key reels in the bobber through soft-target interact, so you press it when you hear the splash. Without a pole, or in combat, the key does what it normally does.
- **Lures.** If the pole has no lure, the next press puts on the best lure in your bags that your skill allows, and the press after that casts. The game only lets addons use items on a key press, so the lure takes a press of its own. You get a chat message when a lure runs out.
- **Auto-loot.** Everything on the bobber goes to your bags. If the game's own auto-loot is on, the addon leaves it alone.
- **Splash boost.** While a pole is equipped, sound effects are at full volume and music and ambience are off. Sounds are heard from your character instead of the camera and distant sounds are muffled, so other players' bobbers are quieter than yours. They can't be muted outright: every splash uses the same sound and the game doesn't tell addons when a fish bites.
- **Session stats.** `/fish stats` shows casts, catches, fish that got away, catches per hour and what you caught.

While a pole is equipped, the addon sets `softTargetInteract`, `SoftTargetInteractArc` and `SoftTargetInteractRange`, and the sound CVars for splash boost (`Sound_EnableSFX`, the volumes, `Sound_ListenerAtCharacter` and `Sound_EnablePositionalLowPassFilter`). The original values are restored when the pole comes off, when you turn the addon off and when you log out. They are kept in saved variables, so they're restored even after a `/reload` while fishing. If you change your volume while fishing, it goes back to the value you had before.

## Install

Link or copy the `Fishing` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **Fishing**, or `/fish options`.

## Commands

| Command | Effect |
|---|---|
| `/fish` (`/fishing`) | Status: key, skill, lure time left |
| `/fish toggle` (`on`/`off`) | Turn one-key fishing on/off |
| `/fish key G` | Set the fishing key (`F`, `G`, `SHIFT-F`, `BUTTON4`, …) |
| `/fish lure` | Toggle putting on lures with the fishing key |
| `/fish loot` | Toggle auto-loot |
| `/fish splash` | Toggle splash boost |
| `/fish stats` | This session's catches |
| `/fish reset` | Clear session stats |
| `/fish debug` | Debug messages |

## Tests

```sh
luajit tests/run.lua   # one-key logic against a simulated client
```
