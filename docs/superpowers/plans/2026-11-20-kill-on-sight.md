# KillOnSight Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A WoW Forever addon that tags players as kill-on-sight, shares lists and sightings with Battle.net friends and guildmates, and makes a tagged player's nameplate impossible to miss, with a warning sound.

**Architecture:** Pure-logic modules (`Store`, `Codec`, `Sync`, the `Transport` queue) are unit-tested offline. Thin game-facing modules (`Detect`, `Plates`, `Tooltip`, `Menu`, `Window`) sit on top. Lists sync by revision number with single-change messages (spec approach B). Generic nameplate scaling and layering move from PartyPlates into `shared/Common.lua` as `ns.PlateKit`.

**Tech Stack:** Lua 5.1 (WoW client, `luajit` for tests), WoW Forever UI API (interface 16001), no libraries.

**Spec:** `docs/superpowers/specs/2026-11-20-kill-on-sight-design.md`

## Global Constraints

- Forever only: `## Interface: 16001`. Verify any API not already used in this repo (AGENTS.md "Never assume; verify on Forever"); record what gets verified in `docs/forever-notes.md`.
- No third-party libraries. Shared code goes in `shared/Common.lua` only, then `scripts/sync-shared.sh`; `Common.lua` is first in the `.toc`.
- Names are "First Last": `ns.UnitFullName`, `ns.MenuFullName`, `ns.SameName`, `ns.SplitLeadingName`. Never `UnitName` alone.
- No chat output for results. Chat only for brief errors.
- Addon message prefix `KOS1`; every message ≤ 255 bytes.
- Times are `GetServerTime()` seconds.
- Class and race are stored as file tokens (`UnitClass` 2nd return, `UnitRace` 2nd return). Level `-1` means "??".
- Defaults: border colour red `"ffff2020"`, glow on, plate size 125%, sound on, sound cooldown 60 s, sighting share interval 180 s per target, full-list resend at most once per 60 s per rev.
- Commit straight to `main`. Done means the three commands in AGENTS.md pass.

## Review Focus

1. **Typed names in odd shapes**: `"  ana   smith "`, `"Ana"` alone, `"ANA SMITH"`. Expect trim + single-space normalisation, a single word rejected, and case-insensitive matching against "Ana Smith". (Task 2 test `typed names normalise and single words are rejected`.)
2. **Reasons with separators, very long or multibyte text**: `|`, `~`, `;`, newlines and 300-character UTF-8 reasons. Expect separators stripped, the cap applied without cutting a UTF-8 character in half, and every encoded message ≤ 255 bytes. (Task 3 tests `separators are stripped`, `long utf-8 reason is capped on a character boundary`, `every message fits 255 bytes`.)
3. **Our own guild messages echoed back**: expect them ignored, with no self-source created. (Task 4 test `own messages are ignored`.)
4. **Lost or out-of-order changes and chunks**: a delta with a gap, chunks arriving out of order or one never arriving. Expect the stored copy unchanged until a complete newer list arrives, and a `Q` sent. (Task 4 tests `delta gap requests full list`, `chunks reassemble out of order`, `incomplete chunk set expires`.)
5. **Hidden or missing unit info**: a secret name, secret class or level `-1` on an enemy plate. Expect no Lua error; a secret name means no match, a secret field is left nil, and `-1` shows as "??". (Task 2 test `info prefers sighting and keeps -1`; Task 7 test `secret unit fields are skipped`.)

---

## File Structure

`kill-on-sight/`
- `README.md`, `tests/run.lua`
- `KillOnSight/KillOnSight.toc`: `## SavedVariables: KillOnSightSettings, KillOnSightDB`; files in the order below.
- `Common.lua`: synced copy, never edited.
- `Core.lua`: `ns.DEFAULTS`, `ns.COLOR`.
- `Store.lua`: own list, sources, overlay, sightings; matching. Pure.
- `Codec.lua`: message encode/decode and chunking. Pure.
- `Transport.lua`: outgoing queue with throttling and lockdown, guild + Battle.net send/receive, Battle.net target list.
- `Sync.lua`: protocol (hello, query, full, add, delete, sighting), driven by Store changes and Transport input.
- `Plates.lua`: KoS plate styling (border, pulsing glow, scale, on top) using `ns.PlateKit`.
- `Detect.lua`: unit events, then match, then plate + sound + sighting.
- `Tooltip.lua`: unit tooltip lines.
- `Menu.lua`: right-click entry and the reason prompt.
- `Window.lua`: `/kos` window, with "My list" and "Sources" tabs.
- `Options.lua`, `Commands.lua`.

Shared: `shared/Common.lua` gains `ns.PlateKit`; `party-plates/PartyPlates/Plates.lua` switches to it.

---

### Task 0: In-game checks (user runs them; gate for the messaging tasks)

No code. Ask the user to run these lines (two clients or a friend/guildmate needed for 1 and 2) and paste the output. Chat `print` is fine for a throwaway check.

- [ ] **Step 1: Guild addon messages.** On both characters:
  `/run C_ChatInfo.RegisterAddonMessagePrefix("KOST") local f=CreateFrame("Frame") f:RegisterEvent("CHAT_MSG_ADDON") f:SetScript("OnEvent",function(_,_,p,m,c,s) if p=="KOST" then print(p,m,c,s) end end)`
  then on one: `/run print(C_ChatInfo.SendAddonMessage("KOST","hi","GUILD"), C_ChatInfo.InChatMessagingLockdown())`
  Expect: result `0` (Success); the other client prints `KOST hi GUILD <sender>`. Record the exact `sender` format, and whether the sender also receives its own message.
- [ ] **Step 2: Battle.net game data.**
  `/run print(WOW_PROJECT_ID, type(C_BattleNet.SendGameData), type(BNSendGameData)) for i=1,BNGetNumFriends() do local a=C_BattleNet.GetFriendAccountInfo(i) local g=a and a.gameAccountInfo if g and g.isOnline then print(i,g.gameAccountID,g.clientProgram,g.wowProjectID,g.characterName,g.realmName) end end`
  Both register: `/run local f=CreateFrame("Frame") f:RegisterEvent("BN_CHAT_MSG_ADDON") f:SetScript("OnEvent",function(_,_,p,m,c,id) if p=="KOST" then print(p,m,c,id) end end)` (after registering the prefix as in step 1), then one sends: `/run print(C_BattleNet.SendGameData(<gameAccountID>,"KOST","hi"))`.
  Expect: the friend prints `KOST hi WHISPER <id>`. Record whether `id` equals the sender's `gameAccountID` as the receiver sees it, and Forever's `clientProgram` / `wowProjectID`.
- [ ] **Step 3: Enemy player info.** With an enemy player targeted in the open world:
  `/run local u="target" local s=issecretvalue print(UnitNameUnmodified(u)) print(UnitLevel(u), select(2,UnitClass(u)), select(2,UnitRace(u))) local p=C_NamePlate.GetNamePlateForUnit(u) print(p and p.UnitFrame and p.UnitFrame.unit, s(UnitNameUnmodified(u)))`
  Expect: name + surname, level, `WARRIOR`-style tokens, a `nameplateN` unit, `false`.
- [ ] **Step 4: Reason prompt.** `/run StaticPopupDialogs.KOST={text="x",hasEditBox=1,button1=OKAY,OnAccept=function(s) print(s.EditBox and s.EditBox:GetText() or s.editBox:GetText()) end} StaticPopup_Show("KOST")`. Type text, then OK. Record which field name (`EditBox` or `editBox`) works.
- [ ] **Step 5: Record results** in `docs/forever-notes.md` (new "Addon messaging" section, dated), and commit.
  **Gate:** if step 1 fails, stop the guild half; if step 2 fails, stop the Battle.net half; report to the user before Tasks 4–5. Feed the recorded `sender` format, `senderID` mapping and project check into Task 4's `Transport`.

---

### Task 1: Shared `ns.PlateKit` and PartyPlates on it

**Files:**
- Modify: `shared/Common.lua` (new section), `shared/README.md`, `shared/tests/run.lua`
- Modify: `party-plates/PartyPlates/Plates.lua` (use PlateKit; keep `Plates.Above` as `ns.PlateKit.Above` alias since its tests use it)

**Interfaces (Produces):**
- `ns.PlateKit.IsUnitFrame(frame) -> bool`: not forbidden, `frame.unit` matches `^nameplate`, has `healthBar`.
- `ns.PlateKit.FrameForUnit(unit) -> frame|nil`: `C_NamePlate.GetNamePlateForUnit(unit).UnitFrame`.
- `ns.PlateKit.Fit(frame, scale)`: anchor bottom of plate, plate size, `SetScale(scale)`, keeps size on plate `OnSizeChanged` while fitted.
- `ns.PlateKit.Raise(frame, isOurs)`: set strata to `Above(TopStrata(isOurs))`, where `isOurs(frame)` excludes our own styled frames from the scan.
- `ns.PlateKit.Restore(frame)`: scale 1, `SetAllPoints(parent)`, parent strata, no longer fitted.
- `ns.PlateKit.Border(parent, size) -> frame`: `BackdropTemplate` edge border at level +5 (PartyPlates' `createBorder`).
- `ns.PlateKit.Above(strata) -> strata`.

- [ ] **Step 1:** Add shared tests: `Above("MEDIUM") == "HIGH"`, `Above("TOOLTIP") == "TOOLTIP"`; `Fit` then `Restore` on a stub frame leaves scale 1 and `SetAllPoints` called with the parent.
- [ ] **Step 2:** Run `luajit shared/tests/run.lua`. Expect FAIL (no PlateKit).
- [ ] **Step 3:** Move the code from `party-plates/PartyPlates/Plates.lua` (`isNamePlateFrame`, `STRATA`/`Above`, `topPlateStrata`, `fitToPlate`, `createBorder`, the layout half of `unstyle`) into `ns.PlateKit`. PartyPlates keeps its group logic, colour and `styled` table, and calls PlateKit.
- [ ] **Step 4:** Run `scripts/sync-shared.sh`, `luajit shared/tests/run.lua`, `(cd party-plates && luajit tests/run.lua)`. Expect all PASS, PartyPlates' tests unchanged.
- [ ] **Step 5:** Commit `shared: PlateKit from PartyPlates`.

---

### Task 2: Addon skeleton and `Store`

**Files:** Create `kill-on-sight/KillOnSight/{KillOnSight.toc,Core.lua,Store.lua}`, `kill-on-sight/tests/run.lua` (harness modelled on `item-lock/tests/run.lua`; stub `GetServerTime`, `C_Timer.After`, `CreateFrame`); `scripts/sync-shared.sh` creates `Common.lua`.

**Interfaces (Produces).** Entry `{ name, reason, added, level, class, race }`. Sighting `{ time, zone, by, level, class, race }`. Source `{ label, rev, list = {key -> entry}, lastSeen, via = { guild = bool, bnet = gameAccountID|nil } }`.
- `Store.Key(name) -> string|nil`: trimmed, inner whitespace collapsed to one space, lower-cased; nil unless it's two or more words.
- `Store.Normalize(name) -> string|nil`: same, but case kept (display form).
- `Store:Owner() -> string` (8 hex chars, made once), `Store:Rev() -> number`.
- `Store:Tag(name, reason, info) -> entry|nil` (info `{level,class,race}` or nil; re-tagging updates reason/info and still bumps rev). `Store:Untag(name) -> bool`. `Store:Own() -> {entry...}` sorted by name. `Store:OwnEntry(name) -> entry|nil`.
- `Store:SetSource(owner, label, rev, entries, via)` replaces the list. `Store:ApplyDelta(owner, rev, op, entryOrName) -> bool` (op `"A"`/`"D"`; true only when `rev == stored + 1`). `Store:Touch(owner, label, via)` updates `lastSeen`/label/via, creating an empty source at rev 0 if new. `Store:Source(owner)`, `Store:Sources() -> {{owner=, ...source}}` sorted by label. `Store:Forget(owner)`.
- `Store:SetSourceOff(owner, bool)`, `Store:SetEntryOff(owner, key, bool)`, `Store:IsSourceOff(owner)`, `Store:IsEntryOff(owner, key)`.
- `Store:Match(name) -> {{owner=nil|id, label, entry}...}|nil`: own first, then enabled sources with the entry enabled; nil when empty.
- `Store:OnList(name) -> bool`: on any stored list, enabled or not.
- `Store:RecordSighting(name, sighting) -> bool`: kept only if `OnList` and newer than the stored one. `Store:Sighting(name)`.
- `Store:Info(name) -> level, class, race`: the latest sighting's non-nil fields, else the newest entry's.
- `Store:OnChange(fn)`, where fn is `(kind, ...)` with kind `"add"(entry)`, `"del"(name)`, `"sources"`, `"overlay"`, `"sighting"(name)`.
- Sightings for names no longer on any list are dropped on `Untag`, `SetSource`, `ApplyDelta "D"` and `Forget`.
- Saved as `KillOnSightDB = { owner, rev, list, sources, overlay, sightings }`, set up in `ns.OnLoaded`.

- [ ] **Step 1: Write the failing tests:**
  `typed names normalise and single words are rejected` (`Key("  ana   smith ") == "ana smith"`, `Key("Ana") == nil`, `Normalize(" ana  Smith") == "ana Smith"`);
  `tag bumps rev and untag removes` (rev 0→1→2, `Own()` contents);
  `retag updates reason`;
  `match lists own then sources and honours overlay` (source off gives no source hit; entry off hides only that entry; `Match("ANA SMITH")` finds "Ana Smith");
  `delta applies only in sequence` (rev 3 stored: delta 5 returns false, delta 4 true);
  `forget removes source and overlay`;
  `sighting kept only for listed names and only if newer`;
  `info prefers sighting and keeps -1` (entry level 20, sighting level -1 gives -1);
  `sightings pruned when the name leaves every list`.
- [ ] **Step 2:** `cd kill-on-sight && luajit tests/run.lua`. Expect FAILs.
- [ ] **Step 3:** Implement `Core.lua` (`ns.DEFAULTS = { borderColor = "ffff2020", glow = true, scale = 1.25, sound = true, soundCooldown = 60, debug = false }`), the `.toc` and `Store.lua`.
- [ ] **Step 4:** Run the addon tests and `luajit shared/tests/run.lua` (the new addon must load against the stub client). Expect PASS.
- [ ] **Step 5:** Commit `KillOnSight: store`.

---

### Task 3: `Codec`

**Files:** Create `KillOnSight/Codec.lua`; extend `tests/run.lua`.

**Interfaces (Produces):** `ns.Codec.PREFIX = "KOS1"`, `Codec.MAX = 255`, `Codec.REASON_MAX = 100` (bytes).
- `Codec.Clean(s) -> string`: strips `|`, `~`, `;`, `\n`, `\r`.
- `Codec.CapReason(s) -> string`: `Clean`, then cut to ≤ `REASON_MAX` bytes on a UTF-8 boundary.
- Encoders return strings: `Codec.Hello(owner, rev, label)`, `Codec.Query(owner)`, `Codec.Add(owner, rev, entry)`, `Codec.Del(owner, rev, name)`, `Codec.Sight(owner, name, s)`. `Codec.Full(owner, rev, entries) -> {string...}`: chunks `F|owner|rev|i|n|e1;e2…` each ≤ `MAX`, with at least one chunk (`n ≥ 1`) even for an empty list.
- Field layouts are exactly the spec's: `H|owner|rev|label`, `Q|owner`, `F|owner|rev|i|n|entries` (entry `name~added~level~class~race~reason`), `A|owner|rev|name|added|level|class|race|reason`, `D|owner|rev|name`, `S|owner|name|time|zone|level|class|race`. Nil fields encode as empty; numbers via `tostring`.
- `Codec.Decode(msg) -> table|nil`: `{ type = "H"|..., owner=, rev=, label=, name=, entry=, entries=, i=, n=, sighting= }` with numbers converted; nil for anything malformed (wrong field count, non-numeric rev).

- [ ] **Step 1: Failing tests:** `round trip each message type`; `separators are stripped` (reason `"a|b~c;d\ne"` comes back `"abcde"`); `long utf-8 reason is capped on a character boundary` (`("é"):rep(150)` comes back ≤ 100 bytes and valid UTF-8, i.e. an even byte count here); `every message fits 255 bytes` (Add/Sight with longest fields; Full with 200 entries: every chunk ≤ 255, and decoding all chunks gives 200 entries); `empty list is one chunk`; `malformed messages decode to nil` (`"X|1"`, `"A|o|notnum|n"`, `""`).
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement `Codec.lua`.
- [ ] **Step 4:** Run. Expect PASS.
- [ ] **Step 5:** Commit `KillOnSight: message codec`.

---

### Task 4: `Transport` and `Sync`

Requires Task 0 steps 1–2 recorded. Use the recorded guild `sender` format and `senderID` mapping; if they differ from the assumptions below, adapt and note it in the commit.

**Files:** Create `KillOnSight/Transport.lua`, `KillOnSight/Sync.lua`; extend tests (stub `C_ChatInfo.SendAddonMessage`, `C_BattleNet.SendGameData`, `InChatMessagingLockdown`, `GetTime`, a manual `C_Timer.After` queue, `math.random`).

**Interfaces (Produces):**
- Channels: `"GUILD"` (target nil) and `"BNET"` (target = gameAccountID).
- `Transport:Send(channel, target, msg, priority, expiresAt)`: priority `"high"` (H, Q, A, D, S) goes before `"low"` (F); `expiresAt` (GetTime seconds) drops the item if still queued then.
- `Transport:Pump()`: one token bucket per channel+target (burst 4, refill 1/s). Skips everything while `InChatMessagingLockdown()`. On result `AddonMessageThrottle`/`ChannelThrottle` (Enum values 3/8) the item stays at the head. Driven by a 0.2 s `C_Timer.NewTicker`.
- `Transport:BNetTargets() -> {gameAccountID...}`: online friends whose game account `wowProjectID == WOW_PROJECT_ID` (or whatever Task 0 found identifies Forever).
- `Transport:OnReceive(fn)`, where fn is `(msg, channel, target)`. Registers the prefix; handles `CHAT_MSG_ADDON` with chat type `GUILD` and `BN_CHAT_MSG_ADDON` (target from `senderID` per Task 0).
- `ns.Sync`: `Sync:Start()` on `PLAYER_LOGIN` (registers listeners, sends H to the guild if `IsInGuild()` and to each BNet target); `Sync:Handle(msg, channel, target)`; `Sync:ShareSighting(name, sighting)`. Store `"add"`/`"del"` changes send A/D to the guild + every BNet target. Hello a friend when they come online in Forever (`BN_FRIEND_INFO_CHANGED`: a target appears that wasn't in the last `BNetTargets()`).
- Rules (spec "Protocol"):
  - ignore decoded messages whose `owner == Store:Owner()`;
  - every received H/A/D/F/S calls `Store:Touch(owner, label-if-known, via)`;
  - H with stored rev lower (or no source): schedule Q;
  - H not seen from this owner this session: reply our own H to that channel+target after `random(1,5)` s, once per owner per session;
  - on the guild, Q is delayed `random(1,3)` s and cancelled if a Q for the same owner, or F chunks at the needed rev, are heard first; BNet Q is immediate;
  - Q for our owner: send `Codec.Full` chunks as low priority, at most once per 60 s per channel+target+rev;
  - F chunks assemble per owner+rev; `SetSource` once all `n` arrive; a partial set is discarded 30 s after its last chunk;
  - A/D: `ApplyDelta`, and on false schedule Q as above;
  - S: `RecordSighting` with `by` = the source's label;
  - `ShareSighting`: at most once per target name per 180 s; sent high priority with `expiresAt = now + 180`.

- [ ] **Step 1: Failing tests:** `queue sends high before low`; `bucket allows 4 then 1 per second`; `lockdown holds the queue`; `throttle result retries same item`; `expired sighting is dropped`; `own messages are ignored`; `hello from a newer source queries it`; `hello is answered once per owner`; `guild query is suppressed when someone else asks`; `full list resend limited per rev`; `chunks reassemble out of order`; `incomplete chunk set expires`; `delta gap requests full list`; `local tag broadcasts an add to guild and bnet`; `sighting shared at most every 180 s per target`.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement `Transport.lua` and `Sync.lua`.
- [ ] **Step 4:** Run the addon tests and the shared tests. Expect PASS.
- [ ] **Step 5:** Commit `KillOnSight: sync over guild and Battle.net`.

---

### Task 5: `Plates` and `Detect` (highlight, sound, sightings)

**Files:** Create `KillOnSight/Plates.lua`, `KillOnSight/Detect.lua`; extend tests for `Detect.UnitInfo` and the sound cooldown.

**Interfaces:**
- Consumes: `ns.PlateKit` (Task 1), `Store:Match/RecordSighting` (Task 2), `Sync:ShareSighting` (Task 4).
- `ns.KosPlates.Style(frame)` / `ns.KosPlates.Unstyle(frame)` / `ns.KosPlates.UpdateAll()`: border via `PlateKit.Border` in `ns.ParseColor(settings.borderColor)`, size 3; when `settings.glow`, a glow texture around the health bar in the border colour with an `AnimationGroup` alpha pulse (0.3 to 1, 0.6 s, bounce, repeating); `PlateKit.Fit(frame, settings.scale)` + `PlateKit.Raise`. Pooled frames are unstyled when they show someone not on a list.
- `ns.Detect.UnitInfo(unit) -> name, {level, class, race}|nil`: nil unless `UnitIsPlayer(unit)` and `ns.UnitFullName` is non-nil; any secret field is nil.
- `ns.Detect:Check(unit)`: on a match, style the plate (nameplate units), play `SOUNDKIT.RAID_WARNING` if `settings.sound` and this key's last sound is ≥ `settings.soundCooldown` s ago (`GetTime`), record a sighting `{ GetServerTime(), GetZoneText(), ns.PlayerFullName(), level, class, race }`, and call `Sync:ShareSighting`.
- Events: `NAME_PLATE_UNIT_ADDED` (with PartyPlates' next-frame retry), `NAME_PLATE_UNIT_REMOVED` (unstyle), `PLAYER_TARGET_CHANGED` (`"target"`), `UPDATE_MOUSEOVER_UNIT` (`"mouseover"`); Store `"add"`, `"del"`, `"sources"` and `"overlay"` trigger `KosPlates.UpdateAll()`.

- [ ] **Step 1: Failing tests:** `secret unit fields are skipped` (stub `issecretvalue` true for class: info has nil class, no error; secret name gives nil); `non-players are ignored`; `sound respects cooldown per player` (two checks within 60 s play once; a different player plays).
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the addon tests + shared tests. Expect PASS.
- [ ] **Step 5:** Commit `KillOnSight: nameplate highlight, sound, sightings`.

---

### Task 6: `Tooltip` and `Menu`

**Files:** Create `KillOnSight/Tooltip.lua`, `KillOnSight/Menu.lua`.

**Interfaces / behaviour:**
- Tooltip: `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, fn)`. Get the unit via `tooltip:GetUnit()`, skip if secret. For a match, add a red "Kill on sight" line; then, per list it's on, `"<You|label>: <reason>"` and `"added <date>"` (`date("%Y-%m-%d", added)`); then `"Lv <level|??> <race> <class>"` (class-coloured via `RAID_CLASS_COLORS`; display names from `LOCALIZED_CLASS_NAMES_MALE[class]` with the token as fallback; race token shown as is unless a localized lookup is found in Forever's source); then `"Last seen: <zone>, <ago> by <by>"`. Write a pure helper `ns.Ago(seconds) -> "5 min ago" / "2 h ago" / "3 d ago"` and test it.
- Menu: `Menu.ModifyMenu("MENU_UNIT_" .. which, ...)` for `PLAYER`, `ENEMY_PLAYER`, `PARTY`, `RAID_PLAYER`, `FRIEND`, `TARGET` (check each tag exists in Forever's `Blizzard_Menu`/UnitPopup source; drop missing ones). Skip self. Shows "Kill on sight" (opens the reason prompt) or "Remove kill on sight". The prompt is `StaticPopupDialogs.KILLONSIGHT_REASON` with `hasEditBox`, using the edit-box field name from Task 0 step 4. Accept calls `Store:Tag(name, Codec.CapReason(text), info-from-unit-if-any)`; Enter accepts too.

- [ ] **Step 1:** Failing test `ago formats minutes, hours, days` (`Ago(30) == "just now"`, `Ago(300) == "5 min ago"`, `Ago(7200) == "2 h ago"`, `Ago(259200) == "3 d ago"`).
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the addon tests + shared tests. Expect PASS.
- [ ] **Step 5:** Commit `KillOnSight: tooltip and right-click menu`.

---

### Task 7: Window, options, commands, docs

**Files:** Create `KillOnSight/{Window.lua,Options.lua,Commands.lua}`, `kill-on-sight/README.md`; modify `CHANGELOG.md` only when the user asks for a release; modify `docs/forever-notes.md` if anything new was verified.

**Behaviour:**
- Window built like `vendor-finder/VendorFinder/Window.lua` (movable, saved position, scroll list, Esc closes). Two tabs:
  - **My list:** name box (validated with `Store.Key`), reason box (`Codec.CapReason`), Add button. Rows: name in class colour, `Lv`/race/class, reason, added date, last seen (`ns.Ago`), and an × that untags.
  - **Sources:** one row per source: label, via ("friend" / "guild" / both), entry count, "last heard <ago>", an on/off checkbox, and a Forget button (StaticPopup confirm, like `global-inventory/GlobalInventory/Options.lua`). Clicking a row expands its entries (same columns as My list) with a per-entry checkbox.
  - Redraws on `Store:OnChange`.
- Options (`ns.Options`): Header "Nameplate": ColorSwatch `borderColor`, Checkbox `glow`, Slider `scale` (1.0–2.0, step 0.05, shown as percent, matching PartyPlates' Options); Header "Sound": Checkbox `sound`, Slider `soundCooldown` (10–300 s). Changes call `KosPlates.UpdateAll()`.
- `/kos` toggles the window; `/kos options`; `/kos add First Last [reason]` (via `ns.SplitLeadingName`); anything else prints help (`ns.PrintHelp`).
- README: what it does, install, sharing (friends + guild with the addon, lists kept until Forget), commands, tests. Same style as `party-plates/README.md`.

- [ ] **Step 1:** Implement.
- [ ] **Step 2: Verify done:**
  ```sh
  luajit shared/tests/run.lua
  (cd kill-on-sight && luajit tests/run.lua)
  (cd party-plates && luajit tests/run.lua)
  scripts/sync-shared.sh --check
  ```
  Expect all to pass. The shared run must build KillOnSight's options window and run `/kos` without errors.
- [ ] **Step 3:** Commit `KillOnSight: window, options, commands, readme`.
- [ ] **Step 4:** Tell the user what still needs an in-game check: two players actually syncing (tag, untag, a login catching up, Forget then relearn); the plate highlight and pulse on a real enemy plate, and in combat; the sound cooldown; the tooltip lines; the right-click entry on enemy players; PartyPlates unchanged in game. Save a memory `kill-on-sight-status` like the other addon status memories.
