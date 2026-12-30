-- Réglages serveur uniquement.
-- Le webhook Discord se déclare dans server.cfg, jamais dans ce fichier :
--   set corkybox_webhook "https://discord.com/api/webhooks/..."

Corky.Config.Server = {
    auditRetentionDays = 90, -- 0 = conservation illimitée
    webhookConvar = 'corkybox_webhook',
}
