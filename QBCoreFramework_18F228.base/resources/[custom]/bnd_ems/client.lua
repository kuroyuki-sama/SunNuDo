local QBCore = exports['qb-core']:GetCoreObject()

local PD = {}
local myCar = nil         -- 내 구급차 네트워크 번호
local shown = nil         -- 지금 띄운 안내 글
local busy = false
local garageBlips = {}

local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary', 5000) end
local function v3(p) return vector3(p.x, p.y, p.z) end

local function refresh() PD = QBCore.Functions.GetPlayerData() or {} end
local function isEms() return PD.job and PD.job.name == Config.Job end
local function onDuty() return PD.job and PD.job.onduty end

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', refresh)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function(j) PD.job = j end)
RegisterNetEvent('QBCore:Client:SetDuty', function(d) if PD.job then PD.job.onduty = d end end)
RegisterNetEvent('QBCore:Player:SetPlayerData', function(d) PD = d end)
RegisterNetEvent('bnd_ems:client:myCar', function(net) myCar = net end)
RegisterNetEvent('bnd_ems:client:point', function(hid, kind, v)
    local h = Config.Hospitals[hid]
    if not h then return end
    h[kind] = v.w and vector4(v.x, v.y, v.z, v.w) or vector3(v.x, v.y, v.z)
end)
CreateThread(function() Wait(500) refresh() end)

local function prompt(text)
    if shown == text then return end
    exports['qb-core']:DrawText(text, 'left')
    shown = text
end
local function hidePrompt()
    if not shown then return end
    exports['qb-core']:HideText()
    shown = nil
end

local function groundAt(p)
    RequestCollisionAtCoord(p.x, p.y, p.z)
    local t = GetGameTimer() + 3000
    while GetGameTimer() < t do
        for _, h in ipairs({ p.z + 2.0, p.z + 10.0 }) do
            local ok, gz = GetGroundZFor_3dCoord(p.x, p.y, h, false)
            if ok and gz > -200.0 and math.abs(gz - p.z) < 6.0 then return gz end
        end
        Wait(50)
    end
    return p.z - 1.0
end

--------------------------------------------------------------------------------
-- 다른 병원으로 이동
--------------------------------------------------------------------------------
local function teleport(from, to)
    QBCore.Functions.TriggerCallback('bnd_ems:server:teleport', function(ok, err)
        if not ok then return notify(err or '이동할 수 없어요.', 'error') end
        local h = Config.Hospitals[to]
        local ped = PlayerPedId()
        busy = true
        DoScreenFadeOut(400)
        while not IsScreenFadedOut() do Wait(10) end
        FreezeEntityPosition(ped, true)
        SetEntityCoordsNoOffset(ped, h.desk.x, h.desk.y, h.desk.z, false, false, false)
        local t = GetGameTimer() + 5000
        while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < t do
            RequestCollisionAtCoord(h.desk.x, h.desk.y, h.desk.z)
            Wait(20)
        end
        local gz = groundAt(h.desk)
        SetEntityCoords(ped, h.desk.x, h.desk.y, gz, false, false, false, false)
        SetEntityHeading(ped, h.desk.w or 0.0)
        FreezeEntityPosition(ped, false)
        Wait(300)
        DoScreenFadeIn(500)
        busy = false
        notify(('%s 에 도착했어요.'):format(h.name), 'success')
    end, from, to)
end

local function deskMenu(hid)
    local opts = {}
    for i, h in ipairs(Config.Hospitals) do
        if i ~= hid then opts[#opts + 1] = { id = 'tp' .. i, label = h.name .. '으로 이동', icon = 'heal' } end
    end
    if onDuty() and next(Config.DutyItems or {}) then opts[#opts + 1] = { id = 'kit', label = '장비 다시 받기 (붕대 · 무전기 등)', icon = 'heal' } end
    opts[#opts + 1] = { id = 'duty', label = onDuty() and '퇴근하기' or '출근하기', icon = 'job' }
    opts[#opts + 1] = { id = 'exit', label = '닫기', icon = 'exit' }
    local text = onDuty() and '근무 중이에요. 어느 병원으로 갈까요?' or '아직 출근 전이에요. 출근하면 호출을 받고 구급차를 받을 수 있어요.'
    exports.bnd_npc:Talk({ name = Config.Hospitals[hid].name .. ' · EMS 데스크', text = text, options = opts }, function(id)
        if not id then return end
        if id == 'duty' then return TriggerServerEvent('bnd_ems:server:duty', hid) end
        if id == 'kit' then return TriggerServerEvent('bnd_ems:server:resupply', hid) end
        local to = tonumber(id:match('^tp(%d+)$') or '')
        if to then teleport(hid, to) end
    end)
end

RegisterNetEvent('bnd_ems:client:refill', function() PlaySoundFrontend(-1, 'PICK_UP', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true) end)

--------------------------------------------------------------------------------
-- 구급차
--------------------------------------------------------------------------------
local function carEntity()
    if not myCar or not NetworkDoesNetworkIdExist(myCar) then return nil end
    local e = NetToVeh(myCar)
    if e ~= 0 and DoesEntityExist(e) then return e end
end

local function takeCar(hid)
    local h = Config.Hospitals[hid]
    local s = h.spawn
    local old = carEntity()
    if not (old and #(GetEntityCoords(old) - v3(s)) < 4.0) and IsAnyVehicleNearPoint(s.x, s.y, s.z, 3.0) then
        return notify('구급차 자리에 다른 차가 있어요. 치운 다음 다시 해 주세요.', 'error')
    end
    QBCore.Functions.TriggerCallback('bnd_ems:server:take', function(ok, plate)
        if not ok then return notify(plate or '지금은 꺼낼 수 없어요.', 'error') end
        busy = true
        local gz = groundAt(s)
        QBCore.Functions.SpawnVehicle(Config.VehicleModel, function(veh)
            SetEntityHeading(veh, s.w or 0.0)
            SetVehicleNumberPlateText(veh, plate)
            SetVehicleOnGroundProperly(veh)
            SetVehicleDoorsLocked(veh, 1)
            SetVehicleNeedsToBeHotwired(veh, false)
            SetVehicleDirtLevel(veh, 0.0)
            SetVehicleEngineOn(veh, false, true, false)
            if GetResourceState('bnd_fuel') == 'started' then pcall(function() exports['bnd_fuel']:SetFuel(veh, 100) end) end
            local pl = QBCore.Functions.GetPlate(veh)
            TriggerEvent('vehiclekeys:client:SetOwner', pl)
            TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', NetworkGetNetworkIdFromEntity(veh))   -- 새 qb-vehiclekeys 는 번호판이 아니라 차 번호(netId)를 받아요
            SetEntityAsMissionEntity(veh, true, true)
            TriggerServerEvent('bnd_ems:server:spawned', VehToNet(veh))
            busy = false
            notify(('구급차(%s)를 받았어요. 근무할 때만 쓸 수 있어요.'):format(plate), 'success')
        end, vector4(s.x, s.y, gz + 0.5, s.w or 0.0), true)
        SetTimeout(8000, function() busy = false end)
    end, hid)
end

local function garageMenu(hid)
    local has = carEntity() ~= nil
    local opts = {
        { id = 'take', label = has and '구급차 다시 꺼내기 (지금 차는 반납)' or '구급차 꺼내기', icon = 'car' },
    }
    if has then opts[#opts + 1] = { id = 'return', label = '구급차 반납하기', icon = 'back' } end
    opts[#opts + 1] = { id = 'exit', label = '닫기', icon = 'exit' }
    local text = onDuty() and '내 이름으로 된 구급차예요. 근무할 때만 쓸 수 있어요.' or '출근한 다음 구급차를 꺼낼 수 있어요. (병원 안 EMS 데스크)'
    exports.bnd_npc:Talk({ name = Config.Hospitals[hid].name .. ' · 구급차 주차장', text = text, options = opts }, function(id)
        if id == 'take' then takeCar(hid)
        elseif id == 'return' then TriggerServerEvent('bnd_ems:server:return') end
    end)
end


-- 바닥 표시 (색은 config.lua 의 Config.MarkerColor)
local function col() local c = Config.MarkerColor or { 230, 60, 60 } return c[1], c[2], c[3] end
function markerDesk(p)
    local r, g, b = col()
    DrawMarker(27, p.x, p.y, p.z - 0.97, 0, 0, 0, 0, 0, 0, 1.3, 1.3, 1.0, r, g, b, 150, false, false, 2, true, nil, nil, false)   -- 바닥 동그라미
    DrawMarker(20, p.x, p.y, p.z + 0.25, 0, 0, 0, 0, 180.0, 0, 0.55, 0.55, 0.4, r, g, b, 210, true, true, 2, false, nil, nil, false) -- 떠 있는 화살표
end
function markerGarage(p)
    local r, g, b = col()
    DrawMarker(27, p.x, p.y, p.z - 0.97, 0, 0, 0, 0, 0, 0, 2.4, 2.4, 1.0, r, g, b, 140, false, false, 2, true, nil, nil, false)
    DrawMarker(36, p.x, p.y, p.z + 0.35, 0, 0, 0, 0, 0, 0, 1.1, 1.1, 1.1, r, g, b, 220, true, true, 2, false, nil, nil, false)    -- 떠 있는 차 아이콘
end

--------------------------------------------------------------------------------
-- 데스크 · 주차장 표시
--------------------------------------------------------------------------------
local function blips()
    for _, b in ipairs(garageBlips) do RemoveBlip(b) end
    garageBlips = {}
    if not (Config.ShowGarageBlip and isEms()) then return end
    for _, h in ipairs(Config.Hospitals) do
        local b = AddBlipForCoord(h.garage.x, h.garage.y, h.garage.z)
        SetBlipSprite(b, 357)
        SetBlipColour(b, 1)
        SetBlipScale(b, 0.6)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('EMS 구급차 주차장')
        EndTextCommandSetBlipName(b)
        garageBlips[#garageBlips + 1] = b
    end
end

CreateThread(function()
    local wasEms = nil
    while true do
        local sleep = 700
        local ems = isEms()
        if ems ~= wasEms then wasEms = ems blips() end
        local want = nil
        if ems and not busy and not exports.bnd_npc:IsTalking() then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            local inVeh = IsPedInAnyVehicle(ped, false)
            for i, h in ipairs(Config.Hospitals) do
                local dd = #(pos - v3(h.desk))
                local dg = #(pos - v3(h.garage))
                if dd < 25.0 or dg < 30.0 then
                    sleep = 0
                    if dd < 25.0 then markerDesk(h.desk) end
                    if dg < 30.0 then markerGarage(h.garage) end
                    if not inVeh and dd < 1.6 then
                        want = { '[E] EMS 데스크 (출근 · 다른 병원으로 이동)', function() deskMenu(i) end }
                    elseif dg < (inVeh and 8.0 or 2.0) then
                        local veh = GetVehiclePedIsIn(ped, false)
                        if inVeh and veh == carEntity() then
                            want = { '[E] 구급차 반납하기', function()
                                TaskLeaveVehicle(ped, veh, 0)
                                SetTimeout(1500, function() TriggerServerEvent('bnd_ems:server:return') end)
                            end }
                        elseif not inVeh then
                            want = { '[E] 구급차 주차장', function() garageMenu(i) end }
                        end
                    end
                end
            end
        end
        if want then
            -- 다른 모드의 안내가 떠 있으면 양보해요
            local okc, cur = pcall(function() return exports['qb-core']:CurrentText() end)
            if not okc then cur = nil end
            if type(cur) == 'string' and cur and cur ~= '' and cur ~= shown then
                hidePrompt()
            else
                prompt(want[1])
                if IsControlJustPressed(0, 38) then hidePrompt() want[2]() end
            end
        else
            hidePrompt()
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 내 구급차가 아니면 운전석에 못 타요 (근무 안 할 때는 주인도 못 타요)
--------------------------------------------------------------------------------
local lastWarn = 0
local function warn(m)
    if GetGameTimer() - lastWarn < 3000 then return end
    lastWarn = GetGameTimer()
    notify(m, 'error')
end

local function blocked(veh)
    local owner = Entity(veh).state.emsOwner
    if not owner then return nil end
    if Config.OwnerOnlyDrive and owner ~= PD.citizenid then return '다른 EMS 대원에게 지급된 구급차예요. 운전석에는 탈 수 없어요.' end
    if owner == PD.citizenid and Config.VehicleNeedDuty and not (isEms() and onDuty()) then return '근무할 때만 쓸 수 있는 구급차예요.' end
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
-- 환자 치료 키트: 가까이 있는 다친 사람 (없으면 나)
--------------------------------------------------------------------------------
local treating = false
local function closestHurt()
    local me = PlayerPedId()
    local myPos = GetEntityCoords(me)
    local best, bestD
    for _, pl in ipairs(GetActivePlayers()) do
        if pl ~= PlayerId() then
            local ped = GetPlayerPed(pl)
            local d = #(GetEntityCoords(ped) - myPos)
            if d <= (Config.Treat.Range or 3.0) and not IsEntityDead(ped) and GetEntityHealth(ped) < GetEntityMaxHealth(ped) and (not bestD or d < bestD) then
                best, bestD = GetPlayerServerId(pl), d
            end
        end
    end
    return best
end

RegisterNetEvent('bnd_ems:client:treat', function()
    if treating then return end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return notify('차 밖에서 치료해 주세요.', 'error') end
    local target = closestHurt()
    if not target and GetEntityHealth(ped) >= GetEntityMaxHealth(ped) then
        return notify('가까이에 치료할 사람이 없어요.', 'error')
    end
    treating = true
    if target then
        local tp = GetPlayerPed(GetPlayerFromServerId(target))
        if tp and tp ~= 0 then TaskTurnPedToFaceEntity(ped, tp, 600) Wait(600) end
    end
    TaskStartScenarioInPlace(ped, 'CODE_HUMAN_MEDIC_TEND_TO_DEAD', 0, true)
    QBCore.Functions.Progressbar('bnd_ems_treat', target and '환자 치료하는 중...' or '내 상처 치료하는 중...', (Config.Treat.Seconds or 6) * 1000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, {}, {}, {}, function()
        ClearPedTasks(PlayerPedId())
        TriggerServerEvent('bnd_ems:server:treat', target)
        treating = false
    end, function()
        ClearPedTasks(PlayerPedId())
        treating = false
    end)
end)

RegisterNetEvent('bnd_ems:client:healed', function(pct)
    local ped = PlayerPedId()
    local max = GetEntityMaxHealth(ped)
    local add = math.floor((max - 100) * ((tonumber(pct) or 100) / 100))
    SetEntityHealth(ped, math.min(max, GetEntityHealth(ped) + add))
    ClearPedBloodDamage(ped)
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    hidePrompt()
    for _, b in ipairs(garageBlips) do RemoveBlip(b) end
end)
