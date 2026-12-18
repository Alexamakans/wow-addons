# Fishing: development

For working on Fishing in this repository. What it does is in [`Fishing/README.txt`](Fishing/README.txt), which ships with the addon.

## Install

Link or copy the `Fishing` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua   # one-key logic against a simulated client
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon for one-key fishing: the same key casts, puts on a lure and reels in.

- **One key.** While a fishing pole is equipped and you're out of combat, the fishing key (`F` by default) casts Fishing. Once the line is out, the same key reels in the bobber through soft-target interact, so you press it when you hear the splash. Without a pole, or in combat, the key does what it normally does.
- **Lures.** If the pole has no lure, the next press puts on the best lure in your bags that your skill allows, and the press after that casts. The game only lets addons use items on a key press, so the lure takes a press of its own. You get a chat message when a lure runs out.
- **Auto-loot.** Everything on the bobber goes to your bags. If the game's own auto-loot is on, the addon leaves it alone.
- **Splash boost.** While a pole is equipped, sound effects are at full volume and music and ambience are off. Sounds are heard from your character instead of the camera and distant sounds are muffled, so other players' bobbers are quieter than yours. They can't be muted outright: every splash uses the same sound and the game doesn't tell addons when a fish bites.
- **Session stats.** `/fish stats` shows casts, catches, fish that got away, catches per hour and what you caught.

While a pole is equipped, the addon sets `softTargetInteract`, `SoftTargetInteractArc` and `SoftTargetInteractRange`, and the sound CVars for splash boost (`Sound_EnableSFX`, the volumes, `Sound_ListenerAtCharacter` and `Sound_EnablePositionalLowPassFilter`). The original values are restored when the pole comes off, when you turn the addon off and when you log out. They are kept in saved variables, so they're restored even after a `/reload` while fishing. If you change your volume while fishing, it goes back to the value you had before.
