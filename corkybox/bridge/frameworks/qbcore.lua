-- Pont QBCore (qb-core). NON VALIDÉ sur un serveur réel.
local Bridge = { validated = false }

local function player(source)
    return exports['qb-core']:GetPlayer(source)
end

function Bridge.init() end

function Bridge.characterId(source)
    local p = player(source)
    return p and p.PlayerData.citizenid or nil
end

function Bridge.characterName(source)
    local p = player(source)
    local info = p and p.PlayerData.charinfo
    return info and ('%s %s'):format(info.firstname or '', info.lastname or '') or nil
end

-- Le staff QBCore passe par les ACE ; voir docs/installation.md.
function Bridge.groups()
    return {}
end

function Bridge.job(source)
    local p = player(source)
    return p and p.PlayerData.job and p.PlayerData.job.name or nil
end

function Bridge.balance(source, account)
    local p = player(source)
    return p and p.PlayerData.money[account] or nil
end

function Bridge.removeMoney(source, account, amount, reason)
    if math.type(amount) ~= 'integer' or amount <= 0 then return false end
    local before = Bridge.balance(source, account)
    if not before or before < amount then return false end
    return player(source).Functions.RemoveMoney(account, amount, reason) == true
end

function Bridge.addMoney(source, account, amount, reason)
    if math.type(amount) ~= 'integer' or amount <= 0 then return false end
    if not Bridge.balance(source, account) then return false end
    return player(source).Functions.AddMoney(account, amount, reason) == true
end

function Bridge.notify(source, message, kind)
    TriggerClientEvent('QBCore:Notify', source, message, kind == 'error' and 'error' or 'primary')
end

Corky.Frameworks.qbcore = Bridge
