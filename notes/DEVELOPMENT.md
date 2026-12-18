# Notes: development

For working on Notes in this repository. What it does is in [`Notes/README.txt`](Notes/README.txt), which ships with the addon.

## Install

Link or copy the `Notes` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
luajit tests/run.lua   # from notes/: saving, listing and moving character notes
```

`luajit shared/tests/run.lua` (from the repository root) checks that it loads, builds its options and runs `/notes`.

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon: free-text notepads, like RuneLite's Notes plugin for Old School RuneScape. There are two notes:

- **Account:** the same on every character on your account.
- **Character:** each character has its own. The tab opens on the character you're playing; the dropdown above the text shows and edits any other character's note. It lists every character with a note (the realm is added for characters on another realm). Emptying a note removes that character from the list.

Tabs under the window switch between them. The window opens on whichever tab you had open last.

- `/notes` opens or closes the window. `/notes account` and `/notes character` open it on that note. You can also bind a key to it (Key Bindings → AddOns → Notes), or use the button in Esc → Options → AddOns → **Notes**.
- Each note is a single text field. Type anything; Enter starts a new line. It scrolls when the text gets long.
- Notes are saved as you type. The game writes them to disk when you log out or `/reload`, so a client crash loses what was typed since then.
- Drag the title to move the window, and the corner grip to resize it. Both are remembered.
- Esc stops typing; Esc again closes the window.
- Ctrl+Backspace deletes back to the start of the word but stops at a line break; at the start of a line it deletes only the line break. The client's own Ctrl+Backspace runs on across line breaks, so `Window.lua` undoes the part of its deletion before the last line break (`Edit.KeepLines`).
- Opening the window with a key (a macro running `/notes`, or the key binding) doesn't type that key into the note. The client also delivers the key to the text field once it has focus. Until the field sees a key go down or up itself, typed text is put back.

All notes are saved for the whole account, which is what lets one character read another's. A character's key is `"First Last-<realm>"`. `GetRealmName()` is empty on Forever, so the realm is the number from the character's GUID (`ns.MyRealmID`), keeping same-named characters on different rulesets apart. Notes saved under the old realmless key (`"First Last-"`) move to the new key the first time that character logs in, unless it already has a note there (then both stay listed). Other realms show as "(realm 6842)" in the dropdown. A character's note from the first version (kept only on that character) moves in the first time you log in on it.

## Not yet checked in game

- Old realmless notes move to the realm-numbered key on login.
- Ctrl+Backspace across a line break (`Edit.KeepLines`), including holding it down. It assumes `GetCursorPosition` counts bytes (a mismatch makes the fix do nothing, never delete more) and that the client changes the text between the edit box's `OnKeyDown` and `OnKeyUp`, as Blizzard's AutoComplete relies on.
- A macro running `/notes` no longer types its key. Ctrl+Backspace with a selection that crosses a line break, the selection ending at the cursor, would also be trimmed back to the line break.
