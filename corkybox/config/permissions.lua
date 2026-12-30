-- Permissions du staff. Fichier serveur uniquement.
-- Trois niveaux : moderator < admin < superadmin.
-- Un joueur obtient un niveau par ACE (corkybox.moderator, corkybox.admin, corkybox.superadmin)
-- ou par son groupe framework ci-dessous. Sans correspondance : aucun droit.

Corky.Config.Permissions = {
    frameworkGroups = {
        mod = 'moderator',
        admin = 'admin',
        superadmin = 'superadmin',
        god = 'superadmin', -- QBCore / Qbox
    },
    -- Niveau minimal requis pour chaque action
    required = {
        ['admin.open'] = 'moderator',
        ['locations.manage'] = 'superadmin',
        ['diagnostics'] = 'superadmin',
        ['devices.manage'] = 'admin', -- donner ou détruire un baladeur
        ['prices.manage'] = 'superadmin', -- prix de la boutique, commission et frais
        ['reports.view'] = 'moderator',   -- signalements, liste et fiches des disques
        ['album.moderate'] = 'moderator', -- suspendre, réactiver, bloquer une version
        ['album.edit'] = 'admin',         -- corriger un disque (nouvelle version)
        ['album.delete'] = 'superadmin',  -- suppression définitive
        ['sanctions'] = 'admin',          -- interdire de publier, mots interdits
        ['money'] = 'admin',              -- ventes, remboursements, gel des recettes
        ['items'] = 'admin',              -- donner ou annuler un objet précis
        ['logs'] = 'admin',
    },
}
