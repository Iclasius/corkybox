-- Valeurs par défaut des disquaires et studios.
-- Aucun emplacement n'est préconfiguré : ils se créent en jeu avec la commande d'administration.

Corky.Config.Locations = {
    spawnDistance = 60.0,      -- distance d'apparition du PNJ
    interactDistance = 2.5,    -- distance d'interaction
    maxCount = 50,
    -- Icônes proposées dans l'administration (numéros : docs.fivem.net/docs/game-references/blips).
    -- `art` choisit le dessin d'aide de la fenêtre ; l'icône réelle est celle du jeu.
    icons = {
        { sprite = 136, name = 'Musique', art = 'note' },
        { sprite = 819, name = 'Studio', art = 'mic' },
        { sprite = 614, name = 'Club', art = 'disco' },
        { sprite = 93, name = 'Bar', art = 'glass' },
        { sprite = 135, name = 'Cinéma', art = 'film' },
        { sprite = 671, name = 'BD', art = 'book' },
    },
    defaults = {
        shop = { model = 'a_m_y_hipster_01', scenario = 'WORLD_HUMAN_STAND_IMPATIENT', blipSprite = 136, blipColor = 2 },
        studio = { model = 'a_m_y_hipster_02', scenario = 'WORLD_HUMAN_CLIPBOARD', blipSprite = 819, blipColor = 3 },
    },
}
