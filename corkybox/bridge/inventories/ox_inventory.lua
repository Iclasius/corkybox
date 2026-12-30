-- Pont ox_inventory : objets uniques avec métadonnées.
-- `instances` : ce pont sait lire et modifier un objet précis (baladeur et CD).
local Bridge = { validated = false, instances = true }

function Bridge.init() return true end

function Bridge.hasItem(name)
    return exports.ox_inventory:Items(name) ~= nil
end

function Bridge.canCarry(source, item, metadata, count)
    return exports.ox_inventory:CanCarryItem(source, item, count or 1, metadata) == true
end

function Bridge.add(source, item, metadata)
    return exports.ox_inventory:AddItem(source, item, 1, metadata) == true
end

function Bridge.remove(source, item, slot)
    return exports.ox_inventory:RemoveItem(source, item, 1, nil, slot) == true
end

function Bridge.list(source, item)
    local out = {}
    for _, entry in pairs(exports.ox_inventory:Search(source, 'slots', item) or {}) do
        out[#out + 1] = { slot = entry.slot, metadata = entry.metadata or {} }
    end
    return out
end

function Bridge.getSlot(source, slot)
    local entry = exports.ox_inventory:GetSlot(source, slot)
    if not entry then return nil end
    return { name = entry.name, slot = slot, metadata = entry.metadata or {} }
end

function Bridge.setMetadata(source, slot, metadata)
    exports.ox_inventory:SetMetadata(source, slot, metadata)
end

Corky.Inventories.ox_inventory = Bridge
