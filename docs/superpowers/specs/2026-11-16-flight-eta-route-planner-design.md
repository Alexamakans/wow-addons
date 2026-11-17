# FlightETA route planner — design

## Intent

A slash command opens a FlightETA window with a map of either continent and its
flight masters. The user picks a start and a destination and sees the trip: its
stops, each leg's time and the total ETA. It serves two purposes (the user's words):
debugging FlightETA's timings, and as a feature, planning a trip away from a flight
master. Flight masters the character hasn't discovered are hidden unless an opt-in
option shows them.

## Goals

- `/flighteta` (also `/feta`) toggles the window. It opens on the player's
  continent.
- **Map:** the continent's map art with a pin per flight master usable by the
  player's faction. A Kalimdor / Eastern Kingdoms switch.
- **Picking:** left-click a pin sets the destination, right-click sets the start.
  The start defaults to the discovered flight master nearest the player on that
  continent (my call: the common case is "from where I am").
- **Route:** drawn on the map as lines through its stops. A side panel lists:
  - each leg `From → To  2:35`, with `~` for estimates (converted Frequent Flier
    status or reverse direction), `span` when the time comes from a span, and
    `not timed` for untimed legs;
  - the total ETA, or `not timed yet` when any leg is untimed (same rule as
    `Timings.Trip`);
  - whether the times are for Frequent Flier.
  - when no route is known, why and how to learn it (see Routes).
- **Option** (Esc → Options → AddOns → FlightETA): "Show undiscovered flight
  masters", off by default. When on, undiscovered pins are shown greyed; they can
  be picked but never have a known route (see Routes).
- Hovering a pin shows its name and, when a start is set, the ETA from the start
  (the same text as the flight map tooltip).

## Non-goals / anti-goals

- No opening the game's own flight map: addons can't (only the server opens it at
  a flight master).
- No chat output (repo rule): everything is in the window.
- No new timing rules: the panel shows what `Timings` already knows. It must never
  record a timing.
- No third-party libraries (repo rule).

## Constraints

- Away from a flight master, `GetNumRoutes`/`TaxiGetNodeSlot` give nothing, and the
  game's route rule is unknown, so routes must have been recorded at a flight master.
- `C_TaxiMap.GetTaxiNodesForMap(uiMapID)` works anywhere and returns each node's
  `nodeID`, `position` (0–1 on that map), `name`, `faction` and `isUndiscovered`.
  It's the source for pins and for what is discovered.
- Interface 16001 (modern client): map art comes from `C_Map.GetMapArtLayers` /
  `C_Map.GetMapArtLayerTextures`, tiled as the world map does.

## Approaches (picked in conversation)

Where the map lives:

- **A FlightETA window** (picked by the user): own continent map, pins, side panel.
  Self-contained; no clash with other map addons.
- The world map's existing flight pins with click-to-select: less code, but fights
  the world map's own clicks and other map addons. Not chosen.

Where routes come from:

- **Shortest path over the TaxiPath DB2:** rejected by the user, since it doesn't
  always match the game's route.
- **Only routes the game reported at a flight master** (chosen): exact, at the cost
  of needing one visit per start point after each discovery.

## Routes

Accuracy comes first (the user: shortest-path guesses don't always match the game,
"you have to be accurate"). The planner shows only routes the game itself reported;
it never computes one.

- **Recording:** whenever the real flight map is open (`TAXIMAP_OPENED`), record for
  every reachable slot the route the game reports (`Flight.RouteTo`), start included.
- **What a route depends on:** the user's ruling (2026-11-16): routes are the same
  for any character with the same flight masters discovered. A new discovery can
  change routes. So each route is stored under the set of discovered flight masters
  when it was seen: `FlightETAData.routes[signature]["from>to"] = { nodes… }`, the
  signature being the sorted discovered node IDs of both continents (my call: the
  whole set rather than one continent's, so odd stops off the two continents can't
  slip through; stricter, never wrong). A route is shown only when the current
  character's signature is the same. Routes are thus shared account-wide exactly
  when they'd be the same, and drop out when a new flight master is discovered.
  Seeing a route again overwrites it.
- **Faction:** characters of different factions have disjoint usable flight
  masters, so their signatures differ; no separate handling needed.
- **No route known:** the panel says `Route not known yet: open the flight map at
  <start>` and shows no ETA. Undiscovered flight masters (when shown) never have a
  known route, so picking one gives the same message.
- **No sub-route inference:** the route from B to C is not taken from a seen
  A → … → B → … → C route, since the game's rule is unknown.

No DB2 path data is needed; `gen-taxi-nodes.py` is unchanged.

## Testing

Minimal (repo rule): offline tests for the route store (a route is found only
under the same discovered-set signature; a newly discovered flight master hides
older routes). Window and
map drawing are checked in game.

## Left to the builder

- Window layout and sizes, using `ButtonFrameTemplate` like the repo's other
  windows; the map scales to fit the window.
- Continent uiMapIDs (1414 Kalimdor, 1415 Eastern Kingdoms on classic clients;
  confirm via `C_Map`) and how the player's continent is found.
- Pin and line art.
- The faction filter (the `faction` field from `GetTaxiNodesForMap`; neutral nodes
  always show, as Blizzard's FlightPointDataProvider does).
- Pruning of stored routes under signatures no character has any more.

## Calls made in writing this up (for the user to check)

- Signature over all discovered flight masters, not per continent.
- Stops off the two continents (2 in Alterac Valley, 1 quest stop) get no pin; a
  route through one lists it in the panel, and its line skips it.
- Start defaults to the discovered flight master nearest the player.
- Left-click = destination, right-click = start.

## Changes after the first in-game test (2026-11-16)

- `GetTaxiNodesForMap` calls every flight master discovered on Forever (38 of 38 on
  Kalimdor, 36 of 36 on the Eastern Kingdoms; Forever's world map has no flight point
  provider). Discovered flight masters now come from the flight map: at
  `TAXIMAP_OPENED` its nodes are saved per character and continent
  (`FlightETAData.known[guid][continent]`), and the signature is built from them.
  Before a character has opened a flight map on a continent, the planner says to.
- The map was too small: the window now opens 900 px wide (map) and can be resized
  by its corner; the width is saved (`plannerMapWidth`).
- The flight map lists every flight master of the faction too, but marks undiscovered
  ones `Unreachable` (2026-11-17: 22 Horde Kalimdor stops listed, 11 reachable, routes
  to exactly the 10 reachable ones). Discovered = not `Unreachable`.
- Working routes out from the DB2 was tested against those 10 real routes and
  rejected: cheapest cost matched 2, path length 6, fewest stops 6, straight-line
  distance 5. E.g. Shadowprey -> Freewind Post goes via Thunder Bluff and Camp Taurajo
  (~11,700 yd) though Camp Mojache (~9,100 yd) is reachable. Seen routes only, as
  designed.
- The game gives `GetNumRoutes` = 1 for an undiscovered (`Unreachable`) flight master
  one hop away (2026-11-17: Camp Mojache from Shadowprey), so `Flight.RouteTo` returns
  nil for unreachable nodes; no route to them is saved or shown in tooltips.

## Trip cost (approved 2026-11-17)

- At `TAXIMAP_OPENED`, `TaxiNodeCost(slot)` (the game's own price, reputation and
  Frequent Flier discounts included) is saved with each route, per character with
  that character's Frequent Flier status: `route.costs[guid] = { copper, ff }`. Kept
  while the route's stops are unchanged.
- Shown in the planner's panel (`Cost  <coins>`) and pin tooltips:
  - own price, same Frequent Flier status: as is;
  - own price, other status: ×0.5 (now has it) or ×2 (lost it), with `~`;
  - only another character's price: theirs, converted the same way, with `~`
    (reputation discounts differ).
  - none seen: no cost line.
- Not summed from the DB2's base prices: they leave out reputation discounts.
