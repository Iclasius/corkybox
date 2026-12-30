-- Fenêtre disquaire / studio. Le client transmet les demandes, le serveur décide.
local open = false
local locationId
local pending = {}
local GESTURES = { buy = 'buy', copy = 'buy', withdraw = 'withdraw', save = 'publish' }
local sequence = 0

local function close()
    if not open then return end
    open = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'shop:close' })
end

Corky.CloseShop = close

RegisterNetEvent('corkybox:shop:open', function(state)
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedInMeleeCombat(ped) or IsPedShooting(ped) then return end
    Corky.ReduceDevice()
    open, locationId = true, state.location.id
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'shop:open', state = state })
    -- Fermeture forcée : mort, combat ou tir. La boucle s'arrête avec la fenêtre.
    CreateThread(function()
        while open do
            local player = PlayerPedId()
            if IsEntityDead(player) or IsPedInMeleeCombat(player) or IsPedShooting(player) then close() end
            Wait(250)
        end
    end)
end)

RegisterNUICallback('shop:close', function(_, cb)
    close()
    cb({ ok = true })
end)

RegisterNUICallback('api', function(body, cb)
    sequence = sequence + 1
    local id = sequence
    pending[id] = cb
    local gesture = GESTURES[body.action]
    if gesture then
        pending[id] = function(reply)
            if reply.ok then Corky.Gesture(gesture) end
            cb(reply)
        end
    end
    TriggerServerEvent('corkybox:api', id, body.action, locationId, body.data)
    SetTimeout(15000, function()
        if pending[id] then
            pending[id]({ ok = false, result = 'Le serveur ne répond pas.' })
            pending[id] = nil
        end
    end)
end)

RegisterNetEvent('corkybox:api:result', function(requestId, ok, result)
    local cb = pending[requestId]
    if not cb then return end
    pending[requestId] = nil
    cb({ ok = ok, result = result })
end)
