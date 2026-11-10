-- Pane: the scrolling reagent area of the profession schematic form. A ScrollFrame of our own,
-- from just under the "Reagents:" label down to just above the totals line. While CraftPlanner
-- draws, it holds Blizzard's basic reagent slots and the optional and finishing containers
-- (reparented into its scroll child) and our own rows. Release puts every one of them back.
local _, ns = ...

local Pane = {}
ns.Pane = Pane

local TOP_X, TOP_Y = 1, -20 -- where Blizzard puts the first slot inside form.Reagents
local BOTTOM_GAP = 4 -- kept clear above the frame under the pane (the totals line)
local STEP = 40 -- px per mouse wheel notch
local OPTIONAL_GAP = 20 -- OptionalReagents sits 20 px under Reagents in Blizzard's XML
local FINISHING_X = 186 -- FinishingReagents beside OptionalReagents, as Blizzard's Init puts it

local panes = {}
local PaneMixin = {}

-- The form's pane, created on first use and hidden until Begin.
function Pane.Get(form)
    if panes[form] then return panes[form] end
    local pane = Mixin(CreateFrame("ScrollFrame", nil, form), PaneMixin)
    pane.form = form
    pane.parents = {} -- adopted frame -> its parent before the first adoption
    pane.adopted = {} -- frames in the scroll child now, put back by Release
    pane.child = CreateFrame("Frame", nil, pane)
    pane.child:SetSize(1, 1)
    pane:SetScrollChild(pane.child)
    -- Thin bar in the strip kept clear at the form's right edge, shown only when needed.
    pane.bar = CreateFrame("EventFrame", nil, pane, "MinimalScrollBar")
    pane.bar:SetPoint("TOPLEFT", pane, "TOPRIGHT", 0, 0)
    pane.bar:SetPoint("BOTTOMLEFT", pane, "BOTTOMRIGHT", 0, 0)
    pane.bar:Hide()
    ScrollUtil.InitScrollFrameWithScrollBar(pane, pane.bar) -- also scrolls with the mouse wheel
    pane:SetPanExtent(STEP)
    pane:EnableMouseWheel(true)
    pane:HookScript("OnScrollRangeChanged", function(self, _, range)
        self.bar:SetShown((range or 0) > 0.5)
    end)
    pane:Hide()
    panes[form] = pane
    return pane
end

-- Shown and placed for `recipeID`: TOPLEFT where the first slot goes, `width` wide, its bottom
-- BOTTOM_GAP above `below`, whose left edge must line up with the pane's. Back to the top for
-- another recipe; the same recipe keeps its scroll position.
function PaneMixin:Begin(recipeID, width, below)
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", self.form.Reagents, "TOPLEFT", TOP_X, TOP_Y)
    self:SetPoint("BOTTOMLEFT", below, "TOPLEFT", 0, BOTTOM_GAP)
    self:SetWidth(width)
    self.child:SetWidth(width)
    if recipeID ~= self.recipeID then
        self.recipeID = recipeID
        self:SetVerticalScroll(0)
    end
    self:Show()
end

-- A Blizzard frame into the scroll child. Its parent from before the first adoption is kept
-- for Release.
function PaneMixin:Adopt(frame)
    if self.parents[frame] == nil then self.parents[frame] = frame:GetParent() end
    self.adopted[frame] = true
    if frame:GetParent() ~= self.child then frame:SetParent(self.child) end
end

-- The content is `height` px tall: the scroll offset is kept within it and the bar shows only
-- when the content is taller than the pane.
function PaneMixin:Finish(height)
    height = math.max(1, math.ceil(height))
    self.child:SetHeight(height)
    local range = math.max(0, height - (self:GetHeight() or 0))
    if self:GetVerticalScroll() > range then self:SetVerticalScroll(range) end
    self.bar:SetShown(range > 0.5)
end

-- Every adopted frame back on its own parent, the containers on Blizzard's anchors, the pane hidden.
function PaneMixin:Release()
    local form = self.form
    local opt, fin = form.OptionalReagents, form.FinishingReagents
    local hadOpt, hadFin = opt and self.adopted[opt], fin and self.adopted[fin]
    for frame in pairs(self.adopted) do
        -- A slot Blizzard has since re-parented (Init, its slot pool) is Blizzard's again.
        if frame:GetParent() == self.child then frame:SetParent(self.parents[frame]) end
    end
    wipe(self.adopted)
    if hadOpt then
        opt:ClearAllPoints()
        opt:SetPoint("TOPLEFT", form.Reagents, "BOTTOMLEFT", 0, -OPTIONAL_GAP)
    end
    if hadFin then
        fin:ClearAllPoints()
        if opt and opt:IsShown() then
            fin:SetPoint("TOPLEFT", opt, "TOPLEFT", FINISHING_X, 0)
        else
            fin:SetPoint("TOPLEFT", form.Reagents, "BOTTOMLEFT", 0, -OPTIONAL_GAP)
        end
    end
    self:Hide()
end
