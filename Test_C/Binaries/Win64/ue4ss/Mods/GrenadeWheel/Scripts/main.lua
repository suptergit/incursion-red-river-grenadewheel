-- Coordinate grenade input and equipment through the game's own item actions
-- and abilities. The settings, weapon wheel, and trajectory each have a module.
local UEHelpers = require("UEHelpers")
local scriptsDirectory = assert(debug.getinfo(1, "S").source:match("^@(.*[/\\])"))
local gameplaySettings = dofile(scriptsDirectory .. "gameplay_settings.lua")

local function asObject(value)
    local kind = type(value)
    if kind ~= "userdata" and kind ~= "table" then return nil end
    if type(value.IsValid) == "function" then
        if value:IsValid() then return value end
        return nil
    end
    -- Object arrays can return a UE4SS parameter wrapper instead of a UObject.
    if type(value.type) == "function" then
        local wrapper = value:type()
        if wrapper == "RemoteUnrealParam" or wrapper == "LocalUnrealParam" then
            local object = value:get()
            local objectType = type(object)
            if (objectType == "userdata" or objectType == "table")
                and type(object.IsValid) == "function" and object:IsValid() then
                return object
            end
        end
    end
    return nil
end

local function valid(object)
    return asObject(object) ~= nil
end

local function defaultObject(path)
    return StaticFindObject(path):GetCDO()
end

-- Activate the temporary context immediately. Ignore keys already held so
-- the press that drew the grenade cannot also cycle to the next type.
local inputOptions = {
    bIgnoreAllPressedKeysUntilRelease = true,
    bForceImmediately = true,
    bNotifyUserSettings = false,
}
local wheelKeys = {"MouseScrollUp", "MouseScrollDown", "MouseWheelAxis"}
local assets
local active
local pendingSwitch
local pendingThrow
local observedThrow
local localThrowContext
local previousEquipment
local equipmentPawnAddress
local lastWorldAddress, inMainMenu

local function getAssets()
    -- The game can unload blueprint assets that only Lua refers to.
    if assets and not valid(assets.useGadget) then assets = nil end
    if not assets then
        local useGadget = LoadAsset(
            "/Game/Blueprints/InventorySystem/Objects/ItemActions/IA_UseGadget.IA_UseGadget_C")
        assert(valid(useGadget), "IA_UseGadget could not be loaded")
        assets = {
            useGadget = useGadget:GetCDO(),
            inventory = defaultObject("/Script/Test_C.InventoryFunctionLibrary"),
            abilities = defaultObject("/Script/Test_C.AbilitySystemFunctionLibrary"),
            throwClass = StaticFindObject("/Script/Test_C.SimpleGameplayAbility_ThrowGrenade"),
            gameplay = defaultObject("/Script/Engine.GameplayStatics"),
            subsystems = defaultObject("/Script/Engine.SubsystemBlueprintLibrary"),
            inputSubsystem = StaticFindObject("/Script/EnhancedInput.EnhancedInputLocalPlayerSubsystem"),
            mappingClass = StaticFindObject("/Script/EnhancedInput.InputMappingContext"),
            actionClass = StaticFindObject("/Script/EnhancedInput.InputAction"),
            pressedClass = StaticFindObject("/Script/EnhancedInput.InputTriggerPressed"),
            quickGrenadeAction = LoadAsset(
                "/Game/Blueprints/InputSystem/InputActions/IA_QuickGrenade.IA_QuickGrenade"),
        }
    end
    return assets
end

local function clearWheel()
    if active and valid(active.subsystem) and valid(active.context) then
        active.subsystem:RemoveMappingContext(active.context, inputOptions)
    end
    active = nil
end

-- Read Enhanced Input’s effective bindings, including player remaps.
local function getGrenadeKeys(action, playerInput)
    local keys = {}
    if not valid(action) then return keys end
    local mappings = playerInput.EnhancedActionMappings
    if not mappings then return keys end
    for index = 1, #mappings do
        local mapping = mappings[index]
        local mapped = asObject(mapping.Action)
        if mapped and mapped:GetAddress() == action:GetAddress() then
            local name = mapping.Key.KeyName:ToString()
            if name ~= "None" then keys[name] = true end
        end
    end
    return keys
end

-- This higher-priority mapping exists only while a grenade is held. Remove
-- it on exit so normal weapon, menu and camera input is restored.
local function captureWheel(game, controller, playerInput)
    local subsystem = game.subsystems:GetLocalPlayerSubSystemFromPlayerController(
        controller, game.inputSubsystem)
    if not valid(subsystem) then return end

    local context = StaticConstructObject(game.mappingClass, subsystem)
    local actions = {}
    local function newAction()
        local action = StaticConstructObject(game.actionClass, context)
        action.bConsumeInput = true
        action.bConsumesActionAndAxisMappings = true
        action.TriggerEventsThatConsumeLegacyKeys = 1  -- Triggered.
        action.bTriggerWhenPaused = false
        return action
    end
    local grenadeKeys = getGrenadeKeys(game.quickGrenadeAction, playerInput)
    for index, key in ipairs(wheelKeys) do
        local action = newAction()
        if key == "MouseWheelAxis" then
            action.ValueType = 1  -- Axis1D. Also consume bindings that use the combined wheel axis.
        end
        if not grenadeKeys[key] then context:MapKey(action, {KeyName = FName(key)}) end
        actions[index] = action
    end

    local quickAction
    if next(grenadeKeys) then
        quickAction = newAction()
        quickAction.Triggers = {StaticConstructObject(game.pressedClass, quickAction)}
        for key in pairs(grenadeKeys) do
            context:MapKey(quickAction, {KeyName = FName(key)})
        end
    end

    active = {
        controllerAddress = controller:GetAddress(),
        subsystem = subsystem,
        context = context,
        actions = actions,
        times = {0, 0},
        quickAction = quickAction,
        quickTime = 0,
    }
    subsystem:AddMappingContext(context, 100000, inputOptions)
end

-- Action instances retain their last trigger time. Count each trigger once.
local function readWheel(playerInput)
    local instances = playerInput.ActionInstanceData
    local direction = 0
    for index, step in ipairs({-1, 1}) do
        local action = active.actions[index]
        if instances:Contains(action) then
            local time = instances:Find(action):get().LastTriggeredWorldTime
            if time ~= active.times[index] then
                active.times[index] = time
                if time > 0 then direction = direction + step end
            end
        end
    end
    if active.quickAction and instances:Contains(active.quickAction) then
        local time = instances:Find(active.quickAction):get().LastTriggeredWorldTime
        local pressed = time > 0 and time ~= active.quickTime
        active.quickTime = time
        if pressed then return 1 end
    end
    return direction
end

local function itemTag(item)
    local definition = asObject(item.ItemDefinition)
    if definition then return definition.ItemIdentifier.TagName:ToString() end
end

local function grenadeType(item)
    local tag = itemTag(item)
    if tag and tag:lower():match("^inventory%.items%.grenades%.") then return tag end
end

local function getInventory(game, pawn)
    local inventory = game.inventory:GetInventoryComponent(pawn)
    if not valid(inventory) then
        inventory = game.inventory:GetPlayerInventoryComponent(pawn)
    end
    if valid(inventory) then return inventory end
end

-- Copy the GUID out of the reflected struct before the inventory can change.
local function copyItemId(item)
    local id = item.ItemUID
    return {A = id.A, B = id.B, C = id.C, D = id.D}
end

local function getThrowAbility(game, pawn)
    local component = asObject(game.abilities:GetGameplayAbilityComponent(pawn))
    if not component then return nil, false end
    local abilities = component.ActiveAbilities or component:GetActiveAbilities()
    if not abilities then return nil, false end
    for index = 1, #abilities do
        local ability = asObject(abilities[index])
        if ability and ability:IsA(game.throwClass) then return ability, true end
    end
    return nil, true
end

local function isThrowing(game, pawn)
    local ability, componentFound = getThrowAbility(game, pawn)
    return ability ~= nil or not componentFound
end

local function sameItemId(first, second)
    return first.A == second.A and first.B == second.B and first.C == second.C and first.D == second.D
end

local function guidKey(id)
    if id.A ~= 0 or id.B ~= 0 or id.C ~= 0 or id.D ~= 0 then
        return ("%x/%x/%x/%x"):format(id.A, id.B, id.C, id.D)
    end
end

local function quickGrenades(inventory)
    -- Read fresh inventory data so transfers in the inventory take effect.
    -- The native grenade action starts at main-container indices 4 and 5
    -- (zero-based). Block other main roots when following nested containers.
    local roots = inventory.MainContainerUIDs
    local allowed, blocked = {}, {}
    for index = 1, #roots do
        local key = guidKey(roots[index])
        if key then
            if index == 5 or index == 6 then
                allowed[#allowed + 1] = key
            else
                blocked[key] = true
            end
        end
    end

    local containersById = {}
    local containers = inventory.MainContainers
    for index = 1, #containers do
        local container = containers[index]
        local key = guidKey(container.MainContainerUID)
        if key then containersById[key] = container end
    end

    local items, visited = {}, {}
    local function collect(key)
        local container = key and containersById[key]
        if not container or visited[key] or blocked[key] then return end
        visited[key] = true
        local contents = container.ContainerItems
        for index = 1, #contents do
            local item = contents[index]
            local tag = itemTag(item)
            if tag then
                local category = tag:lower()
                if category:match("^inventory%.items%.grenades%.") and item.Count > 0 then
                    items[#items + 1] = item
                elseif not category:match("^inventory%.items%.gear%.backpack[%. ]") then
                    -- The equipped rig's storage is keyed by the rig item's GUID.
                    collect(guidKey(item.ItemUID))
                end
            end
        end
    end
    for _, key in ipairs(allowed) do collect(key) end
    return items
end

local function drawFromWeaponWheel(game, pawn, kind)
    local equipment = asObject(game.inventory:GetEquipmentComponent(pawn))
    if not equipment or equipment:IsSwapping() or equipment:IsHandsLocked() or isThrowing(game, pawn) then return end
    local inventory = getInventory(game, pawn)
    if not inventory then return end
    for _, item in ipairs(quickGrenades(inventory)) do
        if grenadeType(item) == kind then
            game.useGadget:Execute(pawn, nil, item)
            return
        end
    end
end

local updateWeaponWheel = dofile(scriptsDirectory .. "weapon_wheel.lua")(
    asObject, defaultObject, gameplaySettings, getInventory, quickGrenades, grenadeType, drawFromWeaponWheel)

local updateTrajectory = dofile(scriptsDirectory .. "trajectory_preview.lua")(
    asObject, defaultObject, gameplaySettings)

local function finishReleasedThrow(ability, request)
    -- Exit the throw notify before finishing the ability. Its normal finish
    -- path can then hand off to the queued draw on the next game frame.
    ExecuteInGameThreadAfterFrames(1, function()
        if observedThrow == request and valid(ability) and ability:HasReleasedGrenade()
            and ability:IsAbilityActive() then
            ability:FinishAbility(true)
        end
    end)
end

-- Resolve the remembered equipment by GUID because the item may have moved
-- to another slot while the player was holding grenades.
local function previousEquipmentSlot(context)
    if not previousEquipment or equipmentPawnAddress ~= context.pawnAddress then return end
    local slots = context.equipment.LocEquipmentData
    for index = 1, #slots do
        local data = slots[index]
        if data.Item and itemTag(data.Item) and sameItemId(data.Item.ItemUID, previousEquipment) then
            local name = data.Slot.TagName:ToString()
            if name ~= "None" then return name end
        end
    end
end

local function queueDirectDraw(ability, context, request, item)
    if request.grenadeSlot == "None" then return false end

    local equipment = context.equipment
    local slot = {TagName = FName(request.grenadeSlot)}
    if not equipment:TryEquipProvisionalItemToSlot(item, slot) then return false end

    -- Queue the draw while the throw owns the hands, and skip the empty-hand holster.
    if equipment:K2_RequestSwap(slot, true) < 0 then
        equipment:TryUnEquipProvisionalItemFromSlot(slot)
        return false
    end

    finishReleasedThrow(ability, request)
    return true
end

local nextAfterThrow

-- Snapshot the held grenade before release. A canceled throw must leave
-- both the current grenade and the previous equipment alone.
local function observeThrow(ability, context, heldItem)
    local address = ability:GetAddress()
    if not observedThrow or observedThrow.abilityAddress ~= address then
        local kind = heldItem and grenadeType(heldItem)
        if not kind or ability:HasReleasedGrenade() then return end
        observedThrow = {
            abilityAddress = address,
            pawnAddress = context.pawn:GetAddress(),
            kind = kind,
            itemId = copyItemId(heldItem),
            priorCount = heldItem.Count,
            grenadeSlot = context.equipment.LocEquippedItem.Slot.TagName:ToString(),
        }
    end
    if not observedThrow.released and ability:HasReleasedGrenade() then
        observedThrow.released = true
        if context.equipment:IsSwapQueued(false) then return end
        local item
        if gameplaySettings.shouldDrawNext() then
            local inventory = getInventory(context.game, context.pawn)
            item = inventory and nextAfterThrow(inventory, observedThrow)
        end
        local previousSlot = previousEquipmentSlot(context)
        if not item then
            if previousSlot and context.equipment:K2_RequestSwap({TagName = FName(previousSlot)}, true) >= 0 then
                finishReleasedThrow(ability, observedThrow)
            end
        elseif not queueDirectDraw(ability, context, observedThrow, item) then
            pendingThrow = observedThrow
            pendingThrow.deadline = context.game.gameplay:GetRealTimeSeconds(context.pawn) + 10
            if ability.bReturnToPreviousSlot then
                previousSlot = previousSlot or context.equipment.PreviousSlot.TagName:ToString()
                pendingThrow.previousSlot = previousSlot
                pendingThrow.ability = ability
                ability.bReturnToPreviousSlot = false
            end
        end
    end
end

-- Prefer another grenade of the thrown type. The original stack becomes
-- eligible after its count drops, so the thrown item cannot be redrawn.
nextAfterThrow = function(inventory, request)
    local after, first
    local items = quickGrenades(inventory)
    for index = 1, #items do
        local item = items[index]
        local kind = grenadeType(item)
        if kind and item.Count > 0 then
            if kind == request.kind then
                if not sameItemId(item.ItemUID, request.itemId) or item.Count < request.priorCount then
                    return item
                end
            else
                if not first or kind < first.kind then first = {kind = kind, item = item} end
                if kind > request.kind and (not after or kind < after.kind) then
                    after = {kind = kind, item = item}
                end
            end
        end
    end
    local different = after or first
    return different and different.item
end

local function clearThrowRequest()
    local request = pendingThrow
    pendingThrow = nil
    if request and valid(request.ability) then request.ability.bReturnToPreviousSlot = true end
end

-- Fallback when a draw cannot be queued during the throw. Wait for the
-- equipment component and yield to any player-initiated swap.
local function finishThrow(game, pawn, equipment, heldItem, ability)
    local request = pendingThrow
    if not request then return end
    if not valid(equipment) or request.pawnAddress ~= pawn:GetAddress() or equipment:IsSwapQueued(false) then
        clearThrowRequest()
        return
    end

    local expired = game.gameplay:GetRealTimeSeconds(pawn) >= request.deadline
    if not expired and (ability or equipment:IsSwapping() or equipment:IsSwapQueued(true)
        or equipment:IsHandsLocked()) then return end

    clearThrowRequest()
    local heldType = heldItem and grenadeType(heldItem)
    if heldType and not sameItemId(heldItem.ItemUID, request.itemId) then return end
    local inventory = getInventory(game, pawn)
    local item = not expired and inventory and nextAfterThrow(inventory, request)
    if item then
        game.useGadget:Execute(pawn, nil, item)
    elseif request.previousSlot and request.previousSlot ~= "None" then
        equipment:K2_RequestSwap({TagName = FName(request.previousSlot)}, false)
    end
end

local function observeThrowCallback(parameter)
    local context = localThrowContext
    if not context or not valid(context.pawn) or not valid(context.equipment) then return end
    local ability = asObject(parameter)
    if not ability then return end
    local instigator = asObject(ability.Instigator)
    if instigator and instigator:GetAddress() == context.pawn:GetAddress() then
        observeThrow(ability, context, context.equipment.LocEquippedItem.Item)
    end
end

-- Complete a manual switch only once the game has finished holstering.
local function finishSwitch(game, pawn, equipment, heldItem)
    local request = pendingSwitch
    if not request then return end
    if not valid(equipment) or request.pawnAddress ~= pawn:GetAddress()
        or game.gameplay:GetRealTimeSeconds(pawn) >= request.deadline then
        pendingSwitch = nil
        return
    end

    if equipment:IsSwapping() or (request.afterMenu and equipment:IsHandsLocked()) then return end
    pendingSwitch = nil
    if valid(heldItem.ItemDefinition) or equipment:IsSwapQueued(true)
        or equipment:IsHandsLocked() or isThrowing(game, pawn) then
        return
    end

    -- Recheck the quick-draw slots after holstering in case the item moved.
    local inventory = getInventory(game, pawn)
    if not inventory then return end
    local items = quickGrenades(inventory)
    for index = 1, #items do
        local item = items[index]
        if sameItemId(item.ItemUID, request.itemId) and grenadeType(item) == request.kind and item.Count > 0 then
            game.useGadget:Execute(pawn, nil, item)
            return
        end
    end
end

-- Cycle unique types in stable order. Keep the current type in the list
-- even when the item in hand is no longer listed in quick storage.
local function switchGrenade(game, pawn, equipment, current, step)
    if pendingSwitch or equipment:IsSwapping() or equipment:IsSwapQueued(true)
        or equipment:IsHandsLocked() or isThrowing(game, pawn) then return end
    local inventory = getInventory(game, pawn)
    if not inventory then return end

    local choices, itemsByType = {current}, {}
    local items = quickGrenades(inventory)
    for index = 1, #items do
        local item = items[index]
        local kind = grenadeType(item)
        if kind and kind ~= current and item.Count > 0 and not itemsByType[kind] then
            choices[#choices + 1] = kind
            itemsByType[kind] = item
        end
    end
    if #choices < 2 then return end

    table.sort(choices)
    for index, kind in ipairs(choices) do
        if kind == current then
            local nextIndex = (index - 1 + step) % #choices + 1
            local nextType = choices[nextIndex]
            local itemId = copyItemId(itemsByType[nextType])
            -- Let the equipment component play its usual holster montage.
            local requestId = equipment:K2_RequestHolster(false)
            if requestId >= 0 then
                pendingSwitch = {
                    pawnAddress = pawn:GetAddress(),
                    itemId = itemId,
                    kind = nextType,
                    deadline = game.gameplay:GetRealTimeSeconds(pawn) + 5,
                }
            end
            return
        end
    end
end

local function clearPending()
    updateTrajectory()
    pendingSwitch = nil
    clearThrowRequest()
    observedThrow = nil
    localThrowContext = nil
end

-- The holster may already be under way when a menu opens. Keep the requested
-- grenade so closing the menu does not leave the player empty-handed.
local function suspendForMenu(now)
    local request = pendingSwitch
    clearPending()
    if request then
        request.deadline = now + 5
        request.afterMenu = true
        pendingSwitch = request
    end
end

-- Run on the game thread. Suspend input capture in menus and reset
-- equipment history when the controlled pawn changes.
local function update()
    local viewport = UEHelpers.GetGameViewportClient()
    if not valid(viewport) then
        clearPending()
        clearWheel()
        return
    end
    local world = asObject(viewport:GetWorld())
    if not world then return end
    local worldAddress = world:GetAddress()
    if worldAddress ~= lastWorldAddress then
        lastWorldAddress = worldAddress
        inMainMenu = world:GetFullName():find("/Game/Maps/Gameplay/LVL_Menu.", 1, true) ~= nil
        clearPending()
        clearWheel()
        assets = nil
    end
    if inMainMenu then return end

    local game = getAssets()
    local controller = game.gameplay:GetPlayerController(viewport, 0)
    -- The attachment wheel can own the cursor. Update it before suspending
    -- grenade input and trajectory updates for menus or paused gameplay.
    if valid(controller) then
        local wheelPawn = asObject(controller:K2_GetPawn())
        if wheelPawn then updateWeaponWheel(game, wheelPawn) end
    end
    if not valid(controller) then
        clearPending()
        clearWheel()
        return
    end
    if controller.bShowMouseCursor or game.gameplay:IsGamePaused(viewport) then
        suspendForMenu(game.gameplay:GetRealTimeSeconds(viewport))
        clearWheel()
        return
    end

    local pawn = controller:K2_GetPawn()
    local input = controller.PlayerInput
    if not valid(pawn) or not valid(input) or not input.ActionInstanceData then
        clearPending()
        clearWheel()
        return
    end
    local equipment = game.inventory:GetEquipmentComponent(pawn)
    local heldItem = valid(equipment) and equipment.LocEquippedItem.Item
    local current = heldItem and grenadeType(heldItem)
    local pawnAddress = pawn:GetAddress()
    if equipmentPawnAddress ~= pawnAddress then
        equipmentPawnAddress = pawnAddress
        previousEquipment = nil
    end
    if heldItem and not current and itemTag(heldItem) then
        previousEquipment = copyItemId(heldItem)
    end
    if localThrowContext and localThrowContext.pawnAddress ~= pawnAddress then clearPending() end
    local ability
    if current or observedThrow or pendingThrow then
        ability = getThrowAbility(game, pawn)
    end
    if valid(equipment) then
        localThrowContext = {game = game, pawn = pawn, pawnAddress = pawnAddress, equipment = equipment}
        if ability then
            observeThrow(ability, localThrowContext, heldItem)
        else
            observedThrow = nil
        end
    else
        localThrowContext = nil
    end
    if current and ability and gameplaySettings.showTrajectory() then
        updateTrajectory(controller, pawn, ability, game.gameplay:GetRealTimeSeconds(pawn))
    else
        updateTrajectory()
    end
    finishThrow(game, pawn, equipment, heldItem, ability)
    finishSwitch(game, pawn, equipment, heldItem)
    if not current then
        clearWheel()
        return
    end

    if active and controller:GetAddress() ~= active.controllerAddress then clearWheel() end
    if not active then captureWheel(game, controller, input); return end
    local step = readWheel(input)
    if step ~= 0 then switchGrenade(game, pawn, equipment, current, step) end
end

assert(EngineTickAvailable, "[GrenadeWheel] UE4SS EngineTick is unavailable")
local throwClassPath = "/Script/Test_C.SimpleGameplayAbility_ThrowGrenade:"
local function onThrowEvent(parameter)
    local ok, err = pcall(observeThrowCallback, parameter)
    if not ok then print("[GrenadeWheel] Throw observation failed: " .. tostring(err) .. "\n") end
end
-- The hooks catch release and completion between ticks. observeThrow handles
-- each confirmed release once, even when both hooks and the tick see it.
RegisterHook(throwClassPath .. "OnThrowNotify", onThrowEvent, onThrowEvent)
RegisterHook(throwClassPath .. "OnThrowCompleted", onThrowEvent, onThrowEvent)
local lastError
LoopInGameThreadAfterFrames(1, function()
    local ok, err = xpcall(update, debug.traceback)
    if not ok then
        clearPending()
        local restored, restoreError = pcall(clearWheel)
        if err ~= lastError then
            lastError = err
            print("[GrenadeWheel] Update skipped: " .. tostring(err) .. "\n")
            if not restored then print("[GrenadeWheel] Failed to release input: " .. tostring(restoreError) .. "\n") end
        end
    end
end)

-- Test build: record which thread delivers the object notifications.
local reportedThreads = {}
local function reportThread(source)
    if type(IsInGameThread) ~= "function" then return end
    local key = source .. " notification on game thread: " .. tostring(IsInGameThread())
    if reportedThreads[key] then return end
    reportedThreads[key] = true
    print("[GrenadeWheel] " .. key .. "\n")
end
gameplaySettings.install(asObject, defaultObject, reportThread)
dofile(scriptsDirectory .. "grenade_physics.lua")(asObject, defaultObject, gameplaySettings, reportThread)
print("[GrenadeWheel] 1.12.1-test loaded\n")
