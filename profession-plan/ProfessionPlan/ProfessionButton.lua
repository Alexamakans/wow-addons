-- A button in the profession window, right of the chat-link button next to the rank
-- bar, that opens ProfessionPlan on the profession being shown. It looks like the link
-- button (Blizzard_ProfessionsCrafting.xml, LinkButton) and is shown when the rank bar
-- is (Forever hides both on a minimized page).
local _, ns = ...

local PROFESSIONS = "Blizzard_Professions"
local button

-- The open profession's skill line, as CraftPlanner reads it.
local function openProfession()
    local base = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    return base and (base.parentProfessionID or base.professionID)
end

-- Only professions ProfessionPlan plans (not Mining, Herbalism, Skinning, Fishing).
local function planned(skillLine)
    for _, p in ipairs(ns.PROFESSIONS) do
        if p.id == skillLine then return true end
    end
    return false
end

local function update()
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    if button and page then button:SetShown(page.RankBar:IsShown() and planned(openProfession())) end
end

local function install()
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    if button or not (page and page.LinkButton and page.RankBar) then return end
    button = CreateFrame("Button", nil, page)
    button:SetSize(23, 23)
    button:SetPoint("LEFT", page.LinkButton, "RIGHT", 2, 0)
    -- Like LinkButton: the frame in BACKGROUND, the icon above it (a button's normal
    -- texture is in ARTWORK and would cover an ARTWORK icon).
    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetAtlas("common-button-tertiary-square-normal")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(15, 15)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Icons\\INV_Scroll_03")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local function look(over, down)
        bg:SetAtlas(down and "common-button-tertiary-square-pressed"
            or over and "common-button-tertiary-square-hover" or "common-button-tertiary-square-normal")
        icon:SetPoint("CENTER", down and 1 or 0, down and -1 or 0)
    end
    button:SetScript("OnMouseDown", function(self) look(true, true) end)
    button:SetScript("OnMouseUp", function(self) look(self:IsMouseOver(), false) end)
    button:SetScript("OnClick", function() ns.Window:ToggleFor(openProfession()) end)
    button:SetScript("OnEnter", function(self)
        look(true, false)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetText("ProfessionPlan")
        GameTooltip:AddLine("Open the plan for this profession (/prof).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        look(false, false)
        GameTooltip:Hide()
    end)
    hooksecurefunc(page, "Refresh", update)
    update()
end

ns.OnLoaded(function()
    if C_AddOns.IsAddOnLoaded(PROFESSIONS) then install() end
end)

ns.On("ADDON_LOADED", function(name)
    if name == PROFESSIONS and ns.settings then install() end
end)
