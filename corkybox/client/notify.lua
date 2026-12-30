-- Notification native, utilisée quand le serveur n'a pas de pont framework disponible.
function Corky.ShowNotification(message)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(message)
    EndTextCommandThefeedPostTicker(false, false)
end

RegisterNetEvent('corkybox:notify', function(message)
    if type(message) == 'string' then Corky.ShowNotification(message) end
end)
