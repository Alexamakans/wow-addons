-- The log window (/errorlog): saved entries, most recently seen first, at the top; the
-- selected one's full text below, in a box you can select and copy (Ctrl+A, Ctrl+C).
local _, ns = ...
local Window = {}
ns.Window = Window

local ROW_HEIGHT, LIST_HEIGHT = 20, 180
local MIN_WIDTH, MIN_HEIGHT = 420, 340

local frame, scrollBox, editor
local selected -- the selected entry table

local KIND_COLOR = {
    error = "ff5555", warning = "ffd200", blocked = "ff9933", forbidden = "ff9933",
    ["macro blocked"] = "ff9933", ["macro forbidden"] = "ff9933",
}

-- Text safe to show: no UI escape codes, no characters an edit box refuses.
local function shown(s)
    s = tostring(s or "")
    if C_StringUtil and C_StringUtil.EscapeDecimalNonPrintables then
        local ok, escaped = pcall(C_StringUtil.EscapeDecimalNonPrintables, s)
        if ok and type(escaped) == "string" then s = escaped end
    end
    return (s:gsub("|", "||"))
end

local function firstLine(s)
    return (tostring(s or ""):match("^[^\n]*"))
end

local function details(e)
    local lines = {
        ("%s, seen %d time%s"):format(e.kind or "?", e.count or 1, (e.count or 1) == 1 and "" or "s"),
        ("First: %s (%s)"):format(date("%Y-%m-%d %H:%M:%S", e.first or 0), ns.Ago(time() - (e.first or 0))),
        ("Last: %s (%s)"):format(date("%Y-%m-%d %H:%M:%S", e.last or 0), ns.Ago(time() - (e.last or 0))),
    }
    if e.character then lines[#lines + 1] = "Character: " .. e.character end
    if e.combat ~= nil then
        lines[#lines + 1] = "In combat: " .. (e.combat == "both" and "sometimes" or e.combat and "yes" or "no")
    end
    if e.build then lines[#lines + 1] = "Build: " .. tostring(e.build) end
    if e.combat ~= nil then
        lines[#lines + 1] = "Cause: see Logs\\taint.log in the game folder (taint log"
            .. (ns.settings.taintLog and " on)" or " off: turn it on in the options)")
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Message:"
    lines[#lines + 1] = e.message or "?"
    if e.stack and e.stack ~= "" then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Stack:"
        lines[#lines + 1] = e.stack
    end
    if e.locals and e.locals ~= "" then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Locals:"
        lines[#lines + 1] = e.locals
    end
    return shown(table.concat(lines, "\n"))
end

local function showDetails()
    if not editor then return end
    editor:SetText(selected and details(selected) or "")
end

local function buildRow(row)
    row.Right = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.Right:SetPoint("RIGHT", -6, 0)
    row.Right:SetJustifyH("RIGHT")

    row.Text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Text:SetPoint("LEFT", 6, 0)
    row.Text:SetPoint("RIGHT", row.Right, "LEFT", -6, 0)
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)

    row.Selected = row:CreateTexture(nil, "BACKGROUND")
    row.Selected:SetAllPoints()
    row.Selected:SetColorTexture(1, 0.82, 0, 0.15)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)

    row:SetScript("OnClick", function(self)
        selected = self.entry
        Window:Refresh()
    end)
end

local function initRow(row, e)
    if not row.Text then buildRow(row) end
    row.entry = e
    row.Selected:SetShown(e == selected)
    local count = (e.count or 1) > 1 and ("|cffaaaaaa%dx|r "):format(e.count) or ""
    row.Text:SetText(("|cff%s%s|r %s%s"):format(KIND_COLOR[e.kind] or "ffffff", e.kind or "?", count,
        shown(firstLine(e.message))))
    row.Right:SetText(ns.Ago(time() - (e.last or 0), true))
end

local function create()
    frame = ns.NewWindow({
        name = "ErrorLogFrame", title = "ErrorLog", save = "window", resizable = { MIN_WIDTH, MIN_HEIGHT },
        width = ns.DEFAULTS.windowWidth, height = ns.DEFAULTS.windowHeight,
    })

    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -26)
    frame.Inset:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -26)
    frame.Inset:SetHeight(LIST_HEIGHT)
    scrollBox = ns.ScrollList(frame.Inset, { extent = ROW_HEIGHT, init = initRow })

    frame.Empty = frame.Inset:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetText("No errors saved.")

    local box = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    box:SetPoint("TOPLEFT", frame.Inset, "BOTTOMLEFT", 0, -6)
    box:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 32)
    editor = CreateFrame("Frame", nil, box, "ScrollingEditBoxTemplate")
    editor:SetPoint("TOPLEFT", 8, -6)
    editor:SetPoint("BOTTOMRIGHT", -24, 6)
    -- Read-only: put the text back if a key changes it.
    editor:RegisterCallback("OnTextChanged", function(_, _, userChanged)
        if userChanged then showDetails() end
    end, frame)

    local clear = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    clear:SetSize(100, 22)
    clear:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 6)
    clear:SetText("Clear all")
    clear:SetScript("OnClick", function()
        ns.Confirm("Delete every saved error?", function()
            selected = nil
            ns.Log.Clear()
        end)
    end)

    frame.Footer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.Footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 12)
    frame.Footer:SetPoint("RIGHT", clear, "LEFT", -8, 0)
    frame.Footer:SetJustifyH("LEFT")
    frame.Footer:SetWordWrap(false)

    frame:SetScript("OnShow", function() Window:Refresh() end)
    frame:SetScript("OnHide", function() editor:ClearFocus() end)
    table.insert(ns.Log.changed, function() Window:Refresh() end)
end

function Window:Refresh()
    if not (frame and frame:IsShown()) then return end
    local entries = ns.Log.Entries()
    local rows = {}
    for i = #entries, 1, -1 do rows[#rows + 1] = entries[i] end
    local found = false
    for _, e in ipairs(rows) do if e == selected then found = true end end
    if not found then selected = nil end
    selected = selected or rows[1]
    scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
    frame.Empty:SetShown(#rows == 0)
    frame.Footer:SetText(("%d saved. Written to disk on /reload or logout."):format(#rows))
    showDetails()
end

function Window:Open()
    if not frame then create() end
    frame:Show()
    Window:Refresh()
end

function Window:Toggle()
    if frame and frame:IsShown() then frame:Hide() else Window:Open() end
end
