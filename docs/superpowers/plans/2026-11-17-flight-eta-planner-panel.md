# FlightETA Planner Panel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Replace the planner's wall-of-text panel with a glanceable header, Frequent Flier link and stop timeline, plus leg-time labels on the map.

**Architecture:** The data the panel shows is built by a new pure module (`PlannerModel.lua`, tested offline) from `Timings.Parts`, `Timings.Trip` and `Routes.Cost`, which gain a reason for each estimate. `Planner.lua` only renders the model.

**Tech Stack:** Lua 5.1, luajit offline tests.

**Spec:** `docs/superpowers/specs/2026-11-17-flight-eta-planner-panel-design.md`

## Global Constraints

- No change to what is saved, to routes or to timings.
- Game text ASCII only (no arrows). Check and cross: `Interface\RaidFrame\ReadyCheck-Ready` / `ReadyCheck-NotReady`. Link: `C_Spell.GetSpellLink(1225490)`. Money: `GetMoneyString(copper, true)`.
- Done means `luajit shared/tests/run.lua` (repo root), `luajit tests/run.lua` (flight-eta/) and `scripts/sync-shared.sh --check` all pass.

## Review Focus

- A span part: its timeline row sits between its first and last stop, and the stops it skipped still get rows (Task 2 test).
- An untimed leg among timed ones: total shows "Not timed yet", the timed legs still show (Task 2 test).
- No price seen: no cost text, no error (Task 2 test).
- A name with no comma, or `#1234` for an unnamed stop: short name is the whole name (Task 2 test).
- The hyperlink frame: hovering `[Frequent Flier]` must not error when `GetSpellLink` returns nil (Task 3: fall back to plain text).

---

### Task 1: Reasons for estimates

**Files:** Modify `flight-eta/FlightETA/Timings.lua`, `flight-eta/FlightETA/Routes.lua`; Test `flight-eta/tests/run.lua`

**Interfaces — Produces:**
- Each `Timings.Parts` part gains `why`: `"ff"` (converted Frequent Flier status), `"reverse"` (other direction, possibly also converted) or nil. `estimated` unchanged.
- `Routes.Cost(route, guid, ff)` returns a third value `why`: `"other"` (another character's price, maybe also converted), `"ff"` (own price, converted), or nil.

- [ ] Step 1: tests `timings: parts say why an estimate is one` (same-status leg why nil; other-status leg why "ff"; reverse-only leg why "reverse") and extend the cost test (`select(3, R.Cost(...))` = nil / "ff" / "other").
- [ ] Step 2: run → FAIL.
- [ ] Step 3: implement.
- [ ] Step 4: run → PASS; commit `FlightETA: say why a time or price is an estimate`.

### Task 2: Panel model

**Files:** Create `flight-eta/FlightETA/PlannerModel.lua` (pure; in `.toc` before `Planner.lua`); Test `flight-eta/tests/run.lua`

**Interfaces — Produces (`ns.PlannerModel`):**
- `ShortName(name) -> string`: text before the first comma, trimmed; the whole name without one.
- `Build(a) -> model`, where `a = { startName, destName, route (nodes or nil), parts (Timings.Parts or nil), nameOf = fn(nodeID) -> full name, cost = copper or nil, costWhy, money = fn(copper) -> text }`. Returns:
  - `title` `"Thunder Bluff to Ratchet"`
  - `state`: `"ok"`, `"untimed"` or `"unknown"` (no route)
  - `total`: `"3:37"`, `"~3:37"` when any part is estimated; nil unless ok
  - `cost`: `money(copper)` with `"~"` prefix when `costWhy`; nil without a price. `costTip`: the reason text, or nil.
  - `rows`: alternating `{ kind = "stop", name = short, full = full }` and `{ kind = "leg", time = "1:26" | "~1:26" | "--:--", tip = text or nil }`; for a span, one leg row spanning it, then the skipped stops as stop rows with `skipped = true` (no leg rows between them).
  - Reason texts: ff → "Timed with the other Frequent Flier status, converted."; reverse → "Only timed in the other direction."; span → "Timed together with the next leg (the stop in between wasn't passed close enough to split)."; untimed → "Not timed yet."; cost other → "Another character's price; reputation discounts differ."; cost ff → "Seen with the other Frequent Flier status, converted."

- [ ] Step 1: tests `planner model: ok route`, `planner model: span, untimed leg, no price`, `planner model: short names`.
- [ ] Step 2: run → FAIL.
- [ ] Step 3: implement.
- [ ] Step 4: run → PASS; commit `FlightETA: planner panel model`.

### Task 3: Render the panel and map labels

**Files:** Modify `flight-eta/FlightETA/Planner.lua`, `flight-eta/README.md`

- Header FontStrings: title (GameFontNormal, gold), total (GameFontNormalHuge, white; red-grey `Not timed yet` / `Route not known` for the other states), cost (GameFontHighlightLarge, right-aligned; tooltip from `costTip`), note line (grey, for unknown: "Open the flight map at <start> to learn it.").
- Frequent Flier row: a Frame with `SetHyperlinksEnabled(true)` holding a FontString `link .. " " .. icon` (`|TInterface\RaidFrame\ReadyCheck-Ready:14|t` or `NotReady`); `OnHyperlinkEnter` → `GameTooltip:SetOwner; SetHyperlink(link); Show`, `OnHyperlinkLeave` → hide. Plain "Frequent Flier" text if `GetSpellLink` is nil.
- Timeline: pooled row frames, 18 px each; stop rows: a small dot texture + short name (skipped stops grey); leg rows: a 2 px vertical line + right-aligned time (grey for `--:--`), mouse-over tooltip from `tip`; stop rows' tooltip is `full`.
- Map: a FontString per drawn line at its midpoint (outlined small font), text = the leg's `time` unless `--:--`.
- Remove the old `panelText`/legend.
- Smoke check (scratchpad) updated to the new panel; window grows to the panel's height.
- [ ] Commit `FlightETA: glanceable planner panel`. Then the three done-checks; list what needs an in-game look.
