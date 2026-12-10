local QBCore = exports['qb-core']:GetCoreObject()
local PD = QBCore.Functions.GetPlayerData()
local shown = false     -- 내가 안내 문구를 띄웠는지

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() PD = QBCore.Functions.GetPlayerData() end)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function(j) if PD then PD.job = j end end)
RegisterNetEvent('QBCore:Client:SetDuty', function(d) if PD and PD.job then PD.job.onduty = d end end)
RegisterNetEvent('QBCore:Player:SetPlayerData', function(d) PD = d end)

local function isDriver()
    local j = PD and PD.job
    if not j or j.name ~= Config.Job then return false end
    if (j.grade and j.grade.level or 0) < Config.MinGrade then return false end
    if Config.NeedDuty and not j.onduty then return false end
    return true
end

local function showText(t)
    if shown then return end
    exports['qb-core']:DrawText(t, 'left')
    shown = true
end
local function hideText()
    if not shown then return end
    exports['qb-core']:HideText()
    shown = false
end

--------------------------------------------------------------------------------
-- 미터기 (이동 거리 기준)  ·  요금 계산은 fare.lua 의 BndTaxiFare, 금액은 config.lua 의 Config.Fare
--------------------------------------------------------------------------------
local meter = { on = false, meters = 0.0, last = nil }
local resultUntil = 0   -- 정산 결과를 보여 주는 동안 (이때는 미터기 화면을 덮어쓰지 않아요)

-- 택시는 bnd_traffic 기지 주차장에서 꺼내요 (경찰 · EMS 와 같은 방식). 내가 꺼낸 작업차가 택시면 그게 내 택시예요
local function isTaxiModel(veh)
    local m = GetEntityModel(veh)
    for _, t in ipairs(Config.Models) do if m == GetHashKey(t.model) then return true end end
    return false
end

local function myTaxi()
    if GetResourceState('bnd_traffic') ~= 'started' then return nil end
    local ok, net = pcall(function() return exports.bnd_traffic:MyCar() end)
    if not ok or not net or not NetworkDoesNetworkIdExist(net) then return nil end
    local veh = NetToVeh(net)
    if veh == 0 or not DoesEntityExist(veh) or not isTaxiModel(veh) then return nil end
    return veh
end

local function isDriverSeat(veh) return GetPedInVehicleSeat(veh, -1) == PlayerPedId() end

local lastSync = 0
local function pushMeter(state)
    SendNUIMessage({ action = 'view', mode = 'driver', on = true, fare = BndTaxiFare(meter.meters), km = meter.meters / 1000.0, state = state,
        stopKey = Config.StopKey or 'F10' })
    -- 손님 화면에도 보이게 서버로 (1초마다)
    if GetGameTimer() - lastSync > 1000 then
        lastSync = GetGameTimer()
        TriggerServerEvent('bnd_taxi:server:meter', math.floor(meter.meters), state)
    end
end

-- 택시에 탄 다른 플레이어들의 서버 번호 (운전석 제외)
local function collectPassengers(veh)
    local ids = {}
    local total = GetVehicleModelNumberOfSeats(GetEntityModel(veh))
    for seat = 0, total - 2 do
        local ped = GetPedInVehicleSeat(veh, seat)
        if ped ~= 0 and IsPedAPlayer(ped) then
            local idx = NetworkGetPlayerIndexFromPed(ped)
            if idx and idx ~= -1 then ids[#ids + 1] = GetPlayerServerId(idx) end
        end
    end
    return ids
end

local function startMeter()
    local veh = myTaxi()
    if not veh or not isDriverSeat(veh) then
        return QBCore.Functions.Notify('기지 주차장에서 꺼낸 내 택시의 운전석에서만 미터기를 켤 수 있어요.', 'error')
    end
    meter.on, meter.meters, meter.last = true, 0.0, GetEntityCoords(veh)
    TriggerServerEvent('bnd_taxi:server:startTrip')
    lastSync = 0
    pushMeter('run')

    CreateThread(function()
        while meter.on do
            Wait(250)
            local v = myTaxi()
            if not v then                       -- 택시가 사라짐 (퇴근 · 반납): 정산 없이 끄기
                meter.on = false
                SendNUIMessage({ action = 'view', show = false })
                break
            end
            if isDriverSeat(v) then
                local pos = GetEntityCoords(v)
                if meter.last and GetEntitySpeed(v) > 0.5 then
                    local d = #(pos - meter.last)
                    if d < 100.0 then meter.meters = meter.meters + d end   -- 순간이동 같은 큰 점프는 무시
                end
                meter.last = pos
                pushMeter('run')
            else                                -- 운전석에서 내림: 일시정지
                meter.last = nil
                pushMeter('pause')
            end
        end
    end)
end

local function stopMeter()
    local veh = myTaxi()
    meter.on = false
    local ids = veh and collectPassengers(veh) or {}
    TriggerServerEvent('bnd_taxi:server:endTrip', math.floor(meter.meters), ids)
    resultUntil = GetGameTimer() + 3000
    SendNUIMessage({ action = 'end' })
end

-- 운행 시작 · 운행 정지 키를 따로 (F7 은 파티 창 키라서 안 써요)
RegisterCommand('bnd_taxi_start', function()
    if not isDriver() then
        return QBCore.Functions.Notify('출근한 교통정비공사 직원만 쓸 수 있어요.', 'error')
    end
    if meter.on then return QBCore.Functions.Notify('이미 미터기가 돌아가고 있어요.', 'primary') end
    startMeter()
end, false)
RegisterCommand('bnd_taxi_stop', function()
    if not meter.on then return QBCore.Functions.Notify('미터기가 꺼져 있어요.', 'primary') end
    stopMeter()
end, false)
RegisterKeyMapping('bnd_taxi_start', '택시 미터기 · 운행 시작', 'keyboard', Config.StartKey or 'F6')
RegisterKeyMapping('bnd_taxi_stop', '택시 미터기 · 운행 정지 (정산)', 'keyboard', Config.StopKey or 'F10')

-- 서버가 정산을 끝내면 결과를 화면에 보여줘요
RegisterNetEvent('bnd_taxi:client:result', function(fare, paid, count)
    SendNUIMessage({ action = 'result', fare = fare, paid = paid, count = count })
end)
-- 택시에 타 있는 동안 미터기를 계속 보여 줘요 (기사 · 손님 모두)
--   기사: 내 택시 운전석에 타면 "대기" + 운행 시작 키, 운행 중엔 요금이 올라가요
--   손님: 탄 택시의 미터기(서버가 알려 주는 값)를 그대로 봐요
RegisterNetEvent('bnd_taxi:client:result', function() resultUntil = GetGameTimer() + 6000 end)
CreateThread(function()
    local shownMode = nil
    while true do
        Wait(300)
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        local st = veh ~= 0 and Entity(veh).state or nil
        local isTaxi = st and (st.taxiMeter ~= nil or (st.trafficOwner ~= nil and isTaxiModel(veh)))
        local busyResult = GetGameTimer() < resultUntil
        if meter.on then
            shownMode = 'driver'          -- 운행 중: 미터기 스레드가 그려요 (내려도 일시정지로 보여요)
        elseif busyResult then
            -- 정산 결과를 보여 주는 중
        elseif isTaxi and veh == myTaxi() and isDriverSeat(veh) then
            SendNUIMessage({ action = 'view', mode = 'driver', on = false, fare = 0, km = 0, state = 'idle', startKey = Config.StartKey or 'F6' })
            shownMode = 'driver'
        elseif isTaxi then
            local m = st.taxiMeter or {}
            SendNUIMessage({ action = 'view', mode = 'passenger', on = m.on == true, fare = m.fare or 0, km = m.km or 0,
                state = m.on and (m.state or 'run') or (m.state == 'end' and 'end' or 'idle'), paid = m.paid })
            shownMode = 'passenger'
        elseif shownMode then
            SendNUIMessage({ action = 'view', show = false })
            shownMode = nil
        end
    end
end)
