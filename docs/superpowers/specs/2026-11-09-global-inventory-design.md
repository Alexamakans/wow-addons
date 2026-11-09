# GlobalInventory — design

A WoW Forever (interface 16001) addon that remembers what every one of your characters owns and shows it where you need it: item tooltips, the profession window, and a search window.

## Why

Items are stuck on individual characters (Forever has no account bank). When crafting, you want to know whether an alt already holds a reagent before farming or buying it, and how many more of a recipe you could make if you pulled everything together. Syndicator (Baganator's data layer) does the tracking/tooltip part and supports Forever, but the user wants our own, smaller implementation that takes Syndicator's core features and improves on its weak spots, plus profession-window integration Syndicator doesn't have.

Reference copy of Syndicator (for patterns only, don't copy wholesale): `austinrr/syndicator-mirror` on GitHub.

## Goals

1. **Track, per character:** bags, bank, mailbox, equipped items, gold.
2. **Item tooltips everywhere** show per-character counts and a total.
3. **Profession window:** reagent rows show `(+x)` stock elsewhere; recipe list shows `(+x)` additional crafts possible.
4. **Search window** (layout A, below) with fuzzy search and a gold footer.

## Non-goals (v1)

- Guild bank, mail-expiry warnings, warband/void storage, auctions, currencies (explicitly declined or not in Forever).
- Vendor-reagent detection. All reagents count only what characters actually own.
- Syndicator's search-syntax engine (`#reagent`, `&`, `|` etc.).
- Any player-to-player communication.

## Anti-goals

- **No chat output to display information.** The user dislikes it. Chat is at most for a one-line error. Everything informational goes in a frame.
- Don't show characters the current character couldn't mail to (other realm or other faction).
- Don't touch protected functions or anything that could taint the profession UI or cause "action blocked" errors.

## Constraints

- Interface `16001`, client build 1.60.1.70790. It's the modern 12.x engine: `C_Container`, `C_Bank` (character bank **tabs**, `Enum.BankType` has only `Character` and `Guild`), `C_TooltipInfo`/`TooltipDataProcessor`, secret values (`issecretvalue`).
- The profession window is the **modern `Blizzard_Professions` UI (Camelot variant)**, load-on-demand. No classic `TradeSkillFrame`.
- Forever **cannot craft from bank reagents**, so crafting never changes the bank while it's closed (unlike Syndicator's retail logic, which we drop).
- Repo conventions (see `shared/README.md`, `trainer-plan/` as the model):
  - Folder `global-inventory/GlobalInventory/`, with `Common.lua` embedded first in the `.toc` and synced via `scripts/sync-shared.sh`.
  - `Core.lua` sets `ns.DEFAULTS`. Options go through `ns.Options`, commands in `Commands.lua`.
  - Offline tests in `global-inventory/tests/run.lua` (luajit, stubbed WoW API). The addon must also pass `shared/tests/run.lua`.
  - `README.md` in the same style as the other addons.
- UI source/API docs for this build: `Gethe/wow-ui-source` branch `forever` (see memory notes).

## Decisions made with the user

### Identity and grouping

- **Character key = player GUID** (`UnitGUID("player")`, e.g. `Player-6951-01214A99`). Name, realm name, class and faction are stored as fields and refreshed every login.
- **Group = realm + faction**, where "realm" is the **numeric server ID parsed from the GUID**. In Forever each ruleset is one realm. `GetRealmName()` returns a label like "CAMWOW EU5 Realm 9 RP PvP" that the user doesn't trust to be stable. Verified in-game: GUID server ID = `GetRealmID()` = `GetNativeRealmID()` = 6951.
- Groups are computed when reading, never baked into storage keys. A faction change or transfer just updates the character's fields on next login.
- Everything shown (tooltips, `(+x)`, search, gold) is limited to the current character's group.

### Tooltips

- One global hook: `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, ...)`. This covers bags, profession reagent buttons, merchants, chat links, etc.
- Content: a `Total: N` line, then one line per character with a breakdown, current character first, then by count descending:
  ```
  Total: 23
    Bobwar    12  (bags 4, bank 8)
    Suemage    3  (mail)
  ```
- Items are matched by **item ID only**, so variants of the same item merge.

### Profession window

- **Reagent rows** (recipe schematic): keep the native `have/need`, append `(+x)` where x = everything owned by the group **except the current character's bags**. That includes the current character's bank, because Forever can't craft from the bank. Show nothing when x = 0.
  ```
  Linen Cloth     2/6 (+15)
  Coarse Thread   1/1
  ```
  The user explicitly rejected an "alts" label: just `(+15)`.
- **Recipe list:** append `(+x)` to the native craftable count, where
  `x = min over reagents(floor(groupTotal(reagent) / qtyRequired)) - nativeCraftable`, groupTotal including the current character's bags. Omit when x ≤ 0. Only required reagents count. Optional/finishing reagent slots are ignored.
- Vendor reagents are treated like any other: limited to what's owned.
- *(Claude's call)* A reagent slot's count is the **sum over every item ID the slot accepts**. Forever recipes almost always accept a single ID, so this is mostly a safeguard. Only **required** slots get a `(+x)` on their row. Optional/finishing slots get no row text and don't take part in the recipe math.
- *(Claude's call)* **Equipped items are excluded from `(+x)`.** You'd have to unequip them to craft with them, and reagents are almost never equipped. They do count everywhere else (below).

### Search window (layout A)

- `/gi` toggles the window (see command note below). `/gi <text>` opens it with that text searched.
- Search box at top, live filtering as you type.
- One row per item: icon, quality-coloured name, group total on the right. Click to expand per-character sub-rows showing locations (`bags 4 · bank 8`, `mail`).
- Empty search lists everything the group owns.
- Footer: total gold for the group.
- **Fuzzy search, exact matches ranked highest.** Ranking tiers, best first: exact name, prefix, word-start match, substring, subsequence ("lncl" → Linen Cloth). Ties sorted by name. Case-insensitive.

## Proposed details (Claude's calls, not confirmed by the user — flag on review)

- **Equipped items** count in the tooltip Total and the search totals, and show as an `equipped` location in breakdowns (e.g. `Bobwar 1 (equipped)`).
- **Freshness:** bank and mail locations remember when they were last scanned. Sub-rows and tooltip breakdowns show age when stale (> 1 day), e.g. `bank 8 (3d)`.
- **Window:** standard Blizzard portrait/button frame look. Movable with a saved position, closes on Esc (`UISpecialFrames`), about 15 visible rows with a scrollbar beyond that.
- **Row interactions:** hover shows the item tooltip. Shift-click links the item in chat, ctrl-click opens dressing-room preview (standard `HandleModifiedItemClick`).
- **Gold footer hover** shows each character's gold.
- **Keybinding** entry ("Toggle GlobalInventory") in the game's key bindings menu, for anyone who wants one.
- **Minimap button** (user request: keybinds are scarce). It's optional: shown by default and turned off in the options. Left-click toggles the window, the tooltip says so, and it can be dragged around the minimap edge with the position saved account-wide. Built in-house, with no LibDBIcon or other library dependency (repo has none).
- **Addon name** `GlobalInventory`, slash `/gi` (plus `/globalinventory`). Not `/inv`: that's the long-standing built-in alias for `/invite`. Check in-game that `/gi` is free.
- **Options:** toggles for the minimap button, tooltip lines, reagent `(+x)` and recipe-list `(+x)`. A "forget character" control (in the options window, not chat) to delete a stale character.

## Tracking: how and when

| Source | Read when | Notes |
|---|---|---|
| Bags: 0–4, `ReagentBag` (5) if it has slots, `Keyring` (-1) | Login, `BAG_UPDATE` (batched) | Always readable. Keyring verified in-game: 32 slots. |
| Bank: every ID in `C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)` | `BANKFRAME_OPENED`, then `BAG_UPDATE`/`PLAYERBANKSLOTS_CHANGED`/`BANK_TABS_CHANGED` while open | Only while open. Snapshot persists after closing. Verified in-game: returns `{6}` (`CharacterBankTab_1`) on a one-tab character. `Enum.BagIndex.Bank` does **not** exist on this client. |
| Mail | `MAIL_INBOX_UPDATE` while the mailbox is open | Inbox scan replaces the stored mail. |
| Mail sent to own characters | `hooksecurefunc("SendMail")`, committed on `MAIL_SEND_SUCCESS`, discarded on `MAIL_FAILED` | Adds attachments to the **recipient's** mail record if the recipient is a known character in the same group. Biggest QoL trick borrowed from Syndicator. |
| Returned mail | `hooksecurefunc("ReturnInboxItem")` | Moves attachments to the original sender's mail record if known. |
| Equipped | Login, `PLAYER_EQUIPMENT_CHANGED` | |
| Gold | Login, `PLAYER_MONEY` | |

Bank tabs are confirmed (see table). Keep the "which container IDs make up bags/bank" lists in one place anyway. The Camelot `BankFrame` also branches on `C_Bank.ShouldUsePlayerBagsInBank()`, which only affects paging in Blizzard's UI, not which container IDs hold items.

## Improvements over Syndicator (intent; builder chooses the implementation)

1. **Stable identity:** GUID keys and read-time grouping instead of `Name-Realm` strings (Syndicator's keys break on rename and transfer).
2. **Index kept up to date incrementally:** maintain `itemID → {charGUID → {bags, bank, mail, equipped}}` (or equivalent), updated by diffing a container's old and new contents, instead of Syndicator's "mark pending, rebuild the character's summary later". Tooltip and `(+x)` lookups must be O(1)-ish, and recipe-list `(+x)` must stay cheap across hundreds of rows.
3. **Separate scanning from storage** so storage, indexing, grouping, the `(+x)` math and fuzzy search are pure Lua that the offline tests can cover without the client.
4. **No retail baggage:** no warband, reagent bank, keystone, crafting-from-bank or auction code paths.
5. **Batched scans:** collect dirty bags and flush once per frame (as Syndicator does), scanning only the dirty containers.

## Profession hook points (verified in UI source; confirm in-game)

- Load-on-demand: hook after `ADDON_LOADED` for `Blizzard_Professions` (or `Blizzard_ProfessionsTemplates`).
- Recipe list rows: `ProfessionsRecipeListRecipeMixin:Init(node, hideCraftableCount)` in `Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.lua`. It sets `self.Label` and the craftable count.
- Reagent rows: `ProfessionsReagentSlotMixin` in `Blizzard_ProfessionsRecipeReagentSlot.lua` (`Update`, `UpdateAllocationText`, `SetNameText`). The have/need text uses `TRADESKILL_REAGENT_COUNT`.
- Use `hooksecurefunc` only. Mixins are copied onto frames at creation, so hook the frames/pools that exist as well as the mixin, or hook at the point rows are acquired. Refresh visible rows when the index changes (e.g. after looting a reagent with the window open).
- Recipe reagent data: `C_TradeSkillUI.GetRecipeSchematic(recipeID, false).reagentSlotSchematics` (`quantityRequired`, `reagents[].itemID`, `required`, `reagentType`).

## Testing

- Offline (`global-inventory/tests/run.lua`): storage and diff-indexing, grouping (realm ID from GUID, faction), sent-mail and returned-mail bookkeeping, `(+x)` math for reagent rows and recipes (including multi-reagent and partial cases), fuzzy-search ranking order, stale-age formatting.
- `shared/tests/run.lua` must still pass (loads every addon against a stub client).
- In-game checks to report back on: the profession hook points, `/gi` collision, tooltip lines in the profession window.

## Left to the builder

File layout within the addon, exact SavedVariables schema (account-wide `SavedVariables`, with a version field for future migrations), how the window's list widget is built (`ScrollBox`/`DataProvider` as TrainerPlan does is fine), exact colours, and fuzzy scoring within tiers.
