-- Journal des actions (base de données et webhook Discord facultatif).
Corky.Audit = {}

local function actorOf(source)
    if source == 0 then return 'console', 'Console' end
    local id = Corky.Framework.characterId(source) or GetPlayerIdentifierByType(source, 'license')
    -- Pseudo FiveM d'abord, puis nom du personnage : on sait qui était derrière.
    local name = GetPlayerName(source) or 'inconnu'
    local character = Corky.Framework.characterName(source)
    if character and character ~= name then name = ('%s (%s)'):format(name, character) end
    local cut = utf8.offset(name, 81) -- 80 caractères sans couper un accent
    if cut then name = name:sub(1, cut - 1) end
    return tostring(id or 'inconnu'):sub(1, 80), name
end

local function webhook(actorName, action, target)
    local url = GetConvar(Corky.Config.Server.webhookConvar, '')
    if url == '' then return end
    local content = Corky.Redact(('**Musique** · %s · %s · %s'):format(action, actorName, target or '-'))
    PerformHttpRequest(url, function(status)
        if status < 200 or status >= 300 then
            print(('[corkybox] webhook Discord en échec (HTTP %s)'):format(status))
        end
    end, 'POST', json.encode({ content = content, allowed_mentions = { parse = {} } }),
        { ['Content-Type'] = 'application/json' })
end

-- Une panne du journal ne doit jamais bloquer l'action du joueur.
function Corky.Audit.record(source, action, target, details, reason)
    local actor, actorName = actorOf(source)
    local ok, problem = pcall(MySQL.insert.await,
        'INSERT INTO cb_audit (created_at, actor, actor_name, action, target, reason, details) '
            .. 'VALUES (UTC_TIMESTAMP(), ?, ?, ?, ?, ?, ?)',
        { actor, actorName, action, target, reason, details and json.encode(Corky.Redact(details)) or nil })
    if not ok then print(('[corkybox] journal non enregistré : %s'):format(problem)) end
    webhook(actorName, action, target)
end

function Corky.Audit.purge()
    local days = Corky.Config.Server.auditRetentionDays
    if days <= 0 then return end
    local ok, problem = pcall(MySQL.update.await,
        'DELETE FROM cb_audit WHERE created_at < UTC_TIMESTAMP() - INTERVAL ? DAY', { days })
    if not ok then print(('[corkybox] purge du journal impossible : %s'):format(problem)) end
end
