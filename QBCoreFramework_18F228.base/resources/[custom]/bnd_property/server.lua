local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' })   -- Commands 없으면 QBCore.Commands.Add 에서 멈춰서 그 뒤가 전부 안 돼요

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
    row.keyholders = keyholders
    row.furniture = decodeTable(row.furniture, {})
    row.allowed = decodeTable(row.allowed, {})   -- { [citizenid] = '이름' }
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

local function isOwner(row, citizenid)
    return row and citizenid and row.citizenid == citizenid
end

--------------------------------------------------------------------------------
-- 진짜 문 (qb-doorlock): 열쇠 = 집주인 + 허용 목록, 안 팔린 집은 잠김
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- 없앤 매물(설정에서 빠진 집) 환불: 접속해 있으면 바로, 아니면 다음 접속 때
--------------------------------------------------------------------------------
function refundRemoved(src)
    if not DbReady or not src then return end
    local P = exports['qb-core']:GetPlayer(src)
    if not P then return end
    local cid = P.PlayerData.citizenid
    local rows = MySQL.query.await('SELECT property_id FROM bnd_property_ownership WHERE citizenid = ?', { cid }) or {}
    for _, r in ipairs(rows) do
        local id = r.property_id
        if not Config.Properties[id] then
            local amount = tonumber((Config.RemovedRefund or {})[id]) or tonumber(Config.RemovedRefundDefault) or 0
            local del = MySQL.query.await('DELETE FROM bnd_property_ownership WHERE property_id = ? AND citizenid = ?', { id, cid })
            local n = type(del) == 'table' and (del.affectedRows or 0) or (tonumber(del) or 0)
            if n > 0 then
                if amount > 0 then P.Functions.AddMoney(Config.MoneyType, amount, 'bnd-property-removed-refund') end
                print(('[bnd_property] 없앤 매물 %s 환불: %s (%s) %d원'):format(id, cid, GetPlayerName(src) or '?', amount))
                TriggerClientEvent('QBCore:Notify', src, ('갖고 있던 집(%s)이 없어져서 %d원을 은행으로 돌려드렸어요. 새 집을 살 수 있어요.'):format(id, amount), 'success', 10000)
            end
        end
    end
end

RegisterNetEvent('QBCore:Server:OnPlayerLoaded', function() local src = source SetTimeout(5000, function() refundRemoved(src) end) end)
AddEventHandler('QBCore:Server:PlayerLoaded', function(P)
    local src = P and P.PlayerData and P.PlayerData.source
    if src then SetTimeout(5000, function() refundRemoved(src) end) end
end)

local function doorlockOn() return GetResourceState('qb-doorlock') == 'started' end

local function doorsLocked(property, row)
    if property and property.doors and doorlockOn() then
        for _, d in ipairs(property.doors) do
            local ok, exists = pcall(function() return exports['qb-doorlock']:DoorExists(d) end)
            if ok and exists then
                local ok2, l = pcall(function() return exports['qb-doorlock']:IsDoorLocked(d) end)
                if ok2 then return l == true end
            end
        end
    end
    return row and row.locked or false
end

local function syncPropertyDoors(propertyId)
    local property = Config.Properties[propertyId]
    if not property or not property.doors or not doorlockOn() then return end
    local row = Cache[propertyId]
    local cids = {}
    if row and row.citizenid then
        cids[row.citizenid] = true
        for cid in pairs(row.allowed or {}) do cids[cid] = true end
    end
    for _, d in ipairs(property.doors) do
        pcall(function()
            if exports['qb-doorlock']:DoorExists(d) then
                exports['qb-doorlock']:SetDoorAuth(d, cids)
                if not row then exports['qb-doorlock']:SetDoorLocked(d, true) end
            end
        end)
    end
end

local function syncAllDoors()
    for id, property in pairs(Config.Properties) do
        if property.doors then syncPropertyDoors(id) end
    end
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
        isOwner = isOwner(row, cid) and true or false,   -- 입구 글자 · [X] 잠그기 · 블립 '내 집' 은 이 이름을 봐요
        locked = row and doorsLocked(property, row) or false,
        accessible = row and (isOwner(row, cid) or not doorsLocked(property, row)) or false,
        walkin = property.walkin == true,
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
    syncPropertyDoors(propertyId)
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
    syncPropertyDoors(propertyId)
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
    if property.walkin and not isAdmin(src) then return { ok = false, error = '현관문으로 들어가요.' } end
    if not row and not isAdmin(src) then return { ok = false, error = '아직 판매되지 않은 집이에요.' } end
    row = row or { locked = false, allowed = {}, furniture = {} }   -- 관리자 세팅용 (안 팔린 집)
    local realDoor = property.doors ~= nil   -- 진짜 문이 있는 집은 문이 잠금을 맡아요 (엘리베이터는 복도까지 누구나)
    if not realDoor and not owner and row.locked and not isAdmin(src) then
        return { ok = false, error = '문이 잠겨 있어요.' }
    end
    if not realDoor and not owner and Config.RequireAllowed and not (row.allowed or {})[cid] and not isAdmin(src) then
        return { ok = false, error = '집주인이 허용한 사람만 들어갈 수 있어요.' }
    end
    Inside[src] = propertyId
    local it = Config.Interiors[property.interior]
    -- world = true: 본 세상 그대로 (집주인 · 손님이 같은 공간), 아니면 집마다 인스턴스
    QBCore.Functions.SetPlayerBucket(src, (it and it.world) and 0 or bucketFor(property))
    TriggerClientEvent('bnd_property:client:enter', src, propertyId, row.furniture or {})
    return { ok = true }
end

local function toggleLock(src, propertyId)
    local P = getPlayer(src)
    if not DbReady then return { ok = false, error = '부동산 DB가 아직 준비되지 않았어요.' } end
    local row = Cache[propertyId]
    if not P or not isOwner(row, P.PlayerData.citizenid) then return { ok = false, error = '집주인만 문을 잠그거나 열 수 있어요.' } end
    local property = Config.Properties[propertyId]
    if property and property.doors and doorlockOn() then
        local want = not doorsLocked(property, row)
        for _, d in ipairs(property.doors) do pcall(function() exports['qb-doorlock']:SetDoorLocked(d, want) end) end
        row.locked = want
    else
        row.locked = not row.locked
    end
    MySQL.update.await('UPDATE bnd_property_ownership SET locked = ? WHERE property_id = ? AND citizenid = ?', { row.locked and 1 or 0, propertyId, P.PlayerData.citizenid })
    TriggerClientEvent('bnd_property:client:doorState', -1, propertyId, row.locked)
    return { ok = true, locked = row.locked, message = row.locked and '집을 잠갔어요.' or '집 문을 열었어요.' }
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
                SetTimeout(3000, syncAllDoors)
                SetTimeout(2000, function()
                    for _, pid in ipairs(GetPlayers()) do refundRemoved(tonumber(pid)) end
                end)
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

--------------------------------------------------------------------------------
-- MDT 내 집 › 차 꺼내기: 차고에 있는 내 차를 집 앞 도로에 꺼내요 (자리 찾기 · 꺼내기는 게임(client.lua)이 qb-garages 로)
--------------------------------------------------------------------------------
local TakeBusy = {}
local function ownHouseOf(src)
    local P = getPlayer(src)
    if not P then return nil end
    for id, row in pairs(Cache) do
        if row and row.citizenid == P.PlayerData.citizenid then return id, getProperty(id), P end
    end
end

local function myCars(src)
    local id, property, P = ownHouseOf(src)
    if not id then return { ok = false, error = '내 집이 있어야 차를 꺼낼 수 있어요.' } end
    local rows = MySQL.query.await('SELECT plate, vehicle, state, depotprice FROM player_vehicles WHERE citizenid = ?', { P.PlayerData.citizenid }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        local v = (exports['qb-core']:GetShared('Vehicles') or {})[r.vehicle] or {}   -- 위 QBCore 는 Functions · Commands 만 받아서 Shared 가 없어요
        local why = (tonumber(r.depotprice) or 0) > 0 and '견인소에 있어요' or (tonumber(r.state) ~= 1 and '이미 밖에 있어요') or nil
        list[#list + 1] = { plate = r.plate, name = ((v.brand or '') .. ' ' .. (v.name or r.vehicle)):gsub('^ ', ''), ok = why == nil, why = why }
    end
    table.sort(list, function(a, b) if a.ok ~= b.ok then return a.ok end return a.name < b.name end)
    return { ok = true, cars = list, property = id }
end

local function takeCar(src, plate)
    local id, property, P = ownHouseOf(src)
    if not id or not property then return { ok = false, error = '내 집이 있어야 차를 꺼낼 수 있어요.' } end
    if Inside[src] then return { ok = false, error = '집 밖에서 꺼내 주세요.' } end
    local e = property.entrance
    if #(GetEntityCoords(GetPlayerPed(src)) - vector3(e.x, e.y, e.z)) > Config.TakeCarRange then
        return { ok = false, error = ('집 근처(%dm 안)에서 꺼낼 수 있어요.'):format(math.floor(Config.TakeCarRange)) }
    end
    if TakeBusy[src] and os.time() - TakeBusy[src] < 10 then return { ok = false, error = '차를 꺼내는 중이에요. 잠깐만요.' } end
    plate = tostring(plate or '')
    local r = MySQL.single.await('SELECT plate, vehicle, state, depotprice, fuel, engine, body FROM player_vehicles WHERE plate = ? AND citizenid = ? LIMIT 1', { plate, P.PlayerData.citizenid })
    if not r then return { ok = false, error = '내 차가 아니에요.' } end
    if (tonumber(r.depotprice) or 0) > 0 then return { ok = false, error = '견인소에 있는 차예요. 견인소에서 찾아 주세요.' } end
    if tonumber(r.state) ~= 1 then return { ok = false, error = '이미 밖에 나와 있는 차예요.' } end
    TakeBusy[src] = os.time()
    TriggerClientEvent('bnd_property:client:takeCar', src, { plate = r.plate, fuel = tonumber(r.fuel) or 100, engine = tonumber(r.engine) or 1000, body = tonumber(r.body) or 1000,
        entrance = { x = e.x, y = e.y, z = e.z } })
    return { ok = true, message = '집 앞 도로에 차를 꺼내는 중이에요.' }
end
AddEventHandler('playerDropped', function() TakeBusy[source] = nil end)

-- 차 넣기: 집 앞(ParkCarRange)에 세운 내 빈 차를 차고로 (모양 · 기름 · 상태 저장 · qb-garages 공영 주차장에서 다시 꺼내요)
local function parkCar(src)
    local id, property, P = ownHouseOf(src)
    if not id or not property then return { ok = false, error = '내 집이 있어야 차를 넣을 수 있어요.' } end
    if Inside[src] then return { ok = false, error = '집 밖에서 넣어 주세요.' } end
    local e = property.entrance
    if #(GetEntityCoords(GetPlayerPed(src)) - vector3(e.x, e.y, e.z)) > Config.TakeCarRange then
        return { ok = false, error = ('집 근처(%dm 안)에서 넣을 수 있어요.'):format(math.floor(Config.TakeCarRange)) }
    end
    local plates = {}
    for _, r in ipairs(MySQL.query.await('SELECT plate FROM player_vehicles WHERE citizenid = ? AND state = 0 AND depotprice = 0', { P.PlayerData.citizenid }) or {}) do plates[#plates + 1] = r.plate end
    if #plates == 0 then return { ok = false, error = '밖에 나와 있는 내 차가 없어요.' } end
    TriggerClientEvent('bnd_property:client:parkCar', src, plates, { x = e.x, y = e.y, z = e.z })
    return { ok = true, message = '집 앞에 세운 내 차를 차고에 넣는 중이에요.' }
end

RegisterNetEvent('bnd_property:server:parkCar', function(net, props, fuel, engine, body)
    local src = source
    local id, property, P = ownHouseOf(src)
    if not id or not property or Inside[src] then return end
    local veh = NetworkGetEntityFromNetworkId(tonumber(net) or -1)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return end
    local e = property.entrance
    if #(GetEntityCoords(veh) - vector3(e.x, e.y, e.z)) > Config.ParkCarRange + 2.0 then
        return TriggerClientEvent('QBCore:Notify', src, ('차를 집 앞(%dm 안)에 세워 주세요.'):format(math.floor(Config.ParkCarRange)), 'error')
    end
    for seat = -1, 6 do if GetPedInVehicleSeat(veh, seat) ~= 0 then return TriggerClientEvent('QBCore:Notify', src, '차에서 모두 내린 다음 넣어 주세요.', 'error') end end
    local plate = (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')
    local row = MySQL.single.await('SELECT state, depotprice FROM player_vehicles WHERE plate = ? AND citizenid = ? LIMIT 1', { plate, P.PlayerData.citizenid })
    if not row or tonumber(row.state) ~= 0 or (tonumber(row.depotprice) or 0) > 0 then return TriggerClientEvent('QBCore:Notify', src, '내 차가 아니에요.', 'error') end
    local mods
    if type(props) == 'table' and (props.plate == nil or props.plate == plate) then
        local okJ, txt = pcall(json.encode, props)
        if okJ and txt and #txt <= 60000 then mods = txt end
    end
    MySQL.update.await('UPDATE player_vehicles SET state = 1, fuel = ?, engine = ?, body = ?' .. (mods and ', mods = ?' or '') .. ' WHERE plate = ? AND citizenid = ?',
        mods and { math.floor(tonumber(fuel) or 100), math.floor(tonumber(engine) or 1000), math.floor(tonumber(body) or 1000), mods, plate, P.PlayerData.citizenid }
        or { math.floor(tonumber(fuel) or 100), math.floor(tonumber(engine) or 1000), math.floor(tonumber(body) or 1000), plate, P.PlayerData.citizenid })
    DeleteEntity(veh)
    TriggerClientEvent('QBCore:Notify', src, ('%s 차를 차고에 넣었어요. (공영 주차장 · 집 차 꺼내기에서 다시 꺼내요)'):format(plate), 'success')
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
        return cb({ ok = true, property = state, money = moneyStateFor(src) })
    elseif name == 'my' then
        local P = getPlayer(src)
        if not P then return cb({ ok = false, error = '플레이어 정보를 찾을 수 없어요.' }) end
        local cid = P.PlayerData.citizenid
        for id, row in pairs(Cache) do
            if row and row.citizenid == cid then
                local s = propertyStateFor(src, id)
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
    elseif name == 'enter' then
        return cb(enterProperty(src, tostring(data.id or ''), false))
    elseif name == 'cars' then
        return cb(myCars(src))
    elseif name == 'takeCar' then
        return cb(takeCar(src, data.plate))
    elseif name == 'parkCar' then
        return cb(parkCar(src))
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
    if Inside[src] ~= propertyId then
        -- 서버(bnd_property)를 다시 켜면 '집 안' 기록이 지워져요 → 그 집 내부 근처(40m)면 나가게 해 줘요 (안 그러면 갇혀요)
        local property = getProperty(propertyId)
        if not property then return end
        if #(GetEntityCoords(GetPlayerPed(src)) - Config.InteriorOrigin(property)) > 40.0 then return end
    end
    Inside[src] = nil
    QBCore.Functions.SetPlayerBucket(src, 0)
    TriggerClientEvent('bnd_property:client:exit', src, propertyId)
end)

RegisterNetEvent('bnd_property:server:doorAction', function(propertyId, action)
    local src = source
    local id = tostring(propertyId or '')
    local P = getPlayer(src)
    local property = getProperty(id)
    local row = Cache[id]
    if not P or not property or not row then return end
    if not nearEntrance(src, property) then return end

    if row.citizenid == P.PlayerData.citizenid then
        -- 집주인: 'lock' 이면 문 잠그기 · 풀기, 아니면 들어가기 (잠겨 있어도 집주인은 들어가요)
        if action == 'lock' then
            local result = toggleLock(src, id)
            TriggerClientEvent('QBCore:Notify', src, result.message or result.error or '', result.ok and 'success' or 'error')
        else
            local result = enterProperty(src, id, false)
            if not result.ok then TriggerClientEvent('QBCore:Notify', src, result.error or '입장할 수 없어요.', 'error') end
        end
        return
    end

    if not row.locked then
        local result = enterProperty(src, id, false)
        if not result.ok then TriggerClientEvent('QBCore:Notify', src, result.error or '입장할 수 없어요.', 'error') end
    else
        TriggerClientEvent('QBCore:Notify', src, '문이 잠겨 있어요.', 'error')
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

QBCore.Functions.CreateCallback('bnd_property:server:walkinFurniture', function(src, cb, propertyId)
    local property = Config.Properties[tostring(propertyId or '')]
    local row = Cache[tostring(propertyId or '')]
    if not property or not property.walkin or not row then return cb({}) end
    cb(row.furniture or {})
end)

RegisterNetEvent('bnd_property:server:walkin', function(propertyId, here)
    local src = source
    propertyId = tostring(propertyId or '')
    local property = Config.Properties[propertyId]
    if not property or not property.walkin then return end
    if here then
        local o = Config.InteriorOrigin(property)
        if #(GetEntityCoords(GetPlayerPed(src)) - o) > 40.0 then return end
        if not Inside[src] then Inside[src] = propertyId end
    elseif Inside[src] == propertyId then
        Inside[src] = nil
    end
end)

local function ownerInside(src, propertyId)
    local P = getPlayer(src)
    local row = Cache[propertyId]
    return P and row and row.citizenid == P.PlayerData.citizenid and Inside[src] == propertyId
end

-- 다른 모드용 (bnd_cook): 지금 들어가 있는 집 · 그 집 요리 가구(cook = true)의 실제 좌표
exports('GetInside', function(src) return Inside[src] end)
-- bnd_start 스폰: 이 캐릭터 집 현관 (없으면 nil)
exports('HomeSpawn', function(citizenid)
    local id = MySQL.scalar.await('SELECT property_id FROM bnd_property_ownership WHERE citizenid = ? LIMIT 1', { tostring(citizenid) })
    local p = id and getProperty(id)
    if not p or not p.entrance then return nil end
    return { label = p.label, x = p.entrance.x, y = p.entrance.y, z = p.entrance.z, w = p.entrance.w or 0.0 }
end)
exports('CookSpots', function(propertyId)
    local property = getProperty(tostring(propertyId or ''))
    local row = Cache[tostring(propertyId or '')]
    if not property or not row or type(row.furniture) ~= 'table' then return {} end
    local o = Config.InteriorOrigin(property)   -- client 와 같은 계산 (config.lua)
    local ox, oy, oz = o.x, o.y, o.z
    local out = {}
    for _, item in ipairs(row.furniture) do
        local def = Config.Furniture[item.key]
        if def and def.cook then out[#out + 1] = vector3(ox + (item.x or 0), oy + (item.y or 0), oz + (item.z or 0)) end
    end
    return out
end)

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
    -- 같은 집 안에 있는 다른 사람 화면의 가구도 바로 바꿔요
    for other, pid in pairs(Inside) do
        if pid == propertyId and other ~= src then TriggerClientEvent('bnd_property:client:furniture', other, propertyId, safe) end
    end
end)

-- 집 문을 안 거치고 나간 경우 (죽어서 병원 · 순간이동 등): '집 안' 기록만 지워요
RegisterNetEvent('bnd_property:server:left', function(propertyId)
    local src = source
    if Inside[src] ~= tostring(propertyId or '') then return end
    Inside[src] = nil
    if GetPlayerRoutingBucket(src) ~= 0 then QBCore.Functions.SetPlayerBucket(src, 0) end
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

-- 관리자: 집 안 도착 자리 (ipl 내부)
-- 관리자: 세팅하러 집 안으로 (안 팔린 집 · 잠긴 집도)  /propertygo 매물이름
QBCore.Commands.Add('propertygo', '세팅용으로 그 집 안에 들어가기 (관리자)', { { name = '매물', help = '예: vinewood_residence' } }, true, function(src, args)
    local id = tostring(args[1] or '')
    if not getProperty(id) then return TriggerClientEvent('QBCore:Notify', src, '없는 매물 이름이에요.', 'error') end
    if Inside[src] then return TriggerClientEvent('QBCore:Notify', src, '먼저 지금 집에서 나와 주세요.', 'error') end
    local result = enterProperty(src, id, false)
    if not result.ok then TriggerClientEvent('QBCore:Notify', src, result.error or '들어갈 수 없어요.', 'error') end
end, 'admin')

RegisterNetEvent('bnd_property:server:setInside', function(propertyId, coords)
    local src = source
    local function say(msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'error', 7000) end
    print(('[bnd_property] /propertyinside %s 요청: %s (%s)'):format(tostring(propertyId), GetPlayerName(src) or '?', src))
    TriggerClientEvent('bnd_property:client:insideAck', src)
    if not isAdmin(src) then return say('관리자만 쓸 수 있어요. (qbcore.admin / qbcore.god 권한)') end
    local property = getProperty(tostring(propertyId or ''))
    if not property or type(coords) ~= 'table' then return say('없는 매물 이름이에요.') end
    local it = Config.Interiors[property.interior]
    if not it or it.type ~= 'ipl' then return TriggerClientEvent('QBCore:Notify', src, '이 집은 쉘 내부라서 도착 자리를 못 바꿔요.', 'error') end
    -- [E] 로 들어온 집이 아니면, 지금 그 집 내부 근처(40m)에 있어야 해요 (엉뚱한 집에 저장 방지)
    if Inside[src] ~= propertyId then
        local pc = GetEntityCoords(GetPlayerPed(src))
        if not it.pos or #(pc - vector3(it.pos.x, it.pos.y, it.pos.z)) > 40.0 then
            return TriggerClientEvent('QBCore:Notify', src, '그 집 안(내부 근처)에서 써 주세요.', 'error')
        end
    end
    local v = { x = tonumber(coords.x) or 0.0, y = tonumber(coords.y) or 0.0, z = tonumber(coords.z) or 0.0, w = tonumber(coords.w) or 0.0 }
    local c = GetEntityCoords(GetPlayerPed(src))
    if #(c - vector3(v.x, v.y, v.z)) > 5.0 then return say('위치가 안 맞아요. 멈춰 선 채로 다시 써 주세요.') end
    local saved = false
    if GetResourceState('bnd_dev') == 'started' then
        local ok, err = pcall(function() exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), ('Interiors.%s.pos'):format(property.interior), v) end)
        if ok then saved = true else print(('[bnd_property] /propertyinside 저장 실패: %s'):format(tostring(err))) end
    end
    if not saved then
        it.pos = vector4(v.x, v.y, v.z, v.w)
        say(('%s 도착 자리를 바꿨는데 파일 저장은 실패했어요 (재시작하면 돌아가요). 서버 콘솔을 봐 주세요.'):format(property.interior))
        return
    end
    TriggerClientEvent('QBCore:Notify', src, ('%s 내부 도착 자리를 저장했어요. (같은 내부를 쓰는 집 모두)'):format(property.interior), 'success')
end)

RegisterNetEvent('bnd_property:server:setEnabled', function(propertyId, enabled)
    local src = source
    local id = tostring(propertyId or '')
    if not isAdmin(src) or not Config.Properties[id] then return end
    local ok = pcall(function() exports.bnd_dev:CfgSetValue('bnd_property', ('Properties.%s.enabled'):format(id), enabled == true) end)
    if ok then
        if enabled then Cache[id] = loadOwner(id) else Cache[id] = nil; ejectProperty(id) end
        syncPropertyDoors(id)
        TriggerClientEvent('bnd_property:client:refresh', -1)
        TriggerClientEvent('QBCore:Notify', src, enabled and '매물을 켰어요.' or '매물을 껐어요.', 'success')
    else
        TriggerClientEvent('QBCore:Notify', src, '설정 저장에 실패했어요.', 'error')
    end
end)

--------------------------------------------------------------------------------
-- 허용 목록 (집주인): /houseallow 서버ID · /housedeny 서버ID · /houselist
--------------------------------------------------------------------------------
local function myHouse(src)
    local P = getPlayer(src)
    if not P then return nil end
    local cid = P.PlayerData.citizenid
    for id, row in pairs(Cache) do
        if row and row.citizenid == cid then return id, row end
    end
end

local function charName(P)
    local ci = P and P.PlayerData.charinfo or {}
    local n = (ci.lastname or '') .. (ci.firstname or '')
    return n ~= '' and n or ('시민 ' .. tostring(P and P.PlayerData.citizenid))
end

local function saveAllowed(id, row)
    MySQL.update.await('UPDATE bnd_property_ownership SET allowed = ? WHERE property_id = ?', { json.encode(row.allowed or {}), id })
    syncPropertyDoors(id)   -- 진짜 문 열쇠도 같이
end

QBCore.Commands.Add('houseallow', '내 집에 들어올 수 있는 사람 추가 (서버 ID)', { { name = 'id', help = '상대 서버 ID' } }, true, function(src, args)
    local id, row = myHouse(src)
    if not id then return TriggerClientEvent('QBCore:Notify', src, '가진 집이 없어요.', 'error') end
    local T = getPlayer(tonumber(args[1]))
    if not T or T.PlayerData.source == src then return TriggerClientEvent('QBCore:Notify', src, '그 서버 ID 의 사람을 찾을 수 없어요.', 'error') end
    row.allowed = row.allowed or {}
    local n = 0 for _ in pairs(row.allowed) do n = n + 1 end
    if n >= 20 then return TriggerClientEvent('QBCore:Notify', src, '허용 목록은 20명까지예요.', 'error') end
    row.allowed[T.PlayerData.citizenid] = charName(T)
    saveAllowed(id, row)
    TriggerClientEvent('QBCore:Notify', src, ('%s 님이 집에 들어올 수 있어요.'):format(charName(T)), 'success')
    TriggerClientEvent('QBCore:Notify', T.PlayerData.source, ('%s 님 집(%s)에 들어갈 수 있게 됐어요.'):format(charName(getPlayer(src)), getProperty(id).label), 'primary', 7000)
end)

QBCore.Commands.Add('housedeny', '내 집 허용 목록에서 빼기 (서버 ID 또는 목록 번호)', { { name = 'id', help = '상대 서버 ID 또는 /houselist 번호' } }, true, function(src, args)
    local id, row = myHouse(src)
    if not id then return TriggerClientEvent('QBCore:Notify', src, '가진 집이 없어요.', 'error') end
    row.allowed = row.allowed or {}
    local n = tonumber(args[1])
    local cid, name
    local T = n and getPlayer(n)
    if T then cid, name = T.PlayerData.citizenid, charName(T)
    else
        local list = {}
        for c, nm in pairs(row.allowed) do list[#list + 1] = { c = c, n = nm } end
        table.sort(list, function(a, b) return tostring(a.n) < tostring(b.n) end)
        local pick = n and list[n]
        if pick then cid, name = pick.c, pick.n end
    end
    if not cid or not row.allowed[cid] then return TriggerClientEvent('QBCore:Notify', src, '허용 목록에 없는 사람이에요. (/houselist 로 확인)', 'error') end
    row.allowed[cid] = nil
    saveAllowed(id, row)
    -- 집 안에 있으면 밖으로
    for s, pid in pairs(Inside) do
        local OP = getPlayer(s)
        if pid == id and OP and OP.PlayerData.citizenid == cid then ejectPlayer(s, id, '집주인이 출입 허용을 취소했어요.') end
    end
    TriggerClientEvent('QBCore:Notify', src, ('%s 님을 허용 목록에서 뺐어요.'):format(tostring(name)), 'success')
end)

QBCore.Commands.Add('houselist', '내 집 허용 목록 보기', {}, false, function(src)
    local id, row = myHouse(src)
    if not id then return TriggerClientEvent('QBCore:Notify', src, '가진 집이 없어요.', 'error') end
    local list = {}
    for c, nm in pairs(row.allowed or {}) do list[#list + 1] = tostring(nm) end
    table.sort(list)
    if #list == 0 then return TriggerClientEvent('QBCore:Notify', src, '허용한 사람이 없어요. /houseallow 서버ID 로 추가해요.', 'primary', 7000) end
    for i, nm in ipairs(list) do list[i] = ('%d. %s'):format(i, nm) end
    TriggerClientEvent('QBCore:Notify', src, '허용 목록: ' .. table.concat(list, ' · '), 'primary', 12000)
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
            -- 안 팔린 집에 관리자가 세팅하러 들어간 건 그대로 둬요 (/propertygo · /housesetup)
            if not P or (not row and not isAdmin(src)) or not Config.Properties[propertyId] then
                if GetPlayerName(src) then ejectPlayer(src, propertyId, '이 집은 더 이상 이용할 수 없어요.') end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    Inside[source] = nil
end)

-- 진짜 문 열쇠 맞추기: 문을 나중에 /newdoor 로 등록하거나 qb-doorlock 을 다시 켜도 30초 안에 맞춰져요
CreateThread(function()
    while true do
        Wait(30000)
        if DbReady then syncAllDoors() end
    end
end)
AddEventHandler('onResourceStart', function(res)
    if res == 'qb-doorlock' and DbReady then SetTimeout(3000, syncAllDoors) end
end)

--------------------------------------------------------------------------------
-- 관리자 세팅 메뉴 (/housesetup): 집마다 문 등록 상태
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_property:server:setupList', function(src, cb)
    if not isAdmin(src) then return cb(nil) end
    local out = {}
    for id, p in pairs(Config.Properties) do
        local doors = {}
        for _, d in ipairs(p.doors or {}) do
            local ok, exists = pcall(function() return exports['qb-doorlock']:DoorExists(d) end)
            doors[#doors + 1] = { id = d, exists = ok and exists == true, double = (p.doubleDoors or {})[d] == true }
        end
        out[#out + 1] = { id = id, label = p.label, elevator = p.elevator == true, walkin = p.walkin == true, doors = doors, owned = Cache[id] ~= nil }
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    cb(out)
end)

-- 메뉴로 문을 만들거나 지운 뒤: 열쇠 바로 맞추기
RegisterNetEvent('bnd_property:server:doorsChanged', function(propertyId)
    local src = source
    if not isAdmin(src) or not Config.Properties[tostring(propertyId or '')] then return end
    SetTimeout(1500, function() syncPropertyDoors(tostring(propertyId)) end)
end)
