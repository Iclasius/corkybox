-- Registre des séries en base. Uniquement du SQL : les règles sont dans devices.lua.
-- Chaque changement d'état est conditionnel : une seule demande concurrente peut réussir.
Corky.Instances = {}

local I = Corky.Instances

function I.registerPlayer(serial)
    MySQL.query.await('INSERT IGNORE INTO cb_players (serial, created_at) VALUES (?, UTC_TIMESTAMP())', { serial })
end

function I.playerState(serial)
    return MySQL.scalar.await('SELECT state FROM cb_players WHERE serial = ?', { serial })
end

function I.get(serial)
    return MySQL.single.await(
        'SELECT serial, album_id AS albumId, version_id AS versionId, state, player_serial AS playerSerial '
            .. 'FROM cb_cd_instances WHERE serial = ?', { serial })
end

function I.inPlayer(playerSerial)
    return MySQL.single.await(
        'SELECT serial, album_id AS albumId, version_id AS versionId, state FROM cb_cd_instances '
            .. 'WHERE player_serial = ? AND state = \'inserted\'', { playerSerial })
end

function I.insert(serial, playerSerial)
    return MySQL.update.await(
        'UPDATE cb_cd_instances SET state = \'inserted\', player_serial = ?, updated_at = UTC_TIMESTAMP() '
            .. 'WHERE serial = ? AND state = \'inventory\'', { playerSerial, serial }) == 1
end

function I.eject(serial, playerSerial)
    return MySQL.update.await(
        'UPDATE cb_cd_instances SET state = \'inventory\', player_serial = NULL, updated_at = UTC_TIMESTAMP() '
            .. 'WHERE serial = ? AND player_serial = ? AND state = \'inserted\'', { serial, playerSerial }) == 1
end

-- Renvoie false si l'exemplaire offert existe déjà (contrainte unique).
function I.createGift(serial, albumId, versionId)
    local ok = pcall(MySQL.query.await,
        'INSERT INTO cb_cd_instances (serial, album_id, version_id, origin, creator_gift_album, created_at, updated_at) '
            .. 'VALUES (?, ?, ?, \'creator\', ?, UTC_TIMESTAMP(), UTC_TIMESTAMP())',
        { serial, albumId, versionId, albumId })
    return ok
end

-- Sert seulement à annuler un exemplaire que l'inventaire a refusé.
function I.delete(serial)
    MySQL.query.await('DELETE FROM cb_cd_instances WHERE serial = ? AND state = \'inventory\'', { serial })
end

-- Destruction confirmée par le staff : le baladeur et son CD passent à l'état final.
function I.destroy(playerSerial)
    local changed = MySQL.update.await(
        'UPDATE cb_players SET state = \'destroyed\' WHERE serial = ? AND state = \'active\'', { playerSerial })
    if changed ~= 1 then return false end
    MySQL.update.await(
        'UPDATE cb_cd_instances SET state = \'destroyed\', player_serial = NULL, updated_at = UTC_TIMESTAMP() '
            .. 'WHERE player_serial = ?', { playerSerial })
    return true
end

function I.currentVersionId(albumId, creatorId)
    return MySQL.scalar.await(
        'SELECT current_version_id FROM cb_albums WHERE id = ? AND creator_id = ?', { albumId, creatorId })
end

function I.trackSource(versionId, position)
    return MySQL.single.await(
        'SELECT source_type AS type, source_ref AS ref FROM cb_tracks WHERE version_id = ? AND position = ?',
        { versionId, position })
end

-- Fiche d'une version, sans aucune adresse audio.
function I.version(versionId)
    local row = MySQL.single.await(
        'SELECT album_id AS albumId, version_number AS version, title, artist, label, description, '
            .. 'other_info AS other, year, genre, explicit, cover, type FROM cb_album_versions WHERE id = ?',
        { versionId })
    if not row then return nil end
    row.explicit = row.explicit == true or row.explicit == 1
    row.tracks = {}
    local tracks = MySQL.query.await(
        'SELECT title FROM cb_tracks WHERE version_id = ? ORDER BY position', { versionId }) or {}
    for index, track in ipairs(tracks) do row.tracks[index] = track.title end
    return row
end

-- Albums de ce créateur dont l'exemplaire offert a déjà été remis.
function I.giftedAlbums(creatorId)
    local rows = MySQL.query.await(
        'SELECT c.creator_gift_album AS id FROM cb_cd_instances c JOIN cb_albums a ON a.id = c.creator_gift_album '
            .. 'WHERE a.creator_id = ?', { creatorId }) or {}
    local out = {}
    for _, row in ipairs(rows) do out[row.id] = true end
    return out
end
