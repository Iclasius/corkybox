-- Niveaux de staff. Refus par défaut.
Corky.Permissions = {}

local RANK = { moderator = 1, admin = 2, superadmin = 3 }

-- Plus haut niveau parmi les ACE accordés et les groupes framework.
function Corky.Permissions.resolve(config, hasAce, groups)
    local best = 0
    local bestRole
    local function consider(role)
        if RANK[role] and RANK[role] > best then
            best, bestRole = RANK[role], role
        end
    end
    for role in pairs(RANK) do
        if hasAce('corkybox.' .. role) then consider(role) end
    end
    for _, group in ipairs(groups or {}) do
        consider(config.frameworkGroups[group])
    end
    return bestRole
end

function Corky.Permissions.allows(config, role, permission)
    local needed = config.required[permission]
    if not role or not needed then return false end
    return RANK[role] >= RANK[needed]
end
