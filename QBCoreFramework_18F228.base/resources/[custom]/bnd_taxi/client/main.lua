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
-- 미터기 (이동 거리 기준 · 0번 키로 할증)  ·  요금 계산은 fare.lua 의 BndTaxiFare
--------------------------------------------------------------------------------
local meter = { on = false, meters = 0.0, surgeM = 0.0, surge = false, last = nil }

local function myTaxi()
    if not myCar or not NetworkDoesNetworkIdExist(myCar) then return nil end
    local veh = NetToVeh(myCar)
    if veh == 0 or not DoesEntityExist(veh) then return nil end
    return veh
end

local function isDriverSeat(veh) return GetPedInVehicleSeat(veh, -1) == PlayerPedId() end

local function pushMeter(state)
    SendNUIMessage({
        action = 'update',
        fare = BndTaxiFare(meter.meters, meter.surgeM),
        km = meter.meters / 1000.0,
        state = state,
        surge = meter.surge,
    })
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
        return QBCore.Functions.Notify('내 택시의 운전석에서만 미터기를 켤 수 있어요.', 'error')
    end
    meter.on, meter.meters, meter.surgeM, meter.surge = true, 0.0, 0.0, false
    meter.last = GetEntityCoords(veh)
    TriggerServerEvent('bnd_taxi:server:startTrip')
    SendNUIMessage({ action = 'show' })
    pushMeter('run')

    CreateThread(function()
        while meter.on do
            Wait(250)
            local v = myTaxi()
            if not v then                       -- 택시가 사라짐 (퇴근 · 반납): 정산 없이 끄기
                meter.on = false
                SendNUIMessage({ action = 'hide' })
                break
            end
            if isDriverSeat(v) then
                local pos = GetEntityCoords(v)
                if meter.last and GetEntitySpeed(v) > 0.5 then
                    local d = #(pos - meter.last)
                    if d < 100.0 then                       -- 순간이동 같은 큰 점프는 무시
                        meter.meters = meter.meters + d
                        if meter.surge then meter.surgeM = meter.surgeM + d end
                    end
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
    meter.surge = false
    local ids = veh and collectPassengers(veh) or {}
    TriggerServerEvent('bnd_taxi:server:endTrip', math.floor(meter.meters), ids, math.floor(meter.surgeM))
    SendNUIMessage({ action = 'end' })
end

RegisterCommand('bnd_taxi_meter', function()
    if not isDriver() then
        return QBCore.Functions.Notify('출근한 교통정비공사 직원만 쓸 수 있어요.', 'error')
    end
    if meter.on then stopMeter() else startMeter() end
end, false)
RegisterKeyMapping('bnd_taxi_meter', '택시 미터기 켜기/끄기', 'keyboard', Config.MeterKey)

-- 0번 키: 미터기가 켜져 있을 때만 할증 켜기/끄기
RegisterCommand('bnd_taxi_surge', function()
    if not meter.on then return end
    meter.surge = not meter.surge
    pushMeter(meter.last and 'run' or 'pause')
    QBCore.Functions.Notify(meter.surge and '할증을 켰어요. (+20%)' or '할증을 껐어요.', 'primary')
end, false)
RegisterKeyMapping('bnd_taxi_surge', '택시 할증 켜기/끄기', 'keyboard', Config.SurgeKey)

-- 서버가 정산을 끝내면 결과를 화면에 보여줘요
RegisterNetEvent('bnd_taxi:client:result', function(fare, paid, count)
    SendNUIMessage({ action = 'result', fare = fare, paid = paid, count = count })
end)