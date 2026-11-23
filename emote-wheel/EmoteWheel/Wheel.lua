-- The wheel: opens centred on the cursor while the bound key is held, and does the
-- slice the cursor points at when the key is released. The centre cancels.
-- A quick tap (released in the centre) leaves it open: click a slice, right-click or
-- Esc to close. Each binding slot (EMOTEWHEEL_OPEN..OPEN4) opens its own wheel.
-- Say and yell only send from a key press or click: when the release is only noticed by
-- polling the key, the wheel stays open for a click instead.
-- Background, pointer and close button are the ping wheel's art. The game only has the
-- ring and highlight for 4 wedges, so those are drawn here for any count.
local _, ns = ...
local Wheel = {}
ns.Wheel = Wheel

local G = ns.Geometry
local TAP_SECONDS = 0.3
local RING_SEGMENTS = 72
local HIGHLIGHT_STEP = math.pi / 16 -- the highlight is built of quads this wide at most
local RING_COLOR = { 1, 1, 1, 0.25 }
local HIGHLIGHT_COLOR = { 1, 0.82, 0, 0.3 }

-- Texture:SetVertexOffset corners.
local UL, LL, UR, LR = UPPER_LEFT_VERTEX or 1, LOWER_LEFT_VERTEX or 2, UPPER_RIGHT_VERTEX or 3, LOWER_RIGHT_VERTEX or 4

local frame, catcher
local lines, quads, labels = {}, {}, {}
local slices, radii = {}, nil
local selected       -- wedge index under the cursor, nil in the centre
local openedAt, mode -- mode: "hold" while the key is down, "click" after a tap
local current        -- the slot whose wheel is open
local openKey        -- the key it was opened with, watched for the release
local needsClick     -- the release was polled on a say/yell: waiting for a click
local HINT = { SAY = "Click to say it", YELL = "Click to yell it" }

local function line(i)
    local l = lines[i]
    if not l then
        l = frame:CreateLine(nil, "ARTWORK")
        l:SetThickness(1.5)
        l:SetColorTexture(unpack(RING_COLOR))
        lines[i] = l
    end
    l:Show()
    return l
end

local function drawLine(i, x1, y1, x2, y2)
    local l = line(i)
    l:SetStartPoint("CENTER", frame, x1, y1)
    l:SetEndPoint("CENTER", frame, x2, y2)
end

-- A 1x1 texture at the centre, stretched by its corners into the quad
-- (outer a0, inner a0, outer a1, inner a1).
local function quad(i, a0, a1, inner, outer)
    local q = quads[i]
    if not q then
        q = frame:CreateTexture(nil, "BORDER")
        q:SetColorTexture(unpack(HIGHLIGHT_COLOR))
        q:SetSize(1, 1)
        q:SetPoint("CENTER")
        quads[i] = q
    end
    local function corner(vertex, cx, cy, a, r)
        local x, y = G.Point(a, r)
        q:SetVertexOffset(vertex, x - cx, y - cy)
    end
    corner(UL, -0.5, 0.5, a0, outer)
    corner(LL, -0.5, -0.5, a0, inner)
    corner(UR, 0.5, 0.5, a1, outer)
    corner(LR, 0.5, -0.5, a1, inner)
    q:Show()
end

local function label(i)
    local fs = labels[i]
    if not fs then
        fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        labels[i] = fs
    end
    fs:Show()
    return fs
end

local function hideFrom(list, first)
    for i = first, #list do list[i]:Hide() end
end

-- The selected slice's full line under the wheel, and the click hint in the centre.
local function drawText()
    local slice = selected and slices[selected]
    local full = slice and ns.Slices.FullText(slice)
    frame.Full:SetText(full or "")
    frame.Full:SetShown(full ~= nil)
    local hint = needsClick and slice and ns.Slices.NeedsKeyPress(slice) and HINT[slice.chat]
    frame.Hint:SetText(hint or "")
    frame.Hint:SetShown(hint ~= nil)
end

local function drawHighlight()
    local n = #slices
    for i, fs in ipairs(labels) do
        fs:SetFontObject(i == selected and "GameFontNormalLarge" or "GameFontHighlight")
    end
    frame.SelectClose:SetShown(selected == nil)
    drawText()
    if not selected then
        hideFrom(quads, 1)
        return
    end
    local step = 2 * math.pi / n
    local from = G.WedgeAngle(selected, n) - step / 2
    local parts = math.ceil(step / HIGHLIGHT_STEP)
    for p = 1, parts do
        quad(p, from + (p - 1) * step / parts, from + p * step / parts, radii.inner, radii.outer)
    end
    hideFrom(quads, parts + 1)
end

-- Rings, dividers and labels for the current slices.
local function layout()
    local n = #slices
    radii = G.Radii(n)
    local size = radii.outer * 2 + 20
    frame:SetSize(size, size)
    frame.Background:SetSize(size * 1.1, size * 1.1)
    frame.Full:SetWidth(size)

    local count = 0
    for _, r in ipairs({ radii.inner, radii.outer }) do
        for s = 1, RING_SEGMENTS do
            local x1, y1 = G.Point((s - 1) / RING_SEGMENTS * 2 * math.pi, r)
            local x2, y2 = G.Point(s / RING_SEGMENTS * 2 * math.pi, r)
            count = count + 1
            drawLine(count, x1, y1, x2, y2)
        end
    end
    if n > 1 then
        local step = 2 * math.pi / n
        for i = 1, n do
            local a = G.WedgeAngle(i, n) - step / 2
            local x1, y1 = G.Point(a, radii.inner)
            local x2, y2 = G.Point(a, radii.outer)
            count = count + 1
            drawLine(count, x1, y1, x2, y2)
        end
    end
    hideFrom(lines, count + 1)

    for i, slice in ipairs(slices) do
        local fs = label(i)
        fs:SetText(ns.Slices.Label(slice))
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", frame, "CENTER", G.Point(G.WedgeAngle(i, n), radii.label))
    end
    hideFrom(labels, n + 1)
end

-- The cursor relative to the wheel's centre, in the wheel's units.
local function cursorOffset()
    local x, y = GetCursorPosition()
    local scale = frame:GetEffectiveScale()
    local cx, cy = frame:GetCenter()
    return x / scale - cx, y / scale - cy
end

-- Whether the key the wheel was opened with is still held, nil if that can't be told.
-- Captured at open: Shift let go first must not make it look for a different key.
local function keyHeld()
    return ns.KeyGuard.KeyDown(openKey)
end

local function onKeyUp(fromPoll) end -- set below

local function update()
    -- The release can reach another binding (Shift let go first), so watch the key too.
    if mode == "hold" and GetTime() - openedAt > 0.05 and keyHeld() == false then
        onKeyUp(true)
    end
    if not frame:IsShown() then return end
    local dx, dy = cursorOffset()
    local now = G.WedgeAt(dx, dy, #slices, radii.inner)
    if dx * dx + dy * dy > radii.inner * radii.inner then
        frame.Pointer:SetRotation(math.atan2(dy, dx))
        frame.Pointer:Show()
    else
        frame.Pointer:Hide()
    end
    if now ~= selected then
        selected = now
        drawHighlight()
    end
end

local function close()
    if frame then frame:Hide() end
end

local function confirm()
    local slice = selected and slices[selected]
    close()
    if slice then ns.Slices.Perform(slice) end
end

local function create()
    frame = CreateFrame("Frame", "EmoteWheelFrame", UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:Hide()
    table.insert(UISpecialFrames, "EmoteWheelFrame") -- Esc closes it

    frame.Background = frame:CreateTexture(nil, "BACKGROUND")
    frame.Background:SetAtlas("Radial_Wheel_BG")
    frame.Background:SetPoint("CENTER")

    frame.Pointer = frame:CreateTexture(nil, "OVERLAY", nil, 2)
    frame.Pointer:SetAtlas("Radial_Wheel_Select_Pointer", true)
    frame.Pointer:SetPoint("CENTER")

    frame.SelectClose = frame:CreateTexture(nil, "OVERLAY")
    frame.SelectClose:SetAtlas("Radial_Wheel_Select_Close", true)
    frame.SelectClose:SetPoint("CENTER")
    frame.Close = frame:CreateTexture(nil, "OVERLAY", nil, 1)
    frame.Close:SetAtlas("Radial_Wheel_Icon_Close", true)
    frame.Close:SetPoint("CENTER")

    frame.Hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.Hint:SetPoint("CENTER")
    frame.Hint:SetDrawLayer("OVERLAY", 7) -- above the Close icon
    frame.Hint:Hide()

    frame.Full = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.Full:SetPoint("TOP", frame, "BOTTOM", 0, -4)
    frame.Full:SetWordWrap(true)
    frame.Full:Hide()

    -- After a tap: takes clicks anywhere on screen until the wheel closes.
    catcher = CreateFrame("Button", nil, frame)
    catcher:SetFrameStrata("DIALOG")
    catcher:SetAllPoints(UIParent)
    catcher:RegisterForClicks("AnyDown")
    catcher:SetScript("OnClick", function(_, button)
        if button == "LeftButton" then confirm() else close() end
    end)

    frame:SetScript("OnUpdate", update)
    frame:SetScript("OnHide", function() mode, current, openKey, needsClick = nil, nil, nil, nil end)
end

function Wheel:IsShown()
    return frame ~= nil and frame:IsShown()
end

-- Opens wheel n (its binding slot) at the cursor.
function Wheel:Open(n)
    local wheel = ns.Data.Get(n)
    if not wheel then
        UIErrorsFrame:AddMessage("EmoteWheel: no wheel on this key. Add one in /emotewheel.", 1, 0.1, 0.1)
        return
    end
    if not frame then create() end
    slices = {}
    for i, slice in ipairs(wheel.slices) do
        if i > ns.MAX_EMOTES then break end
        slices[i] = slice
    end
    if #slices == 0 then
        UIErrorsFrame:AddMessage(("EmoteWheel: %s is empty. Add slices in /emotewheel."):format(wheel.name), 1, 0.1, 0.1)
        return
    end
    local clash, _, label = ns.KeyGuard.Conflict(n)
    if clash then
        UIErrorsFrame:AddMessage(("EmoteWheel: this key also does %s. Fix it in /emotewheel."):format(label), 1, 0.82, 0)
    end
    frame:SetScale(ns.settings.scale)
    layout()
    local x, y = GetCursorPosition()
    local scale = frame:GetEffectiveScale()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
    selected, needsClick = nil, nil
    drawHighlight()
    catcher:Hide()
    openedAt, mode = GetTime(), "hold"
    current, openKey = n, ns.KeyGuard.OpeningKey(n)
    frame:Show()
    update()
end

-- fromPoll: the release was noticed by update(), not a key press, so say and yell
-- can't be sent: wait for a click on them instead.
onKeyUp = function(fromPoll)
    -- The poll beat the key's own up to it: that up is a key press, so it can send.
    if not fromPoll and needsClick and mode == "click" then return confirm() end
    if mode ~= "hold" then return end
    if selected and fromPoll and ns.Slices.NeedsKeyPress(slices[selected]) then
        mode, needsClick = "click", true
        catcher:Show()
        drawText()
    elseif selected then
        confirm()
    elseif ns.settings.tapKeepsOpen and GetTime() - openedAt < TAP_SECONDS then
        mode = "click"
        catcher:Show()
    else
        close()
    end
end

-- The key bindings (Bindings.xml), n the slot: down opens, up does the slice under the
-- cursor. Another slot's key opens its wheel instead; a second down or another slot's up
-- is ignored.
function Wheel:OnKey(n, keystate)
    if keystate == "down" then
        if mode and n ~= current then
            close()
            self:Open(n)
        elseif mode == "click" then
            confirm() -- pressing the key again picks, as a click does
        elseif mode ~= "hold" then
            self:Open(n)
        end
    elseif n == current then
        onKeyUp(false)
    end
end

function EmoteWheel_OnKey(n, keystate)
    Wheel:OnKey(n, keystate)
end
