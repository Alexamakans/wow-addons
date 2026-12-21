-- Options window: Esc > Options > AddOns > DisenchantValue.
local _, ns = ...

local learn -- the "Use mine after" setting, for the typed number

local function setLearnMin(text)
    local n = math.floor(tonumber(text) or 0)
    if n < 1 or n > 99999 then return end
    ns.settings.learnMinExact = n
    if learn then learn:SetValue(ns.SliderLearnMin(n)) end
end

ns.OnLoaded(function()
    local o = ns.Options
    o:Begin()
    o:Checkbox("tooltips", "Show in item tooltips",
        "Add the expected value of disenchanting an item to its tooltip. A + after it means some of the materials have no price and count as nothing.")
    o:Dropdown("tooltipModifier", "Show prices", ns.MODIFIER_CHOICES,
        "Show the disenchant lines always, or only while a key is held. Without the key, tooltips of disenchantable items say \"Hold Alt for details\".")
    o:Checkbox("breakdown", "Show the breakdown",
        "List each material under the value: its chance, amount and price, and whether the odds are Classic estimates or yours.")
    o:Dropdown("compareWith", "Compare with", ns.COMPARE_CHOICES,
        "Show how much more or less disenchanting gives than the item itself: green for profit, red for loss. Item's sell price uses the sell options below, like the Value line.")
    o:Checkbox("deShowAll", "Disenchant tab: show all",
        "List items your Enchanting skill is too low for too, at the auction house's Disenchant tab.")
    o:Dropdown("disenchantTag", "Disenchant tag", function() return ns.TagSetting.Choices("DE") end,
        "The ItemTags tag whose items the Disenchant macro and key disenchant, one per press: "
            .. "/click DisenchantValueNext, or Key Bindings > AddOns > Disenchant next tagged item."
            .. (ns.TagSetting.Available() and "" or " Needs the ItemTags addon."),
        function() ns.Disenchant.Update() end)
    ns.Price.SellOptions(o)
    local tooltip = "The odds are Classic community estimates until you have disenchanted this many items of one kind (same type, quality and item level range). Then your own results are used. The slider moves in tens; the button below takes any number."
    learn = o:Slider("learnMin", "Use mine after", tooltip, 10, 1000, 10, function(v)
            local exact = ns.settings.learnMinExact
            if exact and exact > 0 and ns.SliderLearnMin(exact) == v then return tostring(exact) end
            return tostring(v)
        end, function()
            local exact = ns.settings.learnMinExact
            if exact and exact > 0 and ns.SliderLearnMin(exact) ~= ns.settings.learnMin then
                ns.settings.learnMinExact = 0
            end
        end)
    o:Button("Type a number", "Type a number", function()
        ns.Prompt({
            text = "Use your own disenchant odds after this many:",
            default = tostring(ns.LearnMin()),
            numeric = true,
            maxLetters = 5,
            onAccept = setLearnMin,
        })
    end, tooltip)
    o:Button("Forget my disenchants", "Forget my disenchants", function()
        if DisenchantValueDB then DisenchantValueDB.learned = {} end
    end, "Delete every disenchant you have recorded. The Classic odds are used again until you have enough new ones.")
    o:End()
end)
