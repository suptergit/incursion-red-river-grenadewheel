-- Tune the local player's newly spawned grenade projectiles. Each throw starts
-- with the native values for its grenade type, so the modifiers never compound.
return function(asObject, defaultObject, settings, reportThread)
    if not NotifyOnNewObject then return end
    local movementClass, gameplay
    local lastError, lastOutcome

    -- Follow the instigator and the owner chain. The projectile can belong to
    -- the pawn, its controller, or the held grenade.
    local function thrownByPlayer(actor)
        gameplay = gameplay or defaultObject("/Script/Engine.GameplayStatics")
        local pawn = asObject(gameplay:GetPlayerPawn(actor, 0))
        if not pawn then return false, "no player pawn" end
        local pawnAddress = pawn:GetAddress()
        local controller = asObject(pawn.Controller)
        local controllerAddress = controller and controller:GetAddress()
        local current, known = actor, false
        for _ = 1, 4 do
            local instigator = asObject(current.Instigator)
            if instigator then
                return instigator:GetAddress() == pawnAddress, "instigator"
            end
            current = asObject(current:GetOwner())
            if not current then break end
            known = true
            local address = current:GetAddress()
            if address == pawnAddress or address == controllerAddress then return true, "owner" end
        end
        return false, known and "other owner" or "unknown thrower"
    end

    NotifyOnNewObject("/Script/Test_C.GrenadeActor", function(actor)
        reportThread("Grenade")
        local bounce, slide = settings.bouncinessScale(), settings.slidingScale()
        if bounce == 1 and slide == 1 then return end
        -- Wait until the actor has finished constructing and initializing
        -- its projectile component. Keep the work on the game thread.
        ExecuteInGameThreadAfterFrames(1, function()
            local ok, err = pcall(function()
                if not asObject(actor) or actor:GetFullName():find("Default__", 1, true) then return end
                local own, source = thrownByPlayer(actor)
                -- Test build: show how the thrower was recognized.
                local outcome = (own and "own grenade" or "left unchanged") .. " (" .. source .. ")"
                if outcome ~= lastOutcome then
                    lastOutcome = outcome
                    print("[GrenadeWheel] Grenade physics: " .. outcome .. "\n")
                end
                if not own then return end
                movementClass = movementClass or asObject(StaticFindObject("/Script/Engine.ProjectileMovementComponent"))
                if not movementClass then return end
                local movement = asObject(actor:GetComponentByClass(movementClass))
                if not movement then return end
                if bounce ~= 1 then movement.Bounciness = movement.Bounciness * bounce end
                -- The slider describes how much sliding to retain. Lower
                -- settings increase friction from the grenade's native value.
                if slide ~= 1 then
                    local stock = movement.Friction
                    movement.Friction = stock + (1 - slide) * math.max(0, 1 - stock)
                end
            end)
            if not ok and err ~= lastError then
                lastError = err
                print("[GrenadeWheel] Grenade physics unavailable: " .. tostring(err) .. "\n")
            end
        end)
    end)
end
