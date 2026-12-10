local QBCore = exports['qb-core']:GetCoreObject()
local PD = QBCore.Functions.GetPlayerData()
local myCar = nil       -- 내 렉카 네트워크 번호
local busy = false      -- 수리 중
local atGarage = false  -- 차고 바로 앞 (이때는 수리 안내를 숨겨요)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() PD = QBCore.Functions.GetPlayerData() end)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function(j) if PD then PD.job = j end end)
RegisterNetEvent('QBCore:Client:SetDuty', function(d) if PD and PD.job then PD.job.onduty = d end end)
RegisterNetEvent('QBCore:Player:SetPlayerData', function(d) PD = d end)
RegisterNetEvent('bnd_mechanic:client:myCar', function(net) myCar = net end)

local function isMechanic()
    local j = PD and PD.job
    if not j or j.name ~= Config.Job then return false end
    if (j.grade and j.grade.level or 0) < Config.MinGrade then return false end
    if Config.NeedDuty and not j.onduty then return false end
    return true
end

local function won(n)
    local s = tostring(math.floor(n or 0))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    return r .. '원'
end

-- 안내 문구: 차고와 수리 안내가 서로 지우지 않게 이름표(tag)를 붙여요
local shownTag, shownText
local function showText(tag, t)
    if shownTag == tag and shownText == t then return end
    exports['qb-core']:DrawText(t, 'left')
    shownTag, shownText = tag, t
end
local function hideText(tag)
    if shownTag ~= tag then return end
    exports['qb-core']:HideText()
    shownTag, shownText = nil, nil
end

--------------------------------------------------------------------------------
-- 렉카 차고
--------------------------------------------------------------------------------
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
    QBCore.Functions.TriggerCallback('bnd_mechanic:server:take', function(ok, plate, model)
        if not ok then return QBCore.Functions.Notify(plate or '렉카를 꺼낼 수 없어요.', 'error') end
        local hash = joaat(model)
        RequestModel(hash)
        local t = GetGameTimer() + 5000
        while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(50) end
        if not HasModelLoaded(hash) then return QBCore.Functions.Notify('차 모델을 불러오지 못했어요.', 'error') end
        local s = Config.Spawn
        local veh = CreateVehicle(hash, s.x, s.y, s.z, s.w, true, false)
        SetVehicleNumberPlateText(veh, plate)
        SetVehicleDoorsLocked(veh, 1)
        SetVehicleOnGroundProperly(veh)
        if GetResourceState('bnd_fuel') == 'started' then
            pcall(function() exports['bnd_fuel']:SetFuel(veh, 100) end)
        end
        TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
        TriggerServerEvent('bnd_mechanic:server:spawned', NetworkGetNetworkIdFromEntity(veh))
        SetModelAsNoLongerNeeded(hash)
    end, 1)
end

CreateThread(function()
    while true do
        local wait = 1000
        atGarage = false
        if isMechanic() then
            local d = #(GetEntityCoords(PlayerPedId()) - Config.Garage)
            if d < 20.0 then
                wait = 0
                local c = Config.MarkerColor
                DrawMarker(27, Config.Garage.x, Config.Garage.y, Config.Garage.z - 0.97, 0, 0, 0, 0, 0, 0,
                    2.4, 2.4, 1.0, c[1], c[2], c[3], 140, false, false, 2, true, nil, nil, false)
                if d < 3.0 then
                    atGarage = true
                    local back = inMyCar()
                    showText('garage', back and '[E] 렉카 반납' or '[E] 렉카 꺼내기')
                    if IsControlJustReleased(0, 38) then
                        if back then TriggerServerEvent('bnd_mechanic:server:return') else takeCar() end
                    end
                else
                    hideText('garage')
                end
            else
                hideText('garage')
            end
        else
            hideText('garage')
        end
        Wait(wait)
    end
end)

--------------------------------------------------------------------------------
-- 내 렉카가 아니면 운전석에 못 타요 (bnd_traffic 작업차와 같은 규칙)
--------------------------------------------------------------------------------
local lastWarn = 0
local function warn(m)
    if GetGameTimer() - lastWarn < 3000 then return end
    lastWarn = GetGameTimer()
    QBCore.Functions.Notify(m, 'error')
end

local function blocked(veh)
    local owner = Entity(veh).state.mechanicOwner
    if not owner then return nil end
    if Config.OwnerOnlyDrive and owner ~= PD.citizenid then
        return '다른 수리기사에게 지급된 렉카예요. 운전석에는 탈 수 없어요.'
    end
    if owner == PD.citizenid and Config.NeedDuty and not isMechanic() then
        return '근무할 때만 쓸 수 있는 렉카예요.'
    end
    return nil
end

CreateThread(function()
    while true do
        local sleep = 400
        local ped = PlayerPedId()
        local trying = GetVehiclePedIsTryingToEnter(ped)
        if trying ~= 0 and GetSeatPedIsTryingToEnter(ped) == -1 then
            sleep = 0
            local why = blocked(trying)
            if why then ClearPedTasks(ped) warn(why) end
        end
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
            local why = blocked(veh)
            if why then
                SetVehicleEngineOn(veh, false, true, true)
                TaskLeaveVehicle(ped, veh, 0)
                warn(why)
                sleep = 1500
            end
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 수리  ·  수리비 계산은 price.lua 의 BndMechanicCost, 금액은 config.lua 의 Config.Cost
--------------------------------------------------------------------------------
local target, targetCost = nil, 0

-- 터진 타이어 수 (0 앞왼쪽 · 1 앞오른쪽 · 4 뒤왼쪽 · 5 뒤오른쪽)
local function burstTires(veh)
    local n = 0
    for _, i in ipairs({ 0, 1, 4, 5 }) do
        if IsVehicleTyreBurst(veh, i, false) then n = n + 1 end
    end
    return n
end

local function costOf(veh)
    return BndMechanicCost(GetVehicleEngineHealth(veh), GetVehicleBodyHealth(veh), burstTires(veh))
end

local function fixVehicle(veh)
    local t = GetGameTimer() + 1500
    NetworkRequestControlOfEntity(veh)
    while not NetworkHasControlOfEntity(veh) and GetGameTimer() < t do
        Wait(50)
        NetworkRequestControlOfEntity(veh)
    end
    SetVehicleFixed(veh)               -- 타이어 · 유리 · 차체 모두 복구
    SetVehicleDeformationFixed(veh)
    SetVehicleEngineHealth(veh, 1000.0)
    SetVehicleBodyHealth(veh, 1000.0)
    SetVehiclePetrolTankHealth(veh, 1000.0)
    SetVehicleUndriveable(veh, false)
end

local function startRepair(veh)
    if busy then return end
    if not NetworkGetEntityIsNetworked(veh) then
        return QBCore.Functions.Notify('이 차는 수리할 수 없어요.', 'error')
    end
    busy = true
    hideText('repair')
    local ped = PlayerPedId()
    local tires = burstTires(veh)
    local net = NetworkGetNetworkIdFromEntity(veh)

    TaskTurnPedToFaceEntity(ped, veh, 800)
    Wait(800)
    SetVehicleDoorOpen(veh, 4, false, false)                      -- 보닛 열기
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_VEHICLE_MECHANIC', 0, true)

    QBCore.Functions.Progressbar('bnd_mech_repair', '차량 수리 중...', Config.RepairSeconds * 1000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, {}, {}, {}, function()   -- 끝까지 마침
        ClearPedTasks(ped)
        QBCore.Functions.TriggerCallback('bnd_mechanic:server:repair', function(ok, a, b)
            if DoesEntityExist(veh) then SetVehicleDoorShut(veh, 4, false) end
            if not ok then
                busy = false
                return QBCore.Functions.Notify(a or '수리하지 못했어요.', 'error')
            end
            if DoesEntityExist(veh) then fixVehicle(veh) end
            if (b or 0) > 0 then
                QBCore.Functions.Notify(('수리를 마쳤어요. 받은 수리비 %s'):format(won(b)), 'success')
            else
                QBCore.Functions.Notify('수리를 마쳤어요. (손님이 없어서 무료 수리)', 'success')
            end
            busy = false
        end, net, tires)
    end, function()             -- 중간에 취소
        ClearPedTasks(ped)
        if DoesEntityExist(veh) then SetVehicleDoorShut(veh, 4, false) end
        busy = false
    end)
end

-- 느린 검사 (0.5초마다): 수리할 차가 근처에 있는지, 예상 수리비는 얼마인지
CreateThread(function()
    while true do
        local t, c = nil, 0
        local ped = PlayerPedId()
        if isMechanic() and not busy and not atGarage and not IsPedInAnyVehicle(ped, false) then
            local veh = GetClosestVehicle(GetEntityCoords(ped), Config.RepairRange, 0, 71)
            if veh ~= 0 and DoesEntityExist(veh) then
                local cost = costOf(veh)
                if cost > 0 then t, c = veh, cost end
            end
        end
        target, targetCost = t, c
        if t then
            showText('repair', ('[E] 차량 수리 (예상 %s)'):format(won(c)))
        else
            hideText('repair')
        end
        Wait(500)
    end
end)

-- 빠른 검사: 수리할 차가 있을 때만 키를 확인해요
CreateThread(function()
    while true do
        if target and not busy then
            if IsControlJustReleased(0, Config.RepairControl) then startRepair(target) end
            Wait(0)
        else
            Wait(300)
        end
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    hideText('repair')
    hideText('garage')
end)

--------------------------------------------------------------------------------
-- 견인  ·  견인비 계산은 price.lua 의 BndTowCost, 금액은 config.lua 의 Config.TowFee
--------------------------------------------------------------------------------
local tow = { veh = nil, net = nil, meters = 0.0, last = nil }
local towCandidate = nil

local function myTruck()
    if not myCar or not NetworkDoesNetworkIdExist(myCar) then return nil end
    local v = NetToVeh(myCar)
    if v == 0 or not DoesEntityExist(v) then return nil end
    return v
end

local function isTowModel(veh)
    local m = GetEntityModel(veh)
    for _, name in ipairs(Config.TowModels) do
        if m == joaat(name) then return true end
    end
    return false
end

-- 내 렉카를 운전석에서 몰고 있을 때만 (근무 중)
local function drivingMyTruck()
    if not isMechanic() then return nil end
    local truck = myTruck()
    if not truck or not isTowModel(truck) then return nil end
    if GetPedInVehicleSeat(truck, -1) ~= PlayerPedId() then return nil end
    return truck
end

local function hasPlayerInside(veh)
    local total = GetVehicleModelNumberOfSeats(GetEntityModel(veh))
    for seat = -1, total - 2 do
        local ped = GetPedInVehicleSeat(veh, seat)
        if ped ~= 0 and IsPedAPlayer(ped) then return true end
    end
    return false
end

-- 렉카 뒤쪽에서 걸 수 있는 빈 차 찾기
local function findHookTarget(truck)
    local pt = GetOffsetFromEntityInWorldCoords(truck, 0.0, -Config.TowBehind, 0.0)
    local veh = GetClosestVehicle(pt.x, pt.y, pt.z, Config.TowRange, 0, 71)
    if veh == 0 or veh == truck or not DoesEntityExist(veh) then return nil end
    if hasPlayerInside(veh) then return nil end
    if not NetworkGetEntityIsNetworked(veh) then return nil end
    return veh
end

local function hookTow(truck, target)
    local net = NetworkGetNetworkIdFromEntity(target)
    QBCore.Functions.TriggerCallback('bnd_mechanic:server:towStart', function(ok, msg)
        if not ok then return QBCore.Functions.Notify(msg or '견인할 수 없어요.', 'error') end

        local t = GetGameTimer() + 1500
        NetworkRequestControlOfEntity(target)
        while not NetworkHasControlOfEntity(target) and GetGameTimer() < t do
            Wait(50)
            NetworkRequestControlOfEntity(target)
        end
        AttachVehicleToTowTruck(truck, target, Config.TowAttachRear, 0.0, 0.0, 0.0)
        Wait(600)

        if not IsVehicleAttachedToTowTruck(truck, target) then
            TriggerServerEvent('bnd_mechanic:server:towCancel')
            return QBCore.Functions.Notify('차를 걸지 못했어요. 렉카 뒤에 더 가깝게 대보세요.', 'error')
        end
        tow.veh, tow.net, tow.meters, tow.last = target, net, 0.0, GetEntityCoords(target)
        QBCore.Functions.Notify('차량을 렉카에 걸었어요.', 'success')
    end, net)
end

local function releaseTow(lost)
    local veh, net, meters = tow.veh, tow.net, tow.meters
    if not veh then return end
    tow.veh, tow.net, tow.last = nil, nil, nil
    local truck = myTruck()
    if truck and DoesEntityExist(veh) then DetachVehicleFromTowTruck(truck, veh) end
    TriggerServerEvent('bnd_mechanic:server:towEnd', net, math.floor(meters))
    if lost then
        QBCore.Functions.Notify('견인이 풀렸어요. 지금까지 옮긴 거리로 정산할게요.', 'primary')
    end
end

-- 견인 중 이동 거리 쌓기 + 걸린 차가 빠졌는지 확인
CreateThread(function()
    while true do
        if tow.veh then
            local truck = myTruck()
            if not truck or not DoesEntityExist(tow.veh) then      -- 렉카나 차가 사라짐: 정산 없이 취소
                tow.veh, tow.net, tow.last = nil, nil, nil
                TriggerServerEvent('bnd_mechanic:server:towCancel')
            else
                local pos = GetEntityCoords(tow.veh)
                if tow.last then
                    local d = #(pos - tow.last)
                    if d > 0.3 and d < 100.0 then tow.meters = tow.meters + d end   -- 떨림 · 순간이동 무시
                end
                tow.last = pos
                if not IsVehicleAttachedToTowTruck(truck, tow.veh) then
                    releaseTow(true)                                -- 저절로 빠짐: 거기까지 정산
                end
            end
            Wait(250)
        else
            Wait(500)
        end
    end
end)

-- 안내 문구 (0.4초마다)
CreateThread(function()
    while true do
        towCandidate = nil
        local truck = drivingMyTruck()
        if truck and not atGarage then
            if tow.veh then
                showText('tow', ('[%s] 견인 풀기 · 정산'):format(Config.TowKey))
            else
                local t = findHookTarget(truck)
                if t then
                    towCandidate = t
                    showText('tow', ('[%s] 차량 견인 걸기'):format(Config.TowKey))
                else
                    hideText('tow')
                end
            end
        else
            hideText('tow')
        end
        Wait(400)
    end
end)

RegisterCommand('bnd_mechanic_tow', function()
    local truck = drivingMyTruck()
    if not truck then
        return QBCore.Functions.Notify('내 렉카의 운전석에서만 쓸 수 있어요.', 'error')
    end
    if tow.veh then return releaseTow(false) end
    if not towCandidate or not DoesEntityExist(towCandidate) then
        return QBCore.Functions.Notify('렉카 바로 뒤에 걸 수 있는 차가 없어요.', 'error')
    end
    hookTow(truck, towCandidate)
end, false)
RegisterKeyMapping('bnd_mechanic_tow', '렉카 견인 걸기/풀기', 'keyboard', Config.TowKey)