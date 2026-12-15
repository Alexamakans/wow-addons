# Shared code

`Common.lua` holds the helpers every addon in this repository uses. WoW only loads files from inside an addon's own folder, so each addon embeds a copy as `<Addon>/Common.lua`, listed first in its `.toc`.

- `ns.Print`, `ns.Debug` (only while the `debug` setting is on), `ns.OnOff`, `ns.PrintHelp`: chat output, prefixed with the addon's name in `ns.COLOR` (light blue by default).
- `ns.IsSecret(v)`: whether the game is hiding a value from addons.
- `ns.ParseColor(hex)`: r, g, b (0 to 1) from an `"AARRGGBB"` (how `Options:ColorSwatch` stores a colour) or `"RRGGBB"` string, with or without `#`; nil if it isn't one.
- `ns.RealmID(guid)`: the realm number from a `Player-<realm>-<hex>` GUID, or nil for anything else.
- `ns.Group()`: `"<realm id>-<faction>"` for the logged-in character, nil until both are known. Forever's rulesets (Normal, PvP, Roleplay, Roleplay PvP) are separate worlds and no API names them; the realm number follows the ruleset, so this is the set of characters sharing an auction house, mail and the same other players. Key anything about other players, prices or your own characters' stock by it; world data (NPCs, flight paths, drops) can stay shared. `ns.MyRealmID()` is the realm number alone, `ns.GroupOf(realmID, faction)` builds a key.
- `ns.FullName(first, surname)`: the display name, `first` + the game's surname separator (a space if unknown) + `surname`, or just `first` when the surname is nil or empty. `ns.PlayerFullName()` is the logged-in character's.
- **Character names are always first + surname on Forever.** The game finds a character only by both (whispers, mail, `/invite`), so never name one by `UnitName` or a menu's `name` alone:
  - `ns.UnitFullName(unit)`: a unit's full name, nil if none or secret.
  - `ns.MenuFullName(context)`: the player a `MENU_UNIT_*` menu was opened on (its unit, else `name` + `surname`).
  - `ns.SameName(a, b)`: two full names are the same character (case-insensitive).
  - `ns.SplitLeadingName(text)`: `"Ana Smith rest"` → `"Ana Smith", "rest"`; nil without two words.
- `ns.TooltipItemLink(tooltip, data)`: for an item tooltip post-call, the displayed item link, and the displayed item ID as a second result, or nil when the tooltip should be left alone (forbidden, not one of the standard game or item-ref tooltips, or without processing info). Handles the hyperlink and merchant re-lookup.
- `ns.BagSlots`: drawing on Blizzard's bag and bank item buttons (ItemLock, ItemTags). `OnUpdate(fn)` runs `fn(button)` for every shown bag or bank item button whenever Blizzard redraws a bag frame or a bank button (`BankPanelItemButtonMixin.Refresh`), on bags opening and on `BAG_UPDATE_DELAYED` (nothing is hooked until the first call). `Refresh()` runs them all now. `Each(fn)` visits every button seen so far, shown or not, e.g. to hide your frames on them. `ItemID(button)` is the item in a button (bank buttons through `GetBankTabID`/`GetContainerSlotID`). `Frames()` lists Blizzard's bag frames and `ShownFrameFor(bagID)` finds the shown one holding a bag: use these, never `ContainerFrameUtil_EnumerateContainerFrames`/`_GetShownFrameForID`/`_EnumerateBagFrames` (calling those first taints the bags and the bank, see `docs/forever-notes.md`).
- `ns.ItemKey(itemID, suffix)` and `ns.ItemKeyFromLink(link)`: item keys, `"<itemID>"` or `"<itemID>:<suffix>"` for random-suffix items (AuctionValue prices by them, LootTracker counts by them). `ItemKeyFromLink` takes a link or item string and gives nil for anything else.
- `ns.Price`: how addons value items, from AuctionValue's global `AuctionValueAPI` when loaded (vendor prices only without it). `SELL_SOURCES` / `BUY_SOURCES` are `{ value, label }` choices (`vendor` or `listings`, then `curLow/curMed/curHigh`, `weekLow/weekMed/weekHigh`); `AH_CUT` is 0.95. `Sell(item, settings, vendor)` -> copper, `"vendor"|"ah"` (settings: `sellSource`, `vendorWhenHigher`, `ahCut`; `vendor` optional, else `VendorSell`); a 7d price missing falls back to now, a vendor price of 0 counts as none. `Buy(item, source, n)` -> copper per unit (`"listings"` walks the scan's listings; a cheaper vendor price wins). `VendorSell(itemID)`, `ListingUnit(n, cost, available, rest, vendor)`, `Valid(list, value)` (for migrations), and the pure `PickSell` / `PickBuy`. `SellOptions(o, onChange)` and `BuyOptions(o, onChange)` add the `sellSource`, `vendorWhenHigher`, `ahCut` and `buySource` controls to `ns.Options`; the addon's `ns.DEFAULTS` must hold those keys.
- `ns.Filter`: a saved block or allow list of names (spells, buffs, items) with its own window (BuffGlow's buff list, RankCheck's spell list). `Filter.New(data, opts)` fills in the saved table `data` (`{ mode = "block"|"allow", names = { [name] = true } }`; keep it in an addon's `<Addon>Data`, not its settings). `opts`: `title`, `frameName` (unique global), `checkLabel` (the tick column, e.g. "Glow"), `blockText`/`allowText` (what each mode means), `candidates()` (a list of `{ name, note }` the window offers besides the listed names, e.g. learned buffs) and `onChange()`. `filter:Allows(name)` is whether the addon acts on a name (case-insensitive); `SetAllowed(name, bool)` makes it so in either mode; `SetListed`, `Find`, `SetMode`, `Names`, `Rows`. `Open()`/`Toggle()` show the window: a mode button, a box to add a name (a pasted spell or item link works, `Filter.ParseName`), and a tick per name. `Ctrl+Alt+Shift`-style quick ignores should call `SetAllowed(name, false)`.
- `ns.Ago(seconds)`: how long ago, in words: "just now", "5 minutes ago", "an hour ago", "yesterday", "3 weeks ago", "2 years ago".
- `ns.FuzzyScore(query, name)`: how well `query` matches `name`, case-insensitive. Higher is better, nil is no match. Exact > prefix > word start > substring > subsequence (a tighter span scores higher). GlobalInventory's and VendorFinder's searches rank with it.
- Tooltip lines shown only while a key is held: `ns.MODIFIER_CHOICES` (choices for `Options:Dropdown`, stored as `"none"`, `"alt"`, `"ctrl"` or `"shift"`), `ns.ModifierHeld(which)`, `ns.AddModifierHint(tooltip, which)` ("Hold Alt for details", once per tooltip and key even when several addons add it, through the global `ForeverTooltipHints`) and `ns.RefreshTooltipOnModifier(getWhich)` (rebuilds the shown hover tooltip and chat-link tooltip, `ItemRefTooltip`, when that key goes down or up).
- `ns.RecipeSlots(schematic)`: the required, non-zero reagent slots of a `C_TradeSkillUI.GetRecipeSchematic` result as `{ {itemIDs = {...}, qty = n}, ... }`. A required slot with no item IDs (a currency reagent, say) is kept with an empty `itemIDs`, so it counts as unowned and unpriced. A nil schematic gives an empty list.
- `ns.ItemName(itemID, onLoaded)`: the item's name, or nil while it isn't loaded. **Use it for every item name an addon shows**: on Forever most names load from the server on request. A missing name is requested (again only after 10 s without an answer, or after the client evicted it). When it arrives, `onLoaded(itemIDs)` runs on the next frame, once per function however many arrived, so pass a stable redraw function, not a new closure. An item the client can't name (an ID it doesn't have, or an unreleased item the server answers with a failure) is never asked for again this session and never calls back. Callers show their own fallback (`"item 1234"`).
- `ns.PlateKit`: nameplate unit-frame helpers for addons that restyle plates. `IsUnitFrame(frame)`, `FrameForUnit(unit)`, `Fit(frame, scale)` (anchored at the plate's bottom, plate-sized, scaled, kept plate-sized on resize), `Raise(frame, isOurs)` (one strata above the highest plate; `isOurs(unitFrame)` leaves your own frames out of that scan), `Restore(frame)` (scale 1, fills the plate, its strata), `Border(parent, size)` and `Above(strata)`. Unit frames are pooled: always `Restore` one when it stops being yours.
- `ns.On(event, fn)`: the event bus. Each handler runs on its own: one that errors is reported through the game's error handler and the rest still run.
- `ns.OnLoaded(fn)`: runs once `<Addon>Settings` is loaded into `ns.settings`. Settings from older versions are dropped and missing ones get their default from `ns.DEFAULTS`. Callbacks run in the order registered.
- `ns.Options`: the options window (Esc → Options → AddOns). Call `Begin`, then add `Checkbox`, `Slider`, `Dropdown` (choices as a list of `{ value, label }`, or a function returning one, read each time the list opens), `ColorSwatch`, `Button` or `Header`, then `End`. `Button(label, buttonText, onClick, tooltip)` is a button row with no setting. Each control is bound to a key in `ns.DEFAULTS`, and the default's type picks the setting type. `Slider` returns its setting: `setting:SetValue(v)` changes it and moves the slider. `ns.Options:Open()` opens the window.

An addon's `Core.lua` sets `ns.DEFAULTS` (and `ns.COLOR` if wanted, and `ns.TITLE` when the name players see in chat and the options isn't the folder name; settings stay keyed by the folder) and registers anything else it saves with `ns.OnLoaded`.

## Changing it

Edit `shared/Common.lua`, never the copies, then copy it into every addon:

```sh
scripts/sync-shared.sh           # update the copies
scripts/sync-shared.sh --check   # fail if any copy is out of date
```

## Tests

```sh
luajit shared/tests/run.lua   # from the repository root
```

This tests the helpers, then loads every addon from its `.toc` against a stub client. Each addon has to load, build its options window and run its slash commands without errors, and its embedded `Common.lua` has to match.
