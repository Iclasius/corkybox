-- Droits du staff, mots interdits, remboursement : base remplacée par des versions en mémoire.
return function(test, eq, env)
    env.restart()
    env.addPlayer(41, 'user')
    env.addPlayer(42, 'mod')
    env.addPlayer(43, 'admin')

    local Mod, DB = Corky.Moderation, Corky.ModDb
    function GetPlayers() return { '41', '43' } end
    Corky.Devices.recheckSessions = function() end

    local function call(source, name, data)
        env.clock = env.clock + 5000
        return Mod.handle(source, name, data)
    end

    test('F09 droits : refus au joueur, niveaux respectés', function()
        DB.reports = function() return {} end
        eq(call(41, 'reports'), false); eq(call(42, 'reports'), true)
        eq(select(2, call(42, 'sanction.add', { creator = 'x', days = 1 })), Corky.L('denied'))
        eq(select(2, call(43, 'album.delete', { id = 1 })), Corky.L('denied'))
    end)

    test('mots interdits : casse ignorée, titres de pistes compris', function()
        DB.words = function() return { 'vilain' } end
        local album = { title = 'Ok', artist = 'A', label = '', description = '', other = '',
            tracks = { { title = 'Le VILAIN' } } }
        eq(Mod.bannedWord(album), 'vilain')
        album.tracks[1].title = 'Gentil'
        eq(Mod.bannedWord(album), nil)
    end)

    test('remboursement : une seule fois, acheteur connecté, recette reprise', function()
        local wallet, taken, state = 0, 0, 'delivered'
        DB.order = function()
            return { id = 5, buyer = 'char:41', shopId = 1, account = 'cash', total = 30, state = state,
                lines = { { albumId = 7, creator = 'auteur', revenue = 30, serials = 'CBCD-1-A' } } }
        end
        DB.moveOrder = function(_, from, to) if state ~= from then return false end state = to return true end
        DB.takeRevenue = function(_, _, amount) taken = taken + amount end
        local cancelled
        DB.destroyCopy = function(serial) cancelled = serial return true end
        Corky.Framework.addMoney = function(_, _, amount) wallet = wallet + amount return true end
        eq(call(43, 'order.refund', { id = 5 }), true)
        eq(wallet, 30); eq(taken, 30); eq(cancelled, 'CBCD-1-A'); eq(state, 'refunded')
        eq(call(43, 'order.refund', { id = 5 }), false); eq(wallet, 30)
        state = 'delivered'
        DB.order = function() return { id = 6, buyer = 'absent', total = 30, state = 'delivered', lines = {} } end
        eq(select(2, call(43, 'order.refund', { id = 6 })), Corky.L('buyer_offline'))
    end)

    test('publication : attente et maximum par jour', function()
        local row = { since = 60, today = 1 }
        Corky.Albums.publications = function() return row end
        Corky.Config.Creation.publishCooldownMinutes, Corky.Config.Creation.publishPerDay = 5, 3
        eq(Corky.Api.publishLimit('x'), Corky.L('publish_wait', 4))
        row = { since = 600, today = 3 }
        eq(Corky.Api.publishLimit('x'), Corky.L('publish_day_limit', 3))
        row = { today = nil }
        eq(Corky.Api.publishLimit('x'), nil, 'jamais publié')
    end)
end
