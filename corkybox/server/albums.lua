-- Albums, versions et offres. Les tables de versions et de pistes ne sont jamais modifiées.
Corky.Albums = {}

local function insertVersion(albumId, number, album)
    local versionId = MySQL.insert.await(
        'INSERT INTO cb_album_versions (album_id, version_number, title, artist, label, description, other_info, '
            .. 'year, genre, explicit, type, track_count, cover, created_at) '
            .. 'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())',
        { albumId, number, album.title, album.artist, album.label, album.description, album.other,
            album.year, album.genre, album.explicit and 1 or 0, album.type, #album.tracks, album.cover })
    assert(versionId, 'version non créée')

    -- Une seule instruction : toutes les pistes sont écrites, ou aucune.
    local rows, values = {}, {}
    for position, track in ipairs(album.tracks) do
        rows[#rows + 1] = track.duration and '(?, ?, ?, ?, ?, ?)' or '(?, ?, ?, NULL, ?, ?)'
        values[#values + 1] = versionId
        values[#values + 1] = position
        values[#values + 1] = track.title
        if track.duration then values[#values + 1] = track.duration end
        values[#values + 1] = track.sourceType
        values[#values + 1] = track.sourceRef
    end
    MySQL.query.await('INSERT INTO cb_tracks (version_id, position, title, duration, source_type, source_ref) VALUES '
        .. table.concat(rows, ', '), values)
    return versionId
end

-- Tant que current_version_id est nul, l'album n'apparaît nulle part.
function Corky.Albums.create(creatorId, album)
    local albumId = MySQL.insert.await(
        'INSERT INTO cb_albums (creator_id, max_tracks_paid, created_at, updated_at) '
            .. 'VALUES (?, ?, UTC_TIMESTAMP(), UTC_TIMESTAMP())',
        { creatorId, #album.tracks })
    assert(albumId, 'album non créé')
    local versionId = insertVersion(albumId, 1, album)
    MySQL.update.await('UPDATE cb_albums SET current_version_id = ? WHERE id = ?', { versionId, albumId })
    return albumId
end

-- Publie une nouvelle version. Refuse si l'album a changé depuis son ouverture dans le formulaire.
function Corky.Albums.publish(albumId, creatorId, expectedVersionId, album)
    local current = MySQL.single.await(
        'SELECT a.current_version_id AS id, v.version_number AS number FROM cb_albums a '
            .. 'JOIN cb_album_versions v ON v.id = a.current_version_id WHERE a.id = ? AND a.creator_id = ?',
        { albumId, creatorId })
    if not current then return false, 'album_missing' end
    if current.id ~= expectedVersionId then return false, 'album_changed' end
    local versionId = insertVersion(albumId, current.number + 1, album)
    local changed = MySQL.update.await(
        'UPDATE cb_albums SET current_version_id = ?, updated_at = UTC_TIMESTAMP() '
            .. 'WHERE id = ? AND current_version_id = ?',
        { versionId, albumId, expectedVersionId })
    if changed ~= 1 then return false, 'album_changed' end
    return true
end

function Corky.Albums.countByCreator(creatorId)
    return MySQL.scalar.await(
        'SELECT COUNT(*) FROM cb_albums WHERE creator_id = ? AND current_version_id IS NOT NULL', { creatorId }) or 0
end

function Corky.Albums.ownedBy(albumId, creatorId)
    return MySQL.scalar.await('SELECT 1 FROM cb_albums WHERE id = ? AND creator_id = ? AND current_version_id IS NOT NULL', { albumId, creatorId }) ~= nil
end

function Corky.Albums.tracks(versionId)
    return MySQL.query.await(
        'SELECT position, title, duration, source_type, source_ref FROM cb_tracks WHERE version_id = ? ORDER BY position',
        { versionId }) or {}
end

-- Suppression par le créateur : le disque disparaît partout, ses versions sont conservées
-- en base pour les exemplaires qui pourront les citer.
function Corky.Albums.remove(albumId, creatorId)
    local changed = MySQL.update.await(
        'UPDATE cb_albums SET current_version_id = NULL, updated_at = UTC_TIMESTAMP() '
            .. 'WHERE id = ? AND creator_id = ? AND current_version_id IS NOT NULL',
        { albumId, creatorId })
    if changed ~= 1 then return false end
    MySQL.query.await('DELETE FROM cb_offers WHERE album_id = ?', { albumId })
    return true
end

-- Albums d'un créateur avec leurs offres, sans les sources.
function Corky.Albums.mine(creatorId)
    local albums = MySQL.query.await(
        'SELECT a.id, a.current_version_id AS versionId, v.version_number AS version, v.title, v.artist, v.type, '
            .. 'v.cover, v.track_count AS trackCount FROM cb_albums a '
            .. 'JOIN cb_album_versions v ON v.id = a.current_version_id '
            .. 'WHERE a.creator_id = ? ORDER BY a.id DESC', { creatorId }) or {}
    local offers = MySQL.query.await(
        'SELECT o.album_id, o.shop_id, o.visible, o.stock_mode, o.quantity FROM cb_offers o '
            .. 'JOIN cb_albums a ON a.id = o.album_id WHERE a.creator_id = ?', { creatorId }) or {}
    local byId = {}
    for _, album in ipairs(albums) do
        album.offers = {}
        byId[album.id] = album
    end
    for _, offer in ipairs(offers) do
        local album = byId[offer.album_id]
        if album then
            album.offers[#album.offers + 1] = {
                shopId = offer.shop_id, visible = offer.visible == true or offer.visible == 1,
                stockMode = offer.stock_mode, quantity = offer.quantity,
            }
        end
    end
    return albums
end

-- Fiche complète de la version courante, sources comprises : réservée à son créateur.
function Corky.Albums.forEdit(albumId, creatorId)
    local row = MySQL.single.await(
        'SELECT a.id, a.current_version_id AS versionId, v.title, v.artist, v.label, v.description, '
            .. 'v.other_info, v.year, v.genre, v.explicit, v.cover FROM cb_albums a '
            .. 'JOIN cb_album_versions v ON v.id = a.current_version_id WHERE a.id = ? AND a.creator_id = ?',
        { albumId, creatorId })
    if not row then return nil end
    row.other, row.other_info = row.other_info, nil
    row.explicit = row.explicit == true or row.explicit == 1
    row.tracks = {}
    for _, track in ipairs(Corky.Albums.tracks(row.versionId)) do
        row.tracks[#row.tracks + 1] = {
            title = track.title, duration = track.duration,
            sourceType = track.source_type, sourceRef = track.source_ref,
        }
    end
    return row
end

-- Met en vente, modifie le stock ou retire : aucune nouvelle version.
function Corky.Albums.setOffer(shopId, albumId, visible, stockMode, quantity)
    MySQL.query.await(
        'INSERT INTO cb_offers (shop_id, album_id, visible, stock_mode, quantity, created_at, updated_at) '
            .. 'VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP(), UTC_TIMESTAMP()) '
            .. 'ON DUPLICATE KEY UPDATE visible = VALUES(visible), stock_mode = VALUES(stock_mode), '
            .. 'quantity = VALUES(quantity), updated_at = UTC_TIMESTAMP()',
        { shopId, albumId, visible and 1 or 0, stockMode, quantity })
end

-- Secondes depuis la dernière publication et nombre sur 24 h, versions de disques supprimés comprises.
function Corky.Albums.publications(creatorId)
    return MySQL.single.await(
        'SELECT TIMESTAMPDIFF(SECOND, MAX(v.created_at), UTC_TIMESTAMP()) AS since, '
            .. 'SUM(v.created_at > UTC_TIMESTAMP() - INTERVAL 1 DAY) AS today '
            .. 'FROM cb_album_versions v JOIN cb_albums a ON a.id = v.album_id WHERE a.creator_id = ?', { creatorId })
end
