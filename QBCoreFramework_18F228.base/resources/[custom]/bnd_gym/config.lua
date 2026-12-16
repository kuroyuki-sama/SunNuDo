Config = {}

Config.Seconds = 20        -- 운동 한 번 시간 (초)
Config.Gain = { low = 2, high = 1, highFrom = 50 } -- 잠수(폐활량): 능력치가 50 미만이면 +2, 50 이상이면 +1
-- 헬스장 운동 미니게임 (카멘 격돌처럼): 줄어드는 고리가 원에 딱 맞을 때 E
--   Rounds 번 중 Need 번 이상 맞히면 Good, 아니면 Bad 만큼 올라요
Config.Minigame = { Rounds = 5, Need = 4, Good = 2, Bad = 1,
    ShrinkMs = 1100,      -- 고리가 나와서 원에 맞을 때까지 (ms)
    PerfectMs = 90,       -- 이만큼 안에 누르면 Perfect
    GoodMs = 200 }        -- 이만큼 안이면 Good (넘으면 Miss)
Config.DailyCap = 8        -- 하루에 능력치 하나당 오를 수 있는 최대치
Config.Max = 100

-- 능력치: GTA 실제 능력치에 반영돼요
Config.Stats = {
    stamina = { label = '체력', gta = 'STAMINA' },          -- 오래 달리기
    strength = { label = '근력', gta = 'STRENGTH' },        -- 주먹 힘
    lung = { label = '폐활량', gta = 'LUNG_CAPACITY' },     -- 물속 숨 참기
}

-- 운동 자리 종류 (헬스장마다 바닥에 주황색 동그라미로 보여요)
Config.StationTypes = {
    weights = { label = '덤벨 운동',     stat = 'strength', scenario = 'WORLD_HUMAN_MUSCLE_FREE_WEIGHTS' },
    pushups = { label = '팔굽혀펴기',    stat = 'strength', scenario = 'WORLD_HUMAN_PUSH_UPS', mat = true },
    situps  = { label = '윗몸일으키기',  stat = 'stamina',  scenario = 'WORLD_HUMAN_SIT_UPS', mat = true },
    jog     = { label = '제자리 달리기', stat = 'stamina',  scenario = 'WORLD_HUMAN_JOG_STANDING' },
    yoga    = { label = '요가 호흡',     stat = 'lung',     scenario = 'WORLD_HUMAN_YOGA', mat = true },
}
Config.MatModel = 'prop_yoga_mat_01'   -- 팔굽혀펴기 · 윗몸일으키기 · 요가 자리에 까는 매트 (빈 글자면 안 깔아요, 헬스장마다 mats = false 로 끌 수 있어요)
Config.StationRadius = 1.2             -- 이만큼 가까이 가면 [E] 안내가 떠요 (m)

-- 헬스장 목록
--   blip      : 지도 표시 자리
--   stations  : 운동 자리 (type 은 위 StationTypes 중 하나, pos 는 서 있을 자리와 바라볼 방향)
--   머슬 비치는 맵에 원래 있는 운동 기구를 써서 stations 가 없어요.
--   2~4번은 모두 Pump & Run 헬스장 맵(MLO) 안이에요: [maps] 폴더의 lks_gym 이 켜져 있어야 해요.
--   3 · 4번은 같은 건물의 다른 구역이라 hideBlip = true (지도 표시 · 근처 판정 기준점은 그대로 써요)
--   ⚠️ 운동 자리는 아직 건물 기준점 근처에 임시로 놓았어요. 관리자가 헬스장 안 기구 옆에서
--      /gympoint 번호 1~5 로 맞춰 주세요. (지도 표시는 /gympoint 번호 blip)
Config.Gyms = {
    {
        label = '머슬 비치 헬스장',
        blip = vector3(-1201.0, -1568.0, 4.6),
        stations = {},
    },
    {
        label = 'Pump & Run 헬스장 (모닝우드)',
        blip = vector3(-1258.90, -360.75, 37.29),
        mats = false,   -- 헬스장 맵에 기구가 있어서 매트는 안 깔아요
        stations = {
            { type = 'weights', pos = vector4(-1261.90, -360.75, 38.29, 30.0) },
            { type = 'pushups', pos = vector4(-1260.40, -360.75, 38.29, 30.0) },
            { type = 'situps', pos = vector4(-1258.90, -360.75, 38.29, 30.0) },
            { type = 'jog', pos = vector4(-1257.40, -360.75, 38.29, 30.0) },
            { type = 'yoga', pos = vector4(-1255.90, -360.75, 38.29, 30.0) },
        },
    },
    {
        label = 'Pump & Run 헬스장 (2구역)',
        blip = vector3(-1258.90, -360.75, 37.29),
        hideBlip = true,   -- 2번과 같은 건물이라 지도 표시는 2번 것만 보여요
        mats = false,
        stations = {
            { type = 'weights', pos = vector4(-1261.90, -357.75, 38.29, 30.0) },
            { type = 'pushups', pos = vector4(-1260.40, -357.75, 38.29, 30.0) },
            { type = 'situps', pos = vector4(-1258.90, -357.75, 38.29, 30.0) },
            { type = 'jog', pos = vector4(-1257.40, -357.75, 38.29, 30.0) },
            { type = 'yoga', pos = vector4(-1255.90, -357.75, 38.29, 30.0) },
        },
    },
    {
        label = 'Pump & Run 헬스장 (3구역)',
        blip = vector3(-1258.90, -360.75, 37.29),
        hideBlip = true,   -- 2번과 같은 건물이라 지도 표시는 2번 것만 보여요
        mats = false,
        stations = {
            { type = 'weights', pos = vector4(-1261.90, -363.75, 38.29, 30.0) },
            { type = 'pushups', pos = vector4(-1260.40, -363.75, 38.29, 30.0) },
            { type = 'situps', pos = vector4(-1258.90, -363.75, 38.29, 30.0) },
            { type = 'jog', pos = vector4(-1257.40, -363.75, 38.29, 30.0) },
            { type = 'yoga', pos = vector4(-1255.90, -363.75, 38.29, 30.0) },
        },
    },
}

-- 맵에 원래 있는 운동 기구 자리 (GTA 가 정해 둔 운동 동작 자리)
-- 머슬 비치, 교도소 운동장, 군부대 등에 있어요.
Config.Equipment = {
    { scenario = 'PROP_HUMAN_SEAT_MUSCLE_BENCH_PRESS',        label = '벤치프레스', stat = 'strength' },
    { scenario = 'PROP_HUMAN_SEAT_MUSCLE_BENCH_PRESS_PRISON', label = '벤치프레스', stat = 'strength' },
    { scenario = 'PROP_HUMAN_MUSCLE_CHIN_UPS',                label = '턱걸이',     stat = 'stamina' },
    { scenario = 'PROP_HUMAN_MUSCLE_CHIN_UPS_PRISON',         label = '턱걸이',     stat = 'stamina' },
    { scenario = 'PROP_HUMAN_MUSCLE_CHIN_UPS_ARMY',           label = '턱걸이',     stat = 'stamina' },
    { scenario = 'WORLD_HUMAN_MUSCLE_FREE_WEIGHTS',           label = '덤벨 운동',  stat = 'strength' },
}

-- 폐활량: 물속에서 이만큼(초) 잠수하면 운동 한 번으로 쳐요
Config.SwimSeconds = 30
