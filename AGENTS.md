# AGENTS.md

World of Warcraft addons for **WoW Forever only**: interface `16001`, build `1.60.1.70790`. Classic-era content on a modern (12.x) client; Blizzard's UI calls the game type `camelot`.

## Forever is not retail and not Classic

Never assume an API, global, texture, glyph, event or behaviour works on Forever because it works on retail, Classic Era, Wowhead or wowpedia. It often doesn't. Before using anything from the game:

- **Check Forever's UI source**: `Gethe/wow-ui-source`, branch `forever`. Clone it sparse into a scratch directory: `git clone --depth 1 -b forever --filter=blob:none --sparse`, then `git grep HEAD -- Interface` to search files that aren't checked out.
  - The API docs are in `Interface/AddOns/Blizzard_APIDocumentationGenerated`.
  - A documented function can still be missing at runtime. The strongest evidence is a Blizzard caller in code that loads on Forever. Check `.toc` lines: `[AllowLoadGameType camelot]` and `Camelot/` files load; `_Mainline`-only and `[ExcludeLoadGameType camelot]` files don't.
- **Check game data at this build**: `https://wago.tools/db2/<Table>/csv?build=1.60.1.70790`. Download into an empty scratch directory and read it with `python3 -I`.
- **If the source can't settle it, ask the user to check in game** with a short `/run ... print(...)` line before building on it. List anything unverified as "needs an in-game check" when reporting.
- **Offline stubs prove nothing about the client.** Only stub a game function after confirming it exists on Forever.
- **Prefer what the repo already uses.** A game function another addon here already calls has been proven in game. Reuse it before reaching for one that only appears in docs or retail code.

### Known Forever facts (verified)

- Characters are always "First Last". The game finds a character only by both names (whispers, mail, `/invite`). Use `ns.UnitFullName` / `ns.MenuFullName` / `ns.SameName` / `ns.SplitLeadingName`, never `UnitName` or a menu's `name` alone.
- Most item names load from the server, and about 133 never do. Show every item name through `ns.ItemName(itemID, onLoaded)`.
- Auction house purchases, commodities included, always arrive by mail, never in bags.
- Secret values exist (`issecretvalue`): check `ns.IsSecret(v)`. Before reading auras, check `C_Secrets.ShouldAurasBeSecret()`.
- The default font has no `→`; `…` works. Keep in-game text ASCII unless a glyph is known to render.
- The world map shows no flight points. Away from a flight master, `C_TaxiMap.GetTaxiNodesForMap` reports every flight master as discovered.
- The flight master's map (`C_TaxiMap.GetAllTaxiNodes`) lists every flight master of your faction, undiscovered ones as `Unreachable`. `GetNumRoutes` still returns 1 for an unreachable neighbour, so check the state first.
- Taxi routes can't be derived from the `TaxiPath` DB2 (cost, distance and hop count each fail on real routes). Only use routes the game reported.
- Continent maps: Kalimdor `1414`, Eastern Kingdoms `1415`.
- The objective tracker keeps its Edit Mode height. Anchor below the last shown module, as `craft-planner/CraftPlanner/Tracker.lua` does.

## Repo rules

- **No third-party libraries** (Ace3, LibStub, LibDBIcon…). Write it yourself; code shared between addons goes in `shared/`.
- **`shared/Common.lua` is the only copy you edit.** Each addon embeds it as `<Addon>/Common.lua`, first in its `.toc`. Run `scripts/sync-shared.sh` after editing. Its helpers are listed in `shared/README.md`; use them (`ns.On`, `ns.OnLoaded`, `ns.Options`, `ns.DEFAULTS`…).
- **No chat output for results.** Show information in windows, tooltips or bars. Chat is for brief errors at most.
- **Tests stay minimal**: pure logic that correctness depends on, not UI drawing.
- **Commit straight to `main`.** No feature branches.
- **Windows**: `ButtonFrameTemplate` (hide the portrait and button bar), Esc closes via `UISpecialFrames`, slash commands in `Commands.lua`.
  - A frame is shown when created and `Hide()` runs `OnHide`. Hide it, or set its scripts, only after everything those scripts use exists.
- **Generated files** (e.g. `flight-eta/FlightETA/Nodes.lua`): edit the generator in `scripts/` and rerun it; never hand-edit the output.
- **Each addon** lives in `<addon-dir>/<AddonName>/` with a `.toc`. `README.md` and, where there are tests, `tests/run.lua` sit next to that folder. Design specs and plans go in `docs/superpowers/`.
- **Releases**: add a `## Version N (date)` section to the top of `CHANGELOG.md`, then run `scripts/package.sh`, which writes `dist/`.

## Before calling a change done

```sh
luajit shared/tests/run.lua        # from the repo root: helpers, plus every addon loads against a stub client
(cd <addon-dir> && luajit tests/run.lua)
scripts/sync-shared.sh --check
```

All three must pass. Then tell the user what still needs checking in game.
