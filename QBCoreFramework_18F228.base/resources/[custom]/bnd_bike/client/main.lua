local QBCore = exports['qb-core']:GetCoreObject()

-- 금액 읽기 쉽게: 25000원 → 25,000원
local function commas(s)
    return (tostring(s):gsub('(%d+)원', function(n)
        local r = n:reverse():gsub('(%d%d%d)', '%1,'):reverse()
        if r:sub(1, 1) == ',' then r = r:sub(2) end
        return r .. '원'
    end))
end


local Stations = {}
local Blips, Racks = {}, {}
local MyBike = nil
local Current = nil
local PromptText = nil

RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

local function setPrompt(text)
    if PromptText == text then return end
    PromptText = text
    if text then exports['qb-core']:DrawText(text, 'left') else exports['qb-core']:HideText() end
end

local function clearWorld()
    for _, b in ipairs(Blips) do RemoveBlip(b) end
    for _, r in pairs(Racks) do if DoesEntityExist(r) then DeleteEntity(r) end end
    Blips, Racks = {}, {}
end

local function applyStations(list)
    clearWorld()
    Stations = type(list) == 'table' and list or {}
    if not Config.Blips then return end
    for _, s in ipairs(Stations) do
        local b = AddBlipForCoord(s.x, s.y, s.z)
        SetBlipSprite(b, 226)
        SetBlipColour(b, 3)
        SetBlipScale(b, 0.7)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('자전거 대여소')
        EndTextCommandSetBlipName(b)
        Blips[#Blips + 1] = b
    end
end

RegisterNetEvent('bnd_bike:client:stations', applyStations)

CreateThread(function()
    Wait(1500)
    QBCore.Functions.TriggerCallback('bnd_bike:server:stations', applyStations)
end)

--------------------------------------------------------------------------------
-- 빌리기 메뉴 / 자전거 꺼내기
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_bike:client:pick', function(index)
    TriggerServerEvent('bnd_bike:server:rent', index)
end)

local function openMenu(station)
    local menu = { { header = '자전거 대여소 · ' .. (station.label or ''), txt = ('지금은 돈을 안 내요. 반납할 때 탄 시간만큼 계좌에서 빠져요 (%d분마다).'):format(Config.Unit or 10), isMenuHeader = true } }
    for i, b in ipairs(Config.Bikes) do
        menu[#menu + 1] = {
            header = b.label,
            txt = commas(('%d분마다 %d원'):format(Config.Unit or 10, b.rate)),
            params = { event = 'bnd_bike:client:pick', args = i },
        }
    end
    exports['qb-menu']:openMenu(menu)
end

-- 자전거 꺼낼 자리 찾기: 대여소 앞 → 뒤 → 옆 순서로, 벽이 없고 비어 있는 곳
--   (GTA 방향: 앞쪽은 (-sin, cos) 이에요)
local function blocked(from, to, ped)
    for _, dz in ipairs({ -0.4, 0.3 }) do
        local h = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z + dz, to.x, to.y, to.z + dz, 1 | 16, ped, 4)
        local _, hit = GetShapeTestResult(h)
        if hit == 1 or hit == true then return true end
    end
    return false
end

local function findSpot(s)
    local ped = PlayerPedId()
    local base = vector3(s.x, s.y, s.z)
    local r = math.rad(s.h or 0.0)
    local fx, fy = -math.sin(r), math.cos(r)   -- 앞
    local rx, ry = fy, -fx                     -- 오른쪽
    local tries = { { fx, fy, 1.8 }, { -fx, -fy, 1.8 }, { rx, ry, 1.6 }, { -rx, -ry, 1.6 }, { fx, fy, 3.0 } }
    for _, t in ipairs(tries) do
        local x, y = s.x + t[1] * t[3], s.y + t[2] * t[3]
        local found, gz = GetGroundZFor_3dCoord(x, y, s.z + 1.5, false)
        if found and math.abs(gz - (s.z - 1.0)) < 1.5 then
            local spot = vector3(x, y, gz + 1.0)
            if not blocked(base, spot, ped) and not IsAnyVehicleNearPoint(x, y, gz + 0.5, 1.2) then
                return vector4(x, y, gz + 0.3, s.h or 0.0)
            end
        end
    end
    -- 빈 곳이 없으면 내가 서 있는 자리에 (어차피 바로 타요)
    local p = GetEntityCoords(ped)
    return vector4(p.x, p.y, p.z - 0.7, GetEntityHeading(ped))
end

RegisterNetEvent('bnd_bike:client:spawn', function(model, s)
    local at = findSpot(s)
    QBCore.Functions.SpawnVehicle(model, function(veh)
        SetVehicleNumberPlateText(veh, ('RENT%04d'):format(math.random(0, 9999)))
        SetEntityAsMissionEntity(veh, true, true)
        SetVehicleOnGroundProperly(veh)
        TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
        TriggerEvent('vehiclekeys:client:SetOwner', QBCore.Functions.GetPlate(veh))
        MyBike = veh
        TriggerServerEvent('bnd_bike:server:spawned', VehToNet(veh))
    end, at, true, false)
end)

--------------------------------------------------------------------------------
-- 주변 살피기 + 키 입력
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local found = nil
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        for i, s in ipairs(Stations) do
            local d = #(pos - vector3(s.x, s.y, s.z))
            -- 자전거 거치대 모양 (있을 때만)
            if d < 60.0 and not Racks[i] then
                local hash = joaat('prop_bikerack_2')
                if IsModelInCdimage(hash) then
                    RequestModel(hash)
                    local timeout = GetGameTimer() + 3000
                    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(10) end
                    if HasModelLoaded(hash) then
                        Racks[i] = CreateObject(hash, s.x, s.y, s.z - 1.0, false, false, false)
                        SetEntityHeading(Racks[i], s.h or 0.0)
                        PlaceObjectOnGroundProperly(Racks[i])
                        FreezeEntityPosition(Racks[i], true)
                        SetModelAsNoLongerNeeded(hash)
                    end
                end
            elseif d > 80.0 and Racks[i] then
                if DoesEntityExist(Racks[i]) then DeleteEntity(Racks[i]) end
                Racks[i] = nil
            end

            if not found then
                local veh = GetVehiclePedIsIn(ped, false)
                if veh ~= 0 and veh == MyBike and d < 6.0 then
                    found = { prompt = '[E] 자전거 반납 (탄 시간만큼 계좌에서)', run = function()
                        TaskLeaveVehicle(ped, veh, 0)
                        Wait(1200)
                        TriggerServerEvent('bnd_bike:server:return')
                    end }
                elseif veh == 0 and d < 2.5 and MyBike then
                    -- 빌린 자전거가 있으면: 자전거를 안 가지고 와도 여기서 반납
                    found = { prompt = '[E] 자전거 반납 (자전거 없이도 돼요 · 탄 시간만큼 계좌에서)', run = function()
                        TriggerServerEvent('bnd_bike:server:return')
                    end }
                elseif veh == 0 and d < 2.5 then
                    found = { prompt = '[E] 자전거 빌리기', run = function() openMenu(s) end }
                end
            end
        end
        Current = found
        Wait(Current and 100 or 400)
    end
end)

CreateThread(function()
    while true do
        if Current then
            setPrompt(Current.prompt)
            if IsControlJustReleased(0, 38) then
                local a = Current
                Current = nil
                setPrompt(nil)
                a.run()
                Wait(500)
            end
            Wait(0)
        else
            setPrompt(nil)
            Wait(250)
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    clearWorld()
    setPrompt(nil)
end)

-- 자전거 속도: 자전거(차종 13) 운전석에 있을 때 힘 +Config.SpeedPercent% (매 프레임 걸어야 하는 네이티브)
CreateThread(function()
    while true do
        local sleep = 1000
        local pct = tonumber(Config.SpeedPercent) or 0
        if pct > 0 then
            local ped = PlayerPedId()
            local veh = GetVehiclePedIsIn(ped, false)
            if veh ~= 0 and GetVehicleClass(veh) == 13 and GetPedInVehicleSeat(veh, -1) == ped then
                sleep = 0
                SetVehicleCheatPowerIncrease(veh, 1.0 + pct / 100.0)
            end
        end
        Wait(sleep)
    end
end)

-- 반납이 끝나면 빌린 자전거 기록을 지워요
RegisterNetEvent('bnd_bike:client:returned', function() MyBike = nil end)
