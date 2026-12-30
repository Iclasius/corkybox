-- Interaction au clavier (touche contextuelle, E par défaut). Aucune boucle quand aucun PNJ n'est proche.
local entries = {}
local running = false

local function help(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, false, -1)
end

local function loop()
    running = true
    CreateThread(function()
        while next(entries) do
            local position = GetEntityCoords(PlayerPedId())
            local closest, best
            for ped, entry in pairs(entries) do
                local distance = #(position - GetEntityCoords(ped))
                if not best or distance < best then closest, best = entry, distance end
            end
            if best and best <= Corky.Config.Locations.interactDistance and not IsNuiFocused() then
                help(Corky.L('interact_key', closest.label))
                if IsControlJustPressed(0, 38) then closest.onSelect() end
                Wait(0)
            elseif best and best <= 10.0 then
                Wait(200)
            else
                Wait(1000)
            end
        end
        running = false
    end)
end

Corky.Interactions.keyboard = {
    attach = function(ped, _, label, onSelect)
        entries[ped] = { label = label, onSelect = onSelect }
        if not running then loop() end
    end,
    detach = function(ped)
        entries[ped] = nil
    end,
}
