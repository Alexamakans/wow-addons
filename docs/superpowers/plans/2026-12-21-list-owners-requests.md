# Plan: shopping lists owned by a character, mailed there by MailStash

Spec: docs/superpowers/specs/2026-12-21-list-owners-requests-design.md. Each task ends with the three "Done means" checks passing and a commit to main.

## Task 1: shared request registry (shared/Common.lua)
- Add `ns.Requests` over global `_G.ForeverItemRequests` (created if missing): `Register(name, order, fn)`, `Changed(name)`, `OnChange(fn)`, `Keep(guid)`, `Sends(guid)`, `ClaimedBefore(name)`.
- `fn()` returns `{ keep = { [guid] = { [itemID] = {count, reason} } }, sends = { {from, to, toName, itemID, count, reason} } }`. Results are cached per source and refreshed only on `Changed`. Listeners are debounced to the next frame.
- Tests in shared/tests/run.lua, written first: the registry is shared between two embedded copies; re-registering replaces a source; Keep adds up counts and keeps the first source's reason; ClaimedBefore counts only earlier sources (keep plus sends-from).
- Document it in shared/README.md, then run scripts/sync-shared.sh.

## Task 2: CraftPlanner registers "Craft queue" (order 10)
- State.lua: build keep from `byChar[guid].fromBags` ("queued for crafting") and sends from `byChar[guid].sends` ("for crafting", with toName). Call `ns.Requests.Changed` after every recompute. CraftPlannerAPI stays as it is.

## Task 3: MailStash reads the registry
- Run.lua (Needed, Reserved, Sends, the OnChange hook), Bank.lua and Panel.lua: switch from CraftPlannerAPI to `ns.Requests`. Show the Requested section when any source is registered.
- Show each Requested row's reason ("for list Raid mats"). Kept reasons come from the sources.
- mail-stash tests: existing tests still pass. New test: Reserved merges two sources.

## Task 4: AuctionValue allocation (pure, new file Claims.lua)
- `Claims.Allocate(lists, holdings, claimedBefore, soulbound) -> { keep, sends, covered }`. `covered[listName][key]` = {own, incoming = { [guid]=n }}.
- Rules: owned lists in order, Show at AH or not. Each line takes from the owner's free stock first, then from other characters, the one with the most free stock first. Soulbound and quest items, and random-suffix lines, take only from the owner. Unowned lists are skipped.
- Tests, written first: what earlier sources claimed is left alone; a higher list wins; the owner's stock goes first; soulbound items are never sent; a hidden list still claims; a suffixed line never sends.

## Task 5: AuctionValue wiring and UI
- Lists.lua: `SetOwner(name, guid)` (nil = Nobody). List view bottom bar: a "For:" dropdown (Nobody, plus GlobalInventoryAPI.Characters(), else just you).
- Register "Shopping lists" (order 20). Recompute when lists or GlobalInventory change, or when another source fires `Changed` (but not on our own `Changed`, so it can't loop).
- Have and the AH panel: an owned line uses `covered`. Unowned lines keep `ListRows` as today, after subtracting what the owned lists took from you. The Have tooltip says where the items are coming from.

## Task 6: docs and changelog
- README.txt and DEVELOPMENT.md for AuctionValue, MailStash and CraftPlanner, including the untested-in-game items. Add AuctionValue and MailStash entries under CHANGELOG.md `## Unreleased`.
- Update memory notes (shopping-lists-status).

## Review focus
- No request loops: one source's `Changed` must not make two sources keep re-triggering each other.
- An item in flight (sent, sitting in the owner's mail) is counted once, not requested again.
- A list owner who is on another realm or faction, or was deleted, is treated as unowned.
