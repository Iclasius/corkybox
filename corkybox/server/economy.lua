-- Achat et retrait. Le serveur calcule tous les montants.
-- Ordre d'un achat : stock retenu, paiement, remise des objets, puis recettes.
-- En cas d'échec, tout est défait ; ce qui ne peut pas l'être passe « à vérifier » dans le journal.
Corky.Economy = {}

local E = Corky.Economy
local ACCOUNTS = { cash = true, bank = true }
local busy = {}

local function failure(key, ...)
    return false, Corky.L(key, ...)
end

local function locked(key, fn)
    if busy[key] then return failure('too_fast') end
    busy[key] = true
    local ran, ok, result = pcall(fn)
    busy[key] = nil
    if not ran then
        print('[corkybox] erreur dans la boutique : ' .. tostring(ok))
        return failure('server_error')
    end
    return ok, result
end

function E.playerPrice(shopId)
    local config = Corky.Config.Economy
    return config.playerPriceByShop[shopId] or config.playerPrice
end

-- Panier reçu du joueur -> lignes chiffrées par le serveur, ou nil et la raison.
local function quote(shopId, items)
    local config = Corky.Config.Economy
    if type(items) ~= 'table' or #items < 1 or #items > config.maxLines then return nil, 'cart_invalid' end
    local lines, seen, total = {}, {}, 0
    for index = 1, #items do
        local item = items[index]
        if type(item) ~= 'table' then return nil, 'cart_invalid' end
        local albumId = Corky.Validation.integer(item.id, 0, 4294967295)
        local quantity = Corky.Validation.integer(item.quantity, 1, config.maxPerLine)
        if not albumId or not quantity or seen[albumId] then return nil, 'cart_invalid' end
        seen[albumId] = true

        local line = { albumId = albumId, quantity = quantity, serials = {}, creatorId = '', revenue = 0 }
        if albumId == 0 then
            line.title, line.unitPrice = 'Baladeur', E.playerPrice(shopId)
        else
            local offer = Corky.Orders.offer(shopId, albumId)
            if not offer then return nil, 'cart_missing' end
            if offer.stockMode == 'limited' and offer.quantity < quantity then return nil, 'out_of_stock', offer.title end
            line.title, line.creatorId, line.versionId = offer.title, offer.creatorId, offer.versionId
            line.unitPrice = Corky.Album.price(Corky.Config.Price, offer.type, offer.trackCount)
            local gross = line.unitPrice * quantity
            line.revenue = gross - gross * config.commissionPercent // 100
        end
        total = total + line.unitPrice * quantity
        lines[#lines + 1] = line
    end
    return lines, total
end

local function release(shopId, lines, count)
    for index = 1, count do
        local line = lines[index]
        if line.albumId ~= 0 then Corky.Orders.release(shopId, line.albumId, line.quantity) end
    end
end

-- Remet un objet ; renvoie false sans rien laisser derrière lui.
local function deliverOne(source, line, delivered)
    local name, serial, metadata
    if line.albumId == 0 then
        name, serial = Corky.Config.Items.player, Corky.Devices.newSerial('CBP')
        metadata = { serial = serial, description = 'Aucun CD  \nSérie ' .. serial }
        Corky.Instances.registerPlayer(serial)
    else
        name, serial = Corky.Config.Items.cd, Corky.Devices.newSerial('CBCD')
        metadata = Corky.Devices.cdMetadata(serial, line.versionId, Corky.Instances.version(line.versionId))
        Corky.Orders.createCopy(serial, line.albumId, line.versionId)
    end
    if not Corky.Inventory.add(source, name, metadata) then
        if line.albumId ~= 0 then Corky.Instances.delete(serial) end
        return false
    end
    line.serials[#line.serials + 1] = serial
    delivered[#delivered + 1] = { name = name, serial = serial, cd = line.albumId ~= 0 }
    return true
end

-- Reprend les objets déjà remis. Renvoie false si l'un d'eux est introuvable.
local function takeBack(source, delivered)
    local complete = true
    for _, object in ipairs(delivered) do
        local removed = false
        for _, entry in ipairs(Corky.Inventory.list(source, object.name)) do
            if entry.metadata.serial == object.serial then
                removed = Corky.Inventory.remove(source, object.name, entry.slot)
                break
            end
        end
        if removed and object.cd then Corky.Instances.delete(object.serial) end
        complete = complete and removed
    end
    return complete
end

-- ctx : { source, location, characterId } ; data : { requestId, account, total, items }.
function E.buy(ctx, data)
    if not Corky.Devices.supported() then return failure('items_unsupported') end
    local source, shopId = ctx.source, ctx.location.id
    local requestId = type(data.requestId) == 'string' and data.requestId:match('^[%w%-]+$')
    if not requestId or #requestId < 8 or #requestId > 40 then return failure('cart_invalid') end
    if not ACCOUNTS[data.account] then return failure('cart_invalid') end

    return locked('buy:' .. ctx.characterId, function()
        if Corky.Orders.seen(ctx.characterId, requestId) then return failure('order_replayed') end
        local lines, total, title = quote(shopId, data.items)
        if not lines then return failure(total, title) end
        -- Le prix affiché au joueur doit être celui du moment, sinon il confirme à nouveau.
        if data.total ~= total then return failure('price_changed', total) end

        local balance = Corky.Framework.balance(source, data.account)
        if not balance or balance < total then return failure('not_enough_money') end
        local cds, devices = 0, 0
        for _, line in ipairs(lines) do
            if line.albumId == 0 then devices = devices + line.quantity else cds = cds + line.quantity end
        end
        if (cds > 0 and not Corky.Inventory.canCarry(source, Corky.Config.Items.cd, nil, cds))
            or (devices > 0 and not Corky.Inventory.canCarry(source, Corky.Config.Items.player, nil, devices)) then
            return failure('inventory_full')
        end

        for index, line in ipairs(lines) do
            if line.albumId ~= 0 and not Corky.Orders.reserve(shopId, line.albumId, line.quantity) then
                release(shopId, lines, index - 1)
                return failure('out_of_stock', line.title)
            end
        end
        local orderId = Corky.Orders.create({
            requestId = requestId, buyerId = ctx.characterId, shopId = shopId, account = data.account, total = total,
        })
        if not orderId then
            release(shopId, lines, #lines)
            return failure('order_replayed')
        end

        local paid, delivered = false, {}
        local ran, complete = pcall(function()
            for _, line in ipairs(lines) do Corky.Orders.addLine(orderId, line) end
            if total > 0 then
                if not Corky.Framework.removeMoney(source, data.account, total, 'corkybox') then return false end
                paid = true
            end
            for _, line in ipairs(lines) do
                for _ = 1, line.quantity do
                    if not deliverOne(source, line, delivered) then return false end
                end
            end
            return Corky.Orders.settle(orderId, shopId, lines)
        end)

        if not ran or not complete then
            if not ran then print('[corkybox] achat interrompu : ' .. tostring(complete)) end
            local clean = takeBack(source, delivered)
            -- Rembourser seulement si tous les objets ont été repris.
            if clean and paid then clean = Corky.Framework.addMoney(source, data.account, total, 'corkybox') end
            release(shopId, lines, #lines)
            Corky.Orders.setState(orderId, clean and (paid and 'refunded' or 'cancelled') or 'review')
            Corky.Audit.record(source, clean and 'order.cancel' or 'order.review', 'order:' .. orderId,
                { total = total })
            return failure(clean and 'order_failed' or 'order_review', orderId)
        end

        Corky.Audit.record(source, 'order.paid', 'order:' .. orderId, { total = total, shop = shopId })
        return true, { message = Corky.L('order_done', total), total = total }
    end)
end

-- Retrait des recettes, seulement chez le disquaire qui a vendu. amount absent = tout.
function E.withdraw(ctx, data)
    local source, shopId = ctx.source, ctx.location.id
    if not ACCOUNTS[data.account] then return failure('cart_invalid') end
    return locked('cash:' .. ctx.characterId, function()
        local balance = Corky.Orders.balance(ctx.characterId, shopId)
        if not balance or balance.available <= 0 then return failure('nothing_here') end
        if balance.frozen == true or balance.frozen == 1 then return failure('balance_frozen') end
        local amount = balance.available
        if data.amount ~= nil then
            amount = Corky.Validation.integer(data.amount, 1, balance.available)
            if not amount then return failure('amount_invalid') end
        end
        local id = Corky.Orders.createWithdrawal(ctx.characterId, shopId, data.account, amount)
        if not id or not Corky.Orders.take(ctx.characterId, shopId, amount) then
            if id then Corky.Orders.setWithdrawal(id, 'cancelled') end
            return failure('nothing_here')
        end
        if not Corky.Framework.addMoney(source, data.account, amount, 'corkybox') then
            Corky.Orders.giveBack(ctx.characterId, shopId, amount)
            Corky.Orders.setWithdrawal(id, 'cancelled')
            return failure('server_error')
        end
        Corky.Orders.setWithdrawal(id, 'paid')
        Corky.Audit.record(source, 'revenue.withdraw', 'shop:' .. shopId, { amount = amount })
        return true, { message = Corky.L('withdrawn', amount) }
    end)
end

-- Frais payés en banque avant une publication ou un réapprovisionnement. Montant nul : rien à faire.
function E.charge(source, amount)
    if amount <= 0 then return true end
    return Corky.Framework.removeMoney(source, 'bank', amount, 'corkybox')
end

function E.refund(source, amount)
    if amount > 0 then Corky.Framework.addMoney(source, 'bank', amount, 'corkybox') end
end
