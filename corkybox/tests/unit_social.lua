return function(test, eq, env)
    local Social, DB = Corky.Social, Corky.SocialDb
    local ctx = { source = 1, characterId = 'moi', location = { id = 1, kind = 'shop' } }

    test('avis : acheteurs seulement, 1 à 5 étoiles, mots refusés', function()
        local saved, buyer = nil, false
        Corky.Catalogue.detail = function() return { id = 3 } end
        DB.bought = function() return buyer end
        DB.saveReview = function(...) saved = { ... } end
        Corky.Moderation.bannedWord = function(album) return album.title:find('interdit') and 'interdit' or nil end
        Corky.Framework.characterName = function() return 'Jean' end
        Corky.Audit.record = function() end
        local review = Corky.Api.actions.review

        eq(select(2, review(ctx, { id = 3, stars = 5 })), Corky.L('review_buyers_only'))
        buyer = true
        eq(review(ctx, { id = 3, stars = 6 }), false, '6 étoiles')
        eq(review(ctx, { id = 3, stars = 4, comment = '<b>' }), false, 'balise')
        eq(select(2, review(ctx, { id = 3, stars = 4, comment = 'interdit' })), Corky.L('banned_word', 'interdit'))
        eq(saved, nil, 'rien enregistré')
        eq(review(ctx, { id = 3, stars = 4, comment = 'Très bon' }), true)
        eq(saved[3], 'Jean')
        eq(saved[4], 4)
    end)

    test('avis : on ne retire que le sien', function()
        local deleted = 0
        DB.review = function() return { id = 9, albumId = 3, authorId = 'autre' } end
        DB.deleteReview = function() deleted = deleted + 1 return true end
        eq(Corky.Api.actions.reviewDelete(ctx, { id = 9 }), false)
        eq(deleted, 0)
    end)

    test('statistiques : 14 jours, le plus récent en dernier', function()
        DB.periods = function() return { dayCount = '2', dayAmount = '50' } end
        DB.daily = function() return { { ago = 0, quantity = '2' }, { ago = 13, quantity = 1 }, { ago = 14, quantity = 9 } } end
        DB.perDisc = function() return {} end
        local stats = Social.stats('x')
        eq(stats.days[14], 2)
        eq(stats.days[1], 1)
        eq(stats.periods.day.amount, 50)
        eq(stats.periods.month.count, 0)
    end)
end
