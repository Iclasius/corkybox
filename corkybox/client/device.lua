-- Baladeur côté joueur : trois états (ouvert, réduit, rangé), raccourcis et arrêts automatiques.
-- La musique est jouée par la page NUI ; le serveur autorise chaque piste.
local open = false
local playing = false
local watch = 0 -- une seule surveillance mort/nage à la fois
local slotId, serial
local grabbed = false -- mini écran en main (souris active)

local function send(action, extra)
    TriggerServerEvent('corkybox:device', action, slotId, extra, serial)
end

-- Le personnage reste libre : seules la caméra, les armes et le menu pause sont bloqués.
-- Regard (1, 2), attaque et visée (24, 25, 140-142, 257), roue et molette d'armes (14-17, 37), pause (199, 200).
local BLOCKED = { 1, 2, 14, 15, 16, 17, 24, 25, 37, 140, 141, 142, 199, 200, 257 }

local function blockControls()
    for _, control in ipairs(BLOCKED) do DisableControlAction(0, control, true) end
end

local function release()
    if not open then return end
    open = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
end

local function ungrab()
    if not grabbed then return end
    grabbed = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'device:ungrab' })
end

-- Réduit la fenêtre en mini écran, et rend la souris au jeu.
local function reduce()
    ungrab()
    if not open then return end
    release()
    SendNUIMessage({ action = 'device:reduce' })
end

Corky.ReduceDevice = reduce

function Corky.CloseDevice()
    ungrab()
    release()
    playing = false
    Corky.Headphones.remove()
    SendNUIMessage({ action = 'device:halt' })
end

-- Impossible d'écouter : mort ou dans l'eau.
local function unable()
    local ped = PlayerPedId()
    return IsEntityDead(ped) or IsPedSwimming(ped)
end

-- Combat : la fenêtre ne s'ouvre pas et se réduit, la musique continue.
local function fighting()
    local ped = PlayerPedId()
    return IsPedInMeleeCombat(ped) or IsPedShooting(ped)
end

local function request(slot)
    if open or unable() or fighting() then return end
    slotId = slot
    send('open')
end

-- Appelé par ox_inventory (objet corkybox_player, champ client.export).
exports('usePlayer', function(_, slot)
    if not slot then return end
    serial = slot.metadata and slot.metadata.serial or nil
    request(slot.slot)
end)

local function show(state)
    slotId, serial = state.slot, state.serial
    open = true
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true)
    SendNUIMessage({ action = 'device:open', state = state })
    CreateThread(function()
        while open do
            blockControls()
            if fighting() then reduce() end
            if unable() then Corky.CloseDevice() end
            Wait(0)
        end
        -- Encore un instant : la touche Échap qui ferme ne doit pas ouvrir le menu pause.
        local untilTime = GetGameTimer() + 300
        while GetGameTimer() < untilTime do
            blockControls()
            Wait(0)
        end
    end)
end

RegisterNetEvent('corkybox:device:result', function(action, ok, result)
    if action == 'error' then return end
    if action == 'open' then
        if not ok then return Corky.ShowNotification(result) end
        if unable() or fighting() then return end
        show(result)
    elseif action == 'source' then
        SendNUIMessage({ action = 'device:source', ok = ok, result = result })
    else
        if ok and (action == 'insert' or action == 'eject') then Corky.Gesture(action) end
        SendNUIMessage({ action = 'device:update', ok = ok, result = result })
    end
end)

-- Le serveur coupe l'écoute : baladeur donné, volé, rangé ou détruit.
RegisterNetEvent('corkybox:device:halt', function()
    serial = nil
    Corky.CloseDevice()
end)

RegisterNUICallback('device:insert', function(data, cb)
    send('insert', tonumber(data.cdSlot))
    cb({})
end)

RegisterNUICallback('device:eject', function(_, cb)
    send('eject')
    cb({})
end)

RegisterNUICallback('device:error', function(data, cb)
    send('error', tonumber(data.position))
    cb({})
end)

-- La page dit quand mettre et retirer le casque.
RegisterNUICallback('device:wear', function(data, cb)
    cb({})
    if data.on ~= true then return Corky.Headphones.set(false) end
    if not unable() then Corky.Headphones.set(true) end
end)

RegisterNUICallback('device:source', function(data, cb)
    send('source', tonumber(data.position))
    cb({})
end)

RegisterNUICallback('device:close', function(_, cb)
    release()
    cb({})
end)

RegisterNUICallback('device:playing', function(data, cb)
    cb({})
    local was = playing
    playing = data.playing == true
    if not playing or was then return end
    watch = watch + 1
    local mine = watch
    CreateThread(function()
        while playing and mine == watch do
            if unable() then
                playing = false
                Corky.Headphones.remove()
                release()
                SendNUIMessage({ action = 'device:halt' })
            end
            Wait(500)
        end
    end)
end)

-- Raccourcis modifiables par chaque joueur : Paramètres > Raccourcis clavier > FiveM.
local function mapping(command, label, key, fn)
    RegisterCommand(command, fn, false)
    RegisterKeyMapping(command, label, 'keyboard', key)
end

RegisterNUICallback('device:grab', function(_, cb)
    cb({})
    if open or grabbed or unable() or fighting() then return end
    grabbed = true
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true)
    CreateThread(function()
        while grabbed do
            blockControls()
            if fighting() or unable() then ungrab() end
            Wait(0)
        end
    end)
end)

RegisterNUICallback('device:ungrab', function(_, cb)
    cb({})
    ungrab()
end)

RegisterNUICallback('device:expand', function(_, cb)
    cb({})
    ungrab()
    request(slotId)
end)

local keys = Corky.Config.PlayerKeys

mapping('corkybox_baladeur', 'Afficher/masquer le baladeur', keys.open, function()
    if open then return reduce() end
    request(slotId)
end)
mapping('corkybox_mini', 'Baladeur : commander le mini écran', keys.mini, function()
    if grabbed then return ungrab() end
    if not open and not unable() and not fighting() then SendNUIMessage({ action = 'device:grab' }) end
end)
mapping('corkybox_pause', 'Baladeur : lecture ou pause', keys.pause, function()
    if not unable() then SendNUIMessage({ action = 'device:toggle' }) end
end)
mapping('corkybox_suivant', 'Baladeur : piste suivante', keys.next, function()
    if not unable() then SendNUIMessage({ action = 'device:next' }) end
end)
