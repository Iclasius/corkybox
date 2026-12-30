-- À coller dans ox_inventory/data/items.lua, à l'intérieur du « return { ... } ».
-- Poids en grammes, modifiables.
-- Copiez aussi les deux images de install/items/images/ dans ox_inventory/web/images/.
['corkybox_cd'] = {
    label = 'CD audio',
    weight = 100,
    stack = false,
    close = true,
    consume = 0,
},
['corkybox_player'] = {
    label = 'Baladeur CD',
    weight = 250,
    stack = false,
    close = true,
    consume = 0,
    client = { export = 'corkybox.usePlayer' }, -- ouvre le baladeur
},
