# QuestieQuiet: development

For working on QuestieQuiet in this repository. What it does is in [`QuestieQuiet/README.txt`](QuestieQuiet/README.txt), which ships with the addon.

## Install

Link or copy the `QuestieQuiet` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

```sh
cd questie-quiet && luajit tests/run.lua
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that hides Questie's announcements in group chat.

Questie can post messages such as `{rt1} Questie: Picked up [A Letter] which starts [The Quest]!` to party, raid and instance chat. QuestieQuiet hides those messages, whether you or a group member sent them. It also catches them after Questie's own filter has swapped the marker for its logo, and handles the French (`Questie :`) and Russian (`{звезда}`) forms.

Their chat bubbles are hidden too. Inside dungeons and raids the game doesn't let addons touch chat bubbles, so bubbles there still show (the chat lines are still hidden). Bubbles there are forbidden frames (`C_ChatBubbles.GetAllChatBubbles(false)` leaves them out). The **No bubbles in dungeons** option (`instanceBubbles`, off by default) works round that in `Instance.lua`: on `PLAYER_ENTERING_WORLD` and `ZONE_CHANGED_NEW_AREA`, in a `party` or `raid` instance it sets the `chatBubblesParty` and `chatBubblesRaid` CVars to 0 if they were on, and sets them back to 1 on leaving. Which ones it turned off is saved in `QuestieQuietState.turnedOff`, so a reload or crash inside still restores them.

Untested in game: whether hiding a bubble's frame works outside instances (the user has seen Questie bubbles, at least in dungeons), and whether `SetCVar` on these two CVars takes effect straight away inside an instance.

Messages Questie prints only in your own chat window (`[Questie] ...`) are left alone. Nothing else in party or raid chat is touched.
