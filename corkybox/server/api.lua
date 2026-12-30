-- Point d'entrée unique des demandes de l'interface boutique et studio.
-- Chaque demande est revérifiée : joueur, proximité, droits, propriété, saisie.
Corky.Api = {}

local actions = {}
Corky.Api.actions = actions -- social.lua y ajoute les siennes

local function failure(key, ...)
    return false, Corky.L(key, ...)
end

function Corky.Api.canCreate(source)
    local creation = Corky.Config.Creation
    if creation.mode == 'everyone' then return true end
    if creation.mode == 'ace' then return IsPlayerAceAllowed(source, 'corkybox.create') end
    local job = Corky.Framework.job(source)
    for _, allowed in ipairs(creation.jobs) do
        if job == allowed then return true end
    end
    return false
end

local function near(source, location)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end
    local distance = #(GetEntityCoords(ped) - vector3(location.x, location.y, location.z))
    return distance <= Corky.Config.Locations.interactDistance + 1.5
end

-- Données nécessaires à l'ouverture de la fenêtre.
function Corky.Api.openState(source, location)
    local shops = {}
    for _, entry in ipairs(Corky.Locations.list()) do
        if entry.kind == 'shop' then shops[#shops + 1] = { id = entry.id, name = entry.name } end
    end
    local library = {}
    for _, entry in ipairs(Corky.Config.Sources.library) do
        library[#library + 1] = { id = entry.id, title = entry.title }
    end
    local catalogue = Corky.Config.Catalogue
    return {
        location = { id = location.id, kind = location.kind, name = location.name },
        canCreate = Corky.Api.canCreate(source),
        shops = shops,
        library = library,
        allowsUrl = #Corky.Config.Sources.audioDomains > 0,
        audioDomains = Corky.Config.Sources.audioDomains,
        uploadPage = Corky.Config.Sources.uploadPage,
        allowsImageUrl = #Corky.Config.Sources.imageDomains > 0,
        genres = catalogue.genres,
        allGenres = Corky.Catalogue.genres(),
        covers = catalogue.covers,
        maxTracks = catalogue.maxTracks,
        types = catalogue.types,
        previewSeconds = catalogue.previewSeconds,
        price = Corky.Config.Price,
        canSell = Corky.Devices.supported(),
        playerPrice = Corky.Economy.playerPrice(location.id),
        maxPerLine = Corky.Config.Economy.maxPerLine,
        creationFeePerTrack = Corky.Config.Economy.creationFeePerTrack,
        demo = Corky.Demo.list(),
    }
end

local function shopOnly(ctx)
    return ctx.location.kind == 'shop'
end

function actions.list(ctx, data)
    if not shopOnly(ctx) then return failure('not_here') end
    return true, Corky.Catalogue.query(ctx.location.id, data)
end

function actions.detail(ctx, data)
    local id = Corky.Validation.integer(data.id, 1, 4294967295)
    local album = shopOnly(ctx) and id and Corky.Catalogue.detail(ctx.location.id, id)
    if not album then return failure('album_missing') end
    return true, Corky.Social.sheet(ctx, album)
end

function actions.preview(ctx, data)
    local id = Corky.Validation.integer(data.id, 1, 4294967295)
    local position = Corky.Validation.integer(data.position, 1, 500)
    local source = shopOnly(ctx) and id and position
        and Corky.Catalogue.previewSource(ctx.location.id, id, position)
    if not source then return failure('track_missing') end
    if source.type == 'library' then
        local entry = Corky.Sources.libraryEntry(Corky.Config.Sources, source.ref)
        if not entry then return failure('track_missing') end
        return true, { file = entry.file }
    end
    -- La liste des domaines a pu changer depuis la publication.
    local url = Corky.Sources.url(source.ref, Corky.Config.Sources.audioDomains, Corky.Config.Sources.audioExtensions)
    if not url then return failure('track_missing') end
    return true, { url = url }
end

function actions.mine(ctx)
    local albums = Corky.Albums.mine(ctx.characterId)
    local copies = Corky.Devices.supported()
    local gifted = copies and #albums > 0 and Corky.Instances.giftedAlbums(ctx.characterId) or {}
    for _, album in ipairs(albums) do album.copyAvailable = copies and not gifted[album.id] end
    return true, { albums = albums }
end

-- Exemplaire offert non encore reçu (inventaire plein, ou disque publié avant le lot 3).
function actions.copy(ctx, data)
    local albumId = Corky.Validation.integer(data.id, 1, 4294967295)
    if not albumId then return failure('album_missing') end
    return Corky.Devices.giftCopy(ctx.source, ctx.characterId, albumId)
end

function actions.report(ctx, data)
    if not shopOnly(ctx) then return failure('not_here') end
    local albumId = Corky.Validation.integer(data.id, 1, 4294967295)
    if not albumId or not Corky.Catalogue.detail(ctx.location.id, albumId) then return failure('album_missing') end
    local reason = Corky.Validation.text(data.reason, 3, 200)
    if not reason then return failure('invalid', Corky.L('invalid_reason')) end
    Corky.ModDb.report(albumId, ctx.characterId, reason)
    Corky.Audit.record(ctx.source, 'album.report', 'album:' .. albumId, nil, reason)
    return true, { message = Corky.L('report_sent') }
end

function actions.buy(ctx, data)
    if not shopOnly(ctx) then return failure('not_here') end
    return Corky.Economy.buy(ctx, data)
end

-- Recettes du joueur, tous disquaires, et ses dernières ventes.
function actions.revenue(ctx, data)
    local V = Corky.Validation
    local filters = {
        albumId = V.integer(data.albumId, 1, 4294967295), shopId = V.integer(data.shopId, 1, 4294967295),
        days = V.integer(data.days, 1, 365),
    }
    local me = ctx.characterId
    return true, { shopId = ctx.location.id, balances = Corky.Orders.balances(me),
        sales = Corky.Orders.sales(me, filters), withdrawals = Corky.Orders.withdrawals(me, filters),
        profit = Corky.Orders.profit(me), stats = Corky.Social.stats(me) }
end

function actions.withdraw(ctx, data)
    if not shopOnly(ctx) then return failure('not_here') end
    return Corky.Economy.withdraw(ctx, data)
end

function actions.edit(ctx, data)
    local id = Corky.Validation.integer(data.id, 1, 4294967295)
    local album = id and Corky.Albums.forEdit(id, ctx.characterId)
    if not album then return failure('album_missing') end
    return true, album
end

-- Contrôle que les adresses nouvellement saisies répondent.
local function unreachable(album, known)
    local config = Corky.Config.Sources
    if not config.checkReachable then return nil end
    for index, track in ipairs(album.tracks) do
        if track.sourceType == 'url' and not known[track.sourceRef] then
            local ok, reason = Corky.Reachability.check(track.sourceRef, 'audio', config.maxAudioBytes)
            if not ok then return Corky.L('source_unreachable', index, reason) end
        end
    end
    if not album.cover:find('^library:') and not known[album.cover] then
        local ok, reason = Corky.Reachability.check(album.cover, 'image')
        if not ok then return Corky.L('cover_unreachable', reason) end
    end
end

-- Vérifié avant tout appel réseau. Renvoie le message de refus, ou nil.
function Corky.Api.publishLimit(characterId)
    local wait, perDay = Corky.Config.Creation.publishCooldownMinutes, Corky.Config.Creation.publishPerDay
    if wait <= 0 and perDay <= 0 then return nil end
    local row = Corky.Albums.publications(characterId) or {}
    local since, today = tonumber(row.since), tonumber(row.today) or 0
    if perDay > 0 and today >= perDay then return Corky.L('publish_day_limit', perDay) end
    if wait > 0 and since and since < wait * 60 then
        return Corky.L('publish_wait', math.ceil((wait * 60 - since) / 60))
    end
end

function actions.save(ctx, data)
    if not Corky.Api.canCreate(ctx.source) then return failure('denied') end
    if Corky.ModDb.sanctioned(ctx.characterId) then return failure('publish_banned') end
    local album, field, index = Corky.Album.validate(data.album, Corky.Config.Catalogue, Corky.Config.Sources)
    if not album then
        local label = Corky.L(field)
        if index then label = Corky.L('track_field', index, label) end
        return failure('invalid', label)
    end

    local word = Corky.Moderation.bannedWord(album)
    if word then return failure('banned_word', word) end

    local albumId = data.id ~= nil and Corky.Validation.integer(data.id, 1, 4294967295)
    local known = {}
    if data.id ~= nil then
        local existing = albumId and Corky.Albums.forEdit(albumId, ctx.characterId)
        if not existing then return failure('album_missing') end
        for _, track in ipairs(existing.tracks) do known[track.sourceRef] = true end
        known[existing.cover] = true
    elseif Corky.Albums.countByCreator(ctx.characterId) >= Corky.Config.Catalogue.maxAlbumsPerCreator then
        return failure('album_limit')
    end

    local created = not albumId
    local limit = Corky.Api.publishLimit(ctx.characterId)
    if limit then return false, limit end
    -- Les vérifications d'adresses coûtent au réseau du serveur : une série toutes les 10 s au plus.
    if not Corky.limiter.allow(ctx.source, 'api.reach', 10000) then return failure('too_fast') end
    local problem = unreachable(album, known)
    if problem then return false, problem end

    local fee = created and #album.tracks * Corky.Config.Economy.creationFeePerTrack or 0
    if not Corky.Economy.charge(ctx.source, fee) then return failure('not_enough_money') end

    if albumId then
        local ok, reason = Corky.Albums.publish(albumId, ctx.characterId,
            Corky.Validation.integer(data.versionId, 1, 4294967295), album)
        if not ok then return failure(reason) end
        Corky.Audit.record(ctx.source, 'album.publish', 'album:' .. albumId, { title = album.title })
    else
        local ran, result = pcall(Corky.Albums.create, ctx.characterId, album)
        if not ran then
            Corky.Economy.refund(ctx.source, fee)
            error(result)
        end
        albumId = result
        Corky.Audit.record(ctx.source, 'album.create', 'album:' .. albumId, { title = album.title })
        Corky.Orders.addCost(ctx.characterId, albumId, 'creation', fee)
    end
    local message = Corky.L('album_saved')
    if created and Corky.Devices.supported() then
        local given, result = Corky.Devices.giftCopy(ctx.source, ctx.characterId, albumId)
        message = message .. ' ' .. (given and result.message or Corky.L('copy_later', result))
    end
    return true, { id = albumId, message = message }
end

function actions.offer(ctx, data)
    if not Corky.Api.canCreate(ctx.source) then return failure('denied') end
    local albumId = Corky.Validation.integer(data.id, 1, 4294967295)
    if not albumId or not Corky.Albums.ownedBy(albumId, ctx.characterId) then return failure('album_missing') end
    local shopId = Corky.Validation.integer(data.shopId, 1, 4294967295)
    local shop = shopId and Corky.Locations.get(shopId)
    if not shop or shop.kind ~= 'shop' then return failure('location_missing') end
    if data.stockMode ~= 'unlimited' and data.stockMode ~= 'limited' then return failure('invalid', Corky.L('invalid_stock')) end
    local quantity = 0
    if data.stockMode == 'limited' then
        quantity = Corky.Validation.integer(data.quantity, 0, 100000)
        if not quantity then return failure('invalid', Corky.L('invalid_stock')) end
    end
    local visible = data.visible == true
    local rate = Corky.Config.Economy.restockFeePerUnit
    if rate > 0 and data.stockMode == 'limited' then
        local added = quantity - (Corky.Orders.offerQuantity(shopId, albumId) or 0)
        local cost = math.max(0, added) * rate
        if not Corky.Economy.charge(ctx.source, cost) then return failure('not_enough_money') end
        Corky.Orders.addCost(ctx.characterId, albumId, 'restock', cost)
    end
    Corky.Albums.setOffer(shopId, albumId, visible, data.stockMode, quantity)
    Corky.Audit.record(ctx.source, 'album.offer', 'album:' .. albumId,
        { shop = shopId, visible = visible, stockMode = data.stockMode, quantity = quantity })
    return true, { message = Corky.L(visible and 'offer_saved' or 'offer_removed') }
end

function actions.delete(ctx, data)
    local albumId = Corky.Validation.integer(data.id, 1, 4294967295)
    if not albumId or not Corky.Albums.remove(albumId, ctx.characterId) then return failure('album_missing') end
    Corky.Audit.record(ctx.source, 'album.delete', 'album:' .. albumId)
    return true, { message = Corky.L('album_deleted') }
end

local DELAYS = { favorite = 500, library = 500, ranking = 500, review = 2000, reviewDelete = 1000, reviewReport = 2000, report = 3000, buy = 1500, revenue = 500, withdraw = 1500, delete = 1000, copy = 1000, list = 250, detail = 250, preview = 500, mine = 500, edit = 500, save = 3000, offer = 500 }

-- Traite une demande ; renvoie ok et le résultat ou le message d'erreur.
function Corky.Api.handle(source, action, locationId, data)
    if not Corky.ready then return failure('not_ready') end
    local handler = type(action) == 'string' and actions[action]
    if not handler then return failure('invalid', action and tostring(action):sub(1, 20) or '?') end
    if not Corky.limiter.allow(source, 'api.' .. action, DELAYS[action]) then return failure('too_fast') end

    local id = Corky.Validation.integer(locationId, 1, 4294967295)
    local location = id and Corky.Locations.get(id)
    if not location or not near(source, location) then return failure('too_far') end
    local characterId = Corky.Framework.characterId(source)
    if not characterId then return failure('not_ready') end

    local ok, success, result = pcall(handler,
        { source = source, location = location, characterId = tostring(characterId):sub(1, 80) },
        type(data) == 'table' and data or {})
    if not ok then
        print(('[corkybox] erreur sur la demande « %s » : %s'):format(action, success))
        return failure('server_error')
    end
    return success, result
end

RegisterNetEvent('corkybox:api', function(requestId, action, locationId, data)
    local source = source
    if type(requestId) ~= 'number' then return end
    local ok, result = Corky.Api.handle(source, action, locationId, data)
    TriggerClientEvent('corkybox:api:result', source, requestId, ok, result)
end)
