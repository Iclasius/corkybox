-- Application des migrations versionnées.
Corky.Database = {}

local function readApplied()
    local rows = MySQL.query.await('SELECT version FROM cb_schema_migrations ORDER BY version')
    local versions = {}
    for _, row in ipairs(rows or {}) do versions[#versions + 1] = row.version end
    return versions
end

local function migrate()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS cb_schema_migrations (
            version INT UNSIGNED NOT NULL,
            name VARCHAR(60) NOT NULL,
            applied_at DATETIME NOT NULL,
            PRIMARY KEY (version)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])

    local pending, reason = Corky.Migrations.pending(Corky.Migrations.list, readApplied())
    if not pending then error(reason, 0) end

    for _, migration in ipairs(pending) do
        local sql = LoadResourceFile(GetCurrentResourceName(), migration.file)
        if not sql then error('fichier manquant : ' .. migration.file, 0) end
        for _, statement in ipairs(Corky.Migrations.split(sql)) do
            MySQL.query.await(statement)
        end
        MySQL.insert.await(
            'INSERT INTO cb_schema_migrations (version, name, applied_at) VALUES (?, ?, UTC_TIMESTAMP())',
            { migration.version, migration.name })
        print(('[corkybox] migration %d (%s) appliquée'):format(migration.version, migration.name))
    end
end

-- Renvoie true, ou false et le motif. Aucune écriture n'est faite ensuite en cas d'échec.
function Corky.Database.migrate()
    local ok, problem = pcall(migrate)
    if not ok then return false, tostring(problem) end
    return true
end
