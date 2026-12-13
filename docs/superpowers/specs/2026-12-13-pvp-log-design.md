# PvPLog design, revised (2026-12-13)

Supersedes `2026-11-25-pvp-log-design.md` (never built). That design still holds where this one doesn't say otherwise; this one is complete on its own for building.

## Intent

When you hover an enemy player, their tooltip says how your fights with them went: how often you killed them, assisted in killing them, and how often they killed you. Only fights against you count: nobody else's kills are visible to addons anyway.

To get there, the addon records every world PvP fight raw (who was there, your casts, deaths, death recaps, positions) and works kills, assists and deaths out of that record. The rules are inference and will need tuning once seen in real fights; because the raw record is kept, a changed rule recounts every past fight. The user wants as much data kept as the game gives ("more data good").

## Goals

- Tooltip on enemy players with your kills, assists and deaths against them, and when and where you last fought.
- Automatic detection and storage of world PvP encounters (lifecycle as in the 11-25 design, below).
- Raw event log per encounter; kills, assists and deaths derived by a pure function that can be re-run over all stored encounters.
- `/pvplog` window to browse encounters (as in the 11-25 design).

## Non-goals

- Battlegrounds, dungeons, duels: nothing is recorded inside an instance; duels end without a death event.
- An enemy's K/D against anyone else (not visible to addons).
- Importing PvPProbe's history (partial, and recorded with a different event set). Counting starts when PvPLog is installed.
- Sharing with friends or guild.

## Anti-goals

- Chat output for results (repo rule).
- Dropping raw data in favour of the tallies: the tallies are always recomputable from the log.
- Mob fights recorded as PvP.
- Losing an encounter to `/reload` or logout.

## Constraints

- Forever only (interface 16001). The combat log is blocked for addons. What is readable in world PvP is in `docs/forever-notes.md`, "What addons see in open-world PvP"; the parts this design leans on:
  - `UNIT_DIED` (GUID) fires readable for any player dying near you, in the open world; `PARTY_KILL` (attacker, target) only for kills by you or your party. Both are secret in instances.
  - `C_DeathRecap.GetRecapEvents()` on `PLAYER_DEAD`: your last 10 hits taken (the game's limit), each with `sourceGUID` and `sourceName`. Enemy players appear as `Player-...`, their pets as `Pet-0-...` (no owner given).
  - Your own `UNIT_SPELLCAST_SENT` gives the target's full name and the spell ID, readable in combat.
  - `UNIT_COMBAT` gives unit and action, not who caused it.
  - Players' GUID, full name, class, race, level, faction, `UnitCanAttack` are readable on nameplates, target and mouseover.
- Names are "First Last": `ns.UnitFullName`, `ns.SameName`. Every game value may be secret: check with `ns.IsSecret`, store secrets as `"<secret>"`.
- No third-party libraries; shared helpers from `shared/Common.lua`.

## Approaches

1. Small addon keeping only per-enemy tallies. Quick, but a wrong rule can't be fixed for past fights.
2. Add K/D to KillOnSight. Reuses its tooltip and unit code, but mixes a separate concern into a tagging/sharing addon.
3. **Picked by the user:** build PvPLog (raw encounter recording) with the K/D/A tooltip as its first feature. Biggest, but rules can be tuned and history recounted, and it keeps the most data.

## Decided with the user

- K/D is only against you: your kills of them, their kills of you.
- **Deaths:** every enemy player who hit you counts, not just the killing blow. Beyond the death recap (10 hits), also every enemy player seen targeting you while in combat shortly before the death ("more data good").
- **Kills:** every enemy player you damaged who then died, whoever landed the killing blow.
- **Assists:** an enemy died whom you didn't damage, but you healed or buffed their killer (or, where the killer can't be known, a friendly player fighting in that encounter). The broader inferred rule was accepted over "party killers only".
- Approach 3.

## Design

### Encounters (unchanged from 11-25 unless stated)

- Candidate opens on `PLAYER_REGEN_DISABLED` outside instances; players seen in the previous 30 s join as participants. Re-entering combat within 15 s of the end continues the encounter. Ends 15 s after `PLAYER_REGEN_ENABLED`, at once on entering an instance, and after the player's death once the recap is stored.
- Qualifies as PvP if any of: your cast or auto-attack on a hostile player, a hostile player participant died, a `Player-` source in your recap, honour gained, or an enemy player was seen targeting you while in combat. Non-qualifying candidates are discarded. (My call: the 11-25 rule "hit while a hostile player participant is in combat" is dropped, because it records mob fights next to an enemy; the targeting rule covers the same case. If targeting turns out secret in game, bring the old rule back.)
- The open encounter lives in the saved table (`open = true`), so it survives `/reload`; on login an open one is closed at its last event and qualified. Nothing is recorded until the first `PLAYER_ENTERING_WORLD` of a client session; there a saved open encounter continues (stamps rebased from its server-time start) only if it isn't a login, it was recorded by the same character and its last event is under 60 s old; otherwise it is closed at its last event. Carry and late kills only use encounters recorded by the same character.

### Late events (new)

An enemy can die after your encounter ended (a DoT, or an ally finishing them). Engagements and help are kept in a rolling memory for the **credit window, 2 minutes** (constant, my call). A `UNIT_DIED`/`PARTY_KILL` of an enemy you engaged or that falls under the assist rule, arriving after the encounter closed but inside the window, is appended to that encounter's log (the encounter is reopened for it, or the event is added with its time; builder's call). The rolling memory lives in the saved table, so a `/reload` inside the window doesn't lose it.

### What is recorded (additions to the 11-25 event list)

The 11-25 event list stays (casts, `UNIT_COMBAT`, auras, flags, kills, deaths, recap, honour, zone changes, positions). Added:

- **Targeting you:** while an encounter is open, every hostile player unit (nameplates, target, mouseover, focus) whose target is you (`UnitIsUnit(unit .. "target", "player")`) while in combat (`UnitAffectingCombat(unit)`), recorded as `TARGETING_YOU` with the GUID, at most once per GUID per few seconds. Sources: `UNIT_TARGET` on those units and a periodic scan (builder's call on rate). **Unverified in game: whether another player's target is readable in combat.** Built anyway (my call): if it's secret, the addon records that (`TARGETING_YOU` with `"<secret>"`), the rule never fires, deaths are credited from the recap only, and the dropped qualifier above comes back.
- **Help given:** your `UNIT_SPELLCAST_SENT` whose target is a friendly player (not hostile, a player) is recorded as help. Casts with no target name (area heals and buffs) can't be attributed and give no help.
- **Auto-attack engagement:** `UNIT_COMBAT` on a hostile player who is your target counts as your damage only while your melee or ranged auto-attack is active. The way to tell that (`IsCurrentSpell`/`IsAutoRepeatSpell` or the `PLAYER_ENTER_COMBAT`/`START_AUTOREPEAT_SPELL` events) must be checked against Forever's UI source first and verified in game.

### Derived summary (pure function, replaces the 11-25 rules)

Per encounter, for each enemy player (by GUID):

- **Engaged:** you cast a spell on them (`UNIT_SPELLCAST_SENT` with their full name; a hostile target makes any cast an attack), or the auto-attack rule above, within 2 minutes before their death.
- **Kill:** an enemy died (`UNIT_DIED` or as `PARTY_KILL` target) and you engaged them. Store whether the killing blow was yours (`PARTY_KILL` with you as attacker) as extra detail.
- **Assist:** an enemy died, you did not engage them, and within 2 minutes before the death you helped either the known killer (a `PARTY_KILL` attacker) or any friendly player who was in combat in that encounter.
- **Death:** each `PLAYER_DEAD` credits every enemy player found in the recap's `sourceGUID`s, plus every enemy logged as `TARGETING_YOU` in the 2 minutes before it. Each enemy counts once per death. Pets in the recap can't be tied to an owner and credit nobody.
- The credit window means: any engagement or help in the 2 minutes before the death counts, not only the latest.
- Help: casts on yourself never count (you are not the killer unless you engaged, which is a kill). When the killer is known (a `PARTY_KILL` attacker), only help given to that player counts; when it isn't (enemy deaths outside your party, which is most), help to any friendly player in combat in that encounter counts.
- Duels are not counted: Forever, like Classic, lets you duel only your own faction (to confirm), and tallies only ever count enemy-faction players.
- An enemy dying twice in one encounter (after a resurrection) gives two separate results.

The per-enemy tallies used by the tooltip are a cache built from all encounters' summaries, rebuilt in full whenever the summary rules' version number changes, and updated incrementally when an encounter closes.

### Tooltip

On a unit tooltip for an enemy player (hostile, `UnitCanAttack` true or opposite faction) whom you have any history with (format decided by the user: kills/deaths/assists in that order):

```
K/D/A: 3/5/1
Last fought 2 days ago, Feralas
```

Nothing is added for enemies with no history. Counts are summed over all your characters (my call: the account is "you"; every encounter stores its recorder, so a per-character view can be added later). Added with `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, ...)`, as KillOnSight does.

### Storage

`PvPLogDB = { version, rulesVersion, encounters = {...}, tallies = { [guid] = { name, class, race, kills, killingBlows, assists, deaths, lastFought, lastZone } } }`, account-wide, kept forever.

### Window

`/pvplog` as in the 11-25 design: encounter list (date, zone, enemies, K / A / D), and for the selected one its participants and readable event lines.

## Left to the builder

- File split, frame code, event list rendering, scan rate for targeting.
- Whether to move KillOnSight's unit reading (`Detect.UnitInfo`) and tooltip helpers (`ns.ClassColored`, `ns.InfoText`) into `shared/Common.lua`.
- Tests: encounter state machine (start, merge, end, discard, reopen after reload, late events) and the summary function on hand-written event sequences, covering each rule above.

## To check in game after building

- Whether an enemy's target (`unit .. "target"`) is readable in combat.
- The auto-attack check.
- Kills, assists and deaths against what actually happened, in a few real fights; whether assists over-credit in busy fights.
- Late kills (enemy dies to your DoT after the encounter ended).
- Saved data size after a few days.
