-- PNJ et repères. Les PNJ sont locaux et n'existent que près du joueur.
Corky.Peds = {}

local locations = {}
local peds = {}   -- id -> entité
local blips = {}  -- id -> repère
local broken = {} -- modèles introuvables déjà signalés
local interaction

local function addBlip(location)
    local blip = AddBlipForCoord(location.x, location.y, location.z)
    SetBlipSprite(blip, location.blipSprite)
    SetBlipColour(blip, location.blipColor)
    SetBlipScale(blip, 0.8)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(location.name)
    EndTextCommandSetBlipName(blip)
    blips[location.id] = blip
end

local function despawn(id)
    local entry = peds[id]
    if not entry then return end
    interaction.detach(entry.ped, entry.location)
    DeletePed(entry.ped)
    peds[id] = nil
end

local function loadModel(name)
    local hash = joaat(name)
    if not IsModelInCdimage(hash) or not IsModelAPed(hash) then return nil end
    RequestModel(hash)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > deadline then return nil end
        Wait(50)
    end
    return hash
end

local function spawn(location)
    local hash = loadModel(location.model)
    if not hash then
        if not broken[location.model] then
            broken[location.model] = true
            Corky.ShowNotification(Corky.L('bad_model', location.model))
        end
        return
    end
    -- La liste a pu changer pendant le chargement du modèle.
    if locations[location.id] ~= location or peds[location.id] then
        return SetModelAsNoLongerNeeded(hash)
    end
    local ped = CreatePed(4, hash, location.x, location.y, location.z - 1.0, location.heading, false, false)
    SetModelAsNoLongerNeeded(hash)
    -- Sans cela le jeu tire une tenue au hasard à chaque apparition du PNJ.
    SetPedDefaultComponentVariation(ped)
    ClearAllPedProps(ped)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, location.scenario, 0, true)

    peds[location.id] = { ped = ped, location = location }
    local label = Corky.L(location.kind == 'shop' and 'interact_shop' or 'interact_studio')
    interaction.attach(ped, location, label, function()
        TriggerServerEvent('corkybox:location:interact', location.id)
    end)
end

function Corky.Peds.clear()
    for id in pairs(peds) do despawn(id) end
    for id, blip in pairs(blips) do
        RemoveBlip(blip)
        blips[id] = nil
    end
    locations = {}
end

function Corky.Peds.set(list, interactionName)
    Corky.Peds.clear()
    interaction = Corky.Interactions[interactionName] or interaction
    for _, location in ipairs(list) do
        locations[location.id] = location
        if location.blip then addBlip(location) end
    end
end

CreateThread(function()
    while true do
        if interaction and next(locations) then
            local position = GetEntityCoords(PlayerPedId())
            local range = Corky.Config.Locations.spawnDistance
            for id, location in pairs(locations) do
                local distance = #(position - vector3(location.x, location.y, location.z))
                if distance <= range and not peds[id] then
                    spawn(location)
                elseif distance > range + 10.0 then
                    despawn(id)
                end
            end
            Wait(1000)
        else
            Wait(2000)
        end
    end
end)
