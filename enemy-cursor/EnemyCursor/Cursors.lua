-- The cursors the picker offers. Each has a key (what settings.cursor stores), a label,
-- the image the picker shows (nil: it shows the label), and how it's set: mode, an
-- Enum.Cursormode key for SetCursorByMode (images: the file names
-- Blizzard_GlueXML/Mainline/Redlist.xml lists); path, an image for SetCursor; or
-- custom, the image at settings.customPath.
local _, ns = ...

local function c(mode, label, file)
    return { key = mode, mode = mode, label = label, texture = file and ("Interface\\Cursor\\" .. file) }
end

ns.CURSORS = {
    c("AttackCursor", "Attack", "Attack"),
    c("PointCursor", "Point", "Point"),
    c("CastCursor", "Cast", "Cast"),
    c("InspectCursor", "Inspect", "Inspect"),
    c("InteractCursor", "Interact", "Interact"),
    c("SpeakCursor", "Speak", "Speak"),
    c("BuyCursor", "Buy", "Buy"),
    c("RepairCursor", "Repair", "Repair"),
    c("RepairnpcCursor", "Repair NPC", "RepairNPC"),
    c("TrainerCursor", "Trainer", "Trainer"),
    c("TaxiCursor", "Flight master", "Taxi"),
    c("InnkeeperCursor", "Innkeeper", "Innkeeper"),
    c("MailCursor", "Mail", "Mail"),
    c("LootAllCursor", "Loot", "LootAll"),
    c("PickupCursor", "Pick up", "Pickup"),
    c("ItemCursor", "Item", "Item"),
    c("LockCursor", "Pick lock", "PickLock"),
    c("MineCursor", "Mine", "Mine"),
    c("GatherCursor", "Herb", "GatherHerbs"),
    c("SkinCursor", "Skin", "Skin"),
    c("SkinAllianceCursor", "Skin (Alliance)", "SkinAlliance"),
    c("SkinHordeCursor", "Skin (Horde)", "SkinHorde"),
    c("QuestCursor", "Quest", "Quest"),
    c("QuestRepeatableCursor", "Repeatable quest", "QuestRepeatable"),
    c("QuestTurninCursor", "Quest turn-in", "QuestTurnIn"),
    c("VehicleCursor", "Vehicle", "vehichleCursor"),
    c("EnchantCursor", "Enchant"),
    c("StablemasterCursor", "Stable master"),
    c("PaletteCursor", "Palette"),
    c("BroomCursor", "Broom"),
    c("HoldingHandCursor", "Open hand"),
    c("GrabbingHandCursor", "Grabbing hand"),
    c("PingCursor", "Ping"),
    c("MapPinCursor", "Map pin"),
    c("CampaignQuestCursor", "Campaign quest"),
    c("QuestImportantCursor", "Important quest"),
    c("QuestLegendaryCursor", "Legendary quest"),
    c("QuestMetaCursor", "Meta quest"),
    c("QuestRecurringCursor", "Recurring quest"),
    c("CampaignQuestTurninCursor", "Campaign quest turn-in"),
    c("QuestImportantTurninCursor", "Important quest turn-in"),
    c("QuestLegendaryTurninCursor", "Legendary quest turn-in"),
    c("QuestMetaTurninCursor", "Meta quest turn-in"),
    c("QuestRecurringTurninCursor", "Recurring quest turn-in"),
    c("UIMoveCursor", "Move window"),
    c("UIResizeCursor", "Resize window"),
    c("GamepadInteractCursor", "Gamepad interact"),
}

-- Game cursor images with no Enum.Cursormode of their own, set by path. Blizzard's
-- VehicleSeatIndicator.lua sets Driver and Gunner this way. The rest are every other
-- Interface\\Cursor\\ image in the community listfile, from all WoW versions: the
-- picker hides any the game says it doesn't have (ns.Available). Each also has an
-- Unable<file> ("can't") image, listed with the other "can't" cursors below.
local IMAGES = {
    { "Driver", "Driver", "Vehicle driver" }, { "Gunner", "Gunner", "Vehicle gunner" },
    { "Axe", "Axe", "Axe" }, { "Sawblade", "Sawblade", "Saw blade" },
    { "Fishing", "Fishing", "Fishing" }, { "DisarmTrap", "DisarmTrap", "Disarm trap" },
    { "EngineerSkin", "EngineerSkin", "Engineer skin" }, { "Ferry", "Ferry", "Ferry" },
    { "Teleport", "Teleport", "Teleport" }, { "ArgusTeleporter", "ArgusTeleporter", "Argus teleporter" },
    { "BastionTeleporter", "BastionTeleporter", "Bastion teleporter" },
    { "ProgenitorFlightMaster", "ProgenitorFlightMaster", "Progenitor flight master" },
    { "Directions", "Directions", "Directions" }, { "Reforge", "Reforge", "Reforge" },
    { "Transmogrify", "Transmogrify", "Transmogrify" }, { "VoidStorage", "VoidStorage", "Void storage" },
    { "WorkOrders", "WorkOrders", "Work orders" }, { "Missions", "Missions", "Missions" },
    { "Architect", "Architect", "Architect" }, { "Petting", "Petting", "Petting" },
    { "WildPet", "WildPet", "Wild pet" }, { "WildPetCapturable", "WildPetCapturable", "Wild pet (capturable)" },
    { "WildPetCrate", "WildPetCrate", "Wild pet crate" }, { "Crosshairs", "Crosshairs", "Crosshairs" },
    { "PVP", "PVP", "PvP" }, { "QuestInteract", "QuestInteract", "Quest interact" },
    { "ThumbsUp", "ThumbsUp", "Thumbs up" }, { "OpenHand", "OpenHand", "Open hand (image)" },
    { "OpenHandGlow", "OpenHandGlow", "Open hand glow" },
    { "UICursorMove", "UI-Cursor-Move", "Move arrows" }, { "UICursorSize", "UI-Cursor-Size", "Resize arrows" },
    { "UICursorSizeLeft", "UI-Cursor-SizeLeft", "Resize arrows (left)" },
    { "UICursorSizeRight", "UI-Cursor-SizeRight", "Resize arrows (right)" },
}

local function image(key, file, label)
    local path = "Interface\\CURSOR\\" .. file
    return { key = key, path = path, label = label, texture = path, checkFile = true }
end
for _, i in ipairs(IMAGES) do table.insert(ns.CURSORS, image(i[1], i[2], i[3])) end
table.insert(ns.CURSORS, { key = "custom", custom = true, label = "Your image" })

-- The "can't do that" version of each cursor that has one: <Name>ErrorCursor, drawn
-- from Interface\Cursor\Unable<file> where the game has that image. Left out of the
-- whole Enum.Cursormode list: NoCursor and CustomCursor (no image of their own).
local ERRORS = {
    { "Attack", "Attack" }, { "Point", "Point" }, { "Cast", "Cast" }, { "Inspect", "Inspect" },
    { "Interact", "Interact" }, { "Speak", "Speak" }, { "Buy", "Buy" }, { "Repair", "Repair" },
    { "Repairnpc", "RepairNPC" }, { "Trainer", "Trainer" }, { "Taxi", "Taxi" },
    { "Innkeeper", "Innkeeper" }, { "Mail", "Mail" }, { "LootAll", "LootAll" },
    { "Pickup", "Pickup" }, { "Item", "Item" }, { "Lock", "PickLock" }, { "Mine", "Mine" },
    { "Gather", "GatherHerbs" }, { "Skin", "Skin" }, { "SkinAlliance", "SkinAlliance" },
    { "SkinHorde", "SkinHorde" }, { "Quest", "Quest" }, { "QuestRepeatable", "QuestRepeatable" },
    { "QuestTurnin", "QuestTurnIn" }, { "Vehicle", "vehichleCursor" },
    { "Enchant" }, { "Stablemaster" }, { "Palette" }, { "Broom" }, { "HoldingHand" },
    { "GrabbingHand" }, { "Ping" }, { "MapPin" }, { "CampaignQuest" }, { "CampaignQuestTurnin" },
    { "QuestImportant" }, { "QuestImportantTurnin" }, { "QuestLegendary" },
    { "QuestLegendaryTurnin" }, { "QuestMeta" }, { "QuestMetaTurnin" }, { "QuestRecurring" },
    { "QuestRecurringTurnin" },
}

local labels = {}
for _, cursor in ipairs(ns.CURSORS) do labels[cursor.key] = cursor.label end
-- The "can't" versions aren't offered in the picker: ns.CANT maps a cursor's key to its
-- "can't" version's key, shown instead while out of range (Swap.lua).
ns.CANT = {}
local function cant(baseKey, entry)
    entry.unable = true
    ns.CANT[baseKey] = entry.key
    table.insert(ns.CURSORS, entry)
end
for _, e in ipairs(ERRORS) do
    local base = e[1] .. "Cursor"
    cant(base, c(e[1] .. "ErrorCursor", (labels[base] or e[1]) .. " (can't)", e[2] and ("Unable" .. e[2])))
end
for _, i in ipairs(IMAGES) do
    cant(i[1], image("Unable" .. i[1], "Unable" .. i[2], i[3] .. " (can't)"))
end

ns.CURSOR_BY_KEY = {}
for _, cursor in ipairs(ns.CURSORS) do ns.CURSOR_BY_KEY[cursor.key] = cursor end

-- Whether the picker shows a cursor: an image the game says it doesn't have
-- (GetFileIDFromPath gives nil) is hidden. The check counts only when it exists, doesn't
-- error, and knows Gunner (seen working in game); otherwise everything is shown.
local fileCheck -- nil: not decided yet; false: unreliable; else the function
local known = {}  -- path -> whether the game has it, once asked

function ns.ResetAvailability() fileCheck = nil; known = {} end

local function fileID(path)
    local ok, id = pcall(GetFileIDFromPath, path)
    return ok and id or nil
end

-- Whether the picker offers a cursor: not a "can't" version, and the game has it.
function ns.Listed(cursor)
    return not cursor.unable and ns.Available(cursor)
end

function ns.Available(cursor)
    if not cursor.checkFile then return true end
    if fileCheck == nil then
        fileCheck = type(GetFileIDFromPath) == "function"
            and fileID(ns.CURSOR_BY_KEY.Gunner.path) ~= nil and fileID or false
    end
    if not fileCheck then return true end
    if known[cursor.path] == nil then known[cursor.path] = fileCheck(cursor.path) ~= nil end
    return known[cursor.path]
end

-- The custom path trimmed, or nil when it's empty.
function ns.CustomPath()
    local path = (ns.settings.customPath or ""):match("^%s*(.-)%s*$")
    return path ~= "" and path or nil
end
