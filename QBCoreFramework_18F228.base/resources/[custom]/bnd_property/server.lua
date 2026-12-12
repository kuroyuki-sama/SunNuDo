local QBCore = exports['qb-core']:GetCoreObject({ 'Functions' })

local Inside = {}
local Cache = {}
local Ready = false
local DbReady = false

local function isAdmin(src)
    return src and (QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') or IsPlayerAceAllowed(src, 'command'))
end

local function getPlayer(src)
    return exports['qb-core']:GetPlayer(src)
end

local function getProperty(propertyId)
    return Config.Properties[propertyId]
end

local function decodeTable(raw, fallback)
    local ok, value = pcall(json.decode, raw or '')
    if ok and type(value) == 'table' then return value end
    return fallback or {}
end

local function displayName(P)
    local ci = P and P.PlayerData and P.PlayerData.charinfo or {}
    local first = tostring(ci.firstname or '')
    local last = tostring(ci.lastname or '')
    local name = (last .. first)
    if name == '' then name = GetPlayerName(P.PlayerData.source or 0) or '시민' end
    return name
end

local function citizenOnlineName(cid)
    for src, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if P.PlayerData.citizenid == cid then
            return displayName(P), src
        end
    end
    local raw = MySQL.scalar.await("SELECT JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.firstname')) FROM players WHERE citizenid = ? AND JSON_VALID(charinfo) LIMIT 1", { cid })
    local last = MySQL.scalar.await("SELECT JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.lastname')) FROM players WHERE citizenid = ? AND JSON_VALID(charinfo) LIMIT 1", { cid })
    if raw or last then return tostring(last or '') .. tostring(raw or ''), nil end
    return tostring(cid), nil
end

local function loadOwner(propertyId)
    if not DbReady then return nil end
    local ok, row = pcall(function()
        return MySQL.single.await('SELECT * FROM bnd_property_ownership WHERE property_id = ?', { propertyId })
    end)
    if not ok or not row then return nil end
    local keyholders = decodeTable(row.keyholders, {})
    local allowed = decodeTable(row.allowed, {})
    if #allowed == 0 and #keyholders > 0 then
        allowed = keyholders
    end
    row.keyholders = keyholders
    row.allowed = allowed
    row.furniture = decodeTable(row.furniture, {})
    row.locked = tonumber(row.locked or (Config.DefaultLocked and 1 or 0)) == 1
    return row
end

local function refreshCache()
    Cache = {}
    for id, property in pairs(Config.Properties) do
        if property.enabled then
            Cache[id] = loadOwner(id)
        end
    end
end

local function hasAccess(row, citizenid)
    if not row or not citizenid then return false end
    if row.citizenid == citizenid then return true end
    for _, cid in ipairs(row.allowed or {}) do
        if type(cid) == 'table' then cid = cid.citizenid end
        if tostring(cid) == tostring(citizenid) then return true end
    end
    return false
end

local function isOwner(row, citizenid)
    return row and citizenid and row.citizenid == citizenid
end

local function allowedNames(row)
    local out = {}
    for _, entry in ipairs(row and row.allowed or {}) do
        local cid = type(entry) == 'table' and entry.citizenid or entry
        local name = type(entry) == 'table' and entry.name or nil
        if cid then
            if not name or name == '' then name = citizenOnlineName(cid) end
            out[#out + 1] = { citizenid = tostring(cid), name = tostring(name or cid) }
        end
    end
    return out
end

local function getMoneyBalances(P)
    local cash, bank = 0, 0
    if not P then return cash, bank end
    local okCash, cashValue = pcall(function() return P.Functions.GetMoney('cash') end)
    local okBank, bankValue = pcall(function() return P.Functions.GetMoney('bank') end)
    cash = okCash and tonumber(cashValue) or tonumber(P.PlayerData.money and P.PlayerData.money.cash) or 0
    bank = okBank and tonumber(bankValue) or tonumber(P.PlayerData.money and P.PlayerData.money.bank) or 0
    return cash or 0, bank or 0
end

local function moneyStateFor(src)
    local P = getPlayer(src)
    local cash, bank = getMoneyBalances(P)
    return { cash = cash, bank = bank, paymentType = Config.MoneyType, payment = Config.MoneyType == 'cash' and cash or bank }
end

local function propertyStateFor(src, propertyId)
    local P = getPlayer(src)
    local property = getProperty(propertyId)
    if not P or not property then return nil end
    local row = Cache[propertyId]
    local cid = P.PlayerData.citizenid
    return {
        id = propertyId,
        label = property.label,
        district = property.district,
        price = tonumber(property.price) or 0,
        tier = property.tier,
        photos = property.photos or {},
        owned = row ~= nil,
        ownedByMe = isOwner(row, cid),
        locked = row and row.locked or false,
        private = true,
        accessible = row and (isOwner(row, cid) or (not row.locked and hasAccess(row, cid))) or false,
        allowedCount = row and #allowedNames(row) or 0,
        hasAccess = hasAccess(row, cid),
        entrance = { x = property.entrance.x, y = property.entrance.y, z = property.entrance.z },
    }
end

local function allProperties(src)
    local out = {}
    for id, property in pairs(Config.Properties) do
        if property.enabled then out[id] = propertyStateFor(src, id) end
    end
    return out
end

local function nearEntrance(src, property)
    if not property then return false end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local pos = GetEntityCoords(ped)
    local dx = pos.x - property.entrance.x
    local dy = pos.y - property.entrance.y
    local dz = pos.z - property.entrance.z
    return math.sqrt(dx * dx + dy * dy + dz * dz) <= Config.EnterDistance + 1.0
end

local function bucketFor(property)
    return Config.BucketBase + (tonumber(property.slot) or 0)
end

local function ejectPlayer(src, propertyId, reason)
    if Inside[src] ~= propertyId then return end
    Inside[src] = nil
    QBCore.Functions.SetPlayerBucket(src, 0)
    TriggerClientEvent('bnd_property:client:eject', src, propertyId, reason or '사유지예요.')
end

local function ejectProperty(propertyId)
    for src, pid in pairs(Inside) do
        if pid == propertyId then ejectPlayer(src, propertyId, '이 집의 소유권/출입 권한이 변경되어 밖으로 나왔어요.') end
    end
end

local function buyProperty(src, propertyId)
    local P = getPlayer(src)
    if not DbReady then
        local ok = pcall(function()
            MySQL.query.await([[
                CREATE TABLE IF NOT EXISTS bnd_property_ownership (
                    property_id varchar(64) NOT NULL,
                    citizenid varchar(64) NOT NULL,
                    keyholders longtext NOT NULL,
                    furniture longtext NOT NULL,
                    locked tinyint(1) NOT NULL DEFAULT 1,
                    allowed longtext NOT NULL,
                    purchased_at timestamp NOT NULL DEFAULT current_timestamp(),
                    PRIMARY KEY (property_id),
                    UNIQUE KEY uq_bnd_property_citizen (citizenid)
                ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
            ]])
            pcall(function() MySQL.query.await("ALTER TABLE bnd_property_ownership ADD COLUMN locked TINYINT(1) NOT NULL DEFAULT 1") end)
            pcall(function() MySQL.query.await("ALTER TABLE bnd_property_ownership ADD COLUMN allowed LONGTEXT NOT NULL DEFAULT '[]'") end)
        end)
        if not ok then return { ok = false, error = '부동산 DB가 아직 준비되지 않았어요.' } end
        DbReady = true
        refreshCache()
    end
    local property = getProperty(propertyId)
    if not P or not property or not property.enabled then return { ok = false, error = '매물을 찾을 수 없어요.' } end

    local cid = P.PlayerData.citizenid
    local existing = MySQL.single.await('SELECT property_id FROM bnd_property_ownership WHERE citizenid = ? LIMIT 1', { cid })
    if existing then return { ok = false, error = '이미 집을 한 채 가지고 있어요.' } end
    if Cache[propertyId] then return { ok = false, error = '이 집은 이미 다른 사람이 소유하고 있어요.' } end

    local price = tonumber(property.price) or 0
    local cash, bank = getMoneyBalances(P)
    local balance = Config.MoneyType == 'cash' and cash or bank
    if balance < price then return { ok = false, error = '돈이 부족합니다.' } end

    local removed = P.Functions.RemoveMoney(Config.MoneyType, price, 'bnd-property-buy')
    if removed ~= true then
        local refreshedCash, refreshedBank = getMoneyBalances(P)
        local refreshed = Config.MoneyType == 'cash' and refreshedCash or refreshedBank
        if refreshed < price then
            return { ok = false, error = '돈이 부족합니다.' }
        end
        return { ok = false, error = '결제 처리에 실패했어요. 다시 시도해 주세요.' }
    end

    local ok = MySQL.insert.await('INSERT INTO bnd_property_ownership (property_id, citizenid, keyholders, furniture, locked, allowed) VALUES (?, ?, ?, ?, ?, ?)', {
        propertyId, cid, '[]', '[]', Config.DefaultLocked and 1 or 0, '[]'
    })
    if not ok then
        P.Functions.AddMoney(Config.MoneyType, price, 'bnd-property-buy-refund')
        return { ok = false, error = '구매 저장에 실패해서 결제가 취소됐어요.' }
    end

    Cache[propertyId] = loadOwner(propertyId)
    TriggerClientEvent('bnd_property:client:refresh', -1)
    TriggerClientEvent('QBCore:Notify', src, ('%s을(를) %s원에 구매했어요.'):format(property.label, price), 'success')
    return { ok = true, message = ('%s을(를) 구매했어요.'):format(property.label) }
end

local function sellProperty(src, propertyId)
    local P = getPlayer(src)
    if not DbReady then return { ok = false, error = '부동산 DB가 아직 준비되지 않았어요.' } end
    local property = getProperty(propertyId)
    local row = Cache[propertyId]
    if not P or not property or not isOwner(row, P.PlayerData.citizenid) then
        return { ok = false, error = '이 집의 소유자가 아니에요.' }
    end

    local refund = math.floor((tonumber(property.price) or 0) * (tonumber(Config.SellRate) or 0.8))
    MySQL.query.await('DELETE FROM bnd_property_ownership WHERE property_id = ?', { propertyId })
    Cache[propertyId] = nil
    ejectProperty(propertyId)
    P.Functions.AddMoney(Config.MoneyType, refund, 'bnd-property-sell')
    TriggerClientEvent('bnd_property:client:refresh', -1)
    return { ok = true, message = ('집을 팔고 %s원을 받았어요.'):format(refund) }
end

local function enterProperty(src, propertyId)
    local P = getPlayer(src)
    local property = getProperty(propertyId)
    if not P or not property or not property.enabled then return { ok = false, error = '집을 찾을 수 없어요.' } end

    local row = Cache[propertyId]
    local cid = P.PlayerData.citizenid
    local owner = isOwner(row, cid)
    local allowed = hasAccess(row, cid)
    if not row then return { ok = false, error = '아직 판매되지 않은 집이에요.' } end
    if not owner and (row.locked or not allowed) then
        return { ok = false, error = '사유지예요. 집주인이 허용한 사람만 들어갈 수 있어요.' }
    end
    Inside[src] = propertyId
    QBCore.Functions.SetPlayerBucket(src, bucketFor(property))
    TriggerClientEvent('bnd_property:client:enter', src, propertyId, row.furniture or {})
    return { ok = true }
end

local function toggleLock(src, propertyId)
    local P = getPlayer(src)
    if not DbReady then return { ok = false, error = '부동산 DB가 아직 준비되지 않았어요.' } end
    local row = Cache[propertyId]
    if not P or not isOwner(row, P.PlayerData.citizenid) then return { ok = false, error = '집주인만 문을 잠그거나 열 수 있어요.' } end
    row.locked = not row.locked
    MySQL.update.await('UPDATE bnd_property_ownership SET locked = ? WHERE property_id = ? AND citizenid = ?', { row.locked and 1 or 0, propertyId, P.PlayerData.citizenid })
    TriggerClientEvent('bnd_property:client:doorState', -1, propertyId, row.locked)
    return { ok = true, locked = row.locked, message = row.locked and '집을 잠갔어요.' or '집 문을 열었어요.' }
end

local function addAccess(src, propertyId, targetSource)
    local P = getPlayer(src)
    if not DbReady then return { ok = false, error = '부동산 DB가 아직 준비되지 않았어요.' } end
    local row = Cache[propertyId]
    if not P or not isOwner(row, P.PlayerData.citizenid) then return { ok = false, error = '집주인만 출입자를 관리할 수 있어요.' } end
    local target = tonumber(targetSource)
    local T = target and getPlayer(target) or nil
    if not T or target == src then return { ok = false, error = '접속 중인 다른 플레이어의 서버 ID를 입력해 주세요.' } end

    row.allowed = row.allowed or {}
    if #row.allowed >= Config.MaxAccess then return { ok = false, error = ('최대 %s명까지 허용할 수 있어요.'):format(Config.MaxAccess) } end
    for _, entry in ipairs(row.allowed) do
        local cid = type(entry) == 'table' and entry.citizenid or entry
        if cid == T.PlayerData.citizenid then return { ok = false, error = '이미 허용된 사람이에요.' } end
    end

    row.allowed[#row.allowed + 1] = { citizenid = T.PlayerData.citizenid, name = displayName(T) }
    MySQL.update.await('UPDATE bnd_property_ownership SET allowed = ? WHERE property_id = ?', { json.encode(row.allowed), propertyId })
    TriggerClientEvent('QBCore:Notify', target, ('%s의 집 출입이 허용됐어요.'):format(Config.Properties[propertyId].label), 'success')
    return { ok = true, list = allowedNames(row), message = ('%s 님을 출입 허용 목록에 추가했어요.'):format(displayName(T)) }
end

local function removeAccess(src, propertyId, citizenid)
    local P = getPlayer(src)
    if not DbReady then return { ok = false, error = '부동산 DB가 아직 준비되지 않았어요.' } end
    local row = Cache[propertyId]
    if not P or not isOwner(row, P.PlayerData.citizenid) then return { ok = false, error = '집주인만 출입자를 관리할 수 있어요.' } end
    local keep = {}
    local removed = false
    for _, entry in ipairs(row.allowed or {}) do
        local cid = type(entry) == 'table' and entry.citizenid or entry
        if tostring(cid) == tostring(citizenid) then
            removed = true
        else
            keep[#keep + 1] = entry
        end
    end
    row.allowed = keep
    if removed then
        MySQL.update.await('UPDATE bnd_property_ownership SET allowed = ? WHERE property_id = ?', { json.encode(keep), propertyId })
    end
    return { ok = true, list = allowedNames(row), message = removed and '출입 허용을 해제했어요.' or '허용 목록에서 찾지 못했어요.' }
end

local function migration()
    local ok, err = pcall(function()
        MySQL.query.await([[
            CREATE TABLE IF NOT EXISTS `bnd_property_ownership` (
                `property_id` varchar(64) NOT NULL,
                `citizenid` varchar(64) NOT NULL,
                `keyholders` longtext NOT NULL,
                `furniture` longtext NOT NULL,
                `locked` tinyint(1) NOT NULL DEFAULT 1,
                `allowed` longtext NOT NULL,
                `purchased_at` timestamp NOT NULL DEFAULT current_timestamp(),
                PRIMARY KEY (`property_id`),
                UNIQUE KEY `uq_bnd_property_citizen` (`citizenid`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
        ]])
    end)
    if not ok then
        print(('[bnd_property] DB 테이블 생성에 실패했어요: %s'):format(tostring(err)))
        return false
    end
    pcall(function() MySQL.query.await("ALTER TABLE bnd_property_ownership ADD COLUMN locked TINYINT(1) NOT NULL DEFAULT 1") end)
    pcall(function() MySQL.query.await("ALTER TABLE bnd_property_ownership ADD COLUMN allowed LONGTEXT NOT NULL DEFAULT '[]'") end)
    return true
end

CreateThread(function()
    for _ = 1, 30 do
        if GetResourceState('oxmysql') == 'started' and MySQL then
            if migration() then
                DbReady = true
                refreshCache()
                break
            end
        end
        Wait(1000)
    end
    Ready = true
    if not DbReady then
        print('[bnd_property] DB가 아직 준비되지 않았지만 매물 목록은 계속 제공해요.')
    end
end)

QBCore.Functions.CreateCallback('bnd_property:server:list', function(src, cb)
    cb(allProperties(src))
end)

QBCore.Functions.CreateCallback('bnd_property:server:buyInfo', function(src, cb, propertyId)
    local P = getPlayer(src)
    local id = tostring(propertyId or '')
    local property = getProperty(id)
    if not P or not property or not property.enabled then
        return cb(nil)
    end
    if not DbReady then
        return cb({ ok = false, error = '부동산 구매 시스템이 아직 준비되지 않았어요.' })
    end
    local existing = MySQL.single.await('SELECT property_id FROM bnd_property_ownership WHERE citizenid = ? LIMIT 1', { P.PlayerData.citizenid })
    cb({
        ok = true,
        id = id,
        label = property.label,
        price = tonumber(property.price) or 0,
        owned = Cache[id] ~= nil,
        alreadyOwn = existing ~= nil,
    })
end)

QBCore.Functions.CreateCallback('bnd_property:server:mdt', function(src, cb, name, data)
    if type(name) ~= 'string' then return cb({ ok = false, error = '잘못된 요청이에요.' }) end
    data = type(data) == 'table' and data or {}

    if name == 'list' then
        return cb({ ok = true, list = allProperties(src), money = moneyStateFor(src) })
    elseif name == 'detail' then
        local id = tostring(data.id or '')
        local state = propertyStateFor(src, id)
        local row = Cache[id]
        if not state then return cb({ ok = false, error = '매물을 찾을 수 없어요.' }) end
        state.photos = Config.Properties[id].photos or {}
        state.allowed = row and isOwner(row, (getPlayer(src).PlayerData.citizenid)) and allowedNames(row) or {}
        return cb({ ok = true, property = state, money = moneyStateFor(src) })
    elseif name == 'my' then
        local P = getPlayer(src)
        if not P then return cb({ ok = false, error = '플레이어 정보를 찾을 수 없어요.' }) end
        local cid = P.PlayerData.citizenid
        for id, row in pairs(Cache) do
            if row and row.citizenid == cid then
                local s = propertyStateFor(src, id)
                s.allowed = allowedNames(row)
                return cb({ ok = true, property = s, money = moneyStateFor(src) })
            end
        end
        return cb({ ok = true, property = nil, money = moneyStateFor(src) })
    elseif name == 'buy' then
        return cb(buyProperty(src, tostring(data.id or '')))
    elseif name == 'sell' then
        return cb(sellProperty(src, tostring(data.id or '')))
    elseif name == 'lock' then
        return cb(toggleLock(src, tostring(data.id or '')))
    elseif name == 'access.add' then
        return cb(addAccess(src, tostring(data.id or ''), data.serverId))
    elseif name == 'access.remove' then
        return cb(removeAccess(src, tostring(data.id or ''), tostring(data.citizenid or '')))
    elseif name == 'enter' then
        return cb(enterProperty(src, tostring(data.id or ''), false))
    end

    return cb({ ok = false, error = '알 수 없는 부동산 요청이에요.' })
end)

RegisterNetEvent('bnd_property:server:buy', function(propertyId)
    local result = buyProperty(source, tostring(propertyId or ''))
    TriggerClientEvent('QBCore:Notify', source, result.message or result.error or '', result.ok and 'success' or 'error')
end)

RegisterNetEvent('bnd_property:server:sell', function(propertyId)
    local result = sellProperty(source, tostring(propertyId or ''))
    TriggerClientEvent('QBCore:Notify', source, result.message or result.error or '', result.ok and 'success' or 'error')
end)

RegisterNetEvent('bnd_property:server:enter', function(propertyId)
    local result = enterProperty(source, tostring(propertyId or ''))
    if not result.ok then TriggerClientEvent('QBCore:Notify', source, result.error or '입장할 수 없어요.', 'error') end
end)

RegisterNetEvent('bnd_property:server:exit', function(propertyId)
    local src = source
    propertyId = tostring(propertyId or '')
    if Inside[src] ~= propertyId then return end
    Inside[src] = nil
    QBCore.Functions.SetPlayerBucket(src, 0)
    TriggerClientEvent('bnd_property:client:exit', src, propertyId)
end)

RegisterNetEvent('bnd_property:server:doorAction', function(propertyId)
    local src = source
    local id = tostring(propertyId or '')
    local P = getPlayer(src)
    local property = getProperty(id)
    local row = Cache[id]
    if not P or not property or not row then return end
    if not nearEntrance(src, property) then return end

    if row.citizenid == P.PlayerData.citizenid then
        local result = toggleLock(src, id)
        TriggerClientEvent('QBCore:Notify', src, result.message or result.error or '', result.ok and 'success' or 'error')
        return
    end

    local cid = P.PlayerData.citizenid
    if not row.locked and hasAccess(row, cid) then
        local result = enterProperty(src, id, false)
        if not result.ok then TriggerClientEvent('QBCore:Notify', src, result.error or '입장할 수 없어요.', 'error') end
    else
        TriggerClientEvent('QBCore:Notify', src, '사유지예요. 집주인이 허용한 사람만 들어갈 수 있어요.', 'error')
    end
end)

RegisterNetEvent('bnd_property:server:ring', function(propertyId)
    local src = source
    local id = tostring(propertyId or '')
    local row = Cache[id]
    if not row then return TriggerClientEvent('QBCore:Notify', src, '이 집은 아직 주인이 없어요.', 'primary') end
    for _, playerId in ipairs(GetPlayers()) do
        local P = getPlayer(tonumber(playerId))
        if P and P.PlayerData.citizenid == row.citizenid then
            TriggerClientEvent('QBCore:Notify', tonumber(playerId), '현관 벨이 울렸어요.', 'primary', 5000)
            return TriggerClientEvent('QBCore:Notify', src, '집주인에게 초인종을 알렸어요.', 'success')
        end
    end
    TriggerClientEvent('QBCore:Notify', src, '집주인이 접속 중이 아니에요.', 'primary')
end)

local function ownerInside(src, propertyId)
    local P = getPlayer(src)
    local row = Cache[propertyId]
    return P and row and row.citizenid == P.PlayerData.citizenid and Inside[src] == propertyId
end

RegisterNetEvent('bnd_property:server:saveFurniture', function(propertyId, furniture)
    local src = source
    if not DbReady then return end
    propertyId = tostring(propertyId or '')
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
    if Cache[propertyId] then Cache[propertyId].furniture = safe end
    TriggerClientEvent('QBCore:Notify', src, '가구 배치를 저장했어요.', 'success')
end)

RegisterNetEvent('bnd_property:server:setPoint', function(propertyId, kind, coords)
    local src = source
    if not isAdmin(src) then return end
    local property = getProperty(tostring(propertyId or ''))
    if not property or (kind ~= 'entrance' and kind ~= 'garage') or type(coords) ~= 'table' then return end
    local value = { x = tonumber(coords.x) or 0.0, y = tonumber(coords.y) or 0.0, z = tonumber(coords.z) or 0.0, w = tonumber(coords.w) or 0.0 }
    local path = ('Properties.%s.%s'):format(propertyId, kind)
    local ok, err = pcall(function() exports.bnd_dev:CfgSetValue('bnd_property', path, value) end)
    TriggerClientEvent('QBCore:Notify', src, ok and ('%s 좌표를 저장했어요.'):format(kind == 'entrance' and '현관' or '차고') or ('설정 저장에 실패했어요: %s'):format(tostring(err)), ok and 'success' or 'error')
end)

RegisterNetEvent('bnd_property:server:setEnabled', function(propertyId, enabled)
    local src = source
    local id = tostring(propertyId or '')
    if not isAdmin(src) or not Config.Properties[id] then return end
    local ok = pcall(function() exports.bnd_dev:CfgSetValue('bnd_property', ('Properties.%s.enabled'):format(id), enabled == true) end)
    if ok then
        if enabled then Cache[id] = loadOwner(id) else Cache[id] = nil; ejectProperty(id) end
        TriggerClientEvent('bnd_property:client:refresh', -1)
        TriggerClientEvent('QBCore:Notify', src, enabled and '매물을 켰어요.' or '매물을 껐어요.', 'success')
    else
        TriggerClientEvent('QBCore:Notify', src, '설정 저장에 실패했어요.', 'error')
    end
end)

RegisterCommand(Config.PhotoCommand, function(src, args)
    if src == 0 or not isAdmin(src) then return end
    local id = tostring(args[1] or '')
    local slot = tonumber(args[2] or '')
    if not Config.Properties[id] or not slot or slot < 1 or slot > Config.PhotoSlots then
        return TriggerClientEvent('QBCore:Notify', src, ('/%s 집ID 1-%s'):format(Config.PhotoCommand, Config.PhotoSlots), 'primary')
    end
    local P = getPlayer(src)
    if not P then return end
    local url = MySQL.scalar.await('SELECT url FROM bnd_phone_gallery WHERE citizenid = ? ORDER BY created DESC LIMIT 1', { P.PlayerData.citizenid })
    if not url or url == '' then return TriggerClientEvent('QBCore:Notify', src, '휴대폰 갤러리에 업로드된 사진이 없어요.', 'error') end
    Config.Properties[id].photos = Config.Properties[id].photos or {}
    Config.Properties[id].photos[slot] = url
    local ok = pcall(function() exports.bnd_dev:CfgSetValue('bnd_property', ('Properties.%s.photos'):format(id), Config.Properties[id].photos) end)
    TriggerClientEvent('QBCore:Notify', src, ok and ('%s번 미리보기 사진을 등록했어요.'):format(slot) or '사진 설정 저장에 실패했어요.', ok and 'success' or 'error')
end, false)

RegisterCommand('propertyphoto_clear', function(src, args)
    if src == 0 or not isAdmin(src) then return end
    local id = tostring(args[1] or '')
    local slot = tonumber(args[2] or '')
    if not Config.Properties[id] or not slot or slot < 1 or slot > Config.PhotoSlots then return end
    Config.Properties[id].photos = Config.Properties[id].photos or {}
    Config.Properties[id].photos[slot] = nil
    local ok = pcall(function() exports.bnd_dev:CfgSetValue('bnd_property', ('Properties.%s.photos'):format(id), Config.Properties[id].photos) end)
    TriggerClientEvent('QBCore:Notify', src, ok and '사진을 삭제했어요.' or '사진 삭제 저장에 실패했어요.', ok and 'success' or 'error')
end, false)

CreateThread(function()
    while true do
        Wait(1000)

        for src, propertyId in pairs(Inside) do
            local P = getPlayer(src)
            local row = Cache[propertyId]
            if not P or not row then
                if GetPlayerName(src) then ejectPlayer(src, propertyId, '이 집은 더 이상 이용할 수 없어요.') end
            elseif not hasAccess(row, P.PlayerData.citizenid) then
                ejectPlayer(src, propertyId, '사유지 출입 권한이 없어 밖으로 나왔어요.')
            end
        end

        -- 실제 GTA 건물 문이 열려 있더라도 현관 안쪽 좌표를 통과하면 서버가 사유지 권한을 확인해요.
        -- 아직 미판매인 집도 임의로 걸어 들어가지 못하게 하고, 집주인/허용자만 통과시켜요.
        for id, property in pairs(Config.Properties) do
            if property.enabled and property.intrusion then
                local row = Cache[id]
                local ix, iy, iz = property.intrusion.x, property.intrusion.y, property.intrusion.z
                for _, playerId in ipairs(GetPlayers()) do
                    local src = tonumber(playerId)
                    if src and not Inside[src] then
                        local P = getPlayer(src)
                        if P then
                            local ped = GetPlayerPed(src)
                            if ped and ped ~= 0 then
                                local pos = GetEntityCoords(ped)
                                local dx, dy, dz = pos.x - ix, pos.y - iy, pos.z - iz
                                if (dx * dx + dy * dy + dz * dz) <= (Config.IntrusionDistance * Config.IntrusionDistance) then
                                    if not row or not hasAccess(row, P.PlayerData.citizenid) then
                                        TriggerClientEvent('bnd_property:client:intrusionEject', src, id, '사유지예요. 집주인이 허용한 사람만 들어갈 수 있어요.')
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    Inside[source] = nil
end)
