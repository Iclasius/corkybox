-- Outils du staff. Chaque demande vérifie son propre droit, et chaque modification est journalisée.
Corky.Moderation = {}

local Mod = Corky.Moderation
local DB = Corky.ModDb
local V = Corky.Validation

local function failure(key, ...)
    return false, Corky.L(key, ...)
end

local function done(key, ...)
    return true, { message = Corky.L(key or 'staff_done', ...) }
end

local function text(value, max)
    if value == nil or value == '' then return '' end
    return V.text(value, 0, max) or ''
end

local function id(value)
    return V.integer(value, 1, 4294967295)
end

local function truthy(value)
    return value == true or value == 1
end

local function creator(value)
    return type(value) == 'string' and V.text(value, 1, 80) or nil
end

-- Renvoie le mot refusé présent dans le disque, ou nil.
function Mod.bannedWord(album)
    local words = DB.words()
    for _, word in ipairs(Corky.Config.Moderation.bannedWords) do words[#words + 1] = word end
    if #words == 0 then return nil end
    local parts = { album.title, album.artist, album.label, album.description, album.other, album.genre }
    for _, track in ipairs(album.tracks) do parts[#parts + 1] = track.title end
    local content = table.concat(parts, ' \n '):lower()
    for _, word in ipairs(words) do
        if content:find(word:lower(), 1, true) then return word end
    end
end

local function playerByCharacter(characterId)
    for _, raw in ipairs(GetPlayers()) do
        local source = tonumber(raw)
        if tostring(Corky.Framework.characterId(source) or '') == characterId then return source end
    end
end

local actions = {}
local function action(name, permission, fn)
    actions[name] = { permission = permission, run = fn }
end

action('reports', 'reports.view', function() return true, { reports = DB.reports() } end)

action('report.close', 'reports.view', function(ctx, data)
    if not id(data.id) or not DB.closeReport(id(data.id)) then return failure('album_missing') end
    ctx.log('report.close', 'report:' .. data.id)
    return done()
end)

action('albums', 'reports.view', function(_, data)
    return true, { albums = DB.search(text(data.text, 60), id(tonumber(data.text))) }
end)

action('album', 'reports.view', function(_, data)
    local albumId = id(data.id)
    local album = albumId and DB.album(albumId)
    if not album then return failure('album_missing') end
    album.suspended = truthy(album.suspended)
    album.versions = DB.versions(albumId)
    for _, version in ipairs(album.versions) do
        version.blocked, version.explicit = truthy(version.blocked), truthy(version.explicit)
        version.tracks = {}
        for _, track in ipairs(Corky.Albums.tracks(version.id)) do
            version.tracks[#version.tracks + 1] = {
                title = track.title, duration = track.duration,
                sourceType = track.source_type, sourceRef = track.source_ref,
            }
        end
    end
    album.stocks, album.copies, album.copyCount = DB.stocks(albumId), DB.copies(albumId), DB.copyCount(albumId)
    album.genres, album.shops = Corky.Config.Catalogue.genres, {}
    for _, entry in ipairs(Corky.Locations.list()) do
        if entry.kind == 'shop' then album.shops[#album.shops + 1] = { id = entry.id, name = entry.name } end
    end
    return true, album
end)

local function moderate(name, fn)
    action(name, 'album.moderate', function(ctx, data)
        local albumId = id(data.id)
        if not albumId or not DB.album(albumId) then return failure('album_missing') end
        fn(ctx, data, albumId, text(data.reason, 200))
        Corky.Devices.recheckSessions()
        ctx.log(name, 'album:' .. albumId, text(data.reason, 200))
        return done()
    end)
end

moderate('album.suspend', function(ctx, _, albumId, reason) DB.suspend(albumId, reason, ctx.actor) end)
moderate('album.restore', function(_, _, albumId) DB.restore(albumId) end)
moderate('cover.remove', function(_, _, albumId) DB.removeCover(albumId) end)
moderate('version.block', function(_, data, albumId) DB.blockVersion(albumId, id(data.versionId) or 0, true) end)
moderate('version.unblock', function(_, data, albumId) DB.blockVersion(albumId, id(data.versionId) or 0, false) end)

-- Le staff publie une nouvelle version au nom du créateur : l'ancienne reste dans l'historique.
action('album.edit', 'album.edit', function(ctx, data)
    local albumId = id(data.id)
    local album = albumId and DB.album(albumId)
    if not album or not album.versionId then return failure('album_missing') end
    local clean, field = Corky.Album.validate(data.album, Corky.Config.Catalogue, Corky.Config.Sources)
    if not clean then return failure('invalid', Corky.L(field)) end
    local ok, reason = Corky.Albums.publish(albumId, album.creator, id(data.versionId), clean)
    if not ok then return failure(reason) end
    ctx.log('album.edit', 'album:' .. albumId, text(data.reason, 200))
    return done()
end)

-- Stock et mise en vente d'un disque chez un disquaire, sans frais pour le créateur.
action('stock.set', 'album.edit', function(ctx, data)
    local albumId, shopId = id(data.id), id(data.shopId)
    local album = albumId and DB.album(albumId)
    if not album or not album.versionId then return failure('album_missing') end
    local shop = shopId and Corky.Locations.get(shopId)
    if not shop or shop.kind ~= 'shop' then return failure('location_missing') end
    local quantity = V.integer(data.quantity, 0, 100000)
    if (data.stockMode ~= 'unlimited' and data.stockMode ~= 'limited') or not quantity then
        return failure('invalid', Corky.L('invalid_stock'))
    end
    Corky.Albums.setOffer(shopId, albumId, data.visible == true, data.stockMode, quantity)
    ctx.log('stock.set', 'album:' .. albumId, text(data.reason, 200),
        { shop = shopId, visible = data.visible == true, stockMode = data.stockMode, quantity = quantity })
    return done()
end)

action('album.delete', 'album.delete', function(ctx, data)
    local albumId = id(data.id)
    if not albumId or not DB.album(albumId) then return failure('album_missing') end
    DB.suspend(albumId, text(data.reason, 200), ctx.actor) -- les exemplaires existants se taisent
    DB.delete(albumId)
    Corky.Devices.recheckSessions()
    ctx.log('album.purge', 'album:' .. albumId, text(data.reason, 200))
    return done()
end)

action('sanctions', 'sanctions', function()
    return true, { sanctions = DB.sanctions(), words = DB.words() }
end)

action('sanction.add', 'sanctions', function(ctx, data)
    local who, days = creator(data.creator), V.integer(data.days, 0, 3650)
    if not who or not days then return failure('invalid', Corky.L('invalid_sanction')) end
    DB.sanction(who, days, text(data.reason, 200))
    ctx.log('sanction.add', who, text(data.reason, 200), { days = days })
    return done()
end)

action('sanction.lift', 'sanctions', function(ctx, data)
    local who = creator(data.creator)
    if not who then return failure('invalid', Corky.L('invalid_sanction')) end
    DB.lift(who)
    ctx.log('sanction.lift', who)
    return done()
end)

local function wordAction(name, fn)
    action(name, 'sanctions', function(ctx, data)
        local word = type(data.word) == 'string' and V.text(data.word, 2, 40)
        if not word then return failure('invalid', Corky.L('invalid_word')) end
        fn(word:lower())
        ctx.log(name, word)
        return done()
    end)
end
wordAction('word.add', DB.addWord)
wordAction('word.remove', DB.removeWord)

action('money', 'money', function()
    return true, { orders = DB.orders(), balances = DB.balances() }
end)

action('balance.freeze', 'money', function(ctx, data)
    local who, shopId = creator(data.creator), id(data.shopId)
    if not who or not shopId or not DB.freeze(who, shopId, data.frozen == true) then return failure('nothing_here') end
    ctx.log(data.frozen == true and 'balance.freeze' or 'balance.unfreeze', who, nil, { shop = shopId })
    return done()
end)

-- Rend l'argent à l'acheteur connecté, reprend la recette et annule les numéros vendus.
action('order.refund', 'money', function(ctx, data)
    local order = id(data.id) and DB.order(id(data.id))
    if not order or (order.state ~= 'delivered' and order.state ~= 'review') then return failure('order_no_refund') end
    local buyer = playerByCharacter(order.buyer)
    if not buyer then return failure('buyer_offline') end
    if not DB.moveOrder(order.id, order.state, 'refunded') then return failure('order_no_refund') end
    if order.total > 0 and not Corky.Framework.addMoney(buyer, order.account, order.total, 'corkybox') then
        DB.moveOrder(order.id, 'refunded', order.state)
        return failure('server_error')
    end
    for _, line in ipairs(order.lines) do
        -- Une commande « à vérifier » n'a jamais crédité de recette.
        if order.state == 'delivered' and line.revenue > 0 then
            DB.takeRevenue(line.creator, order.shopId, line.revenue)
        end
        for serial in (line.serials or ''):gmatch('[^,]+') do
            if line.albumId == 0 then Corky.Instances.destroy(serial) else DB.destroyCopy(serial) end
        end
    end
    Corky.Devices.recheckSessions()
    ctx.log('order.refund', 'order:' .. order.id, text(data.reason, 200), { total = order.total })
    return done('order_refunded', order.total)
end)

-- Donne un exemplaire (ou un baladeur si albumId = 0) à un joueur connecté.
action('give', 'items', function(ctx, data)
    local target, albumId = id(data.target), V.integer(data.albumId, 0, 4294967295)
    if not target or not Corky.Framework.characterId(target) then return failure('player_missing') end
    if not albumId then return failure('album_missing') end
    local name, serial, metadata, versionId = Corky.Config.Items.player, nil, nil, nil
    if albumId == 0 then
        serial = Corky.Devices.newSerial('CBP')
        metadata = { serial = serial, description = 'Aucun CD  \nSérie ' .. serial }
    else
        local album = DB.album(albumId)
        versionId = album and album.versionId
        if not versionId then return failure('album_missing') end
        name, serial = Corky.Config.Items.cd, Corky.Devices.newSerial('CBCD')
        metadata = Corky.Devices.cdMetadata(serial, versionId, Corky.Instances.version(versionId))
    end
    if not Corky.Inventory.canCarry(target, name, metadata) then return failure('inventory_full') end
    if albumId == 0 then Corky.Instances.registerPlayer(serial) else DB.staffCopy(serial, albumId, versionId) end
    if not Corky.Inventory.add(target, name, metadata) then
        if albumId ~= 0 then DB.destroyCopy(serial) end
        return failure('inventory_full')
    end
    ctx.log('item.give', serial, text(data.reason, 200), { target = target, album = albumId })
    return done('item_given', serial)
end)

-- Annule un numéro précis et retire l'objet à un joueur connecté s'il l'a sur lui.
action('destroy', 'items', function(ctx, data)
    local serial = type(data.serial) == 'string' and data.serial:upper():match('^CB[PCD]+%-%x+%-%x+$')
    if not serial then return failure('device_unknown') end
    local isPlayer = serial:find('^CBP%-') ~= nil
    local changed
    if isPlayer then changed = Corky.Instances.destroy(serial) else changed = DB.destroyCopy(serial) end
    if not changed then return failure('device_unknown') end
    local name = isPlayer and Corky.Config.Items.player or Corky.Config.Items.cd
    for _, raw in ipairs(GetPlayers()) do
        local source = tonumber(raw)
        for _, entry in ipairs(Corky.Inventory.list(source, name)) do
            if entry.metadata.serial == serial then Corky.Inventory.remove(source, name, entry.slot) end
        end
    end
    Corky.Devices.recheckSessions()
    ctx.log('item.destroy', serial, text(data.reason, 200))
    return done()
end)

action('reviews', 'reports.view', function() return true, { reviews = Corky.SocialDb.moderationList() } end)

action('review.delete', 'album.moderate', function(ctx, data)
    local reviewId = id(data.id)
    local review = reviewId and Corky.SocialDb.review(reviewId)
    if not review or not Corky.SocialDb.deleteReview(reviewId) then return failure('review_missing') end
    ctx.log('review.delete', 'album:' .. review.albumId, '', { author = review.authorId })
    return done()
end)

action('logs', 'logs', function(_, data)
    return true, { logs = DB.logs(text(data.text, 60), V.integer(data.page, 1, 1000) or 1, data.staffOnly == true) }
end)

-- Renvoie ok et le résultat ou le message d'erreur.
function Mod.handle(source, name, data)
    if not Corky.ready then return failure('not_ready') end
    local entry = type(name) == 'string' and actions[name]
    if not entry then return failure('invalid', '?') end
    if not Corky.limiter.allow(source, 'staff.' .. name, 400) then return failure('too_fast') end
    if not Corky.Access.can(source, entry.permission) then
        Corky.Audit.record(source, 'access.denied', 'staff:' .. name)
        return failure('denied')
    end
    local ctx = {
        source = source,
        actor = tostring(Corky.Framework.characterId(source) or 'inconnu'):sub(1, 80),
        log = function(what, target, reason, details)
            Corky.Audit.record(source, 'staff.' .. what, target, details, reason ~= '' and reason or nil)
        end,
    }
    local ran, ok, result = pcall(entry.run, ctx, type(data) == 'table' and data or {})
    if not ran then
        print(('[corkybox] erreur sur l\'outil staff « %s » : %s'):format(name, ok))
        return failure('server_error')
    end
    return ok, result
end

RegisterNetEvent('corkybox:staff', function(requestId, name, data)
    local source = source
    if type(requestId) ~= 'number' then return end
    local ok, result = Mod.handle(source, name, data)
    TriggerClientEvent('corkybox:staff:result', source, requestId, ok, result)
end)
