# RankCheck: development

For working on RankCheck in this repository. What it does is in [`RankCheck/README.txt`](RankCheck/README.txt), which ships with the addon.

## Install

Link or copy the `RankCheck` folder into `_forever_/Interface/AddOns/` and restart the client.

## Detailed behaviour

Everything the addon does, in full. The shipped README is the short version for players.

The addon that tells you when a spell on your action bars is not the highest rank you know.

- A large red arrow bounces over each action button holding a lower rank, pointing down at the center of the icon.
- A chat message lists lower-rank spells when they show up, for example right after you learn a new rank. Each spell is reported once per session.
- **Spell list** (`/rankcheck spells`, Options button): the shared `ns.Filter` window over `RankCheckData.filter`, by spell name (all ranks). Block mode (default): every spell is checked except listed ones. Allow mode: only listed spells. Candidates are the spell names on the bars, noted "lower rank" when outdated. `Scanner.OutdatedSpellInSlot` skips names the filter doesn't allow. Untested in game: the window.
- `/rankcheck upgrade` (`/rcheck upgrade`) replaces every outdated spell the filter allows with its highest rank: `Scanner.Upgrade` finds the highest rank per name in the player spellbook (`C_SpellBook` skill lines, `IsHighestSpellRank` on each item), then `C_Spell.PickupSpell` + `PlaceAction` + `ClearCursor` per slot. Refuses in combat or with something on the cursor. Untested in game: whether `PickupSpell` keeps the exact rank and whether `PlaceAction` from an addon is allowed out of combat.
- `/rankcheck` lists them at any time. It checks every action bar page, including stance and form pages.

Ranks are checked with the client's `C_ActionBar.IsHighestSpellRank`. Markers only appear on Blizzard's action bars, not on bars from other addons. Checks pause during combat and run again when it ends.
