-- Options window: Esc > Options > AddOns > MailStash.
local _, ns = ...

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("autofill", "Fill in the default destination",
        "When the Send Mail tab opens with an empty To: box, put the default destination in it.")
    o:End()
end)
