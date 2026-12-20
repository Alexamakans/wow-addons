-- The Enchanting skill needed to disenchant each bracket, and this character's skill.
-- Forever's game data has none (ItemDisenchantLoot.SkillRequired is 0 everywhere), so
-- these are the Classic values from Wowpedia's Disenchanting page (checked 2026-12-20; the
-- same as Warcraft Wiki's), unverified on Forever. Keyed by the bracket's lowest item level;
-- epics below 61 use the uncommon and rare values.
local _, ns = ...

ns.ENCHANTING = 333 -- skill line (SkillLine DB2, build 70938)

-- { lowest item level of the band, skill } from the highest band down.
local BANDS = {
    { 61, 225 }, { 56, 200 }, { 51, 175 }, { 46, 150 }, { 41, 125 },
    { 36, 100 }, { 31, 75 }, { 26, 50 }, { 21, 25 }, { 0, 1 },
}
local RARE = 3

-- The Enchanting skill a bracket (ns.DE_BRACKETS id) needs, or nil for an unknown one.
function ns.SkillFor(bracketID)
    local b = ns.DE_BRACKETS[bracketID]
    if not b then return nil end
    for _, band in ipairs(BANDS) do
        if b.minLevel >= band[1] then
            -- Rares need 25 even below item level 21.
            if b.quality == RARE and band[2] < 25 then return 25 end
            return band[2]
        end
    end
end

function ns.CanDisenchant(bracketID, rank)
    local need = ns.SkillFor(bracketID)
    return need ~= nil and rank ~= nil and rank >= need
end

-- This character's Enchanting rank, or nil without Enchanting (or before professions load).
function ns.EnchantingRank()
    if not (GetProfessions and GetProfessionInfo) then return nil end
    for _, index in pairs({ GetProfessions() }) do
        local _, _, rank, _, _, _, line = GetProfessionInfo(index)
        if line == ns.ENCHANTING then return rank end
    end
end
