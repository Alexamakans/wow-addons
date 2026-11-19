-- Padlocks on locked items in Blizzard's bags, Alt+click to lock or unlock, the tooltip
-- line, and the vendor click shield: while a merchant is open, an invisible button over
-- each locked slot swallows right-clicks (the sale) and lets left-clicks and the mouse-over
-- through to the item. Addons can't cancel a sale, only stop the click reaching the slot.
local _, ns = ...
local Bags = {}
ns.Bags = Bags

local LOCK_ICON = "Interface\\PetBattles\\PetBattle-LockIcon"
local LOCK_SIZE = 14
local TOOLTIP_LINE = "Locked: can't be sold"

local hookedFrames = {}  -- container frame -> true
local hookedButtons = {} -- item button -> true

local function itemIDAt(button)
    local bag, slot = button:GetBagID(), button:GetID()
    if not bag or not slot then return nil end
    return C_Container.GetContainerItemID(bag, slot)
end

-- Our own flag, so shields don't depend on the merchant frame having shown first.
local atMerchant = false
local function merchantOpen() return atMerchant end

-- The pass-through setters are restricted in combat; a vendor is never open in combat,
-- so the shield is only ever created (and shown) out of it.
local function makeShield(button)
    local shield = CreateFrame("Button", nil, button)
    shield:SetAllPoints(button)
    shield:SetFrameLevel(button:GetFrameLevel() + 5)
    shield:RegisterForClicks("RightButtonUp", "RightButtonDown")
    shield:SetScript("OnClick", function() end)
    shield:SetPassThroughButtons("LeftButton")
    shield:SetPropagateMouseMotion(true)
    shield:Hide()
    return shield
end

local function onModifiedClick(button, mouseButton)
    if mouseButton ~= "LeftButton" or not IsAltKeyDown() or CursorHasItem() then return end
    local itemID = itemIDAt(button)
    if itemID then ns.Locks:Toggle(itemID) end
end

local function decorate(button)
    if not hookedButtons[button] then
        hookedButtons[button] = true
        hooksecurefunc(button, "OnModifiedClick", onModifiedClick)
    end
    local locked = ns.settings and ns.settings.enabled and ns.Locks:IsLocked(itemIDAt(button)) or false
    if locked and not button.ItemLockIcon then
        local icon = button:CreateTexture(nil, "OVERLAY", nil, 7)
        icon:SetTexture(LOCK_ICON)
        icon:SetSize(LOCK_SIZE, LOCK_SIZE)
        icon:SetPoint("TOPRIGHT", button, "TOPRIGHT", 1, 1)
        button.ItemLockIcon = icon
    end
    if button.ItemLockIcon then button.ItemLockIcon:SetShown(locked) end

    local shielded = locked and merchantOpen()
    if shielded and not button.ItemLockShield and not InCombatLockdown() then
        button.ItemLockShield = makeShield(button)
    end
    -- Show/Hide on our own frame isn't restricted, so it follows the item even in combat.
    if button.ItemLockShield then button.ItemLockShield:SetShown(shielded) end
end

local function decorateFrame(frame)
    if not frame:IsShown() then return end
    for _, button in frame:EnumerateValidItems() do decorate(button) end
end

-- Hooks bag frames not seen before; the set changes when combined bags are switched.
local function hookFrames()
    if not ContainerFrameUtil_EnumerateContainerFrames then return end
    for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
        if not hookedFrames[frame] then
            hookedFrames[frame] = true
            hooksecurefunc(frame, "UpdateItems", decorateFrame)
        end
    end
end

-- Re-decorates every shown bag button.
function Bags:Refresh()
    hookFrames()
    if not ContainerFrameUtil_EnumerateContainerFrames then return end
    for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do decorateFrame(frame) end
end

local function refresh() Bags:Refresh() end

ns.OnLoaded(function()
    ns.Locks:OnChange(refresh)
    if EventRegistry then
        EventRegistry:RegisterCallback("ContainerFrame.OpenBag", refresh, Bags)
        EventRegistry:RegisterCallback("ContainerFrame.OpenAllBags", refresh, Bags)
    end
    if TooltipDataProcessor then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if not (ns.settings and ns.settings.enabled) then return end
            local _, itemID = ns.TooltipItemLink(tooltip, data)
            if itemID and ns.Locks:IsLocked(itemID) then tooltip:AddLine(TOOLTIP_LINE, 1, 0.3, 0.3) end
        end)
    end
end)

ns.On("MERCHANT_SHOW", function()
    atMerchant = true
    refresh()
end)
ns.On("MERCHANT_CLOSED", function()
    atMerchant = false
    -- Hide every shield, shown bag or not, so none outlives the vendor.
    for button in pairs(hookedButtons) do
        if button.ItemLockShield then button.ItemLockShield:Hide() end
    end
end)
ns.On("BAG_UPDATE_DELAYED", refresh)
ns.On("PLAYER_REGEN_ENABLED", refresh) -- creates shields skipped in combat
