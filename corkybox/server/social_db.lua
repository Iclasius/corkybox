-- Favoris, avis, historique et statistiques : uniquement du SQL. Les règles sont dans social.lua.
Corky.SocialDb = {}

local S = Corky.SocialDb
local TITLE = 'JOIN cb_album_versions v ON v.id = a.current_version_id '

function S.isFavorite(characterId, albumId)
    return MySQL.scalar.await('SELECT 1 FROM cb_favorites WHERE character_id = ? AND album_id = ?',
        { characterId, albumId }) ~= nil
end

function S.favoriteCount(characterId)
    return MySQL.scalar.await('SELECT COUNT(*) FROM cb_favorites WHERE character_id = ?', { characterId }) or 0
end

function S.setFavorite(characterId, albumId, on)
    if on then
        MySQL.query.await(
            'INSERT IGNORE INTO cb_favorites (character_id, album_id, created_at) VALUES (?, ?, UTC_TIMESTAMP())',
            { characterId, albumId })
    else
        MySQL.query.await('DELETE FROM cb_favorites WHERE character_id = ? AND album_id = ?', { characterId, albumId })
    end
end

-- here : le disque est en vente chez ce disquaire. Les disques supprimés disparaissent de la liste.
function S.favorites(characterId, shopId)
    return MySQL.query.await(
        'SELECT a.id, v.title, v.artist, EXISTS (SELECT 1 FROM cb_offers o WHERE o.album_id = a.id '
            .. 'AND o.shop_id = ? AND o.visible = 1 AND ' .. Corky.ModDb.ON_SALE .. ') AS here '
            .. 'FROM cb_favorites f JOIN cb_albums a ON a.id = f.album_id ' .. TITLE
            .. 'WHERE f.character_id = ? ORDER BY f.created_at DESC', { shopId, characterId }) or {}
end

-- Achats terminés seulement.
function S.purchases(characterId)
    return MySQL.query.await(
        'SELECT DATE_FORMAT(o.created_at, \'%d/%m %H:%i\') AS date, s.name AS shop, l.album_id AS albumId, l.title, '
            .. 'l.quantity, l.quantity * l.unit_price AS amount FROM cb_orders o '
            .. 'JOIN cb_order_lines l ON l.order_id = o.id JOIN cb_locations s ON s.id = o.shop_id '
            .. 'WHERE o.buyer_id = ? AND o.state = \'delivered\' ORDER BY o.id DESC LIMIT 40', { characterId }) or {}
end

function S.bought(characterId, albumId)
    return MySQL.scalar.await(
        'SELECT 1 FROM cb_orders o JOIN cb_order_lines l ON l.order_id = o.id '
            .. 'WHERE o.buyer_id = ? AND o.state = \'delivered\' AND l.album_id = ? LIMIT 1',
        { characterId, albumId }) ~= nil
end

function S.saveReview(albumId, authorId, name, stars, comment)
    MySQL.query.await(
        'INSERT INTO cb_reviews (album_id, author_id, author_name, stars, comment, updated_at) '
            .. 'VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP()) ON DUPLICATE KEY UPDATE author_name = VALUES(author_name), '
            .. 'stars = VALUES(stars), comment = VALUES(comment), updated_at = UTC_TIMESTAMP()',
        { albumId, authorId, name, stars, comment })
end

function S.reviews(albumId)
    return MySQL.query.await(
        'SELECT id, author_id AS authorId, author_name AS author, stars, comment, '
            .. 'DATE_FORMAT(updated_at, \'%d/%m\') AS date FROM cb_reviews WHERE album_id = ? '
            .. 'ORDER BY updated_at DESC LIMIT 20', { albumId }) or {}
end

function S.myReview(albumId, authorId)
    return MySQL.single.await('SELECT stars, comment FROM cb_reviews WHERE album_id = ? AND author_id = ?',
        { albumId, authorId })
end

function S.review(id)
    return MySQL.single.await('SELECT id, album_id AS albumId, author_id AS authorId FROM cb_reviews WHERE id = ?', { id })
end

function S.reportReview(reviewId, reporterId)
    MySQL.query.await('INSERT IGNORE INTO cb_review_reports (review_id, reporter_id) VALUES (?, ?)',
        { reviewId, reporterId })
end

function S.deleteReview(id)
    MySQL.query.await('DELETE FROM cb_review_reports WHERE review_id = ?', { id })
    return MySQL.update.await('DELETE FROM cb_reviews WHERE id = ?', { id }) == 1
end

-- Pour le staff : les plus signalés d'abord.
function S.moderationList()
    return MySQL.query.await(
        'SELECT r.id, r.album_id AS albumId, r.author_name AS author, r.author_id AS authorId, r.stars, r.comment, '
            .. 'v.title, (SELECT COUNT(*) FROM cb_review_reports x WHERE x.review_id = r.id) AS reports '
            .. 'FROM cb_reviews r JOIN cb_albums a ON a.id = r.album_id '
            .. 'LEFT JOIN cb_album_versions v ON v.id = a.current_version_id '
            .. 'ORDER BY reports DESC, r.updated_at DESC LIMIT 40') or {}
end

-- Statistiques du créateur.
local SOLD = 'FROM cb_order_lines l JOIN cb_orders o ON o.id = l.order_id '
    .. 'WHERE l.creator_id = ? AND o.state = \'delivered\' '

function S.periods(creatorId)
    local function column(days, name)
        local when = ('o.created_at > UTC_TIMESTAMP() - INTERVAL %d DAY'):format(days)
        return ('SUM(IF(%s, l.quantity, 0)) AS %sCount, SUM(IF(%s, l.revenue, 0)) AS %sAmount')
            :format(when, name, when, name)
    end
    return MySQL.single.await('SELECT ' .. column(1, 'day') .. ', ' .. column(7, 'week') .. ', '
        .. column(30, 'month') .. ' ' .. SOLD, { creatorId })
end

function S.perDisc(creatorId)
    return MySQL.query.await(
        'SELECT l.album_id AS albumId, MAX(l.title) AS title, SUM(l.quantity) AS quantity, SUM(l.revenue) AS revenue ' .. SOLD
            .. 'GROUP BY l.album_id ORDER BY revenue DESC, quantity DESC LIMIT 30', { creatorId }) or {}
end

-- Exemplaires vendus par jour sur 14 jours ; ago = 0 pour les dernières 24 h.
function S.daily(creatorId)
    return MySQL.query.await(
        'SELECT TIMESTAMPDIFF(DAY, o.created_at, UTC_TIMESTAMP()) AS ago, SUM(l.quantity) AS quantity ' .. SOLD
            .. 'AND o.created_at > UTC_TIMESTAMP() - INTERVAL 14 DAY GROUP BY ago', { creatorId }) or {}
end
