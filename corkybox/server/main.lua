-- Démarrage : configuration, ponts, base de données, puis ouverture des événements.
Corky.ready = false
Corky.limiter = Corky.RateLimiter(GetGameTimer)

-- Message utilisable même quand aucun pont n'est chargé.
function Corky.notifyRaw(source, message, kind)
    TriggerClientEvent('corkybox:notify', source, message, kind)
end

local function fail(reason)
    print('^1[corkybox] ' .. Corky.L('boot_failed', reason) .. '^0')
end

local function isUp(resource)
    local state = GetResourceState(resource)
    return state == 'started' or state == 'starting'
end

local function boot()
    local errors = Corky.CheckConfig(Corky.Config)
    if #errors > 0 then
        for _, message in ipairs(errors) do print('[corkybox] config : ' .. message) end
        return fail(Corky.L('err_config'))
    end

    local bridges, reason = Corky.Detect(Corky.Config, isUp)
    if not bridges then return fail(reason) end

    local framework = Corky.Frameworks[bridges.framework]
    local inventory = Corky.Inventories[bridges.inventory]
    framework.init()
    local inventoryOk, inventoryReason = inventory.init()
    if not inventoryOk then return fail(inventoryReason) end
    Corky.Framework, Corky.Inventory, Corky.bridges = framework, inventory, bridges

    local migrated, problem = Corky.Database.migrate()
    if not migrated then return fail(Corky.L('err_database', problem)) end
    local loaded, loadProblem = pcall(Corky.Locations.load)
    if not loaded then return fail(Corky.L('err_database', tostring(loadProblem))) end
    Corky.Audit.purge()
    Corky.Prices.load()
    local orders, withdrawals = Corky.Orders.flagInterrupted()
    if orders + withdrawals > 0 then
        print(('^3[corkybox] %d commande(s) et %d retrait(s) interrompus : états « review » à vérifier en base.^0')
            :format(orders, withdrawals))
    end

    Corky.ready = true
    print('[corkybox] ' .. Corky.L('boot_ready', bridges.framework, bridges.inventory, bridges.interaction))
    for name, bridge in pairs({ [bridges.framework] = framework, [bridges.inventory] = inventory }) do
        if not bridge.validated then print('^3[corkybox] ' .. Corky.L('boot_unvalidated', name) .. '^0') end
    end
    if Corky.Locations.count() == 0 then
        print('[corkybox] ' .. Corky.L('first_setup', Corky.Config.AdminCommand))
    end

    RegisterCommand(Corky.Config.AdminCommand, function(source) Corky.OpenAdmin(source) end, false)
    TriggerClientEvent('corkybox:state', -1, { interaction = bridges.interaction, locations = Corky.Locations.list() })
end

-- Demandé par chaque client à son démarrage.
RegisterNetEvent('corkybox:state:request', function()
    local source = source
    if not Corky.ready or not Corky.limiter.allow(source, 'state', 2000) then return end
    TriggerClientEvent('corkybox:state', source, {
        interaction = Corky.bridges.interaction,
        locations = Corky.Locations.list(),
    })
    if Corky.Locations.count() == 0 and Corky.Access.can(source, 'locations.manage') then
        Corky.notifyRaw(source, Corky.L('first_setup', Corky.Config.AdminCommand), 'info')
    end
end)

RegisterNetEvent('corkybox:location:interact', function(rawId)
    local source = source
    if not Corky.ready or not Corky.limiter.allow(source, 'interact', 1000) then return end
    local id = Corky.Validation.integer(rawId, 1, 4294967295)
    local location = id and Corky.Locations.get(id)
    if not location then return end

    -- La distance est recalculée ici : le client n'est pas cru sur parole.
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return end
    local distance = #(GetEntityCoords(ped) - vector3(location.x, location.y, location.z))
    if distance > Corky.Config.Locations.interactDistance + 1.5 then
        return Corky.Framework.notify(source, Corky.L('too_far'), 'error')
    end
    TriggerClientEvent('corkybox:shop:open', source, Corky.Api.openState(source, location))
end)

AddEventHandler('playerDropped', function()
    Corky.limiter.forget(source)
end)

MySQL.ready(boot)
