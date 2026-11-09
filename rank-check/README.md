# RankCheck

A World of Warcraft: Forever addon (interface 16001) that tells you when a spell on your action bars is not the highest rank you know.

- A large red arrow bounces over each action button holding a lower rank, pointing down at the center of the icon.
- A chat message lists lower-rank spells when they show up, for example right after you learn a new rank. Each spell is reported once per session.
- `/rankcheck` lists them at any time. It checks every action bar page, including stance and form pages.

Ranks are checked with the client's `C_ActionBar.IsHighestSpellRank`. Markers only appear on Blizzard's action bars, not on bars from other addons. Checks pause during combat and run again when it ends.

## Install

Link or copy the `RankCheck` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **RankCheck**, or `/rankcheck options`.

## Commands

| Command | Effect |
|---|---|
| `/rankcheck` (`/rcheck`) | List spells on your bars that have a higher rank |
| `/rankcheck marker` | Toggle the button markers |
| `/rankcheck announce` | Toggle chat messages |
