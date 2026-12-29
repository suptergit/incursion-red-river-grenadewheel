-- Find the player's preferences relative to this script. Defaults apply to
-- a fresh install and to keys introduced after the player's file was saved.
local scriptsDirectory = assert(debug.getinfo(1, "S").source:match("^@(.*[/\\])"))
local settingsPath = scriptsDirectory .. "../settings.ini"
local languages = dofile(scriptsDirectory .. "languages.lua")

local NEXT = "next_grenade"
local PREVIOUS = "previous_equipment"
-- Table order controls the menu rows. Keep defaults and accessors in that order.
local options = {
    {key = "after_throw", labels = {"label", "nextGrenade", "previousEquipment"}, ids = {NEXT, PREVIOUS}},
    {key = "add_to_wheel", labels = {"wheelLabel", "on", "off"}, ids = {"on", "off"}},
    {key = "amber_wheel_highlight", labels = {"wheelHighlightLabel", "on", "off"}, ids = {"on", "off"}},
    {key = "trajectory_preview", labels = {"trajectoryLabel", "on", "off"}, ids = {"on", "off"}},
    {key = "bounciness_percent", labels = {"bounciness"}, slider = true},
    {key = "friction_percent", labels = {"friction"}, slider = true},
}
local choices = {NEXT, "on", "on", "off", 85, 60}
local file = io.open(settingsPath, "rb")
if file then
    for line in file:lines() do
        local key, value = line:match("^%s*([%w_]+)%s*=%s*([%w_]+)%s*$")
        for index, option in ipairs(options) do
            if key == option.key then
                if option.slider then
                    local percent = value:match("^%d+$") and tonumber(value)
                    if percent and percent <= 100 then choices[index] = percent end
                elseif value == option.ids[1] or value == option.ids[2] then
                    choices[index] = value
                end
            end
        end
    end
    file:close()
end

-- Store language-independent IDs and preserve all options when one changes.
local function saveChoices()
    local output, err = io.open(settingsPath, "wb")
    if output then
        local lines = {}
        for index, option in ipairs(options) do
            lines[index] = option.key .. "=" .. choices[index] .. "\n"
        end
        local wrote, writeError = output:write(table.concat(lines))
        local closed, closeError = output:close()
        if wrote and closed then return end
        err = writeError or closeError
    end
    print("[GrenadeWheel] Could not save grenade settings: " .. tostring(err) .. "\n")
end

local settings = {}

function settings.shouldDrawNext()
    return choices[1] == NEXT
end

function settings.showInWeaponWheel()
    return choices[2] == "on"
end

function settings.useAmberWheelHighlight()
    return choices[3] == "on"
end

function settings.showTrajectory()
    return choices[4] == "on"
end

function settings.bouncinessScale()
    return choices[5] / 100
end

-- Keep the original preference key so existing slider settings carry over.
function settings.slidingScale()
    return choices[6] / 100
end

function settings.localizedStrings(defaultObject)
    local general = defaultObject("/Script/Test_C.GeneralFunctionLibrary")
    local language = general:GetGameLanguage():ToString():lower()
    local aliases = {english = "en", german = "de", deutsch = "de"}
    local country = language:match("^(%a%a)[_-]")
    local strings = languages[language] or languages[aliases[language]] or languages[country] or languages.en
    if strings ~= languages.en and not getmetatable(strings) then
        setmetatable(strings, {__index = languages.en})
    end
    return strings
end

function settings.install(asObject, defaultObject)
    local UEHelpers = require("UEHelpers")
    local recordsByPanel, panels = {}, {}
    local initialized
    local library
    local lastError

    local function showSliderValue(row, selected)
        row.SliderProgress:SetPercent(selected / 100)
        local text = asObject(row.ValueTxt)
        if text then text:SetText(FText(tostring(selected))) end
    end

    -- A new row starts with the blueprint's green fill. The game recolors its own
    -- sliders later, so keep following the native row instead of copying once.
    local colorReports = 0
    local function matchSliderColor(row, model)
        local progress = asObject(row.SliderProgress)
        local source = model and asObject(model.SliderProgress)
        if not progress or not source then return end
        local from, to = source.FillColorAndOpacity, progress.FillColorAndOpacity
        local color = {R = from.R, G = from.G, B = from.B, A = from.A}
        if color.R == to.R and color.G == to.G and color.B == to.B and color.A == to.A then return end
        -- Test build: show which colors were found.
        colorReports = colorReports + 1
        if colorReports <= 8 then print(("[GrenadeWheel] Slider color %.3f/%.3f/%.3f/%.3f -> %.3f/%.3f/%.3f/%.3f\n"):format(
            to.R, to.G, to.B, to.A, color.R, color.G, color.B, color.A)) end
        progress:SetFillColorAndOpacity(color)
    end

    -- The game returns to DefaultIndex when it rebuilds a switcher. Keep it
    -- current so a rebuild cannot restore and save an earlier choice.
    local function rememberDefault(record, selected)
        if not record.slider then
            record.switcher.DefaultIndex = selected == record.option.ids[1] and 0 or 1
        end
    end

    local function selectMode(record, selected)
        rememberDefault(record, selected)
        if record.slider then
            -- The slider displays whole percentages. Only the progress bar
            -- takes a normalized value.
            record.slider:SetValue(selected)
            showSliderValue(record.row, selected)
        else
            record.switcher:SetSwitcherIndex(selected == record.option.ids[1] and 0 or 1)
        end
        record.selected = selected
    end

    -- Populate the native control using the button class from the game’s
    -- stamina and health setting.
    local function configure(record, strings)
        local option = record.option
        if not record.slider then
            local buttons = {}
            for index, id in ipairs(option.ids) do
                buttons[index] = {
                    ButtonType = record.buttonType,
                    ButtonClass = record.buttonClass,
                    ID = FName(id),
                    Text = FText(strings[option.labels[index + 1]] or languages.en[option.labels[index + 1]]),
                    ToolTip = FText(""),
                    bEnabled = true,
                }
            end
            local switcher = record.switcher
            switcher.DefaultIndex = choices[record.index] == option.ids[1] and 0 or 1
            switcher.SwitchersSetup = buttons
            switcher:SetupSwitchers()
        end
        selectMode(record, choices[record.index])
        record.row.Title = FText(strings[option.labels[1]] or languages.en[option.labels[1]])
        record.row.LabelText:SetText(record.row.Title)
        record.strings = strings
    end

    local function copySlotLayout(slot, source)
        slot:SetPadding(source.Padding)
        slot:SetSize(source.Size)
        slot:SetHorizontalAlignment(source.HorizontalAlignment)
        slot:SetVerticalAlignment(source.VerticalAlignment)
    end

    -- UMG exposes append and remove through reflection. Reattach following rows
    -- with their original slot layout to insert before the next section.
    local function addAfter(parent, template, row, layout)
        local tail = {}
        for index = parent:GetChildIndex(template) + 1, parent:GetChildrenCount() - 1 do
            local child = parent:GetChildAt(index)
            tail[#tail + 1] = {child = child, slot = child.Slot}
        end
        for _, entry in ipairs(tail) do parent:RemoveChild(entry.child) end
        local added = asObject(parent:AddChild(row))
        if added and layout then copySlotLayout(added, layout) end
        for _, entry in ipairs(tail) do
            copySlotLayout(parent:AddChild(entry.child), entry.slot)
        end
        return added
    end

    local function grenadeSection(panel, parent, lastImmersionRow, owner, records, strings)
        local header = asObject(records.header)
        if not header or not asObject(header:GetParent()) then
            -- The nearest native heading above the stamina row is Immersion Settings.
            -- Reuse its heading class and slot styling without relying on its language.
            for index = parent:GetChildIndex(lastImmersionRow) - 1, 0, -1 do
                local sibling = parent:GetChildAt(index)
                local class = sibling:GetClass()
                if class:GetFName():ToString() == "W_InventorySection_C" then
                    header = asObject(library:Create(panel, class, owner))
                    if header and asObject(header.SectionNameText)
                        and addAfter(parent, lastImmersionRow, header, sibling.Slot) then
                        records.header = header
                    end
                    break
                end
            end
        end
        if not asObject(records.header) or not asObject(records.header:GetParent()) then return lastImmersionRow end
        local label = records.header.SectionNameText
        if label:GetText():ToString() ~= strings.sectionLabel then
            label:SetText(FText(strings.sectionLabel))
        end
        return records.header
    end

    local function rememberPanel(panel)
        if asObject(panel) and not panel:GetFullName():find("Default__", 1, true) then
            panels[panel:GetAddress()] = panel
        end
    end

    if NotifyOnNewObject then
        NotifyOnNewObject(
            "/Game/Blueprints/UICore/Widgets/Settings/WB_GameplaySettings.WB_GameplaySettings_C", rememberPanel)
    end

    local function update()
        -- Pick up panels that existed before the notification was registered.
        if not initialized then
            initialized = true
            for _, panel in ipairs(FindAllOf("WB_GameplaySettings_C") or {}) do rememberPanel(panel) end
        end
        if not next(panels) then return end
        local strings
        local visited, changed = {}, {}

        for address, panel in pairs(panels) do
            if not asObject(panel) then
                panels[address] = nil
            else
                local template = asObject(panel.ToggleStaminaAndHealth)
                local parent = template and asObject(template:GetParent())
                local owner = asObject(panel:GetOwningPlayer()) or asObject(UEHelpers.GetPlayerController())
                if parent and owner then
                    library = library or defaultObject("/Script/UMG.WidgetBlueprintLibrary")
                    strings = strings or settings.localizedStrings(defaultObject)
                    visited[address] = true
                    local records = recordsByPanel[address] or {options = {}}
                    recordsByPanel[address] = records
                    local anchor = grenadeSection(panel, parent, template, owner, records, strings)
                    for index, option in ipairs(options) do
                        local record = records.options[index]
                        if not record or not asObject(record.row) or not asObject(record.row:GetParent()) then
                            record = nil
                            local setup = template.W_IRR_Setting_Switcher.SwitchersSetup
                            local style = #setup > 0 and setup[1]
                            local model = option.slider and asObject(panel.ViewmodelFOV) or template
                            local row = (option.slider or style) and asObject(library:Create(panel, model:GetClass(), owner))
                            if row then
                                row.BarType = model.BarType
                                row.LabelContainerWidth = template.LabelContainerWidth
                                row.DescriptionText = FText("")
                                if addAfter(parent, anchor, row) then
                                    row.TypeSwitcher:SetActiveWidgetIndex(model.TypeSwitcher:GetActiveWidgetIndex())
                                    record = {row = row, switcher = row.W_IRR_Setting_Switcher,
                                        buttonType = style and style.ButtonType, buttonClass = style and style.ButtonClass,
                                        option = option, index = index}
                                    if option.slider then
                                        record.slider = row.SliderWidget
                                        row.MinSliderRange, row.MaxSliderRange = 0, 100
                                        record.slider:SetMinValue(0)
                                        record.slider:SetMaxValue(100)
                                        record.slider:SetStepSize(1)
                                    end
                                    records.options[index] = record
                                end
                            end
                        end
                        if record then
                            anchor = record.row
                            if record.strings ~= strings or (not record.slider and record.switcher:GetSwitcherCount() ~= 2) then
                                configure(record, strings)
                            end
                            if record.slider then matchSliderColor(record.row, asObject(panel.ViewmodelFOV)) end
                            local label = strings[option.labels[1]] or languages.en[option.labels[1]]
                            if record.row.LabelText:GetText():ToString() ~= label then
                                record.row.LabelText:SetText(FText(label))
                            end
                            -- UMG returns a zero-based index. Resolve the saved ID
                            -- through the option table to preserve its exact spelling.
                            local selected = record.slider and math.floor(record.slider:GetValue() + 0.5)
                                or option.ids[record.switcher:GetActiveSwitcherIndex() + 1]
                            if selected and selected ~= record.selected then
                                if record.slider then showSliderValue(record.row, selected) end
                                rememberDefault(record, selected)
                                changed[index] = selected
                                record.selected = selected
                            end
                        end
                    end
                end
            end
        end

        -- The game can keep multiple settings panels alive. Save a player change
        -- once, then synchronize any other panel instances.
        if next(changed) then
            for index, selected in pairs(changed) do choices[index] = selected end
            saveChoices()
            for address, records in pairs(recordsByPanel) do
                if visited[address] then
                    for index, record in pairs(records.options) do
                        if record.selected ~= choices[index] then selectMode(record, choices[index]) end
                    end
                end
            end
        end
        for address in pairs(recordsByPanel) do
            if not visited[address] then recordsByPanel[address] = nil end
        end
    end

    LoopInGameThreadWithDelay(250, function()
        local ok, err = xpcall(update, debug.traceback)
        if not ok and err ~= lastError then
            lastError = err
            print("[GrenadeWheel] Grenade settings unavailable: " .. tostring(err) .. "\n")
        end
    end)
end

return settings
