# SkyborneNodes design (2026-11-24)

## Intent

Skyborne characters have a racial that is stronger near a node: **Read Leyline** (Alliance, spell 1259705) near a leyline, **Skysight** (Horde, 1259686) near an elemental convergence. The game doesn't show where the nodes are, and the client data has no node locations, because the server places them. SkyborneNodes puts the nodes on the world map: leylines for Alliance, convergences for Horde. It learns them as you play.

SLLCM (CurseForge 1713910) already does this, from a list built into the addon plus a shared chat channel. The user doesn't want to use SLLCM's list. This addon learns only from what its own characters see.

## Goals

- On a Skyborne character, zone maps show pins for the nodes of the character's faction.
- Nodes are learned two ways, both confirmed to work in game:
  - **Hover:** the mouse over a node in the world shows a tooltip whose first line is readable (`Elemental Convergence`, seen 2026-11-24). This means a node is within hover range of where you stand.
  - **Racial:** casting the racial and getting the 60-minute buff (**Attuned** 1259691 for Alliance, **Charged** 1270893 for Horde) means you stand within about 30 yd of a node. SLLCM measured 24 yd yes, 30 no.
- The same node seen from different places is one pin (see Dedupe).
- Learned nodes are shared by every Skyborne character of the same faction on the account.

## Non-goals

- SLLCM's location list, and any built-in list.
- Sharing with other players (addon channels, SLLCM's protocol).
- Minimap pins, and reading minimap icon tooltips (they're secret on Forever).
- Pins on continent and world maps: zone maps only.
- Tracking when nodes are up or have moved (no "last seen" fading or expiry).

## Anti-goals

- Chat output for results (repo rule). Chat is for brief errors only.
- Two pins for one node seen from opposite sides, as a habit. Some of this is unavoidable until a racial cast settles it, but it must not be the normal outcome.
- Tainting the world map. Use only a data provider and a pin template, like Blizzard's own map code.

## Constraints and verified facts

- Hover: `GameTooltipTextLeft1:GetText()` is a plain string for world objects, and `UnitExists("mouseover")` is `false` for the node, so it's a game object, not a unit. Checked on Horde only; the Alliance object's tooltip name is not known yet.
- Minimap icon tooltips are secret (2026-11-24).
- No addon API gives the distance to a game object. Unit range functions need a unit.
- `UnitPosition("player")`, `C_Map.GetBestMapForUnit` and `C_Map.GetPlayerMapPosition` are readable in the open world. The player's own `UNIT_SPELLCAST_SUCCEEDED` spell IDs are readable in combat. Auras are secret in combat (`C_Secrets.ShouldAurasBeSecret()`), so a racial cast in combat is checked when combat ends.
- No addon in this repo puts pins on the world map yet. `MapCanvasDataProviderMixin`, `MapCanvasPinMixin`, `WorldMapFrame:AddDataProvider` and `C_Map.GetMapPosFromWorldPos` exist in Forever's UI source. SLLCM (Forever, 85k downloads) draws pins this way, which is evidence but not proof from this repo.

## Approaches

1. **Hover + racial, with circles that overlap (picked).** Each sighting is a circle around where you stood. A node is the area where its circles overlap. Works today with what's verified.
2. **SLLCM's list + hover + racial.** Rejected by the user: no SLLCM data.
3. **Add SLLCM's shared channel.** Rejected: about 50 KB of code working around Forever's throttled, greyed-out custom channels, a protocol someone else controls, and it needs SLLCM's network.
4. **Dedupe by the object's GUID.** Exact if `GameTooltip:GetTooltipData().guid` is readable and stays the same for a node. Not tested yet; the user tests it later. If it works, it replaces the merge rule below, and the circles still decide where the pin goes. Build so that swap is easy: keep "which node is this sighting?" in one function.

## Data

Account-wide SavedVariables, kept apart from the settings (e.g. `SkyborneNodesDB`):

```
nodes[faction] = list of {
  instance = <UnitPosition instance ID>,
  obs = { { x, y, r, kind = "hover"|"racial", t = <server time> }, ... },
  px, py,     -- cached pin position (world yards)
  confirmed,  -- has a racial observation
}
```

- Positions are world coordinates in yards from `UnitPosition("player")`, not zone coordinates. It returns `y, x, z, instanceID`, in that order. FlightETA uses it, see `flight-eta/FlightETA/Flight.lua`. Distances are then plain yards, and a node near a zone border is one node. Pins convert to the shown map with `C_Map.GetMapPosFromWorldPos` and show when they land inside the map (0..1).
- `faction` is `UnitFactionGroup("player")`.
- Skyborne means race ID 95 or 96 (`select(3, UnitRace("player"))`, ChrRaces rows 95 High Order and 96 Windshaper). On any other race, the addon records nothing and shows no pins.

## Learning

**Hover.** About every 0.2 s while `GameTooltip` is shown, the mouse isn't over the minimap, and `UnitExists("mouseover")` is false: read the first line. If it's the faction's node name, that's a hover. This is the same check as the in-game test that worked. A `TooltipDataProcessor` post-call is not proven for world objects; the builder may add it only after checking it in game. Count a hover once each time the tooltip starts showing the node, not on every poll. Ignore a hover within 10 yd of an earlier hover observation of the same node.
- Node names: Horde `Elemental Convergence` (verified). Alliance is unknown: guess `Leyline` and say this needs checking in game. Keep the names in one table.
- Radius `r` = the hover range (see below).

**Racial.** On the player's `UNIT_SPELLCAST_SUCCEEDED` for 1259705 or 1259686, note the position and time. Look for the buff (Attuned 1259691, Charged 1270893) with `C_UnitAuras.GetPlayerAuraBySpellID`. Count it only if it's fresh (`expirationTime - duration >= cast time - 1`) and long (duration ≥ 60 s). The short 5-second buffs from a cast away from a node (Energized 1270842, Elemental Blessing 1259688) don't count. Retry a few times over about 2 s. If auras are secret (combat), keep the cast and check when `PLAYER_REGEN_ENABLED` fires. If it finds the buff, add an observation with `r` = 30.

**Hover range.** Default 80 yd, stored in settings. The addon learns a better value: when a racial observation joins a node that has hover observations, it stores the distances from those hovers to the racial spot. With at least 5 samples, the range is the largest sample + 10 yd, never below 40 or above 150. Observations keep the `r` they were recorded with. The node's area is worked out again whenever the range changes.

## Dedupe

All in one function, `Match(faction, instance, circle) -> node or nil`, so a GUID can replace it later.

1. A node's **area** is where all its circles overlap. Its **pin** goes at the point in that area farthest from the area's edge. If the circles don't overlap at all (bad data), the pin goes where the overlap fails least. A grid search over the smallest circle (4 yd steps, then 1 yd around the best point) is accurate enough. It only runs when an observation is added.
2. A new circle **joins** a node when the node's circles plus the new one still overlap somewhere. If several nodes qualify, it joins the one whose pin is nearest the new circle's centre. Otherwise it starts a new node.
3. **The racial wins.** A racial circle that overlaps a node's area joins it. A hover circle that qualifies for both a confirmed node and an unconfirmed one joins the confirmed one.
4. Keep each node to at most 20 observations: all racial ones, plus the newest hovers.

A known weakness: hovers alone can merge two nodes about 70 yd apart into one pin until a racial cast splits them. SLLCM's data shows half of all nodes have a neighbour within about 95 yd. Splitting a node is not handled automatically; the user can forget a pin (below).

## Map pins

- A data provider on `WorldMapFrame` with its own pin template, like Blizzard's map code. Zone maps only.
- Confirmed nodes get a full pin. Unconfirmed ones (hover only) get the same pin dimmed, with a setting to hide them.
- Pin tooltip: the node name, "Confirmed by Read Leyline" or "Confirmed by Skysight", or "Seen nearby (within about N yd)", and the number of sightings.
- Right-clicking a pin opens a menu with **Forget this node**, which deletes the node.
- The pin icon is the builder's call. Use an atlas or texture that renders on Forever. SLLCM uses `MagePortalAlliance`, which is evidence that it works, but check it in game.

## Options and commands

Built with `ns.Options` like the other addons:
- Enabled
- Show unconfirmed nodes
- Pin size
- Hover range (yd), with the learned value shown in the tooltip

`/skyborne` (or a short alias) opens the options, like the other addons' commands. It doesn't print results.

## Layout

`skyborne-nodes/SkyborneNodes/` with `.toc` (Interface 16001, `Common.lua` first), `README.txt`. Next to it: `DEVELOPMENT.md` and `tests/run.lua`. Symlink into the Forever AddOns folder.

## Tests

Pure logic only:
- The area and pin calculation: one circle; two overlapping circles; circles that don't overlap.
- `Match`: joining, starting a new node, the nearest pin winning, the racial winning, and dropping hovers within 10 yd.
- Learning the hover range: the cap, the floor and the minimum sample count.
- A fresh, long buff counts; a short or old buff doesn't.

## Check in game

- The Alliance node's tooltip name (guessed `Leyline`).
- Map pins show at the right place, and the chosen icon renders.
- Racial confirmation, in and out of combat.
- A realistic hover range from the learned samples.
- Later: whether the hover tooltip's GUID is readable and stays the same (it would replace the merge rule).

## Left to the builder

- The pin icon and sizes, and the exact poll rate.
- File split and names, within the repo layout.
- The command name.
