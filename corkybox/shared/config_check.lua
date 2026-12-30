-- Vérifie la configuration au démarrage et renvoie la liste des erreurs.
function Corky.CheckConfig(config)
    local errors = {}
    local function check(condition, message)
        if not condition then errors[#errors + 1] = message end
    end
    local function oneOf(value, list)
        for _, item in ipairs(list) do
            if value == item then return true end
        end
        return false
    end

    check(oneOf(config.Framework, { 'auto', 'esx', 'qbcore', 'qbox' }), 'Framework : valeur inconnue')
    check(oneOf(config.Inventory, { 'auto', 'ox_inventory', 'qb-inventory' }), 'Inventory : valeur inconnue')
    check(oneOf(config.Interaction, { 'auto', 'ox_target', 'qb-target', 'keyboard' }), 'Interaction : valeur inconnue')
    check(Corky.Validation.identifier(config.AdminCommand, 32), 'AdminCommand : lettres, chiffres et _ uniquement')
    check(type(config.Debug) == 'boolean', 'Debug : true ou false')
    check(type(config.Items) == 'table' and Corky.Validation.identifier(config.Items.cd, 50)
        and Corky.Validation.identifier(config.Items.player, 50) and config.Items.cd ~= config.Items.player,
        'Items : deux noms d\'objets distincts requis')

    local locations = config.Locations or {}
    check(Corky.Validation.number(locations.spawnDistance, 10, 500), 'Locations.spawnDistance : 10 à 500')
    check(Corky.Validation.number(locations.interactDistance, 1, 10), 'Locations.interactDistance : 1 à 10')
    check(Corky.Validation.integer(locations.maxCount, 1, 500), 'Locations.maxCount : 1 à 500')
    for _, kind in ipairs({ 'shop', 'studio' }) do
        local defaults = locations.defaults or {}
        local sample = defaults[kind] and Corky.Validation.location({ kind = kind, name = 'Test' }, defaults)
        check(sample, ('Locations.defaults.%s : valeurs invalides'):format(kind))
    end

    local ranks = { moderator = true, admin = true, superadmin = true }
    local permissions = config.Permissions or {}
    for group, role in pairs(permissions.frameworkGroups or {}) do
        check(ranks[role], ('Permissions.frameworkGroups.%s : niveau inconnu'):format(group))
    end
    for _, name in ipairs({ 'admin.open', 'locations.manage', 'diagnostics', 'prices.manage', 'reports.view', 'album.moderate',
        'album.edit', 'album.delete', 'sanctions', 'money', 'items', 'logs' }) do
        check(ranks[(permissions.required or {})[name]], ('Permissions.required.%s : niveau manquant'):format(name))
    end

    local V = Corky.Validation
    local catalogue = config.Catalogue or {}
    check(V.integer(catalogue.pageSize, 1, 48), 'Catalogue.pageSize : 1 à 48')
    check(V.integer(catalogue.previewSeconds, 5, 120), 'Catalogue.previewSeconds : 5 à 120')
    check(V.integer(catalogue.maxTracks, 1, 50), 'Catalogue.maxTracks : 1 à 50')
    check(V.integer(catalogue.maxAlbumsPerCreator, 1, 1000), 'Catalogue.maxAlbumsPerCreator : 1 à 1000')
    local types = catalogue.types or {}
    check(V.integer(types.single, 1, 50) and V.integer(types.ep, 1, 50) and types.single < types.ep,
        'Catalogue.types : single doit être inférieur à ep')
    check(type(catalogue.genres) == 'table' and #catalogue.genres > 0, 'Catalogue.genres : liste vide')
    check(type(catalogue.covers) == 'table' and #catalogue.covers > 0, 'Catalogue.covers : liste vide')

    local price = config.Price or {}
    local flat = price.flat or {}
    check(price.mode == 'track' or price.mode == 'flat', 'Price.mode : track ou flat')
    check(math.type(price.perTrack) == 'integer' and price.perTrack >= 0, 'Price.perTrack : entier positif')
    for _, name in ipairs({ 'single', 'ep', 'album' }) do
        check(math.type(flat[name]) == 'integer' and flat[name] >= 0, ('Price.flat.%s : entier positif'):format(name))
    end

    local sources = config.Sources or {}
    for _, name in ipairs({ 'audioDomains', 'audioExtensions', 'imageDomains', 'imageExtensions', 'library' }) do
        check(type(sources[name]) == 'table', ('Sources.%s : liste requise'):format(name))
    end
    check(type(sources.checkReachable) == 'boolean', 'Sources.checkReachable : true ou false')
    for _, entry in ipairs(sources.library or {}) do
        check(V.identifier(entry.id, 40) and type(entry.title) == 'string' and type(entry.file) == 'string'
            and entry.file:find('^[%w_%-]+%.%w+$'), 'Sources.library : id, title et file (nom simple) requis')
    end
    local creation = config.Creation or {}
    check(oneOf(creation.mode, { 'everyone', 'jobs', 'ace' }), 'Creation.mode : everyone, jobs ou ace')
    check(type(creation.jobs) == 'table', 'Creation.jobs : liste requise')
    check(Corky.Validation.integer(creation.publishCooldownMinutes, 0, 10080), 'Creation.publishCooldownMinutes : 0 à 10080')
    check(Corky.Validation.integer(creation.publishPerDay, 0, 1000), 'Creation.publishPerDay : 0 à 1000')
    check(type(config.Demo) == 'boolean', 'Demo : true ou false')

    local server = config.Server or {}
    check(Corky.Validation.integer(server.auditRetentionDays, 0, 3650), 'Server.auditRetentionDays : 0 à 3650')
    return errors
end
