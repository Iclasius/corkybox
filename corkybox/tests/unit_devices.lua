-- Insertion et éjection : inventaire et registre remplacés par des versions en mémoire.
return function(test, eq, env)
    env.restart()
    env.addPlayer(21, 'user')

    local slots, cds, players, full, addFails = {}, {}, {}, false, false
    local CD, PLAYER = Corky.Config.Items.cd, Corky.Config.Items.player

    local function copy(value)
        local out = {}
        for key, item in pairs(value) do out[key] = item end
        return out
    end

    Corky.Inventory = {
        instances = true,
        getSlot = function(_, slot)
            local found = slots[slot]
            return found and { name = found.name, slot = slot, metadata = copy(found.metadata) }
        end,
        setMetadata = function(_, slot, metadata) slots[slot].metadata = copy(metadata) end,
        list = function(_, name)
            local out = {}
            for slot, found in pairs(slots) do
                if found.name == name then out[#out + 1] = { slot = slot, metadata = copy(found.metadata) } end
            end
            return out
        end,
        canCarry = function() return not full end,
        add = function(_, name, metadata)
            if full or addFails then return false end
            local slot = 1
            while slots[slot] do slot = slot + 1 end
            slots[slot] = { name = name, metadata = copy(metadata) }
            return true
        end,
        remove = function(_, name, slot)
            if not slots[slot] or slots[slot].name ~= name then return false end
            slots[slot] = nil
            return true
        end,
    }

    Corky.ModDb.blocked = function() return false end
    local I = Corky.Instances
    I.registerPlayer = function(serial) players[serial] = players[serial] or 'active' end
    I.playerState = function(serial) return players[serial] end
    I.get = function(serial) return cds[serial] and copy(cds[serial]) end
    I.inPlayer = function(player)
        for _, cd in pairs(cds) do
            if cd.playerSerial == player then return copy(cd) end
        end
    end
    I.insert = function(serial, player)
        local cd = cds[serial]
        if not cd or cd.state ~= 'inventory' or I.inPlayer(player) then return false end
        cd.state, cd.playerSerial = 'inserted', player
        return true
    end
    I.eject = function(serial, player)
        local cd = cds[serial]
        if not cd or cd.playerSerial ~= player then return false end
        cd.state, cd.playerSerial = 'inventory', nil
        return true
    end
    I.version = function()
        return { title = 'Titre', artist = 'Artiste', type = 'single', year = 2000, genre = 'Rock', label = '',
            description = '', other = '', explicit = false, cover = 'library:vinyle', tracks = { 'Un' } }
    end
    I.currentVersionId = function(albumId, creator) return albumId == 1 and creator == 'moi' and 10 or nil end
    local gifted = false
    I.createGift = function(serial)
        if gifted then return false end
        gifted = true
        cds[serial] = { serial = serial, versionId = 10, state = 'inventory' }
        return true
    end
    I.delete = function(serial) cds[serial] = nil; gifted = false end

    local D = Corky.Devices
    local function count(name)
        local total = 0
        for _, found in pairs(slots) do
            if found.name == name then total = total + 1 end
        end
        return total
    end
    local function reset()
        slots = { [1] = { name = PLAYER, metadata = {} }, [2] = { name = CD, metadata = { serial = 'A' } },
            [3] = { name = CD, metadata = { serial = 'B' } } }
        cds = { A = { serial = 'A', versionId = 10, state = 'inventory' },
            B = { serial = 'B', versionId = 10, state = 'inventory' } }
        players, full, addFails, gifted = {}, false, false, false
    end

    test('T15 insertion : un seul CD, retiré une fois de l\'inventaire', function()
        reset()
        local ok, state = D.insert(21, 1, 2)
        eq(ok, true); eq(state.cd.serial, 'A'); eq(count(CD), 1); eq(cds.A.state, 'inserted')
        eq(D.insert(21, 1, 3), false, 'second CD')
        eq(count(CD), 1); eq(cds.B.state, 'inventory')
        eq(slots[1].metadata.serial ~= nil, true, 'série attribuée')
    end)
    test('insertion refusée : objet inconnu, série absente du registre, mauvais emplacement', function()
        reset()
        slots[4] = { name = CD, metadata = { serial = 'FAUX' } }
        eq(D.insert(21, 1, 4), false); eq(D.insert(21, 1, 1), false); eq(D.insert(21, 2, 3), false)
        eq(D.insert(21, 1, 99), false); eq(count(CD), 3)
    end)
    test('T16 éjection : même série ; inventaire plein, le CD reste inséré', function()
        reset()
        D.insert(21, 1, 2)
        full = true
        eq(D.eject(21, 1), false); eq(cds.A.state, 'inserted'); eq(count(CD), 1)
        full, addFails = false, true
        eq(D.eject(21, 1), false); eq(cds.A.state, 'inserted'); eq(count(CD), 1)
        addFails = false
        eq(D.eject(21, 1), true); eq(cds.A.state, 'inventory'); eq(count(CD), 2)
        eq(D.eject(21, 1), false, 'déjà vide'); eq(count(CD), 2)
    end)
    test('éjection après retour arrière de l\'inventaire : pas de second exemplaire', function()
        reset()
        D.insert(21, 1, 2)
        slots[2] = { name = CD, metadata = { serial = 'A' } }
        eq(D.eject(21, 1), true); eq(count(CD), 2)
    end)
    test('T17 le CD suit le baladeur ; T19 détruit par le staff, plus rien ne sort', function()
        reset()
        D.insert(21, 1, 2)
        local device = slots[1]
        slots = { [5] = device } -- arrivé chez un autre détenteur
        local ok, state = D.open(21, 5)
        eq(ok, true); eq(state.cd.serial, 'A')
        players[device.metadata.serial] = 'destroyed'
        eq(D.eject(21, 5), false); eq(count(CD), 0)
    end)
    test('T21 lecture : adresse donnée seulement pour le CD inséré, coupée si le baladeur part', function()
        reset()
        Corky.Config.Sources.audioDomains = { 'audio.test' }
        I.trackSource = function(_, position)
            if position == 1 then return { type = 'url', ref = 'https://audio.test/a.mp3' } end
            if position == 2 then return { type = 'url', ref = 'https://ailleurs.test/a.mp3' } end
        end
        eq(D.source(21, 1, 1), false, 'baladeur vide')
        D.insert(21, 1, 2)
        local ok, result = D.source(21, 1, 1)
        eq(ok, true); eq(result.url, 'https://audio.test/a.mp3'); eq(result.cdSerial, 'A')
        eq(D.source(21, 1, 2), false, 'domaine non autorisé'); eq(D.source(21, 1, 9), false)
        env.sent = {}
        D.checkSessions()
        eq(env.last('corkybox:device:halt'), nil)
        local device = slots[1]
        eq(D.locate(21, 7, device.metadata.serial), 1, 'retrouvé par sa série')
        slots[1] = nil
        D.checkSessions()
        eq(env.last('corkybox:device:halt').target, 21)
        eq(D.locate(21, 1, device.metadata.serial), nil)
    end)
    test('exemplaire offert : un seul, annulé si l\'inventaire refuse', function()
        reset()
        slots = {}
        addFails = true
        eq(D.giftCopy(21, 'moi', 1), false); eq(count(CD), 0); eq(gifted, false)
        addFails = false
        eq(D.giftCopy(21, 'autre', 1), false, 'pas le créateur')
        eq(D.giftCopy(21, 'moi', 1), true); eq(D.giftCopy(21, 'moi', 1), false); eq(count(CD), 1)
        local found = slots[1].metadata
        eq(found.label, 'Titre'); eq(found.description:find('https://', 1, true), nil, 'aucune adresse audio')
    end)
end
