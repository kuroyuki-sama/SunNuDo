-- 선누도: NPC · 차 · 헬기 없는 섬
local SCENARIO_GROUPS = {
    'LSA_Planes', 'SANDY_PLANES', 'GRAPESEED_PLANES', 'ALAMO_PLANES', 'Grapeseed_Planes', 'Sandy_Planes',
    'ARMY_HELI', 'MP_POLICE', 'Rampage1', 'QUARRY', 'BLIMP', 'FIB_GROUP_1', 'FIB_GROUP_2', 'SCRAP_SECURITY', 'LOST_BIKERS',
    'NG_Planes', 'Chumash_Ambulance', 'SEW_MACHINE', 'KORTZ_SECURITY', 'Observatory_Bikers', 'ng_planes',
}
local SCENARIO_TYPES = {
    'WORLD_VEHICLE_ATTRACTOR', 'WORLD_VEHICLE_AMBULANCE', 'WORLD_VEHICLE_BICYCLE_BMX', 'WORLD_VEHICLE_BICYCLE_BMX_BALLAS',
    'WORLD_VEHICLE_BICYCLE_BMX_FAMILY', 'WORLD_VEHICLE_BICYCLE_BMX_HARMONY', 'WORLD_VEHICLE_BICYCLE_BMX_VAGOS', 'WORLD_VEHICLE_BICYCLE_MOUNTAIN',
    'WORLD_VEHICLE_BICYCLE_ROAD', 'WORLD_VEHICLE_BIKE_OFF_ROAD_RACE', 'WORLD_VEHICLE_BIKER', 'WORLD_VEHICLE_BOAT_IDLE',
    'WORLD_VEHICLE_BOAT_IDLE_ALAMO', 'WORLD_VEHICLE_BOAT_IDLE_MARQUIS', 'WORLD_VEHICLE_BROKEN_DOWN', 'WORLD_VEHICLE_BUSINESSMEN',
    'WORLD_VEHICLE_HELI_LIFEGUARD', 'WORLD_VEHICLE_CLUCKIN_BELL_TRAILER', 'WORLD_VEHICLE_CONSTRUCTION_SOLO', 'WORLD_VEHICLE_CONSTRUCTION_PASSENGERS',
    'WORLD_VEHICLE_DRIVE_PASSENGERS', 'WORLD_VEHICLE_DRIVE_PASSENGERS_LIMITED', 'WORLD_VEHICLE_DRIVE_SOLO', 'WORLD_VEHICLE_FIRE_TRUCK',
    'WORLD_VEHICLE_EMPTY', 'WORLD_VEHICLE_MARIACHI', 'WORLD_VEHICLE_MECHANIC', 'WORLD_VEHICLE_MILITARY_PLANES_BIG',
    'WORLD_VEHICLE_MILITARY_PLANES_SMALL', 'WORLD_VEHICLE_PARK_PARALLEL', 'WORLD_VEHICLE_PARK_PERPENDICULAR', 'WORLD_VEHICLE_PARK_PERPENDICULAR_NOSE_IN',
    'WORLD_VEHICLE_POLICE_BIKE', 'WORLD_VEHICLE_POLICE_CAR', 'WORLD_VEHICLE_POLICE_NEXT_TO_CAR', 'WORLD_VEHICLE_QUARRY',
    'WORLD_VEHICLE_SALTON', 'WORLD_VEHICLE_SALTON_DIRT_BIKE', 'WORLD_VEHICLE_SECURITY_CAR', 'WORLD_VEHICLE_STREETRACE',
    'WORLD_VEHICLE_TOURBUS', 'WORLD_VEHICLE_TOURIST', 'WORLD_VEHICLE_TANDL', 'WORLD_VEHICLE_TRACTOR', 'WORLD_VEHICLE_TRACTOR_BEACH',
    'WORLD_VEHICLE_TRUCK_LOGS', 'WORLD_VEHICLE_TRUCKS_TRAILERS', 'WORLD_VEHICLE_DISTANT_EMPTY_GROUND', 'WORLD_HUMAN_SEAT_WALL',
}

CreateThread(function()
    for _, g in ipairs(SCENARIO_GROUPS) do SetScenarioGroupEnabled(g, false) end
    for _, t in ipairs(SCENARIO_TYPES) do SetScenarioTypeEnabled(t, false) end
    for i = 1, 15 do EnableDispatchService(i, false) end
    SetMaxWantedLevel(0)
    SetCreateRandomCops(false)
    SetCreateRandomCopsNotOnScenarios(false)
    SetCreateRandomCopsOnScenarios(false)
    SetGarbageTrucks(false)
    SetRandomBoats(false)
    SetRandomTrains(false)
    SetFarDrawVehicles(false)
    DistantCopCarSirens(false)
    SetDistantCarsEnabled(false)
    SetAudioFlag('PoliceScannerDisabled', true)
    SetAudioFlag('DisableFlightMusic', true)
end)

-- 매 프레임: 사람 · 차 밀도 0
CreateThread(function()
    while true do
        SetPedDensityMultiplierThisFrame(0.0)
        SetScenarioPedDensityMultiplierThisFrame(0.0, 0.0)
        SetVehicleDensityMultiplierThisFrame(0.0)
        SetRandomVehicleDensityMultiplierThisFrame(0.0)
        SetParkedVehicleDensityMultiplierThisFrame(0.0)
        SetAmbientVehicleRangeMultiplierThisFrame(0.0)
        Wait(0)
    end
end)

-- 몇 초마다: 주변에 이미 생긴 주차 차 생성기 지우고, 주인 없는 NPC 차 · 사람 정리
CreateThread(function()
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        RemoveVehiclesFromGeneratorsInArea(pos.x - 400.0, pos.y - 400.0, pos.z - 400.0, pos.x + 400.0, pos.y + 400.0, pos.z + 400.0)
        SetPlayerWantedLevel(PlayerId(), 0, false)
        SetPlayerWantedLevelNow(PlayerId(), false)
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            local pt = GetEntityPopulationType(veh)
            -- 열차(지하철 칸 포함)는 절대 지우지 않아요 (지우면 지하철이 반토막 나요)
            if pt >= 1 and pt <= 5 and GetVehicleClass(veh) ~= 21 and NetworkHasControlOfEntity(veh) then
                local driver = GetPedInVehicleSeat(veh, -1)
                if driver == 0 or not IsPedAPlayer(driver) then
                    if driver ~= 0 then DeleteEntity(driver) end
                    SetEntityAsMissionEntity(veh, true, true)
                    DeleteVehicle(veh)
                end
            end
        end
        for _, ped in ipairs(GetGamePool('CPed')) do
            if not IsPedAPlayer(ped) then
                local pt = GetEntityPopulationType(ped)
                if pt >= 1 and pt <= 5 and NetworkHasControlOfEntity(ped) then DeleteEntity(ped) end
            end
        end
        Wait(3000)
    end
end)

--------------------------------------------------------------------------------
-- NPC 소리 없애기: NPC 는 없어도 동네마다 깔리는 "사람 웅성거림 · 먼 사이렌 · 경보 · 경찰 무전" 소리가
-- 게임에 따로 있어서 가끔 들렸어요. 도시 배경 소리(앰비언스)를 끄고, 경보 · 무전 · 원래 남아 있는 NPC 말소리를 막아요.
--   /npcsound on  → 다시 들리게 (내 컴퓨터에만 저장) · /npcsound off → 다시 끄기
--------------------------------------------------------------------------------
local MUTE_SCENE = 'FBI_HEIST_H5_MUTE_AMBIENCE_SCENE'   -- 도시 배경 소리(군중 · 먼 차 소리)를 끄는 게임 기본 오디오 장면
local muteOn = GetResourceKvpInt('npcsound') ~= 1        -- 기본: 끔

local function applyMute()
    if muteOn then
        if not IsAudioSceneActive(MUTE_SCENE) then StartAudioScene(MUTE_SCENE) end
    elseif IsAudioSceneActive(MUTE_SCENE) then
        StopAudioScene(MUTE_SCENE)
    end
end

CreateThread(function()
    SetAudioFlag('WantedMusicDisabled', true)
    SetAudioFlag('DisableFlightMusic', true)
    SetAudioFlag('PoliceScannerDisabled', true)
    while true do
        applyMute()
        if muteOn then
            DistantCopCarSirens(false)
            CancelCurrentPoliceReport()
            StopAllAlarms(true)
            -- 지우기 전에 잠깐 남은 NPC (동물 포함) 말소리 · 짖는 소리 멈추기
            for _, ped in ipairs(GetGamePool('CPed')) do
                local pt = GetEntityPopulationType(ped)
                if not IsPedAPlayer(ped) and pt >= 1 and pt <= 5 then
                    StopCurrentPlayingAmbientSpeech(ped)
                    DisablePedPainAudio(ped, true)
                    SetPedCanPlayAmbientAnims(ped, false)
                end
            end
        end
        Wait(2000)
    end
end)

RegisterCommand('npcsound', function(_, args)
    local a = tostring(args[1] or ''):lower()
    if a == 'on' then muteOn = false SetResourceKvpInt('npcsound', 1)
    elseif a == 'off' then muteOn = true SetResourceKvpInt('npcsound', 0)
    else
        TriggerEvent('chat:addMessage', { args = { 'NPC 소리', muteOn and '지금 꺼져 있어요. /npcsound on 으로 다시 켜요.' or '지금 켜져 있어요. /npcsound off 로 꺼요.' } })
        return
    end
    applyMute()
    TriggerEvent('chat:addMessage', { args = { 'NPC 소리', muteOn and '도시 배경 소리를 껐어요.' or '도시 배경 소리를 다시 켰어요.' } })
end, false)

AddEventHandler('onResourceStop', function(r)
    if r == GetCurrentResourceName() and IsAudioSceneActive(MUTE_SCENE) then StopAudioScene(MUTE_SCENE) end
end)
