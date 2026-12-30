-- Favoris, notes, avis, classements et historique. Le serveur vérifie chaque règle.
Corky.Social = {}

local Social = Corky.Social
local DB = Corky.SocialDb
local V = Corky.Validation
local actions = Corky.Api.actions
local MAX_FAVORITES = 200

local function failure(key, ...)
    return false, Corky.L(key, ...)
end

local function shopOnly(ctx)
    return ctx.location.kind == 'shop'
end

-- Disque visible chez ce disquaire, ou nil.
local function visible(ctx, data)
    local id = V.integer(data.id, 1, 4294967295)
    local album = shopOnly(ctx) and id and Corky.Catalogue.detail(ctx.location.id, id)
    return album and id, album
end

-- Complète la fiche publique d'un disque. Les identifiants des auteurs ne sortent pas du serveur.
function Social.sheet(ctx, album)
    album.favorite = DB.isFavorite(ctx.characterId, album.id)
    album.canReview = DB.bought(ctx.characterId, album.id)
    album.myReview = DB.myReview(album.id, ctx.characterId)
    album.reviews = {}
    for _, review in ipairs(DB.reviews(album.id)) do
        album.reviews[#album.reviews + 1] = {
            id = review.id, author = review.author, stars = review.stars, comment = review.comment,
            date = review.date, mine = review.authorId == ctx.characterId,
        }
    end
    album.sameArtist = Corky.Catalogue.sameArtist(ctx.location.id, album.artist, album.id)
    return album
end

-- Retirer un favori reste possible même si le disque n'est plus en vente.
function actions.favorite(ctx, data)
    local id = V.integer(data.id, 1, 4294967295)
    if not id then return failure('album_missing') end
    if data.on == true then
        if not visible(ctx, data) then return failure('album_missing') end
        if DB.favoriteCount(ctx.characterId) >= MAX_FAVORITES then return failure('favorite_limit', MAX_FAVORITES) end
    end
    DB.setFavorite(ctx.characterId, id, data.on == true)
    return true, { message = Corky.L(data.on == true and 'favorite_added' or 'favorite_removed') }
end

function actions.library(ctx)
    local favorites = DB.favorites(ctx.characterId, ctx.location.id)
    for _, entry in ipairs(favorites) do entry.here = entry.here == true or entry.here == 1 end
    return true, { favorites = favorites, purchases = DB.purchases(ctx.characterId) }
end

function actions.ranking(ctx, data)
    if not shopOnly(ctx) then return failure('not_here') end
    local explicit = (data.explicit == 'hide' or data.explicit == 'only') and data.explicit or nil
    return true, {
        items = Corky.Catalogue.ranking(ctx.location.id, data.period == 'week' and 'week' or 'all',
            data.by == 'rating' and 'rating' or 'sales', explicit),
    }
end

function actions.review(ctx, data)
    local id = visible(ctx, data)
    if not id then return failure('album_missing') end
    local stars = V.integer(data.stars, 1, 5)
    if not stars then return failure('invalid', Corky.L('invalid_stars')) end
    local comment = ''
    if data.comment ~= nil and data.comment ~= '' then
        comment = V.text(data.comment, 0, 200)
        if not comment then return failure('invalid', Corky.L('invalid_comment')) end
    end
    if not DB.bought(ctx.characterId, id) then return failure('review_buyers_only') end
    local word = Corky.Moderation.bannedWord({ title = comment, artist = '', label = '', description = '',
        other = '', tracks = {} })
    if word then return failure('banned_word', word) end
    local name = tostring(Corky.Framework.characterName(ctx.source) or 'Anonyme'):sub(1, 60)
    DB.saveReview(id, ctx.characterId, name, stars, comment)
    Corky.Audit.record(ctx.source, 'review.save', 'album:' .. id, { stars = stars })
    return true, { message = Corky.L('review_saved') }
end

function actions.reviewDelete(ctx, data)
    local id = V.integer(data.id, 1, 4294967295)
    local review = id and DB.review(id)
    if not review or review.authorId ~= ctx.characterId then return failure('review_missing') end
    DB.deleteReview(id)
    Corky.Audit.record(ctx.source, 'review.delete', 'album:' .. review.albumId)
    return true, { message = Corky.L('review_removed') }
end

function actions.reviewReport(ctx, data)
    local id = V.integer(data.id, 1, 4294967295)
    local review = shopOnly(ctx) and id and DB.review(id)
    if not review or not Corky.Catalogue.detail(ctx.location.id, review.albumId) then
        return failure('review_missing')
    end
    DB.reportReview(id, ctx.characterId)
    Corky.Audit.record(ctx.source, 'review.report', 'review:' .. id)
    return true, { message = Corky.L('report_sent') }
end

-- Ventes du créateur : périodes glissantes, détail par disque et 14 derniers jours.
function Social.stats(creatorId)
    local row = DB.periods(creatorId) or {}
    local periods = {}
    for _, name in ipairs({ 'day', 'week', 'month' }) do
        periods[name] = { count = tonumber(row[name .. 'Count']) or 0, amount = tonumber(row[name .. 'Amount']) or 0 }
    end
    local days = {}
    for index = 1, 14 do days[index] = 0 end
    for _, entry in ipairs(DB.daily(creatorId)) do
        local ago = tonumber(entry.ago)
        if ago and ago >= 0 and ago < 14 then days[14 - ago] = tonumber(entry.quantity) or 0 end
    end
    local discs = {}
    for _, entry in ipairs(DB.perDisc(creatorId)) do
        discs[#discs + 1] = {
            albumId = entry.albumId, title = entry.title, quantity = tonumber(entry.quantity) or 0, revenue = tonumber(entry.revenue) or 0,
        }
    end
    return { periods = periods, days = days, discs = discs }
end
