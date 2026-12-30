-- Sources musicales et images. Fichier serveur uniquement.
-- N'ajoutez que des contenus dont vous avez les droits ou l'autorisation d'usage.
-- YouTube, Spotify et les autres plateformes ne sont pas des sources : ne les ajoutez pas.

Corky.Config.Sources = {
    -- Domaines HTTPS autorisés pour les adresses audio saisies par les créateurs.
    -- Vide = aucune adresse acceptée. Exemple : { 'audio.monserveur.fr' }
    -- pomf.lain.la : gratuit, sans compte ; les fichiers sont servis par pomf2.lain.la.
    -- Service tiers sans garantie : s'il disparaît, les disques qui l'utilisent deviennent muets.
    audioDomains = { 'pomf2.lain.la' },

    -- Page ouverte par le bouton « Ajouter ma musique » (hébergeur du domaine ci-dessus).
    -- Vide = pas de bouton.
    uploadPage = 'https://pomf.lain.la/',
    audioExtensions = { 'ogg', 'mp3', 'wav' }, -- .ogg recommandé

    -- Domaines autorisés pour les pochettes en ligne. Vide = bibliothèque fournie uniquement.
    imageDomains = { 'pomf2.lain.la' }, -- même hébergeur que la musique
    imageExtensions = { 'png', 'jpg', 'jpeg', 'webp' },

    -- Vérifie que l'adresse répond avant de publier.
    checkReachable = true,
    maxAudioBytes = 25 * 1024 * 1024,

    -- Fichiers que VOUS placez dans web/audio/ (avec les droits). Proposés aux créateurs.
    -- { id = 'intro', title = 'Intro maison', file = 'intro.ogg' }
    library = {},
}
