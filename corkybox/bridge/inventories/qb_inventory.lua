-- Pont qb-inventory 2.2.3 et plus. NON VALIDÉ sur un serveur réel.
local Bridge = { validated = false }
local MINIMUM = { 2, 2, 3 }

local function atLeast(version, minimum)
    local parts = {}
    for number in tostring(version):gmatch('%d+') do parts[#parts + 1] = tonumber(number) end
    for index, wanted in ipairs(minimum) do
        local value = parts[index] or 0
        if value ~= wanted then return value > wanted end
    end
    return true
end

-- Les versions plus anciennes n'ont pas les hooks de transfert nécessaires.
function Bridge.init()
    local version = GetResourceMetadata('qb-inventory', 'version', 0)
    if not atLeast(version, MINIMUM) then
        return false, ('qb-inventory %s trop ancien (2.2.3 minimum)'):format(tostring(version))
    end
    return true
end

function Bridge.hasItem(name)
    return exports['qb-core']:GetCoreObject().Shared.Items[name] ~= nil
end

function Bridge.canCarry(source, item)
    return exports['qb-inventory']:CanAddItem(source, item, 1) == true
end

function Bridge.add(source, item, metadata)
    return exports['qb-inventory']:AddItem(source, item, 1, false, metadata, 'corkybox') == true
end

function Bridge.remove(source, item, slot)
    return exports['qb-inventory']:RemoveItem(source, item, 1, slot, 'corkybox') == true
end

function Bridge.list(source, item)
    local out = {}
    for _, entry in pairs(exports['qb-inventory']:GetItemsByName(source, item) or {}) do
        out[#out + 1] = { slot = entry.slot, metadata = entry.info or {} }
    end
    return out
end

Corky.Inventories['qb-inventory'] = Bridge
