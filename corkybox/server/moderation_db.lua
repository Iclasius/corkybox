-- Modération : uniquement du SQL. Les droits et les règles sont dans moderation.lua.
Corky.ModDb = {}

local M = Corky.ModDb

-- Condition ajoutée aux requêtes de vente (alias `a` = cb_albums).
M.ON_SALE = 'NOT EXISTS (SELECT 1 FROM cb_suspensions x WHERE x.album_id = a.id) '
    .. 'AND NOT EXISTS (SELECT 1 FROM cb_blocked_versions y WHERE y.version_id = a.current_version_id)'

function M.blocked(albumId, versionId)
    return MySQL.scalar.await(
        'SELECT 1 FROM cb_suspensions WHERE album_id = ? UNION SELECT 1 FROM cb_blocked_versions WHERE version_id = ?',
        { albumId, versionId }) ~= nil
end

function M.sanctioned(creatorId)
    return MySQL.scalar.await(
        'SELECT 1 FROM cb_sanctions WHERE creator_id = ? AND (until_at IS NULL OR until_at > UTC_TIMESTAMP())',
        { creatorId }) ~= nil
end

function M.words()
    local out = {}
    for _, row in ipairs(MySQL.query.await('SELECT word FROM cb_banned_words ORDER BY word') or {}) do
        out[#out + 1] = row.word
    end
    return out
end

function M.addWord(word) MySQL.query.await('INSERT IGNORE INTO cb_banned_words (word) VALUES (?)', { word }) end
function M.removeWord(word) MySQL.query.await('DELETE FROM cb_banned_words WHERE word = ?', { word }) end

-- Un signalement par joueur et par disque ; le répéter le rouvre.
function M.report(albumId, reporterId, reason)
    MySQL.query.await(
        'INSERT INTO cb_reports (album_id, reporter_id, reason, created_at) VALUES (?, ?, ?, UTC_TIMESTAMP()) '
            .. 'ON DUPLICATE KEY UPDATE reason = VALUES(reason), state = \'open\', created_at = UTC_TIMESTAMP()',
        { albumId, reporterId, reason })
end

function M.reports()
    return MySQL.query.await(
        'SELECT r.id, r.album_id AS albumId, r.reason, r.reporter_id AS reporter, '
            .. 'DATE_FORMAT(r.created_at, \'%d/%m %H:%i\') AS date, v.title, v.artist FROM cb_reports r '
            .. 'JOIN cb_albums a ON a.id = r.album_id LEFT JOIN cb_album_versions v ON v.id = a.current_version_id '
            .. 'WHERE r.state = \'open\' ORDER BY r.id DESC LIMIT 50') or {}
end

function M.closeReport(id)
    return MySQL.update.await('UPDATE cb_reports SET state = \'closed\' WHERE id = ?', { id }) == 1
end

-- Tous les disques, même retirés : la dernière version donne le titre.
function M.search(text, id)
    local like = '%' .. text:gsub('([\\%%_])', '\\%1') .. '%'
    return MySQL.query.await(
        'SELECT a.id, a.creator_id AS creator, a.current_version_id IS NULL AS removed, v.title, v.artist, v.cover, '
            .. 'EXISTS (SELECT 1 FROM cb_suspensions x WHERE x.album_id = a.id) AS suspended FROM cb_albums a '
            .. 'JOIN cb_album_versions v ON v.id = (SELECT MAX(id) FROM cb_album_versions WHERE album_id = a.id) '
            .. 'WHERE ? = \'%%\' OR a.id = ? OR v.title LIKE ? OR v.artist LIKE ? OR a.creator_id LIKE ? '
            .. 'ORDER BY a.id DESC LIMIT 40', { like, id or 0, like, like, like }) or {}
end

function M.album(albumId)
    return MySQL.single.await(
        'SELECT a.id, a.creator_id AS creator, a.current_version_id AS versionId, '
            .. 'EXISTS (SELECT 1 FROM cb_suspensions x WHERE x.album_id = a.id) AS suspended '
            .. 'FROM cb_albums a WHERE a.id = ?', { albumId })
end

function M.versions(albumId)
    return MySQL.query.await(
        'SELECT v.id, v.version_number AS number, v.title, v.artist, v.label, v.description, '
            .. 'v.other_info AS other, v.year, v.genre, v.explicit, v.cover, '
            .. 'EXISTS (SELECT 1 FROM cb_blocked_versions y WHERE y.version_id = v.id) AS blocked '
            .. 'FROM cb_album_versions v WHERE v.album_id = ? ORDER BY v.id DESC', { albumId }) or {}
end

function M.stocks(albumId)
    return MySQL.query.await(
        'SELECT o.shop_id AS shopId, l.name, o.visible, o.stock_mode AS stockMode, o.quantity FROM cb_offers o '
            .. 'JOIN cb_locations l ON l.id = o.shop_id WHERE o.album_id = ?', { albumId }) or {}
end

function M.copies(albumId)
    return MySQL.query.await(
        'SELECT serial, state, origin FROM cb_cd_instances WHERE album_id = ? ORDER BY created_at DESC LIMIT 30',
        { albumId }) or {}
end

function M.copyCount(albumId)
    return MySQL.scalar.await('SELECT COUNT(*) FROM cb_cd_instances WHERE album_id = ?', { albumId }) or 0
end

function M.suspend(albumId, reason, actor)
    MySQL.query.await(
        'INSERT INTO cb_suspensions (album_id, reason, actor, created_at) VALUES (?, ?, ?, UTC_TIMESTAMP()) '
            .. 'ON DUPLICATE KEY UPDATE reason = VALUES(reason), actor = VALUES(actor)', { albumId, reason, actor })
end

function M.restore(albumId) MySQL.query.await('DELETE FROM cb_suspensions WHERE album_id = ?', { albumId }) end

function M.blockVersion(albumId, versionId, blocked)
    if blocked then
        MySQL.query.await(
            'INSERT IGNORE INTO cb_blocked_versions (version_id, album_id, created_at) VALUES (?, ?, UTC_TIMESTAMP())',
            { versionId, albumId })
    else
        MySQL.query.await('DELETE FROM cb_blocked_versions WHERE version_id = ? AND album_id = ?', { versionId, albumId })
    end
end

-- Pochette refusée : toutes les versions reprennent l'image fournie, pour que l'ancienne ne réapparaisse nulle part.
function M.removeCover(albumId)
    MySQL.update.await('UPDATE cb_album_versions SET cover = ? WHERE album_id = ?', { 'library:vinyle', albumId })
end

-- Retrait définitif de la vente. Les versions restent en base pour l'audit.
function M.delete(albumId)
    MySQL.query.await('DELETE FROM cb_offers WHERE album_id = ?', { albumId })
    MySQL.update.await('UPDATE cb_albums SET current_version_id = NULL, updated_at = UTC_TIMESTAMP() WHERE id = ?',
        { albumId })
end

function M.sanction(creatorId, days, reason)
    local untilAt = days > 0 and ('UTC_TIMESTAMP() + INTERVAL %d DAY'):format(days) or 'NULL'
    MySQL.query.await(
        'INSERT INTO cb_sanctions (creator_id, until_at, reason, created_at) VALUES (?, ' .. untilAt
            .. ', ?, UTC_TIMESTAMP()) ON DUPLICATE KEY UPDATE until_at = VALUES(until_at), reason = VALUES(reason)',
        { creatorId, reason })
end

function M.lift(creatorId) MySQL.query.await('DELETE FROM cb_sanctions WHERE creator_id = ?', { creatorId }) end

function M.sanctions()
    return MySQL.query.await(
        'SELECT creator_id AS creator, reason, DATE_FORMAT(until_at, \'%d/%m/%Y %H:%i\') AS untilDate '
            .. 'FROM cb_sanctions WHERE until_at IS NULL OR until_at > UTC_TIMESTAMP() ORDER BY created_at DESC') or {}
end

function M.orders()
    return MySQL.query.await(
        'SELECT o.id, o.buyer_id AS buyer, o.account, o.total, o.state, '
            .. 'DATE_FORMAT(o.created_at, \'%d/%m %H:%i\') AS date, '
            .. 'GROUP_CONCAT(CONCAT(l.quantity, \' × \', l.title) SEPARATOR \', \') AS detail '
            .. 'FROM cb_orders o LEFT JOIN cb_order_lines l ON l.order_id = o.id '
            .. 'GROUP BY o.id ORDER BY o.id DESC LIMIT 30') or {}
end

function M.order(id)
    local order = MySQL.single.await(
        'SELECT id, buyer_id AS buyer, shop_id AS shopId, account, total, state FROM cb_orders WHERE id = ?', { id })
    if order then
        order.lines = MySQL.query.await(
            'SELECT album_id AS albumId, creator_id AS creator, revenue, serials FROM cb_order_lines '
                .. 'WHERE order_id = ?', { id }) or {}
    end
    return order
end

-- Changement conditionnel : une commande ne se rembourse qu'une fois.
function M.moveOrder(id, from, to)
    return MySQL.update.await(
        'UPDATE cb_orders SET state = ?, updated_at = UTC_TIMESTAMP() WHERE id = ? AND state = ?',
        { to, id, from }) == 1
end

function M.takeRevenue(creatorId, shopId, amount)
    MySQL.update.await(
        'UPDATE cb_balances SET available = IF(available >= ?, available - ?, 0), '
            .. 'total_earned = IF(total_earned >= ?, total_earned - ?, 0) WHERE creator_id = ? AND shop_id = ?',
        { amount, amount, amount, amount, creatorId, shopId })
end

function M.destroyCopy(serial)
    return MySQL.update.await(
        'UPDATE cb_cd_instances SET state = \'destroyed\', player_serial = NULL, updated_at = UTC_TIMESTAMP() '
            .. 'WHERE serial = ? AND state <> \'destroyed\'', { serial }) == 1
end

function M.staffCopy(serial, albumId, versionId)
    MySQL.query.await(
        'INSERT INTO cb_cd_instances (serial, album_id, version_id, origin, created_at, updated_at) '
            .. 'VALUES (?, ?, ?, \'staff\', UTC_TIMESTAMP(), UTC_TIMESTAMP())', { serial, albumId, versionId })
end

function M.balances()
    return MySQL.query.await(
        'SELECT b.creator_id AS creator, b.shop_id AS shopId, l.name, b.available, b.total_earned AS total, b.frozen '
            .. 'FROM cb_balances b JOIN cb_locations l ON l.id = b.shop_id ORDER BY b.updated_at DESC LIMIT 50') or {}
end

function M.freeze(creatorId, shopId, frozen)
    return MySQL.update.await('UPDATE cb_balances SET frozen = ? WHERE creator_id = ? AND shop_id = ?',
        { frozen and 1 or 0, creatorId, shopId }) == 1
end

-- Gestes du staff : outils de modération, emplacements, prix, baladeurs donnés ou détruits.
local STAFF = "(action LIKE 'staff.%' OR action LIKE 'location.%' OR action LIKE 'prices.%' "
    .. "OR action LIKE 'player.%' OR action = 'access.denied')"

function M.logs(filter, page, staffOnly)
    local like = '%' .. filter:gsub('([\\%%_])', '\\%1') .. '%'
    return MySQL.query.await(
        'SELECT DATE_FORMAT(created_at, \'%d/%m %H:%i\') AS date, actor_name AS actor, action, target, reason '
            .. 'FROM cb_audit WHERE (action LIKE ? OR target LIKE ? OR actor_name LIKE ?) '
            .. (staffOnly and ('AND ' .. STAFF .. ' ') or '')
            .. 'ORDER BY id DESC LIMIT 30 OFFSET ' .. ((page - 1) * 30), { like, like, like }) or {}
end
