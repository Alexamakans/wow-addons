# EmoteWheel

A wheel of emotes, like the ping wheel. Hold a key, point at an emote, let go.

- **Key:** Options > Keybindings > **EmoteWheel**. Nothing is bound until you pick a key.
- **Sharing a key with the ping:** the game does some actions (the ping, movement) whenever their key is pressed, even with a modifier held. So with the wheel on Shift+Mouse5 and the ping on Mouse5, Shift+Mouse5 does both. `/emotewheel` then shows **Fix**: it removes Mouse5 from your key bindings and has EmoteWheel do the ping on Mouse5 instead, only while Shift isn't held. That works in combat too. **Undo** puts the binding back. If you turn EmoteWheel off without pressing Undo, Mouse5 does nothing until you bind it again. This works for any key and action, not just Mouse5 and the ping.
- **Hold** the key: the wheel opens at the cursor. Release over an emote to do it, or in the centre to cancel.
- **Tap** the key: the wheel stays open. Click an emote, or right-click or press Esc to close. Turn this off with **A quick tap keeps the wheel open**.
- **/emotewheel** (or **/ewheel**, or **Choose** in Esc > Options > AddOns > EmoteWheel): choose 1 to 16 emotes and their order (the first is at the top, then clockwise). The list holds every emote in the game. Emotes tagged *animation* make your character move and *voice* ones play a sound.
- Emotes go to your target, as the slash command does. The list is shared by all your characters.

The background, pointer and close button use the ping wheel's art. The game only has the ring and highlight for exactly 4 wedges, so EmoteWheel draws those itself to support any count.

## Tests

```sh
luajit tests/run.lua   # from emote-wheel/: the wedge maths
```
