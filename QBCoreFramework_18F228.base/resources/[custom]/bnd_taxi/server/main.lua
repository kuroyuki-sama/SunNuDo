local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Cars = {}   -- [citizenid] = { src, plate, net }

local function notify(src, m, t) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', 5000) end

local function isDriver(P, needDuty)
    local j = P and P.PlayerData.job
    if not j or j.name ~= Config.Job then return false end
    if (j.grade.level or 0) < Config.MinGrade then return false end
    if needDuty and not j.onduty then return false end
    return true
end

local function plateFor(cid)
    local n = 0
    for i = 1, #cid do n = (n * 31 + cid:byte(i)) % 100000 end
    return (Config.PlatePrefix .. ('%05d'):format(n)):sub(1, 8)
end

local function removeCar(cid, why)
    local c = Cars[cid]
    if not c then return end
    Cars[cid] = nil
    if c.net then
        local e = NetworkGetEntityFromNetworkId(c.net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    if why and c.src and GetPlayerName(c.src) then notify(c.src, why, 'error') end
    if c.src then TriggerClientEvent('bnd_taxi:client:myCar', c.src, nil) end
end

-- 택시 꺼내기 (한 사람에 한 대)
QBCore.Functions.CreateCallback('bnd_taxi:server:take', function(src, cb, mi)
    local P = QBCore.Functions.GetPlayer(src)
    if not isDriver(P, Config.NeedDuty) then
        return cb(false, '출근한 교통정비공사 직원만 택시를 꺼낼 수 있어요.')
    end
    local ped = GetPlayerPed(src)
    if ped == 0 or #(GetEntityCoords(ped) - Config.Garage) > 12.0 then
        return cb(false, '택시 차고에서만 꺼낼 수 있어요.')
    end
    local m = Config.Models[tonumber(mi) or 1] or Config.Models[1]
    if not m then return cb(false, '꺼낼 수 있는 택시가 없어요. (config.lua)') end
    local cid = P.PlayerData.citizenid
    if Cars[cid] then removeCar(cid) end
    local plate = plateFor(cid)
    Cars[cid] = { src = src, plate = plate }
    cb(true, plate, m.model)
end)

-- 클라이언트가 택시를 만든 뒤: 키 지급, 주인 표시
RegisterNetEvent('bnd_taxi:server:spawned', function(net)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local cid = P and P.PlayerData.citizenid
    local c = cid and Cars[cid]
    if not c or c.src ~= src or type(net) ~= 'number' then return end
    c.net = net
    CreateThread(function()
        local t = GetGameTimer() + 5000
        local e = NetworkGetEntityFromNetworkId(net)
        while (not e or e == 0 or not DoesEntityExist(e)) and GetGameTimer() < t do
            Wait(100)
            e = NetworkGetEntityFromNetworkId(net)
        end
        if e and e ~= 0 and DoesEntityExist(e) then
            if GetResourceState('qb-vehiclekeys') == 'started' then
                pcall(function() exports['qb-vehiclekeys']:GiveKeys(src, c.plate) end)
            end
            Entity(e).state:set('taxiOwner', cid, true)
            Entity(e).state:set('taxiPlate', c.plate, true)
        end
    end)
    TriggerClientEvent('bnd_taxi:client:myCar', src, net)
end)

-- 반납
RegisterNetEvent('bnd_taxi:server:return', function()
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local cid = P and P.PlayerData.citizenid
    if cid and Cars[cid] then
        removeCar(cid)
        notify(src, '택시를 반납했어요.', 'success')
    end
end)

-- 퇴근하거나 직업이 바뀌면 택시가 사라져요
local function check(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local cid = P.PlayerData.citizenid
    if Cars[cid] and not isDriver(P, Config.NeedDuty) then
        removeCar(cid, '근무가 끝나서 택시를 차고에 반납했어요.')
    end
end
AddEventHandler('QBCore:Server:SetDuty', function(src) check(src) end)
AddEventHandler('QBCore:Server:OnJobUpdate', function(src) check(src) end)

-- 접속을 끊으면 택시도 치워요
AddEventHandler('playerDropped', function()
    local src = source
    for cid, c in pairs(Cars) do
        if c.src == src then removeCar(cid) end
    end
end)

--------------------------------------------------------------------------------
-- 미터기 정산  ·  요금 계산은 fare.lua 의 BndTaxiFare, 금액은 config.lua 의 Config.Fare
--------------------------------------------------------------------------------
local Trips = {}   -- [src] = 미터기를 켠 시각

local function won(n)
    local s = tostring(math.floor(n or 0))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    return r .. '원'
end

-- 현금 먼저, 부족하면 통장에서 (bnd_metro 와 같은 방식)
local function charge(P, amount)
    if (P.PlayerData.money.cash or 0) >= amount then
        return P.Functions.RemoveMoney('cash', amount, 'bnd_taxi-fare')
    end
    if (P.PlayerData.money.bank or 0) >= amount then
        return P.Functions.RemoveMoney('bank', amount, 'bnd_taxi-fare')
    end
    return false
end

-- 손님도 미터기를 볼 수 있게 택시에 값을 붙여요 (Entity 상태 → 탄 사람 화면)
local function setMeter(src, data)
    local P = QBCore.Functions.GetPlayer(src)
    local cid = P and P.PlayerData.citizenid
    local c = cid and Cars[cid]
    if not c or not c.net then return end
    local e = NetworkGetEntityFromNetworkId(c.net)
    if e and e ~= 0 and DoesEntityExist(e) then Entity(e).state:set('taxiMeter', data, true) end
end

RegisterNetEvent('bnd_taxi:server:startTrip', function()
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not isDriver(P, Config.NeedDuty) then return end
    Trips[src] = os.time()
    setMeter(src, { on = true, fare = BndTaxiFare(0), km = 0, state = 'run' })
end)

-- 기사 미터기 값 (1초마다) → 손님 화면
RegisterNetEvent('bnd_taxi:server:meter', function(meters, state)
    local src = source
    local startedAt = Trips[src]
    if not startedAt then return end
    local elapsed = math.max(os.time() - startedAt, 1)
    local m = math.max(0, math.min(tonumber(meters) or 0, elapsed * Config.MaxMeterSpeed))
    setMeter(src, { on = true, fare = BndTaxiFare(m), km = m / 1000.0, state = state == 'pause' and 'pause' or 'run' })
end)

RegisterNetEvent('bnd_taxi:server:endTrip', function(meters, ids)
    local src = source
    local startedAt = Trips[src]
    Trips[src] = nil
    if not startedAt then return end

    local P = QBCore.Functions.GetPlayer(src)
    if not isDriver(P, Config.NeedDuty) then return end
    local cid = P.PlayerData.citizenid
    if not Cars[cid] then return end                  -- 내 택시가 있어야 정산해요

    -- 거리 검증: 켠 시간 동안 갈 수 있는 거리보다 많으면 잘라내요
    local elapsed = math.max(os.time() - startedAt, 1)
    meters = math.max(0, math.min(tonumber(meters) or 0, elapsed * Config.MaxMeterSpeed))
    local fare = BndTaxiFare(meters)

    -- 승객 확인: 실제 접속한 사람 · 기사 근처 · 중복 없음 · 내 택시에 타 있는 사람만
    local driverPed = GetPlayerPed(src)
    local taxi = Cars[cid].net and NetworkGetEntityFromNetworkId(Cars[cid].net) or 0
    local valid, seen = {}, { [src] = true }
    for _, id in ipairs(type(ids) == 'table' and ids or {}) do
        id = tonumber(id)
        if id and not seen[id] and #valid < 6 then
            seen[id] = true
            local pp = QBCore.Functions.GetPlayer(id)
            local ped = GetPlayerPed(id)
            local inTaxi = taxi ~= 0 and DoesEntityExist(taxi) and GetVehiclePedIsIn(ped, false) == taxi
            if pp and ped ~= 0 and inTaxi and #(GetEntityCoords(ped) - GetEntityCoords(driverPed)) <= Config.PassengerRange then
                valid[#valid + 1] = pp
            end
        end
    end

    setMeter(src, { on = false, fare = fare, km = meters / 1000.0, state = 'end' })
    SetTimeout(12000, function()   -- 정산 결과를 잠깐 보여 준 뒤 대기로
        if not Trips[src] then setMeter(src, { on = false, fare = 0, km = 0, state = 'idle' }) end
    end)
    if #valid == 0 then
        notify(src, ('승객이 없어서 요금을 받지 못했어요. (미터 요금 %s)'):format(won(fare)), 'primary')
        TriggerClientEvent('bnd_taxi:client:result', src, fare, 0, 0)
        return
    end

    -- 요금을 승객 수대로 똑같이 나눠요 (나누어떨어지지 않으면 올림)
    local share = math.ceil(fare / #valid)
    local paid = 0
    for _, pp in ipairs(valid) do
        local psrc = pp.PlayerData.source
        if charge(pp, share) then
            paid = paid + share
            notify(psrc, ('택시 요금 %s을 냈어요.'):format(won(share)), 'success')
        else
            notify(psrc, ('택시 요금 %s이 부족해서 내지 못했어요.'):format(won(share)), 'error')
        end
    end

    local pay = math.floor(paid * Config.DriverShare)
    if pay > 0 then P.Functions.AddMoney('cash', pay, 'bnd_taxi-fare') end
    notify(src, ('정산했어요. 받은 요금 %s (승객 %d명)'):format(won(pay), #valid), pay > 0 and 'success' or 'error')
    TriggerClientEvent('bnd_taxi:client:result', src, fare, pay, #valid)
end)

AddEventHandler('playerDropped', function() Trips[source] = nil end)