# KillOnSight design (2026-11-20)

## Intent

Tag players as kill-on-sight (KoS) for yourself, and see the tags of Battle.net friends and guildmates who also run the addon. When a tagged player shows up, their nameplate is impossible to miss and a warning sound plays.

Other people's lists are a **base** you can't change. Your choices about them are an **overlay** on your side only: switch off a whole person, or single entries of theirs.

## Goals

- Tag and untag players (right-click menu on a player, and the window), with an optional **reason**. Every entry records **when it was added**; both travel with the entry, so you see the reason and date on friends' and guildmates' entries too.
- Swap lists automatically with Battle.net friends and guildmates who have the addon, and keep their last copy so their tags still apply after they log off.
- Overlay: turn a source (a person) off or on; turn individual entries of a source off or on. Never changes their list.
- Alert: a highlighted nameplate (thick red border, pulsing glow, plate about 125% bigger, all three adjustable in the options) plus a warning sound with a per-player cooldown (about 60 s) and an on/off switch.
- **Level, class and race** of each KoS player: known from the moment they're tagged from a unit (right-click menu), or from the first sighting when tagged by typed name. Updated on every sighting (level especially). Shared with the entry and with sightings. Names show in class colour; level, race and class appear in the tooltip and window.
- **Sightings:** whenever you see a KoS player, record when and in which zone, and share it with friends and guildmates. Tooltip and window show the latest sighting, e.g. "Last seen: Stranglethorn Vale, 5 min ago by [guildmate]".
- **Sources are kept until you forget them.** No automatic expiry. Each source shows when you last heard from it and has a Forget button.
- Tooltip on a tagged player: "Kill on sight", and for each list they're on: who tagged them (you / source names), the reason and the date added.

## Non-goals

- Targeting. Addons can't target on their own, and a key-bound secure button can't be re-aimed in combat (user's call: skip it).
- Different alert styles depending on whose list a player is on. One look for all.
- Channels other than Battle.net game data and guild (no party, raid, custom channel, or whispers).
- Detection through the combat log or anything other than units the client gives us (nameplates, target, mouseover).

## Anti-goals

- Chat output for results (repo rule). Chat only for brief errors.
- A sound that keeps going off during a fight with the same player.
- Flooding the guild channel: a login in a big guild must not trigger everyone sending full lists.

## Constraints

- Forever only (interface 16001). Every API below needs an in-game check before it's relied on (see the end).
- No third-party libraries. Shared code goes in `shared/Common.lua` (then `scripts/sync-shared.sh`).
- Names are always "First Last" (`ns.UnitFullName`, `ns.MenuFullName`, `ns.SameName`).
- Addon messages: 255 bytes max per message, a per-prefix throttle (roughly a short burst, then about one message a second), blocked while `C_ChatInfo.InChatMessagingLockdown()` is true. Both sides must be online; nothing is stored for offline players.
- Nameplates in instances are forbidden frames; plates whose unit identity is secret can't be read. Those players aren't highlighted.

## Approaches (sync)

- **A. Full list every time.** Send the whole list on login and on every change; answer every login with your full list. Simple and never drifts, but in a big guild one login sets off many full lists, chopped into 255-byte pieces, against a throttle of about one message a second. Slow exactly where it matters.
- **B. Version numbers plus changes (picked).** Each list carries a revision number that goes up with every change. Login sends one short hello with your revision; only peers who are behind ask for a full copy. Each tag or untag goes out as one small add or remove message. Little traffic, new tags arrive within seconds.

User picked B.

## Decided with the user

- Transport: `C_BattleNet.SendGameData(gameAccountID, prefix, data)` to each online Battle.net friend whose game account is in Forever, received as `BN_CHAT_MSG_ADDON`; and `C_ChatInfo.SendAddonMessage(prefix, data, "GUILD")`, received as `CHAT_MSG_ADDON`.
- Sources: Battle.net friends and guildmates with the addon. Someone reached both ways shows up once.
- Overlay per source and per entry, as above.
- Alert: plate border + pulse + 125% size, warning sound with cooldown. No targeting.
- Reason and date added on every entry, shared with the entry.
- Sightings recorded and shared.
- Sources kept until the user presses Forget.

## Design

### Identity

Each install makes a random **owner ID** once (account-wide saved variable) and sends it with every message. Sources are keyed by owner ID, not by character, so:
- a friend reached through Battle.net and through the guild merges into one source;
- a player's alts share one list (the list is account-wide) and show as one source, labelled with the character name it was last heard from.

Anyone can claim any owner ID. That's acceptable for a casual tool; the per-source off switch is the safety valve.

### Saved data (`KillOnSightDB`, account-wide)

- `owner` (ID), `rev` (number), `list`: full name (lower-cased key) → `{ name, reason, added, level, class, race }` (the last three as known when tagged; nil if tagged by typed name and not yet seen). `added` is `GetServerTime()` (seconds) at tagging, so dates from different players' clocks agree.
- `sources`: owner ID → `{ label, rev, list, lastSeen, via = {bnet, guild} }`, the last full copy received.
- `sightings`: full name (lower-cased key) → `{ time, zone, by, level, class, race }` (latest only; `by` is our own name or the sharer's label). Kept only for names on some list; dropped when a name leaves every list.
- `overlay`: owner ID → `{ off = bool, entriesOff = { [key] = true } }`.
- Settings (per `ns.DEFAULTS`): border colour, glow on/off, plate size, sound on/off, sound cooldown.

### Protocol (prefix `KOS1`)

Messages are `|`-separated text. Names and reasons have `|`, `~` and `;` stripped, and reasons are capped in length so an add fits in one message.

- `H|owner|rev|label`: hello. Sent on login (guild, plus each eligible Battle.net friend), and when a Battle.net friend comes online in Forever. On receiving one: if we have no copy or an older `rev`, reply `Q` to that sender. If the hello was a broadcast (not a reply), answer once with our own `H` to that sender only, so the newcomer learns our revision. Our answer is delayed by a small random amount so a guild doesn't answer in lockstep.
- `Q|owner`: "send me your full list" (addressed to `owner`'s sender).
- `F|owner|rev|i|n|entries`: full list, chunk `i` of `n`. Entries are `name~added~level~class~race~reason` joined by `;`. The receiver replaces the stored copy only once all `n` chunks for that `rev` arrive; partial sets are dropped after a timeout.
- `S|owner|name|time|zone|level|class|race`: a sighting by the sender. Sent when we see a KoS player (any list, own or enabled source), at most once per target every few minutes (about 3) from each sender. The receiver keeps it if it's newer than the stored sighting for that name. A received sighting only updates what's shown: no sound, no plate change.
- `A|owner|rev|name|added|level|class|race|reason`, `D|owner|rev|name`: one change. Applied only if `rev` is exactly the stored `rev + 1`; otherwise the receiver sends `Q`.

Answers go back the way the request came: through Battle.net to that game account, or through the guild channel. The guild channel has no single recipient (and whispers are out of scope), so every guild message is a broadcast that all guildmates hear. Rules that keep that from flooding (my call):
- Everyone listens to every guild message for every list, so one full list sent to the guild updates every guildmate who was behind.
- Before sending `Q` on the guild, wait a short random delay; if someone else's `Q` for the same owner, or that owner's `F` at the needed rev, is heard meanwhile, don't send.
- An owner sends a given rev's full list to the guild at most once per minute or so, however many `Q`s arrive.
- Replies to a newcomer's hello are hellos (one short message each), also randomly delayed; a peer whose list the newcomer already has at the current rev doesn't need to answer, but can't know that, so it answers once per newcomer per session.

An outgoing queue sends at most about one message a second per channel (with a small burst allowance), retries on a throttle result, and waits while `InChatMessagingLockdown()` is true. Sightings and single changes go ahead of full-list chunks, and a queued sighting whose time is more than a few minutes old is dropped instead of sent.

Battle.net friends are eligible when their game account is online and in Forever (`wowProjectID` / `clientProgram` matching ours).

### Matching and alert

- A player is KoS if they're on your list, or on an enabled source's list with that entry enabled.
- Checked on `NAME_PLATE_UNIT_ADDED`, `PLAYER_TARGET_CHANGED`, `UPDATE_MOUSEOVER_UNIT`, and again for visible plates whenever any list or the overlay changes. Name from `ns.UnitFullName`, only for player units; secret or missing names are skipped.
- Nameplate: border, pulsing glow and scale following the way `party-plates/PartyPlates/Plates.lua` styles plates (anchoring so it grows evenly; undo when the pooled frame is reused). The generic plate-styling parts move into `shared/Common.lua` and PartyPlates switches to them.
- Level, class, race from `UnitLevel`, `UnitClass` (the class file token, e.g. `WARRIOR`, which is short and language-independent) and `UnitRace` (its file token). Any secret value is left out. A level of `-1` (too high to show, the "??" skull) is stored as such and shown as "??". What's shown is the latest sighting's values, else the entry's.
- Sighting: on a match, record `{ GetServerTime(), current zone name, us, level, class, race }` and queue an `S` message (rate limit above).
- Sound: a loud built-in alert (`SOUNDKIT.RAID_WARNING` is used by Forever's own `Blizzard_RaidWarning`), once per player per cooldown.
- Tooltip: lines on hovering a KoS player.

### Window (`/kos`)

Built like the existing windows (e.g. `vendor-finder/VendorFinder/Window.lua`):
- **My list:** name box + reason box + Add; rows with name (class colour), level, race and class, reason, date added, last seen, remove. Right-clicking a player and choosing "Kill on sight" opens a small prompt for the reason (it can be left empty).
- **Sources:** each person with the addon: label, how they're reached (friend / guild), entry count, last heard; an on/off toggle; a Forget button (deletes their stored list and overlay; they come back the next time they're heard from); expand to see their entries (name, level, race and class, reason, date added, last seen) with a per-entry on/off.

Also a "Kill on sight" / "Remove kill on sight" entry in player right-click menus (`Menu.ModifyMenu("MENU_UNIT_*")`, as `vendor-finder/VendorFinder/Menu.lua` does).

### Tests

Pure logic only: the merge of own list + sources + overlay into "is KoS", and the protocol state machine (applying deltas, revision gaps triggering `Q`, chunk reassembly, message encoding fitting 255 bytes, newer-sighting-wins).

## Left to the builder

- Exact message escaping, reason length cap, chunk timeout, random answer delay.
- Window layout details and options panel contents.
- Exactly which parts of PartyPlates' styling become shared helpers.

## Verify in game before relying on it

1. `C_ChatInfo.SendAddonMessage` on `GUILD` and `CHAT_MSG_ADDON` arrive (no Blizzard caller on Forever), and what `sender` looks like (with or without surname/realm).
2. (Done first, before building on it; the user runs `/run` lines.) `C_BattleNet.SendGameData` and `BN_CHAT_MSG_ADDON` arrive between two Battle.net friends on Forever; what `wowProjectID`/`clientProgram` Forever reports; how `senderID` maps to a game account.
3. Enemy player nameplates give a non-secret `UnitFullName`, `UnitLevel`, `UnitClass` and `UnitRace` in the open world.
4. When `InChatMessagingLockdown()` is true on Forever.
