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

local function hasLineup() return type(Config.Lineup) == 'table' and #Config.Lineup > 0 end

local function buildAll()
    All, ByModel = {}, {}
    if hasLineup() then   -- 정해진 목록: 등급 이름을 종류 칸에, 값은 Lineup 값
        for _, tier in ipairs(Config.Lineup) do
            for _, c in ipairs(tier.cars or {}) do
                local v = QBCore.Shared.Vehicles[c.model]
                if v and tonumber(c.price) and not ByModel[c.model] then
                    local cat = v.category or 'etc'
                    local item = { model = c.model, name = v.name or c.model, brand = v.brand or '', price = math.floor(tonumber(c.price)), cat = cat,
                        catLabel = (tier.label or '') .. ' · ' .. (Config.CategoryNames[cat] or cat), vtype = v.type or 'automobile' }
                    All[#All + 1] = item
                    ByModel[c.model] = item
                else
                    print(('^3[bnd_dealer] Lineup 의 %s 는 qb-core 차량 목록에 없거나 값이 없어서 뺐어요.^7'):format(tostring(c.model)))
                end
            end
        end
        return
    end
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
    if hasLineup() then   -- 정해진 목록: 모든 판매소가 같은 차를 값 순서로
        if Stock.key ~= 'lineup' then
            local list, set = {}, {}
            for _, v in ipairs(All) do list[#list + 1] = v set[v.model] = true end
            table.sort(list, function(a, b) return a.price < b.price end)
            local by = {}
            for _, id in ipairs(dealerIds()) do by[id] = { list = list, set = set } end
            Stock = { key = 'lineup', fixed = true, by = by }
        end
        return Stock
    end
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
    cb({ day = s.day, fixed = s.fixed, count = #mine.list, cars = mine.list })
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

--------------------------------------------------------------------------------
-- 차 팔기: 딜러에게 팔기 · 다른 사람에게 팔기 (딜러 옆에 가져온 내 차)
--------------------------------------------------------------------------------
local function trim(p) return (tostring(p or ''):gsub('^%s+', ''):gsub('%s+$', '')) end
local function sameHash(a, b) return a and b and (tonumber(a) - tonumber(b)) % 4294967296 == 0 end
local function nameOfP(P) local ci = P and P.PlayerData.charinfo or {} local n = (ci.lastname or '') .. (ci.firstname or '') return n ~= '' and n or '시민' end

function BndDealerSellPrice(price)
    price = tonumber(price) or 0
    local r = math.max(1, Config.SellRound or 1)
    return math.floor(price * (Config.SellRate or 0) / r) * r
end

-- 딜러 근처 · 내 이름 · 아무도 안 탄 차인지 서버가 확인
local function ownedNear(src, dealerId, net)
    local d = Config.Dealers[tostring(dealerId or '')]
    local P = QBCore.Functions.GetPlayer(src)
    if not d or not P then return nil, '딜러 옆에서 다시 해 주세요.' end
    local dpos = vector3(d.pos.x, d.pos.y, d.pos.z)
    if #(GetEntityCoords(GetPlayerPed(src)) - dpos) > 8.0 then return nil, '딜러 옆에서만 할 수 있어요.' end
    local veh = NetworkGetEntityFromNetworkId(tonumber(net) or -1)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return nil, '차를 찾지 못했어요.' end
    if #(GetEntityCoords(veh) - dpos) > Config.SellRange + 3.0 then return nil, '차를 딜러 가까이 가져와 주세요.' end
    for seat = -1, 6 do if GetPedInVehicleSeat(veh, seat) ~= 0 then return nil, '차에 아무도 안 타 있어야 해요.' end end
    local plate = trim(GetVehicleNumberPlateText(veh))
    local row = MySQL.single.await('SELECT vehicle FROM player_vehicles WHERE plate = ? AND citizenid = ? LIMIT 1', { plate, P.PlayerData.citizenid })
    if not row then return nil, '내 이름으로 된 차가 아니에요.' end
    if not sameHash(joaat(row.vehicle), GetEntityModel(veh)) then return nil, '등록된 차와 모델이 달라요.' end
    local info = QBCore.Shared.Vehicles[row.vehicle] or {}
    if not All then buildAll() end
    local price = hasLineup() and ByModel[row.vehicle] and ByModel[row.vehicle].price or tonumber(info.price) or 0   -- 판매소에서 파는 차는 판매소 값 기준
    return { veh = veh, plate = plate, model = row.vehicle, name = ((info.brand or '') .. ' ' .. (info.name or row.vehicle)):gsub('^ ', ''), price = price, P = P }
end

local function moveKeys(from, to, plate)
    if GetResourceState('qb-vehiclekeys') ~= 'started' then return end
    if from then pcall(function() exports['qb-vehiclekeys']:RemoveKeys(from, plate) end) end
    if to then pcall(function() exports['qb-vehiclekeys']:GiveKeys(to, plate) end) end
end

-- 딜러 근처 내 차 목록 (게임이 근처 차 번호를 보내면 서버가 골라요)
QBCore.Functions.CreateCallback('bnd_dealer:server:myCars', function(src, cb, dealerId, nets)
    local out = {}
    if type(nets) == 'table' then
        for i = 1, math.min(#nets, 12) do
            local c = ownedNear(src, dealerId, nets[i])
            if c then out[#out + 1] = { net = nets[i], plate = c.plate, name = c.name, sell = BndDealerSellPrice(c.price) } end
        end
    end
    cb(out)
end)

-- 딜러에게 팔기: 명의를 먼저 지우고 (두 번 못 팔게) → 차 · 열쇠 정리 → 은행으로 돈
RegisterNetEvent('bnd_dealer:server:sell', function(dealerId, net)
    local src = source
    if Busy[src] then return end
    Busy[src] = true
    local ok, err = pcall(function()
        local c, why = ownedNear(src, dealerId, net)
        if not c then return notify(src, why, 'error') end
        local money = BndDealerSellPrice(c.price)
        if money <= 0 then return notify(src, '이 차는 딜러가 값을 매길 수 없어요.', 'error') end
        local n = MySQL.update.await('DELETE FROM player_vehicles WHERE plate = ? AND citizenid = ?', { c.plate, c.P.PlayerData.citizenid })
        if (tonumber(n) or 0) < 1 then return notify(src, '팔지 못했어요. 다시 해 주세요.', 'error') end
        DeleteEntity(c.veh)
        moveKeys(src, nil, c.plate)
        c.P.Functions.AddMoney('bank', money, 'bnd-dealer-sell-' .. c.model)
        notify(src, ('%s(%s)을(를) 딜러에게 %s에 팔았어요. 은행으로 들어왔어요.'):format(c.name, c.plate, won(money)), 'success')
        print(('[bnd_dealer] %s(%s) 가 %s %s 를 %s 에 팔았어요'):format(GetPlayerName(src) or src, c.P.PlayerData.citizenid, c.model, c.plate, won(money)))
    end)
    if not ok then print('^1[bnd_dealer] ' .. tostring(err) .. '^7') notify(src, '오류가 났어요. 잠시 후 다시 해 주세요.', 'error') end
    Busy[src] = nil
end)

-- 다른 사람에게 팔기: 제안 → 받는 사람 수락
local Offers = {}   -- [사는 사람] = { seller, dealerId, net, plate, price, at }

-- 근처 사람 목록 (제안할 상대 고르기)
QBCore.Functions.CreateCallback('bnd_dealer:server:nearPlayers', function(src, cb)
    local me, out = GetEntityCoords(GetPlayerPed(src)), {}
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if osrc ~= src and #(GetEntityCoords(GetPlayerPed(osrc)) - me) <= Config.TradeRange then out[#out + 1] = { id = osrc, name = nameOfP(OP) } end
    end
    cb(out)
end)

RegisterNetEvent('bnd_dealer:server:offer', function(dealerId, net, buyer, price)
    local src = source
    buyer, price = tonumber(buyer), math.floor(tonumber(price) or -1)
    if not buyer or buyer == src or price < 0 or price > Config.MaxTradePrice then return notify(src, '값을 0원 이상으로 정해 주세요.', 'error') end
    local B = QBCore.Functions.GetPlayer(buyer)
    if not B or #(GetEntityCoords(GetPlayerPed(buyer)) - GetEntityCoords(GetPlayerPed(src))) > Config.TradeRange then return notify(src, '사는 사람이 가까이 있어야 해요.', 'error') end
    local c, why = ownedNear(src, dealerId, net)
    if not c then return notify(src, why, 'error') end
    Offers[buyer] = { seller = src, dealerId = dealerId, net = net, plate = c.plate, price = price, at = os.time() }
    TriggerClientEvent('bnd_dealer:client:offer', buyer, { seller = nameOfP(c.P), name = c.name, plate = c.plate, price = price, seconds = Config.OfferSeconds })
    notify(src, ('%s 님에게 %s(%s)을(를) %s에 팔겠다고 제안했어요.'):format(nameOfP(B), c.name, c.plate, won(price)), 'primary')
end)

RegisterNetEvent('bnd_dealer:server:answer', function(yes)
    local src = source
    local o = Offers[src]
    Offers[src] = nil
    if not o then return end
    local S, B = QBCore.Functions.GetPlayer(o.seller), QBCore.Functions.GetPlayer(src)
    if not yes then return notify(o.seller, '상대가 차 거래를 거절했어요.', 'error') end
    if os.time() - o.at > Config.OfferSeconds then notify(o.seller, '차 거래 제안 시간이 지났어요.', 'error') return notify(src, '제안 시간이 지났어요.', 'error') end
    if not S or not B or Busy[o.seller] then return notify(src, '거래할 수 없어요.', 'error') end
    Busy[o.seller] = true
    local ok, err = pcall(function()
        local c, why = ownedNear(o.seller, o.dealerId, o.net)
        if not c or c.plate ~= o.plate then notify(o.seller, why or '거래하던 차가 아니에요.', 'error') return notify(src, '차를 넘겨받지 못했어요.', 'error') end
        if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(GetPlayerPed(o.seller))) > Config.TradeRange + 2.0 then return notify(src, '파는 사람 가까이에서 수락해 주세요.', 'error') end
        local payType = (B.PlayerData.money.bank or 0) >= o.price and 'bank' or (B.PlayerData.money.cash or 0) >= o.price and 'cash' or nil
        if not payType then notify(o.seller, '상대의 돈이 모자라서 거래가 안 됐어요.', 'error') return notify(src, ('돈이 모자라요. (%s 필요)'):format(won(o.price)), 'error') end
        if o.price > 0 and not B.Functions.RemoveMoney(payType, o.price, 'bnd-dealer-trade-' .. c.plate) then return notify(src, '결제하지 못했어요.', 'error') end
        local n = MySQL.update.await('UPDATE player_vehicles SET citizenid = ?, license = ? WHERE plate = ? AND citizenid = ?', { B.PlayerData.citizenid, B.PlayerData.license, c.plate, S.PlayerData.citizenid })
        if (tonumber(n) or 0) < 1 then
            if o.price > 0 then B.Functions.AddMoney(payType, o.price, 'bnd-dealer-trade-refund') end
            return notify(src, '명의를 바꾸지 못해서 돈을 돌려드렸어요.', 'error')
        end
        if o.price > 0 then S.Functions.AddMoney('bank', o.price, 'bnd-dealer-trade-' .. c.plate) end
        moveKeys(o.seller, src, c.plate)
        notify(o.seller, ('%s(%s)을(를) %s 님에게 %s에 팔았어요.'):format(c.name, c.plate, nameOfP(B), won(o.price)), 'success')
        notify(src, ('%s(%s)을(를) %s에 샀어요. 이제 내 차예요!'):format(c.name, c.plate, won(o.price)), 'success')
        print(('[bnd_dealer] 차 거래 %s → %s : %s %s · %s'):format(S.PlayerData.citizenid, B.PlayerData.citizenid, c.model, c.plate, won(o.price)))
    end)
    if not ok then print('^1[bnd_dealer] ' .. tostring(err) .. '^7') end
    Busy[o.seller] = nil
end)

AddEventHandler('playerDropped', function() Busy[source] = nil Offers[source] = nil end)
