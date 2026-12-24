# LeashList: design

Status: approved 2026-12-24.

## Intent

A fixed list on screen of the mobs chasing you, each with an estimated countdown to when it gives up. It is for reading the general situation, not for watching one particular mob.

## Decided by the user

- A static list that can be moved, not timers on nameplates.
- One row per mob: name and seconds. No bars, no summary line, no merging of same-named mobs.

## Approaches considered

- Summary number plus merged rows: quicker to read, but more on screen.
- **One row per mob, without bars (chosen).**
- Summary only: smallest, but hides which mob holds you in combat.
- Using Leash Helper Forever (MIT): the user wants their own. No code is taken from it.

## The list

    Defias Bandit   9.4
    Defias Bandit   9.4
    Defias Mage     6.1
    Young Wolf      1.8

- Most time left on top, so the top row says how long to keep running. Ties keep the order the mobs joined, so rows don't jump.
- One decimal. Coloured smoothly from green (10 s or more) through yellow (5 s) to red (0). (Changed by the user after the first build.)
- A mob without a nameplate (out of range) stays, dimmed, until its time runs out.
- A visible mob that is still on you at 0 stays, showing 0: the estimate was short.
- Moved in Edit Mode through `ns.EditMode.Add`. Hidden when nothing is chasing you.
- Options: enable, text size, most rows shown (default 10).

## Timing rules

The game exposes no leash timer: this is an estimate.

- Length by mob level (published Classic values, unverified on Forever): 1-29 11 s, 30-39 12 s, 40-44 13 s, 45-49 14 s, 50+ 15 s. Unknown level: 15 s.
- A mob joins when its nameplate unit is a living NPC and `UnitThreatSituation("player", unit)` is non-nil.
- Restarts: a hit on the mob (`UNIT_COMBAT`: `WOUND`, `RESIST`, `IMMUNE`, `ABSORB`, `BLOCK`), and a physical hit on you while you stand still (`IsPlayerMoving()`).
- Doesn't restart: `MISS`, `DODGE`, `PARRY`, hits on you while moving, and likely damage-over-time ticks (non-physical `WOUND` more than 2.5 s after your last harmful cast).
- A hit on a mob restarts it and its pack: listed, visible mobs that joined within 1 second of each other. Separate pulls keep their own timers. (Changed 2026-12-24 after the user questioned linking: Wowhead's hardcore guide and a Blizzard note quoted on the forums say groups that enter combat together share a leash; nothing says separate pulls do. Not checked on Forever.)
- A hit on you restarts every visible mob you have aggro from (`UnitThreatSituation` 2 or 3), as the game doesn't say which one hit.
- A mob leaves when it dies, when it is visible and no longer has you on its threat list, or when it is out of sight and its time is up. Leaving combat clears the list.
- Off in instances: normal mobs there generally don't leash, and unit identities are secret.

## Known limits

- `UNIT_COMBAT` doesn't say who hit: other players' hits restart the timer too.
- Mobs without a nameplate are never added, and hits on them aren't seen.
- Mobs near their spawn point don't give up, and an addon can't see that.
- Packs are guessed from when mobs joined: a pack split with area damage, or two pulls within a second, count as one.
- Crowd control isn't handled in this version.

## To check in game

1. The time from last hit to the mob turning back, at a few mob levels.
2. Whether hitting one mob of a pack restarts the rest, and that it doesn't for separate pulls.
3. Whether being hit while running restarts it (Warcraft Tavern says the first melee hit after a chase does, even mounted; other guides say only while standing still).
4. Whether `UnitThreatSituation` stays readable in open-world combat, and goes nil when a mob turns back.

If a check disproves a rule, the rule changes. Results go in `docs/forever-notes.md`.

## Left to the builder

Fonts, spacing, default position, file split. Pure timing logic gets minimal tests.
