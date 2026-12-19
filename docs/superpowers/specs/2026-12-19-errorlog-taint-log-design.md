# ErrorLog: keep the taint log on

**Why:** a blocked action ("Interface action failed because of an AddOn") names
only the addon and function. The cause (which addon-written value tainted the
call) is only in `_forever_/Logs/taint.log`, and only when the `taintLog` CVar
is on. It's off by default (0), so the detail was missing when a block happened.

**Approaches:**
- Copy the taint log into ErrorLog's data. Not possible: addons can't read files.
- Keep `taintLog` on from ErrorLog, and read `Logs/taint.log` from disk next to
  ErrorLog's SavedVariables (chosen).
- Level 2 instead of 1: logs every tainted read, the file gets huge; rejected.

**Design:** an option "Keep the taint log on" (`taintLog`, default on). At login,
when it's on, ErrorLog raises the CVar to 1 if it's lower (a manual 2 stays).
Turning the option off sets the CVar to 0. Blocked-action details in the window
point at `Logs\taint.log`.

**Verified 2026-12-19:** `SetCVar("taintLog","1")` from `/run` works; the
default is 0.
