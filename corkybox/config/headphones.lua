-- Casque audio : mis à l'ouverture du baladeur, gardé tant que dure l'écoute. Envoyé aux clients.

Corky.Config.Headphones = {
    enabled = true,
    model = 'ba_prop_battle_headphones_dj',     -- casque de DJ (contenu After Hours)
    bone = 31086,                              -- tête
    -- Réglé en jeu, séparé car les têtes n'ont pas la même taille.
    male = { position = { x = 0.090, y = 0.0, z = 0.0 }, rotation = { x = 0.0, y = 90.0, z = 180.0 } },
    female = { position = { x = 0.095, y = 0.0, z = 0.0 }, rotation = { x = 0.0, y = 90.0, z = 180.0 } },
    -- Gestes repris du casque de véhicule de GTA.
    animation = { dict = 'veh@common@fp_helmet@', on = 'put_on_helmet', off = 'take_off_helmet_stand' },
    handsDelay = 900,                          -- ms avant que le casque apparaisse ou disparaisse
    -- Commande /corkyboxcasque [femme|homme] : règle la position aux flèches du clavier. Mettre false en production.
    tuning = false,
}
