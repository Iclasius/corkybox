-- Disquaires et studios : cache mémoire adossé à cb_locations.
Corky.Locations = {}

local cache = {}

local function fromRow(row)
    return {
        id = row.id, kind = row.kind, name = row.name, model = row.model, scenario = row.scenario,
        x = row.x, y = row.y, z = row.z, heading = row.heading,
        blip = row.blip == true or row.blip == 1,
        blipSprite = row.blip_sprite, blipColor = row.blip_color,
    }
end

function Corky.Locations.load()
    cache = {}
    for _, row in ipairs(MySQL.query.await('SELECT * FROM cb_locations WHERE active = 1') or {}) do
        cache[row.id] = fromRow(row)
    end
end

function Corky.Locations.get(id)
    return cache[id]
end

function Corky.Locations.count()
    local total = 0
    for _ in pairs(cache) do total = total + 1 end
    return total
end

-- Liste envoyée aux clients, triée pour un affichage stable.
function Corky.Locations.list()
    local out = {}
    for _, location in pairs(cache) do out[#out + 1] = location end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

function Corky.Locations.create(data, position, actor)
    local location = {
        kind = data.kind, name = data.name, model = data.model, scenario = data.scenario,
        x = position.x, y = position.y, z = position.z, heading = data.heading or position.heading,
        blip = data.blip, blipSprite = data.blipSprite, blipColor = data.blipColor,
    }
    location.id = MySQL.insert.await(
        'INSERT INTO cb_locations (kind, name, model, scenario, x, y, z, heading, blip, blip_sprite, blip_color, '
            .. 'created_by, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP(), UTC_TIMESTAMP())',
        { location.kind, location.name, location.model, location.scenario, location.x, location.y, location.z,
            location.heading, location.blip and 1 or 0, location.blipSprite, location.blipColor, actor })
    if not location.id then return nil end
    cache[location.id] = location
    return location
end

-- `position` vaut nil quand l'établissement ne doit pas être déplacé.
-- Le type (disquaire ou studio) n'est jamais modifié.
function Corky.Locations.update(id, data, position)
    local current = cache[id]
    if not current then return nil end
    local location = {
        id = id, kind = current.kind, name = data.name, model = data.model, scenario = data.scenario,
        x = position and position.x or current.x,
        y = position and position.y or current.y,
        z = position and position.z or current.z,
        heading = data.heading or (position and position.heading) or current.heading,
        blip = data.blip, blipSprite = data.blipSprite, blipColor = data.blipColor,
    }
    MySQL.update.await(
        'UPDATE cb_locations SET name = ?, model = ?, scenario = ?, x = ?, y = ?, z = ?, heading = ?, blip = ?, '
            .. 'blip_sprite = ?, blip_color = ?, updated_at = UTC_TIMESTAMP() WHERE id = ?',
        { location.name, location.model, location.scenario, location.x, location.y, location.z, location.heading,
            location.blip and 1 or 0, location.blipSprite, location.blipColor, id })
    cache[id] = location
    return location
end

-- Retrait réversible : la ligne reste en base (les lots suivants y rattachent stocks et recettes).
function Corky.Locations.remove(id)
    if not cache[id] then return false end
    MySQL.update.await('UPDATE cb_locations SET active = 0, updated_at = UTC_TIMESTAMP() WHERE id = ?', { id })
    cache[id] = nil
    return true
end
