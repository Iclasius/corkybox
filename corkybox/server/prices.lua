-- Prix réglés en jeu par le staff. Les fichiers config donnent les valeurs de départ ;
-- ce qui est enregistré en base les remplace, y compris après un redémarrage.
Corky.Prices = {}

local P = Corky.Prices
local MAX = 1000000
local MODES = { [0] = 'track', [1] = 'flat' }
local defaults

-- nom enregistré -> table de configuration, clé, maximum
local function fields()
    local price, economy, creation = Corky.Config.Price, Corky.Config.Economy, Corky.Config.Creation
    return {
        perTrack = { price, 'perTrack', MAX },
        single = { price.flat, 'single', MAX },
        ep = { price.flat, 'ep', MAX },
        album = { price.flat, 'album', MAX },
        playerPrice = { economy, 'playerPrice', MAX },
        commissionPercent = { economy, 'commissionPercent', 100 },
        creationFeePerTrack = { economy, 'creationFeePerTrack', MAX },
        restockFeePerUnit = { economy, 'restockFeePerUnit', MAX },
        publishCooldownMinutes = { creation, 'publishCooldownMinutes', 10080 },
        publishPerDay = { creation, 'publishPerDay', 1000 },
    }
end

function P.current()
    local out = { mode = Corky.Config.Price.mode }
    for name, field in pairs(fields()) do out[name] = field[1][field[2]] end
    return out
end

local function apply(values)
    for name, field in pairs(fields()) do
        if values[name] then field[1][field[2]] = values[name] end
    end
    if values.mode then Corky.Config.Price.mode = values.mode end
end

function P.load()
    defaults = defaults or P.current()
    local values = {}
    for _, row in ipairs(MySQL.query.await('SELECT name, value FROM cb_settings') or {}) do
        if row.name == 'mode' then values.mode = MODES[row.value] else values[row.name] = row.value end
    end
    apply(values)
end

-- Renvoie false si une valeur est refusée ; rien n'est alors modifié.
function P.save(data)
    if type(data) ~= 'table' or (data.mode ~= 'track' and data.mode ~= 'flat') then return false end
    local values = { mode = data.mode }
    local rows = { { 'mode', data.mode == 'flat' and 1 or 0 } }
    for name, field in pairs(fields()) do
        local value = Corky.Validation.integer(data[name], 0, field[3])
        if not value then return false end
        values[name] = value
        rows[#rows + 1] = { name, value }
    end
    local queries = {}
    for _, row in ipairs(rows) do
        queries[#queries + 1] = {
            query = 'INSERT INTO cb_settings (name, value, updated_at) VALUES (?, ?, UTC_TIMESTAMP()) '
                .. 'ON DUPLICATE KEY UPDATE value = VALUES(value), updated_at = UTC_TIMESTAMP()',
            values = row,
        }
    end
    if MySQL.transaction.await(queries) ~= true then return false end
    apply(values)
    return true
end

-- Retour aux valeurs des fichiers config.
function P.reset()
    MySQL.query.await('DELETE FROM cb_settings')
    apply(defaults)
end
