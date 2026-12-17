# WoW Forever addons

Addons for **World of Warcraft: Forever** (interface 16001). They aren't built for retail or Classic.

## Install

1. Download a zip from [Releases](https://github.com/Alexamakans/wow-addons/releases/latest): `wow-addons-vN.zip` for everything, or one addon's own zip.
2. Copy the folders inside `AddOns` into `World of Warcraft\_forever_\Interface\AddOns`.
3. Restart the game, or `/reload`.

Each zip's `INSTALL.txt` has the details. Each addon's folder has a `README.txt`. Options are under Esc > Options > AddOns.

## Addons

| Addon | What it does |
|---|---|
| AuctionTooltip | AuctionValue prices in item tooltips (needs AuctionValue) |
| AuctionValue | Records auction house prices from your scans |
| BuffGlow | Action buttons glow when their buff is missing or running out |
| CraftPlanner | Prices, a buy/craft tree and "(+x)" counts in the profession window |
| DisenchantValue | Expected disenchant value in tooltips |
| EmoteWheel | Hold a key for a wheel of emotes |
| EnchantConfirm | Turns the "replace this enchant?" question off or on |
| EnemyCursor | Your own cursor while hovering an enemy-faction player |
| Fishing | One key to cast, lure and reel in, plus session stats |
| FlightETA | Flight times learned from your own flights |
| Gathering | Switches between Find Herbs, Find Minerals and Find Treasure for you |
| GlobalInventory | Search every character's bags, bank, mail and gear |
| ItemLock | Locks items so a vendor right-click can't sell them |
| ItemTags | Coloured bag borders for your plans (Crafting, Vendor, AH...) |
| KillOnSight | Shared kill-on-sight lists with nameplate and sound warnings |
| LootTracker | Drop counts, chances and value per mob, chest, herb or fishing spot |
| MailStash | Mails everything a character isn't using to your bank alt |
| MouseTooltip | Tooltips at the mouse cursor |
| Notes | Account and per-character notes |
| PartyPlates | Party members' nameplates stand out |
| ProfessionPlan | Cheapest profession levelling route and profitable crafts |
| PvPLog | Kills, deaths and assists against each enemy player, on their tooltip |
| QuestMap | Quest markers on zoomed-out maps (folder `TrackedQuestMap`) |
| QuestieQuiet | Hides Questie's party, raid and instance chat announcements |
| RangeTint | Action button icons turn red while your target is out of range |
| RankCheck | Marks action bar spells that aren't your highest rank |
| SellPriceEach | Shows what one item of a stack sells for |
| SkyborneNodes | Pins Skyborne leylines and elemental convergences on zone maps |
| ThreatPercent | Your threat percentage next to each mob's nameplate |
| TrainerPlan | What your class trainer teaches at each level |
| VendorFinder | `/find <item>` points you to the nearest vendor that sells it |
| ZoneInfo | World map zone names show faction colour and level range |

## Development

See [AGENTS.md](AGENTS.md) for repo rules and [docs/forever-notes.md](docs/forever-notes.md) for verified game API facts. Each addon's `DEVELOPMENT.md` covers its own code. Releases: [CHANGELOG.md](CHANGELOG.md), then `scripts/release.sh`.
