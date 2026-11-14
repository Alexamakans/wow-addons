# FlightETA — design

## Intent

Flight paths on Forever have no fixed speed: it "varies greatly" between paths, so
distance can't predict a flight's length. The user wants to know how long a flight
will take. The ETA is learned from flights the user actually takes, and accounts for
the legacy talent **Frequent Flier**, which makes the flight path mount faster.

## Goals

- **Flight map:** hovering a destination's pin adds an ETA line to its tooltip:
  `ETA 2:35`, `ETA ~2:35` (an estimate, see below), or `ETA not timed yet`.
- **In flight:** a countdown bar names the destination and shows the time left, e.g.
  `Ironforge  1:12`. If any leg of the trip is untimed, it counts up instead:
  `Ironforge  timing… 0:48`. The bar can be moved, its position is remembered, and
  it hides on landing.
- **Learning:** every flight times each leg (stop to stop) as it is flown. A trip's
  ETA is the sum of its legs: A → C via B = A → B + B → C, as the user put it. A
  direct A → B flight (which ends in a landing) and passing over B mid-trip count
  as the same leg (the user's call).
- **Frequent Flier:** spell 1225490 (aura 388, flight path mount +20% speed; it also
  halves the cost). Every timing records whether the character had it.
  - A timing with the same status as the current character is used directly.
  - Otherwise it is converted: with Frequent Flier, time ÷ 1.2; without, time × 1.2.
    A converted time is an estimate (shown with `~`), since take-off and landing
    may not speed up.
- **Logout mid-flight:** the flight resumes where it left off (confirmed by the
  user). At `PLAYER_LOGOUT` the addon saves the trip, the legs timed so far, the
  current leg's elapsed time and the time of saving. On the next
  `PLAYER_ENTERING_WORLD` while `UnitOnTaxi("player")`:
  - after a `/reload` (`isReloadingUi`), the time spent reloading counts: the
    flight kept going;
  - after a login, it doesn't: the flight was paused while offline.
  Timing and the countdown carry on. Without a save (crash, disconnect before the
  save is written), the flight is not timed and no bar shows.
- **Reverse direction:** a leg timed only in the other direction (B → A for A → B)
  is used as an estimate (`~`).

## Non-goals / anti-goals

- No prediction from distance or speed: the ETA comes only from timings.
- A wrong timing must never be saved. When in doubt, don't record (see the leg
  check below). A bad timing would spoil every trip through that leg.
- No chat output (repo rule): everything is in tooltips and the bar.
- Timings are shared by every character on a WoW account, but not between accounts
  on one computer. The game keeps each account's saved data apart; the user chose
  account-wide as enough (2026-11-15).

## Timing legs in flight

At take-off the addon knows the trip's stops in order (from the flight map, below)
and each stop's world position (a table generated from the `TaxiNodes` DB2; see
Data). During the flight:

- Every 0.25 s it reads `UnitPosition("player")` and its distance (x/y, yards) to
  the **next** stop only. Watching one stop at a time means a different nearby stop
  can't be mistaken for it.
- It remembers the closest approach (distance and time). Once the player is 50 yd
  past that minimum and moving away, the stop is **passed**:
  - closest approach ≤ **100 yd** (the user's margin): the leg ends at the time of
    the closest approach. Use linear interpolation between samples (the
    minimum of a parabola through the three samples around it is fine too).
  - otherwise: no split. This leg and the next are timed together as one **span**
    (A → C via B), saved under its stop sequence.
- The final stop is when `UnitOnTaxi` turns false. A trip whose last leg didn't
  end at the final stop's position (within 100 yd), such as a flight cut short, is
  discarded from that point on.

DB2 check (build 1.60.1, 314 paths): a path's last point is a median 2 yd and a
95th percentile 15 yd from its stop's position. Stops are a median 375 yd apart.

## Using timings

- Per leg (`from>to` node IDs) and per Frequent Flier status, keep the last 5
  timings and use their median.
- Trip ETA = the sum of its legs, each from (in order): a same-status timing; a
  converted timing (`~`); the reverse leg (`~`). A span timing covers the legs it
  spans. If any leg has nothing, the trip shows `not timed yet`.
- During a flight the bar's time left = the remaining legs' ETA minus the current
  leg's elapsed time, re-anchored at each stop passed. When the time left runs out
  before landing, show `0:00` (not negative).

## Constraints and facts from the Forever UI source

- Taxi APIs: `C_TaxiMap.GetAllTaxiNodes(uiMapID)` → `nodeID`, `slotIndex`, `name`,
  `state`. Route hops: `GetNumRoutes(slot)`, `TaxiGetNodeSlot(slot, hop, true/false)`
  (as `FM_FlightPathDataProvider.lua` uses them). `TakeTaxiNode(slot)` starts a
  flight. Events `TAXIMAP_OPENED` / `TAXIMAP_CLOSED`.
- `UnitPosition` has no secret returns. It returns nothing in instances; flights are
  outdoors.
- The client has both the modern flight map (`Blizzard_FlightMap`, pins with
  `FlightMap_FlightPointPinMixin:OnMouseEnter`) and the older `TaxiFrame`. Which
  one Forever opens must be checked in game. Support whichever opens; supporting
  both is fine.
- Frequent Flier: check `IsPlayerSpell(1225490)`, falling back to
  `C_UnitAuras.GetPlayerAuraBySpellID(1225490)`. Verify in game which one sees it.

## Data

- `FlightETASettings`: bar position, `enabled` options.
- `FlightETAData` (account-wide: the same paths for every character):
  - `legs["<from>><to>"] = { ff = {t1..t5}, base = {t1..t5} }`, in seconds.
  - `spans["<a>><b>><c>…"]`, the same shape.
  - `flight`: the flight in progress, saved at logout (see Goals); cleared on
    landing.
- `Nodes.lua`: generated table `[nodeID] = { continent, x, y }` from the wago.tools
  `TaxiNodes` CSV for build 1.60.1.70790, with a small script in `scripts/` that
  regenerates it. It's data, not a library, so it fits the no-dependencies rule.

## Claude's calls

- Name **FlightETA**; options under Esc > Options > AddOns, with the bar's on/off
  and a reset of its position.
- Median of the last 5 timings per leg and status.
- 0.25 s sampling, a 50 yd "moving away" threshold, and interpolation of the
  closest moment.
- Both displays: the user didn't choose between them.
- A flight not started from the flight map (no known route) is neither timed nor
  shown.
- The starting stop is the node whose `state` is `Current` on the flight map.
- The first leg starts when the flight starts (`UnitOnTaxi` turns true), so it
  includes take-off. Every timing of that leg does, so they stay comparable.

## Tests (minimal)

Pure Lua, in `flight-eta/tests/run.lua`:
- leg splitting: closest approach within/beyond 100 yd, the span fallback;
- ETA: same-status, converted and reverse timings, spans, `not timed yet`;
- resume: reload counts the gap, login doesn't.

## Left to the builder

- Hooking the pin tooltips on whichever flight map Forever uses.
- Bar look (a StatusBar like AuctionValue's scan bar is fine).
- How the take-off is detected after `TakeTaxiNode` (`UnitOnTaxi` turning true, or
  `PLAYER_CONTROL_LOST`), and dropping the trip if no flight starts.
