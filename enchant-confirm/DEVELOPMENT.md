# EnchantConfirm: development

For working on EnchantConfirm in this repository. What it does is in [`EnchantConfirm/README.txt`](EnchantConfirm/README.txt), which ships with the addon.

## Install

Link or copy the `EnchantConfirm` folder into `_forever_/Interface/AddOns/`, then `/reload` (no restart needed).

## Tests

There is no logic of its own to test. `luajit shared/tests/run.lua` (repository root) loads it against the stub client.

## Detailed behaviour

- Setting `skip` (default off, the game's behaviour). The tick and the options checkbox both change it.
- Enchanting an item that already has an enchant from the profession window fires `REPLACE_TRADESKILL_ENCHANT`. Blizzard's handler shows the popup `REPLACE_TRADESKILL_ENCHANT`, and that popup's Yes button calls `C_Item.ReplaceTradeskillEnchant()`. With `skip` on, `Core.lua` hides the popup and makes that call itself.
- `TRADE_REPLACE_ENCHANT` (trade window, someone else's item) and `REPLACE_ENCHANT` (items that enchant, such as armour kits) are left alone.
- The tick (`Toggle.lua`) is a child of `ProfessionsFrame.CraftingPage`. It is anchored left of `CreateButton`, or left of `CreateAllButton` when that is shown. It is shown only when the Create button is shown and the recipe's transaction is `Enum.TradeskillRecipeType.Enchant`. It updates from a hook on `page.ValidateControls`, the `Professions.TransactionUpdated` registry event (which holds the unhooked function), and the two buttons' OnShow/OnHide.

## Verified in game

- Calling `C_Item.ReplaceTradeskillEnchant()` and `StaticPopup_Hide` from a `REPLACE_TRADESKILL_ENCHANT` event handler replaces the enchant with no popup and no "action blocked" error (2026-12-13, a `/run` test frame).

## Not yet checked in game

- The tick's position and look next to the Enchant button, and that it overlaps nothing.
- That it shows on enchant recipes only (not on rods or oils) and follows recipe changes.
- The full addon replacing an enchant with the tick on, and asking with it off.
