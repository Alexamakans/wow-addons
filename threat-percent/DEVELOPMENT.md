# ThreatPercent: development

For working on ThreatPercent in this repository. What it does is in [`ThreatPercent/README.txt`](ThreatPercent/README.txt), which ships with the addon.

## Install

Link or copy the `ThreatPercent` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua   # threat text on simulated nameplates, with readable and hidden values
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that shows your threat as a percentage next to each enemy's nameplate.

- The number sits in a small badge beside the health bar: a solid dark background, a border in the threat colour, and the number in bold outlined text. The badge is on the left by default; the **Side** option or `/tpc left|right` moves it.
- Its meaning matches Blizzard's own threat indicator:
  - When someone else has aggro, it shows your threat as a percentage of theirs. At 100% and above you're about to pull.
  - When you have aggro, it shows your lead over second place, such as 150%.
- The number and border use the game's threat colour: grey, then yellow, orange and red as you climb.
  - If you're in the tank role and lose aggro, it turns orange.
- It's hidden for mobs you have no threat on, at 0%, and for "minus" trash mobs.
- By default it only shows in a party or raid. Turn **Only in a group** off to see it while solo.

### Hidden threat values

The game can hide threat numbers from addons (for example in combat or encounters). The number still shows when that happens, because the game formats it itself. There are three differences:
- While tanking you see 100% rather than your lead, because the lead can't be read then.
- 0% isn't hidden.
- The badge can't be measured to fit the number, so it uses a fixed width that fits 999%.

The colour comes from the threat status, which the game hides separately from the numbers, so it's usually still normal. If the status is hidden too, the badge can only be red (you're tanking) or grey (not tanking; orange if you're in the tank role).
