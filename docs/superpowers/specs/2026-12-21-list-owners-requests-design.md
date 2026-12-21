# Shopping lists owned by a character, mailed there by MailStash

## Why

AuctionValue's shopping lists are account-wide, and **Have** counts only the
logged-in character. The user buys things for a particular character (often
on another one, and AH purchases arrive in the mail), and wants MailStash to
get them to that character the way it already does for CraftPlanner's craft
queue. Today MailStash knows nothing about lists, so a Mail items run can send
list items off to the bank alt instead.

## Goals

- A list can **belong to a character** (its owner). Unowned lists behave
  exactly as today.
- An owned list's needs are met from **anything any of your characters holds**
  (realm + faction group), like the craft queue, except what is **already
  claimed**: claims are handed out once, **craft queue first, then lists top
  to bottom** (the order AuctionValue already adds needs up in).
- On a character holding claimed items, MailStash:
  - keeps them out of the stash run (under Kept, "for list <name>"), and
  - lists them under **Requested** for the owner: **Send requested** mails them
    and **Withdraw requested** takes them out of the bank first.
- On the owner, the items it holds for its own lists stay put ("for list
  <name>").
- The AH Shopping panel and the list view show, for an owned list, what the
  owner is still missing after everything claimable on any character.

## Non-goals

- No per-list "draw from" filter (the user picked "anything any character
  holds").
- CraftPlanner's own allocation does not change: it comes first and never
  looks at lists.
- Unowned lists claim nothing on other characters.

## Anti-goals

- Asking a character to send something an earlier claim (the queue, or a list
  higher up) already counts on. Double requests are the failure that matters.
- MailStash or AuctionValue stopping working without the others: each addon
  must still work alone.

## Constraints

- Cross-character holdings come from **GlobalInventory**
  (`GlobalInventoryAPI.Holdings(itemID)`: `{ guid, bags, bank, mail }` rows,
  current group). Without it, owned lists claim only what the logged-in owner
  holds, and request nothing.
- Soulbound and quest items can't be mailed; never request them from another
  character (CraftPlanner's `State.Soulbound` check is the precedent).
- MailStash's **Always keep** list does not protect items from requests, for
  lists exactly as for the craft queue today (`Plan.BuildRequested` ignores
  it). Decided by the user: same behaviour as CraftPlanner.
- Lists with **Show at AH** unticked still claim and request (the tick only
  controls the AH panel). Decided by the user.
- `shared/Common.lua` is embedded per addon, so a cross-addon registry must
  live in a global created by whichever copy loads first
  (`ForeverTooltipHints`, `AddOnEditModeFrames` are the precedent).
- Repo rules (AGENTS.md): no libraries, sync-shared, changelog, minimal tests.

## Approaches

- **A. AuctionValue computes list requests and publishes its own API; MailStash
  reads it next to `CraftPlannerAPI`.** Least new machinery, but MailStash
  hard-codes two sources, and AuctionValue reads CraftPlanner's claims
  directly.
- **B. A shared request registry in `shared/Common.lua` (picked by the user).**
  Any addon registers a request source; MailStash reads the merged result;
  later sources read what earlier ones claimed. Tidier, open to a third source.
  Costs a registry and moving CraftPlanner onto it.
- C. CraftPlanner allocates lists too. Rejected: owned lists would need
  CraftPlanner, although lists live in AuctionValue.

## Design

### Shared: `ns.Requests`

A global registry, `_G.ForeverItemRequests` (created if missing by every
copy), wrapped as `ns.Requests`:

- `Register(name, order, fn)`: a source. `order` sorts sources (CraftPlanner
  10, AuctionValue lists 20); a re-register with the same name replaces it.
  `fn()` returns `{ keep = { [guid] = { [itemID] = { count, reason } } },
  sends = { { from, to, itemID, count, reason } } }`, `from`/`to` GUIDs.
- `Changed(name)`: the source's result changed. Listeners run once, debounced
  to the next frame.
- `OnChange(fn)`.
- `Keep(guid)`: every source's keep for guid merged, `{ [itemID] = { count,
  reason } }` (counts added; the first source's reason kept, as MailStash does
  today).
- `Sends(guid)`: every source's rows from guid, each with `toName` (the
  source supplies it) and `reason`.
- `ClaimedBefore(name)`: `{ [guid] = { [itemID] = count } }`, everything
  sources ordered before `name` keep on or send from each character. A later
  source subtracts this from holdings.

### CraftPlanner

Registers source `"Craft queue"`, order 10, from its existing result:
`keep[guid]` = `byChar[guid].fromBags` (reason "queued for crafting"),
`sends` = each character's `sends` (reason "for crafting"). Calls `Changed`
after every recompute. `CraftPlannerAPI.Needed/Sends` stay as they are
(ProfessionPlan reads `OnChange` only, but keep them, they're cheap).

### AuctionValue

- **List owner**: `data.lists[i].owner = guid` (nil = unowned). Set from the
  list view's bottom bar: a **For:** drop-down with "Nobody" and every
  character in the group (GlobalInventory's `Characters()`, else the
  logged-in one only).
- **Allocation** (pure, tested), whenever lists, GlobalInventory, or an
  earlier source change: start from each character's holdings
  (bags + bank + mail) less `ClaimedBefore("Shopping lists")`. Walk owned,
  shown-or-not lists top to bottom, each line in order: take from the owner's
  free stock first (a keep), then from other characters (a send to the owner;
  order among them is the builder's call: largest free stock first is
  fine), skipping soulbound/quest items for sends. What's left is still to
  buy. Register the result as source `"Shopping lists"`, order 20.
  Random-suffix lines (`"<id>:<suffix>"`) only count the owner's stock and
  never request (holdings are by item ID).
- **Have / Shopping panel**: for an owned list, Have = what the allocation
  covered (owner's + incoming); the panel's row count is the rest. Unowned
  lists keep today's logic, after owned ones have taken their share of the
  logged-in character's stock. Hovering Have on an owned line says where it
  comes from ("12 on Bob Jones, 8 from Alice Smith").

### MailStash

Replace every `CraftPlannerAPI.Needed/Sends/OnChange` read (Run.lua,
Bank.lua, Panel.lua) with `ns.Requests.Keep/Sends/OnChange`.
`Run.Needed()` (what this character uses itself, passed to `BuildRequested`
and `Withdraw.Plan`) becomes `Keep(me)` counts. Requested rows show their
reason under the recipient ("for list Raid mats"). The Requested section and
buttons show whenever any source is registered (today: `CraftPlannerAPI ~=
nil`).

## Left to the builder

- Exact registry function signatures and where debouncing lives.
- Order of donor characters; tie-breaking.
- How "requested by First Last" reasons combine when several sources claim the
  same item.
- Tests: the allocation (claims-before respected, list order, owner first,
  soulbound skipped) and `ns.Requests` merging.
- README/DEVELOPMENT/CHANGELOG updates for all three addons; the untested-in-
  game list (list owner drop-down, Requested rows from lists, Have tooltip).
