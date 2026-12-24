# LeashList Implementation Plan

**Goal:** a movable on-screen list of the mobs chasing you, one row each, with an estimated leash countdown.

**Architecture:** `Leash.lua` is pure timing and list logic (tested). `Track.lua` feeds it from nameplates and events. `List.lua` draws it. `Options.lua` and `Commands.lua` follow ThreatPercent.

**Spec:** `docs/superpowers/specs/2026-12-24-leash-list-design.md`

Built inline in one session, straight on `main` (repo rule).

## Interfaces

- `Leash.Duration(level) -> seconds`; nil or below 1 gives 15.
- `Leash.Restarts(action, school, sinceCast) -> bool`: whether a `UNIT_COMBAT` on a mob restarts timers.
- `Leash.HitsYou(action, school, moving) -> bool`: the same for one on the player.
- `Leash.New()` -> list with `:Join(guid, name, level, now)`, `:See(threats)` (guid -> threat status of every mob in sight), `:Hit(guid, now)` (it and its pack), `:HitYou(now)` (visible mobs attacking you), `:Leave(guid)`, `:Clear()`, `:Rows(now, max) -> { { name, seconds, visible } }`.
- `ns.Track.Refresh()`: re-reads settings, starts or stops tracking. `ns.List.Draw(rows)`, `ns.List.Layout()`.

## Tasks

- [x] 1. `tests/run.lua` then `Leash.lua`: durations, what restarts, ordering, hidden mobs expiring, visible ones staying at 0.
- [x] 2. `Track.lua`: tests with stubbed nameplates for join, leave, death, secret values, instances and leaving combat.
- [x] 3. `List.lua`, `Options.lua`, `Commands.lua`, `Core.lua`, `.toc`; the shared load test passes.
- [x] 4. `README.txt`, `DEVELOPMENT.md`, `README.md` row, `CHANGELOG.md`, `docs/forever-notes.md`, symlink into the game.

## Review focus

- Secret GUID, threat status or level: skipped, never compared.
- The same mob seen as target and nameplate: one row.
- Mobs sharing a name: separate rows.
- A mob dying out of nameplate range: removed through `UNIT_DIED`.
- The list growing or shrinking must not move its top row.
