-- Espace de noms commun. Chargé en premier côté client et serveur.
Corky = Corky or {
    Config = {},
    Locales = {},
    Frameworks = {},
    Inventories = {},
    Interactions = {},
}

-- Texte localisé. Une clé inconnue est renvoyée telle quelle pour rester visible.
function Corky.L(key, ...)
    local text = Corky.Locales[key] or key
    if select('#', ...) > 0 then
        return text:format(...)
    end
    return text
end
