# FlightETA planner panel — glanceable redesign

## Intent

The planner works but its side panel is a wall of wrapped text (user, 2026-11-17:
"not very parsable for a human. We want glanceable information"). Redesign the panel
so the trip's time, price and stops read at a glance. Timing and route logic are
unchanged.

## Design (approved in conversation, 2026-11-17)

```
 Thunder Bluff to Ratchet
 3:37                 2s 97c
 [Frequent Flier] (x)
 -----------------------------
 o Thunder Bluff
 |                       1:26
 o Camp Taurajo
 |                       1:20
 o Crossroads
 |                       0:52
 o Ratchet
```

- **Header:** start "to" destination, short names (the part before the first comma);
  gold.
- **Total:** large font, top left. **Cost:** top right, `GetMoneyString`.
- **Frequent Flier:** the spell's link (`C_Spell.GetSpellLink(1225490)`, user's
  choice) followed by a green check (has it) or red cross (hasn't):
  `Interface\RaidFrame\ReadyCheck-Ready` / `ReadyCheck-NotReady`, verified to render.
  Hovering the link shows the game's spell tooltip (`GameTooltip:SetHyperlink`).
- **Timeline:** one row per stop (dot + short name; hover shows the full name), and
  between two stops a row with a vertical line and the leg's time right-aligned. A
  span covers the stops it spans.
- **Marks:** `~` before an estimated time or price; an untimed leg shows grey
  `--:--`. Hovering a marked value says why: converted for Frequent Flier, the other
  direction, timed as a span, another character's price. The always-on legend goes.
- **Problems:** instead of the total, red-grey `Not timed yet` (some leg untimed;
  timeline still shown) or `Route not known` with one grey line: "Open the flight map
  at <start> to learn it." No pick yet: the existing short hint.
- **Map:** each leg's time as a small label at the middle of its line (estimates with
  `~`, untimed legs unlabelled).
- No arrows or other non-ASCII glyphs in game text.

## Non-goals

- No change to routes, timings, costs or what is saved.
- No chat output.

## Left to the builder

Exact fonts, sizes and spacing; row pooling; how the panel scrolls if a route is
taller than the window (the window already grows to fit the panel).

## Change after first in-game look (2026-11-17)

Per-leg time labels on the map were drawn under the pins and cluttered them. Replaced
(user's suggestion) by one label with the trip's total beside the destination's pin,
above the pins; nothing when the trip isn't fully timed.
