# MailStash

A World of Warcraft: Forever addon (interface 16001) that adds a **Mail items** button to the Send Mail tab, at the end of the Subject row. It mails everything this character isn't using to your bank alt, 12 stacks per mail, after showing you the list.

## Using it

- **▾ next to To:** pick a recipient from your default destination, your routing destinations and your other characters on this realm and faction. "Make … the default" sets whatever is in the To: box as the default destination. A character shows up in the list once it has logged in with MailStash.
- **Mail items (N):** N is how many bag stacks would go. Clicking it opens the panel and loads the first mail: recipient, subject `Stash 1/3` and up to 12 attachments. Press the normal **Send**. When the mail is out, the next one loads by itself.
- **The panel**, docked right of the mailbox:
  - Untick an item to skip it for this mailbox visit.
  - Right-click an item to **Always keep** it, **Send to…** another character, or **Send all <subcategory> to…** another character (Herb, say).
  - Open **Kept** to see what stays and why. Right-click there to **Always send**.
- A send the game doesn't answer within 15 seconds counts as failed. If the success arrives later, the run carries on.
- Editing the recipient or the attachments yourself stops the run. Press Mail items again to start over from your current bags.
- When the default destination is empty or this character, Mail items is disabled.

Gold is never sent.

## What stays

An item is decided in this order:

1. On your **keep list** → kept.
2. A routing rule sends it to **this character** → kept.
3. On your **always-send list**, or matched by a **routing rule** → sent (to the rule's character, else the default).
4. A **default keep category** (each can be turned off in the options): potions, elixirs, flasks, food & drink, bandages, class reagents, ammo, profession tools (mining pick, skinning knife, blacksmith hammer, arclight spanner, gyromatic micro-adjustor, enchanting rods, fishing poles) → kept.
5. Everything else → sent to the default destination.

Bound, locked, quest and conjured items are never touched. Item rules beat category rules. An item that the game refuses to attach is listed under Kept as "can't be mailed" until `/reload`.

Pressing Mail items in combat starts the run as soon as combat ends.

## Options

Esc → Options → AddOns → MailStash:
- the default destination
- autofill of the To: box
- the keep categories
- the lists (click an entry to remove it)
- **Send the next mail by itself** (off by default)

## Untested in game

1. Attaching works: each stack is picked up (`C_Container.PickupContainerItem`) and dropped into its own attachment slot (`ClickSendMailItemButton(i)`). This assumes the drop happens at once. If everything ends up under Kept as "can't be mailed", it doesn't. A pickup can never use or equip an item. Also try Mail items from a Reply, then Send: the run must stop, because the game switches to the Inbox.
2. A send the game doesn't answer within 15 seconds shows "failed". Pressing Mail items then waits up to 30 more seconds for the answer without touching the mail. A mail you send yourself after a timeout never restarts the run.
3. After Send, the next mail loads (recipient, subject and items) and isn't wiped by the game's own reset.
4. **Send the next mail by itself** works. If the game requires a click for every mail, remove the option.
5. Recipients with surnames (`<first> <last>`) arrive.
6. Conjured items are left out (read from the "Conjured Item" tooltip line). Any other item the game won't mail is skipped, and the run carries on.
7. Typing in To:, picking a name from ▾, clicking an attachment, or right-clicking a bag item stops the run. The addon's own fills don't.
8. The panel docks cleanly next to the mailbox, and the Mail items button at the end of the Subject row fits, with the shortened Subject box still usable.
9. The To: box is filled with the default destination when the Send Mail tab opens.
10. The keep categories and tool item IDs catch what they should (class reagents are Miscellaneous → Reagent on Forever).
11. All 12 attachments land when attached in one go. Items still locked in the bag are waited for, up to about 3 seconds. A refused item shows a red error and ends up under Kept as "can't be mailed". If a stack neither attaches nor stays in its slot, or never arrives, the run stops ("Stopped: some items didn't attach") and never retries.
12. Whether the game fires `MAIL_FAILED` for a refused attachment. Either way the run should carry on, because only a failure while sending ends it.

## Install

Link or copy the `MailStash` folder into `_forever_/Interface/AddOns/` and restart the client.

## Tests

```sh
luajit tests/run.lua          # from mail-stash/
luajit shared/tests/run.lua   # from the repository root
```
