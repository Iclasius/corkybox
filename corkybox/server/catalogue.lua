-- Recherche dans le catalogue d'un disquaire.
Corky.Catalogue = {}

local function like(text)
    return '%' .. text:gsub('([\\%%_])', '\\%1') .. '%'
end

-- Expression SQL du prix, construite à partir de la configuration (entiers vérifiés au démarrage).
local function priceExpression()
    local price = Corky.Config.Price
    if price.mode == 'track' then return ('v.track_count * %d'):format(price.perTrack) end
    return ("CASE v.type WHEN 'single' THEN %d WHEN 'ep' THEN %d ELSE %d END")
        :format(price.flat.single, price.flat.ep, price.flat.album)
end

local FROM = 'FROM cb_offers o JOIN cb_albums a ON a.id = o.album_id '
    .. 'JOIN cb_album_versions v ON v.id = a.current_version_id '

local function summary(row)
    return {
        id = row.id, title = row.title, artist = row.artist, label = row.label, genre = row.genre,
        year = row.year, type = row.type, cover = row.cover, trackCount = row.track_count,
        explicit = row.explicit == true or row.explicit == 1,
        price = Corky.Album.price(Corky.Config.Price, row.type, row.track_count),
        inStock = row.stock_mode == 'unlimited' or row.quantity > 0,
        stock = row.stock_mode == 'limited' and row.quantity or nil,
        rating = tonumber(row.rating), ratingCount = tonumber(row.rating_count) or 0,
        sales = tonumber(row.sales) or 0,
    }
end

-- Ventes terminées et notes d'un disque, tous disquaires confondus.
local function soldExpression(condition)
    return '(SELECT COALESCE(SUM(l.quantity), 0) FROM cb_order_lines l JOIN cb_orders d ON d.id = l.order_id '
        .. 'WHERE l.album_id = a.id AND d.state = \'delivered\'' .. condition .. ')'
end

local RATING = '(SELECT AVG(r.stars) FROM cb_reviews r WHERE r.album_id = a.id)'
local RATINGS = '(SELECT COUNT(*) FROM cb_reviews r WHERE r.album_id = a.id)'

local COLUMNS = 'SELECT a.id, a.current_version_id, v.title, v.artist, v.label, v.genre, v.year, v.type, v.cover, '
    .. 'v.track_count, v.explicit, v.description, v.other_info, o.stock_mode, o.quantity, '
    .. soldExpression('') .. ' AS sales, ' .. RATING .. ' AS rating, ' .. RATINGS .. ' AS rating_count '

-- Les filtres inconnus ou invalides sont ignorés.
-- Genres proposés dans les filtres : la liste configurée, puis ceux écrits par les créateurs.
function Corky.Catalogue.genres()
    local out, known = {}, {}
    local function add(genre)
        if genre and not known[genre:lower()] then
            known[genre:lower()] = true
            out[#out + 1] = genre
        end
    end
    for _, genre in ipairs(Corky.Config.Catalogue.genres) do add(genre) end
    local rows = MySQL.query.await('SELECT DISTINCT v.genre FROM cb_albums a '
        .. 'JOIN cb_album_versions v ON v.id = a.current_version_id ORDER BY v.genre LIMIT 60') or {}
    for _, row in ipairs(rows) do add(row.genre) end
    return out
end

function Corky.Catalogue.query(shopId, filters)
    filters = type(filters) == 'table' and filters or {}
    local V = Corky.Validation
    local where, values = { 'o.shop_id = ?', 'o.visible = 1', Corky.ModDb.ON_SALE }, { shopId }
    local function add(clause, value)
        where[#where + 1] = clause
        values[#values + 1] = value
    end

    local search = V.text(filters.search, 1, 60)
    if search then
        where[#where + 1] = '(v.title LIKE ? OR v.artist LIKE ? OR v.label LIKE ?)'
        for _ = 1, 3 do values[#values + 1] = like(search) end
    end
    local genre = V.text(filters.genre, 1, 40)
    if genre then add('v.genre = ?', genre) end
    if filters.type == 'single' or filters.type == 'ep' or filters.type == 'album' then add('v.type = ?', filters.type) end
    local year = V.integer(filters.year, 1900, 2100)
    if year then add('v.year = ?', year) end
    if filters.inStock == true then where[#where + 1] = "(o.stock_mode = 'unlimited' OR o.quantity > 0)" end
    if filters.explicit == 'hide' then where[#where + 1] = 'v.explicit = 0' end
    if filters.explicit == 'only' then where[#where + 1] = 'v.explicit = 1' end

    local orders = {
        new = 'a.id DESC',
        priceAsc = priceExpression() .. ' ASC, a.id DESC',
        priceDesc = priceExpression() .. ' DESC, a.id DESC',
        title = 'v.title ASC, a.id DESC',
        sales = 'sales DESC, a.id DESC',
        rating = 'rating DESC, rating_count DESC, a.id DESC',
    }
    local order = orders[filters.sort] or orders.new
    local size = Corky.Config.Catalogue.pageSize
    local page = V.integer(filters.page, 1, 100000) or 1
    local condition = 'WHERE ' .. table.concat(where, ' AND ')

    local total = MySQL.scalar.await('SELECT COUNT(*) ' .. FROM .. condition, values) or 0
    local rows = MySQL.query.await(('%s%s%s ORDER BY %s LIMIT %d OFFSET %d')
        :format(COLUMNS, FROM, condition, order, size, (page - 1) * size), values) or {}
    local items = {}
    for _, row in ipairs(rows) do items[#items + 1] = summary(row) end
    return { items = items, total = total, page = page, pages = math.max(1, math.ceil(total / size)) }
end

local function offered(shopId, albumId)
    return MySQL.single.await(COLUMNS .. FROM .. 'WHERE o.shop_id = ? AND o.album_id = ? AND o.visible = 1 AND ' .. Corky.ModDb.ON_SALE,
        { shopId, albumId })
end

-- Fiche publique : titres des pistes, jamais les sources.
function Corky.Catalogue.detail(shopId, albumId)
    local row = offered(shopId, albumId)
    if not row then return nil end
    local out = summary(row)
    out.description, out.other = row.description, row.other_info
    out.tracks = {}
    for _, track in ipairs(Corky.Albums.tracks(row.current_version_id)) do
        out.tracks[#out.tracks + 1] = { position = track.position, title = track.title, duration = track.duration }
    end
    return out
end

-- Source d'une piste pour l'aperçu, seulement si l'album est en vente ici.
function Corky.Catalogue.previewSource(shopId, albumId, position)
    local row = offered(shopId, albumId)
    if not row then return nil end
    for _, track in ipairs(Corky.Albums.tracks(row.current_version_id)) do
        if track.position == position then return { type = track.source_type, ref = track.source_ref } end
    end
end

-- Dix premiers chez ce disquaire. week : 7 derniers jours. Sans vente ou sans note : absent.
function Corky.Catalogue.ranking(shopId, period, by, explicit)
    local recent = period == 'week' and ' > UTC_TIMESTAMP() - INTERVAL 7 DAY' or nil
    local score
    if by == 'rating' then
        score = '(SELECT AVG(r.stars) FROM cb_reviews r WHERE r.album_id = a.id'
            .. (recent and (' AND r.updated_at' .. recent) or '') .. ')'
    else
        score = soldExpression(' AND d.shop_id = o.shop_id' .. (recent and (' AND d.created_at' .. recent) or ''))
    end
    local filter = explicit == 'hide' and ' AND v.explicit = 0' or explicit == 'only' and ' AND v.explicit = 1' or ''
    local rows = MySQL.query.await(COLUMNS .. ', ' .. score .. ' AS score ' .. FROM
        .. 'WHERE o.shop_id = ? AND o.visible = 1 AND ' .. Corky.ModDb.ON_SALE .. filter
        .. ' HAVING score > 0 ORDER BY score DESC, rating_count DESC, a.id DESC LIMIT 10', { shopId }) or {}
    local out = {}
    for _, row in ipairs(rows) do
        local item = summary(row)
        item.score = tonumber(row.score)
        out[#out + 1] = item
    end
    return out
end

-- Autres disques du même artiste en vente ici.
function Corky.Catalogue.sameArtist(shopId, artist, albumId)
    local rows = MySQL.query.await(COLUMNS .. FROM
        .. 'WHERE o.shop_id = ? AND v.artist = ? AND a.id <> ? AND o.visible = 1 AND ' .. Corky.ModDb.ON_SALE
        .. ' ORDER BY a.id DESC LIMIT 4', { shopId, artist, albumId }) or {}
    local out = {}
    for _, row in ipairs(rows) do out[#out + 1] = summary(row) end
    return out
end
