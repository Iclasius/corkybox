-- Objets physiques : baladeur, CD, insertion et éjection.
-- Règle d'ordre : en cas de panne au milieu, on préfère perdre (réparable par le staff) que dupliquer.
Corky.Devices = {}

local D = Corky.Devices
local TYPES = { single = 'Single', ep = 'EP', album = 'Album' }
local busy = {} -- verrous en mémoire : joueur et série du baladeur
local sessions = {} -- joueur -> série du baladeur en cours d'écoute

local function failure(key, ...)
    return false, Corky.L(key, ...)
end

function D.supported()
    return Corky.Inventory ~= nil and Corky.Inventory.instances == true
end

function D.newSerial(prefix)
    return ('%s-%08X-%04X'):format(prefix, os.time() % 0x100000000, math.random(0, 0xFFFF))
end

-- Métadonnées affichées par l'inventaire. Aucune adresse audio.
function D.cdMetadata(serial, versionId, version)
    local lines = {
        ('%s · %s · %d piste(s) · %s'):format(version.artist, TYPES[version.type] or version.type,
            #version.tracks, version.year),
    }
    local function add(label, value)
        if value and value ~= '' then lines[#lines + 1] = label .. value end
    end
    add('Genre : ', version.genre)
    add('Label : ', version.label)
    add('', version.description)
    add('', version.other)
    if version.explicit then lines[#lines + 1] = 'Paroles crues' end
    lines[#lines + 1] = 'Série ' .. serial

    local cover = version.cover
    local bundled = cover:match('^library:(.+)$')
    if bundled then cover = 'nui://corkybox/web/covers/' .. bundled .. '.svg' end
    return {
        serial = serial, versionId = versionId, label = version.title,
        description = table.concat(lines, '  \n'), imageurl = cover,
    }
end

-- Exécute `fn` en tenant les verrous demandés ; refuse si l'un est pris.
local function locked(keys, fn)
    for _, key in ipairs(keys) do
        if busy[key] then return failure('too_fast') end
    end
    for _, key in ipairs(keys) do busy[key] = true end
    local ran, ok, result = pcall(fn)
    for _, key in ipairs(keys) do busy[key] = nil end
    if not ran then
        print('[corkybox] erreur sur un objet : ' .. tostring(ok))
        return failure('server_error')
    end
    return ok, result
end

-- Objet présent à cet emplacement du joueur, s'il porte le bon nom.
local function item(source, slot, name)
    if type(slot) ~= 'number' then return nil end
    local found = Corky.Inventory.getSlot(source, slot)
    if found and found.name == name then return found end
end

local function holds(source, serial)
    for _, entry in ipairs(Corky.Inventory.list(source, Corky.Config.Items.cd)) do
        if entry.metadata.serial == serial then return true end
    end
    return false
end

-- Série du baladeur à cet emplacement ; attribuée à la première utilisation.
local function playerSerial(source, slot)
    local found = item(source, slot, Corky.Config.Items.player)
    if not found then return nil, 'device_missing' end
    local serial = found.metadata.serial
    if not serial then
        serial = D.newSerial('CBP')
        found.metadata.serial = serial
        Corky.Inventory.setMetadata(source, slot, found.metadata)
    end
    Corky.Instances.registerPlayer(serial)
    if Corky.Instances.playerState(serial) == 'destroyed' then return nil, 'device_destroyed' end
    return serial
end

-- La fiche suit l'objet : elle indique le CD qu'il contient.
local function label(source, slot, serial, title)
    local found = item(source, slot, Corky.Config.Items.player)
    if not found or found.metadata.serial ~= serial then return end
    found.metadata.description = (title and ('CD inséré : ' .. title) or 'Aucun CD') .. '  \nSérie ' .. serial
    Corky.Inventory.setMetadata(source, slot, found.metadata)
end

local function state(source, slot, serial)
    local result = { slot = slot, serial = serial, available = {} }
    local row = Corky.Instances.inPlayer(serial)
    if row then
        local version = Corky.Instances.version(row.versionId)
        result.cd = {
            serial = row.serial, title = version.title, artist = version.artist, type = TYPES[version.type],
            cover = version.cover, explicit = version.explicit, tracks = version.tracks,
        }
    end
    for _, entry in ipairs(Corky.Inventory.list(source, Corky.Config.Items.cd)) do
        local cd = entry.metadata.serial and Corky.Instances.get(entry.metadata.serial)
        if cd and cd.state == 'inventory' then
            local version = Corky.Instances.version(cd.versionId)
            result.available[#result.available + 1] = {
                slot = entry.slot, serial = cd.serial, title = version.title, artist = version.artist,
                cover = version.cover,
            }
        end
    end
    table.sort(result.available, function(a, b) return a.slot < b.slot end)
    return result
end

function D.open(source, slot)
    return locked({ 'p:' .. source }, function()
        local serial, problem = playerSerial(source, slot)
        if not serial then return failure(problem) end
        return true, state(source, slot, serial)
    end)
end

function D.insert(source, slot, cdSlot)
    return locked({ 'p:' .. source }, function()
        local serial, problem = playerSerial(source, slot)
        if not serial then return failure(problem) end
        return locked({ 'd:' .. serial }, function()
            local cd = item(source, cdSlot, Corky.Config.Items.cd)
            local cdSerial = cd and cd.metadata.serial
            local row = cdSerial and Corky.Instances.get(cdSerial)
            if not row or row.state ~= 'inventory' then return failure('cd_invalid') end
            if Corky.Instances.inPlayer(serial) then return failure('device_full') end

            -- Relu après les attentes de la base : l'emplacement a pu changer.
            cd = item(source, cdSlot, Corky.Config.Items.cd)
            if not cd or cd.metadata.serial ~= cdSerial then return failure('cd_invalid') end
            if not Corky.Inventory.remove(source, Corky.Config.Items.cd, cdSlot) then return failure('cd_invalid') end

            local ran, inserted = pcall(Corky.Instances.insert, cdSerial, serial)
            if not ran or not inserted then
                if not Corky.Inventory.add(source, Corky.Config.Items.cd, cd.metadata) then
                    Corky.Audit.record(source, 'cd.lost', 'cd:' .. cdSerial, { step = 'insert' })
                end
                return failure('server_error')
            end
            local version = Corky.Instances.version(row.versionId)
            label(source, slot, serial, version.title)
            Corky.Audit.record(source, 'cd.insert', 'cd:' .. cdSerial, { player = serial })
            return true, state(source, slot, serial)
        end)
    end)
end

function D.eject(source, slot)
    return locked({ 'p:' .. source }, function()
        local serial, problem = playerSerial(source, slot)
        if not serial then return failure(problem) end
        return locked({ 'd:' .. serial }, function()
            local row = Corky.Instances.inPlayer(serial)
            if not row then return failure('device_empty') end
            local metadata = D.cdMetadata(row.serial, row.versionId, Corky.Instances.version(row.versionId))

            local found = item(source, slot, Corky.Config.Items.player)
            if not found or found.metadata.serial ~= serial then return failure('device_missing') end
            -- Si le CD est déjà dans l'inventaire (retour arrière après une panne), on ne le recrée pas.
            local already = holds(source, row.serial)
            if not already and not Corky.Inventory.canCarry(source, Corky.Config.Items.cd, metadata) then
                return failure('inventory_full')
            end
            if not Corky.Instances.eject(row.serial, serial) then return failure('device_empty') end
            if not already and not Corky.Inventory.add(source, Corky.Config.Items.cd, metadata) then
                Corky.Instances.insert(row.serial, serial)
                return failure('inventory_full')
            end
            label(source, slot, serial, nil)
            Corky.Audit.record(source, 'cd.eject', 'cd:' .. row.serial, { player = serial })
            return true, state(source, slot, serial)
        end)
    end)
end

-- Emplacement du baladeur : celui annoncé, sinon retrouvé par sa série (l'objet a pu être déplacé).
function D.locate(source, slot, serial)
    local found = item(source, slot, Corky.Config.Items.player)
    if found and (not serial or found.metadata.serial == serial) then return slot end
    local fallback
    for _, entry in ipairs(Corky.Inventory.list(source, Corky.Config.Items.player)) do
        if serial and entry.metadata.serial == serial then return entry.slot end
        fallback = fallback or entry.slot
    end
    -- Sans série précise (raccourci clavier), le premier baladeur convient.
    return fallback
end

local function owns(source, serial)
    for _, entry in ipairs(Corky.Inventory.list(source, Corky.Config.Items.player)) do
        if entry.metadata.serial == serial then return true end
    end
    return false
end

-- Adresse d'une piste du CD inséré : vérifiée à chaque piste, jamais écrite sur les objets.
function D.source(source, slot, position)
    return locked({ 'p:' .. source }, function()
        local serial, problem = playerSerial(source, slot)
        if not serial then return failure(problem) end
        local row = Corky.Instances.inPlayer(serial)
        if not row then return failure('device_empty') end
        if Corky.ModDb.blocked(row.albumId, row.versionId) then return failure('album_suspended') end
        position = Corky.Validation.integer(position, 1, 500)
        local track = position and Corky.Instances.trackSource(row.versionId, position)
        if not track then return failure('track_missing') end

        local result = { position = position, cdSerial = row.serial }
        if track.type == 'library' then
            local entry = Corky.Sources.libraryEntry(Corky.Config.Sources, track.ref)
            if not entry then return failure('track_missing') end
            result.file = entry.file
        else
            -- La liste des domaines a pu changer depuis la publication.
            result.url = Corky.Sources.url(track.ref, Corky.Config.Sources.audioDomains,
                Corky.Config.Sources.audioExtensions)
            if not result.url then return failure('track_missing') end
        end
        sessions[source] = serial
        return true, result
    end)
end

local function halt(source)
    sessions[source] = nil
    TriggerClientEvent('corkybox:device:halt', source)
end

-- Coupe l'écoute dès que le joueur n'a plus le baladeur (donné, volé, rangé, jeté).
function D.checkSessions()
    for source, serial in pairs(sessions) do
        if not owns(source, serial) then halt(source) end
    end
end

-- Après une sanction : coupe les écoutes d'un disque bloqué ou d'un numéro annulé.
function D.recheckSessions()
    for source, serial in pairs(sessions) do
        local row = Corky.Instances.inPlayer(serial)
        if not row or Corky.ModDb.blocked(row.albumId, row.versionId) then halt(source) end
    end
end

-- Piste illisible signalée par le lecteur : visible par le staff dans le journal.
function D.trackError(source, slot, position)
    local serial = sessions[source]
    local row = serial and Corky.Instances.inPlayer(serial)
    position = Corky.Validation.integer(position, 1, 500)
    if row and position then
        Corky.Audit.record(source, 'track.error', 'album:' .. row.albumId, { piste = position }, 'piste ' .. position)
    end
    return true, {}
end

function D.forget(source)
    sessions[source] = nil
end

-- Exemplaire personnel du créateur : un seul par disque.
function D.giftCopy(source, creatorId, albumId)
    if not D.supported() then return failure('items_unsupported') end
    return locked({ 'p:' .. source }, function()
        local versionId = Corky.Instances.currentVersionId(albumId, creatorId)
        if not versionId then return failure('album_missing') end
        if Corky.ModDb.blocked(albumId, versionId) then return failure('album_suspended') end
        local serial = D.newSerial('CBCD')
        local metadata = D.cdMetadata(serial, versionId, Corky.Instances.version(versionId))
        if not Corky.Inventory.canCarry(source, Corky.Config.Items.cd, metadata) then return failure('inventory_full') end
        if not Corky.Instances.createGift(serial, albumId, versionId) then return failure('copy_claimed') end
        if not Corky.Inventory.add(source, Corky.Config.Items.cd, metadata) then
            Corky.Instances.delete(serial)
            return failure('inventory_full')
        end
        Corky.Audit.record(source, 'cd.gift', 'cd:' .. serial, { album = albumId })
        return true, { message = Corky.L('copy_given'), serial = serial }
    end)
end

local ACTIONS = { open = D.open, insert = D.insert, eject = D.eject, source = D.source, error = D.trackError }
local DELAYS = { open = 500, insert = 500, eject = 500, source = 250, error = 5000 }

RegisterNetEvent('corkybox:device', function(action, slot, extra, serial)
    local source = source
    local handler = type(action) == 'string' and ACTIONS[action]
    if not handler or not Corky.ready then return end
    local ok, result
    if not D.supported() then
        ok, result = failure('items_unsupported')
    elseif not Corky.limiter.allow(source, 'device.' .. action, DELAYS[action]) then
        ok, result = failure('too_fast')
    else
        slot = D.locate(source, slot, type(serial) == 'string' and serial or nil)
        ok, result = handler(source, slot, extra)
    end
    TriggerClientEvent('corkybox:device:result', source, action, ok, result)
end)

AddEventHandler('playerDropped', function()
    D.forget(source)
end)

CreateThread(function()
    while true do
        Wait(2000)
        if Corky.ready and D.supported() then
            local ran, problem = pcall(D.checkSessions)
            if not ran then print('[corkybox] contrôle des baladeurs : ' .. tostring(problem)) end
        end
    end
end)

local function reply(source, message)
    if source == 0 then return print('[corkybox] ' .. message) end
    Corky.notifyRaw(source, message, 'info')
end

-- Staff : donner un baladeur, en attendant la vente en boutique (lot 4).
RegisterCommand('corkyboxbaladeur', function(source, args)
    if not Corky.ready or not D.supported() then return reply(source, Corky.L('items_unsupported')) end
    if not Corky.Access.can(source, 'devices.manage') then return reply(source, Corky.L('denied')) end
    local target = tonumber(args[1]) or source
    if target == 0 or not Corky.Framework.characterId(target) then return reply(source, Corky.L('player_missing')) end
    local serial = D.newSerial('CBP')
    local metadata = { serial = serial, description = 'Aucun CD  \nSérie ' .. serial }
    local name = Corky.Config.Items.player
    if not Corky.Inventory.canCarry(target, name, metadata) or not Corky.Inventory.add(target, name, metadata) then
        return reply(source, Corky.L('inventory_full'))
    end
    Corky.Instances.registerPlayer(serial)
    Corky.Audit.record(source, 'player.give', 'player:' .. serial, { target = target })
    reply(source, Corky.L('player_given', serial))
end, false)

-- Staff : destruction confirmée. L'absence d'un objet ne détruit jamais rien.
RegisterCommand('corkyboxdetruire', function(source, args)
    if not Corky.ready then return end
    if not Corky.Access.can(source, 'devices.manage') then return reply(source, Corky.L('denied')) end
    local serial = tostring(args[1] or ''):upper()
    if not Corky.Instances.destroy(serial) then return reply(source, Corky.L('device_unknown')) end
    for listener, listening in pairs(sessions) do
        if listening == serial then halt(listener) end
    end
    Corky.Audit.record(source, 'player.destroy', 'player:' .. serial)
    reply(source, Corky.L('device_marked', serial))
end, false)
