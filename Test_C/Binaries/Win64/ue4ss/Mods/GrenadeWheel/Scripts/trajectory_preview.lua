-- Supply world-space samples to the post-process pass. The shader handles
-- camera motion every frame, even when the predicted path is unchanged.
local stationaryInterval = 0.25
local maxStartDistance = 150 -- cm
local scriptsDirectory = assert(debug.getinfo(1, "S").source:match("^@(.*[/\\])"))
local identity = {
    Translation = {X = 0, Y = 0, Z = 0},
    Rotation = {X = 0, Y = 0, Z = 0, W = 1},
    Scale3D = {X = 1, Y = 1, Z = 1},
}


local function vector(point)
    if point.X == nil and type(point.get) == "function" then point = point:get() end
    return {X = point.X, Y = point.Y, Z = point.Z}
end

local function difference(a, b)
    return {X = a.X - b.X, Y = a.Y - b.Y, Z = a.Z - b.Z}
end

local function distanceSquared(a, b)
    local x, y, z = a.X - b.X, a.Y - b.Y, a.Z - b.Z
    return x * x + y * y + z * z
end

local function interpolate(a, b, t)
    return {X = a.X + (b.X - a.X) * t, Y = a.Y + (b.Y - a.Y) * t, Z = a.Z + (b.Z - a.Z) * t}
end

-- Measured at the release frame, relative to the character capsule in centimetres.
-- The two throw montages release the grenade from different hand positions.
local overarm = {forward = 83.5, right = 0, height = 66.5, pivotHeight = 22}
local underarm = {forward = 60.3, right = 23.3, height = 48.3, pivotHeight = 26.4}

local function releasePosition(pawn, rotation, offsets)
    local yaw, pitch = math.rad(rotation.Yaw), math.rad(rotation.Pitch)
    local handHeight = offsets.height - offsets.pivotHeight
    local horizontal = offsets.forward * math.cos(pitch) - handHeight * math.sin(pitch)
    local height = offsets.pivotHeight + offsets.forward * math.sin(pitch) + handHeight * math.cos(pitch)
    local location = pawn:K2_GetActorLocation()
    return {
        X = location.X + horizontal * math.cos(yaw) - offsets.right * math.sin(yaw),
        Y = location.Y + horizontal * math.sin(yaw) + offsets.right * math.cos(yaw),
        Z = location.Z + height,
    }
end

return function(asObject, defaultObject, settings)
    local amber = dofile(scriptsDirectory .. "amber_pass.lua")(asObject, defaultObject, identity)
    local mathLibrary, gameplay, inventoryLibrary
    local sampleCount = amber.sampleCount
    local heldPhysics
    local pawnAddress
    local aimAbility, aimStage, leftAim, releaseOffsets
    local lastView

    local function hide()
        if lastView then amber.hide() end
        lastView = nil
    end

    -- Bias samples toward the near part, where perspective magnifies bends.
    -- The sweep returns the centre path and a slightly offset surface contact.
    -- Spread that correction smoothly over the visible arc, with zero added
    -- slope at both ends, rather than snapping the final segment sideways.
    local function samplePath(points, impact)
        local distances = {0}
        for i=2,#points do
            distances[i] = distances[i-1] + math.sqrt(distanceSquared(points[i],points[i-1]))
        end
        local total = distances[#points]
        if total < 15 then return nil end
        local first = math.min(total/3, maxStartDistance)
        local correction = impact and difference(impact, points[#points])
        local samples, j = {}, 2
        for i=1,sampleCount do
            local t = (i-1)/(sampleCount-1)
            local progress = t*(0.35+0.65*t)
            local d = first + (total-first)*progress
            while j<#points and distances[j]<d do j=j+1 end
            local span = distances[j]-distances[j-1]
            local point = interpolate(points[j-1],points[j],span>0 and (d-distances[j-1])/span or 1)
            if correction then
                local w = progress*progress*(3-2*progress)
                point.X = point.X + correction.X*w
                point.Y = point.Y + correction.Y*w
                point.Z = point.Z + correction.Z*w
            end
            samples[i] = point
        end
        return samples
    end

    local function update(controller, pawn, ability, now)
        if ability:HasReleasedGrenade() then return hide() end
        if pawnAddress ~= pawn:GetAddress() then
            hide()
            amber.destroy()
            pawnAddress = pawn:GetAddress()
        end
        if aimAbility ~= ability:GetAddress() then
            aimAbility, aimStage, leftAim, heldPhysics = ability:GetAddress(), nil, nil, nil
            releaseOffsets = ability:GetClass():GetFName():ToString() == "SGA_Grenade_Throw_UnderArm_C"
                and underarm or overarm
        end
        local stage = asObject(ability.StageMontage)
        if not stage then return hide() end
        -- Track the first montage as the aiming stage. A stage transition
        -- hides the guide before the release animation takes over.
        aimStage = aimStage or stage:GetAddress()
        if stage:GetAddress() ~= aimStage then leftAim = true end
        if leftAim then return hide() end

        local rotation = controller:GetControlRotation()
        local start = releasePosition(pawn, rotation, releaseOffsets)
        -- Reuse the last collision sweep while aim and release position
        -- remain steady. Camera motion is handled by the material.
        if lastView and now - lastView.at < stationaryInterval
            and distanceSquared(start, lastView.start) < 0.04
            and math.abs(rotation.Pitch - lastView.pitch) < 0.03
            and math.abs(rotation.Yaw - lastView.yaw) < 0.03 then
            return
        end
        local grenade = asObject(ability:FindHeldGrenade())
        if not grenade or grenade:HasAimedThrowTarget() then return hide() end
        lastView = {at = now, start = start, pitch = rotation.Pitch, yaw = rotation.Yaw}

        mathLibrary = mathLibrary or defaultObject("/Script/Engine.KismetMathLibrary")
        gameplay = gameplay or defaultObject("/Script/Engine.GameplayStatics")
        local grenadeClass = asObject(grenade.GrenadeClass)
        local heldActor = asObject(grenade:GetOwner())
        if not grenadeClass or not heldActor then return hide() end
        if not heldPhysics or heldPhysics.component ~= grenade:GetAddress()
            or heldPhysics.throwSpeed ~= ability.ThrowSpeed then
            -- Each grenade class supplies its own prediction settings.
            -- When an inventory stat supplies a fuse, use it for the preview.
            local defaults = grenadeClass:GetCDO()
            local config = defaults:MakePredictionConfig()
            local fuse = config.FuseTime
            local item = grenade:GetContainerItem()
            local definition = item and asObject(item.ItemDefinition)
            if definition then
                local stats = definition.ItemStats
                for index = 1, #stats do
                    local stat = stats[index]
                    local statConfig = asObject(stat.StatItemConfig)
                    if statConfig and statConfig:GetClass():GetFName():ToString() == "U_ExplosionDelay_C" then
                        inventoryLibrary = inventoryLibrary or defaultObject("/Script/Test_C.InventoryFunctionLibrary")
                        local time = inventoryLibrary:GetStatValueByTag(item,
                            {TagName = statConfig.StatTag.TagName})
                        if time > 0 then fuse = time elseif stat.Value > 0 then fuse = stat.Value end
                        break
                    end
                end
            end
            heldPhysics = {component = grenade:GetAddress(), throwSpeed = ability.ThrowSpeed,
                config = config, fuse = fuse, speed = defaults:GetWeightedThrowSpeed(ability.ThrowSpeed)}
        end
        local config, speed = heldPhysics.config, heldPhysics.speed
        local aim = mathLibrary:GetForwardVector(rotation)
        local velocity = {X = aim.X * speed, Y = aim.Y * speed, Z = aim.Z * speed}
        local worldSettings = pawn:GetWorld():K2_GetWorldSettings()
        local gravity = worldSettings.WorldGravityZ
        if gravity == 0 then gravity = worldSettings.bGlobalGravitySet and worldSettings.GlobalGravityZ or -980 end
        local maxTime = config.MaxSimTimeInitial > 0 and config.MaxSimTimeInitial or 4
        if heldPhysics.fuse > 0 then maxTime = math.min(maxTime, heldPhysics.fuse) end

        -- Predict one flight segment using the projectile's launch physics.
        -- The native sweep returns both the center path and the surface contact.
        local hit, path, endpoint = {}, {}, {}
        local hasImpact = gameplay:Blueprint_PredictProjectilePath_ByTraceChannel(pawn, hit, path, endpoint,
            start, velocity, true, config.ProjectileRadius, config.TraceChannel, false, {pawn, heldActor}, 0, 0,
            config.SimFrequency > 0 and config.SimFrequency or 30, maxTime, gravity * config.GravityScale)
        if #path < 2 then return hide() end
        local points = {}
        for index = 1, #path do points[index] = vector(path[index]) end
        local samples = samplePath(points, hasImpact and vector(hit.ImpactPoint) or nil)
        if not samples then return hide() end
        amber.show(pawn, samples, hasImpact, now)
    end

    -- Keep the previous 3D renderer available if the material cannot load.
    -- Try the material again after a respawn or map change, up to three times.
    local fallback, failedPawn
    local retries = 3
    return function(controller, pawn, ability, now)
        if fallback and ability and retries > 0 and pawn:GetAddress() ~= failedPawn then
            fallback()
            fallback, heldPhysics = nil, nil
            retries = retries - 1
        end
        if fallback then return fallback(controller, pawn, ability, now) end
        if not ability or not settings.showTrajectory() then
            aimAbility, aimStage, leftAim, heldPhysics = nil, nil, nil, nil
            return hide()
        end
        local ok, err = pcall(update, controller, pawn, ability, now)
        if not ok then
            print("[GrenadeWheel] Adaptive Amber fallback: " .. tostring(err) .. "\n")
            hide()
            amber.destroy()
            failedPawn = pawn:GetAddress()
            fallback = dofile(scriptsDirectory .. "trajectory_world.lua")(asObject, defaultObject, settings)
            return fallback(controller, pawn, ability, now)
        end
    end
end
