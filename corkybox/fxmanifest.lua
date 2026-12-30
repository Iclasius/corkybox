fx_version 'cerulean'
game 'gta5'

name 'corkybox'
description 'Création, vente et écoute de CD physiques en RP'
version '0.8.19'
license 'MIT'

dependencies {
    '/onesync',
    'oxmysql',
}

shared_scripts {
    'shared/namespace.lua',
    'locales/fr.lua',
    'config/general.lua',
    'config/locations.lua',
    'config/catalogue.lua',
    'config/economy.lua',
    'config/moderation.lua',
    'config/headphones.lua',
    'config/gestures.lua',
    'shared/validation.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'config/permissions.lua',
    'config/server.lua',
    'config/sources.lua',
    'config/creation.lua',
    'shared/config_check.lua',
    'shared/detection.lua',
    'shared/permissions.lua',
    'shared/ratelimit.lua',
    'shared/migrations.lua',
    'shared/redact.lua',
    'shared/sources.lua',
    'shared/album.lua',
    'bridge/frameworks/esx.lua',
    'bridge/frameworks/qbcore.lua',
    'bridge/frameworks/qbox.lua',
    'bridge/inventories/ox_inventory.lua',
    'bridge/inventories/qb_inventory.lua',
    'server/database.lua',
    'server/audit.lua',
    'server/access.lua',
    'server/locations.lua',
    'server/admin.lua',
    'server/albums.lua',
    'server/catalogue.lua',
    'server/demo.lua',
    'server/reachability.lua',
    'server/instances.lua',
    'server/orders.lua',
    'server/economy.lua',
    'server/prices.lua',
    'server/moderation_db.lua',
    'server/moderation.lua',
    'server/devices.lua',
    'server/api.lua',
    'server/social_db.lua',
    'server/social.lua',
    'server/diagnostics.lua',
    'server/main.lua',
}

client_scripts {
    'bridge/interactions/ox_target.lua',
    'bridge/interactions/qb_target.lua',
    'bridge/interactions/keyboard.lua',
    'client/notify.lua',
    'client/peds.lua',
    'client/admin.lua',
    'client/shop.lua',
    'client/headphones.lua',
    'client/gestures.lua',
    'client/device.lua',
    'client/main.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/style.css',
    'web/app.js',
    'web/blipcolors.js',
    'web/icons.js',
    'web/pedlist.js',
    'web/shop.css',
    'web/skin.css',
    'web/audio.js',
    'web/shop.js',
    'web/social.js',
    'web/editor.js',
    'web/cart.js',
    'web/staff.js',
    'web/staff.css',
    'web/device.js',
    'web/device.css',
    'web/cd.svg',
    'web/covers/*.svg',
    'web/audio/*.ogg',
    'web/audio/*.wav',
    'web/audio/*.mp3',
}
