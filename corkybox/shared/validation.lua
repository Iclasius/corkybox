-- Règles pures de validation des saisies.
Corky.Validation = {}

local V = Corky.Validation

local function trim(value)
    return (value:gsub('^%s+', ''):gsub('%s+$', ''))
end

-- Longueur en caractères (et non en octets) ; nil si le texte n'est pas de l'UTF-8 valide.
function V.text(value, minLength, maxLength)
    if type(value) ~= 'string' then return nil end
    value = trim(value)
    local length = utf8.len(value)
    if not length or length < minLength or length > maxLength then return nil end
    if value:find('%c') or value:find('[<>~]') then return nil end
    return value
end

function V.identifier(value, maxLength)
    if type(value) ~= 'string' or #value == 0 or #value > maxLength then return nil end
    if not value:find('^[%w_]+$') then return nil end
    return value
end

function V.integer(value, minValue, maxValue)
    value = tonumber(value)
    if not value or math.type(value) == nil or value ~= value then return nil end
    if value % 1 ~= 0 or value < minValue or value > maxValue then return nil end
    return math.tointeger(value)
end

function V.number(value, minValue, maxValue)
    value = tonumber(value)
    if not value or value ~= value or value < minValue or value > maxValue then return nil end
    return value + 0.0
end

-- Valide la fiche d'un établissement envoyée par l'interface.
-- Renvoie la fiche nettoyée, ou nil et la clé du champ refusé.
function V.location(data, defaults)
    if type(data) ~= 'table' then return nil, 'invalid_kind' end
    local kind = data.kind
    if kind ~= 'shop' and kind ~= 'studio' then return nil, 'invalid_kind' end
    local d = defaults[kind]

    local function pick(value, fallback)
        if value == nil or value == '' then return fallback end
        return value
    end

    local out = { kind = kind, blip = data.blip ~= false }
    out.name = V.text(data.name, 2, 60)
    if not out.name then return nil, 'invalid_name' end
    out.model = V.identifier(pick(data.model, d.model), 60)
    if not out.model then return nil, 'invalid_model' end
    out.scenario = V.identifier(pick(data.scenario, d.scenario), 60)
    if not out.scenario then return nil, 'invalid_scenario' end
    out.blipSprite = V.integer(pick(data.blipSprite, d.blipSprite), 1, 965)
    if not out.blipSprite then return nil, 'invalid_sprite' end
    out.blipColor = V.integer(pick(data.blipColor, d.blipColor), 0, 85)
    if not out.blipColor then return nil, 'invalid_color' end
    if data.heading ~= nil and data.heading ~= '' then
        out.heading = V.number(data.heading, 0, 360)
        if not out.heading then return nil, 'invalid_heading' end
    end
    return out
end
