# Craft queue: plan crafts, gather from alts, buy at the AH — design

## Intent

The user wants to plan a batch of crafts (for example 10 Toughened Leather Gloves, with Medium Leather and Cured Medium Hide set to craft and the Elixir set to buy) and then have the game tell them, and help them do, everything needed to get there. Today four things get in the way:

1. **Blizzard's amount box is capped** at what the bags allow. It shows 0 when you hold nothing, so "plan 10" can't even be entered.
2. **Blizzard's Track Recipe** ignores quantity and ignores reagents of reagents.
3. **The tree hides stock.** CraftPlanner's sub-rows (Light Leather, Salt …) don't show how many you or your alts own. You have to hover them.
4. **The auction house is manual.** You work out every total by hand and type each name and quantity yourself.

The user's typical session, confirmed:

1. On the crafter, open the profession window and queue several crafts with amounts.
2. Log through the alts. Each alt's tracker shows what the crafter has asked it for, including what's in its bank. The alt presses **Withdraw requested** at the bank, then mails it from the mailbox with one button. Mail can only send from bags.
3. Back on the crafter, open the AH and buy whatever is left with a click-per-row or "Next" flow.
4. Craft. The list counts down by itself as things arrive and get crafted, and an entry goes away when it's done.

Success: the user never types an item name or does arithmetic for a crafting session, and everything looks like Blizzard UI.

## Goals

- A **craft queue**: recipes with amounts, queued from the profession window, not capped by bags.
- A **pinned tracker**, like Track Recipe, that lists what the queue still needs. It follows the buy/craft choices on every level, and on alts it also shows what to send.
- **Automatic count-down** from real stock changes and crafts. No manual ticking off.
- **Stock everywhere**: this character's bags, bank and mail, and alts' bags, bank and mail. Each character can be opted out, this one included.
- **Requests to alts**, sent through MailStash, for exactly the requested amounts.
- An **AH panel** with click-a-row and a **Next** button.
- **Exact cost to buy N** from the price ladder of the latest scan (AuctionValue, opt-out).
- **Owned counts on every tree row** in the profession window.

## Non-goals

- Pressing Buy Now, Create or Send for the user. Every purchase, craft and mail stays the user's own click (the game requires it, and the user wants it that way).
- **Price-jump warnings or price limits** at the AH. The user said: no warning, trust the user.
- Guild banks, other realms or factions, characters that have never logged in with these addons.
- Queues that span several crafters at once beyond what's described under "Who crafts".

## Anti-goals (would make it a failure even if it works)

- Anything that looks like an addon bolted on: plain backdrops, off-palette fonts, chat output (repo rule: no chat output, windows and tooltips only).
- MailStash mailing away reagents the queue still needs.
- Counting something twice (once in bags and again as "to buy", or one alt's stock against two requests).
- Taint or "action blocked" on Create, Buy Now or Send.

## Constraints

- WoW Forever, interface 16001, build 1.60.1. Modern UI: `Blizzard_Professions`, the retail-style `Blizzard_AuctionHouseUI` (commodities and items), and the modular `Blizzard_ObjectiveTracker` (it has a `ProfessionsRecipeTracker` module). UI source: `Gethe/wow-ui-source`, branch `forever`.
- **AH purchases always arrive by mail**, never in bags. GlobalInventory already credits them to this character's mail as soon as they succeed.
- Names are "First Last". Use the shared full-name helpers.
- Repo rules: no third-party libraries; shared code in `shared/` (synced by `scripts/sync-shared.sh`); minimal tests (core correctness only, pure Lua); work on `main`.
- Every addon must work with its optional partners missing.

## Decisions

### Who owns what

| Piece | Lives in | Why |
|---|---|---|
| Queue, plan, tracker, AH panel, "queued" keep-reason source | **CraftPlanner** | It already owns the plan and the buy/craft choices *(my call: no new addon)* |
| Price ladder, `CostFor` | **AuctionValue** | It's the price-data addon |
| Per-character, per-location stock | **GlobalInventory** (new API) | It's the stock addon |
| Request section and send flow | **MailStash** (optional dep on CraftPlanner) | It's the mail addon |

CraftPlanner publishes a new global, `CraftPlannerAPI`, that MailStash reads. It's nil-checked like the other APIs.

### Names *(my call)*

- The existing "Shopping list" reagent display mode is renamed **"Flat list"**. The saved setting value is migrated.
- The new feature is the **Craft queue**.

### 1. Queueing in the profession window

- An **amount box with arrows** and an **"Add to queue"** button sit at the bottom of the schematic form, near the Track Recipe checkbox. They must not overlap it, the "best quality" checkbox or the totals table (README check #25). The box takes any positive whole number and is not clamped by bags. Its default is the amount currently planned (the navigated crumb amount if there is one, otherwise Blizzard's box, otherwise 1).
- Adding a recipe already in the queue **adds** to its amount.
- The queue belongs to **the character it was made on** (the crafter). It's saved account-wide in `CraftPlannerData` keyed by character GUID, so alts can read it.
- Each entry: `recipeID`, `remaining` crafts, and the output item.
- An amount means **crafts to perform**, not "items to end up with" *(my call)*. Output items you already own don't reduce it, and the top-level output is never counted as stock for its own entry. Only crafting lowers `remaining`, so nothing is counted twice.
- Buy/craft choices are **not** snapshotted. The queue always uses the current per-item choices, as the tree does.

### 2. Who crafts

- The top-level recipe is crafted by the queue's owner.
- **Several queues** (say a leatherworker's and an alchemist's) draw on one shared stock walk, oldest queue first *(my call)*. Each character's stock is used once across all of them. A crafter's own bags count as "alt" stock for other crafters' queues, after that crafter's own queue has taken what it needs.
- An intermediate set to craft is crafted by the queue's owner if it knows the recipe. If only an alt knows it, the crafter's tracker shows it as a **Request** for the full shortfall ("Cured Medium Hide ×5 from ‹Alt› (‹Alt› crafts)"). That alt's tracker shows "Craft X ×N for ‹Crafter›", where N = whole crafts for (requested amount − X the alt already holds). Both are derived from stock, nothing is stored *(my call)*. As the alt crafts, its X stock rises and the craft line shrinks, while the request ("To send") stays the same until X is mailed. If nobody known can craft it, it's bought.

### 3. Working out the needs (pure Lua, tested)

This extends the existing `Plan` walk (bags first, a crafted remainder in whole crafts, one shared `stock` table so nothing counts twice). For each queue, summed over all its entries:

- **Usable stock** = every non-opted-out character's bags, bank and mail, from GlobalInventory. Equipped items never count.
- Items are used from stock in this order *(my call)*: crafter's bags → crafter's mail → crafter's bank → alts.
- The walk produces, per item:
  - **Collect**: comes from the crafter's own mail or bank ("in mailbox", "in bank").
  - **Request**: comes from alts. When several alts hold it, take it from the alt holding the most first, preferring bags over bank on that alt *(my call)*. Each request is `{from, to, itemID, count, where}`.
  - **Craft**: intermediate crafts still to make, and by whom.
  - **Buy**: what's left. The cost comes from `CostFor` when there's a ladder, otherwise unit × N.
- Everything is **recomputed from live stock** whenever GlobalInventory or the queue changes (debounced). Nothing is ticked off by hand.
- Only the top-level `remaining` is stored state. It goes down when the crafter completes a craft of that recipe, using a craft-success event for the recipe (the builder picks the event; it must count Create All crafts one by one). At 0 the entry is removed.
- Intermediate crafts and every reagent count down naturally. Crafting Cured Medium Hide raises its stock and uses up Medium Hide and Salt, so the next recompute needs less of each.
- Mail in transit: GlobalInventory credits mail sent to your own characters, and AH buys, at once. So a request shrinks on both sides as soon as it's sent, and a buy row as soon as the purchase succeeds.

### 4. Opt-outs *(my call on placement)*

- CraftPlanner's options list your characters (same realm and faction) with a **"Use this character's items"** checkbox each. All are on by default, this character included.
- Unticked characters are never counted and never asked.
- This only affects the queue and requests. The "(+x)" counts are unchanged.

### 5. The pinned tracker

- It shows up whenever this character has a queue, or has requests or crafts asked of it. It goes away when there's nothing.
- Preferred: a module **inside Blizzard's Objective Tracker**, styled like the Professions recipe tracker (header, collapsible blocks, white/grey objective lines, completed lines in Blizzard's "done" colour). If that taints or can't be done cleanly, use a frame of our own that copies the tracker's look and sits with it. The builder decides after checking.
- **On the crafter:**
  - one block per queued recipe: "Toughened Leather Gloves ×10", with buttons to change the amount or remove the entry (right-click menu, like Blizzard's tracker);
  - then grouped lines: **To craft** (Cured Medium Hide 3/5), **To collect** (Light Leather ×10, in bank), **Requested** (Light Leather ×10 from ‹Alt›), **To buy** (Elixir of Lesser Defense 0/20);
  - each line shows have/need, plus "(+x on alts)" where useful.
- **On an alt:** **To send** lines, grouped by recipient ("Light Leather ×10 → ‹Crafter› (bank)"), and any **To craft for ‹Crafter›** lines.
- Clicking a recipe header opens that recipe in the profession window when the profession window can be opened *(my call)*.
- An option to hide the tracker is in CraftPlanner's options.

### 6. Owned counts on every tree row

- Every row in the reagent tree, sub-rows included, shows **have/need** for what that row needs, plus "(+x)" for alts' stock, without hovering. Basic slots keep Blizzard's "0/4" plus the existing "(+x)".
- Rows must stay on one line and be cut with "…", never wrapped (README check #15).

### 7. MailStash integration

- MailStash gets `## OptionalDeps: CraftPlanner`. With CraftPlanner missing, nothing changes.
- **Keep:** a bag item the current character's queue still needs is kept, with the reason **"queued for crafting"**. This rule sits above the always-send list and the routing rules (the queue wins). Only the needed amount is held: if the queue needs 10 and you have 30, 20 can still go *(builder: if MailStash can't split stacks cleanly, keeping the whole item is acceptable)*.
- **Only bags can be mailed.** Requested items in the alt's bank appear in its tracker ("(bank)") and in the panel, greyed, as "in bank — withdraw first". The Send button only sends what's in bags.
- **Withdraw requested (user's call):** while the bank is open, a **"Withdraw requested (N)"** button, styled like Blizzard's bank buttons, sits on the bank frame. It moves exactly the requested amounts from the bank into bags, splitting bank stacks where needed. It stops with a red error line on the button's tooltip and frame (no chat) if bags run out of space. It's the user's click, one press per run. It lives in MailStash next to the mail-side request logic *(my call)*.
- **Requested section:** when this character has requests, MailStash's Send Mail panel shows a **Requested** section above the normal list, grouped by recipient, for example "‹Crafter›: Light Leather ×10, Salt ×4". Items still in the bank are listed greyed, with "in bank".
- A **"Send requested (N)"** button loads mails like Mail items does: recipient filled, subject `Requested 1/2`, up to 12 attachments. It sends **exact counts**, splitting stacks where needed. You press Send; the next mail loads after it's sent (same rules as the stash run, including "Send the next mail by itself").
- Requests for different recipients are separate runs, one recipient after another.
- A normal Mail items run never sends items that this character has been asked to send to someone else.

### 8. AH panel

- It docks to the right of the auction house frame while it's open and this character has things to buy, the same way MailStash docks to the mailbox. It uses Blizzard templates: a portrait-less frame border, the AH's list-row look, `UIPanelButtonTemplate` buttons and GameFontNormal/Highlight.
- Rows: icon, name, "×N still needed", expected total (from `CostFor`, or `?`). Sorted highest cost first, unknown last (same as the existing To-buy list).
- **Click a row:** search the AH for that exact item, open its buy page (the commodity buy frame, or the item buy list for non-commodities) and set the quantity to the amount still needed. The user presses Buy Now and confirms as usual.
- **Next** (in the panel's button bar): does the same for the first row still needing a purchase that isn't the one already open.
- Non-commodity items (separate auctions) open the item list for that item. Quantity can't be pre-filled there. The row shows the amount needed and the user picks auctions.
- Rows count down and disappear as purchases succeed (GlobalInventory credits mail at once).
- If more is needed than is listed, the row says "only N listed".

### 9. AuctionValue price ladder

- New option **"Keep price ladders"**, on by default.
- On each full scan, for every item, store the listings combined by unit price: `{unit, qty}` sorted by unit price. Only the latest scan's ladder is kept. Daily and 7-day summaries are unchanged.
- **Browse and commodity search results** replace the ladder for the item searched, if they show the full list for it. A partial result only replaces the levels it covers, or is skipped *(builder's choice, as long as it never makes the ladder claim more stock than was seen)*.
- With the option off, ladders are deleted and `CostFor` falls back to nil.
- New API: `AuctionValueAPI.CostFor(key, count) -> copper|nil, available`. It returns the cost of the cheapest `count` units. When fewer are listed, it returns the cost of all of them plus `available`. It returns nil without a ladder.
- Pruned with the rest of the data (older than 7 days).

### 10. New GlobalInventory API

`GlobalInventoryAPI.Holdings(itemID) -> { {guid, name, bags, bank, mail}, ... }` for the current group, equipped excluded. Plus `Characters() -> { {guid, name}, ... }` for the opt-out list. Existing `Owned` is unchanged.

## Left to the builder

- Which craft-success event to count, and how to tell Create All crafts apart.
- Objective Tracker module vs a look-alike frame (see 5).
- The exact AH calls to open the item's buy page and set its quantity (from `Blizzard_AuctionHouseUI` source).
- Reagent quality tiers: Forever's reagents are treated as untiered and keyed by itemID. A slot accepting several itemIDs works as the existing `Plan` does (cheapest/first craftable), with stock summed across the slot's accepted items *(my call)*.
- Bank-to-bag move and split mechanics for Withdraw requested.
- Stack splitting mechanics in MailStash, and the fallback in 7.
- Debounce timings, file layout, and test selection (core correctness only: the needs walk, request allocation, `CostFor`).
- README updates for all four addons, including new "Untested in game" items.
