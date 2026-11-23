# EmoteWheel: several wheels, custom lines, Ctrl keys

Date: 2026-11-23. Addon: `emote-wheel/EmoteWheel`. Read `docs/forever-notes.md` and
`emote-wheel/DEVELOPMENT.md` first; how the ping clash works today is at the top of
`KeyGuard.lua`.

## Why

The user plays mostly RP. One wheel of 16 game emotes isn't enough: they want, for
example, a wheel of moods (`/e leans against the bar`, game emotes) and a wheel of
spoken lines (`/say Well met, traveller.`), each on its own key, and some characters
with wheels of their own.

## Goals

1. **Wheels made as needed, up to 4**: added, named, deleted in `/emotewheel`, each with
   its own key set in the game's Keybindings window. (The user asked whether the count
   could be fully dynamic; the game can't add bindings at runtime, and they chose a cap of 4.)
2. **Ctrl works as well as Shift** for sharing a key with the ping: with wheel 1 on
   Shift+Mouse5, wheel 2 on Ctrl+Mouse5 and the ping on Mouse5, each modified press
   opens only its wheel, and plain Mouse5 still pings (on unit frames too).
3. **Custom slices**: a line of text sent as a custom emote (`/e`), `/say` or `/yell`.
4. **Per-character or per-account wheels**, chosen per character, like the game's own
   "Character Specific Keybindings" checkbox.

## Non-goals

- More than 4 wheels, or keys picked inside EmoteWheel.
- Hiding unused slots in Keybindings (the game has no way to).
- Other chat types (party, raid, whisper, channels), macros, `/script`.
- Per-character copies of the wheel size and "tap keeps open" options: they stay
  account-wide.
- Polished wheel labels for long lines (the user: "we can polish later").

## Anti-goals

- **A line silently not sent.** If the game would block a /say or /yell, the user must
  get a way to send it (see "Say and yell need a key press"), never a no-op.
- **Breaking what works today.** The existing key, chosen emotes and Fix keep working
  after the update with no action from the user.
- **Losing the ping** on plain Mouse5 or unit frames, at any moment (the reason the
  current KeyGuard design exists: an earlier Fix that removed the saved ping binding
  broke unit-frame pings, reported 2026-11-15).

## Approaches

Picked: **fixed binding slots + one guard per wheel key.**

- **Fixed binding slots (picked).** `Bindings.xml` declares `EMOTEWHEEL_OPEN` (wheel 1,
  so the current binding keeps working) and `EMOTEWHEEL_OPEN2`..`EMOTEWHEEL_OPEN4`.
  Keys are set in Options > Keybindings and follow the game's account/character
  binding sets for free. Wheels live in those slots; the count is dynamic up to 4.
  Forever's Settings code (`Blizzard_SettingsDefinitions_Frame/Keybindings.lua`) only
  lists what `Bindings.xml` declared at addon load: no runtime bindings, no hiding.
- *Rejected: EmoteWheel captures keys itself and applies them as override bindings.*
  Unlimited wheels, but the keys don't show in the Keybindings window, and the ping
  check (`GameEvent.HandleGlobalMouseEvent`) works on saved bindings, so KeyGuard
  would need a new mechanism. More untested game behaviour for wheels the user won't use.
- **Guard per wheel key (picked).** KeyGuard watches every modified key of every wheel.
- *Rejected: one "guard the plain key under any modifier" switch.* It would also lift
  the ping for combinations the user never bound (Alt+Mouse5).

## Design

### Saved data

`EmoteWheelData` (account) and a new `EmoteWheelCharData` (`SavedVariablesPerCharacter`).

```lua
EmoteWheelData = {
    -- Indexed by binding slot 1-4; a nil slot has no wheel (gaps allowed).
    wheels = { [1] = { name = "Moods", slices = { ... } }, [3] = { ... } },
    guards = { ["BUTTON5"] = "TOGGLEPINGLISTENER" }, -- plain key -> action it guards
    lifted = { key = "BUTTON5", action = "TOGGLEPINGLISTENER", saved = true } or nil,
    editorPoint = { ... },
}
EmoteWheelCharData = {
    own = false,      -- true: this character uses its own wheels
    wheels = { ... }, -- this character's copy (kept when `own` is unticked)
}
```

A slice is one of:

```lua
{ emote = "WAVE" }                                          -- a game emote token
{ chat = "EMOTE" | "SAY" | "YELL", text = "...", name = "Lean" } -- name optional
```

**Migration** (on load, once): an old `EmoteWheelData.emotes` list of tokens becomes
slot 1's wheel, named "Emotes"; an old `guard = { key, action }` becomes
`guards[key] = action`. The old fields are then removed. No data at all → one wheel
in slot 1, "Emotes", with `DEFAULT_EMOTES`. `lifted` and the old `moved` keep their current login repair.

**Ticking "Character-specific wheels"** copies the account wheels into
`EmoteWheelCharData.wheels` if the character has none yet, then sets `own = true`.
Unticking sets `own = false` and keeps the copy. One accessor (`ns.Wheels()`) returns
whichever set is active; nothing else reads the tables directly.

Guards stay account-wide: they describe the client's bindings, not a character.

### Wheels and slots

- **Add wheel** (editor) puts a new wheel, named "Wheel N" by default, in the lowest
  free slot; disabled when all 4 are used.
- **Rename** edits the name (1–24 characters, my call).
- **Delete** (after a confirm) empties the slot. Other wheels **don't move**, so each
  keeps its key; the next new wheel fills the gap. Deleting the last wheel is allowed.
- The game's key on a slot stays bound when its wheel is deleted; pressing it shows
  "EmoteWheel: no wheel on this key. Add one in /emotewheel." in the error area.
- No reordering of wheels: a wheel's position is its key slot (my call; reordering
  would move keys).

### Keys and bindings

- `Bindings.xml`: four bindings, `EMOTEWHEEL_OPEN`, `EMOTEWHEEL_OPEN2`, `_OPEN3`,
  `_OPEN4`, all `runOnUp="true"`, `category="BINDING_HEADER_EMOTEWHEEL"` (not `header=`,
  which showed a bindable HEADER_ row), calling `EmoteWheel_OnKey(n, keystate)`.
  **Labels follow the wheels**: `BINDING_NAME_<action>` is set at runtime to
  "Emote wheel: <name>" for a used slot and "Emote wheel: (none) N" for an empty one,
  and refreshed whenever wheels are added, renamed, deleted, or the per-character set
  changes. The Keybindings row reads it via `GetBindingName` when it's drawn
  (`Blizzard_Keybindings.lua`), so it should update; unverified in game.
- Pressing another wheel's key while one is open closes it and opens that one.
- The wheel remembers **which of its keys opened it**: the bound key (a wheel can have
  two) whose modifiers are exactly those held, else the first. The "is the key still
  held" check in `Wheel.lua` uses that key's base, not wheel 1's.

### KeyGuard with several wheels

- Every modified key bound to any of the 4 wheel actions is a **wheel key**.
- `Conflict(n)` for wheel n: a wheel key of wheel n whose plain key has a saved action
  that isn't a wheel action and isn't guarded (`guards[base] == that action`).
- `Fix(n)` adds `guards[base] = action` for wheel n's conflicts. `Undo(n)` removes the
  guards on wheel n's plain keys **only if no other wheel's key still needs them**;
  otherwise it leaves them (the editor says so).
- **Lifting:** on `MODIFIER_STATE_CHANGED`, if the held modifiers exactly match some wheel
  key whose plain key is guarded (and every existing condition holds: out of combat,
  plain key not already down, no keyboard focus, Settings closed), lift that plain key's
  binding. Only one plain key can be lifted at once (`lifted` stays a single record).
  If two wheel keys with different plain keys share the same modifiers (Shift+Mouse5,
  Shift+Mouse4, both guarded), lift both: `lifted` becomes a list. Builder's call
  whether to support that or only the first; the user's setup is one plain key.
- **Putting back:** the watcher's per-frame check puts back as soon as the held
  modifiers no longer match the wheel key that caused the lift. Changing straight from
  Shift to Ctrl (both wheel keys on Mouse5) keeps the lift; Shift to Alt puts it back.
- Everything else stays: putback on `PLAYER_REGEN_DISABLED` and logout, login repair,
  the `SaveBindings` hook, a manual rebind while lifted winning.

There's no Ctrl-specific code: Ctrl is the same as Shift once every wheel key is
watched. Check in game that Ctrl+Mouse5 doesn't hit any other default Ctrl+click
behaviour (none known).

### Sending lines

- `{ emote = token }`: `C_ChatInfo.PerformEmote` as today.
- `{ chat = ..., text }`: `C_ChatInfo.SendChatMessage(text, chat)` (fallback
  `SendChatMessage`). Forever documents it `HasRestrictions` and
  `RestrictedForMacroChatMessages`. `EMOTE` is expected to work from addon code; `SAY`
  and `YELL` outdoors need a hardware event (a key press or click).
- Text is trimmed; empty text can't be saved. Max 255 characters (the chat limit).

### Say and yell need a key press

The wheel confirms in three ways:
1. the binding's key-up (a hardware event),
2. a click in tap mode, or pressing the key again (hardware events),
3. the **release poll** in `Wheel.lua update()`: when the user lets go of the modifier
   before the key, the release goes to the plain key's binding, so the wheel notices the
   key is up on its own. That is not a hardware event.

On (3), if the selected slice is `SAY` or `YELL`, the wheel doesn't send: it switches to
click mode (as after a tap) with that slice still highlighted, and shows a short hint
in the centre ("Click to say it"). Emotes and `/e` lines send as before.

### The wheel

- Labels: emote label as today; for a line, its `name`, else the start of the text cut
  to about 14 characters with "..." (not "…": the game font lacks some symbols, e.g. →). The
  hovered slice's full text shows in a tooltip-style line under the wheel. A small
  prefix or colour marks say/yell ("Say:"/"Yell:" or chat colours): builder's call.
- Opening a wheel with no slices shows the existing error, naming the wheel.
- Still 1–16 slices per wheel.

### The editor (`/emotewheel`)

- **A tab per wheel** along the top (its name), plus **+** to add one while fewer than 4.
  The selected wheel has Rename and Delete. Each tab shows that wheel's slices on the
  left and its key/Fix/Undo footer at the bottom. No wheels → a message and the + only.
- **Character-specific wheels** checkbox (with the character's name in its tooltip).
- Left list: slices as today (move up/down, remove). Text rows show their kind
  (`/e`, `/say`, `/yell`) and name or text; clicking one opens it for editing.
- Right side: the emote list as today, plus an **Add line** button. Adding or editing a
  line shows a small form: kind (`/e`, `/say`, `/yell`), name (optional), text,
  Save / Cancel (my call; the user only asked for the three kinds). Layout (replacing the right list while open, or a dialog) is the
  builder's call; the user cares that typing a line has room.
- A game emote can be on a wheel once; lines can repeat.
- The **Defaults** button is dropped: with named wheels it means little. A new wheel
  starts empty; the first-ever wheel gets `DEFAULT_EMOTES` (my call).
- Options panel: "Choose" still opens the editor.

### Docs

Update `README.txt` (players), `DEVELOPMENT.md`, `docs/forever-notes.md` with anything
verified, and the `.toc` (`SavedVariablesPerCharacter: EmoteWheelCharData`, version bump).

## Tests (minimal)

- Migration from the old saved format (emotes list, `guard`).
- KeyGuard with two wheels on Shift+Mouse5 and Ctrl+Mouse5: lift under each modifier,
  put back on release, keep the lift across Shift→Ctrl, Undo of one wheel keeping the
  guard the other needs. Extends the existing stub in `tests/run.lua`.
- The label shortening.

## To check in game afterwards

- Ctrl+Mouse5 opens wheel 2 without a ping; plain Mouse5 and unit-frame pings still work.
- `/say` and `/yell` from a key release send outdoors; the release-poll path falls back
  to a click and the click sends.
- `SendChatMessage` with `EMOTE` works from addon code; behaviour in instances.
- The per-character toggle survives relog on both characters.
- Keybindings labels change on rename (with the Settings window open and after reopening).
- Existing users: key, emotes and Fix carried over.

## Left to the builder

Editor layout details, label styling for say/yell, the line-form layout, and whether
several plain keys can be lifted at once.
