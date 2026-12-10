local QBCore = exports['qb-core']:GetCoreObject()

local pumpHashes = {}
for _, m in ipairs(Config.PumpModels) do pumpHashes[#pumpHashes + 1] = GetHashKey(m) end

local fueling = false
local uiOpen = false
local promptShown = false
local target = nil   -- 주유할 차

--------------------------------------------------------------------------------
-- 기름 읽기 · 넣기 (다른 모드도 쓸 수 있게 내보내요: LegacyFuel 과 같은 이름)
--------------------------------------------------------------------------------
local function getFuel(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return 0.0 end
    local st = Entity(veh).state.fuel
    if st ~= nil then return st + 0.0 end
    return GetVehicleFuelLevel(veh) + 0.0
end

local function setFuel(veh, v)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    v = math.max(0.0, math.min(100.0, tonumber(v) or 0.0))
    SetVehicleFuelLevel(veh, v)
    if NetworkGetEntityIsNetworked(veh) then
        Entity(veh).state:set('fuel', v, true)
    end
end

exports('GetFuel', getFuel)
exports('SetFuel', setFuel)
AddEventHandler('__cfx_export_LegacyFuel_GetFuel', function(setCB) setCB(getFuel) end)
AddEventHandler('__cfx_export_LegacyFuel_SetFuel', function(setCB) setCB(setFuel) end)

--------------------------------------------------------------------------------
-- 달리면 기름이 닳아요
--------------------------------------------------------------------------------
CreateThread(function()
    local warned = false
    while true do
        local sleep = 1000
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
            local class = GetVehicleClass(veh)
            local mult = Config.ClassMultiplier[class] or 1.0
            if mult > 0 then
                if Entity(veh).state.fuel == nil then
                    setFuel(veh, math.random(Config.StartFuel[1], Config.StartFuel[2]) + 0.0)
                end
                local fuel = getFuel(veh)
                if GetIsVehicleEngineRunning(veh) and fuel > 0 then
                    local rpm = GetVehicleCurrentRpm(veh)
                    local use = Config.Usage / 60.0 * mult * (rpm ^ 1.5)
                    fuel = math.max(0.0, fuel - use)
                    setFuel(veh, fuel)
                end
                if fuel <= 0.0 then
                    sleep = 0
                    SetVehicleEngineOn(veh, false, true, true)
                    DisableControlAction(0, 71, true)
                    if not warned then
                        warned = true
                        QBCore.Functions.Notify('기름이 떨어졌어요! 주유소에서 기름을 넣어야 해요.', 'error', 6000)
                    end
                else
                    warned = false
                    -- 기름 상태를 차에 맞춰 두기 (다른 모드가 바꿨을 때)
                    if math.abs(GetVehicleFuelLevel(veh) - fuel) > 1.0 then SetVehicleFuelLevel(veh, fuel) end
                end
            end
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 주유기 찾기
--------------------------------------------------------------------------------
local function nearPump(pos)
    for _, h in ipairs(pumpHashes) do
        local obj = GetClosestObjectOfType(pos.x, pos.y, pos.z, Config.PumpDistance, h, false, false, false)
        if obj ~= 0 then return obj end
    end
    return nil
end

local function nearVehicle(pos)
    local last = GetVehiclePedIsIn(PlayerPedId(), true)
    if last ~= 0 and DoesEntityExist(last) and #(GetEntityCoords(last) - pos) <= Config.VehicleDistance then return last end
    local veh, dist = QBCore.Functions.GetClosestVehicle(pos)
    if veh and veh ~= -1 and veh ~= 0 and dist and dist <= Config.VehicleDistance then return veh end
    return nil
end

local function commas(n)
    local s = tostring(math.floor(n))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if r:sub(1, 1) == ',' then r = r:sub(2) end
    return r
end

local function hidePrompt()
    if promptShown then
        promptShown = false
        exports['qb-core']:HideText()
    end
end

CreateThread(function()
    while true do
        local sleep = 600
        local ped = PlayerPedId()
        if not fueling and not uiOpen and not IsPedInAnyVehicle(ped, false) and LocalPlayer.state.isLoggedIn then
            local pos = GetEntityCoords(ped)
            local pump = nearPump(pos)
            local veh = pump and nearVehicle(pos)
            if pump and veh and (Config.ClassMultiplier[GetVehicleClass(veh)] or 1.0) > 0 then
                sleep = 0
                target = veh
                if not promptShown then
                    promptShown = true
                    exports['qb-core']:DrawText(('[E] 주유하기 · 1%%당 %s원'):format(commas(Config.PricePerPercent)), 'left')
                end
                if IsControlJustReleased(0, 38) then
                    hidePrompt()
                    local pd = QBCore.Functions.GetPlayerData()
                    uiOpen = true
                    SetNuiFocus(true, true)
                    SendNUIMessage({ action = 'open', fuel = getFuel(veh), price = Config.PricePerPercent,
                        cash = pd.money and pd.money.cash or 0, bank = pd.money and pd.money.bank or 0,
                        plate = QBCore.Functions.GetPlate(veh) })
                end
            elseif pump then
                sleep = 0
                if not promptShown then
                    promptShown = true
                    exports['qb-core']:DrawText('주유할 차를 주유기 옆에 세워 주세요', 'left')
                end
            else
                hidePrompt()
            end
        else
            hidePrompt()
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 주유하기
--------------------------------------------------------------------------------
local function closeUi()
    uiOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

RegisterNUICallback('close', function(_, cb)
    closeUi()
    cb('ok')
end)

RegisterNUICallback('fuel', function(d, cb)
    cb('ok')
    closeUi()
    local veh = target
    local percent = math.floor(tonumber(d.percent) or 0)
    if not veh or not DoesEntityExist(veh) or percent < 1 then return end
    local start = getFuel(veh)
    percent = math.min(percent, math.floor(100 - start))
    if percent < 1 then return QBCore.Functions.Notify('기름이 이미 가득 차 있어요.', 'primary') end
    if GetIsVehicleEngineRunning(veh) then SetVehicleEngineOn(veh, false, true, true) end
    fueling = true
    local ped = PlayerPedId()
    TaskTurnPedToFaceEntity(ped, veh, 800)
    Wait(800)
    QBCore.Functions.Progressbar('bnd_fuel', ('기름 넣는 중... (%d%%)'):format(percent), math.floor(percent * Config.SecondsPerPercent * 1000) + 1500,
        false, true,
        { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
        { animDict = 'timetable@gardener@filling_can', anim = 'gar_ig_5_filling_can', flags = 49 },
        { model = 'prop_cs_fuel_nozle', bone = 28422, coords = vector3(0.0, 0.0, 0.0), rotation = vector3(0.0, 0.0, 0.0) },
        {},
        function()
            QBCore.Functions.TriggerCallback('bnd_fuel:server:pay', function(res)
                fueling = false
                if res and res.ok then
                    setFuel(veh, getFuel(veh) + percent)
                else
                    QBCore.Functions.Notify((res and res.error) or '주유하지 못했어요.', 'error')
                end
            end, percent, d.method)
            StopAnimTask(ped, 'timetable@gardener@filling_can', 'gar_ig_5_filling_can', 1.0)
        end,
        function()
            fueling = false
            StopAnimTask(ped, 'timetable@gardener@filling_can', 'gar_ig_5_filling_can', 1.0)
            QBCore.Functions.Notify('주유를 멈췄어요. 돈은 나가지 않았어요.', 'error')
        end)
end)

--------------------------------------------------------------------------------
-- 지도에 주유소
--------------------------------------------------------------------------------
CreateThread(function()
    if not Config.ShowBlips then return end
    for _, c in ipairs(Config.Stations) do
        local b = AddBlipForCoord(c.x, c.y, c.z)
        SetBlipSprite(b, 361)
        SetBlipScale(b, 0.6)
        SetBlipColour(b, 1)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(Config.BlipLabel)
        EndTextCommandSetBlipName(b)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if uiOpen then SetNuiFocus(false, false) end
    hidePrompt()
end)
