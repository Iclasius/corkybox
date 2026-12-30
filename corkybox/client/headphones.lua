-- Casque audio : mis et retiré à la demande du baladeur. Jamais posé ni lâché au sol.
Corky.Headphones = {}

local H = Corky.Headphones
local object
local wanted = false
local step = 0 -- annule un geste en cours quand on change d'avis
local warned = false

local function config() return Corky.Config.Headphones end

local function delete()
    if object and DoesEntityExist(object) then DeleteEntity(object) end
    object = nil
end

-- Placement selon le personnage porté.
local function sex()
    return IsPedMale(PlayerPedId()) and 'male' or 'female'
end

-- Sans précision : le casque du joueur, sur sa propre tête.
local function attach(prop, ped, who)
    local fit = config()[who or sex()]
    local offset, turn = fit.position, fit.rotation
    ped = ped or PlayerPedId()
    AttachEntityToEntity(prop or object, ped, GetPedBoneIndex(ped, config().bone),
        offset.x, offset.y, offset.z, turn.x, turn.y, turn.z, true, true, false, true, 1, true)
end

local function load(name)
    local model = GetHashKey(name)
    if not IsModelInCdimage(model) then
        if not warned then print('[corkybox] modèle introuvable : ' .. name) end
        warned = true
        return nil
    end
    RequestModel(model)
    local limit = GetGameTimer() + 3000
    while not HasModelLoaded(model) do
        if GetGameTimer() > limit then return nil end
        Wait(0)
    end
    return model
end

local function create()
    if object and DoesEntityExist(object) then return true end
    local model = load(config().model)
    if not model then return false end
    local coords = GetEntityCoords(PlayerPedId())
    object = CreateObject(model, coords.x, coords.y, coords.z, true, true, false)
    SetEntityCollision(object, false, false)
    SetModelAsNoLongerNeeded(model)
    attach()
    return true
end

-- Geste du haut du corps, à pied seulement : en véhicule, le casque apparaît sans geste.
local function gesture(name)
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsPedRagdoll(ped) or IsPedInMeleeCombat(ped) or IsPedShooting(ped) then
        return false
    end
    local dict = config().animation.dict
    RequestAnimDict(dict)
    local limit = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > limit then return false end
        Wait(0)
    end
    TaskPlayAnim(ped, dict, name, 4.0, 4.0, config().handsDelay + 500, 48, 0.0, false, false, false)
    RemoveAnimDict(dict)
    return true
end

function H.set(on)
    if not config().enabled or wanted == on then return end
    wanted = on
    step = step + 1
    local mine = step
    CreateThread(function()
        if not on and not object then return end
        if gesture(on and config().animation.on or config().animation.off) then Wait(config().handsDelay) end
        if mine ~= step then return end
        if on then create() else delete() end
        -- L'envie a pu changer pendant le chargement du modèle.
        if not wanted then delete() end
    end)
end

-- Retrait immédiat : mort, eau, baladeur perdu, arrêt de la ressource.
function H.remove()
    wanted = false
    step = step + 1
    delete()
end

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then delete() end
end)

if config().tuning then
    -- Valeurs réglées sur cet ordinateur, gardées d'un redémarrage à l'autre.
    local function key(who) return 'headphones:' .. config().model .. ':' .. who end
    for _, who in ipairs({ 'male', 'female' }) do
        local saved = GetResourceKvpString(key(who))
        if saved then config()[who] = json.decode(saved) end
    end

    local HELP = '~INPUT_CELLPHONE_UP~ ~INPUT_CELLPHONE_DOWN~ hauteur  ~INPUT_CELLPHONE_LEFT~ ~INPUT_CELLPHONE_RIGHT~ '
        .. 'côté  ~INPUT_SCRIPTED_FLY_ZUP~ ~INPUT_SCRIPTED_FLY_ZDOWN~ avant/arrière~n~Maintenir ~INPUT_SPRINT~ : '
        .. 'tourner~n~~INPUT_FRONTEND_RDOWN~ garder  ~INPUT_CELLPHONE_CANCEL~ annuler'
    -- contrôle, axe, sens
    local KEYS = {
        { 172, 'x', 1 }, { 173, 'x', -1 }, { 174, 'z', 1 }, { 175, 'z', -1 }, { 10, 'y', 1 }, { 11, 'y', -1 },
    }
    local tuning = false

    local function copy(value) return { x = value.x + 0.0, y = value.y + 0.0, z = value.z + 0.0 } end

    -- Mannequin visible de soi seul, pour régler l'autre sexe sans changer de personnage.
    local function mannequin(who)
        local model = load(who == 'female' and 'mp_f_freemode_01' or 'mp_m_freemode_01')
        if not model then return nil end
        local front = GetOffsetFromEntityInWorldCoords(PlayerPedId(), 0.0, 1.5, -1.0)
        local ped = CreatePed(4, model, front.x, front.y, front.z, GetEntityHeading(PlayerPedId()) + 180.0,
            false, false)
        SetModelAsNoLongerNeeded(model)
        SetPedDefaultComponentVariation(ped)
        FreezeEntityPosition(ped, true)
        SetEntityInvincible(ped, true)
        SetBlockingOfNonTemporaryEvents(ped, true)
        return ped
    end

    local preview = {} -- mannequin et son casque, supprimés à la sortie

    local function clearPreview()
        for _, entity in pairs(preview) do
            if DoesEntityExist(entity) then DeleteEntity(entity) end
        end
        preview = {}
    end

    AddEventHandler('onResourceStop', function(resource)
        if resource == GetCurrentResourceName() then clearPreview() end
    end)

    -- /corkyboxcasque : sur soi. /corkyboxcasque femme (ou homme) : sur un mannequin.
    RegisterCommand('corkyboxcasque', function(_, args)
        if tuning then return end
        tuning = true
        local other = ({ femme = 'female', homme = 'male' })[args[1] or '']
        CreateThread(function()
            local who, ped, prop = other or sex(), nil, nil
            if other then
                ped = mannequin(other)
                local model = ped and load(config().model)
                if model then
                    local coords = GetEntityCoords(ped)
                    prop = CreateObject(model, coords.x, coords.y, coords.z, false, false, false)
                    SetEntityCollision(prop, false, false)
                    preview = { ped, prop }
                    attach(prop, ped, who)
                elseif ped then
                    DeleteEntity(ped)
                    ped = nil
                end
            elseif create() then
                ped, prop = PlayerPedId(), object
            end
            if not prop then tuning = false return end
            local before = config()[who]
            local fit = { position = copy(before.position), rotation = copy(before.rotation) }
            config()[who] = fit
            local hold = 0
            while tuning and DoesEntityExist(prop) do
                for _, control in ipairs({ 10, 11, 21, 172, 173, 174, 175, 177, 191, 199, 200 }) do
                    DisableControlAction(0, control, true)
                end
                BeginTextCommandDisplayHelp('STRING')
                AddTextComponentSubstringPlayerName(HELP)
                EndTextCommandDisplayHelp(0, false, false, -1)
                if GetGameTimer() >= hold then
                    local turning = IsDisabledControlPressed(0, 21)
                    for _, key in ipairs(KEYS) do
                        if IsDisabledControlPressed(0, key[1]) then
                            local target = turning and fit.rotation or fit.position
                            target[key[2]] = target[key[2]] + key[3] * (turning and 5.0 or 0.005)
                            attach(prop, ped, who)
                            hold = GetGameTimer() + 90
                        end
                    end
                end
                if IsDisabledControlJustPressed(0, 191) then
                    SetResourceKvp(key(who), json.encode(fit))
                    local p, r = fit.position, fit.rotation
                    print(('[corkybox] casque %s : position %.3f %.3f %.3f  rotation %.1f %.1f %.1f'):format(
                        who == 'male' and 'homme' or 'femme', p.x, p.y, p.z, r.x, r.y, r.z))
                    Corky.ShowNotification('Position enregistrée. Les valeurs sont dans la console F8.')
                    tuning = false
                elseif IsDisabledControlJustPressed(0, 177) then
                    config()[who] = before
                    attach(prop, ped, who)
                    tuning = false
                end
                Wait(0)
            end
            tuning = false
            clearPreview()
            if not wanted then delete() end
        end)
    end, false)
end
