# ErrorLog: development

For working on ErrorLog in this repository. What it does is in [`ErrorLog/README.txt`](ErrorLog/README.txt), which ships with the addon.

## Install

Link or copy the `ErrorLog` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

No tests of its own. `luajit shared/tests/run.lua` (repository root) loads it against the stub client.

## How it works

- **Lua errors and warnings.** It doesn't replace the game's error handler. Forever's `Blizzard_ScriptErrors` (loaded for every game type) sends each error to the handlers registered with `AddLuaErrorHandler`. `ScriptErrorsFrame`'s handler and its `LUA_WARNING` event both call `ScriptErrorsFrame:DisplayMessageInternal(message, messageType, stack, locals)` (type 0 error, 1 warning). That happens whether or not the `scriptErrors` CVar shows the popup. `Core.lua` post-hooks that method with `hooksecurefunc`. Errors from before ErrorLog loaded (addons that load earlier in the alphabet) are already in `ScriptErrorsFrame.errorData` and get copied once when it loads.
- **Blocked actions.** `ADDON_ACTION_BLOCKED` and `ADDON_ACTION_FORBIDDEN` give `(addon, function)`. `MACRO_ACTION_BLOCKED` and `MACRO_ACTION_FORBIDDEN` give `(function)`. They have no stack: the event fires after the call was refused.
- **Taint log.** The blocked events don't say what tainted the call; the game writes that to `_forever_/Logs/taint.log` while the `taintLog` CVar is 1 or more (default 0). Addons can't read files, so ErrorLog only keeps the CVar on: with the `taintLog` setting (default on) it raises the CVar to 1 at load if it's lower, leaving a hand-set 2 alone; turning the setting off sets it to 0. `SetCVar("taintLog", "1")` from addon code works (verified 2026-12-19 with `/run`). Claude reads `taint.log` next to the SavedVariables.
- **Storage.** `ErrorLogData.entries` is account-wide and ordered by last seen, newest last. Each entry holds `kind`, `message`, `stack`, `locals`, `addon`, `count`, `first`, `last` (`time()`), `character` and `build`; blocked actions also `combat` (`true`, `false`, or `"both"` once it has happened in and out of combat). An entry with the same kind, message and stack counts up and moves to the end. The list keeps 500 entries, and each stack or locals text is cut at 8000 characters. Secret values are stored as `<secret>`.
- **Window.** `ns.NewWindow` + `ns.ScrollList` on top, and a `ScrollingEditBoxTemplate` box below with the selected entry. The box puts its text back if it's typed into.

Claude can read the saved file at `_forever_/WTF/Account/<account>/SavedVariables/ErrorLog.lua` after a `/reload`.

## Not yet checked in game

- That the `DisplayMessageInternal` hook sees errors (with the popup on and off), and that hooking it doesn't stop Blizzard's popup from working.
- That errors from addons that loaded earlier are picked up from `errorData`.
- That `ADDON_ACTION_BLOCKED` reaches addons and gives the addon name.
- That the CVar set at load stays on through the session and `taint.log` fills in when an action is blocked.
- The window's layout, the read-only box and copying from it.
