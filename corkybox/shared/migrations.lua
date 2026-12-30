-- Parties pures du gestionnaire de migrations.
Corky.Migrations = {
    list = {
        { version = 1, name = 'socle', file = 'install/sql/001_socle.sql' },
        { version = 2, name = 'catalogue', file = 'install/sql/002_catalogue.sql' },
        { version = 3, name = 'objets', file = 'install/sql/003_objets.sql' },
        { version = 4, name = 'economie', file = 'install/sql/004_economie.sql' },
        { version = 5, name = 'reglages', file = 'install/sql/005_reglages.sql' },
        { version = 6, name = 'moderation', file = 'install/sql/006_moderation.sql' },
        { version = 7, name = 'social', file = 'install/sql/007_social.sql' },
        { version = 8, name = 'couts', file = 'install/sql/008_couts.sql' },
    },
}

-- Découpe un fichier SQL en instructions. Les commentaires sont des lignes commençant par --.
-- Les migrations ne doivent pas contenir de « ; » à l'intérieur d'une chaîne.
function Corky.Migrations.split(sql)
    local lines = {}
    for line in (sql .. '\n'):gmatch('([^\n]*)\n') do
        if not line:find('^%s*%-%-') then lines[#lines + 1] = line end
    end
    local statements = {}
    for chunk in table.concat(lines, '\n'):gmatch('[^;]+') do
        if chunk:find('%S') then
            statements[#statements + 1] = (chunk:gsub('^%s+', ''):gsub('%s+$', ''))
        end
    end
    return statements
end

-- Migrations à appliquer. Refuse une base plus récente que le code.
function Corky.Migrations.pending(list, applied)
    local done, highest, latest = {}, 0, 0
    for _, version in ipairs(applied) do
        done[version] = true
        if version > highest then highest = version end
    end
    local pending = {}
    for _, migration in ipairs(list) do
        if migration.version > latest then latest = migration.version end
        if not done[migration.version] then pending[#pending + 1] = migration end
    end
    if highest > latest then
        return nil, ('base en version %d, ressource en version %d : restaurez une sauvegarde ou mettez à jour la ressource')
            :format(highest, latest)
    end
    return pending
end
