-- Retire les adresses et jetons des textes envoyés dans les journaux.
function Corky.Redact(value)
    if type(value) == 'string' then
        return (value:gsub('[%a][%w+.-]*://%S+', '[adresse masquée]'))
    end
    if type(value) ~= 'table' then return value end
    local out = {}
    for key, item in pairs(value) do
        local name = tostring(key):lower()
        if name:find('token') or name:find('url') or name:find('webhook') or name:find('secret') then
            out[key] = '[masqué]'
        else
            out[key] = Corky.Redact(item)
        end
    end
    return out
end
