-- Assistant de configuration et gestion des établissements.

local function positionOf(source)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return nil end
    local coords = GetEntityCoords(ped)
    return { x = coords.x, y = coords.y, z = coords.z, heading = GetEntityHeading(ped) }
end

local function adminState(source)
    return {
        locations = Corky.Locations.list(),
        canManage = Corky.Access.can(source, 'locations.manage'),
        defaults = Corky.Config.Locations.defaults,
        icons = Corky.Config.Locations.icons,
        prices = Corky.Prices.current(),
        canPrice = Corky.Access.can(source, 'prices.manage'),
        staff = {
            reports = Corky.Access.can(source, 'reports.view'),
            sanctions = Corky.Access.can(source, 'sanctions'),
            money = Corky.Access.can(source, 'money'),
            items = Corky.Access.can(source, 'items'),
            logs = Corky.Access.can(source, 'logs'),
            moderate = Corky.Access.can(source, 'album.moderate'),
            edit = Corky.Access.can(source, 'album.edit'),
            delete = Corky.Access.can(source, 'album.delete'),
        },
    }
end

local function reply(source, ok, message)
    local state = adminState(source)
    state.ok, state.message = ok, message
    TriggerClientEvent('corkybox:admin:result', source, state)
end

local function broadcast()
    TriggerClientEvent('corkybox:locations', -1, Corky.Locations.list())
end

-- Vérifications communes à toute modification. Renvoie false si la demande est rejetée.
local function guard(source, action, permission)
    if not Corky.ready then
        Corky.notifyRaw(source, Corky.L('not_ready'), 'error')
        return false
    end
    -- L'anti-répétition passe en premier : des refus en rafale ne remplissent pas le journal.
    if not Corky.limiter.allow(source, 'admin.write', 1000) then
        Corky.notifyRaw(source, Corky.L('too_fast'), 'error')
        return false
    end
    if not Corky.Access.can(source, permission or 'locations.manage') then
        Corky.Audit.record(source, 'access.denied', action)
        reply(source, false, Corky.L('denied'))
        return false
    end
    return true
end

local function saveFailed(source, problem)
    print(('[corkybox] enregistrement d\'établissement impossible : %s'):format(problem))
    reply(source, false, Corky.L('location_save_failed'))
end

RegisterNetEvent('corkybox:admin:create', function(data)
    local source = source
    if not guard(source, 'location.create') then return end
    if Corky.Locations.count() >= Corky.Config.Locations.maxCount then
        return reply(source, false, Corky.L('location_limit'))
    end
    local clean, field = Corky.Validation.location(data, Corky.Config.Locations.defaults)
    if not clean then return reply(source, false, Corky.L('invalid', Corky.L(field))) end
    local position = positionOf(source)
    if not position then return reply(source, false, Corky.L('invalid', Corky.L('invalid_position'))) end

    local actor = tostring(Corky.Framework.characterId(source) or 'inconnu'):sub(1, 80)
    local ok, location = pcall(Corky.Locations.create, clean, position, actor)
    if not ok or not location then return saveFailed(source, location) end
    Corky.Audit.record(source, 'location.create', 'location:' .. location.id, location)
    broadcast()
    reply(source, true, Corky.L('location_created'))
end)

RegisterNetEvent('corkybox:admin:update', function(data)
    local source = source
    if not guard(source, 'location.update') then return end
    local id = type(data) == 'table' and Corky.Validation.integer(data.id, 1, 4294967295)
    local current = id and Corky.Locations.get(id)
    if not current then return reply(source, false, Corky.L('location_missing')) end

    data.kind = current.kind
    local clean, field = Corky.Validation.location(data, Corky.Config.Locations.defaults)
    if not clean then return reply(source, false, Corky.L('invalid', Corky.L(field))) end
    local position
    if data.move == true then
        position = positionOf(source)
        if not position then return reply(source, false, Corky.L('invalid', Corky.L('invalid_position'))) end
        -- En cas de déplacement, l'orientation reprise est celle du staff, sauf saisie explicite différente.
        -- Le formulaire arrondit au dixième : comparaison avec tolérance.
        if clean.heading and math.abs(clean.heading - current.heading) < 0.06 then clean.heading = nil end
    end

    local ok, location = pcall(Corky.Locations.update, id, clean, position)
    if not ok or not location then return saveFailed(source, location) end
    Corky.Audit.record(source, 'location.update', 'location:' .. id, location)
    broadcast()
    reply(source, true, Corky.L('location_updated'))
end)

RegisterNetEvent('corkybox:admin:remove', function(rawId)
    local source = source
    if not guard(source, 'location.remove') then return end
    local id = Corky.Validation.integer(rawId, 1, 4294967295)
    if not id or not Corky.Locations.get(id) then return reply(source, false, Corky.L('location_missing')) end

    local ok, problem = pcall(Corky.Locations.remove, id)
    if not ok then return saveFailed(source, problem) end
    Corky.Audit.record(source, 'location.remove', 'location:' .. id)
    broadcast()
    reply(source, true, Corky.L('location_removed'))
end)

-- data absent : retour aux valeurs des fichiers config.
RegisterNetEvent('corkybox:admin:prices', function(data)
    local source = source
    if not guard(source, 'prices.update', 'prices.manage') then return end
    local ran, ok = pcall(function()
        if data == nil or data == false then
            Corky.Prices.reset()
            return true
        end
        return Corky.Prices.save(data)
    end)
    if not ran then
        print('[corkybox] prix non enregistrés : ' .. tostring(ok))
        return reply(source, false, Corky.L('server_error'))
    end
    if not ok then return reply(source, false, Corky.L('invalid', Corky.L('invalid_price'))) end
    Corky.Audit.record(source, 'prices.update', 'shop', Corky.Prices.current())
    reply(source, true, Corky.L('prices_saved'))
end)

function Corky.OpenAdmin(source)
    if source == 0 then return print('[corkybox] cette commande s\'utilise en jeu.') end
    if not Corky.ready then return Corky.notifyRaw(source, Corky.L('not_ready'), 'error') end
    if not Corky.Access.can(source, 'admin.open') then
        return Corky.Framework.notify(source, Corky.L('denied'), 'error')
    end
    if not Corky.limiter.allow(source, 'admin.open', 500) then return end
    TriggerClientEvent('corkybox:admin:open', source, adminState(source))
end
