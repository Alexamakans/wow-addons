# MailStash: development

For working on MailStash in this repository. What it does is in [`MailStash/README.txt`](MailStash/README.txt), which ships with the addon.

## Untested in game

1. Attaching works: each stack is picked up (`C_Container.PickupContainerItem`) and dropped into its own attachment slot (`ClickSendMailItemButton(i)`). This assumes the drop happens at once. If everything ends up under Kept as "can't be mailed", it doesn't.
2. With Disenchant (or an enchant, or a sharpening stone) waiting for a target, Mail items and the next mail after a send wait instead of picking anything up. Try it with a cheap item first.
3. After Send, the next mail loads (recipient, subject and items) and isn't wiped by the game's own reset; To: doesn't keep the keyboard focus.
4. **Send next mail by itself** works (the game may require a click for every mail). If it doesn't, remove the option.
5. Recipients with surnames (`<first> <last>`) arrive, and mailing your own alt doesn't bring up the "send to a stranger?" confirmation. Declining that confirmation shows "failed" at once.
6. With CraftPlanner installed, queued and requested reagents show under Kept as "queued for crafting" / "requested by First Last", and only enough stacks are held to cover the amount. Changing the queue while the mailbox is open updates the list, but not during a run.
7. Conjured items are left out (read from the "Conjured Item" tooltip line); refundable ones are kept as "refundable" (`GetContainerItemPurchaseInfo().refundSeconds`). Any other item the game won't mail is skipped, and the run carries on.
8. Typing in To:, picking a name from the arrow, clicking an attachment, or right-clicking a bag item stops the run. The addon's own fills don't.
9. The panel docks cleanly next to the mailbox with both buttons stacked in its button bar, and the Send Mail tab looks untouched.
10. Typed gold or a C.O.D. amount is cleared, and Send Money selected, when a run starts.
11. The keep categories and tool item IDs catch what they should (class reagents are Miscellaneous → Reagent on Forever).
12. All 12 attachments land when attached in one go. Items still locked in the bag are waited for, up to about 3 seconds; a reload waits for locked bag slots, up to about 3 seconds. A refused item shows a red error and ends up under Kept as "can't be mailed". If a stack neither attaches nor stays in its slot, or never arrives, the run stops and never retries.
13. Whether the game fires `MAIL_FAILED` for a refused attachment. Either way the run should carry on, because only a failure while sending ends it.
14. Send requested: the split (`C_Container.SplitContainerItem`, then `C_Container.PickupContainerItem` on a free slot) puts exactly n in a free slot; each mail holds the exact requested counts; the request disappears from both characters' trackers after sending; one recipient's mails follow another's.
15. Withdraw requested: the button sits left of Deposit in the Forever bank frame's bottom bar; `C_Container.UseContainerItem` moves a bank stack to the bags; a split lands in a free bag slot; no taint.
16. Each character keeps its own default destination (`MailStashCharacter`, per character): set different ones on two characters, log between them, and each keeps its own. A character with none yet starts from the last account-wide value.
17. After any mail of your own goes out, To: shows the name just mailed, selected, with the keyboard focus (`hooksecurefunc("SendMailFrame_Reset")`, which the game calls only on `MAIL_SEND_SUCCESS`; the name comes from a `SendMail` hook). Typing replaces it. During a run the next mail's recipient still loads.

## Install

Link or copy the `MailStash` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua          # from mail-stash/
luajit shared/tests/run.lua   # from the repository root
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that adds a panel beside the Send Mail tab. It mails everything this character isn't using to your bank alt, 12 stacks per mail, after showing you the list.

### Using it

- **The panel** docks to the right of the mailbox whenever the Send Mail tab is open, like Open Mail does next to the inbox. It lists what would be mailed, to whom, and (under **Kept**) what stays and why.
  - Untick an item to skip it for this mailbox visit.
  - Right-click an item to **Always keep** it, **Send to…** another character, or **Send all <category> to…** another character (Herb (Trade Goods), say).
  - Right-click under Kept to **Always send** an item, or route it. An item routed here by a category rule offers to remove that rule; it says "(all characters)" because the rule is shared.
  - Its X hides it until the mailbox closes; the arrow next to To: can bring it back. **Show panel with Send Mail** in the options turns it off for good.
- **Mail items**, the bottom button, labelled **Send to <name> (N)** (or **Send to 2 characters (N)** when items are routed to several): N is how many mails. It loads the first mail: recipient, subject `Stash 1/3` and up to 12 attachments. Press the normal **Send**. When the mail is out, the next one loads by itself.
- **The arrow next to To:** pick a recipient from your default destination, your routing destinations and your other characters on this realm and faction. "Make … the default" sets the To: box as this character's default destination (each character has its own). It takes a full name ("First Last"), or a first name that only one of your characters has. A character shows up in the list once it has logged in with MailStash.
- Typed gold or a C.O.D. amount is cleared when a run starts: gold is never sent.
- **Keep last recipient** (on by default): the game empties To: after every successful send; MailStash puts the name just mailed back, selected, so the next mail goes to the same character or typing replaces it. It is forgotten when the mailbox closes.
- A send the game doesn't answer within 15 seconds counts as failed. If the success arrives later, the run carries on.
- Editing the recipient or the attachments yourself stops the run. Press Mail items again to start over from your current bags.
- Mail items is disabled while a mail is being sent, from a Reply, and when the default destination is empty or this character.
- Nothing is picked up while a spell waits for an item target (Disenchant, an enchant, a sharpening stone): the run waits until the cursor is back to normal.

### What stays

An item is decided in this order:

1. On your **keep list** → kept.
2. A routing rule sends it to **this character** → kept.
3. On your **always-send list**, or matched by a **routing rule** → sent (to the rule's character, else the default).
4. A **default keep category** (each can be turned off in the options): potions, elixirs, flasks, food & drink, bandages, class reagents, ammo, profession tools (mining pick, skinning knife, blacksmith hammer, arclight spanner, gyromatic micro-adjustor, enchanting rods, fishing poles, Gnomish Army Knife, Rock Chipper, jewelcrafting chisel), camping gear (Flint and Tinder, Simple Wood, campfire kits, camp tent and chair), weapons and armor, and junk (grey items) → kept.
5. Everything else → sent to the default destination.

Bound, locked, quest and conjured items are never touched. Items still refundable from a vendor stay under Kept as "refundable" (mailing them would give up the refund). Item rules beat category rules. An item that the game refuses to attach is listed under Kept as "can't be mailed" until `/reload`.

With CraftPlanner installed, reagents this character's craft queue uses, and items it has been asked to send to another character, stay in the bags (largest stacks first, enough to cover the amount) and are listed under Kept as "queued for crafting" or "requested by First Last". This beats the always-send list and routing rules.

### Send requested

With CraftPlanner installed, a **Requested** section sits at the top of the panel when other characters' craft queues have asked this one for items. It is grouped by recipient, one row per item with the amount. What can't go from the bags is greyed: "×n in bank — withdraw first" for the part in the bank, "×n not in bags" for the rest.

**Send requested**, the button above it, labelled **Send to <name> (N)** the same way (**Send requested (0)** when nothing requested is in the bags), mails exactly those amounts: subject `Requested 1/2`, up to 12 stacks per mail, one recipient after another (by name). Whole stacks are used where they add up; otherwise the remainder is split off the smallest larger stack into a free bag slot first, one split at a time, and the run carries on once the bags settle. With no free slot in a plain bag the run stops with "Needs a free bag slot to split a stack". The run works from the requests as they were when you pressed the button, less what it has sent since, so nothing goes twice. It is disabled when nothing requested is in the bags, from a Reply, and while a mail is being sent.

Pressing Mail items in combat starts the run as soon as combat ends.

### Withdraw requested

With CraftPlanner installed, the bank frame gets a **Withdraw requested (N)** button next to Deposit whenever your other characters' craft queues asked this one for items that sit in its bank. It takes out exactly what is still missing from the bags (the part of the requests that bags and bank cover, less what the bags hold), splitting a stack when needed, one move per bag update. Then use Send requested at the mailbox. When the bags run out of free slots it moves what fits and shows "Not enough free bag space" under the button and in its tooltip.
