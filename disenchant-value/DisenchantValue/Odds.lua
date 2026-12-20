-- Classic disenchant odds. These are Classic 1.12 community estimates, not Forever data:
-- Wowpedia's Disenchanting tables (checked 2026-12-20), which agree with Forever for green
-- weapons of item level 21 to 30 (forever-bugs issue 351: Greater Magic Essence, never an
-- astral essence, which only armor gives).
-- ns.MAT[name] = itemID; ns.ODDS[class][quality][minLevel] = { { chance, itemID, min, max }, ... }
-- class 2 = weapon, 4 = armor; quality 2 green, 3 blue, 4 purple.
local _, ns = ...

-- One per line in exactly this form: the data generator parses it.
ns.MAT = {
    strangeDust = 10940, -- Strange Dust
    soulDust = 11083, -- Soul Dust
    visionDust = 11137, -- Vision Dust
    dreamDust = 11176, -- Dream Dust
    illusionDust = 16204, -- Illusion Dust
    lesserMagicEssence = 10938, -- Lesser Magic Essence
    greaterMagicEssence = 10939, -- Greater Magic Essence
    lesserAstralEssence = 10998, -- Lesser Astral Essence
    greaterAstralEssence = 11082, -- Greater Astral Essence
    lesserMysticEssence = 11134, -- Lesser Mystic Essence
    greaterMysticEssence = 11135, -- Greater Mystic Essence
    lesserNetherEssence = 11174, -- Lesser Nether Essence
    greaterNetherEssence = 11175, -- Greater Nether Essence
    lesserEternalEssence = 16202, -- Lesser Eternal Essence
    greaterEternalEssence = 16203, -- Greater Eternal Essence
    smallGlimmeringShard = 10978, -- Small Glimmering Shard
    largeGlimmeringShard = 11084, -- Large Glimmering Shard
    smallGlowingShard = 11138, -- Small Glowing Shard
    largeGlowingShard = 11139, -- Large Glowing Shard
    smallRadiantShard = 11177, -- Small Radiant Shard
    largeRadiantShard = 11178, -- Large Radiant Shard
    smallBrilliantShard = 14343, -- Small Brilliant Shard
    largeBrilliantShard = 14344, -- Large Brilliant Shard
    nexusCrystal = 20725, -- Nexus Crystal
}
local M = ns.MAT

-- Green armor, by minLevel: { min, dust, dustMin, dustMax, dustChance, essence, essMin, essMax,
-- essChance, shard, shardChance }. Weapons swap the dust and essence chances, except where
-- GREEN_WEAPON says otherwise.
local GREEN = {
    { 5,  M.strangeDust,   1, 2, 0.80, M.lesserMagicEssence,    1, 2, 0.20 },
    { 16, M.strangeDust,   2, 3, 0.75, M.greaterMagicEssence,   1, 2, 0.20, M.smallGlimmeringShard, 0.05 },
    { 21, M.strangeDust,   4, 6, 0.75, M.lesserAstralEssence,   1, 2, 0.15, M.smallGlimmeringShard, 0.10 },
    { 26, M.soulDust,      1, 2, 0.75, M.greaterAstralEssence,  1, 2, 0.20, M.largeGlimmeringShard, 0.05 },
    { 31, M.soulDust,      2, 5, 0.75, M.lesserMysticEssence,   1, 2, 0.20, M.smallGlowingShard,    0.05 },
    { 36, M.visionDust,    1, 2, 0.75, M.greaterMysticEssence,  1, 2, 0.20, M.largeGlowingShard,    0.05 },
    { 41, M.visionDust,    2, 5, 0.75, M.lesserNetherEssence,   1, 2, 0.20, M.smallRadiantShard,    0.05 },
    { 46, M.dreamDust,     1, 2, 0.75, M.greaterNetherEssence,  1, 2, 0.20, M.largeRadiantShard,    0.05 },
    { 51, M.dreamDust,     2, 5, 0.75, M.lesserEternalEssence,  1, 2, 0.20, M.smallBrilliantShard,  0.05 },
    { 56, M.illusionDust,  1, 2, 0.75, M.greaterEternalEssence, 1, 2, 0.20, M.largeBrilliantShard,   0.05 },
    { 61, M.illusionDust,  2, 5, 0.75, M.greaterEternalEssence, 2, 3, 0.20, M.largeBrilliantShard,   0.05 },
}

-- Green weapons where they differ from swapped armor, by minLevel: { essence, essMin, essMax }
-- replaces the essence (astral essences come only from armor), { dust, shard } chances
-- replace the swapped ones.
local GREEN_WEAPON = {
    [21] = { essence = { M.greaterMagicEssence, 1, 2 } },
    [26] = { essence = { M.greaterMagicEssence, 1, 2 } },
    [51] = { chances = { 0.22, 0.03 } },
    [56] = { chances = { 0.22, 0.03 } },
    [61] = { chances = { 0.22, 0.03 } },
}

-- Blue: one shard by minLevel (56 and 61 add a rare Nexus Crystal).
local BLUE = {
    { 5, M.smallGlimmeringShard }, { 16, M.smallGlimmeringShard }, { 21, M.smallGlimmeringShard },
    { 26, M.largeGlimmeringShard }, { 31, M.smallGlowingShard }, { 36, M.largeGlowingShard },
    { 41, M.smallRadiantShard }, { 46, M.largeRadiantShard }, { 51, M.smallBrilliantShard },
    { 56, M.largeBrilliantShard }, { 61, M.largeBrilliantShard },
}

-- Purple: { min, item, amountMin, amountMax }.
local PURPLE = {
    { 40, M.smallRadiantShard, 2, 4 }, { 46, M.largeRadiantShard, 2, 4 },
    { 51, M.smallBrilliantShard, 2, 4 }, { 56, M.nexusCrystal, 1, 1 }, { 61, M.nexusCrystal, 1, 2 },
}

local function greenRows(g, weapon)
    local dust, ess, shard = g[5], g[9], g[11]
    local essence = { g[6], g[7], g[8] }
    local w = weapon and GREEN_WEAPON[g[1]] or {}
    if weapon then dust, ess = ess, dust end
    if w.chances then dust, shard = w.chances[1], w.chances[2] end
    if w.essence then essence = w.essence end
    local rows = {
        { dust, g[2], g[3], g[4] },
        { ess, essence[1], essence[2], essence[3] },
    }
    if g[10] then rows[#rows + 1] = { shard, g[10], 1, 1 } end
    return rows
end

ns.ODDS = { [2] = { [2] = {}, [3] = {}, [4] = {} }, [4] = { [2] = {}, [3] = {}, [4] = {} } }
for class, weapon in pairs({ [2] = true, [4] = false }) do
    local odds = ns.ODDS[class]
    for _, g in ipairs(GREEN) do odds[2][g[1]] = greenRows(g, weapon) end
    for _, b in ipairs(BLUE) do
        local rows = { { 1, b[2], 1, 1 } }
        if b[1] >= 56 then
            rows = { { 0.995, b[2], 1, 1 }, { 0.005, M.nexusCrystal, 1, 1 } }
        end
        odds[3][b[1]] = rows
    end
    for _, p in ipairs(PURPLE) do odds[4][p[1]] = { { 1, p[2], p[3], p[4] } } end
end
