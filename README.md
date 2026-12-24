# WoW Forever addons

Addons for **World of Warcraft: Forever** (interface 16001), not retail or Classic.

## Install

1. Download a zip from [Releases](https://github.com/Alexamakans/wow-addons/releases/latest): `wow-addons-vN.zip` for everything, or one addon's own zip.
2. Copy the folders inside `AddOns` into `World of Warcraft\_forever_\Interface\AddOns`.
3. Restart the game, or `/reload`.

The zip's `INSTALL.txt` walks through this in more detail. Settings are under Esc > Options > AddOns, and each addon folder has a `README.txt` explaining it.

## Addons

**Needs**: install this too, or the addon does nothing. **Works with**: optional extras, shown in brackets. A dash means none.

| Addon | What it does | Needs | Works with |
|---|---|---|---|
| AuctionTooltip | AuctionValue prices in item tooltips | AuctionValue | - |
| AuctionValue | Auction house prices from your own scans, used by the other price addons | - | - |
| BuffGlow | Action buttons glow when their buff is missing or running out | - | - |
| CraftPlanner | Prices, a buy/craft tree and "(+x)" counts in the profession window | - | AuctionValue (prices), GlobalInventory (counts across characters) |
| DisenchantValue | Expected disenchant value in tooltips | - | AuctionValue (auction prices) |
| EmoteWheel | Hold a key for a wheel of emotes | - | - |
| EnchantConfirm | A tick to skip the "replace this enchant?" question | - | - |
| EnemyCursor | A cursor of your choice over enemy-faction players | - | - |
| ErrorLog | Saves every Lua error and blocked addon action, with its stack, in a window | - | - |
| Fishing | One key to cast, lure and reel in, plus session stats | - | - |
| FlightETA | Flight times learned from your own flights | - | - |
| Gathering | Cycles Find Herbs, Find Minerals and Find Treasure for you | - | - |
| GlobalInventory | Search every character's bags, bank, mail and gear | - | - |
| ItemLock | Locks items so a vendor right-click can't sell them | - | - |
| ItemTags | Tag items (Crafting, Vendor, AH...) and see the tag as a coloured border in your bags | - | - |
| KillOnSight | Kill-on-sight lists you can share, with a nameplate and sound warning | - | - |
| LeashList | A movable list of the mobs chasing you, with a countdown to when each gives up | - | - |
| LootTracker | Drop counts, chances and value per mob, chest, herb or fishing spot | - | AuctionValue (auction prices) |
| MailStash | Mails everything a character isn't using to your bank alt | - | CraftPlanner (keeps and mails craft reagents) |
| MouseTooltip | Tooltips appear at the mouse instead of the corner | - | - |
| Notes | Account and per-character notes | - | - |
| PartyPlates | Makes party members' nameplates stand out | - | - |
| ProfessionPlan | The cheapest way to level a profession, and what's profitable to craft | - | AuctionValue (prices), CraftPlanner (queue crafts) |
| PvPLog | Kills, deaths and assists against each enemy player, on their tooltip | - | - |
| QuestMap | Quest markers on zoomed-out maps, `/way` map pins (folder `TrackedQuestMap`) | - | - |
| QuestieQuiet | Hides Questie announcements in party, raid and instance chat, whoever sent them | - | - |
| RangeTint | Action button icons turn red while your target is out of range | - | Bartender4 (tints its bars too) |
| RankCheck | Marks action bar spells that aren't your highest known rank | - | - |
| SellPriceEach | Shows what one item of a stack sells for | - | - |
| SkyborneNodes | Shows Skyborne leylines and elemental convergences on zone maps | - | - |
| ThreatPercent | Your threat percentage next to each mob's nameplate | - | - |
| TrainerPlan | Shows what your class trainer teaches at each level | - | - |
| VendorFinder | `/find <item>` points you to the nearest vendor that sells it | - | - |
| ZoneInfo | World map zone names show faction colour and level range | - | - |

## Development

See [AGENTS.md](AGENTS.md) for repo rules and [docs/forever-notes.md](docs/forever-notes.md) for verified game API facts. Each addon's `DEVELOPMENT.md` covers its own code.

To release: add a version to [CHANGELOG.md](CHANGELOG.md), commit and push, then run `scripts/release.sh`.
