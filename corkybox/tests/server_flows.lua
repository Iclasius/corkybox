-- Parcours serveur sur la simulation.
return function(test, eq, env)
    env.addPlayer(1, 'superadmin')
    env.addPlayer(2, 'user')
    env.addPlayer(3, 'admin')
    local shop = { kind = 'shop', name = 'Disques du port' }

    test('démarrage : migration, ponts, aucun PNJ par défaut', function()
        env.restart()
        eq(Corky.ready, true, 'prêt')
        eq(#env.migrations, 8, 'migrations')
        eq(#Corky.Locations.list(), 0, 'établissements')
        eq(Corky.bridges.framework, 'esx')
    end)
    test('second démarrage : migration non rejouée', function()
        env.restart()
        eq(#env.migrations, 8, 'migrations')
    end)
    test('création refusée sans permission', function()
        for _, player in ipairs({ 2, 3 }) do
            env.fire('corkybox:admin:create', player, shop)
            eq(env.last('corkybox:admin:result').args[1].ok, false)
        end
        eq(Corky.Locations.count(), 0)
        eq(env.audit[#env.audit].action, 'access.denied')
    end)
    test('création : position prise côté serveur', function()
        local forged = { kind = 'shop', name = 'Disques du port', x = 999, y = 999, z = 999 }
        env.fire('corkybox:admin:create', 1, forged)
        local location = Corky.Locations.list()[1]
        eq(location.x, 10.0); eq(location.heading, 90.0)
        eq(env.last('corkybox:locations').target, -1)
        eq(env.audit[#env.audit].action, 'location.create')
    end)
    test('double envoi bloqué', function()
        source = 1
        env.clock = env.clock + 5000
        env.handlers['corkybox:admin:create'](shop)
        env.handlers['corkybox:admin:create'](shop)
        source = nil
        eq(Corky.Locations.count(), 2)
    end)
    test('modification sans déplacement, puis avec', function()
        local id = Corky.Locations.list()[1].id
        env.players[1].coords, env.players[1].heading = vector3(50.0, 60.0, 70.0), 180.0
        env.fire('corkybox:admin:update', 1, { id = id, name = 'Nouveau nom', kind = 'studio', heading = '90' })
        local location = Corky.Locations.get(id)
        eq(location.name, 'Nouveau nom'); eq(location.x, 10.0); eq(location.kind, 'shop')
        env.fire('corkybox:admin:update', 1, { id = id, name = 'Nouveau nom', heading = '90', move = true })
        eq(Corky.Locations.get(id).x, 50.0); eq(Corky.Locations.get(id).heading, 180.0)
    end)
    test('déplacement : orientation arrondie non modifiée ignorée', function()
        local id = Corky.Locations.list()[1].id
        env.players[1].heading = 123.44
        env.fire('corkybox:admin:update', 1, { id = id, name = 'Nouveau nom', move = true })
        env.players[1].heading = 10.0
        env.fire('corkybox:admin:update', 1, { id = id, name = 'Nouveau nom', heading = '123.4', move = true })
        eq(Corky.Locations.get(id).heading, 10.0)
    end)
    test('refus en rafale : une seule ligne de journal', function()
        local before = #env.audit
        env.clock = env.clock + 5000
        source = 2
        for _ = 1, 20 do env.handlers['corkybox:admin:create'](shop) end
        source = nil
        eq(#env.audit, before + 1)
    end)
    test('retrait réversible et persistance après relance', function()
        local id = Corky.Locations.list()[2].id
        env.fire('corkybox:admin:remove', 1, id)
        eq(env.locations[id].active, 0)
        env.restart()
        eq(Corky.Locations.count(), 1)
    end)
    test('identifiants invalides ignorés', function()
        env.fire('corkybox:admin:remove', 1, 'abc')
        env.fire('corkybox:admin:update', 1, nil)
        env.fire('corkybox:location:interact', 1, -5)
        eq(Corky.Locations.count(), 1)
    end)
    test('panne base : message d\'erreur et rien en mémoire', function()
        env.failInsert = true
        env.fire('corkybox:admin:create', 1, shop)
        env.failInsert = false
        eq(env.last('corkybox:admin:result').args[1].ok, false)
        eq(Corky.Locations.count(), 1)
    end)
    test('interaction : distance vérifiée par le serveur', function()
        local location = Corky.Locations.list()[1]
        env.players[2].coords = vector3(location.x + 100, location.y, location.z)
        env.fire('corkybox:location:interact', 2, location.id)
        eq(env.last('esx:showNotification').args[1], Corky.L('too_far'))
        env.players[2].coords = vector3(location.x, location.y, location.z)
        env.fire('corkybox:location:interact', 2, location.id)
        eq(env.last('corkybox:shop:open').args[1].location.id, location.id)
    end)
    test('commande admin : refus au joueur, ouverture au staff', function()
        env.sent = {}
        env.clock = env.clock + 5000
        env.commands.corkyboxadmin(2)
        eq(env.last('corkybox:admin:open'), nil)
        env.commands.corkyboxadmin(3)
        eq(env.last('corkybox:admin:open').args[1].canManage, false)
    end)
    test('argent ESX : jamais de solde négatif', function()
        eq(Corky.Framework.removeMoney(2, 'cash', 101), false)
        eq(env.players[2].accounts.money, 100)
        eq(Corky.Framework.removeMoney(2, 'cash', 100), true)
        eq(Corky.Framework.removeMoney(2, 'cash', 1), false)
        eq(Corky.Framework.removeMoney(2, 'bank', -5), false)
        eq(Corky.Framework.removeMoney(2, 'bank', 1.5), false)
        eq(Corky.Framework.addMoney(2, 'crypto', 5), false)
    end)
    test('commande de test inactive hors Debug', function()
        local before = #env.audit
        env.commands.corkyboxtest(1, { 'cd' })
        eq(#env.audit, before)
    end)
    test('base indisponible : démarrage refusé', function()
        env.databaseDown = true
        env.restart()
        env.databaseDown = false
        eq(Corky.ready, false)
        eq(env.commands.corkyboxadmin, nil)
    end)
    test('inventaire absent : démarrage refusé sans écriture', function()
        env.resources.ox_inventory = 'missing'
        env.sql = {}
        env.restart()
        env.resources.ox_inventory = 'started'
        eq(Corky.ready, false); eq(#env.sql, 0)
    end)
end
