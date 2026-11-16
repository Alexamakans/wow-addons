# FlightETA Route Planner Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `/flighteta` opens a continent map of flight masters; pick a start and a destination and see the game's own route, each leg's time and the total ETA.

**Architecture:** Two new pure modules (a leg breakdown in `Timings`, a route store in `Routes.lua`) with offline tests; live glue that records the game's routes whenever the real flight map opens (`FlightMasters.lua`, `Flight.lua`); a `ButtonFrameTemplate` window (`Planner.lua`) drawing map art tiles, pins and route lines.

**Tech Stack:** Lua 5.1 (WoW Forever, interface 16001), luajit for offline tests. No libraries.

**Spec:** `docs/superpowers/specs/2026-11-16-flight-eta-route-planner-design.md`

## Global Constraints

- No third-party libraries; no chat output (results only in the window).
- Never compute a route: only routes the game reported at a flight master are shown.
- A route is valid only under the exact signature (sorted discovered node IDs of both continents) it was seen with.
- The planner never records a timing.
- `Common.lua` is a synced copy of `shared/Common.lua`: never edit it.
- Minimal tests (repo rule): only the pure modules; commit straight to main.
- Tests run from `flight-eta/`: `luajit tests/run.lua`.

## Review Focus

- The flight master just discovered by talking to it: its own node must be in the signature recorded at `TAXIMAP_OPENED` even if `GetTaxiNodesForMap` hasn't caught up (Task 3 adds the current node to the set; Task 2 tests that `Signature` dedupes).
- A start equal to the destination, or a start/destination on the other continent after switching maps: the panel shows no route, no Lua error (Task 4 clears picks on continent switch).
- A stored route whose stops include a node with no pin on this map (Alterac Valley, quest stop): listed in the panel by name from `ns.NodeName`, line skipped (Task 4).
- A destination unreachable from the start (no stored route) vs. an undiscovered pin: both show the "Route not known yet" text, never an ETA (Task 4).
- Saved data from older versions without `routes`: `Routes.Init` creates it (Task 2 test).

---

### Task 1: Per-leg breakdown in Timings

**Files:**
- Modify: `flight-eta/FlightETA/Timings.lua` (`Timings.Trip`)
- Test: `flight-eta/tests/run.lua`

**Interfaces:**
- Produces: `Timings.Parts(data, nodes, ff) -> { {nodes = {…}, seconds = n|nil, estimated = bool, span = bool}, … }` covering every leg of `nodes` in order. An untimed leg is `{nodes = {a, b}, seconds = nil}` and the walk continues at the next leg. `Timings.Trip` keeps its signature and results, now summing `Parts` (nil if any part has no seconds).

- [ ] **Step 1: Write the failing test** `timings: parts list each leg, span and untimed leg`:
  - Record `{1,2}` base 30, `{3,2}` base 40, span `{3,4,5}` base 90.
  - `Parts(d, {1,2,3,4,5,6}, false)` has 4 parts: `1>2` 30 not estimated not span; `2>3` 40 estimated (reverse); `3>4>5` 90 span; `5>6` seconds nil.
  - `Trip(d, {1,2,3,4,5}, false)` still 160; with `…,6` still nil.
- [ ] **Step 2:** `luajit tests/run.lua` → FAIL (`Parts` nil).
- [ ] **Step 3:** Implement `Parts` with `Trip`'s existing lookup order; rewrite `Trip` on top of it.
- [ ] **Step 4:** `luajit tests/run.lua` → all pass.
- [ ] **Step 5:** Commit `FlightETA: per-leg breakdown of a trip`.

### Task 2: Route store

**Files:**
- Create: `flight-eta/FlightETA/Routes.lua` (pure)
- Modify: `flight-eta/FlightETA/FlightETA.toc` (after `Timings.lua`), `flight-eta/FlightETA/Core.lua` (init `FlightETAData` through `ns.Routes.Init` too)
- Test: `flight-eta/tests/run.lua`

**Interfaces:**
- Produces (`ns.Routes`):
  - `Routes.Init(data) -> data` — ensures `data.routes = {}`.
  - `Routes.Signature(nodeIDs) -> string` — sorted, deduped, joined with `","`.
  - `Routes.Save(data, signature, nodes)` — stores a copy at `data.routes[signature][nodes[1] .. ">" .. nodes[#nodes]]`, overwriting.
  - `Routes.Get(data, signature, from, to) -> nodes|nil`.

- [ ] **Step 1: Write the failing test** `routes: only under the same discovered set`:
  - `Signature({5,1,3,1}) == "1,3,5"`.
  - `Init({})` has `routes` table; `Init` keeps existing routes.
  - Save `{1,4,7}` under sig A; `Get(d, A, 1, 7)` is `1,4,7`; `Get(d, A, 7, 1)` nil; `Get(d, Signature({1,3,5,9}), 1, 7)` nil (new discovery hides it).
  - Saving `{1,7}` under A replaces it.
- [ ] **Step 2:** run → FAIL.
- [ ] **Step 3:** Implement; add to `.toc`; in Core's `OnLoaded` call `ns.Routes.Init` on `FlightETAData` as well.
- [ ] **Step 4:** run → pass.
- [ ] **Step 5:** Commit `FlightETA: route store keyed by discovered flight masters`.

### Task 3: Record the game's routes at the flight map

**Files:**
- Create: `flight-eta/FlightETA/FlightMasters.lua` (live API), in `.toc` after `Nodes.lua`
- Modify: `flight-eta/FlightETA/Flight.lua` (add `TAXIMAP_OPENED` handler)

**Interfaces:**
- Consumes: `Routes.Signature/Save` (Task 2), `Flight.RouteTo(slot)` (existing).
- Produces (`ns.FlightMasters`):
  - `FlightMasters.CONTINENTS = { {mapID = 1414, name = "Kalimdor"}, {mapID = 1415, name = "Eastern Kingdoms"} }` (names read from `C_Map.GetMapInfo` when available).
  - `FlightMasters.List(mapID, includeUndiscovered) -> { {nodeID, name, x, y, discovered}, … }` — from `C_TaxiMap.GetTaxiNodesForMap`, faction-filtered exactly like Blizzard's `FlightPointDataProviderMixin:ShouldShowTaxiNode` (`UnitFactionGroup("player")`; neutral always).
  - `FlightMasters.Signature(extraNodeID) -> string` — discovered node IDs on both continents (faction-filtered) plus `extraNodeID` if given, via `Routes.Signature`.
  - `FlightMasters.PlayerContinent() -> mapID|nil` — walk `C_Map.GetBestMapForUnit("player")` up `parentMapID` until a mapID in `CONTINENTS`.
  - `ns.NodeName(nodeID) -> string` — cached name from the last `List`, else `"#" .. nodeID`.
- [ ] **Step 1:** Implement `FlightMasters.lua`.
- [ ] **Step 2:** In `Flight.lua`, on `TAXIMAP_OPENED`, once `ns.data` exists: find the current node (`mapNodes()`), `sig = FlightMasters.Signature(current.nodeID)`, then for every slot with `RouteTo(slot)` non-nil, `Routes.Save(ns.data, sig, nodes)`. Defer one frame (`C_Timer.After(0, …)`) so the map's nodes are populated.
- [ ] **Step 3:** `luajit tests/run.lua` → still pass (load-only check of `Flight.lua` isn't run offline; check the file with `luajit -bl flight-eta/FlightETA/Flight.lua >/dev/null` and the same for `FlightMasters.lua` for syntax).
- [ ] **Step 4:** Commit `FlightETA: remember the game's routes when the flight map opens`.

### Task 4: Planner window, command and option

**Files:**
- Create: `flight-eta/FlightETA/Planner.lua`, `flight-eta/FlightETA/Commands.lua` (both last in `.toc`)
- Modify: `Core.lua` (`ns.DEFAULTS.showUndiscovered = false`), `Options.lua`, `README.md`

**Interfaces:**
- Consumes: `FlightMasters.*` (Task 3), `Routes.Get` (Task 2), `Timings.Parts/Trip/FormatTime` (Task 1), `ns.HasFrequentFlier()`, `ns.TripText`-style text for hover.
- Produces: `ns.Planner:Toggle()`, `ns.Planner:Refresh()`.

- [ ] **Step 1: Option.** Checkbox `showUndiscovered`, label "Show undiscovered flight masters on the planner", tooltip "Show flight masters you haven't discovered on the /flighteta map, greyed out. Their routes aren't known."; `onChange` → `ns.Planner:Refresh()`.
- [ ] **Step 2: Command.** `SLASH_FLIGHTETA1 = "/flighteta"`, `SLASH_FLIGHTETA2 = "/feta"` → `ns.Planner:Toggle()`.
- [ ] **Step 3: Window** (`FlightETAPlanner`, `ButtonFrameTemplate`, movable, `UISpecialFrames` for Esc; title "FlightETA"):
  - Top: two tab-style buttons, one per continent; switching clears start and destination.
  - Left: a map canvas. Tiles from `C_Map.GetMapArtLayers(mapID)[1]` and `GetMapArtLayerTextures(mapID, 1)`, laid out `ceil(layerWidth/tileWidth)` × `ceil(layerHeight/tileHeight)` and scaled so the layer fits the canvas.
  - Pins: one button per `FlightMasters.List(mapID, settings.showUndiscovered)` at `x * canvasW, -y * canvasH`. Start pin green, destination gold, others white, undiscovered desaturated grey. Left-click = destination, right-click = start. Hover: tooltip with name, plus the total from the start (or the not-known text).
  - Default start on open/continent switch: the discovered pin nearest the player's map position (`C_Map.GetPlayerMapPosition(mapID, "player")`), only when the player is on that continent.
  - Route: `route = Routes.Get(ns.data, FlightMasters.Signature(), start, dest)`. Draw `CreateLine` segments between consecutive stops that have pins; skip segments touching a stop with no pin.
  - Side panel (FontStrings): "From → To" header; per `Timings.Parts(ns.data, route, ff)`: `A → B  2:35`, prefix `~` when estimated, suffix ` (span)` for spans, `not timed` when seconds nil, names via `ns.NodeName`, multi-stop spans joined with ` → `; then `Total  2:35` or `Total  not timed yet`; then `With Frequent Flier` / `Without Frequent Flier`.
  - No route: `Route not known yet: open the flight map at <start name>.` Start == destination or nothing picked: a hint "Right-click a flight master to set the start, left-click to set the destination."
- [ ] **Step 4:** Syntax check: `luajit -bl` each new/changed file to /dev/null; `luajit tests/run.lua` passes.
- [ ] **Step 5: README:** a "Route planner" section (command, clicks, where routes come from, the option).
- [ ] **Step 6:** Commit `FlightETA: /flighteta route planner window`.
- [ ] **Step 7: In game (user):** `/reload`, open a flight map at a flight master, then `/flighteta`: pins match the world map, routes from that master show with leg times, Esc closes, option toggles undiscovered pins.
