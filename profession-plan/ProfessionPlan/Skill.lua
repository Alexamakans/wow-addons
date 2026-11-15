-- Skill-up maths. Pure Lua. A recipe is orange from the skill it is learned at until it
-- turns yellow (y), green halfway from yellow to grey and grey at g.
local _, ns = ...

local Skill = {}
ns.Skill = Skill

-- The chance one craft at `skill` gives a point.
function Skill.Chance(recipe, skill, learn)
    if skill < (learn or 1) or skill >= recipe.g then return 0 end
    if skill < recipe.y then return 1 end
    return (recipe.g - skill) / (recipe.g - recipe.y)
end

function Skill.Color(recipe, skill)
    if skill >= recipe.g then return "grey" end
    if skill < recipe.y then return "orange" end
    if skill >= math.floor((recipe.y + recipe.g) / 2) then return "green" end
    return "yellow"
end

-- The skill needed to learn a recipe: what a trainer asked for, the recipe item's
-- requirement, else an estimate (second result true): trainer recipes are usually
-- orange for as long as they are yellow and green together, so yellow - (grey - yellow).
function Skill.LearnSkill(recipe, trainerReq)
    if trainerReq then return trainerReq, false end
    if recipe.l then return recipe.l, false end
    return math.max(1, recipe.y - (recipe.g - recipe.y)), true
end
