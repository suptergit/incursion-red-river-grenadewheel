-- Predict the first part of the grenade's flight and draw it in world space.
-- Distances and base radii are in centimetres. The stationary interval is in seconds.
local sampleCount = 32
local capSegments = 8
local stationaryInterval = 0.25
local maxStartDistance = 150
local startRadius = 3
local endWidthScale = 0.72
local glowRadius = 12.5
local lineBrightness = 2.6
-- Warm orange amber in linear color. Keep green and blue low enough
-- that the core retains its hue as the scene tone mapper brightens it.
local coreColor = {R = 9, G = 2.25, B = 0.2, A = 1}
local impactBrightness = 4
local materialPath = "/Engine/EngineMaterials/Widget3DPassThrough_Translucent.Widget3DPassThrough_Translucent"
local coreMaterialPath = "/Engine/EngineMaterials/EmissiveMeshMaterial.EmissiveMeshMaterial"
local lineMaterialPath = "/Engine/EngineMaterials/Widget3DPassThrough_Translucent_OneSided.Widget3DPassThrough_Translucent_OneSided"
local scriptsDirectory = assert(debug.getinfo(1, "S").source:match("^@(.*[/\\])"))
local transparent = {R = 0, G = 0, B = 0, A = 0}
local glowUV = {{X = 0, Y = 0}, {X = 1, Y = 0}, {X = 1, Y = 1}, {X = 0, Y = 1}}
local glowTriangles = {0, 1, 2, 0, 2, 1, 0, 2, 3, 0, 3, 2}
local glowCorners = {{X = -1, Y = -1}, {X = 1, Y = -1}, {X = 1, Y = 1}, {X = -1, Y = 1}}
local identity = {
    Translation = {X = 0, Y = 0, Z = 0},
    Rotation = {X = 0, Y = 0, Z = 0, W = 1},
    Scale3D = {X = 1, Y = 1, Z = 1},
}
local empty = {}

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
    local mathLibrary, gameplay, inventoryLibrary, meshClass, material, lineMaterial
    local coreMaterial, coreVertices = nil, {}
    local heldPhysics
    local preview, pawnAddress, origin
    local aimAbility, aimStage, leftAim, releaseOffsets
    local visible, lastError
    local lastView, samples, impactNormal
    local vertices, uv, triangles = {}, {}, {}
    local glowVertices = {{}, {}, {}, {}}
    local glowCreated, glowVisible
    local lineTexture, glowTexture
    local lastCameraRotation

    local function triangle(a, b, c)
        for _, index in ipairs({a, b, c, a, c, b}) do
            triangles[#triangles + 1] = index - 1
        end
    end

    for index = 1, sampleCount do
        -- The middle half of the texture contains the straight cross-section.
        local u = 0.25 + 0.5 * (index - 1) / (sampleCount - 1)
        uv[2 * index - 1], uv[2 * index] = {X = u, Y = 0}, {X = u, Y = 1}
        if index < sampleCount then
            local left = index * 2 - 1
            triangle(left, left + 1, left + 2)
            triangle(left + 1, left + 3, left + 2)
        end
    end
    for cap, sampleIndex in ipairs({1, sampleCount}) do
        local center = 2 * sampleCount + (cap - 1) * capSegments + 1
        local left = sampleIndex * 2 - 1
        local u = uv[left].X
        local direction = cap == 1 and -1 or 1
        uv[center] = {X = u, Y = 0.5}
        local previous = left
        for step = 1, capSegments do
            local nextVertex = step == capSegments and left + 1 or center + step
            if step < capSegments then
                local angle = math.pi * step / capSegments
                uv[nextVertex] = {X = u + direction * 0.25 * math.sin(angle), Y = 0.5 - 0.5 * math.cos(angle)}
            end
            triangle(center, previous, nextVertex)
            previous = nextVertex
        end
    end
    local function createSection(slot, positions, indices, coordinates, sourceMaterial, texture, brightness)
        preview:CreateMeshSection_LinearColor(slot, positions, indices, empty, coordinates,
            empty, empty, empty, empty, empty, false, false)
        local instance = asObject(preview:CreateDynamicMaterialInstance(slot, sourceMaterial, FName("None")))
        if not instance then error("Could not create the trajectory material instance") end
        -- Reuse the game's translucent widget material on the mesh. The
        -- imported PNG supplies the color and alpha without a render target.
        -- The line texture has a nearly opaque core and a graded edge.
        instance:SetTextureParameterValue(FName("SlateUI"), texture)
        instance:SetVectorParameterValue(FName("BackColor"), transparent)
        instance:SetVectorParameterValue(FName("TintColorAndOpacity"), {R = brightness, G = brightness, B = brightness, A = 1})
        instance:SetScalarParameterValue(FName("OpacityFromTexture"), 1)
        return instance
    end

    local function hide()
        if visible and asObject(preview) then preview:SetVisibility(false, false) end
        visible, lastView, samples, lastCameraRotation, impactNormal = false, nil, nil, nil, nil
    end

    -- The engine steps by time. Resample by distance for an even ribbon and
    -- measure its starting offset along the predicted arc.
    local function samplePath(points, impact)
        local distances = {0}
        for index = 2, #points do
            distances[index] = distances[index - 1] + math.sqrt(distanceSquared(points[index], points[index - 1]))
        end
        local total = distances[#points]
        if total < 15 then return hide() end

        local firstDistance = math.min(total / 3, maxStartDistance)
        local lastDistance = total
        samples = samples or {}
        local sample = 2
        local radius = math.min(startRadius, (lastDistance - firstDistance) * 0.02)
        for index = 1, sampleCount do
            local progress = (index - 1) / (sampleCount - 1)
            local distance = firstDistance + (lastDistance - firstDistance) * progress
            while sample < #points and distances[sample] < distance do sample = sample + 1 end
            local a, b = points[sample - 1], points[sample]
            local span = distances[sample] - distances[sample - 1]
            local point = span > 0 and interpolate(a, b, (distance - distances[sample - 1]) / span) or b
            samples[index] = point
        end

        if impact then samples[sampleCount] = impact end
        return radius
    end

    local function drawImpactGlow(depth)
        if not impactNormal then
            if glowVisible then preview:SetMeshSectionVisible(1, false); glowVisible = false end
            return
        end

        -- Lay the glow texture on the impact surface and retain normal depth occlusion.
        local normal = impactNormal
        local reference = math.abs(normal.Z) > 0.9 and {X = 1, Y = 0, Z = 0} or {X = 0, Y = 0, Z = 1}
        local horizontal = vector(mathLibrary:Normal(mathLibrary:Cross_VectorVector(reference, normal), 0.0001))
        local vertical = vector(mathLibrary:Cross_VectorVector(normal, horizontal))
        local center = difference(samples[sampleCount], origin)
        center.X, center.Y, center.Z = center.X + normal.X * 0.7, center.Y + normal.Y * 0.7, center.Z + normal.Z * 0.7
        local radius = glowRadius * math.max(1, depth / 500)
        for index, corner in ipairs(glowCorners) do
            local vertex = glowVertices[index]
            vertex.X = center.X + radius * (horizontal.X * corner.X + vertical.X * corner.Y)
            vertex.Y = center.Y + radius * (horizontal.Y * corner.X + vertical.Y * corner.Y)
            vertex.Z = center.Z + radius * (horizontal.Z * corner.X + vertical.Z * corner.Y)
        end
        if glowCreated then
            preview:UpdateMeshSection_LinearColor(1, glowVertices, empty, glowUV,
                empty, empty, empty, empty, empty, false)
            if not glowVisible then preview:SetMeshSectionVisible(1, true) end
        else
            createSection(1, glowVertices, glowTriangles, glowUV, material, glowTexture, impactBrightness)
        end
        glowCreated, glowVisible = true, true
    end

    local lineRadius
    local function draw(pawn, camera, cameraRotation)
        if not samples then return end
        lastCameraRotation = {Pitch = cameraRotation.Pitch, Yaw = cameraRotation.Yaw, Roll = cameraRotation.Roll}
        local right = vector(mathLibrary:GetRightVector(cameraRotation))
        local up = vector(mathLibrary:GetUpVector(cameraRotation))
        local forward = vector(mathLibrary:GetForwardVector(cameraRotation))
        local cameraLocation = vector(camera:GetCameraLocation())
        local createPreview = not asObject(preview)
        if createPreview then origin = vector(pawn:K2_GetActorLocation()) end

        local function dot(a, b)
            return a.X * b.X + a.Y * b.Y + a.Z * b.Z
        end

        -- Compute the ribbon's tangent in camera projection so its edges
        -- stay perpendicular to the visible curve as the camera moves.
        local projected = {}
        for index, point in ipairs(samples) do
            local relative = difference(point, cameraLocation)
            local depth = math.max(1, dot(relative, forward))
            projected[index] = {X = dot(relative, right) / depth, Y = dot(relative, up) / depth, depth = depth}
        end

        local tangentX, tangentY = 1, 0
        local capIndex = 2 * sampleCount + 1
        for index, point in ipairs(samples) do
            local previous = projected[math.max(1, index - 1)]
            local following = projected[math.min(sampleCount, index + 1)]
            local dx, dy = following.X - previous.X, following.Y - previous.Y
            local length = math.sqrt(dx * dx + dy * dy)
            if length > 0.000001 then tangentX, tangentY = dx / length, dy / length end
            local center = difference(point, origin)
            -- Scale with depth to keep distant parts of the ribbon visible.
            local progress = (index - 1) / (sampleCount - 1)
            local widthScale = 1 + (endWidthScale - 1) * progress
            local radius = lineRadius * widthScale * math.max(1, projected[index].depth / 500)
            local function placeVertex(vertexIndex, x, y)
                vertices[vertexIndex] = {
                    X = center.X + radius * (right.X * x + up.X * y),
                    Y = center.Y + radius * (right.Y * x + up.Y * y),
                    Z = center.Z + radius * (right.Z * x + up.Z * y),
                }
                -- Fit the opaque core inside the existing feathered ribbon.
                local coreRadius = radius * 0.43
                coreVertices[vertexIndex] = {
                    X = center.X + coreRadius * (right.X * x + up.X * y),
                    Y = center.Y + coreRadius * (right.Y * x + up.Y * y),
                    Z = center.Z + coreRadius * (right.Z * x + up.Z * y),
                }

            end
            placeVertex(index * 2 - 1, -tangentY, tangentX)
            placeVertex(index * 2, tangentY, -tangentX)
            if index == 1 or index == sampleCount then
                local direction = index == 1 and -1 or 1
                placeVertex(capIndex, 0, 0)
                for step = 1, capSegments - 1 do
                    local angle = math.pi * step / capSegments
                    local along = math.sin(angle) * direction
                    local across = math.cos(angle)
                    placeVertex(capIndex + step,
                        tangentX * along - tangentY * across,
                        tangentY * along + tangentX * across)
                end
                capIndex = capIndex + capSegments
            end
        end

        if createPreview then
            -- Reuse one mesh component for the ribbon, its end caps and the impact glow.
            -- It has no collision, shadows, render target or Slate widgets.
            local component = asObject(pawn:AddComponentByClass(meshClass, true, identity, false))
            if not component then return hide() end
            component:SetAbsolute(true, true, true)
            component:K2_SetWorldLocation(origin, false, {}, true)
            component:SetCastShadow(false)
            component:SetEmissiveLightSource(false)
            component:SetAffectDynamicIndirectLighting(false)
            component:SetAffectDistanceFieldLighting(false)
            component:SetVisibleInRayTracing(false)
            component:SetCollisionEnabled(0)
            component:SetGenerateOverlapEvents(false)
            component:SetVisibility(false, false)
            preview = component
            glowCreated, glowVisible = false, false
        end
        if createPreview then
            local source = asObject(StaticFindObject(coreMaterialPath)) or asObject(LoadAsset(coreMaterialPath))
            if source then
                preview:CreateMeshSection_LinearColor(0, coreVertices, triangles, empty,
                    uv, empty, empty, empty, empty, empty, false, false)
                coreMaterial = asObject(preview:CreateDynamicMaterialInstance(0, source, FName("None")))
            end
            if coreMaterial then
                -- Let scene bloom soften the edge. A translucent ribbon over
                -- bright backgrounds can leave a dark outline around the core.
                coreMaterial:SetVectorParameterValue(FName("Color"), coreColor)
            else
                print("[GrenadeWheel] Emissive trajectory core unavailable; using the ribbon\n")
                createSection(0, vertices, triangles, uv, lineMaterial, lineTexture, lineBrightness)
            end
        else
            local lineVertices = coreMaterial and coreVertices or vertices
            preview:UpdateMeshSection_LinearColor(0, lineVertices, empty, uv, empty, empty, empty, empty, empty, false)
        end
        drawImpactGlow(projected[sampleCount].depth)
        if not visible then preview:SetVisibility(true, false); visible = true end
    end

    local function update(controller, pawn, ability, now)
        if ability:HasReleasedGrenade() then return hide() end
        if pawnAddress ~= pawn:GetAddress() then
            hide()
            if asObject(preview) then preview:K2_DestroyComponent(preview) end
            preview, coreMaterial, pawnAddress = nil, nil, pawn:GetAddress()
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

        local camera = asObject(controller.PlayerCameraManager)
        if not camera then return hide() end
        local cameraRotation = camera:GetCameraRotation()
        local rotation = controller:GetControlRotation()
        local start = releasePosition(pawn, rotation, releaseOffsets)
        -- Reuse the last collision sweep while aim and release position
        -- remain steady. Camera sway only needs to reorient the ribbon.
        if lastView and now - lastView.at < stationaryInterval
            and distanceSquared(start, lastView.start) < 0.04
            and math.abs(rotation.Pitch - lastView.pitch) < 0.03
            and math.abs(rotation.Yaw - lastView.yaw) < 0.03 then
            if lastCameraRotation and (math.abs(cameraRotation.Pitch - lastCameraRotation.Pitch) >= 0.05
                or math.abs(cameraRotation.Yaw - lastCameraRotation.Yaw) >= 0.05
                or math.abs(cameraRotation.Roll - lastCameraRotation.Roll) >= 0.05) then
                draw(pawn, camera, cameraRotation)
            end
            return
        end
        local grenade = asObject(ability:FindHeldGrenade())
        if not grenade or grenade:HasAimedThrowTarget() then return hide() end
        lastView = {at = now, start = start, pitch = rotation.Pitch, yaw = rotation.Yaw}

        mathLibrary = mathLibrary or defaultObject("/Script/Engine.KismetMathLibrary")
        gameplay = gameplay or defaultObject("/Script/Engine.GameplayStatics")
        meshClass = meshClass or asObject(StaticFindObject("/Script/ProceduralMeshComponent.ProceduralMeshComponent"))
        material = material or asObject(StaticFindObject(materialPath)) or asObject(LoadAsset(materialPath))
        lineMaterial = lineMaterial or asObject(StaticFindObject(lineMaterialPath)) or asObject(LoadAsset(lineMaterialPath))
        if not meshClass or not material or not lineMaterial then error("Missing trajectory mesh class or materials") end
        -- Import the two small masks on first use, then keep them on the materials.
        if not asObject(lineTexture) or not asObject(glowTexture) then
            local rendering = defaultObject("/Script/Engine.KismetRenderingLibrary")
            lineTexture = asObject(rendering:ImportFileAsTexture2D(pawn, scriptsDirectory .. "trajectory-line.png"))
            glowTexture = asObject(rendering:ImportFileAsTexture2D(pawn, scriptsDirectory .. "trajectory-impact.png"))
            if not lineTexture or not glowTexture then error("Could not load trajectory glow textures") end
        end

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
        impactNormal = hasImpact and vector(hit.ImpactNormal) or nil
        lineRadius = samplePath(points, hasImpact and vector(hit.ImpactPoint) or nil)
        draw(pawn, camera, cameraRotation)
    end

    return function(controller, pawn, ability, now, markerOnly)
        if not ability or not settings.showTrajectory() then
            aimAbility, aimStage, leftAim, heldPhysics = nil, nil, nil, nil
            return hide()
        end
        if lastError then return end
        local ok, err = pcall(update, controller, pawn, ability, now)
        if ok and visible and asObject(preview) then
            local showLine = not markerOnly
            if preview:IsMeshSectionVisible(0) ~= showLine then preview:SetMeshSectionVisible(0, showLine) end
        end
        if not ok then
            hide()
            lastError = err
            print("[GrenadeWheel] Trajectory preview disabled for this session: " .. tostring(err) .. "\n")
        end
    end
end
