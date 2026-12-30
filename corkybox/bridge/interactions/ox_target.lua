-- Interaction par ox_target.
Corky.Interactions.ox_target = {
    attach = function(ped, location, label, onSelect)
        exports.ox_target:addLocalEntity(ped, { {
            name = 'corkybox_' .. location.id,
            label = label,
            icon = 'fa-solid fa-compact-disc',
            distance = Corky.Config.Locations.interactDistance,
            onSelect = onSelect,
        } })
    end,
    detach = function(ped, location)
        exports.ox_target:removeLocalEntity(ped, 'corkybox_' .. location.id)
    end,
}
