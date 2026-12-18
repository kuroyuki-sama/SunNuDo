local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)


local function notify(src, m, t) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', 5000) end

local function isDriver(P, needDuty)
    local j = P and P.PlayerData.job
    if not j or j.name ~= Config.Job then return false end
    if (j.grade.level or 0) < Config.MinGrade then return false end
    if needDuty and not j.onduty then return false end
    return true
end

-- 내 택시 = bnd_traffic 기지 주차장에서 꺼낸 내 작업차 중 택시 모델 (경찰 · EMS 와 같은 출고 · 반납 방식)
local function isTaxiModelName(name)
    for _, t in ipairs(Config.Models) do if t.model == name then return true end end
    return false
end
local function taxiOf(cid)
    if not cid or GetResourceState('bnd_traffic') ~= 'started' then return nil end
    local ok, c = pcall(function() return exports.bnd_traffic:GetCar(cid) end)
    if not ok or type(c) ~= 'table' or not c.net or not isTaxiModelName(c.model) then return nil end
    return c
end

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
    local c = taxiOf(cid)
    if not c then return end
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
RegisterNetEvent('bnd_taxi:server:meter', function(meters, state, surgeM, surgeOn)
    local src = source
    local startedAt = Trips[src]
    if not startedAt then return end
    local elapsed = math.max(os.time() - startedAt, 1)
    local m = math.max(0, math.min(tonumber(meters) or 0, elapsed * Config.MaxMeterSpeed))
    local s = math.max(0, math.min(tonumber(surgeM) or 0, m))
    setMeter(src, { on = true, fare = BndTaxiFare(m, s), km = m / 1000.0, state = state == 'pause' and 'pause' or 'run', surge = surgeOn == true })
end)

RegisterNetEvent('bnd_taxi:server:endTrip', function(meters, surgeM)
    local src = source
    local startedAt = Trips[src]
    Trips[src] = nil
    if not startedAt then return end

    local P = QBCore.Functions.GetPlayer(src)
    if not isDriver(P, Config.NeedDuty) then return end

    local elapsed = math.max(os.time() - startedAt, 1)
    meters = math.max(0, math.min(tonumber(meters) or 0, elapsed * Config.MaxMeterSpeed))
    local surge = math.max(0, math.min(tonumber(surgeM) or 0, meters))
    local fare = BndTaxiFare(meters, surge)

    notify(src, ('미터 요금은 %s이에요. 요금은 승객과 직접 송금으로 주고받으세요.'):format(won(fare)), 'primary')
    setMeter(src, { on = false, done = true, fare = fare, km = meters / 1000.0, state = 'end' })   -- 손님 화면: 정산 완료
    -- 교통정비공사 MDT 업무 기록 (운행 · 수익)
    if GetResourceState('bnd_phone') == 'started' and meters >= 200 then
        pcall(function() exports.bnd_phone:TrafficStat(src, 'rides', 1) exports.bnd_phone:TrafficStat(src, 'income', fare) end)
    end
    TriggerClientEvent('bnd_taxi:client:result', src, fare, 0, 0)
end)

AddEventHandler('playerDropped', function() Trips[source] = nil end)

-- 미터기를 켜기 전에 서버가 내 택시인지 확인해요
QBCore.Functions.CreateCallback('bnd_taxi:server:checkMeter', function(src, cb, net)
    local P = QBCore.Functions.GetPlayer(src)
    if not isDriver(P, Config.NeedDuty) then return cb(false, '출근한 교통정비공사 직원만 쓸 수 있어요.') end
    local cid = P.PlayerData.citizenid
    local c = taxiOf(cid)
    if not c or c.net ~= net then return cb(false, '내 택시의 운전석에서만 미터기를 켤 수 있어요.') end
    cb(true)
end)