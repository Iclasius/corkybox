-- Simulation minimale de FiveM, oxmysql, ESX et ox_inventory pour les tests hors jeu.
-- Elle vérifie la logique de la ressource, pas le comportement réel des API.
return function()
    local env = {
        handlers = {}, commands = {}, sent = {}, console = {}, clock = 0,
        resources = { es_extended = 'started', ox_inventory = 'started', ox_target = 'started' },
        aces = {}, players = {}, locations = {}, audit = {}, migrations = {}, sql = {},
        nextId = 0,
    }

    local function file(path)
        local handle = assert(io.open(path, 'rb'))
        local content = handle:read('a')
        handle:close()
        return content
    end

    local realPrint = print
    env.realPrint = realPrint
    function print(...)
        local parts = {}
        for index = 1, select('#', ...) do parts[#parts + 1] = tostring((select(index, ...))) end
        local line = table.concat(parts, ' ')
        if line:find('[corkybox]', 1, true) then env.console[#env.console + 1] = line else realPrint(line) end
    end

    function GetCurrentResourceName() return 'corkybox' end
    function GetResourceState(name) return env.resources[name] or 'missing' end
    function LoadResourceFile(_, path) return file(path) end
    function GetGameTimer() return env.clock end
    function GetConvar(_, fallback) return fallback end
    function IsPlayerAceAllowed(source, ace) return (env.aces[source] or {})[ace] == true end
    function GetPlayerIdentifierByType(source) return 'license:test' .. source end
    function GetPlayerName(source) return 'Joueur ' .. source end
    function CreateThread() end
    function RegisterNetEvent(name, fn) env.handlers[name] = fn end
    function AddEventHandler(name, fn) env.handlers[name] = fn end
    function RegisterCommand(name, fn) env.commands[name] = fn end
    function TriggerClientEvent(name, target, ...) env.sent[#env.sent + 1] = { name = name, target = target, args = { ... } } end
    function GetPlayerPed(source) return env.players[source] and source or 0 end
    function GetEntityCoords(ped) return env.players[ped].coords end
    function GetEntityHeading(ped) return env.players[ped].heading end

    local vector = {}
    vector.__sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end
    vector.__len = function(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end
    function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, vector) end

    json = { encode = function() return '{}' end }

    MySQL = {
        ready = function(fn) env.boot = fn end,
        query = { await = function(query)
            env.sql[#env.sql + 1] = query
            if env.databaseDown then error('connexion refusée') end
            if query:find('^SELECT version') then
                local rows = {}
                for _, version in ipairs(env.migrations) do rows[#rows + 1] = { version = version } end
                return rows
            end
            if query:find('^SELECT %* FROM cb_locations') then
                local rows = {}
                for _, row in pairs(env.locations) do
                    if row.active == 1 then rows[#rows + 1] = row end
                end
                return rows
            end
            return {}
        end },
        insert = { await = function(query, values)
            if query:find('cb_schema_migrations') then
                env.migrations[#env.migrations + 1] = values[1]
                return 1
            end
            if query:find('cb_audit') then
                env.audit[#env.audit + 1] = { actor = values[1], action = values[3], target = values[4] }
                return #env.audit
            end
            if env.failInsert then error('disque plein') end
            env.nextId = env.nextId + 1
            env.locations[env.nextId] = {
                id = env.nextId, kind = values[1], name = values[2], model = values[3], scenario = values[4],
                x = values[5], y = values[6], z = values[7], heading = values[8], blip = values[9],
                blip_sprite = values[10], blip_color = values[11], active = 1,
            }
            return env.nextId
        end },
        update = { await = function(query, values)
            if query:find("state = 'review'") then return 0 end
            if query:find('active = 0') then env.locations[values[1]].active = 0 end
            return 1
        end },
    }

    local esx = {
        GetPlayerFromId = function(source)
            local p = env.players[source]
            if not p then return nil end
            return {
                getIdentifier = function() return 'char:' .. source end,
                getName = function() return 'Perso ' .. source end,
                getGroup = function() return p.group end,
                getJob = function() return { name = p.job or 'unemployed' } end,
                getAccount = function(name) return p.accounts[name] and { money = p.accounts[name] } end,
                -- Comme le vrai ESX : aucun retour et aucun contrôle de solde.
                removeAccountMoney = function(name, amount) p.accounts[name] = p.accounts[name] - amount end,
                addAccountMoney = function(name, amount) p.accounts[name] = p.accounts[name] + amount end,
            }
        end,
    }

    exports = {
        es_extended = { getSharedObject = function() return esx end },
        ox_inventory = {
            Items = function(_, name) return { name = name } end,
            CanCarryItem = function() return not env.inventoryFull end,
            AddItem = function() return true end,
        },
    }

    function env.addPlayer(source, group, coords)
        env.players[source] = {
            group = group, coords = coords or vector3(10.0, 20.0, 30.0), heading = 90.0,
            accounts = { money = 100, bank = 500 },
        }
    end

    -- Charge la ressource dans l'ordre du manifest, puis la démarre.
    function env.load()
        local manifest = file('fxmanifest.lua')
        for _, block in ipairs({ 'shared_scripts', 'server_scripts' }) do
            local body = assert(manifest:match(block .. '%s*(%b{})'), block)
            for path in body:gmatch("'([^']+)'") do
                if not path:find('^@') then dofile(path) end
            end
        end
    end

    function env.restart()
        Corky, env.handlers, env.commands, env.sent, env.console = nil, {}, {}, {}, {}
        env.load()
        env.boot()
    end

    -- Simule un événement réseau envoyé par un joueur.
    function env.fire(name, player, ...)
        env.clock = env.clock + 5000
        source = player
        env.handlers[name](...)
        source = nil
    end

    function env.last(name)
        for index = #env.sent, 1, -1 do
            if env.sent[index].name == name then return env.sent[index] end
        end
    end

    return env
end
