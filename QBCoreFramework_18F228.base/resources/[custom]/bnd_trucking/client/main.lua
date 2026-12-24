local QBCore = exports['qb-core']:GetCoreObject()

local Points, Dests = nil, {}
local Run = nil          -- 서버가 알려 준 진행 상황
local E = {}             -- 내가 꺼낸 것들 { truck, trailer }
local prompt = nil
local garageBlip, destBlip = nil, nil
local garagePed = nil

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary') end
local function showPrompt(t) if prompt ~= t then prompt = t exports['qb-core']:DrawText(t, 'left') end end
local function hidePrompt() if prompt then prompt = nil exports['qb-core']:HideText() end end
local function v3(p) return vector3(p.x, p.y, p.z) end

local function del(e)
    if e and DoesEntityExist(e) then
        SetEntityAsMissionEntity(e, true, true)
        DeleteEntity(e)
    end
end

-- 땅 높이 찾기 (설정한 높이가 땅보다 낮으면 차가 바닥으로 꺼져요)
local function groundAt(p)
    RequestCollisionAtCoord(p.x, p.y, p.z)
    local t = GetGameTimer() + 3000
    while GetGameTimer() < t do
        for _, h in ipairs({ p.z + 2.0, p.z + 10.0, p.z + 50.0 }) do
            local ok, gz = GetGroundZFor_3dCoord(p.x, p.y, h, false)
            if ok and gz > -200.0 then return gz end
        end
        Wait(50)
    end
    return p.z
end

local function spawnVeh(model, p, plate)
    local result
    local gz = groundAt(p)
    QBCore.Functions.SpawnVehicle(model, function(veh)
        FreezeEntityPosition(veh, true)
        SetEntityCoordsNoOffset(veh, p.x, p.y, gz + 0.8, false, false, false)
        SetEntityHeading(veh, p.w or 0.0)
        SetVehicleNumberPlateText(veh, plate)
        local tt = GetGameTimer() + 4000
        while not HasCollisionLoadedAroundEntity(veh) and GetGameTimer() < tt do RequestCollisionAtCoord(p.x, p.y, gz) Wait(20) end
        SetVehicleOnGroundProperly(veh)
        FreezeEntityPosition(veh, false)
        SetVehicleDoorsLocked(veh, 1)
        SetVehicleNeedsToBeHotwired(veh, false)
        if GetResourceState('bnd_fuel') == 'started' then pcall(function() exports['bnd_fuel']:SetFuel(veh, 100) end) end
        local pl = QBCore.Functions.GetPlate(veh)
        TriggerEvent('vehiclekeys:client:SetOwner', pl)
        result = veh
    end, vector3(p.x, p.y, gz + 0.8), true)
    local t = GetGameTimer() + 8000
    while not result and GetGameTimer() < t do Wait(10) end
    return result
end

local function track(kind, e)
    if e and DoesEntityExist(e) then TriggerServerEvent('bnd_truck:server:track', kind, NetworkGetNetworkIdFromEntity(e)) end
end

local function cleanupLocal()
    del(E.trailer) del(E.truck)
    E = {}
    if destBlip then RemoveBlip(destBlip) destBlip = nil end
    hidePrompt()
end

local function marker(p, r, g, b, size)
    size = size or 4.0
    DrawMarker(1, p.x, p.y, p.z - 1.0, 0, 0, 0, 0, 0, 0, size, size, 0.6, r or 255, g or 200, b or 60, 120, false, false, 2, false, nil, nil, false)
end

local function inVeh(veh)
    local ped = PlayerPedId()
    return veh and DoesEntityExist(veh) and GetVehiclePedIsIn(ped, false) == veh and GetPedInVehicleSeat(veh, -1) == ped
end

local function stopped(veh) return GetEntitySpeed(veh) < 1.0 end

local function hitchPoints()
    local tmn, tmx = GetModelDimensions(GetEntityModel(E.trailer))
    local vmn = GetModelDimensions(GetEntityModel(E.truck))
    return GetOffsetFromEntityInWorldCoords(E.trailer, 0.0, tmx.y - 0.6, 0.0), GetOffsetFromEntityInWorldCoords(E.truck, 0.0, vmn.y + 1.6, 0.0)
end

-- 트럭에 트레일러가 붙었는지 (다른 트레일러를 붙여도 그걸 쓰게 해요)
local function attached()
    if not (E.truck and DoesEntityExist(E.truck)) then return false end
    local ok, tr = GetVehicleTrailerVehicle(E.truck)
    if ok and tr and tr ~= 0 and DoesEntityExist(tr) then
        if tr ~= E.trailer then E.trailer = tr track('trailer', tr) end
        return true
    end
    return false
end

--------------------------------------------------------------------------------
-- 화면 왼쪽 진행표
--------------------------------------------------------------------------------
local nearDest = false

local function pushPanel()
    if not Run or IsPauseMenuActive() then SendNUIMessage({ action = 'hide' }) return end
    local idx = ({ hitch = 2, deliver = nearDest and 4 or 3, ['return'] = 5 })[Run.stage] or 2
    local labels = { '트럭 출고', '트레일러 연결', '화물 운송 · ' .. Run.dest.name, '트레일러 하차', '차고지 복귀' }
    local steps = {}
    for i, l in ipairs(labels) do steps[i] = { label = l, done = i < idx, now = i == idx } end
    SendNUIMessage({ action = 'show', title = '트럭 운송', progress = ('%d/%d'):format(idx - 1, #labels), steps = steps, left = Run.left, level = Run.level })
end

--------------------------------------------------------------------------------
-- 서버 → 게임
--------------------------------------------------------------------------------
-- 주차장 직원 NPC (자리를 /truckset 으로 옮기면 따라 옮겨요)
local function spawnGaragePed()
    if garagePed and DoesEntityExist(garagePed) then DeleteEntity(garagePed) end
    garagePed = nil
    local g = Points and Points.garage
    local hash = GetHashKey(Config.Ped or 's_m_m_trucker_01')
    if not g or not IsModelInCdimage(hash) then return end
    RequestModel(hash)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(10) end
    if not HasModelLoaded(hash) then return end
    garagePed = CreatePed(4, hash, g.x, g.y, g.z - 1.0, g.w or 0.0, false, true)
    SetModelAsNoLongerNeeded(hash)
    FreezeEntityPosition(garagePed, true)
    SetEntityInvincible(garagePed, true)
    SetBlockingOfNonTemporaryEvents(garagePed, true)
    TaskStartScenarioInPlace(garagePed, 'WORLD_HUMAN_CLIPBOARD', 0, true)
end

RegisterNetEvent('bnd_truck:client:places', function(p, d)
    Points, Dests = p, d or {}
    CreateThread(spawnGaragePed)
    if garageBlip then RemoveBlip(garageBlip) end
    local g = Points.garage
    garageBlip = AddBlipForCoord(g.x, g.y, g.z)
    SetBlipSprite(garageBlip, Config.Blip.sprite)
    SetBlipColour(garageBlip, Config.Blip.colour)
    SetBlipScale(garageBlip, Config.Blip.scale)
    SetBlipAsShortRange(garageBlip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Config.Blip.name)
    EndTextCommandSetBlipName(garageBlip)
end)

RegisterNetEvent('bnd_truck:client:run', function(r)
    local before = Run and Run.stage
    Run = r
    if r and r.stage ~= before then
        nearDest = false
        if r.stage == 'deliver' then
            notify(('%s 까지 화물을 옮겨 주세요. 지도에 길을 표시했어요.'):format(r.dest.name))
            if destBlip then RemoveBlip(destBlip) end
            destBlip = AddBlipForCoord(r.dest.x, r.dest.y, r.dest.z)
            SetBlipSprite(destBlip, 479) SetBlipColour(destBlip, 5) SetBlipRoute(destBlip, true) SetBlipRouteColour(destBlip, 5)
            BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName('배송지 · ' .. r.dest.name) EndTextCommandSetBlipName(destBlip)
        elseif r.stage == 'return' then
            notify('하차 완료! 운송업 주차장으로 돌아가 트럭을 반납하세요.')
            if destBlip then RemoveBlip(destBlip) destBlip = nil end
            SetNewWaypoint(Points.garage.x, Points.garage.y)
        end
    end
    pushPanel()
end)

RegisterNetEvent('bnd_truck:client:done', function()
    Run = nil
    pushPanel()
    cleanupLocal()
end)

CreateThread(function()
    Wait(1500)
    TriggerServerEvent('bnd_truck:server:places')
end)

--------------------------------------------------------------------------------
-- 출고 화면
--------------------------------------------------------------------------------
local takeTruck, quitWork
-- 출고: 경찰서 · 시청과 같은 대화창 (bnd_npc). bnd_npc 가 꺼져 있으면 예전 출고 화면
local function openGarage()
    QBCore.Functions.TriggerCallback('bnd_truck:server:info', function(info)
        if not info then return end
        if GetResourceState('bnd_npc') ~= 'started' then
            SetNuiFocus(true, true)
            SendNUIMessage({ action = 'garage', info = info, truck = Config.Models.truck })
            return
        end
        local state = info.working and '지금 운송 중이에요.' or (info.wait > 0 and ('잠시 쉬었다가 출고할 수 있어요. (%d초)'):format(info.wait) or '바로 출고할 수 있어요.')
        local text = ('화물 트럭(%s) · 숙련도 Lv.%d (돈 +%d%%) · 제한 시간 %d분. %s'):format(
            tostring(Config.Models.truck):upper(), info.level or 1, info.bonus or 0, math.floor((info.timeLimit or 0) / 60), state)
        local opts = {}
        if info.working then
            opts[#opts + 1] = { id = 'quit', label = '업무 그만두기', icon = 'exit' }
        else
            opts[#opts + 1] = { id = 'take', label = '트럭 출고하기', icon = 'car', disabled = info.wait > 0 }
        end
        opts[#opts + 1] = { id = 'exit', label = '닫기', icon = 'exit' }
        exports.bnd_npc:Talk({ ped = garagePed, name = '운송업 주차장 직원', text = text, options = opts }, function(id)
            if id == 'take' and info.wait <= 0 then takeTruck()
            elseif id == 'quit' then quitWork() end
        end)
    end)
end

RegisterNUICallback('close', function(_, cb) SetNuiFocus(false, false) cb('ok') end)

quitWork = function() TriggerServerEvent('bnd_truck:server:quit') end

RegisterNUICallback('quit', function(_, cb)
    SetNuiFocus(false, false)
    cb('ok')
    quitWork()
end)

RegisterNUICallback('take', function(_, cb)
    SetNuiFocus(false, false)
    cb('ok')
    takeTruck()
end)

takeTruck = function()
    QBCore.Functions.TriggerCallback('bnd_truck:server:start', function(ok, r)
        if not ok then return notify(r or '출고할 수 없어요.', 'error') end
        DoScreenFadeOut(300)
        while not IsScreenFadedOut() do Wait(10) end
        cleanupLocal()
        E = { spawning = true }
        E.truck = spawnVeh(Config.Models.truck, Points.truck, 'SND' .. math.random(1000, 9999))
        E.trailer = spawnVeh(Config.Models.trailer, Points.trailer, 'TRL' .. math.random(100, 999))
        E.spawning = false
        E.trailerSeen = E.trailer ~= nil
        track('truck', E.truck) track('trailer', E.trailer)
        if E.truck then
            TaskWarpPedIntoVehicle(PlayerPedId(), E.truck, -1)
            SetVehicleEngineOn(E.truck, true, true, false)
        end
        DoScreenFadeIn(400)
        notify('트럭 출고! 주차장의 트레일러(초록 표시) 앞에 트럭 뒤를 대고 연결하세요.', 'success')
        if E.trailer then local c = GetEntityCoords(E.trailer) SetNewWaypoint(c.x, c.y) end
    end)
end

--------------------------------------------------------------------------------
-- 단계별 작업
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local sleep = 500
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local text = nil
        if Points and LocalPlayer.state.isLoggedIn then
            local g = v3(Points.garage)
            -- 주차장 (출고 화면)
            if #(pos - g) < 30.0 then
                sleep = 0
                if (not Run or Run.stage ~= 'return') and not (garagePed and DoesEntityExist(garagePed)) then marker(g, 255, 200, 60, 2.2) end
                if #(pos - g) < 2.5 and not IsPedInAnyVehicle(ped, false) then
                    text = '[E] 운송업 직원과 대화하기'
                    if IsControlJustReleased(0, 38) then hidePrompt() openGarage() end
                end
            end
        end
        if Run and Points and not E.spawning then
            sleep = 0
            local st = Run.stage
            if st == 'hitch' then
                if E.truck and DoesEntityExist(E.truck) and (attached() or (E.trailer and DoesEntityExist(E.trailer))) then
                    local front, rear = hitchPoints()
                    if not attached() then marker(front, 80, 255, 120, 3.0) end
                    if inVeh(E.truck) then
                        if attached() then
                            text = '트레일러 연결 완료!'
                            if not E.hitchSent or GetGameTimer() - E.hitchSent > 3000 then
                                E.hitchSent = GetGameTimer()
                                TriggerServerEvent('bnd_truck:server:step', 'hitch', NetworkGetNetworkIdFromEntity(E.trailer))
                            end
                        elseif #(rear - front) < 4.0 then
                            text = '[E] 트레일러 연결'
                            if IsControlJustReleased(0, 38) then
                                AttachVehicleToTrailer(E.truck, E.trailer, 1.1)
                                Wait(300)
                            end
                        else
                            text = '트럭 뒤를 트레일러 앞(초록 표시)에 대세요'
                        end
                    elseif not IsPedInAnyVehicle(ped, false) then
                        text = '트럭에 타세요'
                    end
                elseif not E.spawning and E.trailerSeen and E.truck and DoesEntityExist(E.truck) and not E.trailerRespawned then
                    -- 트레일러가 바닥으로 꺼졌거나 사라졌으면 한 번 다시 꺼내요
                    E.trailerRespawned = true
                    del(E.trailer)
                    E.trailer = spawnVeh(Config.Models.trailer, Points.trailer, 'TRL' .. math.random(100, 999))
                    track('trailer', E.trailer)
                    notify('트레일러를 다시 꺼냈어요.')
                end
            elseif st == 'deliver' then
                local d = vector3(Run.dest.x, Run.dest.y, Run.dest.z)
                local near = #(pos.xy - d.xy) < 150.0
                if near ~= nearDest then nearDest = near pushPanel() end
                if near then
                    if not Run.dest.gz then
                        local ok, gz = GetGroundZFor_3dCoord(d.x, d.y, d.z + 50.0, false)
                        Run.dest.gz = ok and gz or d.z
                    end
                    marker(vector3(d.x, d.y, Run.dest.gz + 1.0), 255, 200, 60, Config.DropRange)
                end
                if inVeh(E.truck) and E.trailer and DoesEntityExist(E.trailer) then
                    if not attached() then
                        local front, rear = hitchPoints()
                        text = '트레일러가 빠졌어요! 다시 연결하세요'
                        marker(front, 80, 255, 120, 3.0)
                        if #(rear - front) < 4.0 then
                            text = '[E] 트레일러 다시 연결'
                            if IsControlJustReleased(0, 38) then AttachVehicleToTrailer(E.truck, E.trailer, 1.1) end
                        end
                    elseif #(GetEntityCoords(E.trailer).xy - d.xy) < Config.DropRange and stopped(E.truck) then
                        text = '[E] 트레일러 내려놓기'
                        if IsControlJustReleased(0, 38) then
                            DetachVehicleFromTrailer(E.truck)
                            Wait(300)
                            TriggerServerEvent('bnd_truck:server:step', 'deliver')
                            Wait(800)
                            if Run and Run.stage == 'return' then del(E.trailer) E.trailer = nil end
                        end
                    end
                elseif not IsPedInAnyVehicle(ped, false) and E.truck and DoesEntityExist(E.truck) then
                    text = '트럭에 타세요'
                end
            elseif st == 'return' then
                local g = v3(Points.garage)
                marker(g, 80, 255, 120, 8.0)
                if inVeh(E.truck) and #(GetEntityCoords(E.truck) - g) < 12.0 and stopped(E.truck) then
                    text = '[E] 트럭 반납'
                    if IsControlJustReleased(0, 38) then
                        TaskLeaveVehicle(ped, E.truck, 0)
                        Wait(1500)
                        TriggerServerEvent('bnd_truck:server:step', 'return')
                    end
                end
            end
            if not E.truck or not DoesEntityExist(E.truck) or IsEntityDead(E.truck) then
                text = '트럭이 망가졌어요. 운송업 주차장에서 그만두기를 하세요'
            end
        end
        if text then showPrompt(text) else hidePrompt() end
        Wait(sleep)
    end
end)

exports('Stage', function() return Run and Run.stage or nil end)

-- 내가 L 로 잠근 트럭 (트레일러는 트럭을 따라가요)
local function lockedByMe()
    if not E.truck or not DoesEntityExist(E.truck) then return false end
    local ok, r = pcall(function() return exports['qb-vehiclekeys']:LockedByMe(QBCore.Functions.GetPlate(E.truck)) end)
    return ok and r == true
end
-- 업무 차량은 내려도 잠기지 않게 (열쇠 모드가 잠가 버리는 경우 대비 · 내가 L 로 잠갔으면 그대로)
CreateThread(function()
    while true do
        Wait(700)
        if Run and not lockedByMe() then
            for _, v in ipairs({ E.truck, E.trailer }) do
                if v and DoesEntityExist(v) and GetVehicleDoorLockStatus(v) ~= 1 then
                    SetVehicleDoorsLocked(v, 1)
                    SetVehicleDoorsLockedForAllPlayers(v, false)
                    if v == E.truck then TriggerEvent('vehiclekeys:client:SetOwner', QBCore.Functions.GetPlate(v)) end
                end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    SetNuiFocus(false, false)
    cleanupLocal()
    if garagePed and DoesEntityExist(garagePed) then DeleteEntity(garagePed) end
end)

-- 선누도 퀵슬롯에서 쓰는 기능
exports('NearGarage', function()
    if not Points then return false end
    return #(GetEntityCoords(PlayerPedId()) - v3(Points.garage)) < 8.0
end)
exports('OpenGarage', function() openGarage() end)

-- 큰 지도(일시정지 메뉴)를 열면 진행표를 숨겨요
CreateThread(function()
    local hidden = false
    while true do
        local p = IsPauseMenuActive()
        if p and not hidden then hidden = true SendNUIMessage({ action = 'hide' })
        elseif not p and hidden then hidden = false pushPanel() end
        Wait(250)
    end
end)
