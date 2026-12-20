# AGENTS.md

World of Warcraft addons for **WoW Forever only**: interface `16001`, build `1.60.1.70938` (generated data may be from an older build: its header says which). Classic-era content on a modern (12.x) client. It is neither retail nor Classic.

Verified Forever facts and how to check new ones: **`docs/forever-notes.md`**. Read it before touching game APIs, and add to it whatever you verify.

## Never assume; verify on Forever

Something working on retail, Classic or in community docs is not evidence that it works on Forever. Before relying on any API, global, event, texture, glyph or game behaviour:

1. **Prefer what the repo already uses.** A game function another addon here already calls has been proven in game.
2. **Otherwise find evidence in Forever's own UI source**, best of all a Blizzard caller in code that loads on Forever. Being documented isn't enough.
3. **Read game data at Forever's build**, not another version's.
4. **If that doesn't settle it, ask the user** to run a short `/run ... print(...)` line in game before building on it. The chat box takes at most **255 bytes**, `/run ` included: count with `printf '%s' '<line>' | wc -c` before sending. Split anything longer into several lines that share globals.
5. **Offline stubs prove nothing about the client.** Only stub a game function after confirming it exists.
6. **Report what still needs checking in game.** Record what gets verified in `docs/forever-notes.md`.

## Repo rules

- **No third-party libraries.** Write it yourself; code shared between addons goes in `shared/`.
- **`shared/Common.lua` is the only copy you edit.** Each addon embeds it as `<Addon>/Common.lua`, first in its `.toc`. Run `scripts/sync-shared.sh` after editing. Use its helpers: `shared/README.md` lists them.
- **No chat output for results.** Show information in windows, tooltips or bars. Chat is for brief errors at most.
- **Tests stay minimal**: pure logic that correctness depends on.
- **Commit straight to `main`.**
- **Never hand-edit generated files.** Change their generator in `scripts/` and rerun it.
- **Layout**: an addon lives in `<addon-dir>/<AddonName>/` with its `.toc`. `README.txt` inside that folder ships with the addon: plain text for players (no markdown, lines up to 78 columns), only what they need. `DEVELOPMENT.md` (install for development, tests, what's untested in game, APIs, full behaviour) and `tests/run.lua` where there are tests sit next to that folder. Designs and plans go in `docs/superpowers/`.
- **Installing is your job, not the user's.** When you add an addon, symlink `<addon-dir>/<AddonName>` into `~/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/` yourself (writing there needs the sandbox disabled). Never tell the user to link or copy it. Leave the older `~/.wine` install alone.
- **Windows**: make them with `ns.NewWindow` and their lists with `ns.ScrollList` (`shared/README.md`), like `vendor-finder/VendorFinder/Window.lua`. Every window remembers where it was dragged.
  - A new frame is shown, and `Hide()` runs `OnHide`. Set scripts only once everything they use exists.
- **Changelog as you go**: when you consider a feature or fix done, add it to `## Unreleased` at the top of `CHANGELOG.md` (create the section if missing) in the same piece of work, without being asked. Write for players, like the existing entries. Later revisions update that entry instead of adding a new one, until it ships in a version. Keep a section's entries sorted alphabetically by their **AddonName** prefix; entries for the same addon stay in the order they were added.
- **Releases**: rename `## Unreleased` to `## Version N (date)` at the top of `CHANGELOG.md`, then run `scripts/package.sh`. To publish it on GitHub, commit and push, then run `scripts/release.sh` (`--dry-run` first to see the notes and attachments).

## Done means

```sh
luajit shared/tests/run.lua                # repo root: helpers, plus every addon loads against a stub client
(cd <addon-dir> && luajit tests/run.lua)
scripts/sync-shared.sh --check
```

All three pass, the change is in `CHANGELOG.md` under `## Unreleased`, any new addon is symlinked into the game (see Repo rules), and the user has been told what still needs checking in game.
