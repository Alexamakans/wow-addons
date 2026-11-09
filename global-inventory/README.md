# GlobalInventory

A World of Warcraft: Forever addon (interface 16001) that shows what all your characters own: in item tooltips, in a search window and in the profession window.

## What it tracks

- Bags 0–4, the reagent bag and the keyring. They are read whenever they change.
- The bank (character bank tabs). It can only be read while the bank is open, so it is as old as your last visit.
- Mail. It is read when the mailbox is open. Mail you send to your own characters is credited to them immediately. Returned mail is credited back to the sender. Only the mails the mailbox shows (about 50) are read. Attachments in mail beyond that are not counted until the inbox shrinks.
- Equipped items and gold.

Characters are grouped by realm ID (taken from the character GUID) plus faction. You only see characters in your own group. Nothing from another realm or faction is shown, and mail sent to those characters is ignored. Guild banks are not tracked.

## Tooltips

Item tooltips get a line with the count for each character, with the location breakdown. Bank and mail entries older than a day show their age, like "(3d)". Turn this off with the **Show counts in item tooltips** option.

## Professions

- Reagent rows show "(+x)": how many more copies the group owns: the current character's bank and mail, plus other characters' bags, bank and mail. Equipped items are never counted.
- Recipe rows show "(+x)": how many more crafts the group's actual stock allows, beyond what the current character can make. Reagents sold by vendors are not assumed, and equipped items are never counted.

Each can be turned off in the options.

## Search window

- Fuzzy search. Exact matches rank highest, then prefix, word-start, substring and subsequence matches.
- Click an item to expand per-character rows.
- A footer shows the group's total gold. Hover it to see each character's gold.
- Shift-click an item to link it, ctrl-click to preview it.
- Esc closes it.

There is a draggable minimap button, and a key binding under Key Bindings → AddOns.

## Install

Link or copy the `GlobalInventory` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **GlobalInventory**.

- Show minimap button.
- Show counts in item tooltips.
- Show (+x) on profession reagents.
- Show (+x) in the recipe list.
- **Forget a character** deletes everything saved about one of your other characters, after a confirmation.

## Commands

| Command | Effect |
|---|---|
| `/gi` (`/globalinventory`) | Open/close the window |
| `/gi <text>` | Open the window with a search for `<text>` |

## Tests

```sh
luajit tests/run.lua          # from global-inventory/
luajit shared/tests/run.lua   # from the repository root
```
