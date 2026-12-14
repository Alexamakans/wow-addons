-- The /pvplog window. Left: your PvP encounters, newest first. Right: the selected
-- encounter's participants and its raw events as readable lines. It only reads the log.
local _, ns = ...
local Window = {}
ns.Window = Window

local WIDTH, HEIGHT = 820, 500
local LEFT_WIDTH = 290
local LEFT_ROW, RIGHT_ROW = 34, 16

local frame, leftBox, rightBox
local selected -- the enc table chosen on the left
local shown    -- the enc the right pane last drew

local SIDE_COLOR = { self = "ffffff", enemy = "ff4040", ally = "40ff40", bystander = "999999" }

local function classColored(text, class)
    local c = type(class) == "string" and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, text) end
    return text
end

-- Seconds as m:ss; entries carried over from before the encounter are negative.
function Window.Clock(t)
    if type(t) ~= "number" then return "?:??" end
    local sign = t < 0 and "-" or ""
    t = math.floor(math.abs(t))
    return ("%s%d:%02d"):format(sign, math.floor(t / 60), t % 60)
end

local function participantName(enc, guid)
    local p = type(guid) == "string" and enc.participants[guid]
    if not p then return nil end
    return classColored(tostring(p.name or "?"), p.class)
end

local function summaryCounts(enc)
    local k, d, a = 0, 0, 0
    for _, r in pairs(enc.summary or {}) do
        k, d, a = k + (r.kills or 0), d + (r.deaths or 0), a + (r.assists or 0)
    end
    return k, d, a
end

local function enemyNames(enc)
    local names = {}
    for _, p in pairs(enc.participants) do
        if p.side == "enemy" then names[#names + 1] = tostring(p.name or "?") end
    end
    table.sort(names)
    if #names == 0 then return "no enemies" end
    if #names == 1 then return names[1] end
    return ("%s +%d"):format(names[1], #names - 1)
end

local function sortedKeys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)
    return keys
end

local value

-- A death recap line: "source (spell, amount)"; unknown parts are left out.
local function recapLine(enc, r)
    if r.secret then return "(secret)" end
    local source = participantName(enc, r.sourceGUID) or (r.sourceName ~= nil and tostring(r.sourceName)) or "unknown"
    local what = {}
    if r.spellName ~= nil then what[#what + 1] = tostring(r.spellName)
    elseif r.spellId ~= nil then what[#what + 1] = "spell " .. tostring(r.spellId) end
    if r.amount ~= nil then what[#what + 1] = tostring(r.amount) end
    return #what > 0 and ("%s (%s)"):format(source, table.concat(what, ", ")) or source
end

-- An aura by name, else its spell id.
local function auraText(enc, a)
    local what = a.name ~= nil and tostring(a.name) or (a.spell ~= nil and "spell " .. tostring(a.spell)) or "?"
    local from = participantName(enc, a.source)
    return from and (what .. " from " .. from) or what
end

local function tableText(enc, v)
    if v[1] ~= nil or next(v) == nil then
        local out = {}
        for i, item in ipairs(v) do out[i] = value(enc, item) end
        return table.concat(out, ", ")
    end
    local out = {}
    for _, k in ipairs(sortedKeys(v)) do out[#out + 1] = ("%s=%s"):format(tostring(k), value(enc, v[k])) end
    return "{" .. table.concat(out, " ") .. "}"
end

function value(enc, v)
    if type(v) == "table" then return tableText(enc, v) end
    return participantName(enc, v) or tostring(v)
end

-- The readable payload of one log entry (everything but t and e).
function Window.Payload(enc, entry)
    local parts = {}
    for _, k in ipairs(sortedKeys(entry)) do
        if k ~= "t" and k ~= "e" then
            local v, text = entry[k], nil
            if type(v) == "table" and k == "recap" then
                local lines = {}
                for i, r in ipairs(v) do lines[i] = type(r) == "table" and recapLine(enc, r) or tostring(r) end
                text = table.concat(lines, "; ")
            elseif type(v) == "table" and k == "added" then
                local lines = {}
                for i, a in ipairs(v) do lines[i] = type(a) == "table" and auraText(enc, a) or tostring(a) end
                text = table.concat(lines, ", ")
            end
            parts[#parts + 1] = ("%s=%s"):format(tostring(k), text or value(enc, v))
        end
    end
    return table.concat(parts, " ")
end

local function eventText(enc, entry, carried)
    local line = ("|cff999999%s|r %s %s"):format(Window.Clock(entry.t), tostring(entry.e), Window.Payload(enc, entry))
    return carried and ("|cff777777(before) |r" .. line) or line
end

local function participantText(enc, guid, p)
    local r = enc.summary and enc.summary[guid]
    local score = r and ("  %d/%d/%d"):format(r.kills or 0, r.deaths or 0, r.assists or 0) or ""
    return ("%s  |cff%s%s|r%s"):format(classColored(tostring(p.name or "?"), p.class),
        SIDE_COLOR[p.side] or "999999", tostring(p.side or "unknown"), score)
end

local function rightRows(enc)
    local rows = { { text = "|cffffd100Participants|r" } }
    local guids = {}
    for g in pairs(enc.participants) do guids[#guids + 1] = g end
    table.sort(guids, function(a, b)
        local pa, pb = enc.participants[a], enc.participants[b]
        if pa.side ~= pb.side then return tostring(pa.side) < tostring(pb.side) end
        return tostring(pa.name) < tostring(pb.name)
    end)
    for _, g in ipairs(guids) do rows[#rows + 1] = { text = participantText(enc, g, enc.participants[g]) } end
    rows[#rows + 1] = { text = " " }
    rows[#rows + 1] = { text = "|cffffd100Events|r" }
    for _, entry in ipairs(enc.carry or {}) do rows[#rows + 1] = { text = eventText(enc, entry, true) } end
    for _, entry in ipairs(enc.events or {}) do rows[#rows + 1] = { text = eventText(enc, entry) } end
    return rows
end

local function buildLeftRow(row)
    row.Title = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Title:SetPoint("TOPLEFT", 6, -3)
    row.Title:SetPoint("RIGHT", -6, 0)
    row.Title:SetJustifyH("LEFT")
    row.Title:SetWordWrap(false)
    row.Sub = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Sub:SetPoint("BOTTOMLEFT", 6, 3)
    row.Sub:SetPoint("RIGHT", -6, 0)
    row.Sub:SetJustifyH("LEFT")
    row.Sub:SetWordWrap(false)
    row.Selected = row:CreateTexture(nil, "BACKGROUND")
    row.Selected:SetAllPoints()
    row.Selected:SetColorTexture(0.3, 0.5, 1, 0.25)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)
    row:SetScript("OnClick", function(self)
        selected = self.enc
        Window:Refresh()
    end)
end

local function initLeftRow(row, enc)
    if not row.Title then buildLeftRow(row) end
    row.enc = enc
    row.Selected:SetShown(enc == selected)
    local k, d, a = summaryCounts(enc)
    row.Title:SetText(("%s · %s"):format(date("%Y-%m-%d %H:%M", enc.start or 0), tostring(enc.zone or "?")))
    row.Sub:SetText(("%s · K/D/A %d/%d/%d"):format(enemyNames(enc), k, d, a))
end

local function initRightRow(row, data)
    if not row.Text then
        row.Text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.Text:SetPoint("LEFT", 4, 0)
        row.Text:SetPoint("RIGHT", -4, 0)
        row.Text:SetJustifyH("LEFT")
        row.Text:SetWordWrap(false)
    end
    row.Text:SetText(data.text)
    row.data = data
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.data.text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function savePosition()
    local point, _, _, x, y = frame:GetPoint()
    ns.settings.windowPoint, ns.settings.windowX, ns.settings.windowY = point, x, y
end

local function scrollBoxIn(parent, left, right, extent, initializer, template)
    local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
    box:SetPoint("TOPLEFT", left[1], left[2])
    box:SetPoint("BOTTOMRIGHT", right[1], right[2])
    local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(extent)
    view:SetElementInitializer(template, initializer)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
    return box
end

local function create()
    frame = CreateFrame("Frame", "PvPLogFrame", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(frame)
    ButtonFrameTemplate_HideButtonBar(frame)
    frame:SetTitle("PvPLog")
    frame:SetSize(WIDTH, HEIGHT)
    local s = ns.settings
    frame:SetPoint(s.windowPoint, UIParent, s.windowPoint, s.windowX, s.windowY)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -28)
    frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 6)

    leftBox = scrollBoxIn(frame.Inset, { 4, -4 }, { -(WIDTH - LEFT_WIDTH - 6), 4 }, LEFT_ROW, initLeftRow, "Button")
    rightBox = scrollBoxIn(frame.Inset, { LEFT_WIDTH + 12, -4 }, { -22, 4 }, RIGHT_ROW, initRightRow, "Frame")

    frame.Empty = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetText("No PvP encounters recorded yet.")

    -- Scripts last: they use everything above.
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition()
    end)
    frame:SetScript("OnShow", function() Window:Refresh() end)
    frame:Hide()
    table.insert(UISpecialFrames, "PvPLogFrame") -- Esc closes it
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    local encs, list = ns.db.encounters, {}
    -- This ruleset and faction's fights (and old ones whose group can't be told).
    local group = ns.Group()
    for i = #encs, 1, -1 do
        local enc = encs[i]
        local g = not enc.open and ns.Summary.GroupOf(enc)
        if g and (not group or g == group or g == "?") then list[#list + 1] = enc end
    end
    local found
    for _, enc in ipairs(list) do if enc == selected then found = true end end
    if not found then selected = list[1] end
    leftBox:SetDataProvider(CreateDataProvider(list), ScrollBoxConstants.RetainScrollPosition)
    local changed = shown ~= selected
    shown = selected
    rightBox:SetDataProvider(CreateDataProvider(selected and rightRows(selected) or {}),
        changed and ScrollBoxConstants.DiscardScrollPosition or ScrollBoxConstants.RetainScrollPosition)
    frame.Empty:SetShown(#list == 0)
end

function Window:Toggle()
    if not frame then create() end
    frame:SetShown(not frame:IsShown())
end

-- Keep an open window current when an encounter closes (or a late kill lands).
local close = ns.Summary.Close
ns.Summary.Close = function(...)
    close(...)
    pcall(Window.Refresh, Window)
end
