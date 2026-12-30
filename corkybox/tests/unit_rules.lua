-- Règles pures.
return function(test, eq)
    Corky = nil
    for _, path in ipairs({
        'shared/namespace.lua', 'locales/fr.lua', 'config/general.lua', 'config/locations.lua',
        'config/permissions.lua', 'config/server.lua', 'config/catalogue.lua', 'config/sources.lua',
        'config/creation.lua', 'shared/validation.lua', 'shared/config_check.lua',
        'shared/detection.lua', 'shared/permissions.lua', 'shared/ratelimit.lua', 'shared/migrations.lua',
        'shared/redact.lua',
    }) do dofile(path) end
    local defaults = Corky.Config.Locations.defaults

    local function up(...)
        local set = {}
        for _, name in ipairs({ ... }) do set[name] = true end
        return function(name) return set[name] == true end
    end
    local auto = { Framework = 'auto', Inventory = 'auto', Interaction = 'auto' }

    test('configuration livrée valide', function() eq(#Corky.CheckConfig(Corky.Config), 0, 'erreurs') end)
    test('configuration cassée signalée', function()
        local saved = Corky.Config.Locations.spawnDistance
        Corky.Config.Locations.spawnDistance = -1
        local errors = Corky.CheckConfig(Corky.Config)
        Corky.Config.Locations.spawnDistance = saved
        eq(#errors, 1, 'erreurs')
    end)

    test('détection ESX + ox', function()
        local found = Corky.Detect(auto, up('es_extended', 'ox_inventory', 'ox_target'))
        eq(found.framework, 'esx'); eq(found.inventory, 'ox_inventory'); eq(found.interaction, 'ox_target')
    end)
    test('ESX sans inventaire à métadonnées refusé', function()
        eq(Corky.Detect(auto, up('es_extended', 'qb-inventory')), nil)
    end)
    test('Qbox prioritaire sur son alias qb-core', function()
        eq(Corky.Detect(auto, up('qbx_core', 'qb-core', 'ox_inventory')).framework, 'qbox')
    end)
    test('QBCore + qb-inventory, repli clavier', function()
        local found = Corky.Detect(auto, up('qb-core', 'qb-inventory'))
        eq(found.inventory, 'qb-inventory'); eq(found.interaction, 'keyboard')
    end)
    test('aucun framework', function() eq(Corky.Detect(auto, up('ox_inventory')), nil) end)
    test('choix imposé absent', function()
        local forced = { Framework = 'auto', Inventory = 'auto', Interaction = 'qb-target' }
        eq(Corky.Detect(forced, up('es_extended', 'ox_inventory', 'ox_target')), nil)
    end)

    test('texte : accents comptés en caractères', function()
        eq(Corky.Validation.text('  éé  ', 2, 2), 'éé')
    end)
    test('texte : balises, codes GTA et UTF-8 invalide refusés', function()
        eq(Corky.Validation.text('<b>x</b>', 1, 60), nil)
        eq(Corky.Validation.text('~r~rouge', 1, 60), nil)
        eq(Corky.Validation.text('a\255b', 1, 60), nil)
        eq(Corky.Validation.text('a\nb', 1, 60), nil)
    end)
    test('entiers bornés', function()
        eq(Corky.Validation.integer('5', 1, 10), 5)
        eq(Corky.Validation.integer(1.5, 1, 10), nil)
        eq(Corky.Validation.integer(0 / 0, 1, 10), nil)
        eq(Corky.Validation.integer(math.huge, 1, 10), nil)
        eq(Corky.Validation.integer({}, 1, 10), nil)
    end)
    test('établissement : valeurs par défaut', function()
        local clean = Corky.Validation.location({ kind = 'studio', name = 'Studio 1' }, defaults)
        eq(clean.model, defaults.studio.model); eq(clean.blip, true); eq(clean.heading, nil)
    end)
    test('établissement : champs refusés', function()
        local function field(data)
            local _, reason = Corky.Validation.location(data, defaults)
            return reason
        end
        eq(field('x'), 'invalid_kind')
        eq(field({ kind = 'banque', name = 'ab' }), 'invalid_kind')
        eq(field({ kind = 'shop', name = 'a' }), 'invalid_name')
        eq(field({ kind = 'shop', name = 'ab', model = 'a b' }), 'invalid_model')
        eq(field({ kind = 'shop', name = 'ab', heading = 400 }), 'invalid_heading')
        eq(field({ kind = 'shop', name = 'ab', blipColor = 999 }), 'invalid_color')
    end)

    test('permissions : refus par défaut et hiérarchie', function()
        local P, config = Corky.Permissions, Corky.Config.Permissions
        local none = function() return false end
        eq(P.resolve(config, none, { 'user' }), nil)
        eq(P.allows(config, nil, 'admin.open'), false)
        eq(P.resolve(config, none, { 'admin' }), 'admin')
        eq(P.allows(config, 'admin', 'admin.open'), true)
        eq(P.allows(config, 'admin', 'locations.manage'), false)
        eq(P.resolve(config, function(ace) return ace == 'corkybox.superadmin' end, { 'mod' }), 'superadmin')
        eq(P.allows(config, 'superadmin', 'inconnue'), false)
    end)

    test('anti-répétition', function()
        local now = 0
        local limiter = Corky.RateLimiter(function() return now end)
        eq(limiter.allow(1, 'a', 1000), true); eq(limiter.allow(1, 'a', 1000), false)
        eq(limiter.allow(2, 'a', 1000), true)
        now = 1000
        eq(limiter.allow(1, 'a', 1000), true)
        limiter.forget(1)
        eq(limiter.allow(1, 'a', 1000), true)
    end)

    test('découpage SQL', function()
        local parts = Corky.Migrations.split('-- titre ; ignoré\nCREATE TABLE a (x INT);\n\nCREATE TABLE b (y INT);\n')
        eq(#parts, 2); eq(parts[2], 'CREATE TABLE b (y INT)')
    end)
    test('migrations en attente et base trop récente', function()
        local list = { { version = 1 }, { version = 2 } }
        eq(#Corky.Migrations.pending(list, {}), 2)
        eq(Corky.Migrations.pending(list, { 1 })[1].version, 2)
        eq(#Corky.Migrations.pending(list, { 1, 2 }), 0)
        eq(Corky.Migrations.pending(list, { 3 }), nil)
    end)

    test('masquage des adresses et secrets', function()
        eq(Corky.Redact('voir https://exemple.test/a?token=1 ici'), 'voir [adresse masquée] ici')
        local clean = Corky.Redact({ sourceUrl = 'x', token = 'y', name = 'ok' })
        eq(clean.sourceUrl, '[masqué]'); eq(clean.token, '[masqué]'); eq(clean.name, 'ok')
    end)
end
