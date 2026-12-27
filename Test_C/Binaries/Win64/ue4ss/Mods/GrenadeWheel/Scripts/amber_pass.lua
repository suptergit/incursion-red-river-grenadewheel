-- Only the local pawn owns this unbound pass. Its material contains both the
-- projected curve and the radial marker, sharing one scene-color read.
local helpers = require("UEHelpers")
local packageName = "/Game/GrenadeWheel/M_GW_AdaptiveAmber"
local assetName = "M_GW_AdaptiveAmber"
local sampleCount = 25 -- same count as the world position inputs in amber.hlsl
local function loadMaterial(asObject)
    local path = packageName .. "." .. assetName
    local asset = asObject(StaticFindObject(path))
    if asset then return asset end
    -- A mounted mod pak need not appear in the game's original asset registry.
    local ok, result = pcall(function()
        local registry = StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers")
        return registry:GetAsset({PackageName = helpers.FindOrAddFName(packageName),
            AssetName = helpers.FindOrAddFName(assetName)})
    end)
    if ok and asObject(result) then return result end
    return assert(asObject(LoadAsset(path)), "Missing " .. path .. " (check the mod pak)")
end

return function(asObject, defaultObject, transform)
    local pass, instance, activeName, nightVisionName
    local visionSubsystem, activeWorld, lastVisionMode
    local nextVisionLookup = 0
    local names = {}
    local api = {sampleCount=sampleCount}

    local function nightVisionActive(pawn, now)
        local level = asObject(pawn:GetOuter())
        local world = level and asObject(level:GetOuter())
        if not world then return false end

        local worldAddress = world:GetAddress()
        if activeWorld ~= worldAddress then
            activeWorld, visionSubsystem, nextVisionLookup = worldAddress, nil, 0
        end
        visionSubsystem = asObject(visionSubsystem)
        -- This search covers every loaded object. Space out failed attempts.
        if not visionSubsystem and now >= nextVisionLookup then
            nextVisionLookup = now + 2
            for _, object in ipairs(FindAllOf("IRRNightVision_Subsystem") or {}) do
                local subsystem = asObject(object)
                local owner = subsystem and asObject(subsystem:GetOuter())
                if owner and owner:GetAddress() == worldAddress then
                    visionSubsystem = subsystem
                    break
                end
            end
        end
        return visionSubsystem and visionSubsystem:IsInfraredModeEnabledOnPlayer() == true
    end

    function api.hide()
        if asObject(pass) then pass.bEnabled = false end
    end

    function api.destroy()
        api.hide()
        if asObject(pass) then pass:K2_DestroyComponent(pass) end
        pass, instance = nil, nil
    end

    local function setup(pawn)
        api.destroy()
        local parent = loadMaterial(asObject)
        local class = assert(asObject(StaticFindObject("/Script/Engine.PostProcessComponent")))
        pass = assert(asObject(pawn:AddComponentByClass(class, true, transform, false)), "No post process component")
        pass.bEnabled = false
        pass.bUnbound = true
        pass.BlendWeight = 1.0
        local library = defaultObject("/Script/Engine.KismetMaterialLibrary")
        instance = assert(asObject(library:CreateDynamicMaterialInstance(pawn, parent, FName("None"), 0)),
            "No dynamic amber material")
        for i=1,sampleCount do
            names[i] = helpers.FindOrAddFName(("GWPath%02d"):format(i-1))
        end
        activeName = helpers.FindOrAddFName("GWImpactActive")
        nightVisionName = helpers.FindOrAddFName("GWNightVision")
        lastVisionMode = nil
        -- Use our own blendable list. The camera and the game's volumes stay intact.
        pass.Settings.WeightedBlendables.Array = {{Weight = 1.0, Object = instance}}
        local list = pass.Settings.WeightedBlendables.Array
        assert(#list == 1 and asObject(list[1].Object) and list[1].Object:GetAddress() == instance:GetAddress(),
            "Post process material binding failed")
        print("[GrenadeWheel] Adaptive Amber bound: " .. parent:GetFullName() .. "\n")
    end

    function api.show(pawn, samples, hasImpact, now)
        if not asObject(pass) or not asObject(instance) then setup(pawn) end
        for i, point in ipairs(samples) do
            instance:SetVectorParameterValue(names[i], {R=point.X, G=point.Y, B=point.Z, A=1})
        end
        instance:SetScalarParameterValue(activeName, hasImpact and 1 or 0)
        local ok, active = pcall(nightVisionActive, pawn, now)
        local mode = ok and active and 1 or 0
        if mode ~= lastVisionMode then
            instance:SetScalarParameterValue(nightVisionName, mode)
            lastVisionMode = mode
            print("[GrenadeWheel] NVG preview mode: " .. tostring(mode) .. "\n")
        end
        pass.bEnabled = true
    end
    return api
end
