-- Flight path stops: ns.Nodes[nodeID] = { c = continent, x, y } in world yards.
-- x and y are UnitPosition("player")'s first two values. undiscoverable: no
-- flight master to discover there (CharacterBitNumber 0). Generated from the
-- TaxiNodes DB2 of build 1.60.1.70938 by scripts/gen-taxi-nodes.py; don't edit.
local _, ns = ...

ns.Nodes = {
    [1] = { c = 0, x = -8889.0, y = -0.5, undiscoverable = true }, -- Northshire Abbey
    [2] = { c = 0, x = -8832.8, y = 478.6 }, -- Stormwind, Elwynn
    [3] = { c = 0, x = 16391.8, y = 16341.2, undiscoverable = true }, -- Programmer Isle
    [4] = { c = 0, x = -10628.9, y = 1036.7 }, -- Sentinel Hill, Westfall
    [5] = { c = 0, x = -9429.1, y = -2231.4 }, -- Lakeshire, Redridge
    [6] = { c = 0, x = -4821.8, y = -1155.4 }, -- Ironforge, Dun Morogh
    [7] = { c = 0, x = -3792.3, y = -783.3 }, -- Menethil Harbor, Wetlands
    [8] = { c = 0, x = -5421.9, y = -2930.0 }, -- Thelsamar, Loch Modan
    [9] = { c = 0, x = -14271.8, y = 299.9, undiscoverable = true }, -- Booty Bay, Stranglethorn
    [10] = { c = 0, x = 478.9, y = 1536.6 }, -- The Sepulcher, Silverpine Forest
    [11] = { c = 0, x = 1568.6, y = 268.0 }, -- Undercity, Tirisfal
    [12] = { c = 0, x = -10515.5, y = -1261.7 }, -- Darkshire, Duskwood
    [13] = { c = 0, x = -0.1, y = -859.9 }, -- Tarren Mill, Hillsbrad
    [14] = { c = 0, x = -711.5, y = -515.5 }, -- Southshore, Hillsbrad
    [15] = { c = 0, x = 2253.4, y = -5344.9, undiscoverable = true }, -- Eastern Plaguelands
    [16] = { c = 0, x = -1240.5, y = -2515.1 }, -- Refuge Pointe, Arathi
    [17] = { c = 0, x = -916.3, y = -3496.9 }, -- Hammerfall, Arathi
    [18] = { c = 0, x = -14444.3, y = 509.6 }, -- Booty Bay, Stranglethorn
    [19] = { c = 0, x = -14473.0, y = 464.1 }, -- Booty Bay, Stranglethorn
    [20] = { c = 0, x = -12414.2, y = 146.3 }, -- Grom'gol, Stranglethorn
    [21] = { c = 0, x = -6634.0, y = -2180.1 }, -- Kargath, Badlands
    [22] = { c = 1, x = -1197.2, y = 29.7 }, -- Thunder Bluff, Mulgore
    [23] = { c = 1, x = 1677.6, y = -4315.7 }, -- Orgrimmar, Durotar
    [24] = { c = 0, x = -6666.0, y = -2222.3 }, -- Generic, World target for Zeppelin Paths
    [25] = { c = 1, x = -441.8, y = -2596.1 }, -- Crossroads, The Barrens
    [26] = { c = 1, x = 6341.4, y = 557.7 }, -- Auberdine, Darkshore
    [27] = { c = 1, x = 8643.6, y = 841.0 }, -- Rut'theran Village, Teldrassil
    [28] = { c = 1, x = 2827.3, y = -289.2 }, -- Astranaar, Ashenvale
    [29] = { c = 1, x = 966.6, y = 1040.3 }, -- Sun Rock Retreat, Stonetalon Mountains
    [30] = { c = 1, x = -5407.7, y = -2414.3 }, -- Freewind Post, Thousand Needles
    [31] = { c = 1, x = -4491.9, y = -775.9 }, -- Thalanaar, Feralas
    [32] = { c = 1, x = -3825.4, y = -4516.6 }, -- Theramore, Dustwallow Marsh
    [33] = { c = 1, x = 2681.1, y = 1461.7 }, -- Stonetalon Peak, Stonetalon Mountains
    [34] = { c = 1, x = -1965.2, y = -5824.3, undiscoverable = true }, -- Transport, Booty Bay - Ratchet
    [35] = { c = 1, x = 1320.1, y = -4649.2, undiscoverable = true }, -- Transport, Orgrimmar Zepplins
    [36] = { c = 0, x = -8644.6, y = 433.3, undiscoverable = true }, -- Generic, World target
    [37] = { c = 1, x = 139.2, y = 1325.8 }, -- Nijel's Point, Desolace
    [38] = { c = 1, x = -1767.6, y = 3263.9 }, -- Shadowprey Village, Desolace
    [39] = { c = 1, x = -7224.0, y = -3734.6 }, -- Gadgetzan, Tanaris
    [40] = { c = 1, x = -7048.9, y = -3780.4 }, -- Gadgetzan, Tanaris
    [41] = { c = 1, x = -4373.8, y = 3338.6 }, -- Feathermoon, Feralas
    [42] = { c = 1, x = -4419.9, y = 199.3 }, -- Camp Mojache, Feralas
    [43] = { c = 0, x = 283.7, y = -2002.8 }, -- Aerie Peak, The Hinterlands
    [44] = { c = 1, x = 3661.5, y = -4390.4 }, -- Valormok, Azshara
    [45] = { c = 0, x = -11112.2, y = -3435.7 }, -- Nethergarde Keep, Blasted Lands
    [46] = { c = 0, x = -986.4, y = -547.9, undiscoverable = true }, -- Southshore Ferry, Hillsbrad
    [47] = { c = 0, x = -12418.8, y = 235.4, undiscoverable = true }, -- Transport, Grom'gol - Orgrimmar
    [48] = { c = 1, x = 5068.4, y = -337.2 }, -- Bloodvenom Post, Felwood
    [49] = { c = 1, x = 7458.5, y = -2487.2 }, -- Moonglade
    [52] = { c = 1, x = 6799.2, y = -4742.4 }, -- Everlook, Winterspring
    [53] = { c = 1, x = 6813.1, y = -4611.1 }, -- Everlook, Winterspring
    [54] = { c = 1, x = -4203.9, y = 3284.0, undiscoverable = true }, -- Transport, Feathermoon - Feralas
    [55] = { c = 1, x = -3147.4, y = -2842.2 }, -- Brackenwall Village, Dustwallow Marsh
    [56] = { c = 0, x = -10457.0, y = -3279.2 }, -- Stonard, Swamp of Sorrows
    [57] = { c = 1, x = 8701.5, y = 991.4, undiscoverable = true }, -- Fishing Village, Teldrassil
    [58] = { c = 1, x = 3374.7, y = 997.0 }, -- Zoram'gar Outpost, Ashenvale
    [59] = { c = 30, x = 574.2, y = -46.7, undiscoverable = true }, -- Dun Baldar, Alterac Valley
    [60] = { c = 30, x = -1335.4, y = -319.7, undiscoverable = true }, -- Frostwolf Keep, Alterac Valley
    [61] = { c = 1, x = 2302.4, y = -2524.6 }, -- Splintertree Post, Ashenvale
    [62] = { c = 1, x = 7793.6, y = -2403.5, undiscoverable = true }, -- Nighthaven, Moonglade
    [63] = { c = 1, x = 7787.7, y = -2404.1, undiscoverable = true }, -- Nighthaven, Moonglade
    [64] = { c = 1, x = 2722.0, y = -3880.6 }, -- Talrendis Point, Azshara
    [65] = { c = 1, x = 6205.9, y = -1949.6 }, -- Talonbranch Glade, Felwood
    [66] = { c = 0, x = 931.3, y = -1430.1 }, -- Chillwind Camp, Western Plaguelands
    [67] = { c = 0, x = 2271.1, y = -5340.8 }, -- Light's Hope Chapel, Eastern Plaguelands
    [68] = { c = 0, x = 2327.4, y = -5286.9 }, -- Light's Hope Chapel, Eastern Plaguelands
    [69] = { c = 1, x = 7470.4, y = -2123.4 }, -- Moonglade
    [70] = { c = 0, x = -7504.0, y = -2187.5 }, -- Flame Crest, Burning Steppes
    [71] = { c = 0, x = -8364.6, y = -2738.4 }, -- Morgan's Vigil, Burning Steppes
    [72] = { c = 1, x = -6811.4, y = 836.7 }, -- Cenarion Hold, Silithus
    [73] = { c = 1, x = -6761.8, y = 772.0 }, -- Cenarion Hold, Silithus
    [74] = { c = 0, x = -6552.6, y = -1168.3 }, -- Thorium Point, Searing Gorge
    [75] = { c = 0, x = -6554.9, y = -1100.1 }, -- Thorium Point, Searing Gorge
    [76] = { c = 0, x = -635.3, y = -4720.5 }, -- Revantusk Village, The Hinterlands
    [77] = { c = 1, x = -2380.7, y = -1882.7 }, -- Camp Taurajo, The Barrens
    [78] = { c = 0, x = 3133.3, y = -3399.9, undiscoverable = true }, -- Naxxramas
    [79] = { c = 1, x = -6113.8, y = -1142.7 }, -- Marshal's Refuge, Un'Goro Crater
    [80] = { c = 1, x = -894.6, y = -3773.0 }, -- Ratchet, The Barrens
    [84] = { c = 0, x = 2998.7, y = -3050.1, undiscoverable = true }, -- Plaguewood Tower, Eastern Plaguelands
    [85] = { c = 0, x = 3109.3, y = -4285.1, undiscoverable = true }, -- Northpass Tower, Eastern Plaguelands
    [86] = { c = 0, x = 2499.2, y = -4742.9, undiscoverable = true }, -- Eastwall Tower, Eastern Plaguelands
    [87] = { c = 0, x = 1857.6, y = -3658.5, undiscoverable = true }, -- Crown Guard Tower, Eastern Plaguelands
    [559] = { c = 1, x = 5283.2, y = -3306.7 }, -- Summit of Eternity, Mount Hyjal
    [2913] = { c = 1, x = -5167.3, y = -2788.5, undiscoverable = true }, -- Quest Path 9571: 1.60.0 - Shaman - Level 40 Quest - Thousand Needles - H - 6
    [2914] = { c = 1, x = -5459.7, y = -2468.3, undiscoverable = true }, -- Quest Path 9574: 1.60.0 - Shaman - Level 40 Quest - Thousand Needles - H - 6 - Flight Back
    [2930] = { c = 1, x = 7470.7, y = -2126.8, undiscoverable = true }, -- Quest Path 9620: S03 - Runecarving - Shaman - Level 40 Rune - Corrupted Fire Totem - Tal Taxi Path - KJA
    [3203] = { c = 0, x = -7923.7, y = -4783.0 }, -- Rog'mar, Riverglades
    [3205] = { c = 0, x = -4375.7, y = 864.8 }, -- Tidegear Coast, Dun Morogh
    [3206] = { c = 0, x = -6554.9, y = -1100.1 }, -- zzOLDBolder'ok, Riverglades
    [3207] = { c = 0, x = -711.5, y = -515.5 }, -- zzOLDRiverglades, Farholde Keep
    [3208] = { c = 1, x = -894.6, y = -3773.0 }, -- zzOLDPowderfuse Port, Riverglades
    [3242] = { c = 1, x = 4393.5, y = -2836.4 }, -- Tainted Foothills, Mount Hyjal
    [3260] = { c = 0, x = 73.1, y = 224.2, undiscoverable = true }, -- Quest Path 11512: 1.60.0 - Dalaran Translocation Path
    [3261] = { c = 1, x = -5167.3, y = -2788.5, undiscoverable = true }, -- Quest Path 11515: 1.60.0 - Shaman - Level 40 Quest - Thousand Needles - A - 6
    [3262] = { c = 1, x = -4491.9, y = -775.9, undiscoverable = true }, -- Quest Path 11517: 1.60.0 - Shaman - Level 40 Quest - Thousand Needles - A - 6 - Flight Back
    [3274] = { c = 0, x = -8157.2, y = -5724.7 }, -- Powderfuse Port, Riverglades
    [3275] = { c = 0, x = -8180.0, y = -5616.3 }, -- Powderfuse Port, Riverglades
    [3276] = { c = 0, x = -9104.1, y = -4830.5 }, -- Farholde Keep, Riverglades
    [3361] = { c = 2991, x = 3014.2, y = 134.7, undiscoverable = true }, -- Quest Path 12018: 1.60.1 - Zephras Isle - Spires Wind Bridge
}
