-- Resolve the writable preferences next to the mod, regardless of the
-- process working directory. A fresh install uses the in-memory default.
local scriptsDirectory = assert(debug.getinfo(1, "S").source:match("^@(.*[/\\])"))
local settingsPath = scriptsDirectory .. "../settings.ini"
local languages = dofile(scriptsDirectory .. "languages.lua")

local NEXT = "next_grenade"
local PREVIOUS = "previous_equipment"
local options = {
    {key = "after_throw", labels = {"label", "nextGrenade", "previousEquipment"}, ids = {NEXT, PREVIOUS}},
    {key = "add_to_wheel", labels = {"wheelLabel", "on", "off"}, ids = {"on", "off"}},
}
local choices = {NEXT, "on"}
local file = io.open(settingsPath, "rb")
if file then
    for line in file:lines() do
        local key, value = line:match("^%s*([%w_]+)%s*=%s*([%w_]+)%s*$")
        for index, option in ipairs(options) do
            if key == option.key and (value == option.ids[1] or value == option.ids[2]) then
                choices[index] = value
            end
        end
    end
    file:close()
end

-- Store language-independent IDs and preserve both choices when either changes.
local function saveChoices()
    local output, err = io.open(settingsPath, "wb")
    if output then
        local wrote, writeError = output:write(
            "after_throw=" .. choices[1] .. "\nadd_to_wheel=" .. choices[2] .. "\n")
        local closed, closeError = output:close()
        if wrote and closed then return end
        err = writeError or closeError
    end
    print("[GrenadeWheel] Could not save Immersion settings: " .. tostring(err) .. "\n")
end

local settings = {}

function settings.shouldDrawNext()
    return choices[1] == NEXT
end

function settings.showInWeaponWheel()
    return choices[2] == "on"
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
    local rows = {}
    local library
    local lastError

    local function selectMode(record, selected)
        record.switcher:SetSwitcherIndex(selected == record.option.ids[1] and 0 or 1)
        record.selected = selected
    end

    -- Populate the native control using the button class from the game’s
    -- stamina and health setting.
    local function configure(record, strings)
        local option = record.option
        local buttons = {}
        for index, id in ipairs(option.ids) do
            buttons[index] = {
                ButtonType = record.buttonType,
                ButtonClass = record.buttonClass,
                ID = FName(id),
                Text = FText(strings[option.labels[index + 1]] or languages.en[option.labels[index + 1]]),
                bEnabled = true,
            }
        end
        local switcher = record.switcher
        switcher.DefaultIndex = choices[record.index] == option.ids[1] and 0 or 1
        switcher.SwitchersSetup = buttons
        switcher:SetupSwitchers()
        selectMode(record, choices[record.index])
        record.row.Title = FText(strings[option.labels[1]] or languages.en[option.labels[1]])
        record.row.LabelText:SetText(record.row.Title)
        record.strings = strings
    end

    -- UMG exposes append and remove through reflection. Reattach following rows
    -- with their original slot layout to insert before the next section.
    local function addAfter(parent, template, row)
        local tail = {}
        for index = parent:GetChildIndex(template) + 1, parent:GetChildrenCount() - 1 do
            local child = parent:GetChildAt(index)
            tail[#tail + 1] = {child = child, slot = child.Slot}
        end
        for _, entry in ipairs(tail) do parent:RemoveChild(entry.child) end
        local added = asObject(parent:AddChild(row))
        for _, entry in ipairs(tail) do
            local slot = parent:AddChild(entry.child)
            slot:SetPadding(entry.slot.Padding)
            slot:SetSize(entry.slot.Size)
            slot:SetHorizontalAlignment(entry.slot.HorizontalAlignment)
            slot:SetVerticalAlignment(entry.slot.VerticalAlignment)
        end
        return added
    end

    local function update()
        local panels = FindAllOf("WB_GameplaySettings_C")
        if not panels then return end
        library = library or defaultObject("/Script/UMG.WidgetBlueprintLibrary")
        local strings = settings.localizedStrings(defaultObject)
        local visited, changed = {}, {}

        for _, panel in ipairs(panels) do
            if asObject(panel) and not panel:GetFullName():find("Default__", 1, true) then
                local template = asObject(panel.ToggleStaminaAndHealth)
                local parent = template and asObject(template:GetParent())
                local owner = asObject(panel:GetOwningPlayer()) or asObject(UEHelpers.GetPlayerController())
                local address = panel:GetAddress()
                if parent and owner then
                    visited[address] = true
                    rows[address] = rows[address] or {}
                    local anchor = template
                    for index, option in ipairs(options) do
                        local record = rows[address][index]
                        if not record or not asObject(record.row) or not asObject(record.row:GetParent()) then
                            record = nil
                            local setup = template.W_IRR_Setting_Switcher.SwitchersSetup
                            local style = #setup > 0 and setup[1]
                            local row = style and asObject(library:Create(panel, template:GetClass(), owner))
                            if row then
                                row.BarType = template.BarType
                                row.LabelContainerWidth = template.LabelContainerWidth
                                row.DescriptionText = FText("")
                                if addAfter(parent, anchor, row) then
                                    row.TypeSwitcher:SetActiveWidgetIndex(template.TypeSwitcher:GetActiveWidgetIndex())
                                    record = {row = row, switcher = row.W_IRR_Setting_Switcher,
                                        buttonType = style.ButtonType, buttonClass = style.ButtonClass,
                                        option = option, index = index}
                                    rows[address][index] = record
                                end
                            end
                        end
                        if record then
                            anchor = record.row
                            if record.strings ~= strings or record.switcher:GetSwitcherCount() ~= 2 then
                                configure(record, strings)
                            end
                            local label = strings[option.labels[1]] or languages.en[option.labels[1]]
                            if record.row.LabelText:GetText():ToString() ~= label then
                                record.row.LabelText:SetText(FText(label))
                            end
                            local selected = option.ids[record.switcher:GetActiveSwitcherIndex() + 1]
                            if selected and selected ~= record.selected then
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
            for address, records in pairs(rows) do
                if visited[address] then
                    for index, record in pairs(records) do
                        if record.selected ~= choices[index] then selectMode(record, choices[index]) end
                    end
                end
            end
        end
        for address in pairs(rows) do
            if not visited[address] then rows[address] = nil end
        end
    end

    LoopInGameThreadWithDelay(250, function()
        local ok, err = xpcall(update, debug.traceback)
        if not ok and err ~= lastError then
            lastError = err
            print("[GrenadeWheel] Immersion setting unavailable: " .. tostring(err) .. "\n")
        end
    end)
end

return settings
