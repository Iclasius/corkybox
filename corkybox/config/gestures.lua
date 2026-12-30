-- Gestes courts du personnage, sans objet en main. Envoyé aux clients.
-- Animations du jeu de base, à vérifier en jeu : remplacez-les librement. false = pas de gestes.

Corky.Config.Gestures = {
    enabled = true,
    insert = { dict = 'anim@mp_player_intmenu@key_fob@', name = 'fob_click', time = 900 },
    eject = { dict = 'anim@mp_player_intmenu@key_fob@', name = 'fob_click', time = 900 },
    buy = { dict = 'mp_common', name = 'givetake1_a', time = 1600 },
    withdraw = { dict = 'mp_common', name = 'givetake1_a', time = 1600 },
    publish = { dict = 'mp_common', name = 'givetake1_a', time = 1600 },
}
