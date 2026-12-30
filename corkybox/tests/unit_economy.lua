-- Boutique : base, inventaire et argent remplacés par des versions en mémoire.
return function(test, eq, env)
    env.restart()
    env.addPlayer(31, 'user')

    local E, O, I = Corky.Economy, Corky.Orders, Corky.Instances
    local wallet, items, offers, orders, balances, withdrawals, copies, failAt, added
    local ctx = { source = 31, location = { id = 1, kind = 'shop' }, characterId = 'acheteur' }

    local function reset()
        wallet = { cash = 1000, bank = 500 }
        items, orders, withdrawals, copies, failAt, added = {}, {}, {}, {}, nil, 0
        offers = { [7] = { albumId = 7, creatorId = 'auteur', versionId = 70, title = 'Disque', type = 'single',
            trackCount = 2, stockMode = 'limited', quantity = 2 } }
        balances = {}
        Corky.Config.Economy.commissionPercent = 0
    end

    Corky.Framework = {
        characterId = function() return 'acheteur' end,
        characterName = function() return 'Acheteur' end,
        balance = function(_, account) return wallet[account] end,
        removeMoney = function(_, account, amount)
            if wallet[account] < amount then return false end
            wallet[account] = wallet[account] - amount
            return true
        end,
        addMoney = function(_, account, amount) wallet[account] = wallet[account] + amount; return true end,
    }
    Corky.Inventory = {
        instances = true,
        canCarry = function() return true end,
        add = function(_, name, metadata)
            added = added + 1
            if failAt == added then return false end
            items[#items + 1] = { slot = added, name = name, metadata = metadata }
            return true
        end,
        list = function(_, name)
            local out = {}
            for _, item in ipairs(items) do if item.name == name then out[#out + 1] = item end end
            return out
        end,
        remove = function(_, _, slot)
            for index, item in ipairs(items) do
                if item.slot == slot then table.remove(items, index) return true end
            end
            return false
        end,
    }
    I.registerPlayer = function() end
    I.delete = function(serial) copies[serial] = nil end
    I.version = function()
        return { title = 'Disque', artist = 'A', type = 'single', tracks = { '1', '2' }, year = 2000,
            genre = 'Rock', label = '', description = '', other = '', cover = 'library:vinyle' }
    end
    O.offer = function(_, id) return offers[id] end
    O.reserve = function(_, id, quantity)
        if offers[id].quantity < quantity then return false end
        offers[id].quantity = offers[id].quantity - quantity
        return true
    end
    O.release = function(_, id, quantity) offers[id].quantity = offers[id].quantity + quantity end
    O.seen = function(_, request)
        for _, order in ipairs(orders) do if order.requestId == request then return order.state end end
    end
    O.create = function(order) orders[#orders + 1] = order; return #orders end
    O.addLine = function() end
    O.setState = function(id, state) orders[id].state = state end
    O.createCopy = function(serial) copies[serial] = true end
    O.settle = function(id, _, lines)
        orders[id].state = 'delivered'
        for _, line in ipairs(lines) do
            if line.revenue > 0 then
                balances[line.creatorId] = balances[line.creatorId] or { available = 0, frozen = 0 }
                balances[line.creatorId].available = balances[line.creatorId].available + line.revenue
            end
        end
        return true
    end
    O.balance = function(creator) return balances[creator] end
    O.createWithdrawal = function(_, _, _, amount) withdrawals[#withdrawals + 1] = amount; return #withdrawals end
    O.setWithdrawal = function() end
    O.take = function(creator, _, amount)
        local row = balances[creator]
        if row.available < amount or row.frozen == 1 then return false end
        row.available = row.available - amount
        return true
    end
    O.giveBack = function(creator, _, amount) balances[creator].available = balances[creator].available + amount end

    local request = 0
    local function cart(total, list, account)
        request = request + 1
        return { requestId = 'demande-' .. (10000 + request), account = account or 'cash', total = total,
            items = list }
    end
    local function message(data) local _, result = E.buy(ctx, data); return result end

    test('T07 achat : prix du serveur, séries distinctes, stock et recette', function()
        reset()
        local ok, result = E.buy(ctx, cart(160, { { id = 7, quantity = 2 }, { id = 0, quantity = 1 } }))
        eq(ok, true); eq(result.total, 160)
        eq(wallet.cash, 840); eq(offers[7].quantity, 0); eq(#items, 3); eq(balances.auteur.available, 60)
        eq(items[1].metadata.serial ~= items[2].metadata.serial, true)
    end)

    test('T08-T09 rupture, prix falsifié et rejeu : aucun débit', function()
        reset()
        eq(message(cart(90, { { id = 7, quantity = 3 } })), Corky.L('out_of_stock', 'Disque'))
        eq(message(cart(1, { { id = 7, quantity = 1 } })), Corky.L('price_changed', 30))
        eq(message(cart(30, { { id = 7, quantity = -1 } })), Corky.L('cart_invalid'))
        eq(message(cart(60, { { id = 7, quantity = 1 }, { id = 7, quantity = 1 } })), Corky.L('cart_invalid'))
        eq(wallet.cash, 1000); eq(offers[7].quantity, 2)
        local data = cart(30, { { id = 7, quantity = 1 } })
        eq(E.buy(ctx, data), true)
        eq(message(data), Corky.L('order_replayed'))
        eq(wallet.cash, 970); eq(#items, 1)
    end)

    test('T10 solde insuffisant ou remise impossible : rien perdu, rien gagné', function()
        reset()
        wallet.cash = 10
        eq(message(cart(30, { { id = 7, quantity = 1 } })), Corky.L('not_enough_money'))
        reset()
        failAt = 2
        eq(message(cart(60, { { id = 7, quantity = 2 } })), Corky.L('order_failed'))
        eq(wallet.cash, 1000); eq(#items, 0); eq(offers[7].quantity, 2); eq(next(copies), nil)
        eq(orders[1].state, 'refunded'); eq(balances.auteur, nil)
    end)

    test('commission retenue sur la recette', function()
        reset()
        Corky.Config.Economy.commissionPercent = 10
        eq(E.buy(ctx, cart(60, { { id = 7, quantity = 2 } }, 'bank')), true)
        eq(wallet.bank, 440); eq(balances.auteur.available, 54)
    end)

    test('T12-T13 retrait : montant borné, partiel puis total, gel refusé', function()
        reset()
        local author = { source = 31, location = ctx.location, characterId = 'auteur' }
        eq(E.withdraw(author, { account = 'cash' }), false, 'aucune recette ici')
        balances.auteur = { available = 100, frozen = 0 }
        eq(E.withdraw(author, { account = 'cash', amount = 101 }), false)
        eq(E.withdraw(author, { account = 'cash', amount = -5 }), false)
        eq(E.withdraw(author, { account = 'cash', amount = 40 }), true)
        eq(wallet.cash, 1040); eq(balances.auteur.available, 60)
        eq(E.withdraw(author, { account = 'bank' }), true)
        eq(wallet.bank, 560); eq(balances.auteur.available, 0)
        balances.auteur = { available = 50, frozen = 1 }
        eq(E.withdraw(author, { account = 'cash' }), false); eq(wallet.cash, 1040)
    end)

    test('prix réglés en jeu : zéro accepté, valeur fausse refusée en entier', function()
        local P, saved = Corky.Prices, {}
        MySQL.transaction = { await = function(queries) saved = queries; return true end }
        P.load()
        local data = P.current()
        data.perTrack, data.playerPrice = 0, 0
        eq(P.save(data), true); eq(Corky.Config.Price.perTrack, 0); eq(E.playerPrice(1), 0); eq(#saved, 11)
        data.perTrack, data.playerPrice = 50, -1
        eq(P.save(data), false); eq(Corky.Config.Price.perTrack, 0)
        P.reset()
        eq(Corky.Config.Price.perTrack, 15); eq(E.playerPrice(1), 100)
    end)
end
