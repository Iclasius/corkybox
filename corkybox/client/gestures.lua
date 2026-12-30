-- Gestes courts, sur le haut du corps : le joueur reste libre de marcher.
function Corky.Gesture(kind)
    local config = Corky.Config.Gestures
    local gesture = config.enabled and config[kind]
    if not gesture then return end
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedSwimming(ped) or IsPedInAnyVehicle(ped, false) or IsPedRagdoll(ped)
        or IsPedInMeleeCombat(ped) or IsPedShooting(ped) then return end
    CreateThread(function()
        if not DoesAnimDictExist(gesture.dict) then return end
        RequestAnimDict(gesture.dict)
        local limit = GetGameTimer() + 2000
        while not HasAnimDictLoaded(gesture.dict) do
            if GetGameTimer() > limit then return end
            Wait(0)
        end
        TaskPlayAnim(PlayerPedId(), gesture.dict, gesture.name, 4.0, 4.0, gesture.time, 48, 0.0, false, false, false)
        RemoveAnimDict(gesture.dict)
    end)
end
