# SkyborneNodes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Forever addon that learns Skyborne nodes (leylines for Alliance, elemental convergences for Horde) from hovers and racial casts, and pins them on zone maps.

**Architecture:** The pure logic is in `Geometry.lua` (circles, pin point) and `Store.lua` (matching, observations, hover range), tested offline. `Learn.lua` turns game events into observations. `Pins.lua` + `Pins.xml` draw them through a world map data provider.

**Tech Stack:** Lua 5.1 (WoW), XML pin template, luajit for tests. No libraries.

**Spec:** `docs/superpowers/specs/2026-11-24-skyborne-nodes-design.md`

## Global Constraints

- Interface `16001`. `Common.lua` first in the `.toc`, copied by `scripts/sync-shared.sh`, never edited in the addon folder.
- No chat output for results. `ns.Print` only for the status line and brief errors, like the other addons.
- Spell IDs: Read Leyline 1259705, Skysight 1259686, Attuned 1259691, Charged 1270893. Skyborne race IDs 95, 96.
- Node names: Horde `Elemental Convergence` (verified), Alliance `Leyline` (a guess, to check in game).
- Racial circle radius 30 yd. Hover range: default 80, learned as the largest sample + 10 once there are 5 samples, kept between 40 and 150.
- Zone maps only (`Enum.UIMapType.Zone`).
- Positions: world coordinates from `C_Map.GetWorldPosFromMapPos(mapID, C_Map.GetPlayerMapPosition(mapID, "player"))`, the way VendorFinder's `Position.Unit` does it (proven in game). `continent` is the node's `instance`. Pins go back through `C_Map.GetMapPosFromWorldPos(instance, CreateVector2D(x, y), mapID)`. This gives the same axes both ways, so there's no `UnitPosition` y/x swap.
- **Spec adjustment:** hover observations don't store `r`. They use the current hover range when the pin is worked out, so pins are always worked out again when the range changes. Racial observations use `r = 30`.

## Review Focus

1. **A cast in combat:** the auras are secret, so the cast has to be checked on `PLAYER_REGEN_ENABLED`, not dropped and not an error. Test: `Learn.BuffFresh` called through `pcall` with a secret value counts as "unknown".
2. **Holding the mouse on one node:** this must count as one hover, not one every poll. Test: `Store.Add` ignores a hover within 10 yd of an existing hover on the same node.
3. **Circles that no longer overlap** (the range shrank, or bad data): the pin must still land between them, not nil. Test in Geometry.
4. **A non-Skyborne character, or a faction with no saved nodes:** no errors, no pins, nothing recorded. Covered by the shared load test, plus a `Store` test with an empty faction.
5. **A node in another instance or continent:** it must never match. Test: `Store.Add` with a different `instance`.

---

### Task 1: Scaffold, Geometry

**Files:**
- Create: `skyborne-nodes/SkyborneNodes/SkyborneNodes.toc`: `## SavedVariables: SkyborneNodesSettings, SkyborneNodesData`. Files: Common.lua, Core.lua, Geometry.lua, Store.lua, Learn.lua, Pins.lua, Pins.xml, Options.lua, Commands.lua.
- Create: `skyborne-nodes/SkyborneNodes/Core.lua`: `ns.DEFAULTS = { enabled = true, showUnconfirmed = true, pinSize = 20, hoverRange = 80 }`, plus the constants in `ns.C` (spell IDs, race IDs, `NODE_NAMES = { Horde = "Elemental Convergence", Alliance = "Leyline" }`, `RACIAL_R = 30`).
- Create: `skyborne-nodes/SkyborneNodes/Geometry.lua`
- Test: `skyborne-nodes/tests/run.lua`, in the same style as `zone-info/tests/run.lua` (`test`/`eq`, loads files with `loadfile(path)("SkyborneNodes", ns)`).

**Interfaces:**
- Produces: `ns.Geo.Best(circles) -> x, y, slack`. `circles` is a list of `{x, y, r}`. `slack` is how far the best point is inside every circle (`min_i(r_i - dist)`), at most; `slack >= 0` means they overlap. `ns.Geo.Dist(ax, ay, bx, by)`.

- [ ] **Step 1: Failing tests**: `one circle gives its centre` (`Best({{0,0,30}})` within 1 yd of 0,0, slack ≈ 30); `two overlapping circles` (`{0,0,80}`, `{100,0,80}`: x within 2 of 50, y within 2 of 0, slack ≈ 30); `circles that don't overlap` (`{0,0,30}`, `{100,0,30}`: x within 2 of 50, slack ≈ -20); `small circle inside a big one` (`{0,0,80}`, `{40,0,30}`: within 2 of 40,0).
- [ ] **Step 2:** `cd skyborne-nodes && luajit tests/run.lua`. Expected: FAIL (no Geometry.lua).
- [ ] **Step 3: Implement `Best`.** A grid search maximising `slack(p)`. The search box is the intersection of the circles' bounding boxes. If that's empty, use the box of all centres. Use 4 yd steps, then 1 yd steps within ±4 of the best point, then 0.25 yd within ±1.
- [ ] **Step 4:** Run the tests: PASS.
- [ ] **Step 5:** Commit `SkyborneNodes: scaffold and pin geometry`.

### Task 2: Store (matching, observations, hover range)

**Files:**
- Create: `skyborne-nodes/SkyborneNodes/Store.lua`
- Test: `skyborne-nodes/tests/run.lua`

**Interfaces:**
- Consumes: `ns.Geo.Best`, `ns.Geo.Dist`, `ns.C.RACIAL_R`.
- Produces (`data` is `SkyborneNodesData`):
  - `Store.Init(data) -> data`: sets `data.nodes = { Horde = {}, Alliance = {} }` and `data.samples = {}` if missing.
  - `Store.Range(data, default) -> yards`: the learned hover range, or `default` with fewer than 5 samples.
  - `Store.Circles(node, range) -> circles`: hover observations use `range`, racial ones use 30.
  - `Store.Match(data, faction, obs, range) -> node|nil`: the single place that decides which node an observation belongs to.
  - `Store.Add(data, faction, obs, range) -> node, added` (`added` false when a hover was ignored as a repeat). `obs = { instance, x, y, kind = "hover"|"racial", t }`. Node: `{ instance, obs = {...}, px, py, confirmed }`.
  - `Store.Refresh(data, range)`: works out every pin again.
  - `Store.Forget(data, faction, node)`.

Rules (from the spec):
- **Match:** the candidates are nodes in the same instance whose circles plus the new circle have `Best` slack ≥ −2. A hover prefers confirmed candidates. Then pick the nearest pin. Nil means a new node.
- **Add:** a hover within 10 yd of a hover already in the matched node is ignored (`added` false). Otherwise append it and keep at most 20 observations, dropping the oldest hover first. When a racial joins a node with hovers, append each hover-to-racial distance to `data.samples`, keeping the newest 50. Set `confirmed`, then recompute `px, py`.
- **Range:** with 5 or more samples, `clamp(max(samples) + 10, 40, 150)`.

- [ ] **Step 1: Failing tests:**
  - `first observation makes a node`: pin at the observation.
  - `hovers from two sides merge`: (0,0) and (120,0) with range 80 give one node, pin x ≈ 60.
  - `far hovers make two nodes`: (0,0) and (200,0) give two nodes.
  - `repeat hover ignored`: a second hover 5 yd away gives `added` false, and the node still has 1 observation.
  - `racial confirms and pins tight`: hovers at (0,0) and (120,0), then a racial at (60,10), give one node, `confirmed`, pin within 30 of (60,10).
  - `hover prefers confirmed node`: a confirmed node at (0,0) (racial) and a hover-only node at (90,0), then a hover at (45,0) with range 80, joins the confirmed one.
  - `other instance never matches`
  - `observation cap keeps racials`: a racial at (0,0), then 25 hovers evenly on a 50 yd circle around it (about 12.6 yd apart) give 20 observations, with the racial kept.
  - `range default until 5 samples, then max+10, clamped`: samples {20,30,40,50} give the default 80. Adding 60 gives 70. Samples all 10 give 40. A sample of 300 gives 150.
  - `empty faction`: `Match` on a faction with no nodes returns nil.
  - `forget removes the node`
- [ ] **Step 2:** Run: FAIL.
- [ ] **Step 3:** Implement Store.lua with the signatures above.
- [ ] **Step 4:** Run: PASS.
- [ ] **Step 5:** Commit `SkyborneNodes: node store and matching`.

### Task 3: Learn (hover poll, racial cast)

**Files:**
- Create: `skyborne-nodes/SkyborneNodes/Learn.lua`
- Test: `skyborne-nodes/tests/run.lua` (`BuffFresh` only)

**Interfaces:**
- Consumes: `Store.Add`, `Store.Range`, `ns.settings`, `ns.data` (set in Core's `ns.OnLoaded`: `SkyborneNodesData = ns.Store.Init(SkyborneNodesData or {})`).
- Produces:
  - `Learn.BuffFresh(aura, castTime) -> bool`: true when `aura.duration >= 60` and `aura.expirationTime - aura.duration >= castTime - 1`.
  - `Learn.Active() -> faction|nil`: the faction when enabled and Skyborne (race ID 95/96 from `select(3, UnitRace("player"))`), otherwise nil.
  - `Learn.Position() -> instance, x, y | nil`
  - `ns.OnNodesChanged`: a callback list. Pins register a refresh on it.

Behaviour:
- **Hover:** a `C_Timer.NewTicker(0.2)` while `Learn.Active()` returns a faction. It checks that `GameTooltip:IsShown()`, `not Minimap:IsMouseOver()` and `not UnitExists("mouseover")`. Then it reads `GameTooltipTextLeft1:GetText()`, skipping it if `ns.IsSecret`. It counts a hover only when the text has just changed to the faction's node name (edge-triggered: remember the last text).
- **Racial:** `ns.On("UNIT_SPELLCAST_SUCCEEDED")` with unit `"player"` and spell 1259705/1259686. Note the position and `GetTime()`. Check with `C_UnitAuras.GetPlayerAuraBySpellID` (1259691, 1270893) through `pcall`, at 0.2 s, then every 0.5 s up to 4 tries. If the call errors, or auras are secret (`C_Secrets.ShouldAurasBeSecret()` is true), keep it as pending and check it again on `PLAYER_REGEN_ENABLED`. A fresh buff means `Store.Add` with kind `"racial"`.
- After an `Add` that added something, or a change to the range, call `Store.Refresh` if the range changed, then fire `ns.OnNodesChanged`.

- [ ] **Step 1: Failing tests:** `fresh long buff counts` (duration 3600, started at cast); `short buff doesn't` (duration 5); `old buff doesn't` (started 100 s before the cast).
- [ ] **Step 2:** Run: FAIL.
- [ ] **Step 3:** Implement Learn.lua, and the Core `OnLoaded` data hookup.
- [ ] **Step 4:** Run: PASS.
- [ ] **Step 5:** Commit `SkyborneNodes: learn nodes from hovers and racial casts`.

### Task 4: Map pins, options, commands, docs, install

**Files:**
- Create: `skyborne-nodes/SkyborneNodes/Pins.lua`, `Pins.xml`, `Options.lua`, `Commands.lua`, `README.txt`, `skyborne-nodes/DEVELOPMENT.md`
- Modify: `CHANGELOG.md` only if releases list new addons (check its format).

**Interfaces:**
- Consumes: `ns.data`, `Store.Range`, `Store.Forget`, `Learn.Active`, `ns.OnNodesChanged`.

Behaviour:
- `SkyborneNodesPinMixin = CreateFromMixins(MapCanvasPinMixin)` (global, defined before Pins.xml loads). Pins.xml has a virtual `Frame` `SkyborneNodesPinTemplate` with `mixin="SkyborneNodesPinMixin"`. The icon is the atlas `MagePortalAlliance`, with alpha 0.5 when unconfirmed. Size is `settings.pinSize`. The pin's tooltip gives the node name, "Confirmed by Read Leyline/Skysight" or "Seen nearby (within about N yd)", and "Sightings: n". Right-click opens `MenuUtil.CreateContextMenu` with **Forget this node** (`Store.Forget`, then refresh). Check that `MenuUtil` exists in Forever's UI source before using it; otherwise use `Menu` as TrackedQuestMap does.
- The provider is `CreateFromMixins(MapCanvasDataProviderMixin)`. `RefreshAllData` runs `RemoveAllData` and returns unless `Learn.Active()` gives a faction and the map is a zone map. Otherwise it acquires a pin for each node whose map position is within 0..1, skipping unconfirmed nodes when `showUnconfirmed` is off. `RemoveAllData` releases the pins. Add it on `PLAYER_LOGIN` with `WorldMapFrame:AddDataProvider`, and refresh it on `ns.OnNodesChanged` and on settings changes.
- Options: `enabled`, `showUnconfirmed`, `pinSize` (slider 12–40), `hoverRange` (slider 40–150, step 5; tooltip: "used until 5 hovers are confirmed by the racial").
- Commands: `/skyborne` (`SKYBORNENODES`), modelled on ZoneInfo: status, toggle/on/off, options.
- README.txt: plain text, 78 columns. DEVELOPMENT.md: install, tests, full behaviour, what's untested in game.

- [ ] **Step 1:** Write the files.
- [ ] **Step 2:** `luajit shared/tests/run.lua` from the repo root: PASS (the addon loads, options build, commands run).
- [ ] **Step 3:** `scripts/sync-shared.sh && scripts/sync-shared.sh --check`, and `(cd skyborne-nodes && luajit tests/run.lua)`: all pass.
- [ ] **Step 4:** Symlink `skyborne-nodes/SkyborneNodes` into `~/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/`.
- [ ] **Step 5:** Commit `SkyborneNodes: map pins, options, docs`. Add a memory note on the addon's status.
