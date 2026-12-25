local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands', 'Shared' })

local function notify(src, msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end

--------------------------------------------------------------------------------
-- 파는 차: 후보(qb-core 차량 목록에서 Config.Shops · 숨길 종류 빼고) → 등급 3개 → 등급 안에서 성능 순서로 값
--------------------------------------------------------------------------------
local All, ByModel, BuiltKey = nil, {}, nil
local Ratings = json.decode(GetResourceKvpString('ratings') or '') or {}   -- [모델] = { speed, accel, brake, grip } (/dealerrate)

local function sold(shop)
    local want = {}
    for _, s in ipairs(Config.Shops) do want[s] = true end
    if type(shop) == 'table' then
        for _, s in ipairs(shop) do if want[s] then return true end end
        return false
    end
    return want[shop] == true
end

-- 오토바이 팔기: /dealerbikes 로 켜고 끄기 (KVP: 1 = 켬, 2 = 끔, 없으면 Config.SellBikes)
local function bikesOn()
    local v = GetResourceKvpInt('sellBikes')
    if v == 1 then return true elseif v == 2 then return false end
    return Config.SellBikes == true
end

-- 후보 전체 (오토바이 설정과 상관없이) · /dealerrate 가 재는 목록
local function candidates()
    local out = {}
    for model, v in pairs(QBCore.Shared.Vehicles or {}) do
        local cat = v.category or 'etc'
        if sold(v.shop) and not Config.HideCategories[cat] and (tonumber(v.price) or 0) > 0 and (v.type == nil or v.type == 'automobile' or v.type == 'bike') then
            out[#out + 1] = { model = model, name = v.name or model, brand = v.brand or '', base = math.floor(tonumber(v.price)), cat = cat,
                vtype = v.type or 'automobile' }
        end
    end
    table.sort(out, function(a, b) return a.model < b.model end)   -- 섞기 전에 순서를 고정해야 하루 동안 같은 목록이 나와요
    return out
end

-- 성능 점수 0~1 (재 본 차끼리 항목마다 0~1 로 맞춘 뒤 비중대로) · 화면용 0~100 막대
local function scoreAll(list)
    local lo, hi = {}, {}
    for _, c in ipairs(list) do
        local r = Ratings[c.model]
        if r then for k in pairs(Config.RateWeights) do
            local x = tonumber(r[k]) or 0
            lo[k] = math.min(lo[k] or x, x) hi[k] = math.max(hi[k] or x, x)
        end end
    end
    for _, c in ipairs(list) do
        local r = Ratings[c.model]
        if r then
            local sc, bars = 0, {}
            for k, w in pairs(Config.RateWeights) do
                local span = (hi[k] or 0) - (lo[k] or 0)
                local n = span > 0 and ((tonumber(r[k]) or 0) - lo[k]) / span or 0.5
                sc = sc + n * w
                bars[k] = math.floor(n * 100 + 0.5)
            end
            c.score, c.stats = sc, bars
        end
    end
end

local function priceAt(t, k, n)   -- 등급 t 의 n대 중 k번째(성능 낮은 순)
    local f = n > 1 and (k - 1) / (n - 1) or 0.5
    local r = Config.PriceRound or 1000000
    return math.floor((t.min + (t.max - t.min) * f) / r + 0.5) * r
end

-- 등급 나누기 + 값 → All[등급] = { 차... } (성능 낮은 순) · ByModel[모델] = 차
local function buildAll()
    local bikes = bikesOn()
    local key = tostring(bikes) .. '|' .. (GetResourceKvpInt('ratingsVer') or 0)
    if BuiltKey == key and All then return end
    BuiltKey, All, ByModel = key, {}, {}
    local list = {}
    for _, c in ipairs(candidates()) do
        if bikes or (c.vtype ~= 'bike' and c.cat ~= 'motorcycles') then list[#list + 1] = c end
    end
    scoreAll(list)
    local rated, missing = {}, 0
    for _, c in ipairs(list) do if c.score then rated[#rated + 1] = c else missing = missing + 1 end end
    local tiers = Config.Tiers
    for ti = 1, #tiers do All[ti] = {} end
    if #rated > 0 then
        -- 성능으로: 낮은 차부터 share 비율만큼 실속형 → 중급 → 하이엔드
        table.sort(rated, function(a, b) if a.score ~= b.score then return a.score < b.score end return a.model < b.model end)
        local total, sum, ti = 0, 0, 1
        for _, t in ipairs(tiers) do total = total + (t.share or 0) end
        for k, c in ipairs(rated) do
            while ti < #tiers and (k - 1) / #rated >= (sum + (tiers[ti].share or 0)) / math.max(total, 0.0001) do sum = sum + (tiers[ti].share or 0) ti = ti + 1 end
            local t = All[ti] t[#t + 1] = c
        end
        if missing > 0 then print(('^3[bnd_dealer] 성능을 안 잰 차 %d대는 빼고 팔아요. 새 차를 넣었으면 관리자가 /dealerrate 를 다시 해 주세요.^7'):format(missing)) end
    else
        -- 아직 안 쟀으면: 차 종류로 등급, 등급 안에서 qb-core 차 값 순서
        for _, c in ipairs(list) do
            for ti, t in ipairs(tiers) do if t.cats and t.cats[c.cat] then local a = All[ti] a[#a + 1] = c break end end
        end
        for ti = 1, #tiers do table.sort(All[ti], function(a, b) if a.base ~= b.base then return a.base < b.base end return a.model < b.model end) end
        print('^3[bnd_dealer] 차 성능을 아직 안 쟀어요. 관리자가 게임 안에서 /dealerrate 를 한 번 해 주세요. (그 전에는 차 종류 · 기본 값으로 등급을 나눠요)^7')
    end
    for ti, t in ipairs(tiers) do
        local arr = All[ti]
        for k, c in ipairs(arr) do
            c.price, c.tier = priceAt(t, k, #arr), ti
            c.catLabel = (t.label or '') .. ' · ' .. (Config.CategoryNames[c.cat] or c.cat)
            ByModel[c.model] = c
        end
        table.sort(arr, function(a, b) return a.model < b.model end)
    end
end

--------------------------------------------------------------------------------
-- 지금 파는 차: 시간 구간(RerollMinutes, 기본 48분)으로 정해지는 랜덤 (재시작해도 그 구간은 같아요) · 등급마다 N대
--   N = /dealercount 로 바꾼 값 (KVP 저장) · 없으면 등급의 count
--------------------------------------------------------------------------------
local Stock = { key = nil, by = {} }   -- by[딜러] = { list, set }

local function tierCount(t)
    local n = GetResourceKvpInt('dailyCount')
    if n and n > 0 then return n end
    return t.count or 4
end

local function period() return math.floor(os.time() / ((Config.RerollMinutes or 48) * 60)) end
local function today() return tostring(period()) end
local function leftMin() local p = (Config.RerollMinutes or 48) * 60 return math.ceil((p - os.time() % p) / 60) end

-- 판매소 순서 고정 (남부 · 북부가 서로 다른 차를 나눠 가져요)
local function dealerIds()
    local ids = {}
    for id in pairs(Config.Dealers) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) return a > b end)   -- south, north
    return ids
end

local function rollStock()
    buildAll()
    local day = today()
    local key = ('%s|%d|%s'):format(day, GetResourceKvpInt('dailyCount') or 0, BuiltKey)
    if Stock.key == key then return Stock end
    local seed = period() * 100 + (GetResourceKvpInt('dailyCount') or 0)
    local st = seed % 2147483647
    local function nextInt(n) st = (st * 48271) % 2147483647 return (st % n) + 1 end
    local ids, by = dealerIds(), {}
    for _, id in ipairs(ids) do by[id] = { list = {}, set = {} } end
    for ti, t in ipairs(Config.Tiers) do
        local pool = {}
        for _, c in ipairs(All[ti] or {}) do pool[#pool + 1] = c end
        for i = #pool, 2, -1 do local j = nextInt(i) pool[i], pool[j] = pool[j], pool[i] end
        local k = 0
        for _, id in ipairs(ids) do
            local mine = by[id]
            for _ = 1, tierCount(t) do
                k = k + 1
                local c = pool[((k - 1) % math.max(#pool, 1)) + 1]   -- 차가 모자라면 처음부터 다시 (겹칠 수 있어요)
                if c and not mine.set[c.model] then mine.list[#mine.list + 1] = c mine.set[c.model] = true end
            end
        end
    end
    for _, id in ipairs(ids) do
        table.sort(by[id].list, function(a, b) if a.price ~= b.price then return a.price < b.price end return a.name < b.name end)
    end
    Stock = { key = key, day = day, by = by }
    print(('[bnd_dealer] 구간 %s 판매 차를 골랐어요. 등급마다 %s대'):format(day, GetResourceKvpInt('dailyCount') > 0 and GetResourceKvpInt('dailyCount') or '4'))
    return Stock
end

QBCore.Functions.CreateCallback('bnd_dealer:server:catalog', function(_, cb, dealerId)
    local s = rollStock()
    local mine = s.by[tostring(dealerId or '')] or { list = {} }
    cb({ day = ('%d분 뒤 바뀌어요'):format(leftMin()), count = #mine.list, cars = mine.list })
end)

-- 관리자 /dealerrate: 그 관리자 게임에서 후보 차 성능을 재서 보내 줘요
QBCore.Commands.Add('dealerrate', '차량 판매소: 차 성능을 재서 등급 · 값 다시 정하기 (관리자)', {}, false, function(src)
    local models = {}
    for _, c in ipairs(candidates()) do models[#models + 1] = c.model end
    TriggerClientEvent('bnd_dealer:client:rate', src, models)
    notify(src, ('차 %d대 성능을 재는 중… (잠깐 걸려요)'):format(#models), 'primary')
end, 'admin')

RegisterNetEvent('bnd_dealer:server:rated', function(data)
    local src = source
    if not QBCore.Functions.HasPermission(src, 'admin') then return end
    if type(data) ~= 'table' then return end
    local known, n = {}, 0
    for _, c in ipairs(candidates()) do known[c.model] = true end
    local new = {}
    for model, r in pairs(data) do
        if known[model] and type(r) == 'table' and (tonumber(r.speed) or 0) > 0 then
            new[model] = { speed = tonumber(r.speed), accel = tonumber(r.accel) or 0, brake = tonumber(r.brake) or 0, grip = tonumber(r.grip) or 0 }
            n = n + 1
        end
    end
    if n == 0 then return notify(src, '성능을 하나도 못 쟀어요.', 'error') end
    Ratings = new
    SetResourceKvp('ratings', json.encode(new))
    SetResourceKvpInt('ratingsVer', (GetResourceKvpInt('ratingsVer') or 0) + 1)
    rollStock()
    local cnt = {}
    for ti, t in ipairs(Config.Tiers) do cnt[#cnt + 1] = ('%s %d'):format(t.label, #(All[ti] or {})) end
    print(('[bnd_dealer] 성능 잼: %d대 · %s'):format(n, table.concat(cnt, ' · ')))
    notify(src, ('%d대 성능을 쟀어요. %s · 오늘 목록도 바뀌었어요.'):format(n, table.concat(cnt, ' · ')), 'success')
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
-- 등급마다 파는 차 수  /dealercount 4
QBCore.Commands.Add('dealercount', '차량 판매소가 등급마다 하루에 파는 차 수 바꾸기 (관리자)', {
    { name = '대수', help = ('1~%d · 0 = 설정 값으로 (지금 값을 보려면 비워 두기)'):format(Config.MaxDailyCount) },
}, false, function(src, args)
    local n = tonumber(args[1])
    if not n then return notify(src, ('지금은 등급마다 %d대를 팔아요. 예: /dealercount 5'):format(tierCount(Config.Tiers[1])), 'primary') end
    n = math.floor(n)
    if n < 0 or n > Config.MaxDailyCount then return notify(src, ('0~%d 사이로 정해 주세요.'):format(Config.MaxDailyCount), 'error') end
    SetResourceKvpInt('dailyCount', n)
    rollStock()
    notify(src, ('이제 등급마다 %d대를 팔아요. 오늘 목록도 바로 바뀌어요.'):format(tierCount(Config.Tiers[1])), 'success')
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
    buildAll()
    local price = ByModel[row.vehicle] and ByModel[row.vehicle].price or tonumber(info.price) or 0   -- 판매소에서 파는 차는 판매소 값 기준
    if GetResourceState('bnd_tuning') == 'started' then   -- + 튜닝 가치 (같은 SellRate 로 쳐 줘요)
        local okV, v = pcall(function() return exports.bnd_tuning:VehicleValue(plate) end)
        if okV and v then price = price + v.tuning end
    end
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

--------------------------------------------------------------------------------
-- 이벤트 선물 (bnd_xmas 등 서버 모드에서만): 판매소에서 파는 차 중 maxPrice 이하 한 대를 랜덤으로 공영 주차장에 넣어 줘요
--   돌려주는 값: { name, model, plate, garage, price } · 줄 차가 없으면 nil
--------------------------------------------------------------------------------
exports('GiveRandomCar', function(src, maxPrice, why)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return nil end
    buildAll()
    local pool = {}
    for _, c in pairs(ByModel) do if c.price <= (tonumber(maxPrice) or 0) then pool[#pool + 1] = c end end
    if #pool == 0 then return nil end
    local car, d = pool[math.random(#pool)], Config.Dealers.south
    local plate = randomPlate()
    if not plate then return nil end
    MySQL.insert.await('INSERT INTO player_vehicles (license, citizenid, vehicle, hash, mods, plate, garage, state) VALUES (?, ?, ?, ?, ?, ?, ?, ?)', {
        P.PlayerData.license, P.PlayerData.citizenid, car.model, tostring(joaat(car.model)), '{}', plate, d.garage, 1,
    })
    print(('[bnd_dealer] %s(%s) 에게 %s 를 줬어요 (%s) · %s'):format(GetPlayerName(src) or src, P.PlayerData.citizenid, car.model, why or '선물', plate))
    return { name = (car.brand .. ' ' .. car.name):gsub('^ ', ''), model = car.model, plate = plate, garage = d.garageName, price = car.price }
end)
