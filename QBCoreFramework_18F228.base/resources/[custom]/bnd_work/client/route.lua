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
    AddTextComponentSubstringPlayerName(Route.toHub and '일 차 반납' or (Route.cfg.mode == 'delivery' and '배달지' or '쓰레기 수거'))
    EndTextCommandSetBlipName(Route.blip)
end

--------------------------------------------------------------------------------
-- 왼쪽 일 화면 (html/index.html #route-panel): 건수 · 쌓인 돈 · 지금 할 일 · 길안내 키
--------------------------------------------------------------------------------
local function returnKey() return GetControlInstructionalButton(0, joaat('+bnd_work_return') | 0x80000000, true):gsub('^t_', '') end
local function panel()
    if not Route then return SendNUIMessage({ action = 'routeHide' }) end
    local s, step = Route.stop, '다음 장소를 찾는 중…'
    if Route.toHub then step = '회사로 가서 차를 반납하세요'
    elseif Route.phase == 'drive' then step = Route.cfg.mode == 'delivery' and '배달지로 가세요' or '수거 장소로 가세요'
    elseif Route.phase == 'work' and s then
        if Route.cfg.mode == 'delivery' then step = Route.carrying and '표시된 곳에 배달하세요' or '차 뒤에서 상자를 꺼내세요'
        else step = Route.carrying and '쓰레기차 뒤에 실으세요' or ('쓰레기 봉투 꺼내기 (남은 %d개)'):format(s.bags or 0) end
    end
    local key = 'step|' .. step .. '|' .. (Route.stops or 0) .. '|' .. (Route.earned or 0) .. '|' .. tostring(Route.toHub)
    if Route.panelKey == key then return end
    Route.panelKey = key
    SendNUIMessage({ action = 'route', title = Route.cfg.label, stops = Route.stops or 0, earned = Route.earned or 0, step = step,
        key = returnKey(), toHub = Route.toHub == true })
end

local function clearRoute()
    if not Route then return end
    SendNUIMessage({ action = 'routeHide' })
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
    for _ = 1, 30 do
        local ang = math.random() * math.pi * 2
        local d = math.random(Route.cfg.minDist, maxD)
        local ok, node, heading = GetClosestVehicleNodeWithHeading(hub.x + math.cos(ang) * d, hub.y + math.sin(ang) * d, hub.z, 0, 3.0, 0)
        -- 길이 회사에서 너무 멀리 잡히면 (maxDist + 300m 넘게) 다시 골라요
        if ok and node and #(vector3(node.x, node.y, node.z) - vector3(hub.x, hub.y, hub.z)) < maxD + 300.0 then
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
    
    if Route.stop and Route.stop.prop and DoesEntityExist(Route.stop.prop) then DeleteEntity(Route.stop.prop) end
    Route.stop = { node = node, spot = vector3(sx, sy, BW.GroundZ(sx, sy, node.z)), refined = false }
    Route.phase = 'drive'
    Route.toHub = false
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
    local place = WorkPlace(jobId)
    local at = findCarSpot(place)
    QBCore.Functions.SpawnVehicle(job.vehicle, function(veh)
        local plate = ('WORK%04d'):format(math.random(0, 9999))
        SetVehicleNumberPlateText(veh, plate)
        SetEntityAsMissionEntity(veh, true, true)
        SetVehicleFuelLevel(veh, 100.0)
        for _, fuel in ipairs({ 'LegacyFuel', 'ps-fuel', 'cdn-fuel', 'lj-fuel' }) do
            if GetResourceState(fuel) == 'started' then pcall(function() exports[fuel]:SetFuel(veh, 100.0) end) end
        end
        -- 열쇠는 서버가 확인하고 번호판으로 줘요 (예전 SetOwner 는 타이밍 · 7.5m 거리 때문에 자주 실패)
        TriggerServerEvent('bnd_work:server:routeVehicle', VehToNet(veh), plate)
        Route = { job = jobId, cfg = job, veh = veh, netId = VehToNet(veh) }
        BW.Notify(('%s 일을 시작했어요!'):format(job.label), 'success', 8000)
        nextStop()
    end, at, true, false)
end)

RegisterNetEvent('bnd_work:client:routeNext', function()
    if Route then nextStop() end
end)

RegisterNetEvent('bnd_work:client:routeStats', function(stops, earned)
    if not Route then return end
    Route.stops, Route.earned = tonumber(stops) or 0, tonumber(earned) or 0
end)

-- 길안내 바꾸기: 다음 장소 ↔ 일 차 반납 장소(회사) · 키는 FiveM 설정 › 키 바인딩 › FiveM 에서 바꿀 수 있어요
RegisterCommand('+bnd_work_return', function()
    if not Route then return end
    Route.toHub = not Route.toHub
    if Route.toHub then
        local hub = WorkPlace(Route.job).hub
        setBlip(vector3(hub.x, hub.y, hub.z))
        BW.Notify('일 차 반납 장소(회사)로 길안내해요. 다시 누르면 다음 장소로.', 'primary', 4000)
    elseif Route.stop then
        setBlip(Route.stop.spot)
        BW.Notify('다음 장소로 길안내해요.', 'primary', 3000)
    end
end, false)
RegisterCommand('-bnd_work_return', function() end, false)
RegisterKeyMapping('+bnd_work_return', '일: 차 반납 장소 길안내 켜기/끄기', 'keyboard', 'J')

RegisterNetEvent('bnd_work:client:routeClear', clearRoute)

--------------------------------------------------------------------------------
-- 회사 NPC 에서: 일 시작 / 끝내기
--------------------------------------------------------------------------------
BW.RouteHubAction = function(id, job)
    if not Route then
        return {
            prompt = job.deposit > 0 and commas(('[E] %s 일 시작 (차 보증금 %d원)'):format(job.label, job.deposit)) or ('[E] %s 일 시작'):format(job.label),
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
    -- 일 피로(스트레스)가 꽉 차면 일 차 운행도 멈춰요 (다른 시민 업무처럼) · 차 반납은 돼요
    local WS = Config.WorkStress or {}
    local md = (QBCore.Functions.GetPlayerData() or {}).metadata or {}
    if WS.Enabled ~= false and not Route.carrying and (tonumber(md.stress) or 0) >= (WS.Block or 100) then
        return { prompt = '너무 지쳤어요 · 잠깐 쉬었다 하거나 센터에 차를 반납하세요', run = function() end }
    end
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
                prompt = '[E] 쓰레기 던져서 싣기',
                run = function()
                    local ped = PlayerPedId()
                    local pos = GetEntityCoords(ped)
                    stopCarry() -- 들고 있던 봉투 지우기

                    -- 1. 던지기 모션 (GTA 에 있는 쓰레기 던지기 동작, qb-garbagejob 과 같아요)
                    if loadDict('missfbi4prepp1') then
                        TaskPlayAnim(ped, 'missfbi4prepp1', '_bag_throw_garbage_man', 8.0, 8.0, 1100, 48, 0.0, false, false, false)
                    end

                    -- 2. 봉투가 차 쪽으로 날아가는 연출 (내 화면에만, 0.5초 뒤 지워요)
                    local bag = 0
                    local hash = BW.LoadModel('prop_cs_rub_binbag_01')
                    if hash then
                        bag = CreateObject(hash, pos.x, pos.y, pos.z + 0.3, false, false, false)
                        local forward = GetEntityForwardVector(ped)
                        SetEntityVelocity(bag, forward.x * 5.0, forward.y * 5.0, 2.0)
                        SetModelAsNoLongerNeeded(hash)
                    end

                    -- 3. 적립 로직 (0.5초 후)
                    SetTimeout(500, function()
                        if bag ~= 0 and DoesEntityExist(bag) then DeleteEntity(bag) end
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
    panel()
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
        BW.Notify('일 차가 없어졌거나 망가졌어요. 회사로 돌아가 일을 끝내세요.' .. ((Config.Jobs[Route.job].deposit or 0) > 0 and ' (보증금은 못 돌려받아요)' or ''), 'error', 10000)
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
            local found = false
            for _, hash in ipairs(DUMPSTERS) do
                local obj = GetClosestObjectOfType(s.node.x, s.node.y, s.node.z, 35.0, hash, false, false, false)
                if obj ~= 0 then
                    s.spot = GetEntityCoords(obj)
                    found = true
                    break
                end
            end
            -- 근처에 쓰레기통이 없으면 쓰레기 봉투 더미를 놓아요 (다음 장소로 가거나 일을 끝내면 지워요)
            if not found and not s.prop then
                local hash = BW.LoadModel('prop_cs_rub_binbag_01')
                if hash then
                    s.prop = CreateObject(hash, s.spot.x, s.spot.y, s.spot.z - 0.9, false, false, false)
                    PlaceObjectOnGroundProperly(s.prop)
                    FreezeEntityPosition(s.prop, true)
                    SetModelAsNoLongerNeeded(hash)
                end
            end
            s.bags = math.random(Route.cfg.bags[1], Route.cfg.bags[2])
            Route.toHub = false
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
exports('RouteJobId', function() return Route and Route.job or nil end)   -- 예: 'garbage'
exports('QuitRoute', function()
    if not Route then return end
    stopCarry()
    TriggerServerEvent('bnd_work:server:routeQuit', Route.netId)
end)
