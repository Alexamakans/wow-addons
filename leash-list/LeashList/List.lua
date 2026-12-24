-- The list on screen: a name and a number per mob. The frame keeps its full height and
-- fills from the top, so rows coming and going never move it. Placed in Edit Mode,
-- where it shows samples.
local _, ns = ...
local List = {}
ns.List = List

local SAMPLE = {
    { name = "Defias Bandit", seconds = 9.4, visible = true },
    { name = "Defias Mage", seconds = 5.2, visible = true },
    { name = "Young Wolf", seconds = 1.8, visible = false },
}
local PADDING = 4

local frame, background
local rows, current = {}, {}
local editing = false

-- Green with 10 seconds or more left, through yellow at 5, to red at 0.
function List.Color(seconds)
    local part = math.min(seconds, 10) / 5
    return math.min(2 - part, 1), math.min(part, 1), 0.1
end

local function text(justify)
    local t = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetJustifyH(justify)
    t:SetWordWrap(false)
    return t
end

local function rowHeight() return ns.settings.textSize + 4 end

local function placeRow(i)
    local row = rows[i]
    if not row then
        row = { name = text("LEFT"), seconds = text("RIGHT") }
        rows[i] = row
    end
    local size, y = ns.settings.textSize, -PADDING - (i - 1) * rowHeight()
    for _, t in pairs(row) do
        t:SetFont((t:GetFont()), size, "OUTLINE")
        t:ClearAllPoints()
    end
    row.seconds:SetPoint("TOPRIGHT", -PADDING, y)
    row.seconds:SetWidth(size * 3)
    row.name:SetPoint("TOPLEFT", PADDING, y)
    row.name:SetPoint("TOPRIGHT", -PADDING - size * 3, y)
    return row
end

local function paint()
    if not frame then return end
    local shown = #current == 0 and editing and SAMPLE or current
    for i = 1, math.max(#shown, #rows) do
        local data, row = shown[i], rows[i] or placeRow(i)
        row.name:SetShown(data ~= nil)
        row.seconds:SetShown(data ~= nil)
        if data then
            local alpha = data.visible and 1 or 0.5
            row.name:SetText(data.name)
            row.seconds:SetText(("%.1f"):format(data.seconds))
            row.seconds:SetTextColor(List.Color(data.seconds))
            row.name:SetAlpha(alpha)
            row.seconds:SetAlpha(alpha)
        end
    end
    background:SetShown(#shown > 0)
    background:SetHeight(#shown * rowHeight() + PADDING * 2)
end

-- newRows: from Leash:Rows.
function List.Draw(newRows)
    current = newRows
    paint()
end

-- After a setting changed.
function List.Layout()
    if not frame then return end
    frame:SetSize(ns.settings.textSize * 14, ns.settings.maxRows * rowHeight() + PADDING * 2)
    for i = 1, #rows do placeRow(i) end
    frame:SetShown(ns.settings.enabled)
    paint()
end

ns.OnLoaded(function()
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetFrameStrata("MEDIUM")
    background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetColorTexture(0, 0, 0, 0.35)
    background:SetPoint("TOPLEFT")
    background:SetPoint("TOPRIGHT")
    ns.EditMode.Add(frame, { label = "LeashList", save = "list" })

    local function edit(on) return function() editing = on; paint() end end
    EventRegistry:RegisterCallback("EditMode.Enter", edit(true), List)
    EventRegistry:RegisterCallback("EditMode.Exit", edit(false), List)
    List.Layout()
end)
