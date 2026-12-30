-- Règles pures des albums et des sources, et garde-fous de l'API.
return function(test, eq, env)
    Corky = nil
    for _, path in ipairs({
        'shared/namespace.lua', 'locales/fr.lua', 'config/general.lua', 'config/locations.lua',
        'config/catalogue.lua', 'config/permissions.lua', 'config/server.lua', 'config/sources.lua',
        'config/creation.lua', 'shared/validation.lua', 'shared/config_check.lua', 'shared/sources.lua',
        'shared/album.lua',
    }) do dofile(path) end
    local catalogue = Corky.Config.Catalogue
    local sources = {
        audioDomains = { 'audio.exemple.test' }, audioExtensions = { 'ogg' },
        imageDomains = {}, imageExtensions = { 'png' },
        library = { { id = 'intro', title = 'Intro', file = 'intro.ogg' } },
    }
    local function url(value) return Corky.Sources.url(value, sources.audioDomains, sources.audioExtensions) end
    local good = 'https://audio.exemple.test/a.ogg'

    test('configuration du lot 2 valide', function() eq(table.concat(Corky.CheckConfig(Corky.Config), ' | '), '') end)
    test('adresses acceptées', function()
        eq(url(good), good)
        eq(url('https://cdn.audio.exemple.test/x/y.OGG?v=2') ~= nil, true)
    end)
    test('adresses refusées', function()
        for _, value in ipairs({
            'http://audio.exemple.test/a.ogg', 'https://autre.test/a.ogg', 'https://audio.exemple.test.pirate.test/a.ogg',
            'https://fauxaudio.exemple.test/a.ogg', 'https://user@audio.exemple.test/a.ogg',
            'https://audio.exemple.test:8080/a.ogg', 'https://127.0.0.1/a.ogg', 'https://audio.exemple.test/a.exe',
            'https://audio.exemple.test/a.exe?x=.ogg', 'https://audio.exemple.test/a b.ogg', 'file:///a.ogg',
            'https://www.youtube.com/watch?v=abc', good .. string.rep('a', 600),
        }) do eq(url(value), nil, value:sub(1, 60)) end
    end)
    test('sans domaine configuré, aucune adresse', function()
        eq(Corky.Sources.url(good, {}, { 'ogg' }), nil)
    end)
    test('pochettes', function()
        eq(Corky.Sources.cover(sources, catalogue, ''), 'library:' .. catalogue.covers[1])
        eq(Corky.Sources.cover(sources, catalogue, 'library:ocean'), 'library:ocean')
        eq(Corky.Sources.cover(sources, catalogue, 'library:../x'), nil)
        eq(Corky.Sources.cover(sources, catalogue, 'https://audio.exemple.test/a.png'), nil)
    end)
    test('type et prix', function()
        eq(Corky.Album.type(catalogue, 2), 'single'); eq(Corky.Album.type(catalogue, 3), 'ep')
        eq(Corky.Album.type(catalogue, 6), 'ep'); eq(Corky.Album.type(catalogue, 7), 'album')
        eq(Corky.Album.price({ mode = 'track', perTrack = 15 }, 'ep', 4), 60)
        eq(Corky.Album.price({ mode = 'flat', flat = { ep = 75 } }, 'ep', 4), 75)
    end)

    local function album(changes)
        local data = {
            title = 'Titre', artist = 'Artiste', year = 2000, genre = 'Rock', cover = '',
            tracks = { { title = 'Un', sourceType = 'url', sourceRef = good },
                { title = 'Deux', sourceType = 'library', sourceRef = 'intro' } },
        }
        for key, value in pairs(changes or {}) do data[key] = value end
        return Corky.Album.validate(data, catalogue, sources)
    end
    test('album valide : type calculé, champs du client ignorés', function()
        local out = album({ price = 0, type = 'album' })
        eq(out.type, 'single'); eq(out.price, nil); eq(#out.tracks, 2)
    end)
    test('album refusé', function()
        local function field(changes)
            local _, reason = album(changes)
            return reason
        end
        eq(field({ title = 'a' }), 'invalid_title')
        eq(field({ genre = '' }), 'invalid_genre')
        eq(field({ genre = string.rep('a', 31) }), 'invalid_genre')
        eq(field({ genre = 'Synthwave' }), nil)
        eq(field({ year = 1800 }), 'invalid_year')
        eq(field({ tracks = {} }), 'invalid_tracks')
        eq(field({ tracks = { { title = 'x', sourceType = 'url', sourceRef = 'https://autre.test/a.ogg' } } }),
            'invalid_track_source')
        eq(field({ tracks = { { title = 'x', sourceType = 'library', sourceRef = 'absent' } } }), 'invalid_track_source')
    end)

    test('API : proximité, anti-répétition et action inconnue', function()
        env.addPlayer(7, 'user')
        env.restart()
        env.locations[900] = {
            id = 900, kind = 'shop', name = 'Essai', model = 'm', scenario = 's', x = 10.0, y = 20.0, z = 30.0,
            heading = 0, blip = 1, blip_sprite = 1, blip_color = 1, active = 1,
        }
        Corky.Locations.load()
        env.clock = env.clock + 10000
        env.players[7].coords = vector3(500.0, 0.0, 0.0)
        local ok, message = Corky.Api.handle(7, 'mine', 900, {})
        eq(ok, false); eq(message, Corky.L('too_far'))
        env.players[7].coords = vector3(10.0, 20.0, 30.0)
        ok, message = Corky.Api.handle(7, 'mine', 900, {})
        eq(message, Corky.L('too_fast'))
        eq(Corky.Api.handle(7, 'effacerTout', 900, {}), false)
        env.locations[900] = nil
    end)
    test('API : suppression réservée au créateur', function()
        env.locations[900] = {
            id = 900, kind = 'shop', name = 'Essai', model = 'm', scenario = 's', x = 10.0, y = 20.0, z = 30.0,
            heading = 0, blip = 1, blip_sprite = 1, blip_color = 1, active = 1,
        }
        Corky.Locations.load()
        env.players[7].coords = vector3(10.0, 20.0, 30.0)
        local remove, asked = Corky.Albums.remove, nil
        Corky.Albums.remove = function(id, creator) asked = { id, creator }; return id == 5 end
        env.clock = env.clock + 10000
        eq(Corky.Api.handle(7, 'delete', 900, { id = 5, creatorId = 'autre' }), true)
        eq(asked[1], 5); eq(asked[2], tostring(Corky.Framework.characterId(7)))
        env.clock = env.clock + 10000
        eq(Corky.Api.handle(7, 'delete', 900, { id = 6 }), false)
        Corky.Albums.remove = remove
        env.locations[900] = nil
    end)
    test('API : droits de création par métier', function()
        Corky.Config.Creation.mode, Corky.Config.Creation.jobs = 'jobs', { 'musicien' }
        env.players[7].job = 'chomeur'
        eq(Corky.Api.canCreate(7), false)
        env.players[7].job = 'musicien'
        eq(Corky.Api.canCreate(7), true)
        Corky.Config.Creation.mode = 'ace'
        eq(Corky.Api.canCreate(7), false)
        Corky.Config.Creation.mode = 'everyone'
    end)
end
