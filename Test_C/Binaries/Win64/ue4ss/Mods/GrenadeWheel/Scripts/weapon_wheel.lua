local scriptsDirectory = assert(debug.getinfo(1, "S").source:match("^@(.*[/\\])"))
-- Extend the stock attachment wheel while leaving its weapon actions in place.
local wheelClass = "W_AttachmentWheel_C"
local wheelPath = "/Game/ThirdParty/GenericRadialMenus/Templates/W_AttachmentWheel." .. wheelClass .. ":"
local iconPath = "/Game/ThirdParty/GenericRadialMenus/UMG/UMG_BasicRadialIcon.UMG_BasicRadialIcon_C"
local wheelAbilityTag = "Character.Abilities.Active.AttachmentMenuOpen"
local stockIconRoot = "/Game/ThirdParty/UltimateShooterKit/USK/UserInterface/Textures/Weapons/"
-- Blueprint struct fields use their generated names in UE4SS reflection.
local highlightColorField = "HighlightColor_7_FCF133C849CA59F3A456E984F1122433"
local highlightTint = {R = 0.57, G = 0.445, B = 0.255, A = 0.88}

-- The game identifies these definitions individually rather than by a shared frag tag.
local explosiveDefinitions = {["ID_F-1_Hand_Grenade"] = true, ID_M67 = true, ID_RGO_Grenade = true}

local function collectEntries(items, grenadeType, asObject, group)
    local entries, byType = {}, {}
    for _, item in ipairs(items) do
        local kind = grenadeType(item)
        if kind and item.Count > 0 and byType[kind] then
            byType[kind].count = byType[kind].count + item.Count
        elseif kind and item.Count > 0 then
            local name = kind:match("[^.]+$")
            local definition = asObject(item.ItemDefinition)
            local explosive = explosiveDefinitions[definition:GetFName():ToString()]
            if not group or group == "more" or (group == "explosive" and explosive)
                or (group == "other" and not explosive) then
                local label = definition.ItemAppearance.Name:ToString()
                local entry = {key = kind, label = label ~= "" and label or name,
                    explosive = explosive, definition = definition, count = item.Count}
                entries[#entries + 1] = entry
                byType[kind] = entry
            end
        end
    end
    table.sort(entries, function(a, b) return a.key < b.key end)
    return entries
end

-- Prefer individual entries. Use a second level only when the main ring is full.
local function fitEntries(entries, remaining, strings)
    if #entries <= remaining then return entries end
    if remaining <= 0 then return {} end

    local compact, explosives, explosiveDefinition = {}, 0, nil
    for _, entry in ipairs(entries) do
        if entry.explosive then
            explosives = explosives + 1
            explosiveDefinition = explosiveDefinition or entry.definition
        end
    end
    if explosives > 1 then
        compact[1] = {key = "explosive", label = strings.explosiveGrenades, group = true,
            definition = explosiveDefinition}
    end
    for _, entry in ipairs(entries) do
        if explosives <= 1 or not entry.explosive then compact[#compact + 1] = entry end
    end
    if #compact <= remaining then return compact end

    local more = {key = "more", label = strings.moreGrenades, group = true, definition = entries[1].definition}
    if explosives > 1 and remaining > 1 then
        more.key = "other"
        return {compact[1], more}
    end
    return {more}
end

return function(asObject, defaultObject, settings, getInventory, quickGrenades, grenadeType, draw)
    local library, iconClass, session, groupRequest, canceledWheel
    local textures = {}
    local registered = false
    local nextLookup = 0
    local wheelOwner, candidates = nil, {}

    local outlineTexture, outlineUnavailable
    local function clearOutline(state)
        local outline = state and asObject(state.outline)
        if outline then outline:RemoveFromParent() end
        if state then state.outlinedIcon = nil end
    end

    local function updateOutline(state)
        local index = state.ring.Index + 1
        local children = state.ring.Children
        local icon = index > 0 and index <= #children and asObject(children[index])
        local address = icon and icon:GetAddress() or nil
        local selected = false
        if address and settings.useAmberWheelHighlight() then
            for _, record in ipairs(state.icons) do
                local widget = asObject(record.widget)
                if widget and widget:GetAddress() == address then selected = true break end
            end
        end
        if not selected then
            if state.outlinedIcon then clearOutline(state) end
            return
        end
        if address == state.outlinedIcon then return end
        clearOutline(state)
        if not icon or icon:GetClass():GetFName():ToString() ~= "UMG_BasicRadialIcon_C" then return end

        -- The stock weapon and grenade icons use the same overlay. Move one
        -- non-interactive outline as the native selection changes.
        local sizer = asObject(icon.Sizer)
        local overlay = sizer and asObject(sizer:GetParent())
        if not overlay or overlay:GetClass():GetFName():ToString() ~= "Overlay" then return end
        local outline = asObject(state.outline)
        if not outline then
            if not asObject(outlineTexture) then
                local rendering = defaultObject("/Script/Engine.KismetRenderingLibrary")
                outlineTexture = asObject(rendering:ImportFileAsTexture2D(state.wheel,
                    scriptsDirectory .. "wheel-selection.png"))
                if not outlineTexture then error("Could not load the weapon wheel outline") end
            end
            local class = StaticFindObject("/Script/UMG.Image")
            outline = asObject(StaticConstructObject(class, state.wheel))
            if not outline then error("Could not create the weapon wheel outline") end
            outline:SetBrushFromTexture(outlineTexture, false)
            outline:SetRenderOpacity(0.5)
            outline:SetVisibility(3) -- HitTestInvisible
            state.outline = outline
        end
        local slot = asObject(overlay:AddChildToOverlay(outline))
        if slot then
            slot:SetHorizontalAlignment(0) -- Fill
            slot:SetVerticalAlignment(0)
            state.outlinedIcon = address
        end
    end

    -- The game can reuse wheel icons. Restore each icon's own color when
    -- the option is disabled or this wheel session ends.
    local function restoreHighlights(state)
        clearOutline(state)
        if not state then return end
        for _, record in pairs(state.highlightColors) do
            local icon = asObject(record.icon)
            if icon then icon.Settings[highlightColorField] = record.color end
        end
        state.highlightColors = {}
    end

    local function tintHighlights(state)
        if not settings.useAmberWheelHighlight() then
            if next(state.highlightColors) then restoreHighlights(state) end
            return
        end

        -- Let the native animation blend only the selected entry toward this tint.
        local children = state.ring.Children
        for index = 1, #children do
            local icon = asObject(children[index])
            if icon and icon:GetClass():GetFName():ToString() == "UMG_BasicRadialIcon_C" then
                local address = icon:GetAddress()
                if not state.highlightColors[address] then
                    local appearance = icon.Settings
                    local original = appearance[highlightColorField]
                    -- Copy the values before writing back to the reflected struct.
                    state.highlightColors[address] = {icon = icon,
                        color = {R = original.R, G = original.G, B = original.B, A = original.A}}
                    appearance[highlightColorField] = highlightTint
                end
            end
        end
    end

    local function removeEntries(state)
        clearOutline(state)
        for index = #state.icons, 1, -1 do
            local widget = asObject(state.icons[index].widget)
            if widget then
                state.highlightColors[widget:GetAddress()] = nil
                state.ring:RemoveChildWidgetFromRadialMenu(widget)
            end
        end
        state.icons, state.entries = {}, {}
        if state.ring.AllowResizing then
            state.ring:UpdateSegments(math.max(1, #state.ring.Children))
            state.ring:UpdateAllChildrenPositions()
        end
    end

    local function showLabel(icon, label)
        local text = icon.ActionText
        if text:GetText():ToString() ~= label then text:SetText(FText(label)) end
        -- The attachment blueprint can hide action text for entries without an
        -- action object. Grenade entries supply their label directly.
        text:SetVisibility(3) -- HitTestInvisible
        text:SetRenderOpacity(1)
        text:SetColorAndOpacity({
            ColorUseRule = 0, -- Use the specified color.
            SpecifiedColor = {R = 1, G = 1, B = 1, A = 1},
        })
    end

    local function showIcon(icon, entry)
        local texture = asObject(textures[entry.key])
        if not texture then
            -- Some inventory thumbnails are generated at runtime. Use the
            -- game's grenade pictogram if there is no loadable inventory icon.
            if entry.definition then
                local ok, asset = pcall(function()
                    return defaultObject("/Script/Engine.KismetSystemLibrary"):LoadAsset_Blocking(
                        entry.definition.ItemAppearance.SnapSettings.ItemIcon)
                end)
                if ok then texture = asObject(asset) end
            end
            if not texture then
                local name = entry.key:lower():find("smoke", 1, true) and "T_SmokeGrenade" or "T_FragGrenade"
                texture = asObject(LoadAsset(stockIconRoot .. name .. "." .. name))
            end
            textures[entry.key] = texture
        end
        if not texture then return end
        local image = icon.ItemImage
        image:SetBrushFromTexture(texture, false)
        image:SetVisibility(3)
        image:SetRenderOpacity(1)
        image:SetColorAndOpacity({R = 1, G = 1, B = 1, A = 1})
        local switcher = icon.WidgetSwitcher_0
        local child = image
        while child do
            local parent = asObject(child:GetParent())
            if parent and parent:GetAddress() == switcher:GetAddress() then
                switcher:SetActiveWidgetIndex(switcher:GetChildIndex(child))
                return
            end
            child = parent
        end
    end

    local function showCount(record, icon, count)
        if count == record.count then return end
        local label = asObject(record.countLabel)
        if count and count >= 2 then
            if not label then
                -- The same overlay holds the native icon and title. Anchor
                -- the number independently so it cannot shift either one.
                local overlay = asObject(icon.Sizer:GetParent())
                if not overlay then return end
                label = asObject(StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"), icon))
                if not label then return end
                label:SetFont(icon.ActionText.Font)
                label:SetColorAndOpacity({
                    ColorUseRule = 0, SpecifiedColor = {R = 0.94, G = 0.88, B = 0.72, A = 1},
                })
                label:SetShadowColorAndOpacity({R = 0, G = 0, B = 0, A = 1})
                label:SetShadowOffset({X = 1, Y = 1})
                local slot = asObject(overlay:AddChildToOverlay(label))
                if not slot then return end
                slot:SetHorizontalAlignment(3) -- HAlign_Right
                slot:SetVerticalAlignment(3) -- VAlign_Bottom
                slot:SetPadding({Left = 0, Top = 0, Right = 6, Bottom = 4})
                record.countLabel = label
            end
            label:SetText(FText(tostring(count)))
            label:SetVisibility(3) -- HitTestInvisible
        elseif label then
            label:SetVisibility(2) -- Collapsed
        end
        record.count = count
    end

    local function refresh(state, game, pawn)
        local inventory = getInventory(game, pawn)
        local items = inventory and quickGrenades(inventory) or {}
        local strings = settings.localizedStrings(defaultObject)
        local entries = settings.showInWeaponWheel() and collectEntries(items, grenadeType, asObject, state.group) or {}

        -- Keep native attachment commands ahead of the grenade entries.
        local base = #state.ring.Children - #state.icons
        -- A resizable ring adds one segment per item. Group only when the
        -- game has set a fixed segment count and the entries would overflow.
        if not state.group and not state.ring.AllowResizing then
            entries = fitEntries(entries, math.max(0, state.ring.Segments - base), strings)
        end
        local parts, counts = {}, {}
        for index, entry in ipairs(entries) do
            parts[index] = entry.key .. "=" .. entry.label
            counts[entry.key] = entry.count
        end
        local signature = table.concat(parts, "\n")
        if signature == state.signature then
            -- The native widget can hide custom labels after it is constructed.
            for _, record in ipairs(state.icons) do
                local icon = asObject(record.widget)
                if icon then
                    showLabel(icon, record.entry.label)
                    showCount(record, icon, counts[record.entry.key])
                end
            end
            return
        end
        state.signature = signature
        if #state.icons > 0 then
            -- An index can point to a different grenade after compacting the ring.
            if state.entries[state.ring.Index] then
                state.ring:SetIndex(-1)
                state.wheel.SelectedAction = -1
            end
            removeEntries(state)
        end

        for _, entry in ipairs(entries) do
            local icon = asObject(library:Create(state.wheel, iconClass, state.controller))
            if icon then
                local result = {}
                state.ring:AddChildToRadialMenu(icon, result)
                if #state.ring.Children > base + #state.icons then
                    local record = {widget = icon, entry = entry}
                    state.icons[#state.icons + 1] = record
                    -- Match the zero-based indices used by the radial blueprint.
                    state.entries[#state.ring.Children - 1] = entry
                    showLabel(icon, entry.label)
                    -- An unavailable texture must leave a selectable text entry.
                    pcall(showIcon, icon, entry)
                    showCount(record, icon, entry.count)
                end
            end
        end
        if state.ring.AllowResizing and #state.icons > 0 then
            state.ring:UpdateSegments(#state.ring.Children)
            state.ring:UpdateAllChildrenPositions()
        end
    end

    -- The game rebuilds its weapon-attachment entries on every opening.
    local function onPopulated(parameter)
        local widget = asObject(parameter)
        if not widget or not widget["IsOpen?"] then return end
        canceledWheel = nil
        local ring = asObject(widget.CategoryRing)
        local controller = asObject(widget:GetOwningPlayer())
        if not ring or not controller then return end
        local pawn = asObject(controller:K2_GetPawn())
        if not pawn then return end
        local group = groupRequest and groupRequest.pawn == pawn:GetAddress() and groupRequest.key
        groupRequest = nil
        restoreHighlights(session)
        session = {wheel = widget, ring = ring, controller = controller, pawn = pawn:GetAddress(),
            icons = {}, entries = {}, highlightColors = {}, group = group or nil}
    end

    local function update(game, pawn)
        if not registered and asObject(StaticFindObject(wheelPath .. "PopulateAttachments")) then
            iconClass = asObject(StaticFindObject(iconPath))
            if not iconClass then return end
            library = defaultObject("/Script/UMG.WidgetBlueprintLibrary")
            RegisterHook(wheelPath .. "PopulateAttachments", onPopulated)
            RegisterHook(wheelPath .. "GoBack", function(parameter)
                canceledWheel = asObject(parameter)
                restoreHighlights(session)
                session, groupRequest = nil, nil
            end)
            registered = true
        end
        -- Some equipment configurations open an empty wheel without calling
        -- PopulateAttachments. Find the local player's open widget in that case.
        if canceledWheel and (not asObject(canceledWheel) or not canceledWheel["IsOpen?"]) then
            canceledWheel = nil
        end
        if not session and not canceledWheel and registered then
            local address = pawn:GetAddress()
            if wheelOwner ~= address then
                wheelOwner, candidates, nextLookup = address, {}, 0
            end
            for index = #candidates, 1, -1 do
                local widget = asObject(candidates[index])
                if not widget then
                    table.remove(candidates, index)
                elseif widget["IsOpen?"] then
                    onPopulated(widget)
                    break
                end
            end
            local now = game.gameplay:GetRealTimeSeconds(pawn)
            if not session and #candidates == 0 and now >= nextLookup then
                nextLookup = now + 1
                for _, widget in ipairs(FindAllOf(wheelClass) or {}) do
                    local owner = asObject(widget:GetOwningPlayer())
                    local ownerPawn = owner and asObject(owner:K2_GetPawn())
                    if ownerPawn and ownerPawn:GetAddress() == address then
                        candidates[#candidates + 1] = widget
                        if widget["IsOpen?"] then onPopulated(widget) end
                    end
                end
            end
        end
        if not session then return end
        local state = session
        if not asObject(state.wheel) or not asObject(state.ring) or state.pawn ~= pawn:GetAddress() then
            restoreHighlights(state)
            session = nil
            return
        end
        if state.wheel["IsOpen?"] then
            local now = game.gameplay:GetRealTimeSeconds(pawn)
            if not state.refreshAt or now >= state.refreshAt then
                state.refreshAt = now + 0.15
                refresh(state, game, pawn)
                tintHighlights(state)
            end
            if not outlineUnavailable then
                local ok, err = pcall(updateOutline, state)
                if not ok then
                    outlineUnavailable = true
                    pcall(clearOutline, state)
                    print("[GrenadeWheel] Wheel outline unavailable: " .. tostring(err) .. "\n")
                end
            end
            return
        end
        restoreHighlights(state)
        session = nil
        -- Resolve grenade actions once, on close. The game handles any
        -- selection outside our entry list through its own wheel logic.
        local entry = state.entries[state.wheel.SelectedAction]
        if not entry or not settings.showInWeaponWheel() then return end
        if entry.group then
            groupRequest = {pawn = pawn:GetAddress(), key = entry.key}
            local ability = asObject(game.abilities:GetGameplayAbilityComponent(pawn))
            if ability then ability:TryStartAbilitiesByTag({TagName = FName(wheelAbilityTag)}) end
            groupRequest = nil
        else
            draw(game, pawn, entry.key)
        end
    end

    -- A wheel widget change in a game update should leave mouse-wheel cycling available.
    local lastError
    return function(game, pawn)
        local ok, err = pcall(update, game, pawn)
        if not ok then
            pcall(restoreHighlights, session)
            session, groupRequest = nil, nil
            if err ~= lastError then
                lastError = err
                print("[GrenadeWheel] Weapon wheel unavailable: " .. tostring(err) .. "\n")
            end
        end
    end
end
