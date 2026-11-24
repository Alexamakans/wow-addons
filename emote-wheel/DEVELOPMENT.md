# EmoteWheel: development

For working on EmoteWheel in this repository. What it does is in [`EmoteWheel/README.txt`](EmoteWheel/README.txt), which ships with the addon.

## Install

The `EmoteWheel` folder is symlinked into `_forever_/Interface/AddOns/`. Restart the client (or `/reload`) after changes. Bindings.xml is read only at client start.

## Tests

```sh
luajit tests/run.lua   # from emote-wheel/: wedge maths, wheel data, slices, key guard
```

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

Wheels of emotes and chat lines, like the ping wheel. Hold a key, point at a slice, let go.

- **Wheels and keys:** up to 4 named wheels (`ns.MAX_WHEELS`), each on its own binding slot, `EMOTEWHEEL_OPEN` to `EMOTEWHEEL_OPEN4` in `Bindings.xml` (all declared up front, each calling `EmoteWheel_OnKey(slot, keystate)`). Options > Keybindings > **EmoteWheel** lists them. Nothing is bound until you pick keys. The game lists only bindings declared in `Bindings.xml` when the addon loads, so all 4 are always there; labels are set at runtime through `BINDING_NAME_<action>` to `Emote wheel: <name>`, or `Emote wheel: (none) N` for a slot with no wheel.
- **Editor** (`/emotewheel`, `/ewheel`, or **Choose** in Esc > Options > AddOns > EmoteWheel): a 600x480 window. Wheels are the game's standard tabs hanging below it; **+** adds a wheel (up to 4); **Rename** and **Delete** act on the selected one. Slices are 1 to 16, first at the top, then clockwise. **Character-specific wheels** switches this character to its own set (a copy of the shared one at first); unticking returns to the shared set, and neither is lost. Existing saved data (key, emotes, Fix) is migrated into wheel 1.
- **Slices** are a game emote or a typed line. **Add line** takes `/e`, `/say` or `/yell`, an optional name (shown on the wheel instead of the text) and text up to 255 bytes. Enter in the text box saves (the template's default Enter handler, which inserts a new line, is removed with `UnregisterEventsByEventTable`); pasted new lines are saved as spaces. Emotes go to your target, as the slash command does. Emotes tagged *animation* make your character move and *voice* ones play a sound.
- **Hold** the key: the wheel opens at the cursor. Release over a slice to do it, or in the centre to cancel.
- **Tap** the key: the wheel stays open. Click a slice, or right-click or press Esc to close. Turn this off with **A quick tap keeps the wheel open**.
- **Say and yell** are protected: the game sends them only from a key press (or click). A plain hold-and-release sends directly. If the modifier is let go before the key, the release is only seen by polling, so the wheel stays open with "Click to say it" / "Click to yell it" in the centre; a click, or pressing the key again, sends it.
- **Sharing a key with the ping:** the game does some actions (the ping, movement) whenever their key is pressed, even with a modifier held. So with a wheel on Shift+Mouse5 (or Ctrl+Mouse5) and the ping on Mouse5, that key does both. `/emotewheel` then shows **Fix**: while the modifier is held, EmoteWheel takes the ping off Mouse5 for the moment and puts it back the instant it is released. Your saved key bindings stay as they are, so Mouse5 pings as before, on unit frames too. In combat key bindings can't change, so there the key still does both. **Undo** turns this off. This works for any key and action, not just Mouse5 and the ping.
  - KeyGuard lifts only one plain key at a time. Two wheels on the same modifier with different guarded plain keys (Shift+Mouse4, Shift+Mouse5): only the first is lifted.
  - Undo on a wheel whose plain key another wheel also guards leaves the guard on, and says "Still on: another wheel uses this key."

The background, pointer and close button use the ping wheel's art. The game only has the ring and highlight for exactly 4 wedges, so EmoteWheel draws those itself to support any count.

## APIs

- `C_ChatInfo.SendChatMessage` (falling back to `SendChatMessage`) sends `/e`, `/say` and `/yell` lines. It is `HasRestrictions`: say and yell only work from a hardware event (key press or click); behaviour inside instances is unchecked.
- `C_ChatInfo.PerformEmote` for game emotes (`HasRestrictions` too).
- `BINDING_NAME_*` globals set at runtime for the key labels (see above). `PanelTemplates_TabResize` and `PanelTemplates_DeselectTab` for the tabs.
- See `docs/forever-notes.md` for how each was verified.

## Not yet tested in game

From the design's "To check in game":

- Plain Mouse5 and unit-frame pings still work with a wheel on Ctrl+Mouse5. (Verified 2026-11-24: Ctrl+<ping key> opens its wheel without a ping out of combat; in combat it also pings, as designed.)
- `/say` and `/yell` from a key release send outdoors; the release-poll path falls back to a click and the click sends.
- `SendChatMessage` with `EMOTE` works from addon code; behaviour in instances.
- The per-character toggle survives a relog on both characters.
- Keybindings labels change on rename (with the Settings window open and after reopening).
- Existing users: key, emotes and Fix carried over.

Also:

- Esc with the Add line form open closes only the form, not the editor.
- Layout with a 24-character wheel name and several long tab names.
- The centre hint is drawn under the close icon and may be hard to read.
- A plain hold-and-release over a /say slice sends directly every time.
- Earlier unverified assumptions (vertex offsets, background size) are listed in the project notes.
