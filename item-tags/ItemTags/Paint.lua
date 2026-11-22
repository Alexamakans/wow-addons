-- Paint mode: pick a tag from the tag button beside the bag sort button, then click items.
-- While painting, an invisible button covers each bag slot and catches the click, so the
-- item isn't picked up, used or sold; mouse motion passes through, so tooltips still show.
-- Ends on "Not tagging", closing the bags, entering combat, or deleting the brush's tag.
local _, ns = ...
local Paint = {}
ns.Paint = Paint

local brush        -- tag ID, ns.Tags.REMOVE, or nil when not painting
local dropdown     -- the tag button (a DropdownButton), made once a backpack frame is shown
local edge         -- the bag frame's edge while painting
local hookedHide = {}

local function brushColor()
    if brush == ns.Tags.REMOVE then return 1, 1, 1 end
    local tag = ns.Tags:Get(brush)
    local r, g, b = ns.ParseColor(tag and tag.color or "")
    return r or 1, g or 1, b or 1
end

local function updateCover(button)
    local cover = button.ItemTagsCover
    if brush and not cover and not InCombatLockdown() then
        cover = CreateFrame("Button", nil, button)
        cover:SetAllPoints(button)
        cover:SetFrameLevel(button:GetFrameLevel() + 10) -- above ItemLock's shield
        cover:RegisterForClicks("AnyUp")
        cover:SetPropagateMouseMotion(true)
        cover:SetScript("OnClick", function(self)
            if brush then ns.Tags:Paint(ns.BagSlots.ItemID(self:GetParent()), brush) end
        end)
        button.ItemTagsCover = cover
    end
    if cover then cover:SetShown(brush ~= nil) end
end

local updateEdge -- defined with the tag button below

function Paint:Brush()
    return brush
end

function Paint:Stop()
    brush = nil
    ns.BagSlots.Each(updateCover)
    updateEdge()
    if dropdown then dropdown:GenerateMenu() end
end

-- Starts painting with a tag ID or ns.Tags.REMOVE. Not in combat: covers can't be made then.
function Paint:Start(newBrush)
    if InCombatLockdown() then return end
    brush = newBrush
    ns.BagSlots.Refresh()
    updateEdge()
    if dropdown then dropdown:GenerateMenu() end
end

local function colored(tag)
    return "|c" .. tag.color .. tag.name .. "|r"
end

local function setupMenu(_, root)
    root:CreateButton("Not tagging", function() Paint:Stop() end)
    for _, tag in ipairs(ns.Tags:List()) do
        root:CreateRadio(colored(tag), function(id) return brush == id end, function(id) Paint:Start(id) end, tag.id)
    end
    root:CreateRadio("Remove tag", function(id) return brush == id end, function(id) Paint:Start(id) end,
        ns.Tags.REMOVE)
    root:CreateDivider()
    root:CreateButton("Configure tags…", function() if ns.Config then ns.Config:Open() end end)
end

local BUTTON_SIZE = 24
local ICON = "Interface\\Icons\\INV_Misc_Note_01"

local function showTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("ItemTags")
    if brush == ns.Tags.REMOVE then
        GameTooltip:AddLine("Removing tags: click items.", 1, 1, 1)
    elseif brush then
        local tag = ns.Tags:Get(brush)
        GameTooltip:AddLine("Tagging " .. (tag and colored(tag) or "") .. ": click items.", 1, 1, 1)
    else
        GameTooltip:AddLine("Click to pick a tag, then click items to tag them.", 1, 1, 1, true)
    end
    GameTooltip:Show()
end

-- The tag button: a small icon that opens the tag menu, with a strip in the brush's colour.
local function makeButton(parent)
    local b = CreateFrame("DropdownButton", nil, parent)
    b:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.Strip = b:CreateTexture(nil, "OVERLAY")
    b.Strip:SetPoint("BOTTOMLEFT")
    b.Strip:SetPoint("BOTTOMRIGHT")
    b.Strip:SetHeight(4)
    b.Strip:Hide()
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetupMenu(setupMenu)
    b:HookScript("OnEnter", showTooltip)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

function updateEdge()
    if edge then
        if brush then edge:SetBackdropBorderColor(brushColor()) end
        edge:SetShown(brush ~= nil)
    end
    if dropdown then
        if brush then dropdown.Strip:SetColorTexture(brushColor()) end
        dropdown.Strip:SetShown(brush ~= nil)
    end
end

-- Puts the tag button (and the paint edge) on the backpack's frame, the combined bag or
-- the separate backpack, left of Blizzard's sort button; the search box is narrowed to
-- make room (Blizzard sets its width each time it lays the bag out, see shrinkSearch).
local function placeDropdown()
    if not ContainerFrameUtil_GetShownFrameForID then return end
    local bagFrame = ContainerFrameUtil_GetShownFrameForID(0)
    if not bagFrame then return end
    if not dropdown then
        dropdown = makeButton(bagFrame)
        edge = ns.PlateKit.Border(bagFrame, 2)
        edge:Hide()
    end
    if dropdown:GetParent() ~= bagFrame then
        dropdown:SetParent(bagFrame)
        edge:SetParent(bagFrame)
        edge:ClearAllPoints()
        edge:SetPoint("TOPLEFT", -2, 2)
        edge:SetPoint("BOTTOMRIGHT", 2, -2)
    end
    edge:SetFrameLevel(bagFrame:GetFrameLevel() + 5)
    dropdown:SetFrameLevel(bagFrame:GetFrameLevel() + 6)
    dropdown:ClearAllPoints()
    if BagItemAutoSortButton and BagItemAutoSortButton:IsShown() and BagItemAutoSortButton:GetParent() == bagFrame then
        dropdown:SetPoint("RIGHT", BagItemAutoSortButton, "LEFT", -2, 0)
    else
        dropdown:SetPoint("TOPRIGHT", bagFrame, "TOPRIGHT", -12, -35)
    end
    dropdown:Show()
    updateEdge()
    if not hookedHide[bagFrame] then
        hookedHide[bagFrame] = true
        bagFrame:HookScript("OnHide", function() if brush then Paint:Stop() end end)
    end
end

-- After Blizzard lays out the search box on the backpack's frame, narrow it so the tag
-- button fits between it and the sort button.
local function shrinkSearch(frame)
    if not (BagItemSearchBox and BagItemSearchBox.anchorBag == frame) then return end
    BagItemSearchBox:SetWidth(BagItemSearchBox:GetWidth() - (BUTTON_SIZE + 4))
    placeDropdown()
end

ns.OnLoaded(function()
    ns.BagSlots.OnUpdate(updateCover)
    if EventRegistry then
        EventRegistry:RegisterCallback("ContainerFrame.OpenBag", placeDropdown, Paint)
        EventRegistry:RegisterCallback("ContainerFrame.OpenAllBags", placeDropdown, Paint)
    end
    if ContainerFrameUtil_EnumerateContainerFrames then
        for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
            if type(frame) ~= "table" then break end -- the offline stub client
            frame:HookScript("OnShow", placeDropdown)
            if frame.UpdateSearchBox then hooksecurefunc(frame, "UpdateSearchBox", shrinkSearch) end
        end
    end
    ns.Tags:OnChange(function()
        if brush and brush ~= ns.Tags.REMOVE and not ns.Tags:Get(brush) then Paint:Stop() end
        updateEdge()
        if dropdown then dropdown:GenerateMenu() end
    end)
end)

ns.On("BAG_UPDATE_DELAYED", placeDropdown)
ns.On("PLAYER_REGEN_DISABLED", function() if brush then Paint:Stop() end end)
