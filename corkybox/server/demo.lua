-- Albums de démonstration : fictifs, hors base de données, jamais vendables.
-- Les sons sont des notes de synthèse originales (web/audio/demo_*.wav).
Corky.Demo = {}

local ALBUMS = {
    {
        demo = true, id = -1, title = 'Démo · Nuit de synthèse', artist = 'Studio Démo', type = 'single',
        genre = 'Électro', year = 1999, cover = 'library:ville', explicit = false,
        label = 'Démonstration', description = 'Disque fictif pour essayer le catalogue.',
        tracks = { { title = 'Trois notes', file = 'demo_nuit.wav', duration = 6 } },
    },
    {
        demo = true, id = -2, title = 'Démo · Marée basse', artist = 'Studio Démo', type = 'single',
        genre = 'Ambiance', year = 2001, cover = 'library:ocean', explicit = false,
        label = 'Démonstration', description = 'Disque fictif pour essayer le catalogue.',
        tracks = { { title = 'Ressac', file = 'demo_maree.wav', duration = 6 } },
    },
}

function Corky.Demo.list()
    return Corky.Config.Demo and ALBUMS or {}
end
