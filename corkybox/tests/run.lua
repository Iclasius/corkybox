-- Tests hors FiveM. Depuis le dossier corkybox : lua tests/run.lua
local passed, failed = 0, 0

local function test(name, fn)
    local ok, problem = pcall(fn)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print('ÉCHEC  ' .. name .. ' : ' .. tostring(problem))
    end
end

local function eq(actual, expected, label)
    if actual ~= expected then
        error(('%s attendu %s, obtenu %s'):format(label or 'valeur', tostring(expected), tostring(actual)), 2)
    end
end

local env = dofile('tests/fivem_stub.lua')(test, eq)

dofile('tests/unit_rules.lua')(test, eq)
dofile('tests/server_flows.lua')(test, eq, env)
dofile('tests/unit_catalogue.lua')(test, eq, env)
dofile('tests/unit_devices.lua')(test, eq, env)
dofile('tests/unit_economy.lua')(test, eq, env)
dofile('tests/unit_moderation.lua')(test, eq, env)
dofile('tests/unit_social.lua')(test, eq, env)

print(('%d réussis, %d en échec'):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
