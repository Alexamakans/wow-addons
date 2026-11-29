-- The cursors the picker offers: an Enum.Cursormode key, a label, and the image the
-- game draws for it (the file names Blizzard_GlueXML/Mainline/Redlist.xml lists), or
-- nil when no image is known and the picker shows the label instead.
local _, ns = ...

local function c(mode, label, file)
    return { mode = mode, label = label, texture = file and ("Interface\\Cursor\\" .. file) }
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
for _, cursor in ipairs(ns.CURSORS) do labels[cursor.mode] = cursor.label end
for _, e in ipairs(ERRORS) do
    local base = e[1] .. "Cursor"
    table.insert(ns.CURSORS, c(e[1] .. "ErrorCursor", (labels[base] or e[1]) .. " (can't)",
        e[2] and ("Unable" .. e[2])))
end
