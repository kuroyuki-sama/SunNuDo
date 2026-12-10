local QBCore = exports['qb-core']:GetCoreObject()

local NpcPos, NpcPed, NpcBlip = nil, nil, nil
local PromptShown = false
local UiOpen = false
local Test = nil -- 실기시험 진행 정보

RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

--------------------------------------------------------------------------------
-- 안내 문구 (qb-core 화면 글자라 한글이 잘 보여요)
--------------------------------------------------------------------------------
local function showPrompt(text)
    if PromptShown then return end
    PromptShown = true
    exports['qb-core']:DrawText(text, 'left')
end

local function hidePrompt()
    if not PromptShown then return end
    PromptShown = false
    exports['qb-core']:HideText()
end

--------------------------------------------------------------------------------
-- 시험관 NPC
--------------------------------------------------------------------------------
local function deletePed()
    if NpcPed and DoesEntityExist(NpcPed) then DeleteEntity(NpcPed) end
    NpcPed = nil
end

local function createPed()
    local model = joaat(Config.Npc.model)
    RequestModel(model)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(model) and GetGameTimer() < timeout do Wait(10) end
    if not HasModelLoaded(model) then return end
    NpcPed = CreatePed(4, model, NpcPos.x, NpcPos.y, NpcPos.z - 1.0, NpcPos.h or 0.0, false, true)
    SetModelAsNoLongerNeeded(model)
    FreezeEntityPosition(NpcPed, true)
    SetEntityInvincible(NpcPed, true)
    SetBlockingOfNonTemporaryEvents(NpcPed, true)
    TaskStartScenarioInPlace(NpcPed, 'WORLD_HUMAN_CLIPBOARD', 0, true)
end

local function applySetup(npc)
    deletePed()
    if NpcBlip then RemoveBlip(NpcBlip) NpcBlip = nil end
    NpcPos = npc
    if NpcPos and Config.Npc.blip then
        NpcBlip = AddBlipForCoord(NpcPos.x, NpcPos.y, NpcPos.z)
        SetBlipSprite(NpcBlip, Config.Npc.blipSprite)
        SetBlipColour(NpcBlip, Config.Npc.blipColour)
        SetBlipScale(NpcBlip, 0.8)
        SetBlipAsShortRange(NpcBlip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('운전면허 시험장')
        EndTextCommandSetBlipName(NpcBlip)
    end
end

RegisterNetEvent('bnd_lic:client:setup', applySetup)

CreateThread(function()
    Wait(1500)
    QBCore.Functions.TriggerCallback('bnd_lic:server:getSetup', applySetup)
end)

--------------------------------------------------------------------------------
-- 필기시험 창
--------------------------------------------------------------------------------
local function setUi(open)
    UiOpen = open
    SetNuiFocus(open, open)
    if not open then SendNUIMessage({ action = 'close' }) end
end

local function openExam()
    QBCore.Functions.TriggerCallback('bnd_lic:server:open', function(res)
        if not res then return end
        if res.state == 'has' then return QBCore.Functions.Notify('이미 운전면허가 있어요.', 'primary') end
        if res.state == 'wait' then return QBCore.Functions.Notify(('%d분 뒤에 다시 볼 수 있어요.'):format(res.minutes), 'error') end
        if res.state == 'nosetup' then return QBCore.Functions.Notify('관리자가 아직 실기 코스를 만들지 않았어요.', 'error') end
        setUi(true)
        SendNUIMessage({ action = 'open', data = res })
    end)
end

RegisterNUICallback('close', function(_, cb)
    setUi(false)
    cb({ ok = true })
end)

RegisterNUICallback('start', function(_, cb)
    QBCore.Functions.TriggerCallback('bnd_lic:server:startWritten', function(res)
        cb(res or { ok = false, error = '서버 응답이 없어요.' })
    end)
end)

RegisterNUICallback('submit', function(data, cb)
    QBCore.Functions.TriggerCallback('bnd_lic:server:submitWritten', function(res)
        cb(res or { ok = false, error = '서버 응답이 없어요.' })
    end, data)
end)

--------------------------------------------------------------------------------
-- 실기시험
--------------------------------------------------------------------------------
local function setRouteBlip()
    if Test.blip then RemoveBlip(Test.blip) end
    local p = Test.points[Test.index]
    Test.blip = AddBlipForCoord(p.x, p.y, p.z)
    SetBlipSprite(Test.blip, 1)
    SetBlipColour(Test.blip, 5)
    SetBlipRoute(Test.blip, true)
    SetBlipRouteColour(Test.blip, 5)
end

local function finishTest(passed, reason)
    if not Test then return end
    local t = Test
    Test = nil
    if t.blip then RemoveBlip(t.blip) end
    SendNUIMessage({ action = 'hud', show = false })
    TriggerServerEvent('bnd_lic:server:practicalResult', { passed = passed, penalty = t.penalty, reason = reason })
    CreateThread(function()
        Wait(passed and 1500 or 2500)
        local veh = t.veh
        if DoesEntityExist(veh) then
            local ped = PlayerPedId()
            if GetVehiclePedIsIn(ped, false) == veh then
                TaskLeaveVehicle(ped, veh, 0)
                Wait(2000)
            end
            SetEntityAsMissionEntity(veh, true, true)
            DeleteVehicle(veh)
        end
    end)
end

local function penalty(msg)
    Test.penalty = Test.penalty + 1
    PlaySoundFrontend(-1, 'CHECKPOINT_MISSED', 'HUD_MINI_GAME_SOUNDSET', true)
    QBCore.Functions.Notify(('감점 %d/%d · %s'):format(Test.penalty, Test.rules.MaxPenalty, msg), 'error', 4000)
    if Test.penalty > Test.rules.MaxPenalty then finishTest(false, 'penalty') end
end

--------------------------------------------------------------------------------
-- 면허 없으면 운전 못 함 (아이템이 아니라 캐릭터 정보로 확인)
--------------------------------------------------------------------------------
local function licensed()
    local pd = QBCore.Functions.GetPlayerData()
    local lic = pd and pd.metadata and pd.metadata.licences
    return type(lic) == 'table' and lic.driver == true
end

CreateThread(function()
    local lastWarn = 0
    while true do
        local sleep = 700
        if Config.RequireLicense and not Test and LocalPlayer.state.isLoggedIn then
            local ped = PlayerPedId()
            local veh = GetVehiclePedIsIn(ped, false)
            if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped and not Config.FreeClasses[GetVehicleClass(veh)] and not licensed() then
                sleep = 0
                DisableControlAction(0, 71, true) -- 앞으로
                DisableControlAction(0, 72, true) -- 브레이크 · 뒤로
                SetVehicleEngineOn(veh, false, true, true)
                if GetGameTimer() - lastWarn > 6000 then
                    lastWarn = GetGameTimer()
                    QBCore.Functions.Notify('운전면허가 없어서 운전할 수 없어요. 시청 옆 운전면허 시험장에서 면허를 따세요.', 'error', 5000)
                end
            end
        end
        Wait(sleep)
    end
end)

local function practicalLoop()
    local lastHud = 0
    while Test do
        local t = Test
        local ped = PlayerPedId()
        local veh = t.veh
        local now = GetGameTimer()

        if not DoesEntityExist(veh) or IsEntityDead(veh) or GetVehicleEngineHealth(veh) <= 0 then
            finishTest(false, 'destroyed')
            break
        end
        if now > t.endsAt then
            finishTest(false, 'time')
            break
        end

        local inCar = GetVehiclePedIsIn(ped, false) == veh
        if not inCar then
            t.outSince = t.outSince or now
            if now - t.outSince > t.rules.OutOfCarSeconds * 1000 then
                finishTest(false, 'left')
                break
            end
        else
            t.outSince = nil
            local kmh = GetEntitySpeed(veh) * 3.6
            if kmh > t.rules.SpeedLimit and now > t.speedGrace then
                t.speedGrace = now + 5000
                penalty(('과속 %dkm/h'):format(math.floor(kmh)))
            end
            local hp = GetVehicleBodyHealth(veh)
            if Test and t.health - hp >= t.rules.DamageStep then
                t.health = hp
                penalty('차량 파손')
            end
        end
        if not Test then break end

        local p = t.points[t.index]
        DrawMarker(1, p.x, p.y, p.z - 1.2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, t.rules.Radius * 2.0, t.rules.Radius * 2.0, 1.6, 255, 200, 0, 90, false, false, 2, false, nil, nil, false)
        local pos = GetEntityCoords(ped)
        if inCar and #(vector2(pos.x, pos.y) - vector2(p.x, p.y)) < t.rules.Radius and math.abs(pos.z - p.z) < 6.0 then
            PlaySoundFrontend(-1, 'CHECKPOINT_NORMAL', 'HUD_MINI_GAME_SOUNDSET', true)
            if t.index >= #t.points then
                finishTest(true)
                break
            end
            t.index = t.index + 1
            setRouteBlip()
        end

        if now - lastHud > 250 then
            lastHud = now
            SendNUIMessage({
                action = 'hud', show = true,
                point = t.index, total = #t.points,
                penalty = t.penalty, max = t.rules.MaxPenalty,
                left = math.max(0, math.floor((t.endsAt - now) / 1000)),
                limit = t.rules.SpeedLimit,
                speed = inCar and math.floor(GetEntitySpeed(veh) * 3.6) or 0,
            })
        end
        Wait(0)
    end
end

local function startPractical(r)
    local car = r.car
    QBCore.Functions.SpawnVehicle(r.vehicle, function(veh)
        SetVehicleNumberPlateText(veh, 'DRVTEST')
        SetEntityHeading(veh, car.h or 0.0)
        SetVehicleOnGroundProperly(veh)
        TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
        SetVehicleFuelLevel(veh, 100.0)
        for _, fuel in ipairs({ 'LegacyFuel', 'ps-fuel', 'cdn-fuel', 'lj-fuel' }) do
            if GetResourceState(fuel) == 'started' then
                pcall(function() exports[fuel]:SetFuel(veh, 100.0) end)
            end
        end
        TriggerEvent('vehiclekeys:client:SetOwner', QBCore.Functions.GetPlate(veh))
        SetVehicleEngineOn(veh, true, true, false)

        Test = {
            veh = veh, points = r.points, index = 1, penalty = 0, rules = r.rules,
            endsAt = GetGameTimer() + r.rules.TimeLimit * 1000,
            health = GetVehicleBodyHealth(veh), speedGrace = 0, outSince = nil,
        }
        setRouteBlip()
        QBCore.Functions.Notify(('실기시험 시작! 노란 지점 %d곳을 지나 출발 장소로 돌아오세요. 제한 속도 %dkm/h · 감점 %d번까지'):format(#r.points, r.rules.SpeedLimit, r.rules.MaxPenalty), 'primary', 12000)
        CreateThread(practicalLoop)
    end, vector4(car.x, car.y, car.z, car.h or 0.0), true, true)
end

RegisterNUICallback('practical', function(_, cb)
    setUi(false)
    cb({ ok = true })
    QBCore.Functions.TriggerCallback('bnd_lic:server:startPractical', function(res)
        if not res or not res.ok then
            return QBCore.Functions.Notify(res and res.error or '실기시험을 시작하지 못했어요.', 'error')
        end
        startPractical(res)
    end)
end)

RegisterCommand('liccancel', function()
    if Test then finishTest(false, 'cancel') end
end, false)

--------------------------------------------------------------------------------
-- 시험관 근처 확인
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local sleep = 1000
        if NpcPos and not Test then
            local pos = GetEntityCoords(PlayerPedId())
            local dist = #(pos - vector3(NpcPos.x, NpcPos.y, NpcPos.z))
            if dist < 60.0 and not NpcPed then
                createPed()
            elseif dist > 80.0 and NpcPed then
                deletePed()
            end
            if dist < 2.2 and not UiOpen then
                sleep = 0
                showPrompt('[E] 운전면허 시험')
                if IsControlJustReleased(0, 38) then
                    hidePrompt()
                    openExam()
                    Wait(500)
                end
            else
                hidePrompt()
                if dist < 15.0 then sleep = 200 end
            end
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    deletePed()
    hidePrompt()
    if UiOpen then SetNuiFocus(false, false) end
    if Test and Test.veh and DoesEntityExist(Test.veh) then DeleteVehicle(Test.veh) end
end)
