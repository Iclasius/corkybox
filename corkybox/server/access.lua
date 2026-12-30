-- Contrôle des droits, toujours côté serveur.
Corky.Access = {}

function Corky.Access.role(source)
    if source == 0 then return 'superadmin' end
    return Corky.Permissions.resolve(Corky.Config.Permissions, function(ace)
        return IsPlayerAceAllowed(source, ace)
    end, Corky.Framework.groups(source))
end

function Corky.Access.can(source, permission)
    return Corky.Permissions.allows(Corky.Config.Permissions, Corky.Access.role(source), permission)
end
