-- Fenêtre d'administration (NUI).
local open = false
local pending, sequence = {}, 0

local function close()
    if not open then return end
    open = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

Corky.CloseAdmin = close

RegisterNetEvent('corkybox:admin:open', function(state)
    Corky.ReduceDevice()
    open = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', state = state })
end)

RegisterNetEvent('corkybox:admin:result', function(state)
    if open then SendNUIMessage({ action = 'result', state = state }) end
end)

RegisterNUICallback('close', function(_, cb)
    close()
    cb({ ok = true })
end)

-- Le serveur revérifie tout : le client ne fait que transmettre.
RegisterNUICallback('prices', function(data, cb)
    TriggerServerEvent('corkybox:admin:prices', data.values)
    cb({ ok = true })
end)

RegisterNUICallback('create', function(data, cb)
    TriggerServerEvent('corkybox:admin:create', data)
    cb({ ok = true })
end)

RegisterNUICallback('update', function(data, cb)
    TriggerServerEvent('corkybox:admin:update', data)
    cb({ ok = true })
end)

RegisterNUICallback('remove', function(data, cb)
    TriggerServerEvent('corkybox:admin:remove', data.id)
    cb({ ok = true })
end)

-- Outils de modération : même principe que la boutique, le serveur décide.
RegisterNUICallback('staff', function(body, cb)
    sequence = sequence + 1
    local id = sequence
    pending[id] = cb
    TriggerServerEvent('corkybox:staff', id, body.action, body.data)
    SetTimeout(15000, function()
        if pending[id] then
            pending[id]({ ok = false, result = 'Le serveur ne répond pas.' })
            pending[id] = nil
        end
    end)
end)

RegisterNetEvent('corkybox:staff:result', function(requestId, ok, result)
    local cb = pending[requestId]
    if not cb then return end
    pending[requestId] = nil
    cb({ ok = ok, result = result })
end)
