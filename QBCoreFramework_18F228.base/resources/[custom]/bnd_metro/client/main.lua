local QBCore = exports['qb-core']:GetCoreObject()

local METRO = GetHashKey('metrotrain')
local N = #Config.Stops

local Drive = nil     -- 기관사로 운행 중일 때 { train, next, speed, doors, ... }
local Ride = nil      -- 승객으로 타고 있을 때 { veh }
local drivers = 0
local prompt = nil

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function showPrompt(text)
    if prompt == text then return end
    prompt = text
    exports['qb-core']:DrawText(text, 'left')
end

local function hidePrompt()
    if prompt then prompt = nil exports['qb-core']:HideText() end
end

local function notify(msg, t) QBCore.Functions.Notify(msg, t or 'primary') end

local function nearestStop(pos, range)
    local best, bd = nil, range
    for i, s in ipairs(Config.Stops) do
        local d = #(pos - s.c)
        if d < bd then best, bd = i, d end
    end
    return best, bd
end

local function myJob()
    local pd = QBCore.Functions.GetPlayerData() or {}
    return pd.job or {}
end

-- 아래쪽 안내 (예쁜 NUI 바): 바뀔 때만 보내요
local lastHud = ''
local function pushHud(h)
    local key = json.encode(h or {})
    if key == lastHud then return end
    lastHud = key
    SendNUIMessage({ action = 'hud', hud = h })
end

local function carriages(train)
    local list = { train }
    for i = 1, 10 do
        local c = GetTrainCarriage(train, i)
        if not c or c == 0 then break end
        list[#list + 1] = c
    end
    return list
end

-- 열차 문: 한 번 열면 GTA 가 다시 안 닫아 줘서, 원하는 상태를 계속 맞춰 줘요
local HAS_TRAIN_DOOR = type(SetTrainDoorOpenRatio) == 'function' and type(GetTrainDoorCount) == 'function'
local DoorRatio = {}   -- [차량] = 지금 열림 정도 (0 닫힘 ~ 1 열림)

local function applyDoors(car, ratio)
    if HAS_TRAIN_DOOR then
        local n = GetTrainDoorCount(car) or 0
        for d = 0, n - 1 do SetTrainDoorOpenRatio(car, d, ratio) end
    else
        for d = 0, 7 do
            if ratio > 0.5 then SetVehicleDoorOpen(car, d, false, false)
            else SetVehicleDoorShut(car, d, true) end
        end
    end
end

local function stepDoors(train, open, dt)
    for _, car in ipairs(carriages(train)) do
        local cur = DoorRatio[car] or 0.0
        local want = open and 1.0 or 0.0
        if cur < want then cur = math.min(want, cur + dt * 1.2) elseif cur > want then cur = math.max(want, cur - dt * 1.2) end
        DoorRatio[car] = cur
        applyDoors(car, cur)
    end
end

local function setDoors(train, open)
    Entity(train).state:set('bndMetroOpen', open, true)
end

-- 모든 사람 화면에서 기관사 열차 문 상태를 맞춰요
CreateThread(function()
    while true do
        local sleep = 400
        local pos = GetEntityCoords(PlayerPedId())
        for _, v in ipairs(GetGamePool('CVehicle')) do
            if GetEntityModel(v) == METRO and #(pos - GetEntityCoords(v)) < 150.0 then
                local st = Entity(v).state
                if st.bndMetroDriver ~= nil or st.bndMetroAuto ~= nil then
                    sleep = 0
                    stepDoors(v, st.bndMetroOpen == true, GetFrameTime())
                end
            end
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 자동 지하철 (기관사가 없을 때)
--------------------------------------------------------------------------------
local function applyAuto()
    SwitchTrainTrack(3, true)
    SetTrainTrackSpawnFrequency(3, 120000)
    SetRandomTrains(false)   -- GTA 기본 열차는 끄고, 자동 열차는 서버 시간표로 굴려요
end

RegisterNetEvent('bnd_metro:client:drivers', function(n)
    drivers = tonumber(n) or 0
    applyAuto()
end)

CreateThread(function()
    Wait(3000)
    applyAuto()
    -- 역 블립 (같은 이름은 하나만)
    local seen = {}
    for _, s in ipairs(Config.Stops) do
        if not seen[s.name] then
            seen[s.name] = true
            local b = AddBlipForCoord(s.c.x, s.c.y, s.c.z)
            SetBlipSprite(b, Config.Blip.sprite)
            SetBlipColour(b, Config.Blip.colour)
            SetBlipScale(b, Config.Blip.scale)
            SetBlipAsShortRange(b, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(Config.Blip.name .. ' · ' .. s.name)
            EndTextCommandSetBlipName(b)
        end
    end
end)

--------------------------------------------------------------------------------
-- 기관사: 열차 꺼내기
--------------------------------------------------------------------------------
local function loadModels()
    for _, m in ipairs({ 'metrotrain' }) do
        local h = GetHashKey(m)
        RequestModel(h)
        local t = GetGameTimer() + 5000
        while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    end
end

local function deleteTrain(t)
    if t and DoesEntityExist(t) then
        SetEntityAsMissionEntity(t, true, true)
        DeleteMissionTrain(t)
    end
end

local function spawnTrain(at, toward)
    loadModels()
    SwitchTrainTrack(3, true)
    for _, dir in ipairs({ true, false }) do
        for _, v in ipairs(Config.Variations) do
            local ok, t = pcall(CreateMissionTrain, v, at.x, at.y, at.z, dir)
            if ok and t and t ~= 0 and DoesEntityExist(t) then
                if GetEntityModel(t) == METRO then
                    -- 다음 역 쪽을 보고 있는지 확인 (아니면 반대 방향으로 다시)
                    local fwd = GetEntityForwardVector(t)
                    local to = toward - GetEntityCoords(t)
                    if fwd.x * to.x + fwd.y * to.y > 0 or dir == false then
                        -- 뒤 칸까지 모두 "지우면 안 되는 차" 로 표시 (다른 모드의 차 정리에 뒤 칸이 지워져 열차가 반토막 나지 않게)
                        for _, c in ipairs(carriages(t)) do
                            SetEntityAsMissionEntity(c, true, true)
                            SetEntityInvincible(c, true)
                        end
                        return t
                    end
                end
                deleteTrain(t)
            end
        end
    end
    return nil
end

RegisterNetEvent('bnd_metro:client:begin', function(startStop, nextStop)
    local at = Config.Stops[startStop].c
    DoScreenFadeOut(400)
    while not IsScreenFadedOut() do Wait(10) end
    local train = spawnTrain(at, Config.Stops[nextStop].c)
    if not train then
        DoScreenFadeIn(400)
        TriggerServerEvent('bnd_metro:server:finish')
        return notify('열차를 꺼내지 못했어요. 관리자에게 Config.Variations 를 확인해 달라고 해 주세요.', 'error')
    end
    SetEntityAsMissionEntity(train, true, true)
    SetTrainSpeed(train, 0.0)
    SetTrainCruiseSpeed(train, 0.0)
    SetEntityInvincible(train, true)
    local ped = PlayerPedId()
    TaskWarpPedIntoVehicle(ped, train, -1)
    setDoors(train, false)
    Wait(300)
    DoScreenFadeIn(500)
    Drive = { train = train, next = nextStop, speed = 0.0, doors = false, startDist = #(GetEntityCoords(train) - Config.Stops[nextStop].c), best = nil, travelled = 0.0, lastPos = GetEntityCoords(train), warned = false,
        overSince = nil, arrived = false, startT = GetGameTimer() }
    SendNUIMessage({ action = 'show' })
    TriggerServerEvent('bnd_metro:server:spawned', NetworkGetNetworkIdFromEntity(train))
    notify('운행 시작! W 가속 · S 감속 · 역에 서면 Q 로 문 열기 · 역에서 G 로 운행 끝', 'success')
end)

RegisterNetEvent('bnd_metro:client:next', function(nextStop)
    if not Drive then return end
    Drive.next = nextStop
    Drive.best = nil
    Drive.travelled = 0.0
    Drive.warned = false
    Drive.arrived = false
end)

-- 운행표 (서버가 번 돈 · 벌금 · 기록을 보내 줘요)
RegisterNetEvent('bnd_metro:client:meter', function(m)
    m.offset = (m.now or 0) - (m.startT or 0)
    SendNUIMessage({ action = 'meter', meter = m })
end)

local function endDrive()
    if not Drive then return end
    local t = Drive.train
    Drive = nil
    SendNUIMessage({ action = 'hide' })
    pushHud(nil)
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    TaskLeaveVehicle(ped, t, 16)
    Wait(200)
    local i = nearestStop(pos, 80.0)
    if i then SetEntityCoords(ped, Config.Stops[i].c.x, Config.Stops[i].c.y, Config.Stops[i].c.z + 0.5, false, false, false, false) end
    deleteTrain(t)
end

RegisterNetEvent('bnd_metro:client:forceEnd', endDrive)

-- 운전 (매 프레임)
CreateThread(function()
    while true do
        if not Drive then
            Wait(500)
        else
            Wait(0)
            local t = Drive.train
            local ped = PlayerPedId()
            if not DoesEntityExist(t) or IsEntityDead(ped) then
                Drive = nil
                SendNUIMessage({ action = 'hide' })
                pushHud(nil)
                TriggerServerEvent('bnd_metro:server:finish')
            else
                if GetVehiclePedIsIn(ped, false) ~= t then TaskWarpPedIntoVehicle(ped, t, -1) end
                DisableControlAction(0, 75, true)   -- 내리기 막기 (G 로 끝내요)
                local dt = GetFrameTime()
                if not Drive.doors then
                    if IsControlPressed(0, 71) then Drive.speed = math.min(Config.MaxSpeed, Drive.speed + Config.Accel * dt) end
                    if IsControlPressed(0, 72) then Drive.speed = math.max(0.0, Drive.speed - Config.Brake * dt) end
                else
                    Drive.speed = 0.0
                end
                local ms = Drive.speed / 3.6
                SetTrainCruiseSpeed(t, ms)
                SetTrainSpeed(t, ms)

                local pos = GetEntityCoords(t)
                local stop = Config.Stops[Drive.next]
                local d = #(pos - stop.c)
                -- 반대 방향 감지
                Drive.travelled = Drive.travelled + #(pos - Drive.lastPos)
                Drive.lastPos = pos
                if not Drive.best or d < Drive.best then Drive.best = d end
                if not Drive.warned and Drive.travelled > 120.0 and d > Drive.best + 80.0 then
                    Drive.warned = true
                    TriggerServerEvent('bnd_metro:server:flip')
                    notify('열차가 반대 방향으로 가고 있어서 다음 역을 바꿨어요.', 'primary')
                end

                local stopped = GetEntitySpeed(t) < 0.4
                local kmh = GetEntitySpeed(t) * 3.6
                -- 제한 속도: 역 근처면 낮게
                local R = Config.Rules
                local H = { keys = {} }
                local nearSt = nearestStop(pos, R.StationZone)
                -- 역 구간에 막 들어왔으면 몇 초 동안은 천천히 줄일 시간을 줘요
                if nearSt then
                    if Drive.zoneStop ~= nearSt then Drive.zoneStop, Drive.zoneAt = nearSt, GetGameTimer() end
                else
                    Drive.zoneStop, Drive.zoneAt = nil, nil
                end
                local easing = nearSt and Drive.zoneAt and GetGameTimer() - Drive.zoneAt < (R.EnterGrace or 6) * 1000
                local limit = nearSt and R.StationLimit or R.SpeedLimit
                local over = kmh > limit + R.Tolerance and not easing
                if over then
                    Drive.overSince = Drive.overSince or GetGameTimer()
                    if GetGameTimer() - Drive.overSince > R.Grace * 1000 then
                        TriggerServerEvent('bnd_metro:server:violation', 'speed', { speed = kmh, limit = limit })
                        Drive.overSince = GetGameTimer()
                    end
                    H.alert, H.kind = ('과속 · 제한 %d km/h 까지 줄이세요'):format(limit), 'danger'
                else
                    Drive.overSince = nil
                    if easing and kmh > limit + R.Tolerance then
                        H.alert, H.kind = '역 구간 · 천천히 감속하세요', 'caution'
                    end
                end
                -- 역을 서지 않고 지나치면 (가까이 왔다가 멀어짐)
                if not Drive.arrived and Drive.best and Drive.best < Config.StopRange + 12.0 and d > Drive.best + 45.0 then
                    Drive.arrived = true
                    TriggerServerEvent('bnd_metro:server:violation', 'skip', { stop = Drive.next })
                end
                if GetGameTimer() > (Drive.nextUi or 0) then
                    Drive.nextUi = GetGameTimer() + 200
                    SendNUIMessage({ action = 'live', next = stop.name, dist = math.floor(d), speed = math.floor(kmh + 0.5), limit = limit, over = over, doors = Drive.doors,
                        station = nearSt ~= nil, elapsed = math.floor((GetGameTimer() - Drive.startT) / 1000) })
                end
                local occ = GlobalState.bndMetroOcc or {}
                for _, oi in ipairs(occ) do
                    if oi == Drive.next and not Drive.doors then
                        local other = false
                        for _, v in ipairs(GetGamePool('CVehicle')) do
                            if v ~= t and GetEntityModel(v) == METRO and Entity(v).state.bndMetroAuto ~= nil and #(GetEntityCoords(v) - stop.c) < 60.0 then other = true end
                        end
                        if other and not H.alert then H.alert, H.kind = '앞 역에 다른 열차가 있어요 · 천천히', 'caution' end
                    end
                end

                if Drive.doors and d > Config.StopRange then
                    H.keys = { { 'Q', '문 닫기' } }
                    if not H.alert then H.alert, H.kind = '문이 열려 있어요 · 닫아야 출발해요', 'info' end
                end
                if d <= Config.StopRange and stopped then
                    H.keys = { { 'Q', Drive.doors and '문 닫기' or '문 열기' }, { 'G', '운행 끝' } }
                    if not H.alert then H.alert, H.kind = stop.name .. ' 도착', 'ok' end
                    if IsControlJustReleased(0, 44) then
                        Drive.doors = not Drive.doors
                        setDoors(t, Drive.doors)
                        if Drive.doors then
                            Drive.arrived = true
                            -- 지금 열차에 타고 있는 승객 수 (열차 칸에 붙어 있는 플레이어)
                            local cars, riders = {}, 0
                            for _, c in ipairs(carriages(t)) do cars[c] = true end
                            for _, pid in ipairs(GetActivePlayers()) do
                                local pp = GetPlayerPed(pid)
                                if pp ~= ped and cars[GetEntityAttachedTo(pp)] then riders = riders + 1 end
                            end
                            TriggerServerEvent('bnd_metro:server:arrive', Drive.next, riders)
                        end
                    end
                elseif Drive.doors and IsControlJustReleased(0, 44) then
                    Drive.doors = false
                    setDoors(t, false)
                end
                if #H.keys == 0 and not H.alert then H = nil end
                pushHud(H)
                -- 지나온 역(문 닫힌 채로 지나간 역)에서도 G 로 끝낼 수 있게
                local near = nearestStop(pos, Config.StopRange + 4.0)
                if near and stopped and IsControlJustReleased(0, 47) then
                    setDoors(t, false)
                    TriggerServerEvent('bnd_metro:server:finish')
                    endDrive()
                end
            end
        end
    end
end)

--------------------------------------------------------------------------------
-- 자동 운행 열차: 서버가 시간표를 정하고, 그 열차를 "가지고 있는" 사람 게임이 운전해요
--------------------------------------------------------------------------------
local FRONT = nil
local function frontOf(train)
    if not FRONT then
        local mn, mx = GetModelDimensions(METRO)
        FRONT = mx.y
    end
    return GetOffsetFromEntityInWorldCoords(train, 0.0, FRONT, 0.0)
end

RegisterNetEvent('bnd_metro:client:spawnAuto', function(id, at, nextIdx, prevIdx)
    local here = Config.Stops[at].c
    local nxt, prv = Config.Stops[nextIdx].c, Config.Stops[prevIdx].c
    -- 다음 역이 가까우면(반대편 선로) 이전 역 반대쪽을 보게
    local toward = #(nxt - here) > 150.0 and nxt or (here + (here - prv))
    local train = spawnTrain(here, toward)
    if not train then return end
    SetEntityAsMissionEntity(train, true, true)
    SetEntityInvincible(train, true)
    SetTrainSpeed(train, 0.0)
    SetTrainCruiseSpeed(train, 0.0)
    TriggerServerEvent('bnd_metro:server:autoSpawned', id, NetworkGetNetworkIdFromEntity(train))
end)

local Ctrl = {}   -- [열차] = { v, target, minD, sent }

-- 서버가 자동 열차를 치우라고 할 때 (내 게임이 가진 열차면 뒤 칸까지 지워요)
RegisterNetEvent('bnd_metro:client:removeAuto', function(net)
    if not NetworkDoesNetworkIdExist(net) then return end
    local tr = NetworkGetEntityFromNetworkId(net)
    if tr ~= 0 and DoesEntityExist(tr) and NetworkGetEntityOwner(tr) == PlayerId() then
        Ctrl[tr] = nil
        deleteTrain(tr)
    end
end)
-- 배치 초기화: 내 게임에 남아 있는 자동 열차(주인 없는 것 포함)를 모두 지워요
RegisterNetEvent('bnd_metro:client:cleanupAuto', function()
    for _, tr in ipairs(GetGamePool('CVehicle')) do
        if GetEntityModel(tr) == METRO and Entity(tr).state.bndMetroAuto ~= nil and NetworkGetEntityOwner(tr) == PlayerId() then
            Ctrl[tr] = nil
            deleteTrain(tr)
        end
    end
    Ctrl = {}
end)

CreateThread(function()
    while true do
        local sleep = 500
        local me = PlayerId()
        for _, tr in ipairs(GetGamePool('CVehicle')) do
            if GetEntityModel(tr) == METRO then
                local st = Entity(tr).state
                if st.bndMetroAuto ~= nil and NetworkGetEntityOwner(tr) == me then
                    sleep = 0
                    local c = Ctrl[tr] or { v = GetEntitySpeed(tr) }
                    Ctrl[tr] = c
                    local want = 0.0
                    if st.bndMetroPhase == 'run' and st.bndMetroTarget then
                        if c.target ~= st.bndMetroTarget then c.target, c.minD, c.sent = st.bndMetroTarget, nil, false end
                        local stop = Config.Stops[c.target]
                        local d = #(frontOf(tr) - stop.c)
                        local cruise = Config.Auto.Speed / 3.6
                        local since = GetCloudTimeAsInt() - (st.bndMetroDepart or 0)
                        if since < 8 then
                            want = cruise                       -- 막 출발 (반대편 선로 역과 헷갈리지 않게 잠깐은 그냥 달려요)
                        else
                            if d < 120.0 then want = math.max(3.0, math.min(cruise, d * 0.25)) else want = cruise end
                            if d < 14.0 then want = math.max(1.2, math.min(4.0, d * 0.35)) end
                            -- 역 좌표가 선로에서 조금 떨어져 있어도 서도록: 가장 가까워진 뒤 멀어지기 시작하면 도착
                            if d < 25.0 then
                                if not c.minD or d < c.minD then c.minD = d end
                            end
                            if not c.sent and (d < 3.5 or (c.minD and c.minD < 20.0 and d > c.minD + 0.4)) then
                                c.sent = true
                                c.v = 0.0
                                TriggerServerEvent('bnd_metro:server:autoArrive', st.bndMetroAuto, c.target)
                            end
                            if c.sent then want = 0.0 end
                        end
                    end
                    local dt = GetFrameTime()
                    if c.v < want then c.v = math.min(want, c.v + 2.0 * dt) else c.v = math.max(want, c.v - 3.5 * dt) end
                    if want == 0.0 and c.sent then c.v = 0.0 end
                    SetTrainCruiseSpeed(tr, c.v)
                    SetTrainSpeed(tr, c.v)
                end
            end
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 승객: 그냥 걸어서 타고 내려요
--   · 열차가 서 있을 때는 안에서 자유롭게 걸어 다닐 수 있어요
--   · 문이 닫히거나 열차가 움직이기 시작하면, 그 자리에 고정돼요 (안 미끄러지게)
--   · 처음 출발할 때 요금이 나가요. 돈이 없으면 출발 전에 승강장으로 내려 드려요
--   · 다음 역에 서서 문이 열리면 다시 자유롭게 걸어서 내리면 돼요
--------------------------------------------------------------------------------
local MIN_D, MAX_D = nil, nil

local function metroBox()
    if not MIN_D then
        RequestModel(METRO)
        local t = GetGameTimer() + 3000
        while not HasModelLoaded(METRO) and GetGameTimer() < t do Wait(10) end
        MIN_D, MAX_D = GetModelDimensions(METRO)
    end
    return MIN_D, MAX_D
end

-- 지금 서 있는 열차 칸 (안에 있으면 칸과 칸 기준 위치를 돌려줘요)
local function carInside(pos)
    local mn, mx = metroBox()
    if not mn then return nil end
    for _, v in ipairs(GetGamePool('CVehicle')) do
        if GetEntityModel(v) == METRO and #(pos - GetEntityCoords(v)) < 30.0 then
            local o = GetOffsetFromEntityGivenWorldCoords(v, pos.x, pos.y, pos.z)
            if o.x > mn.x + 0.2 and o.x < mx.x - 0.2 and o.y > mn.y + 0.3 and o.y < mx.y - 0.3 and o.z > mn.z - 0.5 and o.z < mx.z then
                return v, o
            end
        end
    end
end

-- 기관사 열차면 문 상태, 자동 열차면 멈춰 있는지로 "자유롭게 걸어도 되는지" 판단
local function leadOf(car)
    for _, v in ipairs(GetGamePool('CVehicle')) do
        if GetEntityModel(v) == METRO and (Entity(v).state.bndMetroDriver ~= nil or Entity(v).state.bndMetroAuto ~= nil) then
            for _, c in ipairs(carriages(v)) do if c == car then return v end end
        end
    end
end

local function isOpen(car)
    local lead = leadOf(car)
    if lead then return Entity(lead).state.bndMetroOpen == true and GetEntitySpeed(lead) < 0.4, lead end
    return GetEntitySpeed(car) < 0.3, nil
end

local function rideAnim(ped)
    local dict = 'amb@world_human_hang_out_street@male_b@idle_a'
    RequestAnimDict(dict)
    local t = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(10) end
    TaskPlayAnim(ped, dict, 'idle_b', 4.0, 4.0, -1, 1, 0, false, false, false)
end

local function toPlatform(ped, pos)
    local i = nearestStop(pos, 300.0)
    if i then
        local c = Config.Stops[i].c
        SetEntityCoords(ped, c.x, c.y, c.z + 0.5, false, false, false, false)
    end
end

local paying = false
local PaidFor = {}   -- 열차 번호 → 요금 낸 효력이 끝나는 시각

-- 지하철에 치이거나 선로에 쓰러지면 가까운 역 승강장으로 옮겨 줘요
local function rescueFromTrack(ped, pos, train)
    DetachEntity(ped, true, false)
    if nearestStop(pos, 400.0) then
        toPlatform(ped, pos)
    else
        -- 역이 멀면 선로 옆으로 6m 비켜서요
        local side = GetOffsetFromEntityGivenWorldCoords(train, pos.x, pos.y, pos.z).x >= 0 and 6.0 or -6.0
        local w = GetOffsetFromEntityInWorldCoords(train, side, 0.0, 0.0)
        local ok, gz = GetGroundZFor_3dCoord(w.x, w.y, w.z + 5.0, false)
        SetEntityCoords(ped, w.x, w.y, ok and gz or w.z, false, false, false, false)
    end
    Ride = nil
    notify('지하철에 치여서 선로 밖으로 옮겨졌어요.', 'error')
end

CreateThread(function()
    while true do
        local sleep = 500
        local ped = PlayerPedId()
        if not Drive and LocalPlayer.state.isLoggedIn and not (Ride and Ride.attached) and not IsPedInAnyVehicle(ped, false) then
            local pos = GetEntityCoords(ped)
            for _, v in ipairs(GetGamePool('CVehicle')) do
                if GetEntityModel(v) == METRO then
                    local d = #(pos - GetEntityCoords(v))
                    if d < 25.0 then sleep = 150 end
                    if d < 14.0 then
                        local hit = HasEntityBeenDamagedByEntity(ped, v, true)
                        local down = IsEntityDead(ped) or LocalPlayer.state.isDead or IsPedRagdoll(ped)
                        if hit or (down and d < 8.0 and not carInside(pos)) then
                            ClearEntityLastDamageEntity(ped)
                            Wait(600)   -- 부딪힌 충격이 끝나고 옮겨요
                            rescueFromTrack(PlayerPedId(), GetEntityCoords(PlayerPedId()), v)
                            sleep = 3000
                            break
                        end
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

CreateThread(function()
    while true do
        local sleep = 400
        local ped = PlayerPedId()
        if not Drive and LocalPlayer.state.isLoggedIn and not IsPedInAnyVehicle(ped, false) then
            local pos = GetEntityCoords(ped)
            if Ride and Ride.attached then
                sleep = 0
                for _, c in ipairs({ 21, 22, 23, 24, 25, 30, 31, 32, 33, 34, 35, 44, 140, 141, 142 }) do DisableControlAction(0, c, true) end
                if not DoesEntityExist(Ride.car) or IsEntityDead(ped) then
                    DetachEntity(ped, true, false)
                    ClearPedTasks(ped)
                    toPlatform(ped, pos)
                    Ride = nil
                    hidePrompt()
                elseif isOpen(Ride.car) then
                    -- 역에 서서 문이 열렸어요 → 자유롭게 걸어서 내릴 수 있어요
                    DetachEntity(ped, true, false)
                    ClearPedTasks(ped)
                    Ride.attached = false
                    Ride.seated = false
                    hidePrompt()
                    local s = nearestStop(pos, 60.0)
                    if s then notify(Config.Stops[s].name .. ' 역이에요. 걸어서 내리면 돼요.') end
                else
                    showPrompt(Ride.seated and '[E] 일어나기' or '[E] 앉기')
                    pushHud({ alert = '다음 역에서 문이 열리면 걸어서 내리세요', kind = 'info', keys = {} })
                    if IsControlJustReleased(0, 38) then
                        Ride.seated = not Ride.seated
                        if Ride.seated then
                            -- 가까운 쪽 벽 의자로 옮겨 앉고, 통로(가운데)를 보게 해요
                            local o = GetOffsetFromEntityGivenWorldCoords(Ride.car, pos.x, pos.y, pos.z)
                            Ride.stand = o
                            local side = o.x >= 0 and 1 or -1
                            DetachEntity(ped, false, false)
                            AttachEntityToEntity(ped, Ride.car, 0, side * Config.MetroSeat.x, o.y, o.z + Config.MetroSeat.z, 0.0, 0.0, side > 0 and 90.0 or -90.0, false, false, false, false, 2, true)
                            local dict = 'amb@prop_human_seat_chair@male@generic@base'
                            RequestAnimDict(dict)
                            local t = GetGameTimer() + 2000
                            while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(10) end
                            TaskPlayAnim(ped, dict, 'base', 4.0, 4.0, -1, 1, 0, false, false, false)
                        else
                            local o = Ride.stand
                            if o then
                                DetachEntity(ped, false, false)
                                AttachEntityToEntity(ped, Ride.car, 0, o.x, o.y, o.z, 0.0, 0.0, 0.0, false, false, false, false, 2, true)
                            end
                            rideAnim(ped)
                        end
                    end
                end
            elseif nearestStop(pos, 120.0) or Ride then
                sleep = 100
                local car, off = carInside(pos)
                local downed = IsEntityDead(ped) or LocalPlayer.state.isDead or IsPedRagdoll(ped)
                if not car then
                    Ride = nil          -- 열차 밖으로 나왔어요
                elseif downed then
                    Ride = nil          -- 쓰러진 사람은 태우지 않아요 (요금도 안 나가요)
                else
                    if not Ride or Ride.car ~= car then
                        local lead = leadOf(car)
                        local key = lead and NetworkGetNetworkIdFromEntity(lead) or 0
                        Ride = { car = car, paid = (Ride and Ride.paid) or (PaidFor[key] and PaidFor[key] > GetGameTimer()) or false }
                    end
                    if not isOpen(car) and not paying then
                        -- 출발해요: 지금 자리에 고정 + 처음이면 요금
                        local function hold()
                            local o = GetOffsetFromEntityGivenWorldCoords(car, GetEntityCoords(ped))
                            local rot = GetEntityHeading(ped) - GetEntityHeading(car)
                            AttachEntityToEntity(ped, car, 0, o.x, o.y, o.z, 0.0, 0.0, rot, false, false, false, false, 2, true)
                            rideAnim(ped)
                            Ride.attached = true
                        end
                        if Ride.paid then
                            hold()
                        else
                            hold()
                            paying = true
                            local lead = leadOf(car)
                            QBCore.Functions.TriggerCallback('bnd_metro:server:fare', function(ok, why)
                                paying = false
                                if not Ride then return end
                                if ok then
                                    Ride.paid = true
                                    -- 같은 열차는 10분 안에 다시 타도 요금이 안 나가요
                                    local l = leadOf(Ride.car)
                                    PaidFor[l and NetworkGetNetworkIdFromEntity(l) or 0] = GetGameTimer() + 10 * 60 * 1000
                                    notify(('지하철 요금 %s원이 나갔어요.'):format(Config.Fare), 'success')
                                else
                                    DetachEntity(ped, true, false)
                                    ClearPedTasks(ped)
                                    toPlatform(ped, GetEntityCoords(ped))
                                    Ride = nil
                                    notify(why or '요금을 낼 수 없어서 내렸어요.', 'error')
                                end
                            end, lead and NetworkGetNetworkIdFromEntity(lead) or 0)
                        end
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

-- 승무원실: 운행 시작
CreateThread(function()
    while true do
        local sleep = 600
        if not Drive and LocalPlayer.state.isLoggedIn then
            local pos = GetEntityCoords(PlayerPedId())
            local depot
            for i, dp in ipairs(Config.Depots) do
                if #(pos - dp.c) < 2.0 then depot = i end
            end
            if depot and myJob().name == Config.Job then
                sleep = 0
                showPrompt('[E] 지하철 운행 시작 (' .. Config.Depots[depot].label .. ')')
                if IsControlJustReleased(0, 38) then hidePrompt() TriggerServerEvent('bnd_metro:server:start', depot) end
            elseif prompt and prompt:find('지하철 운행 시작') then
                hidePrompt()
            end
        end
        Wait(sleep)
    end
end)

-- 승무원실 표시
CreateThread(function()
    for _, dp in ipairs(Config.Depots) do
        local b = AddBlipForCoord(dp.c.x, dp.c.y, dp.c.z)
        SetBlipSprite(b, 1)
        SetBlipColour(b, 5)
        SetBlipScale(b, 0.6)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('교통정비공사 · ' .. dp.label)
        EndTextCommandSetBlipName(b)
    end
    while true do
        local sleep = 1000
        local pos = GetEntityCoords(PlayerPedId())
        for _, dp in ipairs(Config.Depots) do
            if #(pos - dp.c) < 15.0 and myJob().name == Config.Job then
                sleep = 0
                DrawMarker(1, dp.c.x, dp.c.y, dp.c.z - 0.98, 0, 0, 0, 0, 0, 0, 1.2, 1.2, 0.4, 255, 200, 60, 140, false, false, 2, false, nil, nil, false)
            end
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    hidePrompt()
    if Ride and Ride.attached then DetachEntity(PlayerPedId(), true, false) ClearPedTasks(PlayerPedId()) end
    if Drive then deleteTrain(Drive.train) end
end)

-- 선누도 퀵슬롯 F5 업무 종료
exports('Driving', function() return Drive ~= nil end)
exports('StopDriving', function()
    if not Drive then return end
    TriggerServerEvent('bnd_metro:server:finish')
    endDrive()
end)

-- 지하철 의자 위치 맞추기: /metroseat 0.95 -0.05  (좌우 거리, 높이)
RegisterCommand('metroseat', function(_, args)
    local x, z = tonumber(args[1]), tonumber(args[2])
    if x then Config.MetroSeat.x = x end
    if z then Config.MetroSeat.z = z end
    TriggerEvent('chat:addMessage', { args = { '선누도', ('지하철 의자: 좌우 %.2f · 높이 %.2f (일어났다 다시 앉으면 적용돼요. 맞으면 config 의 Config.MetroSeat 에 적어 두세요)'):format(Config.MetroSeat.x, Config.MetroSeat.z) } })
end, false)

--------------------------------------------------------------------------------
-- 기관사: 사람 · 차를 치면 벌금 / 운행표 노선도
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        if Drive and DoesEntityExist(Drive.train) then
            local cars = carriages(Drive.train)
            local tp = GetEntityCoords(Drive.train)
            local function hitBy(ent)
                for _, c in ipairs(cars) do
                    if HasEntityBeenDamagedByEntity(ent, c, true) then return true end
                end
                return false
            end
            for _, ped in ipairs(GetGamePool('CPed')) do
                if ped ~= PlayerPedId() and #(GetEntityCoords(ped) - tp) < 60.0 and hitBy(ped) then
                    ClearEntityLastDamageEntity(ped)
                    TriggerServerEvent('bnd_metro:server:violation', 'hitPed')
                end
            end
            for _, v in ipairs(GetGamePool('CVehicle')) do
                if GetEntityModel(v) ~= METRO and #(GetEntityCoords(v) - tp) < 60.0 and hitBy(v) then
                    ClearEntityLastDamageEntity(v)
                    TriggerServerEvent('bnd_metro:server:violation', 'hitCar')
                end
            end
            Wait(150)
        else
            Wait(1000)
        end
    end
end)

CreateThread(function()
    while true do
        if Drive then
            QBCore.Functions.TriggerCallback('bnd_metro:server:dots', function(r)
                if Drive and r then SendNUIMessage({ action = 'dots', stations = r.stations, trains = r.trains }) end
            end)
            Wait(2000)
        else
            Wait(1000)
        end
    end
end)

-- 큰 지도(일시정지 메뉴)를 열면 운행표를 숨겨요
CreateThread(function()
    local hidden = false
    while true do
        if Drive then
            local p = IsPauseMenuActive()
            if p ~= hidden then hidden = p SendNUIMessage({ action = p and 'hide' or 'show2' }) end
            Wait(200)
        else
            hidden = false
            Wait(1000)
        end
    end
end)

-- 승객 안내 지우기 (내렸거나 문이 열렸을 때)
CreateThread(function()
    while true do
        Wait(400)
        if not Drive and not (Ride and Ride.attached) then pushHud(nil) end
    end
end)
