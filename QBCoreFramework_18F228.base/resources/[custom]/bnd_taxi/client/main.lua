local QBCore = exports['qb-core']:GetCoreObject()
local PD = QBCore.Functions.GetPlayerData()
local myCar = nil       -- 내 택시 네트워크 번호
local shown = false     -- 내가 안내 문구를 띄웠는지

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() PD = QBCore.Functions.GetPlayerData() end)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function(j) if PD then PD.job = j end end)
RegisterNetEvent('QBCore:Client:SetDuty', function(d) if PD and PD.job then PD.job.onduty = d end end)
RegisterNetEvent('QBCore:Player:SetPlayerData', function(d) PD = d end)
RegisterNetEvent('bnd_taxi:client:myCar', function(net) myCar = net end)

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

-- 지도 표시 (직원에게만)
CreateThread(function()
    local blip
    while true do
        local want = PD and PD.job and PD.job.name == Config.Job
        if want and not blip then
            local b = Config.Blip
            blip = AddBlipForCoord(Config.Garage.x, Config.Garage.y, Config.Garage.z)
            SetBlipSprite(blip, b.sprite) SetBlipColour(blip, b.colour) SetBlipScale(blip, b.scale)
            SetBlipAsShortRange(blip, true)
            BeginTextCommandSetBlipName('STRING') AddTextComponentString(b.name) EndTextCommandSetBlipName(blip)
        elseif not want and blip then
            RemoveBlip(blip) blip = nil
        end
        Wait(3000)
    end
end)

local function inMyCar()
    if not myCar or not NetworkDoesNetworkIdExist(myCar) then return false end
    local veh = NetToVeh(myCar)
    return veh ~= 0 and GetVehiclePedIsIn(PlayerPedId(), false) == veh
end

local function takeCar()
    QBCore.Functions.TriggerCallback('bnd_taxi:server:take', function(ok, plate, model)
        if not ok then return QBCore.Functions.Notify(plate or '택시를 꺼낼 수 없어요.', 'error') end
        local hash = joaat(model)
        RequestModel(hash)
        local t = GetGameTimer() + 5000
        while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(50) end
        if not HasModelLoaded(hash) then return QBCore.Functions.Notify('택시 모델을 불러오지 못했어요.', 'error') end
        local s = Config.Spawn
        local veh = CreateVehicle(hash, s.x, s.y, s.z, s.w, true, false)
        SetVehicleNumberPlateText(veh, plate)
        SetVehicleDoorsLocked(veh, 1)
        SetVehicleOnGroundProperly(veh)
        if GetResourceState('bnd_fuel') == 'started' then
            pcall(function() exports['bnd_fuel']:SetFuel(veh, 100) end)
        end
        TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
        TriggerServerEvent('bnd_taxi:server:spawned', NetworkGetNetworkIdFromEntity(veh))
        SetModelAsNoLongerNeeded(hash)
    end, 1)
end

-- 차고 앞: 바닥 표시 + E 로 꺼내기/반납
CreateThread(function()
    while true do
        local wait = 1000
        if isDriver() then
            local d = #(GetEntityCoords(PlayerPedId()) - Config.Garage)
            if d < 20.0 then
                wait = 0
                local c = Config.MarkerColor
                DrawMarker(27, Config.Garage.x, Config.Garage.y, Config.Garage.z - 0.97, 0, 0, 0, 0, 0, 0,
                    2.4, 2.4, 1.0, c[1], c[2], c[3], 140, false, false, 2, true, nil, nil, false)
                if d < 3.0 then
                    local back = inMyCar()
                    showText(back and '[E] 택시 반납' or '[E] 택시 꺼내기')
                    if IsControlJustReleased(0, 38) then
                        if back then TriggerServerEvent('bnd_taxi:server:return') else takeCar() end
                    end
                else
                    hideText()
                end
            else
                hideText()
            end
        else
            hideText()
        end
        Wait(wait)
    end
end)

--------------------------------------------------------------------------------
-- 미터기 (이동 거리 기준)  ·  요금 계산은 fare.lua 의 BndTaxiFare, 금액은 config.lua 의 Config.Fare
--------------------------------------------------------------------------------
local meter = { on = false, meters = 0.0, last = nil }
local resultUntil = 0   -- 정산 결과를 보여 주는 동안 (이때는 미터기 화면을 덮어쓰지 않아요)

local function myTaxi()
    if not myCar or not NetworkDoesNetworkIdExist(myCar) then return nil end
    local veh = NetToVeh(myCar)
    if veh == 0 or not DoesEntityExist(veh) then return nil end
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
        return QBCore.Functions.Notify('내 택시의 운전석에서만 미터기를 켤 수 있어요.', 'error')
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
        local isTaxi = st and st.taxiOwner ~= nil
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
