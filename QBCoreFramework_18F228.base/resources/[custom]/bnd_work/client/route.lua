-- 차량 운행 직업: 운송(상자 배달), 환경미화(쓰레기 수거)
local QBCore = exports['qb-core']:GetCoreObject()

-- 금액 읽기 쉽게: 25000원 → 25,000원
local function commas(s)
    return (tostring(s):gsub('(%d+)원', function(n)
        local r = n:reverse():gsub('(%d%d%d)', '%1,'):reverse()
        if r:sub(1, 1) == ',' then r = r:sub(2) end
        return r .. '원'
    end))
end


local Route = nil
--[[ Route = {
    job, cfg, veh, netId,
    stop = { node, spot, refined, bags }, phase = 'drive' | 'work' | 'waiting',
    carrying, blip, waitUntil
} ]]

local DUMPSTERS = {}
for i, m in ipairs({ 'prop_dumpster_01a', 'prop_dumpster_02a', 'prop_dumpster_02b', 'prop_dumpster_3a', 'prop_dumpster_4a', 'prop_dumpster_4b' }) do
    DUMPSTERS[i] = joaat(m)
end

local CARRY = {
    delivery = { model = 'hei_prop_heist_box', dict = 'anim@heists@box_carry@', anim = 'idle', bone = 28422, pos = vector3(0.0, -0.03, 0.0), rot = vector3(5.0, 0.0, 0.0) },
    garbage = { model = 'prop_cs_rub_binbag_01', dict = 'missfbi4prepp1', anim = '_bag_walk_garbage_man', bone = 57005, pos = vector3(0.12, 0.0, -0.05), rot = vector3(220.0, 120.0, 0.0) },
}

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function rearOf(veh)
    local min = GetModelDimensions(GetEntityModel(veh))
    return GetOffsetFromEntityInWorldCoords(veh, 0.0, min.y - 0.6, 0.0)
end

local function vehicleOk()
    return Route and Route.veh and DoesEntityExist(Route.veh) and not IsEntityDead(Route.veh)
end

local function loadDict(dict)
    RequestAnimDict(dict)
    local timeout = GetGameTimer() + 3000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < timeout do Wait(10) end
    return HasAnimDictLoaded(dict)
end

local function startCarry()
    local c = CARRY[Route.cfg.mode]
    local ped = PlayerPedId()
    local hash = BW.LoadModel(c.model)
    if hash then
        local p = GetEntityCoords(ped)
        local obj = CreateObject(hash, p.x, p.y, p.z + 0.2, true, true, false)
        AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, c.bone), c.pos.x, c.pos.y, c.pos.z, c.rot.x, c.rot.y, c.rot.z, true, true, false, true, 1, true)
        SetModelAsNoLongerNeeded(hash)
        Route.carrying = obj
    else
        Route.carrying = true
    end
    if loadDict(c.dict) then
        TaskPlayAnim(ped, c.dict, c.anim, 6.0, -6.0, -1, 49, 0, false, false, false)
    end
end

local function stopCarry()
    if Route and type(Route.carrying) == 'number' and DoesEntityExist(Route.carrying) then
        DetachEntity(Route.carrying, true, true)
        DeleteEntity(Route.carrying)
    end
    if Route then Route.carrying = nil end
    ClearPedTasks(PlayerPedId())
end

local function setBlip(pos)
    if Route.blip then RemoveBlip(Route.blip) end
    Route.blip = AddBlipForCoord(pos.x, pos.y, pos.z)
    SetBlipSprite(Route.blip, 1)
    SetBlipColour(Route.blip, 5)
    SetBlipRoute(Route.blip, true)
    SetBlipRouteColour(Route.blip, 5)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Route.cfg.mode == 'delivery' and '배달지' or '쓰레기 수거')
    EndTextCommandSetBlipName(Route.blip)
end

local function clearRoute()
    if not Route then return end
    stopCarry()
    if Route.stop and Route.stop.prop and DoesEntityExist(Route.stop.prop) then 
        DeleteEntity(Route.stop.prop) 
    end
    if Route.blip then RemoveBlip(Route.blip) end
    Route = nil
end

--------------------------------------------------------------------------------
-- 다음 장소 고르기 (회사 주변 길가 아무 곳)
--------------------------------------------------------------------------------
local function pickStop()
    local hub = WorkPlace(Route.job).hub
    local prev = Route.stop and Route.stop.spot or vector3(hub.x, hub.y, hub.z)
    
    local maxD = Route.cfg.maxDist
    if Route.cfg.mode == 'garbage' then maxD = 2000.0 end
    
    for _ = 1, 30 do
        local ang = math.random() * math.pi * 2
        local d = math.random(Route.cfg.minDist, maxD) -- 제한된 maxD 사용
        local ok, node, heading = GetClosestVehicleNodeWithHeading(hub.x + math.cos(ang) * d, hub.y + math.sin(ang) * d, hub.z, 0, 3.0, 0)
        
        -- ★ 수정: 2km(2000m) 넘어가면 스킵
        if ok and node and #(vector3(node.x, node.y, node.z) - vector3(hub.x, hub.y, hub.z)) < 2000.0 then
            if #(vector2(node.x, node.y) - vector2(prev.x, prev.y)) > Route.cfg.minDist * 0.6 then
                return node, heading
            end
        end
    end
    return nil
end

local function nextStop()
    if not Route then return end
    local node, heading = pickStop()
    if not node then
        Route.stop = nil
        Route.phase = 'waiting'
        Route.waitUntil = GetGameTimer() + 5000
        return
    end
    local h = math.rad(heading or 0.0)
    local sx, sy = node.x + math.cos(h) * 6.0, node.y + math.sin(h) * 6.0 -- 길 오른쪽 인도 쪽으로 6m
    
    local spot = vector3(sx, sy, BW.GroundZ(sx, sy, node.z))
    local prop = nil
    
    if Route.cfg.mode == 'garbage' then
        -- 주변 20m 내에 쓰레기통이 있으면 그 위치로 설정
        for _, hash in ipairs(DUMPSTERS) do
            local obj = GetClosestObjectOfType(sx, sy, node.z, 10.0, hash, false, false, false)
            if obj ~= 0 then
                spot = GetEntityCoords(obj)
                break
            end
        end
        -- 쓰레기통이 없으면 쓰레기 더미 오브젝트 생성
        if not prop then
            local hash = BW.LoadModel('prop_cs_rub_binbag_01')
            if hash then
                prop = CreateObject(hash, spot.x, spot.y, spot.z - 0.5, false, false, false)
                PlaceObjectOnGroundProperly(prop)
                FreezeEntityPosition(prop, true)
            end
        end
    end
    Route.stop = { node = node, spot = vector3(sx, sy, BW.GroundZ(sx, sy, node.z)), refined = false }
    Route.phase = 'drive'
    setBlip(Route.stop.spot)
    if Route.cfg.mode == 'delivery' then
        BW.Notify('다음 배달지를 지도에 표시했어요. 가서 차 뒤에서 상자를 꺼내 배달하세요.', 'primary', 7000)
    else
        BW.Notify('다음 수거 장소를 지도에 표시했어요.', 'primary', 6000)
    end
end

--------------------------------------------------------------------------------
-- 서버에서 오는 이벤트
--------------------------------------------------------------------------------
-- 일 차 나올 자리: 관리자가 정한 곳(/worksetcar) → 없으면 회사 근처 길 중에서
--   NPC 와 너무 가깝지 않고(6m 이상) 다른 차가 없는 곳
local function findCarSpot(place)
    local c = place.car
    if c then return vector4(c.x, c.y, c.z, c.h or 0.0) end
    local hub = place.hub
    local hubV = vector3(hub.x, hub.y, hub.z)
    for n = 1, 15 do
        local ok, node, heading = GetNthClosestVehicleNodeWithHeading(hub.x, hub.y, hub.z, n, 1, 3.0, 0)
        if ok and node then
            local d = #(vector3(node.x, node.y, node.z) - hubV)
            if d >= 6.0 and d <= 80.0 and not IsAnyVehicleNearPoint(node.x, node.y, node.z, 3.5) then
                return vector4(node.x, node.y, node.z, heading)
            end
        end
    end
    local r = math.rad(hub.h or 0.0)
    return vector4(hub.x - math.sin(r) * 8.0, hub.y + math.cos(r) * 8.0, hub.z, hub.h or 0.0)
end

RegisterNetEvent('bnd_work:client:routeBegin', function(jobId)
    local job = Config.Jobs[jobId]
    local place = WorkPlace(jobId) -- utils.lua의 함수 사용
    local at = findCarSpot(place) -- 친구분이 만든 함수 적용
    
    QBCore.Functions.SpawnVehicle(job.vehicle, function(veh)
        local plate = ('WORK%04d'):format(math.random(0, 9999))
        SetVehicleNumberPlateText(veh, plate)
        SetEntityAsMissionEntity(veh, true, true)
        SetVehicleFuelLevel(veh, 100.0)
        for _, fuel in ipairs({ 'LegacyFuel', 'ps-fuel', 'cdn-fuel', 'lj-fuel' }) do
            if GetResourceState(fuel) == 'started' then pcall(function() exports[fuel]:SetFuel(veh, 100.0) end) end
        end
        
        -- ★ 방법 1: 번호판을 명시적으로 전달하여 확실하게 키를 받음
        -- 서버에서 이 plate를 가진 차를 찾아 키를 지급하게 합니다.
        TriggerServerEvent('bnd_work:server:giveKeys', plate) 
        
        Route = { job = jobId, cfg = job, veh = veh, netId = VehToNet(veh) }
        BW.Notify(('%s 일을 시작했어요!'):format(job.label), 'success', 8000)
        nextStop()
    end, at, true, false)
end)

RegisterNetEvent('bnd_work:client:routeNext', function()
    if Route then nextStop() end
end)

RegisterNetEvent('bnd_work:client:routeClear', clearRoute)

--------------------------------------------------------------------------------
-- 회사 NPC 에서: 일 시작 / 끝내기
--------------------------------------------------------------------------------
BW.RouteHubAction = function(id, job)
    if not Route then
        return {
            prompt = commas(('[E] %s 일 시작 (차 보증금 %d원)'):format(job.label, job.deposit)),
            run = function() TriggerServerEvent('bnd_work:server:routeStart', id) end,
        }
    end
    if Route.job == id then
        return {
            prompt = '[E] 일 끝내기 (차 반납)',
            run = function()
                stopCarry()
                TriggerServerEvent('bnd_work:server:routeEnd', Route.netId)
            end,
        }
    end
    return nil
end

--------------------------------------------------------------------------------
-- 일하는 중 행동 (상자 꺼내기 / 배달 / 봉투 꺼내기 / 싣기)
--------------------------------------------------------------------------------
BW.RouteAction = function(pos)
    if not Route or Route.phase ~= 'work' or not Route.stop then return nil end
    local s = Route.stop
    local nearSpot = #(pos - s.spot) < 2.5
    local nearRear = vehicleOk() and #(pos - rearOf(Route.veh)) < 4.0

    if Route.cfg.mode == 'delivery' then
        if not Route.carrying and nearRear then
            return { prompt = '[E] 트렁크에서 상자 꺼내기', run = startCarry }
        elseif Route.carrying and nearSpot then
            return {
                prompt = '[E] 배달하기',
                run = function()
                    stopCarry()
                    BW.Progress('배달하는 중...', 3, { task = 'PROP_HUMAN_PARKING_METER' }, function()
                        Route.phase = 'waiting'
                        Route.waitUntil = GetGameTimer() + 6000
                        TriggerServerEvent('bnd_work:server:routeStop', { x = s.spot.x, y = s.spot.y, z = s.spot.z })
                    end)
                end,
            }
        end
    else
        if not Route.carrying and (s.bags or 0) > 0 and nearSpot then
            return { prompt = ('[E] 쓰레기 봉투 꺼내기 (남은 %d개)'):format(s.bags), run = startCarry }
        elseif Route.carrying and nearRear then
            return {
                prompt = '[E] 쓰레기 던져서 싣기', -- E키로 변경
                run = function()
                    local ped = PlayerPedId()
                    local pos = GetEntityCoords(ped)
                    local bagModel = GetHashKey('prop_cs_rub_binbag_01')
                    
                    -- 1. 던지기 모션
                    loadDict('w_am_jerrycan')
                    TaskPlayAnim(ped, 'w_am_jerrycan', 'jerrycan_pour', 6.0, -6.0, -1, 49, 0, false, false, false)
                    
                    -- 2. 쓰레기 봉투 생성 및 투척 연출
                    local bag = CreateObject(bagModel, pos.x, pos.y, pos.z, true, true, false)
                    stopCarry() -- 든 것 삭제
                    
                    local forward = GetEntityForwardVector(ped)
                    SetEntityVelocity(bag, forward.x * 5.0, forward.y * 5.0, 2.0)
                    ApplyForceToEntity(bag, 1, 0.0, 5.0, 2.0, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
                    
                    PlaySoundFromEntity(-1, "扔", bag, "DLC_HEIST_GENERAL_FRONTEND_SOUNDS", true, 0)
                    
                    -- 3. 적립 로직 (0.5초 후)
                    SetTimeout(500, function()
                        DeleteEntity(bag)
                        s.bags = s.bags - 1
                        if s.bags <= 0 then
                            Route.phase = 'waiting'
                            Route.waitUntil = GetGameTimer() + 6000
                            TriggerServerEvent('bnd_work:server:routeStop', { x = s.spot.x, y = s.spot.y, z = s.spot.z })
                        else
                            BW.Notify(('남은 봉투 %d개'):format(s.bags), 'primary', 2500)
                        end
                    end)
                end
            }
        end
    end
    return nil
end

--------------------------------------------------------------------------------
-- 매 프레임: 표시 그리기 + 상태 확인
--------------------------------------------------------------------------------
BW.DrawRoute = function(pos)
    if not Route then return false end
    local now = GetGameTimer()

    if Route.phase == 'waiting' and Route.waitUntil and now > Route.waitUntil then
        Route.waitUntil = nil
        nextStop()
    end

    if Route.carrying and IsPedInAnyVehicle(PlayerPedId(), false) then
        stopCarry()
        BW.Notify('들고 있던 걸 내려놨어요.', 'error', 3000)
    end

    if not vehicleOk() and not Route.warned then
        Route.warned = true
        BW.Notify('일 차가 없어졌거나 망가졌어요. 회사로 돌아가 일을 끝내세요. (보증금은 못 돌려받아요)', 'error', 10000)
    end

    local s = Route.stop
    if not s then return false end
    local d = #(pos - s.spot)

    if Route.phase == 'drive' and d < 60.0 then
        Route.phase = 'work'
        if not s.refined then
            s.refined = true
            s.spot = vector3(s.spot.x, s.spot.y, BW.GroundZ(s.spot.x, s.spot.y, s.spot.z))
        end
        if Route.cfg.mode == 'garbage' then
            for _, hash in ipairs(DUMPSTERS) do
                local obj = GetClosestObjectOfType(s.node.x, s.node.y, s.node.z, 35.0, hash, false, false, false)
                if obj ~= 0 then
                    s.spot = GetEntityCoords(obj)
                    break
                end
            end
            s.bags = math.random(Route.cfg.bags[1], Route.cfg.bags[2])
            setBlip(s.spot)
            BW.Notify(('쓰레기 봉투 %d개를 쓰레기차 뒤에 실으세요.'):format(s.bags), 'primary', 6000)
        end
    end

    if Route.phase ~= 'work' or d > 60.0 then return false end
    DrawMarker(2, s.spot.x, s.spot.y, s.spot.z + 1.0, 0.0, 0.0, 0.0, 0.0, 180.0, 0.0, 0.35, 0.35, 0.35, 255, 200, 0, 200, true, true, 2, false, nil, nil, false)
    if vehicleOk() then
        local needRear = (Route.cfg.mode == 'delivery' and not Route.carrying) or (Route.cfg.mode == 'garbage' and Route.carrying)
        if needRear then
            local r = rearOf(Route.veh)
            DrawMarker(2, r.x, r.y, r.z + 0.6, 0.0, 0.0, 0.0, 0.0, 180.0, 0.0, 0.3, 0.3, 0.3, 80, 200, 255, 200, true, true, 2, false, nil, nil, false)
        end
    end
    return true
end

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    if Route and Route.veh and DoesEntityExist(Route.veh) then DeleteVehicle(Route.veh) end
    clearRoute()
end)

-- 선누도 퀵슬롯 F5 업무 종료
exports('RouteJob', function() return Route and Route.cfg and Route.cfg.label or nil end)
exports('QuitRoute', function()
    if not Route then return end
    stopCarry()
    TriggerServerEvent('bnd_work:server:routeQuit', Route.netId)
end)
