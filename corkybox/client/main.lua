-- Démarrage et nettoyage côté client.
local interactionName

RegisterNetEvent('corkybox:state', function(state)
    interactionName = state.interaction
    Corky.Peds.set(state.locations, interactionName)
end)

RegisterNetEvent('corkybox:locations', function(list)
    if interactionName then Corky.Peds.set(list, interactionName) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    Corky.CloseAdmin()
    Corky.CloseShop()
    Corky.CloseDevice()
    Corky.Peds.clear()
end)

-- Réessaie tant que le serveur n'a pas fini de démarrer.
CreateThread(function()
    while not interactionName do
        TriggerServerEvent('corkybox:state:request')
        Wait(5000)
    end
end)
