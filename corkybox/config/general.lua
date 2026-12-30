-- Réglages généraux. Ce fichier est envoyé aux clients : aucun secret ici.

-- 'auto', 'esx', 'qbcore' ou 'qbox'
Corky.Config.Framework = 'auto'
-- 'auto', 'ox_inventory' ou 'qb-inventory'
Corky.Config.Inventory = 'auto'
-- 'auto', 'ox_target', 'qb-target' ou 'keyboard'
Corky.Config.Interaction = 'auto'

-- Commande d'administration (sans le /)
Corky.Config.AdminCommand = 'corkyboxadmin'

-- Active /corkyboxtest (réservée aux super-admins). Laisser à false en production.
Corky.Config.Debug = false

-- Albums de démonstration : fictifs, non vendables, visibles chez chaque disquaire.
Corky.Config.Demo = true

-- Noms des objets d'inventaire (voir install/items)
Corky.Config.Items = {
    cd = 'corkybox_cd',
    player = 'corkybox_player',
}

-- Raccourcis proposés par défaut pour le baladeur (chaque joueur peut les changer).
Corky.Config.PlayerKeys = { open = 'F6', pause = 'F7', next = 'F9', mini = 'F10' }
