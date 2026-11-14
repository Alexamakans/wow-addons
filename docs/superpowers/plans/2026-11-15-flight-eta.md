# FlightETA Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A WoW Forever addon that learns flight path times leg by leg from the user's own flights, and shows a trip's ETA on the flight map and as a countdown bar in flight.

**Architecture:** Two pure-Lua modules hold all the logic and are unit-tested offline: `Timings` (saved timings, Frequent Flier conversion, trip ETA) and `Tracker` (splits a flight into legs from position samples, and saves/resumes a flight across logout). Thin game-glue files feed them: `Flight.lua` (route capture, take-off, sampling, logout), `Bar.lua`, `MapTooltip.lua`. Stop positions come from a generated `Nodes.lua`.

**Tech Stack:** Lua 5.1 (WoW client 1.60.1, interface 16001), luajit for tests, Python 3 for the node-table generator. No third-party libraries.

**Spec:** `docs/superpowers/specs/2026-11-15-flight-eta-design.md`

## Global Constraints

- Addon folder `flight-eta/FlightETA/`, `.toc` `## Interface: 16001`, `## SavedVariables: FlightETASettings, FlightETAData`. Symlink into `~/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/FlightETA`.
- `Common.lua` is a copy of `shared/Common.lua` (run `scripts/sync-shared.sh`), listed first in the `.toc`. Use `ns.On`, `ns.OnLoaded`, `ns.Options`, `ns.DEFAULTS`.
- No chat output for results; no third-party libraries.
- Frequent Flier: spell ID `1225490`; speed factor `1.2`.
- Leg check: sample every `0.25` s, accept a stop within `100` yd, a stop is passed once `50` yd beyond the closest approach.
- Keep the last `5` timings per leg/span and Frequent Flier status; use the median.
- Data is account-wide (`FlightETAData`); no sharing between accounts.
- Estimates (converted or reverse timings) are shown with `~`.
- Commit straight to main; minimal tests (core correctness only).

## Review Focus

- `UnitPosition` returning nothing for a moment (a loading screen mid-flight, crossing into a phased area): samples without a position are skipped, never treated as distance 0. Test in Task 2.
- A flight that lands away from its last stop (cut short): the final leg is not recorded. Test in Task 2.
- Two stops in a row missed by more than 100 yd: one span covering all three legs, never a guessed split. Test in Task 2.
- A trip where one leg has only a reverse timing and another has none: ETA nil, not a partial sum. Test in Task 1.
- The countdown running past zero before landing: shows `0:00`, never negative. Test in Task 1.

---

### Task 1: Timings — saved timings and trip ETA

**Files:**
- Create: `flight-eta/FlightETA/Timings.lua`
- Test: `flight-eta/tests/run.lua`

**Interfaces:**
- Produces (`ns.Timings`):
  - `Timings.Init(data) -> data` — ensures `data.legs = {}`, `data.spans = {}`.
  - `Timings.Key(nodes) -> string` — node IDs joined with `">"` (`{12, 4}` → `"12>4"`). A leg is a 2-node key, a span 3+.
  - `Timings.Record(data, nodes, ff, seconds)` — appends to `legs[key]` (2 nodes) or `spans[key]` (3+) under `ff` (`true`→`"ff"`, `false`→`"base"`), keeping the last 5.
  - `Timings.Median(list) -> number|nil`.
  - `Timings.Trip(data, nodes, ff) -> seconds|nil, estimated:boolean` — ETA for a node sequence.
  - `Timings.FormatTime(seconds) -> string` — `"m:ss"`, `"h:mm:ss"` from an hour; negatives give `"0:00"`.

- [ ] **Step 1: Write the failing tests** in `flight-eta/tests/run.lua` (copy the `test`/`eq` harness and `load` helper pattern from `vendor-finder/tests/run.lua`, loading `FlightETA/Common.lua` then the named modules):

```lua
test("timings: median of the last 5, per Frequent Flier status", function()
    local T = load("Timings").Timings
    local d = T.Init({})
    for _, s in ipairs({ 100, 10, 50, 60, 70, 80 }) do T.Record(d, { 1, 2 }, false, s) end
    eq(#d.legs["1>2"].base, 5)            -- 100 dropped
    eq(T.Trip(d, { 1, 2 }, false), 60)
    local t, est = T.Trip(d, { 1, 2 }, true)
    eq(t, 50); eq(est, true)              -- 60 / 1.2
    T.Record(d, { 1, 2 }, true, 40)
    t, est = T.Trip(d, { 1, 2 }, true)
    eq(t, 40); eq(est, false)
    T.Record(d, { 3, 4 }, true, 60)
    eq((T.Trip(d, { 3, 4 }, false)), 72)  -- 60 * 1.2
end)

test("timings: trips sum legs; spans fill missing legs; reverse is an estimate", function()
    local T = load("Timings").Timings
    local d = T.Init({})
    T.Record(d, { 1, 2 }, false, 30)
    T.Record(d, { 3, 2 }, false, 40)       -- only the reverse of 2>3
    local t, est = T.Trip(d, { 1, 2, 3 }, false)
    eq(t, 70); eq(est, true)
    eq(T.Trip(d, { 1, 2, 3, 4 }, false), nil) -- 3>4 unknown: no partial sum
    T.Record(d, { 3, 4, 5 }, false, 90)   -- a span
    eq((T.Trip(d, { 1, 2, 3, 4, 5 }, false)), 160)
end)

test("timings: time format", function()
    local T = load("Timings").Timings
    eq(T.FormatTime(75), "1:15"); eq(T.FormatTime(5), "0:05")
    eq(T.FormatTime(3725), "1:02:05"); eq(T.FormatTime(-3), "0:00")
end)
```

- [ ] **Step 2: Run** `cd flight-eta && luajit tests/run.lua` — Expected: FAIL (`Timings.lua` missing).

- [ ] **Step 3: Implement `Timings.lua`.** `Trip` walks the nodes from index 1. At node i it takes, in order: the leg `i>i+1` for status `ff`; the same leg in the other status, converted (÷1.2 when `ff`, ×1.2 when not; estimated); the reverse leg `i+1>i` by the same two rules (estimated); otherwise the longest span starting at i that matches `nodes[i..j]`, same/converted status (a reverse span is not used). No match → return nil. `estimated` is true if any piece was.

- [ ] **Step 4: Run** `luajit tests/run.lua` — Expected: `3 passed, 0 failed`.

- [ ] **Step 5: Commit** `git add flight-eta && git commit -m "FlightETA: timings and trip ETA"`

### Task 2: Tracker — legs from position samples, save and resume

**Files:**
- Create: `flight-eta/FlightETA/Tracker.lua`
- Test: `flight-eta/tests/run.lua`

**Interfaces:**
- Consumes: nothing from Task 1 (it returns records; the glue saves them with `Timings.Record`).
- Produces (`ns.Tracker`):
  - `Tracker.New(nodes, positions, now) -> tracker` — `nodes` = the trip's node IDs (≥ 2), `positions[nodeID] = { x = …, y = … }` (`ns.Nodes` fits), `now` = `GetTime()` at take-off.
  - `tracker:Sample(now, x, y) -> records` — `x`/`y` may be nil (skipped). Returns a list of `{ nodes = {…}, seconds = n }`, empty most of the time.
  - `tracker:Land(now, x, y) -> records` — the last segment, only if within 100 yd of the final node.
  - `tracker:Remaining() -> nodes` — the node list from the current segment's start to the end (for `Timings.Trip`).
  - `tracker:Elapsed(now) -> seconds` — time since the current segment started.
  - `tracker:Save(now, epoch) -> table` — plain data: `nodes`, `positions` not included, `segStart` (index), `next` (index), `elapsed`, `savedAt = epoch`.
  - `Tracker.Resume(saved, positions, now, epoch, isReload) -> tracker` — segment start = `now - saved.elapsed - (isReload and (epoch - saved.savedAt) or 0)`; closest-approach state reset.

- [ ] **Step 1: Write the failing tests.** Use stops on a straight line: node 1 at (0,0), 2 at (1000,0), 3 at (2000,0), 4 at (3000,0); fly along x at 50 yd/s, sampling every 0.25 s from t = 0.

```lua
test("tracker: legs split at the closest approach to each stop", function()
    -- fly(tracker, fromX, toX, yOffset, t0) samples at 50 yd/s, returns records and end time
    -- at y = 0: passes stop 2 at t = 20, stop 3 at t = 40, lands at stop 4 at t = 60
    -- expect records { {1,2} 20 }, { {2,3} 20 } from Sample, { {3,4} 20 } from Land (±0.1)
end)

test("tracker: a stop missed by over 100 yd becomes a span, twice in a row too", function()
    -- stops 2 and 3 moved to y = 150: records are { {1,2,3,4} 60 } only, from Land
end)

test("tracker: samples without a position are skipped", function()
    -- every 3rd sample passes x = nil, y = nil: same records as the first test (±0.3)
end)

test("tracker: landing away from the last stop records nothing for the last segment", function()
    -- land at x = 2700: Land returns {}
end)

test("tracker: resume after a login pauses; after a reload the gap counts", function()
    -- flown 10 s into segment 1, Save(now = 10, epoch = 1000)
    -- Resume(saved, pos, now = 5, epoch = 1300, false):Elapsed(5) == 10
    -- Resume(saved, pos, now = 5, epoch = 1003, true):Elapsed(5) == 13
end)
```

Write the comments above as real code with `eq` assertions on node lists (joined with `">"`) and seconds (`math.abs(got - want) <= tolerance`).

- [ ] **Step 2: Run** `luajit tests/run.lua` — Expected: the 5 new tests FAIL.

- [ ] **Step 3: Implement `Tracker.lua`.** Constants `MARGIN = 100`, `PAST = 50`. State: `segStart` (index of the node the current segment started at), `next` (index of the stop watched), segment start time, the closest sample `{ d, t }` and its neighbours for the refined time. On each sample with a position: distance in x/y to `nodes[next]`; track the minimum. When `d > minD + PAST`: if `minD <= MARGIN`, emit `{ nodes[segStart..next], t* - segStartTime }`, where `t*` is the vertex of the parabola through the three samples around the minimum, clamped to their time range (the minimum sample's time if a neighbour is missing). Then `segStart = next`, segment start = `t*`. Otherwise (missed) only advance `next`; the segment keeps going, so it becomes a span. Never watch beyond the last node: the final stop is handled by `Land`.

- [ ] **Step 4: Run** `luajit tests/run.lua` — Expected: `8 passed, 0 failed`.

- [ ] **Step 5: Commit** `git commit -am "FlightETA: leg tracking, save and resume"` (add the new file first).

### Task 3: Stop positions table

**Files:**
- Create: `scripts/gen-taxi-nodes.py`, `flight-eta/FlightETA/Nodes.lua`

**Interfaces:**
- Produces: `ns.Nodes[nodeID] = { c = continentID, x = Pos_0, y = Pos_1 }`.

- [ ] **Step 1: Write `scripts/gen-taxi-nodes.py`**: `python3 -I scripts/gen-taxi-nodes.py <TaxiNodes.csv>` writes `flight-eta/FlightETA/Nodes.lua` (header comment naming the source `https://wago.tools/db2/TaxiNodes/csv?build=1.60.1.70790` and the regenerate command; one line per node, sorted by ID, coordinates rounded to 0.1). Skip rows with all-zero positions.

- [ ] **Step 2: Run it** on a CSV downloaded into a fresh scratch directory. Expected: about 100 nodes; `grep -c "^    \[" flight-eta/FlightETA/Nodes.lua` ≈ 100, and node 2 (Stormwind) has `x = -8841` approximately.

- [ ] **Step 3: Commit** `git add scripts/gen-taxi-nodes.py flight-eta/FlightETA/Nodes.lua && git commit -m "FlightETA: taxi node positions from DB2"`

### Task 4: In-game glue — flights, the bar, map tooltips, options

**Files:**
- Create: `flight-eta/FlightETA/FlightETA.toc` (order: Common, Nodes, Timings, Tracker, Core, Flight, Bar, MapTooltip, Options), `Core.lua`, `Flight.lua`, `Bar.lua`, `MapTooltip.lua`, `Options.lua`, `flight-eta/README.md`
- Copy: `flight-eta/FlightETA/Common.lua` via `scripts/sync-shared.sh`
- Modify: `CHANGELOG.md` (add to Version 4 (unreleased): **FlightETA** (new))

**Interfaces:**
- Consumes: `Timings.*` (Task 1), `Tracker.*` (Task 2), `ns.Nodes` (Task 3).
- Produces:
  - `Core.lua`: `ns.DEFAULTS = { showBar = true, mapTooltips = true, barPoint = "TOP", barX = 0, barY = -120 }`; `ns.data` (`Timings.Init(FlightETAData or {})`); `ns.HasFrequentFlier() -> boolean` (`IsPlayerSpell(1225490)` or `C_UnitAuras.GetPlayerAuraBySpellID(1225490)`).
  - `Flight.lua`: `ns.Flight.RouteTo(slot) -> nodes|nil` (via `C_TaxiMap.GetAllTaxiNodes(GetTaxiMapID())` slot→nodeID, the `Current` node as start, and `GetNumRoutes`/`TaxiGetNodeSlot` hops); `ns.Flight.Current() -> { tracker, ff, name } | nil`.
  - `Bar.lua`: `ns.Bar:Show(name)`, `ns.Bar:Set(remaining|nil, elapsed)` (`remaining` nil → `"timing… m:ss"` counting up), `ns.Bar:Hide()`.
  - `MapTooltip.lua`: `ns.TripText(slot) -> "ETA 2:35" | "ETA ~2:35" | "ETA not timed yet" | nil` (nil for the current node).

- [ ] **Step 1: `Core.lua` and `Flight.lua`.**
  - `hooksecurefunc("TakeTaxiNode", slot)`: store `pending = { nodes = RouteTo(slot), at = GetTime() }`.
  - A 0.25 s `C_Timer.NewTicker` while `pending` or a flight exists. When `UnitOnTaxi("player")` turns true within 5 s of `pending`: start `Tracker.New(nodes, positions, GetTime())`, `ff = ns.HasFrequentFlier()`. Past 5 s: drop `pending`.
  - Each tick in flight: `local x, y, _, instance = UnitPosition("player")`. Pass nil when missing or when `instance` isn't the next node's continent. Save each record with `Timings.Record(ns.data, r.nodes, ff, r.seconds)`. Update the bar: `Timings.Trip(ns.data, tracker:Remaining(), ff)` minus `tracker:Elapsed(now)`.
  - `UnitOnTaxi` false → `tracker:Land(...)`, record, hide the bar, clear `ns.data.flight`.
  - `PLAYER_LOGOUT`: in flight → `ns.data.flight = tracker:Save(GetTime(), time())` plus `ff`, `name`.
  - `PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)`: with `ns.data.flight`, check `UnitOnTaxi` for up to 5 s; if flying, `Tracker.Resume(saved, positions, GetTime(), time(), isReloadingUi)`; otherwise clear it.

- [ ] **Step 2: `Bar.lua`.** A StatusBar like AuctionValue's scan bar (`auction-value/AuctionValue/Scanner.lua`, `createButton`): 220×18, text `"<name>  <time>"`, fill = elapsed / (elapsed + remaining), movable by drag, position saved in `barPoint/barX/barY`. Hidden when `showBar` is off.

- [ ] **Step 3: `MapTooltip.lua`.** Modern map: on `ADDON_LOADED` `"Blizzard_FlightMap"` (or at load if already loaded), `hooksecurefunc(FlightMap_FlightPointPinMixin, "OnMouseEnter", function(pin) … pin.taxiNodeData.slotIndex … end)`. Old map: `hooksecurefunc("TaxiNodeOnButtonEnter", function(button) … button:GetID() … end)`. Both add `ns.TripText(slot)` with `GameTooltip:AddLine(text, 1, 1, 1)` and call `GameTooltip:Show()`. Off when `mapTooltips` is off.

- [ ] **Step 4: `Options.lua`.** Checkboxes `showBar` ("Show a countdown bar in flight") and `mapTooltips` ("Show ETAs on the flight map"), and a Button "Bar position" / "Reset" restoring the bar defaults.

- [ ] **Step 5: README** (what it does, Frequent Flier, logout, account-wide data, the `~` meaning, tests) **and changelog entry**.

- [ ] **Step 6: Verify offline.** Run `scripts/sync-shared.sh`, `luajit shared/tests/run.lua` (Expected: all pass, including "FlightETA: loads, builds its options and runs its commands"), and `cd flight-eta && luajit tests/run.lua` (Expected: `8 passed`).

- [ ] **Step 7: Symlink and commit.** `ln -s "$PWD/flight-eta/FlightETA" ".../_forever_/Interface/AddOns/FlightETA"`; `git add flight-eta CHANGELOG.md && git commit -m "FlightETA: flight timing, countdown bar, flight map ETAs"`.

- [ ] **Step 8: In-game checks for the user** (report, don't claim): which flight map opens and whether the ETA line shows; whether `ns.HasFrequentFlier()` is true on a character with the talent; that the distance to the departure stop at take-off is under 100 yd (confirms `UnitPosition`'s first two values match the table's x/y); a logout mid-flight resumes the bar.
