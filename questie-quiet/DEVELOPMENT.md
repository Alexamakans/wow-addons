# QuestieQuiet: development

For working on QuestieQuiet in this repository. What it does is in [`QuestieQuiet/README.txt`](QuestieQuiet/README.txt), which ships with the addon.

## Install

Link or copy the `QuestieQuiet` folder into `_forever_/Interface/AddOns/` and restart the client.

## Tests

```sh
cd questie-quiet && luajit tests/run.lua
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that hides Questie's announcements in group chat.

Questie can post messages such as `{rt1} Questie: Picked up [A Letter] which starts [The Quest]!` to party, raid and instance chat. QuestieQuiet hides those messages, whether you or a group member sent them. It also catches them after Questie's own filter has swapped the marker for its logo, and handles the French (`Questie :`) and Russian (`{звезда}`) forms.

Their chat bubbles are hidden too. Inside dungeons and raids the game doesn't let addons touch chat bubbles, so bubbles there still show (the chat lines are still hidden).

Messages Questie prints only in your own chat window (`[Questie] ...`) are left alone. Nothing else in party or raid chat is touched.
