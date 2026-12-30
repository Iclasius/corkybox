-- Commandes de diagnostic (console ou super-admin).

local function output(source, message)
    if source == 0 then return print('[corkybox] ' .. message) end
    Corky.notifyRaw(source, message, 'info')
end

RegisterCommand('corkyboxdiag', function(source)
    if not Corky.ready then return output(source, Corky.L('not_ready')) end
    if not Corky.Access.can(source, 'diagnostics') then return output(source, Corky.L('denied')) end
    local bridges = Corky.bridges
    output(source, ('framework=%s inventaire=%s interaction=%s établissements=%d objet_cd=%s objet_baladeur=%s')
        :format(bridges.framework, bridges.inventory, bridges.interaction, Corky.Locations.count(),
            Corky.Inventory.hasItem(Corky.Config.Items.cd) and 'ok' or 'ABSENT',
            Corky.Inventory.hasItem(Corky.Config.Items.player) and 'ok' or 'ABSENT'))
end, false)

-- Uniquement avec Config.Debug : donne un objet de test pour valider le pont inventaire.
RegisterCommand('corkyboxtest', function(source, args)
    if not Corky.Config.Debug or source == 0 or not Corky.ready then return end
    if not Corky.Access.can(source, 'diagnostics') then return output(source, Corky.L('denied')) end
    local item = args[1] == 'cd' and Corky.Config.Items.cd or Corky.Config.Items.player
    local metadata = { serial = ('TEST-%d-%d'):format(os.time(), math.random(1000, 9999)), test = true }
    local added = Corky.Inventory.canCarry(source, item, metadata) and Corky.Inventory.add(source, item, metadata)
    Corky.Audit.record(source, 'test.item', item, { serial = metadata.serial, added = added })
    output(source, added and ('objet de test donné : ' .. metadata.serial) or 'ajout refusé par l\'inventaire')
end, false)
