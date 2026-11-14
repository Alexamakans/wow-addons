# Notes

A World of Warcraft: Forever addon (interface 16001): one free-text notepad, like RuneLite's Notes plugin for Old School RuneScape.

- `/notes` opens or closes the window. You can also bind a key to it (Key Bindings → AddOns → Notes), or use the button in Esc → Options → AddOns → **Notes**.
- The window is a single text field. Type anything; Enter starts a new line. It scrolls when the text gets long.
- The note is saved as you type, and is the same for every character on your account. The game writes it to disk when you log out or `/reload`, so a client crash loses what was typed since then.
- Drag the title to move the window, and the corner grip to resize it. Both are remembered.
- Esc stops typing; Esc again closes the window.

## Install

Link or copy the `Notes` folder into `_forever_/Interface/AddOns/` and restart the client.

## Tests

There is no logic of its own to test. `luajit shared/tests/run.lua` (from the repository root) checks that it loads, builds its options and runs `/notes`.
