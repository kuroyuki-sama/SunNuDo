-- 선누도 수리기사 (교통정비공사)
--   · 작업차(픽업트럭)는 bnd_traffic 기지 주차장에서 꺼내고 반납해요 (경찰 · EMS 와 같은 방식)
--   · 휴대폰 서비스 앱으로 '차량 수리' 호출을 받아 가서, 망가진 차 옆에서 E 로 수리하면 수리비를 받아요
local QBCore = exports['qb-core']:GetCoreObject()
local PD = QBCore.Functions.GetPlayerData()
local busy = false      -- 수리 중
local atGarage = false  -- (작업차는 bnd_traffic 기지 주차장에서 꺼내요)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() PD = QBCore.Functions.GetPlayerData() end)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function(j) if PD then PD.job = j end end)
RegisterNetEvent('QBCore:Client:SetDuty', function(d) if PD and PD.job then PD.job.onduty = d end end)
RegisterNetEvent('QBCore:Player:SetPlayerData', function(d) PD = d end)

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

-- 안내 문구 (이름표(tag)를 붙여서 다른 안내를 지우지 않게)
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
-- 수리  ·  수리비 계산은 price.lua 의 BndMechanicCost, 금액은 config.lua 의 Config.Cost
--------------------------------------------------------------------------------
local target, targetCost = nil, 0

-- 터진 타이어 수 (0 앞왼쪽 · 1 앞오른쪽 · 4 뒤왼쪽 · 5 뒤오른쪽)
local function burstTires(veh)
    local n = 0
    local off = Entity(veh).state.tiresOff or {}   -- 빠진 바퀴도 타이어 값으로 쳐요 (bnd_salvage)
    for _, i in ipairs({ 0, 1, 4, 5 }) do
        if off[tostring(i)] or IsVehicleTyreBurst(veh, i, false) then n = n + 1 end
    end
    return n
end

local function costOf(veh)
    return BndMechanicCost(GetVehicleEngineHealth(veh), GetVehicleBodyHealth(veh), burstTires(veh), GetEntityModel(veh))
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
    if Entity(veh).state.tiresOff then Entity(veh).state:set('tiresOff', nil, true) end   -- 빠진 바퀴도 새로 달았어요
end

-- 서버가 '이 차 주인 게임이니 고쳐 줘' 할 때 (수리 기사가 아닌 운전자 쪽)
RegisterNetEvent('bnd_mechanic:client:fix', function(net)
    local veh = NetworkDoesNetworkIdExist(net) and NetworkGetEntityFromNetworkId(net) or 0
    if veh ~= 0 and DoesEntityExist(veh) then fixVehicle(veh) end
end)

local function startRepair(veh, total, customer)
    if busy then return end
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
        QBCore.Functions.TriggerCallback('bnd_mechanic:server:repair', function(ok, a, who)
            if DoesEntityExist(veh) then SetVehicleDoorShut(veh, 4, false) end
            if not ok then
                busy = false
                return QBCore.Functions.Notify(a or '수리하지 못했어요.', 'error')
            end
            if DoesEntityExist(veh) then fixVehicle(veh) end
            if who then
                QBCore.Functions.Notify(('수리를 마쳤어요. %s 님에게 견적 금액 %s을 송금받으세요. (손님에게 안내 문자를 보냈어요)'):format(who, won(a)), 'success', 10000)
            else
                QBCore.Functions.Notify('수리를 마쳤어요. (손님이 없어서 수리비를 받을 사람이 없어요)', 'primary')
            end
            busy = false
        end, net, tires)
    end, function()             -- 중간에 취소
        ClearPedTasks(ped)
        if DoesEntityExist(veh) then SetVehicleDoorShut(veh, 4, false) end
        busy = false
    end)
end

-- [E] 견적 내기 → 견적서 → '이 견적으로 수리'
local function openQuote(veh)
    if busy then return end
    if not NetworkGetEntityIsNetworked(veh) then
        return QBCore.Functions.Notify('이 차는 수리할 수 없어요.', 'error')
    end
    busy = true
    local net = NetworkGetNetworkIdFromEntity(veh)
    QBCore.Functions.TriggerCallback('bnd_mechanic:server:quote', function(ok, q)
        busy = false
        if not ok then return QBCore.Functions.Notify(q or '견적을 낼 수 없어요.', 'error') end
        local lines = {
            ('엔진 (상태 %d%%)  %s'):format(q.engineHp, won(q.engine)),
            ('차체 (상태 %d%%)  %s'):format(q.bodyHp, won(q.body)),
            ('타이어 %d개  %s'):format(q.tires, won(q.tire)),
            ('출장비  %s'):format(won(q.base)),
            '',
            ('합계  %s'):format(won(q.total)),
            q.customer and ('손님: %s · 견적은 나만 봐요 (금액은 직접 안내)'):format(q.customer) or '손님 없음 · 수리해도 수리비를 받을 사람이 없어요',
            '수리가 끝나면 손님에게 송금 안내 문자가 가요. (금액은 안 적혀요)',
        }
        exports.bnd_npc:Talk({ name = '견적 스캐너', text = table.concat(lines, '\n'), options = {
            { id = 'fix', label = '이 견적으로 수리하기', icon = 'job' },
            { id = 'exit', label = '닫기', icon = 'exit' },
        } }, function(id)
            if id == 'fix' and DoesEntityExist(veh) then startRepair(veh, q.total, q.customer) end
        end)
    end, net, burstTires(veh))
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
            showText('repair', '수리할 차 · 가방에서 견적 스캐너를 사용하세요')
        else
            hideText('repair')
        end
        Wait(500)
    end
end)

-- 견적 스캐너 사용 (E 대신): 가까운 수리할 차 견적
RegisterNetEvent('bnd_mechanic:client:scan', function()
    if busy or IsPedInAnyVehicle(PlayerPedId(), false) then return end
    if not target then return QBCore.Functions.Notify('스캔할 차가 없어요. 고장 난 차 옆에서 써 주세요.', 'error') end
    openQuote(target)
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    hideText('repair')
end)

