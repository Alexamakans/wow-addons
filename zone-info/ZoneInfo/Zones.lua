-- World map zones: ns.Zones[uiMapID] = { f = faction, min, max }. f is "H" (Horde),
-- "A" (Alliance) or "C" (contested); min and max are the Group Finder's level range,
-- absent when it has none. Generated from the DB2s of build 1.60.1.70938 by
-- scripts/gen-zones.py; don't edit.
local _, ns = ...

ns.Zones = {
    [1411] = { f = "H", min = 1, max = 14 }, -- Durotar
    [1412] = { f = "H", min = 1, max = 14 }, -- Mulgore
    [1413] = { f = "H", min = 8, max = 30 }, -- The Barrens
    [1416] = { f = "C", min = 28, max = 44 }, -- Alterac Mountains
    [1417] = { f = "C", min = 28, max = 44 }, -- Arathi Highlands
    [1418] = { f = "C", min = 33, max = 50 }, -- Badlands
    [1419] = { f = "C", min = 43, max = 60 }, -- Blasted Lands
    [1420] = { f = "H", min = 1, max = 14 }, -- Tirisfal Glades
    [1421] = { f = "H", min = 8, max = 24 }, -- Silverpine Forest
    [1422] = { f = "C", min = 48, max = 60 }, -- Western Plaguelands
    [1423] = { f = "C", min = 53, max = 63 }, -- Eastern Plaguelands
    [1424] = { f = "C", min = 18, max = 34 }, -- Hillsbrad Foothills
    [1425] = { f = "C", min = 38, max = 54 }, -- The Hinterlands
    [1426] = { f = "A", min = 1, max = 14 }, -- Dun Morogh
    [1427] = { f = "C", min = 43, max = 60 }, -- Searing Gorge
    [1428] = { f = "C", min = 48, max = 60 }, -- Burning Steppes
    [1429] = { f = "A", min = 1, max = 14 }, -- Elwynn Forest
    [1430] = { f = "C" }, -- Deadwind Pass
    [1431] = { f = "C", min = 18, max = 34 }, -- Duskwood
    [1432] = { f = "A", min = 8, max = 24 }, -- Loch Modan
    [1433] = { f = "C", min = 13, max = 30 }, -- Redridge Mountains
    [1434] = { f = "C", min = 28, max = 50 }, -- Stranglethorn Vale
    [1435] = { f = "C", min = 33, max = 50 }, -- Swamp of Sorrows
    [1436] = { f = "A", min = 8, max = 24 }, -- Westfall
    [1437] = { f = "C", min = 18, max = 34 }, -- Wetlands
    [1438] = { f = "A", min = 1, max = 14 }, -- Teldrassil
    [1439] = { f = "A", min = 8, max = 24 }, -- Darkshore
    [1440] = { f = "C", min = 18, max = 34 }, -- Ashenvale
    [1441] = { f = "C", min = 23, max = 40 }, -- Thousand Needles
    [1442] = { f = "C", min = 13, max = 32 }, -- Stonetalon Mountains
    [1443] = { f = "C", min = 28, max = 44 }, -- Desolace
    [1444] = { f = "C", min = 38, max = 54 }, -- Feralas
    [1445] = { f = "C", min = 33, max = 50 }, -- Dustwallow Marsh
    [1446] = { f = "C", min = 38, max = 54 }, -- Tanaris
    [1447] = { f = "C", min = 43, max = 60 }, -- Azshara
    [1448] = { f = "C", min = 46, max = 60 }, -- Felwood
    [1449] = { f = "C", min = 45, max = 60 }, -- Un'Goro Crater
    [1450] = { f = "C" }, -- Moonglade
    [1451] = { f = "C", min = 53, max = 60 }, -- Silithus
    [1452] = { f = "C", min = 53, max = 63 }, -- Winterspring
    [1453] = { f = "A" }, -- Stormwind City
    [1454] = { f = "H" }, -- Orgrimmar
    [1455] = { f = "A" }, -- Ironforge
    [1456] = { f = "H" }, -- Thunder Bluff
    [1457] = { f = "A" }, -- Darnassus
    [1458] = { f = "H" }, -- Undercity
    [2482] = { f = "C", min = 55, max = 60 }, -- Mount Hyjal
    [2521] = { f = "C", min = 1, max = 14 }, -- Zephras Isle
    [2548] = { f = "C", min = 33, max = 54 }, -- Riverglades
    [2652] = { f = "C" }, -- Shen'dralas
    [2665] = { f = "C", min = 1, max = 14 }, -- Zephras Isle
}
