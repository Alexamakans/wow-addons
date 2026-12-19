ErrorLog
========

Keeps every Lua error and every blocked addon action, so you can read them
later or send them to whoever maintains the addon.

- Saves Lua errors and warnings with their stack and local values, whether
  or not the game's error popup is turned on.
- Saves "Interface action failed because of an AddOn" (blocked actions) and
  the "disable this addon?" popups, with the addon and function named.
- Keeps the game's taint log on, so the cause of each blocked action is
  written to Logs\taint.log in the game folder (turn it off in the
  options).
- The same error again only counts up; the list keeps the last 500.
- Everything is saved to disk when you /reload or log out, in
  WTF\Account\<account>\SavedVariables\ErrorLog.lua.

COMMANDS

/errorlog or /elog   Show or hide the log window.

In the window, click an error to see all of it below. Click into the text,
then Ctrl+A and Ctrl+C to copy it. "Clear all" deletes the saved errors.

OPTIONS

Esc > Options > AddOns > ErrorLog has a button that opens the window, and
"Keep the taint log on" (on by default).
