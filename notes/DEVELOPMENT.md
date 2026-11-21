# Notes: development

For working on Notes in this repository. What it does is in [`Notes/README.txt`](Notes/README.txt), which ships with the addon.

## Install

Link or copy the `Notes` folder into `_forever_/Interface/AddOns/` and restart the client.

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

All notes are saved for the whole account, which is what lets one character read another's. A character's note from the first version (kept only on that character) moves in the first time you log in on it.
