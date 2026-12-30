-- Pont ESX (es_extended). Comptes : 'cash' et 'bank'.
local Bridge = { validated = false }
local ESX
local ACCOUNTS = { cash = 'money', bank = 'bank' }

function Bridge.init()
    ESX = exports['es_extended']:getSharedObject()
end

local function player(source)
    return ESX.GetPlayerFromId(source)
end

function Bridge.characterId(source)
    local p = player(source)
    return p and p.getIdentifier() or nil
end

function Bridge.characterName(source)
    local p = player(source)
    return p and p.getName() or nil
end

function Bridge.groups(source)
    local p = player(source)
    return p and { p.getGroup() } or {}
end

function Bridge.job(source)
    local p = player(source)
    local job = p and p.getJob()
    return job and job.name or nil
end

function Bridge.balance(source, account)
    local p = player(source)
    local entry = p and ACCOUNTS[account] and p.getAccount(ACCOUNTS[account])
    return entry and entry.money or nil
end

-- ESX ne renvoie rien et ne contrôle pas le solde : on vérifie avant et après.
function Bridge.removeMoney(source, account, amount, reason)
    if math.type(amount) ~= 'integer' or amount <= 0 then return false end
    local before = Bridge.balance(source, account)
    if not before or before < amount then return false end
    player(source).removeAccountMoney(ACCOUNTS[account], amount, reason)
    return Bridge.balance(source, account) == before - amount
end

function Bridge.addMoney(source, account, amount, reason)
    if math.type(amount) ~= 'integer' or amount <= 0 then return false end
    local before = Bridge.balance(source, account)
    if not before then return false end
    player(source).addAccountMoney(ACCOUNTS[account], amount, reason)
    return Bridge.balance(source, account) == before + amount
end

function Bridge.notify(source, message, kind)
    TriggerClientEvent('esx:showNotification', source, message, kind or 'info')
end

Corky.Frameworks.esx = Bridge
