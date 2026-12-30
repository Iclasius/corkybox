-- Albums et catalogue. Envoyé aux clients : aucun secret ici.

Corky.Config.Catalogue = {
    pageSize = 12,
    previewSeconds = 20,           -- durée de l'aperçu chez le disquaire
    maxTracks = 20,
    maxAlbumsPerCreator = 30,
    -- Seuils : single jusqu'à `single` pistes, EP jusqu'à `ep`, album au-delà.
    types = { single = 2, ep = 6 },
    genres = { 'Ambiance', 'Électro', 'Hip-hop', 'Pop', 'R&B', 'Reggae', 'Rock', 'Jazz', 'Autre' },
    -- Pochettes originales fournies dans web/covers
    covers = { 'vinyle', 'ocean', 'ville', 'coucher' },
}

-- Prix fixé par le serveur. VALEURS D'EXEMPLE à ajuster à votre économie.
Corky.Config.Price = {
    mode = 'track',                -- 'track' (par piste) ou 'flat' (forfait par type)
    perTrack = 15,
    flat = { single = 30, ep = 75, album = 150 },
}
