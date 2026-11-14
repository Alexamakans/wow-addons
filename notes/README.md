# Notes

A World of Warcraft: Forever addon (interface 16001): free-text notepads, like RuneLite's Notes plugin for Old School RuneScape. There are two notes:

- **Account:** the same on every character on your account.
- **Character:** this character's own note. Each character has its own.

Tabs under the window switch between them. The window opens on whichever you had open last.

- `/notes` opens or closes the window. `/notes account` and `/notes character` open it on that note. You can also bind a key to it (Key Bindings → AddOns → Notes), or use the button in Esc → Options → AddOns → **Notes**.
- Each note is a single text field. Type anything; Enter starts a new line. It scrolls when the text gets long.
- Notes are saved as you type. The game writes them to disk when you log out or `/reload`, so a client crash loses what was typed since then.
- Drag the title to move the window, and the corner grip to resize it. Both are remembered.
- Esc stops typing; Esc again closes the window.

## Install

Link or copy the `Notes` folder into `_forever_/Interface/AddOns/` and restart the client.

## Tests

There is no logic of its own to test. `luajit shared/tests/run.lua` (from the repository root) checks that it loads, builds its options and runs `/notes`.
