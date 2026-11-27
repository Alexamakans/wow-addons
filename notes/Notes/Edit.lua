-- Fixes for the client's built-in text editing, as pure functions on the text.
local _, ns = ...
local Edit = {}
ns.Edit = Edit

-- The client's Ctrl+Backspace deletes back across line breaks as if they were part of
-- the word. Given the text and cursor (bytes before it) when Backspace went down, and
-- the text after the client's deletion, returns the text and cursor it should have
-- left, treating a line break as a separator: at the start of a line only the break
-- goes, anywhere else the deletion stops after the nearest break. nil when the change
-- wasn't a deletion ending at the cursor, or crossed no line break.
function Edit.KeepLines(before, cursor, after)
    local rest = before:sub(cursor + 1)
    local start = #after - #rest
    if start < 0 or start >= cursor or after ~= before:sub(1, start) .. rest then return nil end
    local deleted = before:sub(start + 1, cursor)
    if deleted:sub(-1) == "\n" then
        return before:sub(1, cursor - 1) .. rest, cursor - 1
    end
    local kept = deleted:match("^(.*\n)")
    if not kept then return nil end
    return before:sub(1, start + #kept) .. rest, start + #kept
end
