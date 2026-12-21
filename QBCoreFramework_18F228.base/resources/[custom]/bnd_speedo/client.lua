local QBCore = exports['qb-core']:GetCoreObject()

local shown = false

-- 안전벨트 (qb-smallresources 안전벨트가 알려 줘요) → 계기판 경고등 · 삐 소리
local belted = false
AddEventHandler('seatbelt:client:ToggleSeatbelt', function(on) belted = on == true end)
local NO_BELT = { [8] = true, [13] = true, [14] = true, [15] = true, [16] = true, [21] = true }   -- 오토바이 · 자전거 · 보트 · 헬기 · 비행기 · 기차
local BEEP_SPEED = 15   -- 이 속도(km/h) 넘게 달리는데 안 매면 삐삐

local function started(r) return GetResourceState(r) == 'started' end

local function fuelOf(veh)
    if started('bnd_fuel') then
        local ok, f = pcall(function() return exports['bnd_fuel']:GetFuel(veh) end)
        if ok and f then return f end
    end
    return GetVehicleFuelLevel(veh)
end

-- 아래쪽 키 안내 (업무 중이면 F5, 지게차면 포크 조작)
local function hints(veh)
    local list = {}
    if GetEntityModel(veh) == GetHashKey('forklift') then
        list[#list + 1] = { label = '지게차 포크 올리기', key = 'L SHIFT' }
        list[#list + 1] = { label = '지게차 포크 내리기', key = 'L CTRL' }
    end
    if started('bnd_quickslot') then
        local ok, has = pcall(function() return exports['bnd_quickslot']:HasJob() end)
        if ok and has then list[#list + 1] = { label = '작업 중단', key = 'F5' } end
    end
    return list
end

CreateThread(function()
    local tick = 0
    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped and not IsPauseMenuActive() and LocalPlayer.state.isLoggedIn ~= false then
            local cls = GetVehicleClass(veh)
            local isBike = cls == 13
            tick = tick + 1
            SendNUIMessage({
                action = 'car',
                speed = math.floor(GetEntitySpeed(veh) * 3.6 + 0.5),
                rpm = isBike and 0.0 or GetVehicleCurrentRpm(veh),
                gear = GetVehicleCurrentGear(veh),
                fuel = isBike and -1 or fuelOf(veh),
                engine = GetVehicleEngineHealth(veh),
                -- 내구도 = 엔진 · 차체 상태 평균 (0~100%)
                durability = math.max(0, math.min(100, (math.max(0, GetVehicleEngineHealth(veh)) + math.max(0, GetVehicleBodyHealth(veh))) / 20)),
                on = GetIsVehicleEngineRunning(veh),
                belt = NO_BELT[cls] and 'none' or (belted and 'on' or 'off'),
                beep = not NO_BELT[cls] and not belted and GetIsVehicleEngineRunning(veh) and GetEntitySpeed(veh) * 3.6 > BEEP_SPEED,
                hints = (tick % 5 == 0 or not shown) and hints(veh) or nil,
            })
            shown = true
            Wait(80)
        else
            if shown then SendNUIMessage({ action = 'hide' }) shown = false end
            if veh == 0 then belted = false end
            Wait(400)
        end
    end
end)

-- 지게차 포크: L SHIFT 올리기 · L CTRL 내리기
CreateThread(function()
    local FORK = GetHashKey('forklift')
    local h = 0.0
    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetEntityModel(veh) == FORK and GetPedInVehicleSeat(veh, -1) == ped then
            local dt = GetFrameTime()
            if IsControlPressed(0, 21) then h = math.min(1.0, h + dt * 0.45) end
            if IsControlPressed(0, 36) then h = math.max(0.0, h - dt * 0.45) end
            SetForkliftForkHeight(veh, h)
            Wait(0)
        else
            h = 0.0
            Wait(500)
        end
    end
end)

-- 총 탄약 (오른쪽 아래): 장탄 수 크게 · 아래에 남은 탄약 · GTA 기본 탄약 표시는 숨겨요
CreateThread(function()
    local showing, last = false, ''
    while true do
        local ped = PlayerPedId()
        local wep = GetSelectedPedWeapon(ped)
        local armed = IsPedArmed(ped, 4) and not IsPauseMenuActive() and not LocalPlayer.state.bnd_cinema and not IsEntityDead(ped)
        if armed then
            HideHudComponentThisFrame(2)    -- GTA 기본 무기 · 탄약 표시
            HideHudComponentThisFrame(20)   -- 무기 정보
            local _, clip = GetAmmoInClip(ped, wep)
            local total = GetAmmoInPedWeapon(ped, wep)
            local max = GetMaxAmmoInClip(ped, wep, true)
            local key = clip .. ':' .. total .. ':' .. tostring(shown)
            if key ~= last or not showing then
                last, showing = key, true
                SendNUIMessage({ action = 'ammo', show = true, clip = clip, reserve = math.max(0, total - clip), max = max })
            end
            Wait(0)
        else
            if showing then SendNUIMessage({ action = 'ammo', show = false }) showing, last = false, '' end
            Wait(250)
        end
    end
end)

-- 스태미나: 달려서 줄어들면 캐릭터 오른쪽 아래에 원형 게이지 (다 차면 잠깐 뒤 사라져요)
CreateThread(function()
    local showing, fullAt = false, 0
    while true do
        local ped = PlayerPedId()
        local stam = 100 - GetPlayerSprintStaminaRemaining(PlayerId())   -- 이 값은 '쓴 양'이라 100 에서 빼요
        local ok = not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) and not IsPauseMenuActive()
            and not LocalPlayer.state.bnd_cinema and not IsPedSwimmingUnderWater(ped)
        local want = ok and (stam < 99.5 or GetGameTimer() - fullAt < 1200)
        if stam < 99.5 then fullAt = GetGameTimer() end
        if want then
            -- 캐릭터 허리 오른쪽 (카메라 기준 오른쪽) 아래
            local c = GetEntityCoords(ped)
            local r = GetGameplayCamRot(2)
            local yaw = math.rad(r.z)
            local right = vector3(math.cos(yaw), math.sin(yaw), 0.0)
            local p = c + right * 0.55 + vector3(0.0, 0.0, -0.35)
            local on, x, y = GetScreenCoordFromWorldCoord(p.x, p.y, p.z)
            SendNUIMessage({ action = 'stam', show = on, v = stam, x = x, y = y })
            showing = true
            Wait(16)
        else
            if showing then SendNUIMessage({ action = 'stam', show = false }) showing = false end
            Wait(200)
        end
    end
end)
