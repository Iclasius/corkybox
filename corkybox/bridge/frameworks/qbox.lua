-- Pont Qbox (qbx_core). NON VALIDÉ sur un serveur réel.
local Bridge = { validated = false }

local function player(source)
    return exports.qbx_core:GetPlayer(source)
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

-- Le staff Qbox passe par les ACE ; voir docs/installation.md.
function Bridge.groups()
    return {}
end

function Bridge.job(source)
    local p = player(source)
    return p and p.PlayerData.job and p.PlayerData.job.name or nil
end

function Bridge.balance(source, account)
    if not player(source) then return nil end
    local amount = exports.qbx_core:GetMoney(source, account)
    return type(amount) == 'number' and amount or nil
end

function Bridge.removeMoney(source, account, amount, reason)
    if math.type(amount) ~= 'integer' or amount <= 0 then return false end
    local before = Bridge.balance(source, account)
    if not before or before < amount then return false end
    return exports.qbx_core:RemoveMoney(source, account, amount, reason) == true
end

function Bridge.addMoney(source, account, amount, reason)
    if math.type(amount) ~= 'integer' or amount <= 0 then return false end
    if not Bridge.balance(source, account) then return false end
    return exports.qbx_core:AddMoney(source, account, amount, reason) == true
end

function Bridge.notify(source, message, kind)
    exports.qbx_core:Notify(source, message, kind == 'error' and 'error' or 'inform')
end

Corky.Frameworks.qbox = Bridge
