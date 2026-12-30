-- Vérifie qu'une adresse autorisée répond. Les redirections ne sont pas suivies.
Corky.Reachability = {}

local function header(headers, name)
    for key, value in pairs(headers or {}) do
        if tostring(key):lower() == name then return tostring(value) end
    end
end

-- `family` vaut 'audio' ou 'image'. À appeler depuis un fil d'exécution (elle attend la réponse).
function Corky.Reachability.check(url, family, maxBytes)
    local pending = promise.new()
    local done = false
    local function finish(ok, reason)
        if done then return end
        done = true
        pending:resolve({ ok = ok, reason = reason })
    end

    PerformHttpRequest(url, function(status, _, headers)
        if status ~= 200 and status ~= 206 then return finish(false, 'HTTP ' .. tostring(status)) end
        local kind = (header(headers, 'content-type') or ''):lower()
        local accepted = kind:find('^' .. family .. '/') or (family == 'audio' and kind:find('^application/ogg'))
        if not accepted then return finish(false, 'type de contenu inattendu') end
        -- Réponse partielle : la taille totale est après le « / » de Content-Range.
        local size
        if status == 206 then
            size = tonumber((header(headers, 'content-range') or ''):match('/(%d+)$'))
        else
            size = tonumber(header(headers, 'content-length'))
        end
        if size == 0 then return finish(false, 'fichier vide') end
        if size and maxBytes and size > maxBytes then return finish(false, 'fichier trop volumineux') end
        finish(true)
    -- Pas de HEAD : FiveM échoue (HTTP 0) quand le serveur annonce une taille. On demande le premier octet.
    end, 'GET', '', { Range = 'bytes=0-0' }, { followLocation = false })

    SetTimeout(8000, function() finish(false, 'délai dépassé') end)
    local result = Citizen.Await(pending)
    return result.ok, result.reason
end
