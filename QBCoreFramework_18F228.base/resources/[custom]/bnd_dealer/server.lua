local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands', 'Shared' })

local function notify(src, msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end

--------------------------------------------------------------------------------
-- 파는 차 전체 (qb-core 차량 목록에서 Config.Shops · 숨길 종류 빼고)
--------------------------------------------------------------------------------
local All, ByModel = nil, {}

local function sold(shop)
    local want = {}
    for _, s in ipairs(Config.Shops) do want[s] = true end
    if type(shop) == 'table' then
        for _, s in ipairs(shop) do if want[s] then return true end end
        return false
    end
    return want[shop] == true
end

local function buildAll()
    All, ByModel = {}, {}
    for model, v in pairs(QBCore.Shared.Vehicles or {}) do
        local cat = v.category or 'etc'
        if sold(v.shop) and not Config.HideCategories[cat] and (tonumber(v.price) or 0) > 0 and (v.type == nil or v.type == 'automobile' or v.type == 'bike') then
            local item = { model = model, name = v.name or model, brand = v.brand or '', price = math.floor(tonumber(v.price)), cat = cat,
                catLabel = Config.CategoryNames[cat] or cat, vtype = v.type or 'automobile' }
            All[#All + 1] = item
            ByModel[model] = item
        end
    end
    table.sort(All, function(a, b) return a.model < b.model end)   -- 섞기 전에 순서를 고정해야 하루 동안 같은 목록이 나와요
end

--------------------------------------------------------------------------------
-- 오늘 파는 차: 날짜로 정해지는 랜덤 N대 (재시작해도 그날은 같아요, 자정에 바뀌어요)
--   N = /dealercount 로 바꾼 값 (KVP 저장) · 없으면 Config.DailyCount
--------------------------------------------------------------------------------
local Stock = { key = nil, by = {} }   -- by[딜러] = { list, set }

local function dailyCount()
    local n = GetResourceKvpInt('dailyCount')
    if n and n > 0 then return n end
    return Config.DailyCount
end

-- 오토바이 팔기: /dealerbikes 로 켜고 끄기 (KVP: 1 = 켬, 2 = 끔, 없으면 Config.SellBikes)
local function bikesOn()
    local v = GetResourceKvpInt('sellBikes')
    if v == 1 then return true elseif v == 2 then return false end
    return Config.SellBikes == true
end

local function today() return os.date('%Y-%m-%d') end

-- 판매소 순서 고정 (남부 · 북부가 서로 다른 차를 나눠 가져요)
local function dealerIds()
    local ids = {}
    for id in pairs(Config.Dealers) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) return a > b end)   -- south, north
    return ids
end

local function rollStock()
    if not All then buildAll() end
    local day, count, bikes = today(), dailyCount(), bikesOn()
    local key = ('%s|%d|%s'):format(day, count, tostring(bikes))
    if Stock.key == key then return Stock end
    -- 날짜(+대수)로 씨앗을 정해서 한 번 섞고, 판매소마다 겹치지 않게 N대씩 나눠요
    local seed = tonumber((day:gsub('%-', ''))) * 100 + count
    local st = seed % 2147483647
    local function nextInt(n) st = (st * 48271) % 2147483647 return (st % n) + 1 end
    local pool = {}
    for _, v in ipairs(All) do
        if bikes or v.vtype ~= 'bike' and v.cat ~= 'motorcycles' then pool[#pool + 1] = v end
    end
    for i = #pool, 2, -1 do
        local j = nextInt(i)
        pool[i], pool[j] = pool[j], pool[i]
    end
    local by, k = {}, 0
    for _, id in ipairs(dealerIds()) do
        local list, set = {}, {}
        for _ = 1, count do
            k = k + 1
            local v = pool[((k - 1) % math.max(#pool, 1)) + 1]   -- 차가 모자라면 처음부터 다시 (겹칠 수 있어요)
            if v and not set[v.model] then list[#list + 1] = v set[v.model] = true end
        end
        table.sort(list, function(a, b) if a.price ~= b.price then return a.price < b.price end return a.name < b.name end)
        by[id] = { list = list, set = set }
    end
    Stock = { key = key, day = day, by = by }
    print(('[bnd_dealer] %s 오늘의 차를 골랐어요. 판매소마다 %d대 · 오토바이 %s'):format(day, count, bikes and '판매' or '안 팜'))
    return Stock
end

QBCore.Functions.CreateCallback('bnd_dealer:server:catalog', function(_, cb, dealerId)
    local s = rollStock()
    local mine = s.by[tostring(dealerId or '')] or { list = {} }
    cb({ day = s.day, count = #mine.list, cars = mine.list })
end)

--------------------------------------------------------------------------------
-- 차 사기: 딜러 옆 · 오늘 파는 차 · 돈 → 번호판 → 플레이어 근처 빈자리에 꺼내 주기 + 열쇠
--------------------------------------------------------------------------------
local LETTERS = 'ABCDEFGHJKLMNPRSTUVWXYZ'
local function letter() local n = math.random(#LETTERS) return LETTERS:sub(n, n) end

-- 번호판 8자: 숫자 1 · 글자 2 · 숫자 3 · 글자 2, 겹치면 다시
local function randomPlate()
    for _ = 1, 30 do
        local p = ('%d%s%s%03d%s%s'):format(math.random(1, 9), letter(), letter(), math.random(0, 999), letter(), letter())
        if not MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ?', { p }) then return p end
    end
    return nil
end

local Busy = {}
RegisterNetEvent('bnd_dealer:server:buy', function(dealerId, model, spot)
    local src = source
    if Busy[src] then return end
    Busy[src] = true
    local paid, payType, price, plate = false, nil, 0, nil
    local ok, err = pcall(function()
        local d = Config.Dealers[tostring(dealerId or '')]
        if not d then return end
        local ped = GetPlayerPed(src)
        local me = GetEntityCoords(ped)
        if #(me - vector3(d.pos.x, d.pos.y, d.pos.z)) > 8.0 then return notify(src, '딜러 옆에서만 살 수 있어요.', 'error') end
        local s = rollStock()
        local car = ByModel[tostring(model or '')]
        local mine = s.by[tostring(dealerId or '')]
        if not car or not mine or not mine.set[car.model] then return notify(src, '오늘은 안 파는 차예요. 목록을 다시 열어 주세요.', 'error') end
        -- 꺼낼 자리: 게임이 고른 빈자리 (플레이어 근처인지만 서버가 확인)
        if type(spot) ~= 'table' or not tonumber(spot.x) or not tonumber(spot.y) or not tonumber(spot.z) then
            return notify(src, '차를 꺼낼 빈자리가 없어요. 조금 넓은 곳에서 다시 해 주세요.', 'error')
        end
        local at = vector3(tonumber(spot.x), tonumber(spot.y), tonumber(spot.z))
        if #(at - me) > Config.SpawnMaxDistance + 5.0 then return notify(src, '차를 꺼낼 자리가 너무 멀어요.', 'error') end

        local P = QBCore.Functions.GetPlayer(src)
        if not P then return end
        price = car.price
        if (P.PlayerData.money[Config.MoneyType] or 0) >= price then payType = Config.MoneyType
        elseif (P.PlayerData.money.cash or 0) >= price then payType = 'cash'
        else return notify(src, ('돈이 모자라요. (%s 필요)'):format(won(price)), 'error') end
        plate = randomPlate()
        if not plate then return notify(src, '번호판을 만들지 못했어요. 다시 해 주세요.', 'error') end
        if not P.Functions.RemoveMoney(payType, price, 'bnd-dealer-' .. car.model) then return notify(src, '결제하지 못했어요.', 'error') end
        paid = true

        -- 꺼낸 상태(state 0)로 등록 · 넣을 땐 아무 공영 주차장에
        MySQL.insert.await('INSERT INTO player_vehicles (license, citizenid, vehicle, hash, mods, plate, garage, state) VALUES (?, ?, ?, ?, ?, ?, ?, ?)', {
            P.PlayerData.license, P.PlayerData.citizenid, car.model, tostring(joaat(car.model)), '{}', plate, d.garage, 0,
        })

        local veh = CreateVehicleServerSetter(joaat(car.model), car.vtype == 'bike' and 'bike' or 'automobile', at.x, at.y, at.z, tonumber(spot.w) or 0.0)
        local t = GetGameTimer() + 5000
        while (not veh or veh == 0 or not DoesEntityExist(veh)) and GetGameTimer() < t do Wait(10) end
        if not veh or veh == 0 or not DoesEntityExist(veh) then
            MySQL.update.await('UPDATE player_vehicles SET state = 1 WHERE plate = ?', { plate })
            return notify(src, ('차를 꺼내지 못해서 %s에 넣어 뒀어요. (번호판 %s)'):format(d.garageName, plate), 'error')
        end
        SetVehicleNumberPlateText(veh, plate)
        local net = NetworkGetNetworkIdFromEntity(veh)
        if GetResourceState('qb-vehiclekeys') == 'started' then
            pcall(function() exports['qb-vehiclekeys']:GiveKeys(src, plate) end)
        end
        TriggerClientEvent('bnd_dealer:client:bought', src, net, plate)
        print(('[bnd_dealer] %s(%s) 가 %s 를 %s 에 샀어요 · %s'):format(GetPlayerName(src) or src, P.PlayerData.citizenid, car.model, won(price), plate))
        notify(src, ('%s %s 을(를) 샀어요! 번호판 %s · 바로 옆에 꺼내 뒀어요.'):format(car.brand, car.name, plate), 'success')
    end)
    if not ok then
        print('^1[bnd_dealer] ' .. tostring(err) .. '^7')
        -- 돈만 빠지고 차가 없는 일이 없게: 결제 뒤에 오류가 나면 차를 주차장에 넣어 둬요
        if paid and plate then
            pcall(function() MySQL.update.await('UPDATE player_vehicles SET state = 1 WHERE plate = ?', { plate }) end)
            notify(src, ('오류가 나서 차를 공영 주차장에 넣어 뒀어요. (번호판 %s)'):format(plate), 'error')
        else
            notify(src, '오류가 났어요. 잠시 후 다시 해 주세요.', 'error')
        end
    end
    Busy[src] = nil
end)

--------------------------------------------------------------------------------
-- 관리자 명령
--------------------------------------------------------------------------------
-- 하루에 파는 차 수  /dealercount 10
QBCore.Commands.Add('dealercount', '차량 판매소가 하루에 파는 차 수 바꾸기 (관리자)', {
    { name = '대수', help = ('1~%d (지금 값을 보려면 비워 두기)'):format(Config.MaxDailyCount) },
}, false, function(src, args)
    local n = tonumber(args[1])
    if not n then return notify(src, ('지금은 하루에 %d대를 팔아요. 예: /dealercount 15'):format(dailyCount()), 'primary') end
    n = math.floor(n)
    if n < 1 or n > Config.MaxDailyCount then return notify(src, ('1~%d 사이로 정해 주세요.'):format(Config.MaxDailyCount), 'error') end
    SetResourceKvpInt('dailyCount', n)
    rollStock()
    notify(src, ('이제 하루에 %d대를 팔아요. 오늘 목록도 바로 바뀌어요.'):format(n), 'success')
end, 'admin')

-- 오토바이 팔기 켜고 끄기  /dealerbikes on|off
QBCore.Commands.Add('dealerbikes', '차량 판매소에서 오토바이도 팔지 켜고 끄기 (관리자)', {
    { name = 'on/off', help = 'on = 오토바이도 팔기 · off = 안 팔기 (비워 두면 지금 상태)' },
}, false, function(src, args)
    local a = tostring(args[1] or ''):lower()
    if a == '' then return notify(src, ('지금은 오토바이를 %s. 예: /dealerbikes on'):format(bikesOn() and '팔아요' or '안 팔아요'), 'primary') end
    if a ~= 'on' and a ~= 'off' then return notify(src, '예: /dealerbikes on · /dealerbikes off', 'error') end
    SetResourceKvpInt('sellBikes', a == 'on' and 1 or 2)
    rollStock()
    notify(src, a == 'on' and '이제 오토바이도 팔아요. 오늘 목록도 바로 바뀌어요.' or '이제 오토바이는 안 팔아요. 오늘 목록도 바로 바뀌어요.', 'success')
end, 'admin')

-- 딜러 자리 저장  /dealerpoint south|north
QBCore.Commands.Add('dealerpoint', '차량 판매소 딜러 자리를 내 위치로 저장 (관리자)', {
    { name = '판매소', help = 'south (남부) · north (북부)' },
}, false, function(src, args)
    local id = tostring(args[1] or '')
    local d = Config.Dealers[id]
    if not d then return notify(src, '예: /dealerpoint south · /dealerpoint north', 'primary') end
    local ped = GetPlayerPed(src)
    local p, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local val = { x = p.x, y = p.y, z = p.z, w = h }
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), ('Dealers.%s.pos'):format(id), val) end)
    if not ok then
        d.pos = vector4(p.x, p.y, p.z, h)
        TriggerClientEvent('bnd_dealer:client:moved', -1, id, d.pos)
        return notify(src, ('%s 자리를 바꿨어요. (bnd_dev 가 꺼져 있어서 재시작하면 돌아가요)'):format(d.name), 'primary')
    end
    notify(src, ('%s 딜러 자리를 저장했어요. 딜러는 내가 바라보는 방향을 봐요.'):format(d.name), 'success')
end, 'admin')

AddEventHandler('playerDropped', function() Busy[source] = nil end)
