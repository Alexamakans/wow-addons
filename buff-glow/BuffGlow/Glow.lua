-- Makes action buttons glow (the proc glow) when the buff they cast is missing
-- or about to run out. Out of combat only.
--
-- A button's buff is the name of its spell (or its macro's spell, or its
-- item's use effect). Names, not spell IDs, so any rank counts, including one
-- someone else cast on you. There's no API that says a spell is a buff, so
-- BuffGlow learns it: once a buff with a button's name has been on you, lasting
-- at least ns.MIN_BUFF_DURATION, that button is watched. Permanent auras
-- (stances, aspects) and short ones (Evasion) are never learned.
--
-- The blacklist: hover a button and press Ctrl+Alt+Shift (a click would also
-- cast it, and addons can't stop that), /bfg ignore <name>, or the list window
-- (/bfg list), which also has an allow-list mode (ns.Filter in Common.lua).
--
-- The glow is BuffGlow's own frame from Blizzard's proc-glow template, so the
-- game's own proc alerts on the same button are left alone.
local _, ns = ...
local Glow = {}
ns.Glow = Glow

local glows = {}   -- button -> glow frame
local hooked = {}  -- button -> true
local hovered      -- the action button under the mouse, if any

-- The buff name a button's action would put on you, or nil.
function Glow.ActionBuffName(action)
    if not action or not HasAction(action) then return nil end
    local kind, id = GetActionInfo(action)
    local spellID
    if kind == "spell" then
        spellID = id
    elseif kind == "macro" then
        spellID = GetMacroSpell(id)
    elseif kind == "item" then
        local name = C_Item.GetItemSpell(id)
        if ns.IsSecret(name) then return nil end
        return name
    end
    if not spellID or ns.IsSecret(spellID) then return nil end
    local name = C_Spell.GetSpellName(spellID)
    if ns.IsSecret(name) then return nil end
    return name
end

-- Your buffs by name: { [name] = { duration, expires } }. nil while the game
-- hides them. Asking for a hidden aura is an error, not a secret value, so ask
-- C_Secrets first: auras can be hidden out of combat too.
function Glow.PlayerBuffs()
    local secrets = C_Secrets
    if secrets and secrets.ShouldAurasBeSecret and secrets.ShouldAurasBeSecret() then return nil end
    local buffs = {}
    for i = 1, 255 do
        if secrets and secrets.ShouldUnitAuraIndexBeSecret
            and secrets.ShouldUnitAuraIndexBeSecret("player", i, "HELPFUL") then
            return nil
        end
        local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
        if not aura then break end
        if ns.IsSecret(aura.name) or ns.IsSecret(aura.duration) or ns.IsSecret(aura.expirationTime) then
            return nil
        end
        local known = buffs[aura.name]
        -- Two of the same name (from different casters): keep the longer-lasting one.
        if not known or (known.expires ~= 0 and (aura.expirationTime == 0 or aura.expirationTime > known.expires)) then
            buffs[aura.name] = { duration = aura.duration, expires = aura.expirationTime }
        end
    end
    return buffs
end

-- Whether a watched buff needs recasting: missing, or `threshold` seconds or
-- less left.
function Glow.NeedsRecast(buff, now, threshold)
    if not buff then return true end
    if buff.expires == 0 then return false end -- doesn't expire
    return buff.expires - now <= threshold
end

function Glow.Buttons()
    local list = {}
    local frames = ActionBarButtonEventsFrame and ActionBarButtonEventsFrame.frames
    if frames then
        for _, button in pairs(frames) do list[#list + 1] = button end
    end
    return list
end

local function showGlow(button)
    local glow = glows[button]
    if not glow then
        glow = CreateFrame("Frame", nil, button, "ActionButtonSpellAlertTemplate")
        local w, h = button:GetSize()
        glow:SetSize(w * 1.4, h * 1.4)
        glow:SetPoint("CENTER")
        glows[button] = glow
    end
    if glow:IsShown() then return end
    glow.animationPlaying = true
    glow:Show()
    glow.ProcStartAnim:Play()
end

local function hideGlow(button)
    local glow = glows[button]
    if not glow or not glow:IsShown() then return end
    glow.animationPlaying = false
    glow.ProcStartAnim:Stop()
    glow.ProcLoop:Stop()
    glow:Hide()
end

local function hideAll()
    for button in pairs(glows) do hideGlow(button) end
end

local function ignore(name)
    ns.filter:SetAllowed(name, false)
    ns.Print(("won't glow for %s any more (/bfg list to undo)."):format(name))
end

local function onModifier()
    if not hovered or not (IsControlKeyDown() and IsAltKeyDown() and IsShiftKeyDown()) then return end
    local name = Glow.ActionBuffName(hovered.action)
    if name and ns.data.learned[name] and ns.filter:Allows(name) then ignore(name) end
end

local function hook(button)
    if hooked[button] then return end
    hooked[button] = true
    button:HookScript("OnEnter", function(self)
        hovered = self
        local name = ns.data and Glow.ActionBuffName(self.action)
        if name and ns.data.learned[name] and ns.filter:Allows(name) and GameTooltip:IsOwned(self) then
            GameTooltip:AddLine("Ctrl+Alt+Shift: stop the buff glow for " .. name, 0.5, 0.5, 0.5)
            GameTooltip:Show()
        end
    end)
    button:HookScript("OnLeave", function(self)
        if hovered == self then hovered = nil end
    end)
end

-- Learns buffs your buttons put on you, then glows the buttons whose buff
-- needs recasting.
function Glow.Update()
    if not ns.settings then return end
    local buttons = Glow.Buttons()
    for _, button in ipairs(buttons) do hook(button) end

    -- UnitAffectingCombat too: during PLAYER_REGEN_DISABLED, InCombatLockdown is still false.
    if not ns.settings.enabled or InCombatLockdown() or UnitAffectingCombat("player")
        or UnitIsDeadOrGhost("player") then
        hideAll()
        return
    end
    local buffs = Glow.PlayerBuffs()
    if not buffs then
        hideAll()
        return
    end

    local now, threshold = GetTime(), ns.settings.expiringSeconds
    local learned, filter = ns.data.learned, ns.filter
    for _, button in ipairs(buttons) do
        local name = button:IsVisible() and Glow.ActionBuffName(button.action)
        local buff = name and buffs[name]
        if buff and buff.expires ~= 0 and buff.duration >= ns.MIN_BUFF_DURATION then
            learned[name] = true
        end
        if name and learned[name] and filter:Allows(name) and Glow.NeedsRecast(buff, now, threshold) then
            showGlow(button)
        else
            hideGlow(button)
        end
    end
end

ns.On("PLAYER_LOGIN", function()
    Glow.Update()
    -- Buffs run down without events; a cheap check every second catches
    -- them crossing the threshold.
    C_Timer.NewTicker(1, Glow.Update)
end)
ns.On("UNIT_AURA", function(unit) if unit == "player" then Glow.Update() end end)
for _, event in ipairs({ "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "PLAYER_DEAD",
    "PLAYER_ALIVE", "PLAYER_UNGHOST", "SPELLS_CHANGED" }) do
    ns.On(event, Glow.Update)
end
ns.On("MODIFIER_STATE_CHANGED", onModifier)
