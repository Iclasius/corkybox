-- Qui peut créer et publier des albums. Fichier serveur uniquement.

Corky.Config.Creation = {
    -- 'everyone' : tout le monde ; 'jobs' : métiers ci-dessous ; 'ace' : ACE corkybox.create
    mode = 'everyone',
    jobs = {}, -- exemple : { 'musicien', 'label' }
}

-- Protection contre les abus, modifiable en jeu (menu admin). 0 = pas de limite.
-- Les modifications comptent comme des publications ; supprimer un disque ne remet rien à zéro.
Corky.Config.Creation.publishCooldownMinutes = 5
Corky.Config.Creation.publishPerDay = 10
