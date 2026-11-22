-- Paint mode: pick a tag in the dropdown above the bags, then click items to tag them.
-- While painting, an invisible button covers each bag slot and catches the click, so the
-- item isn't picked up, used or sold; mouse motion passes through, so tooltips still show.
-- Ends on "Not tagging", closing the bags, entering combat, or deleting the brush's tag.
local _, ns = ...
local Paint = {}
ns.Paint = Paint

local brush        -- tag ID, ns.Tags.REMOVE, or nil when not painting
local dropdown     -- the tag dropdown, made once a backpack frame is shown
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

local function updateEdge()
    if edge then
        if brush then edge:SetBackdropBorderColor(brushColor()) end
        edge:SetShown(brush ~= nil)
    end
end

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

-- Puts the dropdown (and the paint edge) on the backpack's frame: the combined bag or the
-- separate backpack, whichever is shown.
local function placeDropdown()
    if not ContainerFrameUtil_GetShownFrameForID then return end
    local bagFrame = ContainerFrameUtil_GetShownFrameForID(0)
    if not bagFrame then return end
    if not dropdown then
        dropdown = CreateFrame("DropdownButton", nil, bagFrame, "WowStyle1DropdownTemplate")
        dropdown:SetWidth(160)
        dropdown:SetDefaultText("Tag items")
        dropdown:SetupMenu(setupMenu)
        edge = ns.PlateKit.Border(bagFrame, 2)
        edge:Hide()
    end
    if dropdown:GetParent() ~= bagFrame then
        dropdown:SetParent(bagFrame)
        edge:SetParent(bagFrame)
        edge:ClearAllPoints()
        edge:SetPoint("TOPLEFT", -2, 2)
        edge:SetPoint("BOTTOMRIGHT", 2, -2)
        edge:SetFrameLevel(bagFrame:GetFrameLevel() + 5)
    end
    dropdown:ClearAllPoints()
    dropdown:SetPoint("BOTTOMLEFT", bagFrame, "TOPLEFT", 50, 2)
    dropdown:Show()
    updateEdge()
    if not hookedHide[bagFrame] then
        hookedHide[bagFrame] = true
        bagFrame:HookScript("OnHide", function() if brush then Paint:Stop() end end)
    end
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
