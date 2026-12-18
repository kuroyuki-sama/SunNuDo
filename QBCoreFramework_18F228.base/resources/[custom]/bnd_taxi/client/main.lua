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
-- 미터기 (이동 거리 기준 · 0번 키로 할증) · 자동정산 없음 (송금은 플레이어끼리)
--------------------------------------------------------------------------------
local meter = { on = false, meters = 0.0, surgeM = 0.0, surge = false, last = nil, veh = nil }

-- 내가 지금 운전석에 앉은 내 택시인지 (차량의 소유자 표시로 확인해요)
local function myDrivenTaxi()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or not DoesEntityExist(veh) then return nil end
    if GetPedInVehicleSeat(veh, -1) ~= ped then return nil end
    if not PD or not PD.citizenid then return nil end
    if Entity(veh).state.taxiOwner ~= PD.citizenid then return nil end
    return veh
end

local function pushMeter(state)
    SendNUIMessage({
        action = 'update',
        fare = BndTaxiFare(meter.meters, meter.surgeM),
        km = meter.meters / 1000.0,
        state = state,
        surge = meter.surge,
    })
end

local function startMeter()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then
        return QBCore.Functions.Notify('내 택시의 운전석에서만 미터기를 켤 수 있어요.', 'error')
    end
    local net = NetworkGetNetworkIdFromEntity(veh)

    QBCore.Functions.TriggerCallback('bnd_taxi:server:checkMeter', function(ok, msg)
        if not ok then return QBCore.Functions.Notify(msg or '미터기를 켤 수 없어요.', 'error') end

        meter.on, meter.meters, meter.surgeM, meter.surge = true, 0.0, 0.0, false
        meter.last, meter.veh = GetEntityCoords(veh), veh
        TriggerServerEvent('bnd_taxi:server:startTrip')
        SendNUIMessage({ action = 'show' })
        pushMeter('run')

        CreateThread(function()
            local lastSync = 0
            while meter.on do
                Wait(250)
                -- 손님 화면에도 보이게 1초마다 서버로 (택시에 붙여서 탄 사람들이 봐요)
                if GetGameTimer() - lastSync > 1000 then
                    lastSync = GetGameTimer()
                    TriggerServerEvent('bnd_taxi:server:meter', math.floor(meter.meters), meter.last and 'run' or 'pause', math.floor(meter.surgeM), meter.surge)
                end
                local v = meter.veh
                if not v or not DoesEntityExist(v) then
                    meter.on = false
                    SendNUIMessage({ action = 'hide' })
                    break
                end
                if GetPedInVehicleSeat(v, -1) == PlayerPedId() then
                    local pos = GetEntityCoords(v)
                    if meter.last and GetEntitySpeed(v) > 0.5 then
                        local d = #(pos - meter.last)
                        if d < 100.0 then
                            meter.meters = meter.meters + d
                            if meter.surge then meter.surgeM = meter.surgeM + d end
                        end
                    end
                    meter.last = pos
                    pushMeter('run')
                else
                    meter.last = nil
                    pushMeter('pause')
                end
            end
        end)
    end, net)
end

local function stopMeter()
    meter.on = false
    meter.surge = false
    TriggerServerEvent('bnd_taxi:server:endTrip', math.floor(meter.meters), math.floor(meter.surgeM))
    SendNUIMessage({ action = 'end' })
    meter.veh = nil
end

RegisterCommand('bnd_taxi_start', function()
    if not isDriver() then
        return QBCore.Functions.Notify('출근한 교통정비공사 직원만 쓸 수 있어요.', 'error')
    end
    if not meter.on then startMeter() end
end, false)
RegisterKeyMapping('bnd_taxi_start', '택시 미터기 시작', 'keyboard', Config.StartKey)

RegisterCommand('bnd_taxi_stop', function()
    if meter.on then stopMeter() end
end, false)
RegisterKeyMapping('bnd_taxi_stop', '택시 미터기 정지·정산', 'keyboard', Config.StopKey)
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

--------------------------------------------------------------------------------
-- 손님: 택시에 타면 기사 미터기가 내 화면에도 보여요 (택시에 붙은 taxiMeter 값)
--------------------------------------------------------------------------------
CreateThread(function()
    local showing = false
    while true do
        local sleep = 1000
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        local m = nil
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) ~= ped and not meter.on then
            m = Entity(veh).state.taxiMeter
        end
        if m and m.on then
            sleep = 300
            if not showing then
                showing = true
                SendNUIMessage({ action = 'show' })
            end
            SendNUIMessage({ action = 'update', fare = m.fare or 0, km = m.km or 0, state = m.state or 'run', surge = m.surge == true })
        elseif showing then
            showing = false
            if m and m.done then
                SendNUIMessage({ action = 'result', fare = m.fare or 0, paid = 0, count = 0 })
            else
                SendNUIMessage({ action = 'hide' })
            end
        end
        Wait(sleep)
    end
end)
