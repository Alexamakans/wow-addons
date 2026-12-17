-- Finds spells on the action bars that are not the highest known rank, marks
-- their buttons and reports new ones in chat.
local _, ns = ...
local Scanner = {}
ns.Scanner = Scanner

local MAX_ACTION_SLOT = 180 -- every action bar page, including stance/form pages
-- The tutorial "look here" arrow, tinted red, bobbing toward the icon's center.
local ARROW_ATLAS, GLOW_ATLAS = "NPE_ArrowDown", "NPE_ArrowDownGlow"
local ARROW_COLOR = { 1, 0.15, 0.1 }
local ARROW_SCALE = 4      -- arrow size relative to the button's width
local ARROW_MIN_SIZE = 140
-- The arrow atlas has empty space below the visible point; this share of the
-- arrow's height is lowered so the point (not the texture edge) reaches the
-- icon's center. Measured in-game: about one button height at ARROW_SCALE 4.
local ARROW_TIP_INSET = 0.25
local BOB_DISTANCE = 40    -- pixels the arrow travels toward the center
local BOB_DURATION = 0.45  -- seconds per direction

local markers = {}   -- button -> marker frame
local announced = {} -- spellID -> true once reported this session
local pending = false

-- Returns the spellID in an action slot if it's a spell that isn't the
-- highest rank the player knows, or nil.
function Scanner.OutdatedSpellInSlot(slot)
    if not slot or ns.IsSecret(slot) then return nil end
    local actionType, id = GetActionInfo(slot)
    if ns.IsSecret(actionType) or ns.IsSecret(id) then return nil end
    if actionType ~= "spell" or not id then return nil end
    if ns.filter and not ns.filter:Allows(C_Spell.GetSpellName(id)) then return nil end
    if C_ActionBar.IsHighestSpellRank(id) then return nil end
    return id
end

function Scanner.SpellLabel(spellID)
    local name = C_Spell.GetSpellName(spellID) or ("spell " .. spellID)
    local rank = C_Spell.GetSpellSubtext(spellID)
    if rank and rank ~= "" then return ("%s (%s)"):format(name, rank) end
    return name
end

-- Every spell name on the action bars, once, for the spell list window:
-- { name = , note = "lower rank" when one is outdated }.
function Scanner.BarSpells()
    local list, byName = {}, {}
    for slot = 1, MAX_ACTION_SLOT do
        local actionType, id = GetActionInfo(slot)
        if not (ns.IsSecret(actionType) or ns.IsSecret(id)) and actionType == "spell" and id then
            local name = C_Spell.GetSpellName(id)
            if name and not ns.IsSecret(name) then
                local row = byName[name]
                if not row then
                    row = { name = name, note = "on bars" }
                    byName[name] = row
                    list[#list + 1] = row
                end
                if not C_ActionBar.IsHighestSpellRank(id) then row.note = "lower rank" end
            end
        end
    end
    return list
end

-- Outdated spells in every action slot, deduplicated, in slot order.
function Scanner.OutdatedSpells()
    local list, seen = {}, {}
    for slot = 1, MAX_ACTION_SLOT do
        local id = Scanner.OutdatedSpellInSlot(slot)
        if id and not seen[id] then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    return list
end

-- Spell name -> the spellID of its highest known rank, from the player's
-- spellbook (which lists every rank, low ones included).
local function highestRanks()
    local bank = Enum.SpellBookSpellBank.Player
    local byName = {}
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
        if info then
            for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = C_SpellBook.GetSpellBookItemInfo(i, bank)
                local id = item and item.spellID
                if id and not ns.IsSecret(id) and item.itemType == Enum.SpellBookItemType.Spell
                    and C_ActionBar.IsHighestSpellRank(id) then
                    local name = C_Spell.GetSpellName(id)
                    if name and not ns.IsSecret(name) then byName[name] = id end
                end
            end
        end
    end
    return byName
end

-- Puts the highest known rank in every action slot that holds a lower rank
-- (spells the filter skips are left alone). Returns how many slots changed,
-- or nil and a reason when it can't run.
function Scanner.Upgrade()
    if InCombatLockdown() then return nil, "can't change action bars in combat." end
    if GetCursorInfo() then return nil, "empty your cursor first." end
    local best = highestRanks()
    local count = 0
    for slot = 1, MAX_ACTION_SLOT do
        local id = Scanner.OutdatedSpellInSlot(slot)
        local newID = id and best[C_Spell.GetSpellName(id)]
        if newID and newID ~= id then
            C_Spell.PickupSpell(newID)
            PlaceAction(slot) -- the old rank ends up on the cursor
            ClearCursor()
            count = count + 1
        end
    end
    return count
end

local function getMarker(button)
    local marker = markers[button]
    if marker then return marker end
    -- The marker frame is the arrow itself: its bottom (the arrow tip) starts
    -- BOB_DISTANCE above the button's center and OnUpdate below moves it down
    -- to the center and back.
    marker = CreateFrame("Frame", nil, button)
    marker:SetPoint("BOTTOM", button, "CENTER", 0, BOB_DISTANCE)
    marker.tipInset = 0 -- set from the arrow's size in showMarker
    marker:SetFrameLevel(button:GetFrameLevel() + 5) -- above cooldown swipe and flash

    local arrow = marker:CreateTexture(nil, "ARTWORK")
    arrow:SetAllPoints(marker)
    if C_Texture.GetAtlasInfo(ARROW_ATLAS) then
        arrow:SetAtlas(ARROW_ATLAS)
        arrow:SetDesaturated(true) -- the atlas is gold; grey it so the tint comes out red
        arrow:SetVertexColor(unpack(ARROW_COLOR))
        if C_Texture.GetAtlasInfo(GLOW_ATLAS) then
            local glow = marker:CreateTexture(nil, "OVERLAY")
            glow:SetAllPoints(marker)
            glow:SetAtlas(GLOW_ATLAS)
            glow:SetDesaturated(true)
            glow:SetVertexColor(unpack(ARROW_COLOR))
            glow:SetBlendMode("ADD")
            glow:SetAlpha(0.75)
        end
    else
        arrow:SetColorTexture(ARROW_COLOR[1], ARROW_COLOR[2], ARROW_COLOR[3], 0.9)
    end

    -- Bob by moving the frame ourselves every frame. Animation groups (BOUNCE,
    -- or two Translations in sequence) sometimes draw one frame without the
    -- offset where the movement turns around, so the arrow jumped up.
    -- A cosine wave from the top (t = 0) to the center and back is smooth
    -- with no turnaround to get wrong.
    local period = 2 * BOB_DURATION
    local t = 0
    marker:SetScript("OnShow", function() t = 0 end)
    marker:SetScript("OnUpdate", function(self, elapsed)
        t = (t + elapsed) % period
        local y = BOB_DISTANCE * (1 + math.cos(2 * math.pi * t / period)) / 2
        self:SetPoint("BOTTOM", button, "CENTER", 0, y - self.tipInset)
    end)

    markers[button] = marker
    return marker
end

local function showMarker(button)
    local marker = getMarker(button)
    -- Buttons differ in size between bars and can be resized in Edit Mode.
    local size = math.max(ARROW_MIN_SIZE, (button:GetWidth() or 0) * ARROW_SCALE)
    marker:SetSize(size, size)
    marker.tipInset = size * ARROW_TIP_INSET
    marker:Show()
end

local function updateMarkers()
    local show = ns.settings.marker
    ActionBarButtonEventsFrame:ForEachFrame(function(button)
        local outdated = show and Scanner.OutdatedSpellInSlot(button.action)
        if outdated then
            showMarker(button)
        elseif markers[button] then
            markers[button]:Hide()
        end
    end)
end

local function announceNew(list)
    if not ns.settings.announce then return end
    local labels = {}
    for _, id in ipairs(list) do
        if not announced[id] then
            announced[id] = true
            labels[#labels + 1] = Scanner.SpellLabel(id)
        end
    end
    if #labels > 0 then
        ns.Print("higher rank known for: " .. table.concat(labels, ", "))
    end
end

function Scanner:Run()
    pending = false
    -- Action info can be secret in combat; check again once it ends.
    if InCombatLockdown() then return end
    updateMarkers()
    announceNew(Scanner.OutdatedSpells())
end

-- Many events fire in bursts (page changes, learning spells). Buttons also
-- update their own action on these events, so scan a moment later.
function Scanner:Schedule()
    if pending then return end
    pending = true
    C_Timer.After(0.2, function() Scanner:Run() end)
end

for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE",
    "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
}) do
    ns.On(event, function() Scanner:Schedule() end)
end
