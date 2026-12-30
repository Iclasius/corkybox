-- Commandes, recettes et retraits : uniquement du SQL. Les règles sont dans economy.lua.
Corky.Orders = {}

local O = Corky.Orders

-- Article en vente chez ce disquaire, avec son prix du moment.
function O.offer(shopId, albumId)
    return MySQL.single.await(
        'SELECT a.id AS albumId, a.creator_id AS creatorId, a.current_version_id AS versionId, v.title, v.type, '
            .. 'v.track_count AS trackCount, o.stock_mode AS stockMode, o.quantity '
            .. 'FROM cb_offers o JOIN cb_albums a ON a.id = o.album_id '
            .. 'JOIN cb_album_versions v ON v.id = a.current_version_id '
            .. 'WHERE o.shop_id = ? AND o.album_id = ? AND o.visible = 1 AND ' .. Corky.ModDb.ON_SALE, { shopId, albumId })
end

function O.offerQuantity(shopId, albumId)
    return MySQL.scalar.await(
        'SELECT quantity FROM cb_offers WHERE shop_id = ? AND album_id = ? AND stock_mode = \'limited\'',
        { shopId, albumId })
end

-- Retient le stock en une instruction : deux acheteurs ne prennent pas le dernier exemplaire.
function O.reserve(shopId, albumId, quantity)
    return MySQL.update.await(
        'UPDATE cb_offers SET quantity = IF(stock_mode = \'limited\', quantity - ?, quantity), '
            .. 'updated_at = UTC_TIMESTAMP() WHERE shop_id = ? AND album_id = ? AND visible = 1 '
            .. 'AND (stock_mode = \'unlimited\' OR quantity >= ?)', { quantity, shopId, albumId, quantity }) == 1
end

function O.release(shopId, albumId, quantity)
    MySQL.update.await(
        'UPDATE cb_offers SET quantity = quantity + ? WHERE shop_id = ? AND album_id = ? AND stock_mode = \'limited\'',
        { quantity, shopId, albumId })
end

-- Renvoie nil si cette demande a déjà été enregistrée (contrainte unique).
function O.create(order)
    local ok, id = pcall(MySQL.insert.await,
        'INSERT INTO cb_orders (request_id, buyer_id, shop_id, account, total, created_at, updated_at) '
            .. 'VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP(), UTC_TIMESTAMP())',
        { order.requestId, order.buyerId, order.shopId, order.account, order.total })
    return ok and id or nil
end

function O.seen(buyerId, requestId)
    return MySQL.scalar.await('SELECT state FROM cb_orders WHERE buyer_id = ? AND request_id = ?',
        { buyerId, requestId })
end

function O.addLine(orderId, line)
    MySQL.query.await(
        'INSERT INTO cb_order_lines (order_id, album_id, creator_id, title, quantity, unit_price, revenue) '
            .. 'VALUES (?, ?, ?, ?, ?, ?, ?)',
        { orderId, line.albumId, line.creatorId, line.title, line.quantity, line.unitPrice, line.revenue })
end

function O.setState(orderId, state)
    MySQL.update.await('UPDATE cb_orders SET state = ?, updated_at = UTC_TIMESTAMP() WHERE id = ?', { state, orderId })
end

function O.createCopy(serial, albumId, versionId)
    MySQL.query.await(
        'INSERT INTO cb_cd_instances (serial, album_id, version_id, origin, created_at, updated_at) '
            .. 'VALUES (?, ?, ?, \'sale\', UTC_TIMESTAMP(), UTC_TIMESTAMP())', { serial, albumId, versionId })
end

-- Livraison confirmée : numéros, recettes et état sont écrits ensemble, ou pas du tout.
function O.settle(orderId, shopId, lines)
    local queries = {
        { query = 'UPDATE cb_orders SET state = \'delivered\', updated_at = UTC_TIMESTAMP() WHERE id = ?',
          values = { orderId } },
    }
    for _, line in ipairs(lines) do
        queries[#queries + 1] = {
            query = 'UPDATE cb_order_lines SET serials = ? WHERE order_id = ? AND album_id = ?',
            values = { table.concat(line.serials, ','):sub(1, 1000), orderId, line.albumId },
        }
        if line.revenue > 0 then
            queries[#queries + 1] = {
                query = 'INSERT INTO cb_balances (creator_id, shop_id, available, total_earned, updated_at) '
                    .. 'VALUES (?, ?, ?, ?, UTC_TIMESTAMP()) ON DUPLICATE KEY UPDATE '
                    .. 'available = available + VALUES(available), '
                    .. 'total_earned = total_earned + VALUES(total_earned), updated_at = UTC_TIMESTAMP()',
                values = { line.creatorId, shopId, line.revenue, line.revenue },
            }
        end
    end
    return MySQL.transaction.await(queries) == true
end

-- Commandes et retraits interrompus par un arrêt : à vérifier par le staff, jamais rejoués seuls.
function O.flagInterrupted()
    local orders = MySQL.update.await('UPDATE cb_orders SET state = \'review\' WHERE state = \'pending\'') or 0
    local cash = MySQL.update.await('UPDATE cb_withdrawals SET state = \'review\' WHERE state = \'pending\'') or 0
    return orders, cash
end

function O.balance(creatorId, shopId)
    return MySQL.single.await(
        'SELECT available, total_earned AS total, frozen FROM cb_balances WHERE creator_id = ? AND shop_id = ?',
        { creatorId, shopId })
end

function O.balances(creatorId)
    return MySQL.query.await(
        'SELECT b.shop_id AS shopId, l.name, b.available, b.total_earned AS total, b.frozen FROM cb_balances b '
            .. 'JOIN cb_locations l ON l.id = b.shop_id WHERE b.creator_id = ? ORDER BY l.name', { creatorId }) or {}
end

-- filters (déjà validés) : albumId, shopId, days.
local function narrowed(where, values, filters, columns)
    for _, name in ipairs({ 'albumId', 'shopId' }) do
        if filters[name] and columns[name] then
            where[#where + 1] = columns[name] .. ' = ?'
            values[#values + 1] = filters[name]
        end
    end
    if filters.days then where[#where + 1] = ('%s > UTC_TIMESTAMP() - INTERVAL %d DAY'):format(columns.date, filters.days) end
    return table.concat(where, ' AND ')
end

function O.sales(creatorId, filters)
    local values = { creatorId }
    local where = narrowed({ 'l.creator_id = ?', "o.state = 'delivered'" }, values, filters or {},
        { albumId = 'l.album_id', shopId = 'o.shop_id', date = 'o.created_at' })
    return MySQL.query.await(
        'SELECT DATE_FORMAT(o.created_at, \'%d/%m %H:%i\') AS date, s.name AS shop, l.title, l.quantity, l.revenue '
            .. 'FROM cb_order_lines l JOIN cb_orders o ON o.id = l.order_id '
            .. 'JOIN cb_locations s ON s.id = o.shop_id WHERE ' .. where .. ' ORDER BY o.id DESC LIMIT 50', values) or {}
end

-- Un retrait n'est pas rattaché à un disque : filtres disquaire et période seulement.
function O.withdrawals(creatorId, filters)
    local values = { creatorId }
    local where = narrowed({ 'w.creator_id = ?', "w.state <> 'cancelled'" }, values, filters or {},
        { shopId = 'w.shop_id', date = 'w.created_at' })
    return MySQL.query.await(
        'SELECT DATE_FORMAT(w.created_at, \'%d/%m %H:%i\') AS date, s.name AS shop, w.amount, w.account, w.state '
            .. 'FROM cb_withdrawals w JOIN cb_locations s ON s.id = w.shop_id WHERE ' .. where
            .. ' ORDER BY w.id DESC LIMIT 30', values) or {}
end

-- Recettes cumulées moins frais payés depuis la version 0.8.0.
function O.profit(creatorId)
    local revenue = tonumber(MySQL.scalar.await(
        'SELECT COALESCE(SUM(l.revenue), 0) FROM cb_order_lines l JOIN cb_orders o ON o.id = l.order_id '
            .. 'WHERE l.creator_id = ? AND o.state = \'delivered\'', { creatorId })) or 0
    local costs = tonumber(MySQL.scalar.await(
        'SELECT COALESCE(SUM(amount), 0) FROM cb_costs WHERE creator_id = ?', { creatorId })) or 0
    return { revenue = revenue, costs = costs, profit = revenue - costs }
end

function O.addCost(creatorId, albumId, kind, amount)
    if amount <= 0 then return end
    MySQL.query.await(
        'INSERT INTO cb_costs (creator_id, album_id, kind, amount, created_at) VALUES (?, ?, ?, ?, UTC_TIMESTAMP())',
        { creatorId, albumId, kind, amount })
end

-- Débit conditionnel : solde suffisant et non gelé, en une seule instruction.
function O.take(creatorId, shopId, amount)
    return MySQL.update.await(
        'UPDATE cb_balances SET available = available - ?, updated_at = UTC_TIMESTAMP() '
            .. 'WHERE creator_id = ? AND shop_id = ? AND available >= ? AND frozen = 0',
        { amount, creatorId, shopId, amount }) == 1
end

function O.giveBack(creatorId, shopId, amount)
    MySQL.update.await('UPDATE cb_balances SET available = available + ? WHERE creator_id = ? AND shop_id = ?',
        { amount, creatorId, shopId })
end

function O.createWithdrawal(creatorId, shopId, account, amount)
    return MySQL.insert.await(
        'INSERT INTO cb_withdrawals (creator_id, shop_id, account, amount, created_at) '
            .. 'VALUES (?, ?, ?, ?, UTC_TIMESTAMP())', { creatorId, shopId, account, amount })
end

function O.setWithdrawal(id, state)
    MySQL.update.await('UPDATE cb_withdrawals SET state = ? WHERE id = ?', { state, id })
end
