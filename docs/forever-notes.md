# WoW Forever notes

Facts verified on WoW Forever (interface 16001; build 1.60.1.70790 until 2026-11-13, 1.60.1.70938 since), in game or from Forever's own UI source. Add to this file whenever something new is verified, with the date. Remove an entry if it turns out wrong.

## How to check

- **UI source:** `Gethe/wow-ui-source`, branch `forever`. Clone it sparse into a scratch directory:
  `git clone --depth 1 -b forever --filter=blob:none --sparse https://github.com/Gethe/wow-ui-source`
  Then search with `git grep HEAD -- Interface`, which also finds files that aren't checked out.
  - The API docs are in `Interface/AddOns/Blizzard_APIDocumentationGenerated`.
  - The game type is `camelot`. In `.toc` files, lines tagged `[AllowLoadGameType camelot]` and files under `Camelot/` load. Files only in a `_Mainline` `.toc`, or tagged `[ExcludeLoadGameType camelot]`, don't.
- **Game data (DB2):** `https://wago.tools/db2/<Table>/csv?build=1.60.1.70938`. Forever's builds are wago's product `wowf` (`https://wago.tools/api/builds`); an unknown build gets HTTP 400, not other data. When the game reports a new build (`select(2, GetBuildInfo())`), re-download the tables generated data comes from and compare.
- **In-game checks:** chat escapes every `|` the user types, so a `/run` line that prints texture or link codes must build them with `"\124"`, e.g. `local p="\124" print(p.."TInterface\\RaidFrame\\ReadyCheck-Ready:16"..p.."t")`.
- **Server answers about items:** `_forever_/Logs/Hotfix.log`, e.g. `DBReply Table ItemSparse RecID N VALIDATION_RESULT_INVALID`.

## Characters and items

- Every character is "First Last". The game finds a character only by both names (whispers, mail, `/invite`). Unit menus carry `name` + `surname`, not a realm. Use `ns.UnitFullName`, `ns.MenuFullName`, `ns.SameName` and `ns.SplitLeadingName`. Never use `UnitName` or a menu's `name` alone.
- Most item names aren't in the client's files: they load from the server on request. About 133 items (mostly Season of Discovery recipe outputs) never get a name. An ID the client doesn't know gets no answer at all. Show every item name through `ns.ItemName(itemID, onLoaded)`. (2026-11-13)
- Auction house purchases, commodities included, always arrive by mail, never in bags. (2026-11-10)

## Client and UI

- Secret values exist: check with `issecretvalue`, or `ns.IsSecret`. Reading auras while they're secret is an error, so check `C_Secrets.ShouldAurasBeSecret()` first.
- `GetCoinTextureString` doesn't exist. Use `GetMoneyString(copper, true)`. (2026-11-17)
- `TaxiNodeCost(slot)` still gives the price in a `hooksecurefunc("TakeTaxiNode", ...)` post-hook (2026-11-17: 45 copper for Thunder Bluff to Orgrimmar, same as at the open map). `GetBuildInfo()` reported build 70938 that day. TaxiNodes is byte-identical between 70790 and 70938; the recipe tables are not (142 recipes changed: vendor prices, grey thresholds, 5 bags need one more cloth).
- At a flight master with the map open (2026-11-17): `UnitReaction("npc", "player")` is the player's reputation standing with the flight master's faction (Tal, Thunder Bluff: 6 at Honored); `UnitGUID("npc")` is the flight master's creature GUID. `GetBuildInfo()`'s second value is the build number (Blizzard's settings code reads it).
- Inline icons that render (2026-11-17): `Interface\RaidFrame\ReadyCheck-Ready` / `ReadyCheck-NotReady` (green check / red cross) and atlases `UI-LFG-ReadyMark` / `UI-LFG-DeclineMark`. `C_Spell.GetSpellLink(id)` gives a working `[Spell]` link.
- Character select has no AddOns button: the addon list is under the nav bar's Menu (`Blizzard_GlueMenuFrame/Mainline/GlueMenuFrame.lua` adds `ADDONS`; `CharacterSelectAddonsButton` is defined nowhere). Its top has the `ADDON_FORCE_LOAD` ("Load out of date AddOns") checkbox. In game, Esc has AddOns too (`Blizzard_GameMenu/Shared/GameMenuFrame.lua`, loaded for camelot, behind `GameRulesUtil.ShouldShowAddOns()`). From UI source, not yet seen in game. (2026-11-21)
- Drawing on Blizzard's bag slots works (2026-11-22, Combined Backpack): a texture made with `button:CreateTexture(nil, "OVERLAY", nil, 7)` on each button from `frame:EnumerateValidItems()`, redrawn from `hooksecurefunc(frame, "UpdateItems", ...)` on frames from `ContainerFrameUtil_EnumerateContainerFrames()`, shows on top of the item icon. `Interface\PetBattles\PetBattle-LockIcon` renders. A line added in `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, ...)` shows in bag tooltips. See `item-lock/ItemLock/Bags.lua`.
- The bank (from UI source, not yet seen in game, 2026-11-22): Forever loads `Camelot/BankFrame.xml` with the Mainline `BankFrameTemplates`: one tabbed `BankPanel` whose item buttons come from `BankPanel:EnumerateValidItems()` (a pool, `for button in ...`). A button's bag and slot are `GetBankTabID()` / `GetContainerSlotID()`, and `CamelotBankPanelItemButtonMixin:Refresh` calls `BankPanelItemButtonMixin.Refresh(self)` by name, so a `hooksecurefunc` on that mixin table reaches every bank button. Bank bags don't open their own container frames. See `ns.BagSlots`.
- `C_AuctionHouse.CalculateCommodityDeposit` can return nil (seen 2026-11-22: clicking Max quantity in the commodity sell frame made Blizzard's own `UpdateDeposit` error on `SetAmount(nil)`; no addon touched the sell frame). Nil-check it before using it. Don't hook the sell frame to paper over it: tainting it risks blocking posting.
- Never `HookScript` a Blizzard frame whose scripts run inside Blizzard code that goes on to do protected work (verified 2026-11-23 in `Logs/taint.log`). The hook runs as the addon and the taint stays on Blizzard's code after it returns. ItemTags hooked the bag frames' OnShow: open-all-bags shows the backpack first, so bags 1-4 were then set up tainted, and right-clicking their items was blocked (`UseContainerItem`, the tainted read being `button.bagID`). Use `hooksecurefunc` on a function or method, or an `EventRegistry` callback: Blizzard runs both without spreading the addon's taint. To find taint: `/console taintLog 1`, reproduce, `/reload`, then read `_forever_/Logs/taint.log`.
- The default font has no `→`, which shows as a box. `…` renders. (2026-11-17)
- The objective tracker keeps its Edit Mode height, so anchoring to its bottom overlaps quests. Anchor below the last module that is shown and has content (`GetContentsHeight() > 0`). Hook `ObjectiveTrackerFrame.NineSlice`'s `SetPoint`, plus OnShow and OnHide; hooking `Update` misses most layouts. See `craft-planner/CraftPlanner/Tracker.lua`. (2026-11-13)
- Range (2026-11-17): `C_ActionBar.IsActionInRange(slot)` works with a hostile target selected. It returns `true`/`false` for ranged actions and `nil` for slots without range. `hooksecurefunc("ActionButton_UpdateRangeIndicator", fn)` fires with `(button, checksRange, inRange)`. With no target, every call was `false false`; the call has not yet been seen with a target selected. Blizzard's code only turns the hotkey text red, never the icon.
- Tinting action button icons from an addon (`button.icon:SetVertexColor`, re-applied in a `hooksecurefunc(button, "UpdateUsable", ...)` hook) causes no taint errors in combat, and the tint follows stance/form bar swaps instantly. See `range-tint/`. (2026-11-17)
- `ScrollingEditBoxTemplate` adds a new line on Enter through a default callback; `box:UnregisterEventsByEventTable({ OnEnterPressed = true })` removes it, and a callback registered after that can use Enter (e.g. to save). Verified 2026-11-24, see `emote-wheel/EmoteWheel/Editor.lua`.
- KeyGuard (EmoteWheel) lifting the plain ping binding works with Ctrl as with Shift: a wheel on Ctrl+<ping key> opens without a ping out of combat. In combat bindings can't change, so it also pings. Verified 2026-11-24.
- `C_ChatInfo.SendChatMessage(text, "SAY"|"YELL"|"EMOTE")` from a key binding's handler (key down/up) or a click sends outdoors. Verified 2026-11-24 with EmoteWheel.
- A plain addon frame can catch one key and pass the rest on (2026-11-20): `SetPropagateKeyboardInput(true)` and `EnableKeyboard(true)` out of combat, then in `OnKeyDown` set propagation false for the key it handles and true for every other key, and set it back to true on key up and on `PLAYER_REGEN_DISABLED`. Out of combat Tab was caught and everything else (movement, Esc closing the window) still reached the game. In combat, propagation can't be changed, so every key passes on. See `kill-on-sight/KillOnSight/Window.lua`.
- Ping: `GameEvent.HandleGlobalMouseEvent` toggles the ping listener when the bare mouse button matches the saved ping binding, whatever modifiers are held. `C_Ping.TogglePingListener` is restricted. See `emote-wheel/`. (2026-11-15)
- Keybindings window (verified from UI source 2026-11-24, `Blizzard_SettingsDefinitions_Frame/Keybindings.lua`): it lists only the bindings declared in an addon's `Bindings.xml` when it loads. There is no adding or hiding a binding at runtime. Labels can still change through `BINDING_NAME_<action>` globals. `PanelTemplates_TabResize` and `PanelTemplates_DeselectTab` exist (`Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua`).

## Addon messages and Battle.net

From Forever's UI source and API docs only (2026-11-20); nothing here has been seen working in game yet:
- `C_ChatInfo.SendAddonMessage(prefix, msg, chatType, target)` and `C_BattleNet.SendGameData(gameAccountID, prefix, data)` return an `Enum.SendAddonMessageResult`: 3 `AddonMessageThrottle`, 8 `ChannelThrottle`, 11 `AddOnMessageLockdown`. `BNSendGameData` is a deprecated wrapper (`Blizzard_DeprecatedBattleNet`).
- The lockdown check is `C_ChatInfo.InChatMessagingLockdown()`; the UI source has no global of that name.
- `CHAT_MSG_ADDON` gives `prefix, text, channel, sender, ...`; `BN_CHAT_MSG_ADDON` gives `prefix, text, channel, senderID` (senderID a number). `BN_FRIEND_INFO_CHANGED` gives an optional `friendIndex`.
- Camelot's `FriendsFrame.lua` calls `BNGetNumFriends()` (total first) and `C_BattleNet.GetFriendAccountInfo(i).gameAccountInfo`, and treats a friend as in the same game when `clientProgram == BNET_CLIENT_WOW` (`"WoW"`, from `AccountUtil.lua`) and `wowProjectID == WOW_PROJECT_ID`.

## Maps and flight paths

- Continent maps: Kalimdor `1414`, Eastern Kingdoms `1415`.
- Zone level ranges (2026-11-19): hovering a zone on the world map shows no levels, although Blizzard's `AreaLabelDataProvider` (which calls `C_Map.GetMapLevels`) loads on Forever. Every zone's `UiMap` and `AreaTable` `ContentTuningID` is 0 at build 70938. The Group Finder's ranges come from the `GroupFinderActivity` DB2, category 116 "Quests & Zones" (`MinLevel`, `MaxLevelSuggestion`), with `AreaID` 0, so match zones by name ("Hinterlands" vs map "The Hinterlands"). Deadwind Pass, Moonglade and Shen'dralas have no range.
- Zone faction (2026-11-19, DB2 only): `AreaTable.FactionGroupMask` is 4 for Horde zones, 2 for Alliance zones and 0 for contested ones. It matches the classic split.
- The world map shows no flight points. Away from a flight master, `C_TaxiMap.GetTaxiNodesForMap` reports every flight master as discovered. (2026-11-17)
- At a flight master, `C_TaxiMap.GetAllTaxiNodes` lists every flight master of your faction, undiscovered ones with state `Unreachable`. `GetNumRoutes` still returns 1 for an unreachable neighbour, so check the state first. (2026-11-17)
- The game's multi-stop routes can't be derived from the `TaxiPath` DB2. Cheapest cost, shortest distance and fewest stops each failed against real routes. Use only routes the game reported. (2026-11-17)
- `TaxiNodeCost(slot)` is the price the game shows, with reputation and Frequent Flier discounts included.
