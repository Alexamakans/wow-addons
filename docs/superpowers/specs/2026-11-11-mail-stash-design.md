# MailStash — design

## Intent
Sending things to my bank alt is tedious for two reasons: typing the alt's name, and picking which items to attach. What I want to send is almost always "everything this character isn't using." This addon for WoW Forever (interface 16001, build 1.60.1) makes that close to one click, from inside the normal Send Mail tab, so it feels like a built-in feature.

The user decided:
- **What gets sent:** every mailable item in the bags, except what the **keep rules** keep. The defaults keep potions, food and drink, class reagents, ammo and profession tools. There is also an **always-send list** that beats the default keep categories (the user's own keep list still beats it; see the precedence below).
- A **preview list** shows what is about to go before anything is sent.
- **Several destinations from the start.** One default destination (the bank alt) plus routing rules that send certain items or categories to other characters. Today there is only one alt.
- **Gold is out of scope.**
- **Layout A:** integrated into the native Send Mail tab. A **▾** next to the "To:" box, a **"Stash"** button in the Send Mail tab, and a preview panel docked to the right edge of the mailbox. The attachment slots fill with mail 1, Send works as usual, and the next batch loads in by itself.

Repo rules carried over:
- No third-party libraries. Code shared by several addons goes into `shared/` (see `shared/README.md`).
- No chat output for results. Use windows and frames.
- Keep tests minimal: only the core logic that correctness depends on.
- Work directly on `main`.

## Goals
1. **No typing the name.** The **▾** button next to `SendMailNameEditBox` opens a menu that lists the destinations you have set up, then your other characters in the same realm + faction group. Picking one fills the name box. When the Send Mail tab opens with an empty name box, the default destination is filled in.
2. **"Stash" button** in the Send Mail tab. Its label shows the count, for example `Stash (31)`, which is the number of bag stacks that would be sent. It is disabled at 0 and when no default destination is set. Clicking it:
   - builds the send plan (goal 4),
   - opens the preview panel,
   - loads the **first batch** into the attachment slots, sets the recipient and fills the subject.
3. **Preview panel**, docked to the right of `MailFrame` and styled like the native frames (a `ButtonFrameTemplate`/`PortraitFrameTemplate`-style border or the closest match in the Forever UI source). It shows:
   - A header: `To send — N items, M mails`.
   - Items grouped by destination (`→ Bankalt`). Each line has an icon, a name and the total count. Lines are per **item ID**, with stacks summed. A tick box per line skips that item **this time only**.
   - A collapsed **Kept** section listing the items held back, each with the rule that held it ("tool", "potion", "keep list"…).
   - **Right-click a send line → "Always keep"**, which adds it to the keep list. **Right-click a kept line → "Always send"**, which adds it to the always-send list (and removes it from the keep list if it was on there). A **"Send to…"** submenu adds an item routing rule.
   - Hovering a line shows the item tooltip.
   - The panel closes with the mailbox.
4. **Send plan.** Walk bags 0–4 plus the reagent bag. The keyring is excluded. For each slot with an item:
   - Skip it if it can't be mailed: bound (`C_Container.GetContainerItemInfo(...).isBound`), a quest item, or a conjured item.
   - Otherwise decide **send/keep** (goal 5) and the **destination** (goal 6).
   - Group the sends per destination, then cut them into batches of `ATTACHMENTS_MAX_SEND` (12) **stacks**. A destination's batches come before the next destination's. The default destination goes first.
5. **Keep rules**, checked in this order:
   1. The item is on the **always-send list** → send.
   2. The item is on the **keep list** → keep.
   3. The item matches a **default keep category** → keep. Each category can be turned off in the options:
      - Consumable → Potion, Elixir, Flask, Food & Drink, Bandage. Check the subclass IDs on Forever (see "Left to the builder").
      - Reagent (classID for class reagents such as Rune of Teleportation, Symbol of Kings, Soul Shard)
      - Projectile (ammo)
       - **Profession tools:** a built-in list of item IDs (Mining Pick, Skinning Knife, Blacksmith Hammer, Arclight Spanner, Fishing Poles and the like) checked against `C_Item.GetItemInfoInstant`'s IDs. Fishing poles can be a subclass match instead.
   4. Otherwise → send.

   **Precedence with routing** (user's decision): a routing rule the user set (goal 6), whether for an item or a category, **beats the default keep categories**. If "Potion → Bankalt" exists, potions are sent even though Potion is a default keep category. The user's own **keep list** still beats every routing rule. A rule that routes to the current character always means keep, even for an always-send item. The full order is: keep list → route to self (keep) → always-send / matching route (send) → default keep category (keep) → send.
6. **Destinations / routing.**
   - **Default destination:** a single character name.
   - **Name format** (user's decision): the recipient box takes `<first> <last>`, the full name with surname, joined by the game's separator. That is `ns.FullName(first, surname)`, or just the first name when there is no surname. Store and fill in destinations in this form. The `chars` list records `ns.PlayerFullName()`. The current-character check compares against `ns.PlayerFullName()`, case-insensitive.
   - **Routing rules:** an ordered list. A rule matches an **item ID** or a **category** (classID, or classID + subclassID, such as Trade Goods → Herb) and names a destination. Item-ID rules beat category rules. Otherwise the first match wins. No match → default destination.
   - A rule whose destination is the **current character** means "keep" for that item (so the bank alt can run the addon too without mailing to itself). If the default destination is the current character, the Stash button is disabled with a tooltip explaining why.
7. **Sending flow.**
   - After a batch is loaded, the user presses the native **Send** button. On `MAIL_SEND_SUCCESS`, the next batch loads by itself (recipient, subject and attachments). On `MAIL_FAILED`, stop, keep the panel open and show the error state on the panel. The user can press Stash again to rebuild the plan from the current bags.
   - **Auto-send** (opt-in setting, default **off**) sends the next batch without a click. It is only offered if testing shows that `SendMail` works from addon code outside a hardware event on Forever. If it doesn't, drop this setting.
   - The **subject** is `Stash 1/3`, numbered per destination.
   - Postage is the native cost display. Nothing extra.
   - If the user changes the attachments or the recipient by hand mid-run, the run is **cancelled**: the panel reverts to the preview and nothing auto-loads.
   - **Bags are re-read before each batch** (Claude's call). The plan is rebuilt from the current bags, the current lists and this run's untick choices, and the next batch is taken from the result. Stored bag/slot positions are never reused, so looting or sorting mid-run can't attach the wrong item. List edits made mid-run (right-click menus) therefore apply from the next batch.
   - **Pressing Stash with a mail already in progress** (Claude's call): items already in the attachment slots are cleared (they go back to the bags) and then counted by the plan like any other bag item. The recipient is overwritten with the batch's destination. The subject is overwritten only if it is empty or one of ours (`Stash n/m`). The body is never touched.
8. **Options** (Esc → Options → AddOns, via `ns.Options`):
   - Default destination (edit box, or a dropdown of known characters plus an edit box).
   - Toggles for each default keep category.
   - Toggle: fill in the default destination when the Send Mail tab opens.
   - Auto-send (only if goal 7 testing allows it).
   - Lists (keep, always-send, routing rules) are edited from the preview panel's right-click menus. The options page shows each list with a remove button per entry.

## Non-goals / anti-goals
- Gold.
- Sending from the bank, or opening mail on the alt. This only covers the sending side.
- Cross-realm or cross-faction destinations.
- Any chat output.
- Taint. Use `hooksecurefunc`, `HookScript` and our own frames. Never replace Blizzard functions or modify `MailFrame` scripts.
- Items going out without the user seeing them. The preview opens on every Stash press, and nothing is sent without a click on Send (unless auto-send is on).
- Accidentally mailing equipped or bound items. These are impossible anyway, so don't build UI for them.

## Constraints and facts from the Forever UI source
- `ATTACHMENTS_MAX_SEND = 12` (`Blizzard_MailFrame/MailFrame.lua`).
- Native send: `SendMailFrame_SendMail()` → `SendMail(name, subject, body)`. `MAIL_SEND_SUCCESS` / `MAIL_FAILED` events. `C_SecureTransfer.SendMail` is listed with `HasRestrictions = true`. Whether the plain global `SendMail` needs a hardware event on Forever is **unverified**.
- Attaching: `C_Container.PickupContainerItem(bag, slot)` + `ClickSendMailItemButton(i)`, or `C_Container.UseContainerItem(bag, slot)` while the Send Mail tab is shown. Pick whichever works on Forever. Do it out of combat only, and pause on `PLAYER_REGEN_DISABLED`.
- Item category: `C_Item.GetItemInfoInstant(itemID)` → classID / subClassID. Bound state: `C_Container.GetContainerItemInfo(bag, slot).isBound`.
- **GlobalInventory** already hooks `SendMail` and credits sent items to the recipient. That works for free, so nothing to do here.

## Data
- `MailStashSettings` (via `ns.OnLoaded` / `ns.DEFAULTS`): option toggles and the default destination.
- `MailStashData` (account-wide):
  - `keep = { [itemID] = true }`, `send = { [itemID] = true }` (always-send).
  - `routes = { { item = id } or { class = c, subclass = s|nil }, to = "Name" }, ... }`.
  - `chars = { [groupKey] = { [fullName] = true } }`: characters seen logging in with this addon, used for the ▾ menu. The group key is realm ID + faction, as in GlobalInventory (`ns.RealmID`).
- The lists are **account-wide**, not per character (Claude's call: profession tools and consumables are the same on every character. A per-character keep list can come later if it's missed).

## Claude's calls
- Name: **MailStash**, folder `mail-stash/MailStash/`, following the repo layout (`Common.lua` copy first in the `.toc`, plus a README).
- The character list for the ▾ menu is recorded by MailStash itself rather than read from GlobalInventory, so the addon doesn't depend on another addon.
- Batches are cut by **stack count** (one attachment slot = one stack). Partial stacks are not merged or split.
- The Stash count refreshes on `BAG_UPDATE_DELAYED` while the mailbox is open.
- The panel gets the stock right-click menus (`MenuUtil.CreateContextMenu`), the same as GlobalInventory's options.

## Tests (minimal)
- The send/keep decision and routing (goals 5–6) as a pure function of the item facts and lists, covering: an always-send item beating a default keep category, the keep list beating everything, an item rule beating a category rule, a route to self meaning keep.
- Batching: 30 stacks across 2 destinations becomes 12/12/6 for A, then B, with the default destination first.
- The addon loads in the stub client (`luajit shared/tests/run.lua`).

## Left to the builder
- The exact frame template and anchoring for the docked panel. Match what `MailFrame.xml` uses on Forever.
- The exact Consumable subclass IDs on Forever (check `Enum.ItemConsumableSubclass` in the generated docs, or the DB2 `ItemSubClass` table) and the profession tool item IDs (wago.tools `ItemSparse`, build 1.60.1.70790).
- Which attach call works (`UseContainerItem` vs pickup + click), and whether auto-send is possible (goal 7).
