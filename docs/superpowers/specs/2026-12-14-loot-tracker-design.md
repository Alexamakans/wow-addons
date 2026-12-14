# LootTracker design (2026-12-14)

## Intent

A WoW Forever take on RuneLite's Loot Tracker (Old School RuneScape): every loot
source you open (a mob, a chest, a herb, a fished-up catch, a container item) with
how often you looted it, what it gave, and what that is worth. The user found
RuneLite's version limited in two ways, and those are the point of this one:

- **It keeps everything, forever.** RuneLite keeps recent kills; this keeps all-time
  totals per source and per character, plus the current session.
- **It is searchable** by source name and by item name. Searching an item lists
  every source that dropped it, with how often.

The user asked to dive in without design questions; the calls below are mine.

## Goals

- Record each loot window once per source (corpse/object GUID): the items it held,
  the money you got, and one "loot" (kill) for the source.
- A window (`/lt`): sources on the left (value, loots, search), the selected
  source's items on the right (count, drop chance, average per loot, value).
- Total value from vendor sell price or auction prices (AuctionValue, the repo's
  price addon; through `AuctionValueAPI`).
- All time / This session, and This character / All characters.

## Non-goals

- Kills without a loot window: the combat log is closed to addons on Forever,
  so "loots" counts corpses opened, not kills.
- Other price addons (Auctionator, TSM): none are installed; only AuctionValue.
- Per-loot history (timestamps of each drop), time-range filters, charts.
- Group-loot rolls and items handed out by a loot master.

## Anti-goals

- Chat output for results.
- Counting the same corpse twice when a loot window is reopened.
- Losing data on `/reload` or logout.

## Approach

Snapshot the loot window when it opens (`LOOT_READY`) instead of counting items as
you take them (`LOOT_SLOT_CLEARED`): drop rates should reflect what dropped, even
if your bags were full. RuneLite also counts drops, not pickups. Money is the
exception: it is the change in `GetMoney()` while the window is open, which is
your share in a group and needs no parsing of "3 Silver" text. Considered and
dropped: parsing loot chat messages (`CHAT_MSG_LOOT`), which says nothing about
the source.

### Sources

| What | Key | Name from |
|---|---|---|
| Creature corpse | `npc:<npcID>` | name cache filled from target, mouseover and nameplates (by GUID), saved per NPC ID |
| Creature, after a spell (Skinning, Pick Pocket, Mining/Herb Gathering on a corpse) | `npc:<npcID>:<spellID>` | as above, plus "(<spell name>)" |
| Game object (chest, herb, vein) | `obj:<entryID>` | the target name of the player's last cast (`UNIT_SPELLCAST_SENT`), else the last world tooltip title |
| Item opened from bags (`LOOT_OPENED` acquiredFromItem) | `item:<itemID>` | the item's name |
| Fishing (`IsFishingLoot()`) | `fish:<zone>` | "Fishing: <zone>" |
| Anything else | `unknown` | "Unknown source" |

The source GUIDs of each slot come from `GetLootSourceInfo(slot)` (guid, quantity
pairs: AoE looting gives several). It has no Blizzard caller on Forever, so it is
guarded: without it, the dead target or mouseover is the source. A spell counts
for a creature source when the player's last successful cast was within 3 seconds
of the loot window and was cast on that unit name.

A GUID is counted once: reopening a corpse adds nothing. Looted GUIDs are kept for
the session, plus a short list saved across `/reload`.

### Data

`LootTrackerDB` (account-wide): `chars[<full name>].sources[key] = { loots, copper,
first, last, items = { [itemKey] = { n = count, k = loots it appeared in } } }`,
`names[key] = label`. Item keys are AuctionValue's (`"<id>"` or `"<id>:<suffix>"`),
now a shared helper. The session is the same shape, in memory.

### Value

Option **Price source**: Vendor, AH low, AH median, AH 7-day median, or Best
(the higher of vendor and AH median after the 5% auction cut). AH choices fall back
to the vendor price when there is no auction data (soulbound items, say). Vendor
prices come from item info and are saved when seen, so the window doesn't depend
on the item cache.

## Left to the builder

Layout details, sort order (value, then loots), the delete-source confirmation.
