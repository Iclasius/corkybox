-- Règles pures de validation des adresses et des références de sources.
Corky.Sources = {}

local S = Corky.Sources

local function contains(list, value)
    for _, item in ipairs(list) do
        if item == value then return true end
    end
    return false
end

-- Domaine exact ou sous-domaine d'un domaine autorisé.
local function allowedHost(host, domains)
    for _, domain in ipairs(domains) do
        domain = domain:lower()
        if host == domain or host:sub(-(#domain + 1)) == '.' .. domain then return true end
    end
    return false
end

-- Accepte uniquement https://domaine-autorisé/chemin.extension
function S.url(value, domains, extensions)
    if type(value) ~= 'string' or #value > 500 then return nil end
    if value:find('[%s%c"\'<>\\`]') then return nil end
    local host, path = value:match('^https://([^/?#]+)(/[^#]*)$')
    if not host then return nil end
    -- Ni identifiants, ni port, ni adresse IP : uniquement un nom de domaine.
    if host:find('[^%w%.%-]') or host:find('^[%d%.]+$') then return nil end
    host = host:lower()
    if not allowedHost(host, domains) then return nil end
    local extension = (path:match('^[^?]*') or ''):match('%.(%w+)$')
    if not extension or not contains(extensions, extension:lower()) then return nil end
    return value
end

function S.libraryEntry(config, id)
    for _, entry in ipairs(config.library) do
        if entry.id == id then return entry end
    end
end

-- Source d'une piste : { type = 'url', ref = adresse } ou { type = 'library', ref = identifiant }.
function S.audio(config, kind, ref)
    if kind == 'url' then
        local url = S.url(ref, config.audioDomains, config.audioExtensions)
        if url then return { type = 'url', ref = url } end
    elseif kind == 'library' then
        if S.libraryEntry(config, ref) then return { type = 'library', ref = ref } end
    end
end

-- Pochette : 'library:nom' ou adresse d'image autorisée.
function S.cover(config, catalogue, value)
    if type(value) ~= 'string' or value == '' then return 'library:' .. catalogue.covers[1] end
    local name = value:match('^library:(.+)$')
    if name then
        if contains(catalogue.covers, name) then return value end
        return nil
    end
    return S.url(value, config.imageDomains, config.imageExtensions)
end
