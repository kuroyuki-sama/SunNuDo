local QBCore = exports['qb-core']:GetCoreObject({ 'Functions' })

local Inside = {}
local Previewing = {}
local Cache = {}

local function isAdmin(src)
    return src and (QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') or IsPlayerAceAllowed(src, 'command'))
end

local function getPlayer(src)
    return exports['qb-core']:GetPlayer(src)
end

local function getProperty(propertyId)
    return Config.Properties[propertyId]
end

local function loadOwner(propertyId)
    local row = MySQL.single.await('SELECT * FROM bnd_property_ownership WHERE property_id = ?', { propertyId })
    if not row then return nil end
    local okKeys, keys = pcall(json.decode, row.keyholders or '[]')
    local okFurniture, furniture = pcall(json.decode, row.furniture or '[]')
    row.keyholders = okKeys and type(keys) == 'table' and keys or {}
    row.furniture = okFurniture and type(furniture) == 'table' and furniture or {}
    return row
end

local function hasKey(row, citizenid)
    if not row then return false end
    if row.citizenid == citizenid then return true end
    for _, cid in ipairs(row.keyholders or {}) do
        if cid == citizenid then return true end
    end
    return false
end

local function refreshCache()
    Cache = {}
    for id, property in pairs(Config.Properties) do
        if property.enabled then
            Cache[id] = loadOwner(id)
        end
    end
end

CreateThread(function()
    Wait(1000)
    refreshCache()
end)

local function publicState(src)
    local P = getPlayer(src)
    if not P then return {} end
    local cid = P.PlayerData.citizenid
    local out = {}
    for id, property in pairs(Config.Properties) do
        if property.enabled then
            local row = Cache[id]
            out[id] = {
                id = id,
                label = property.label,
                district = property.district,
                price = property.price,
                tier = property.tier,
                owned = row ~= nil,
                isOwner = row and row.citizenid == cid or false,
                hasKey = hasKey(row, cid),
            }
        end
    end
    return out
end

QBCore.Functions.CreateCallback('bnd_property:server:list', function(src, cb)
    cb(publicState(src))
end)

QBCore.Functions.CreateCallback('bnd_property:server:buyInfo', function(src, cb, propertyId)
    local property = getProperty(propertyId)
    if not property or not property.enabled then return cb(nil) end
    local P = getPlayer(src)
    if not P then return cb(nil) end
    local own = MySQL.single.await('SELECT property_id FROM bnd_property_ownership WHERE citizenid = ? LIMIT 1', { P.PlayerData.citizenid })
    cb({
        id = propertyId,
        label = property.label,
        district = property.district,
        price = property.price,
        tier = property.tier,
        alreadyOwn = own ~= nil,
        owned = Cache[propertyId] ~= nil,
    })
end)

RegisterNetEvent('bnd_property:server:buy', function(propertyId)
    local src = source
    local P = getPlayer(src)
    local property = getProperty(propertyId)
    if not P or not property or not property.enabled then return end

    local existing = MySQL.single.await('SELECT property_id FROM bnd_property_ownership WHERE citizenid = ? LIMIT 1', { P.PlayerData.citizenid })
    if existing then
        return TriggerClientEvent('QBCore:Notify', src, '이미 집을 한 채 가지고 있어요.', 'error')
    end

    if Cache[propertyId] then
        return TriggerClientEvent('QBCore:Notify', src, '이 집은 이미 다른 사람이 소유하고 있어요.', 'error')
    end

    local price = tonumber(property.price) or 0
    local balance = tonumber(P.PlayerData.money[Config.MoneyType] or 0) or 0
    if balance < price then
        return TriggerClientEvent('QBCore:Notify', src, ('잔액이 부족해요. 필요한 금액은 %s원이에요.'):format(price), 'error')
    end

    P.Functions.RemoveMoney(Config.MoneyType, price, 'bnd-property-buy')
    local ok = MySQL.insert.await('INSERT INTO bnd_property_ownership (property_id, citizenid, keyholders, furniture) VALUES (?, ?, ?, ?)', {
        propertyId,
        P.PlayerData.citizenid,
        '[]',
        '[]',
    })
    if not ok then
        P.Functions.AddMoney(Config.MoneyType, price, 'bnd-property-buy-refund')
        return TriggerClientEvent('QBCore:Notify', src, '구매 저장에 실패해서 결제가 취소됐어요.', 'error')
    end

    Cache[propertyId] = loadOwner(propertyId)
    TriggerClientEvent('bnd_property:client:refresh', -1)
    TriggerClientEvent('QBCore:Notify', src, ('%s을(를) %s원에 구매했어요.'):format(property.label, price), 'success')
end)

RegisterNetEvent('bnd_property:server:sell', function(propertyId)
    local src = source
    local P = getPlayer(src)
    local property = getProperty(propertyId)
    if not P or not property then return end

    local row = Cache[propertyId]
    if not row or row.citizenid ~= P.PlayerData.citizenid then
        return TriggerClientEvent('QBCore:Notify', src, '이 집의 소유자가 아니에요.', 'error')
    end

    local refund = math.floor((tonumber(property.price) or 0) * (tonumber(Config.SellRate) or 0.8))
    MySQL.query.await('DELETE FROM bnd_property_ownership WHERE property_id = ?', { propertyId })
    Cache[propertyId] = nil
    P.Functions.AddMoney(Config.MoneyType, refund, 'bnd-property-sell')
    TriggerClientEvent('bnd_property:client:refresh', -1)
    TriggerClientEvent('QBCore:Notify', src, ('집을 팔고 %s원을 받았어요.'):format(refund), 'success')
end)

RegisterNetEvent('bnd_property:server:enter', function(propertyId)
    local src = source
    local P = getPlayer(src)
    local property = getProperty(propertyId)
    if not P or not property or not property.enabled then return end
    local row = Cache[propertyId]
    if not hasKey(row, P.PlayerData.citizenid) then
        return TriggerClientEvent('QBCore:Notify', src, '이 집에 들어갈 열쇠가 없어요.', 'error')
    end

    Inside[src] = propertyId
    Previewing[src] = nil
    local bucket = Config.BucketBase + (tonumber(property.slot) or 0)
    QBCore.Functions.SetPlayerBucket(src, bucket)
    TriggerClientEvent('bnd_property:client:enter', src, propertyId, row.furniture or {})
end)

RegisterNetEvent('bnd_property:server:preview', function(propertyId)
    local src = source
    local property = getProperty(propertyId)
    if not property or not property.enabled or Cache[propertyId] then return end
    Previewing[src] = true
    Inside[src] = propertyId
    local bucket = Config.BucketBase + (tonumber(property.slot) or 0)
    QBCore.Functions.SetPlayerBucket(src, bucket)
    TriggerClientEvent('bnd_property:client:enter', src, propertyId, {})
end)

RegisterNetEvent('bnd_property:server:exit', function(propertyId)
    local src = source
    if Inside[src] ~= propertyId then return end
    Inside[src] = nil
    Previewing[src] = nil
    QBCore.Functions.SetPlayerBucket(src, 0)
    TriggerClientEvent('bnd_property:client:exit', src, propertyId)
end)

RegisterNetEvent('bnd_property:server:ring', function(propertyId)
    local src = source
    local row = Cache[propertyId]
    if not row then return TriggerClientEvent('QBCore:Notify', src, '이 집은 아직 주인이 없어요.', 'primary') end
    for _, playerId in ipairs(GetPlayers()) do
        local P = getPlayer(tonumber(playerId))
        if P and P.PlayerData.citizenid == row.citizenid then
            TriggerClientEvent('QBCore:Notify', tonumber(playerId), ('현관 벨이 울렸어요. (%s)'):format(getPlayer(src).PlayerData.charinfo.firstname), 'primary', 5000)
            return TriggerClientEvent('QBCore:Notify', src, '집주인에게 초인종을 알렸어요.', 'success')
        end
    end
    TriggerClientEvent('QBCore:Notify', src, '집주인이 접속 중이 아니에요.', 'primary')
end)

local function ownerInside(src, propertyId)
    local P = getPlayer(src)
    local row = Cache[propertyId]
    return P and row and row.citizenid == P.PlayerData.citizenid and Inside[src] == propertyId and not Previewing[src]
end

RegisterNetEvent('bnd_property:server:saveFurniture', function(propertyId, furniture)
    local src = source
    if not ownerInside(src, propertyId) then return end
    if type(furniture) ~= 'table' or #furniture > Config.MaxFurniture then return end

    local safe = {}
    for _, item in ipairs(furniture) do
        if type(item) == 'table' and Config.Furniture[item.key] then
            local x = tonumber(item.x) or 0
            local y = tonumber(item.y) or 0
            local z = tonumber(item.z) or 0
            local h = tonumber(item.h) or 0
            if math.abs(x) <= 35.0 and math.abs(y) <= 35.0 and math.abs(z) <= 20.0 then
                safe[#safe + 1] = { key = item.key, x = x, y = y, z = z, h = h % 360.0 }
            end
        end
    end

    local encoded = json.encode(safe)
    MySQL.update.await('UPDATE bnd_property_ownership SET furniture = ? WHERE property_id = ? AND citizenid = ?', { encoded, propertyId, getPlayer(src).PlayerData.citizenid })
    Cache[propertyId].furniture = safe
    TriggerClientEvent('QBCore:Notify', src, '가구 배치를 저장했어요.', 'success')
end)

RegisterNetEvent('bnd_property:server:keyGive', function(propertyId, targetSource)
    local src = source
    local P = getPlayer(src)
    if not P or not ownerInside(src, propertyId) then return end
    local target = tonumber(targetSource)
    local T = target and getPlayer(target) or nil
    if not T or target == src then return TriggerClientEvent('QBCore:Notify', src, '열쇠를 줄 플레이어가 접속 중이어야 해요.', 'error') end

    local row = Cache[propertyId]
    row.keyholders = row.keyholders or {}
    for _, cid in ipairs(row.keyholders) do if cid == T.PlayerData.citizenid then return TriggerClientEvent('QBCore:Notify', src, '이미 열쇠를 가지고 있어요.', 'primary') end end
    row.keyholders[#row.keyholders + 1] = T.PlayerData.citizenid
    MySQL.update.await('UPDATE bnd_property_ownership SET keyholders = ? WHERE property_id = ?', { json.encode(row.keyholders), propertyId })
    TriggerClientEvent('QBCore:Notify', src, ('%s 님에게 열쇠를 줬어요.'):format(T.PlayerData.charinfo.firstname), 'success')
    TriggerClientEvent('QBCore:Notify', target, ('%s의 집 열쇠를 받았어요.'):format(Config.Properties[propertyId].label), 'success')
end)

RegisterNetEvent('bnd_property:server:keyRemove', function(propertyId, citizenid)
    local src = source
    if not ownerInside(src, propertyId) then return end
    local row = Cache[propertyId]
    local keep = {}
    for _, cid in ipairs(row.keyholders or {}) do if cid ~= tostring(citizenid) then keep[#keep + 1] = cid end end
    row.keyholders = keep
    MySQL.update.await('UPDATE bnd_property_ownership SET keyholders = ? WHERE property_id = ?', { json.encode(keep), propertyId })
    TriggerClientEvent('QBCore:Notify', src, '열쇠를 회수했어요.', 'success')
end)

RegisterNetEvent('bnd_property:server:setPoint', function(propertyId, kind, coords)
    local src = source
    if not isAdmin(src) then return end
    local property = getProperty(propertyId)
    if not property then return end
    if kind ~= 'entrance' and kind ~= 'garage' then return end
    if type(coords) ~= 'table' then return end
    local value = { x = tonumber(coords.x) or 0.0, y = tonumber(coords.y) or 0.0, z = tonumber(coords.z) or 0.0, w = tonumber(coords.w) or 0.0 }
    local path = ('Properties.%s.%s'):format(propertyId, kind)
    local ok, err = pcall(function() exports.bnd_dev:CfgSetValue('bnd_property', path, value) end)
    if not ok then
        return TriggerClientEvent('QBCore:Notify', src, '설정 저장에 실패했어요: ' .. tostring(err), 'error')
    end
    TriggerClientEvent('QBCore:Notify', src, ('%s 좌표를 저장했어요.'):format(kind == 'entrance' and '현관' or '차고'), 'success')
end)

RegisterNetEvent('bnd_property:server:setEnabled', function(propertyId, enabled)
    local src = source
    if not isAdmin(src) then return end
    if not Config.Properties[propertyId] then return end
    local ok = pcall(function() exports.bnd_dev:CfgSetValue('bnd_property', ('Properties.%s.enabled'):format(propertyId), enabled == true) end)
    if ok then
        Cache[propertyId] = enabled and loadOwner(propertyId) or nil
        TriggerClientEvent('bnd_property:client:refresh', -1)
        TriggerClientEvent('QBCore:Notify', src, enabled and '매물을 지도에 켰어요.' or '매물을 껐어요.', 'success')
    else
        TriggerClientEvent('QBCore:Notify', src, '설정 저장에 실패했어요.', 'error')
    end
end)

AddEventHandler('playerDropped', function()
    Inside[source] = nil
    Previewing[source] = nil
end)
