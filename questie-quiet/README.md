# QuestieQuiet

A World of Warcraft: Forever addon (interface 16001) that hides Questie's announcements in group chat.

Questie can post messages such as `{rt1} Questie: Picked up [A Letter] which starts [The Quest]!` to party, raid and instance chat. QuestieQuiet hides those messages, whether you or a group member sent them. It also catches them after Questie's own filter has swapped the marker for its logo, and handles the French (`Questie :`) and Russian (`{звезда}`) forms.

Their chat bubbles are hidden too. Inside dungeons and raids the game doesn't let addons touch chat bubbles, so bubbles there still show (the chat lines are still hidden).

Messages Questie prints only in your own chat window (`[Questie] ...`) are left alone. Nothing else in party or raid chat is touched.

## Install

Link or copy the `QuestieQuiet` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **QuestieQuiet**: turn the hiding on or off.

## Tests

```sh
cd questie-quiet && luajit tests/run.lua
```
