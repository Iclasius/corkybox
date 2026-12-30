-- Interaction par qb-target. NON VALIDÉ en jeu.
Corky.Interactions['qb-target'] = {
    attach = function(ped, _, label, onSelect)
        exports['qb-target']:AddTargetEntity(ped, {
            options = { { label = label, icon = 'fas fa-compact-disc', action = onSelect } },
            distance = Corky.Config.Locations.interactDistance,
        })
    end,
    detach = function(ped)
        exports['qb-target']:RemoveTargetEntity(ped)
    end,
}
