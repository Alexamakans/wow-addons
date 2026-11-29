-- Every place in the frame loop we can reach that sets the cursor (Swap.Tick). The
-- game picks its own world cursor each frame; running at more points in the frame
-- leaves it fewer frames where its choice is the one drawn. Each hook is switchable
-- in the options (ns.DEFAULTS hook* keys) to compare them in game.
local _, ns = ...

local function tick(source) return function() ns.Swap.Tick(source) end end

ns.OnLoaded(function()
    -- 1. Our frame's OnUpdate: the UI's per-frame update.
    local updater = CreateFrame("Frame")
    updater:SetScript("OnUpdate", tick("hookOnUpdate"))

    -- 2. A zero-interval ticker: timers run in their own step of the frame.
    C_Timer.NewTicker(0, tick("hookTicker"))

    -- 3. Whenever the cursor changes (fires synchronously; Swap.Tick guards re-entry).
    ns.On("CURSOR_CHANGED", tick("hookCursorChanged"))

    -- 4. The moment the hovered unit changes.
    ns.On("UPDATE_MOUSEOVER_UNIT", tick("hookMouseover"))

    -- 5. A looping animation: animations update separately from OnUpdate scripts.
    local animHost = CreateFrame("Frame")
    animHost:Show()
    local group = animHost:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    local anim = group:CreateAnimation("Animation")
    anim:SetDuration(1)
    anim:SetScript("OnUpdate", tick("hookAnimation"))
    group:Play()

    -- 6. The hover tooltip, which updates after the game looked under the mouse.
    local tooltipTick = tick("hookTooltip")
    if GameTooltip and GameTooltip.HookScript then GameTooltip:HookScript("OnUpdate", tooltipTick) end
    if TooltipDataProcessor and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, tooltipTick)
    end
end)
