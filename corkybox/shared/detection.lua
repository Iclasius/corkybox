-- Choix des ponts. Fonction pure : `isUp(ressource)` indique si une ressource tourne.
-- Ordre important : qbx_core fournit aussi « qb-core », Qbox est donc testé en premier.
local FRAMEWORKS = {
    { id = 'qbox', resource = 'qbx_core', inventories = { 'ox_inventory' } },
    { id = 'qbcore', resource = 'qb-core', inventories = { 'ox_inventory', 'qb-inventory' } },
    { id = 'esx', resource = 'es_extended', inventories = { 'ox_inventory' } },
}

local TARGETS = { 'ox_target', 'qb-target' }

local function contains(list, value)
    for _, item in ipairs(list) do
        if item == value then return true end
    end
    return false
end

function Corky.Detect(config, isUp)
    local framework
    for _, candidate in ipairs(FRAMEWORKS) do
        local wanted = config.Framework == 'auto' or config.Framework == candidate.id
        if wanted and isUp(candidate.resource) then
            framework = candidate
            break
        end
    end
    if not framework then
        if config.Framework == 'auto' then return nil, Corky.L('err_framework_none') end
        return nil, Corky.L('err_framework_missing', config.Framework)
    end

    local inventory
    if config.Inventory == 'auto' then
        for _, name in ipairs(framework.inventories) do
            if isUp(name) then inventory = name break end
        end
        if not inventory then
            return nil, Corky.L('err_inventory_none', framework.id, table.concat(framework.inventories, ', '))
        end
    elseif contains(framework.inventories, config.Inventory) and isUp(config.Inventory) then
        inventory = config.Inventory
    else
        return nil, Corky.L('err_inventory_missing', config.Inventory, framework.id)
    end

    local interaction
    if config.Interaction == 'auto' then
        interaction = 'keyboard'
        for _, name in ipairs(TARGETS) do
            if isUp(name) then interaction = name break end
        end
    elseif config.Interaction == 'keyboard' or isUp(config.Interaction) then
        interaction = config.Interaction
    else
        return nil, Corky.L('err_interaction_missing', config.Interaction)
    end

    return { framework = framework.id, inventory = inventory, interaction = interaction }
end
