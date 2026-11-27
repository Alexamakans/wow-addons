# PvPLog design (2026-11-25)

## Intent

Keep a record of every world PvP fight the player is in: who was there (enemies and allies, with class, race and level), where it happened, and everything the game lets an addon see while it happened. From that record the addon works out kills, assists and deaths. This first version is **data collection**. Features that use the data (rivalry history, stats, and so on) come later and will be built on what this stores, so the record must be complete and kept raw.

## Goals

- Detect world PvP encounters automatically and store each one.
- Per encounter: start and end time, zone, subzone, map ID and coordinates (at the start, at every kill or death, and at the end).
- **Participants:** every player seen during the encounter, enemy or ally, with name, class, race, level, sex, guild and faction.
- **Event log:** every relevant event the game gives an addon during the encounter, timestamped, in order, with the values as the game gave them. Nothing summarised away.
- **Summary:** kills, assists and deaths for the recording character, derived from the event log. The log stays the source of truth.
- A small `/pvplog` window to see that collection works: a list of encounters, and one encounter's participants and events.

## Non-goals

- Battlegrounds and dungeons (user's call: world PvP only). Inside any instance nothing is recorded.
- Features that use the data (stats, history views, alerts, sharing). Later work.
- Reading the game's combat log or its `WoWCombatLog.txt` file (see Constraints; user picked "addon only").

## Anti-goals

- Chat output for results (repo rule).
- Dropping or rewriting data the game gave: no summarising in place of the raw events, no filtering of participants.
- Losing an encounter to a `/reload` or logout in the middle of it. (Saved data reaches disk only when the client saves it, so a client crash loses what wasn't saved yet; that is accepted, builder's call.)
- Mob fights recorded as PvP.

## Constraints

- Forever only, interface 16001; the client reports build 1.60.1.71091 (2026-11-25).
- Addons can't read the combat log: registering `COMBAT_LOG_EVENT_UNFILTERED` is blocked (`docs/forever-notes.md`). Everything comes from other events and unit functions.
- What is and isn't readable in open-world PvP was measured with a throwaway probe over a day of play and is recorded in `docs/forever-notes.md` ("What addons see in open-world PvP"). In short:
  - Readable: players' GUID, full name, class, race, level, sex, faction, guild, PvP flag, hostility, combat flag (`UNIT_FLAGS` + `UnitAffectingCombat`); `PARTY_KILL` and `UNIT_DIED` GUIDs, resolved with `GetPlayerInfoByGUID`; the player's own `UNIT_SPELLCAST_SENT` (with target full name) and `_SUCCEEDED` spell IDs; `UNIT_COMBAT`'s unit, action and school; the full death recap (`C_DeathRecap.GetRecapEvents()`, last 10 hits with source GUID/name, spell, amount, overkill); `PLAYER_PVP_KILLS_CHANGED` with `GetPVPSessionStats()`; `CHAT_MSG_COMBAT_HONOR_GAIN`; map ID, map coordinates, `UnitPosition`; auras out of combat.
  - Secret: damage amounts in `UNIT_COMBAT`, other players' health, other players' casts (spell ID, cast GUID, `UnitCastingInfo`), aura data in combat. In instances, `PARTY_KILL`/`UNIT_DIED` GUIDs are secret too.
- Names are always "First Last": use `ns.UnitFullName` / `ns.SameName`, never `UnitName` alone. `GetPlayerInfoByGUID`'s name came back as the full name.
- No third-party libraries; shared helpers in `shared/Common.lua`.
- Every value read from the game may be secret: check with `ns.IsSecret` before storing, comparing or using it as a key. A secret value is stored as the string `"<secret>"`.

## Approaches

1. **Addon plus the game's combat log file.** The addon records participants and metadata and turns on `/combatlog`; a script in the repo cuts `WoWCombatLog.txt` into encounters and works out kills and assists from the raw log, optionally writing results back into the saved data while the game is closed. Complete log, but the full data reaches the addon only after running the script outside the game.
2. **Addon only (picked by the user).** Everything is gathered in game from the events and functions addons can still read. No full combat log: damage amounts and other players' casts are not available, assists are inferred.

## Decided with the user

- Addon only; world PvP only.
- Store everything readable during an encounter, unfiltered and raw, plus participants with class, race and level; kills, assists and deaths derived from it.
- Encounter rules, storage, retention and the `/pvplog` window as below (proposed and accepted as a whole, 2026-11-25).

## Design

### Encounter lifecycle

- **Candidate start:** `PLAYER_REGEN_DISABLED` outside an instance (`IsInInstance()` false). A candidate is opened every time; recording into it starts at once. Players seen in the 30 s before the start (a rolling "recently seen" cache) are added as participants.
- **Merge:** if a candidate or encounter ended less than 15 s ago (grace period), re-entering combat continues it instead of opening a new one.
- **End:** 15 s after `PLAYER_REGEN_ENABLED` with no new combat, or right after the player's death once the recap is stored. Entering an instance ends it immediately.
- **Qualifies as PvP** (checked at the end; a candidate that doesn't qualify is discarded) if any of:
  - the player's `UNIT_SPELLCAST_SENT` named a hostile player participant as target;
  - `UNIT_COMBAT` fired on the player's current target while that target was a hostile player (covers melee auto-attacks, which have no cast);
  - a `PARTY_KILL` or `UNIT_DIED` during the encounter involved a hostile player who is a participant;
  - the player's death recap has a `Player-` source GUID;
  - honor was gained (`CHAT_MSG_COMBAT_HONOR_GAIN`) or the honorable kill count rose;
  - `UNIT_COMBAT` fired on the player while a hostile player participant was in combat (`UNIT_FLAGS` / `UnitAffectingCombat` true on them) during the encounter. This catches being attacked by a player you never hit, at the price of recording a mob fight that happens next to an enemy player who is fighting. Builder's call, to check in game.
- **Persistence:** the encounter being recorded lives in the saved table from the start (flagged `open`), so `/reload` and logout keep it. On login, an `open` encounter is closed with its last event time as the end, then qualified like any other.

### Participants

- Seen through: `NAME_PLATE_UNIT_ADDED`, `PLAYER_TARGET_CHANGED`, `UPDATE_MOUSEOVER_UNIT`, `GROUP_ROSTER_UPDATE` (party), plus GUIDs from `PARTY_KILL`, `UNIT_DIED` and the death recap resolved with `GetPlayerInfoByGUID`.
- Keyed by GUID. Fields: name, class (English token), race (English token), level, sex, guild name, faction, first seen, last seen. Level and guild are updated when seen again (the last value wins; first and last seen show the time span).
- Side: `self`, `enemy` (`UnitCanAttack("player", unit)` true or opposite faction), or `ally` (party member, or same faction and in combat (`UnitAffectingCombat`) at any time during the encounter). Same-faction players never seen in combat are kept as `bystander`. The side is stored, not recomputed, because the PvP flag and faction-ness can change.

### Event log

A unit whose GUID is secret (not seen in the open world, but possible) is stored as GUID `"<secret>"` plus the unit token, never becomes a participant, and is deduplicated by unit token instead of GUID.

Each event is one entry with `t` (seconds since encounter start, from `GetTime()`, millisecond precision) and `e` (event name), plus its payload with secret values replaced by `"<secret>"`. The encounter stores its start as server time (`GetServerTime()`), so absolute times can be rebuilt.

Recorded while an encounter is open. This covers every unit the client gives us, mobs included (the user wants nothing stripped; a mob's hits on you are part of the fight, as the death recap shows):
- `UNIT_COMBAT` on every unit token (player, party, target, nameplates, mouseover, focus, and the NPCs among them): unit's GUID, action, flag text, school. The same hit arrives once per unit token that shows the unit (e.g. `nameplate3`, `target`, `softenemy`): store it once per GUID and `GetTime()`.
- The player's own `UNIT_SPELLCAST_SENT` (target name, spell ID), `_START`, `_SUCCEEDED`, `_FAILED`, `_INTERRUPTED`, `_CHANNEL_START/STOP` (spell ID, cast GUID). Also the same events on other players: they are secret today but recorded as they come (unit GUID, `"<secret>"` fields), so the log shows that they cast and when.
- `UNIT_AURA` on every unit token: added spell IDs, names, source unit's GUID and removed instance IDs when readable; when secret, a single entry saying an aura update happened.
- `UNIT_FLAGS` on every unit token: combat and PvP flags.
- `PARTY_KILL` (attacker and target GUIDs), `UNIT_DIED` (GUID), each with the current position.
- `PLAYER_DEAD` with the full death recap (all fields of all recap events) and position.
- `PLAYER_PVP_KILLS_CHANGED` with `GetPVPSessionStats()`, and `CHAT_MSG_COMBAT_HONOR_GAIN` with its text.
- `ZONE_CHANGED`, `ZONE_CHANGED_NEW_AREA` with the new position.
- Position snapshots: at start, every kill or death, the end, and every 10 s in between.

Not recorded: `UNIT_HEALTH` (every other player's health is secret, so it would only say "something changed").

### Summary (derived, stored with the encounter, recomputable from the log)

- **Kills:** `PARTY_KILL` with the player as attacker and a hostile player as target.
- **Assists:** a hostile player participant died (`UNIT_DIED` or `PARTY_KILL` target) during the encounter, the killing blow wasn't the player's, and the player engaged that enemy before the death (a `UNIT_SPELLCAST_SENT` naming them, or `UNIT_COMBAT` on them while they were the target). Whether the honorable kill count went up within 2 s is stored next to each assist as corroboration, not as a condition.
- **Deaths:** each `PLAYER_DEAD`, with the killer taken from the recap's most recent event whose source is a player (else the most recent event's source, which may be a mob).
- The summary function is pure (log in, summary out) so it can be re-run when the rules improve.

### Storage

- `## SavedVariables: PvPLogDB`, account-wide. Each encounter also stores the recording character's GUID and full name.
- `PvPLogDB = { version = 1, encounters = { ... } }`, encounters in start order, each `{ id, recorder, started, ended, open, instance, start position, positions, participants, events, summary }`.
- Kept forever, no limit (user's call). The window shows the total count.

### Window (`/pvplog`)

- Built like the repo's other windows (see `vendor-finder/VendorFinder/Window.lua`, `kill-on-sight/KillOnSight/Window.lua`).
- Left: encounters, newest first: date and time, zone, enemy names (class coloured, shortened if many), K / A / D.
- Right, for the selected encounter: participants grouped by side with level, race, class and guild; under them the event list as readable lines, e.g. `0:03.2  You cast Moonfire on Anumel Infernal`, `0:09.8  Ainìeas Hartford killed by you`, `0:12.0  Death recap: Hammer of Wrath (Alfred Godspoken) 180, overkill 152`.

## Left to the builder

- File split, frame code, how the event list is rendered and scrolled.
- Whether `Detect.UnitInfo`-style unit reading from KillOnSight moves into `shared/Common.lua` for reuse (it's the same need).
- Tests: the encounter state machine (start, merge within grace, end, qualify/discard, reopen after reload) and the summary function, against hand-written event sequences.

## To check in game after building

- Encounters start, merge and end as described in real fights; mob-only fights are discarded.
- Being attacked by a player who doesn't kill you and whom you don't hit still qualifies (only `UNIT_COMBAT` on the player and their presence as a hostile participant show it; if this misses fights, add "a hostile player participant targeted the player", which needs `UnitIsUnit(unit .. "target", "player")` checked first).
- Assist inference against what the honor count says.
- A `/reload` mid-fight keeps the encounter.
- Saved data size after a few days of play.
