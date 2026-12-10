Config = {}

Config.Seconds = 20        -- 운동 한 번 시간 (초)
Config.Gain = { low = 2, high = 1, highFrom = 50 } -- 능력치가 50 미만이면 +2, 50 이상이면 +1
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
Config.MatModel = 'prop_yoga_mat_01'   -- 팔굽혀펴기 · 윗몸일으키기 · 요가 자리에 까는 매트 (빈 글자면 안 깔아요)
Config.StationRadius = 1.2             -- 이만큼 가까이 가면 [E] 안내가 떠요 (m)

-- 헬스장 목록
--   blip      : 지도 표시 자리
--   stations  : 운동 자리 (type 은 위 StationTypes 중 하나, pos 는 서 있을 자리와 바라볼 방향)
--   머슬 비치는 맵에 원래 있는 운동 기구를 써서 stations 가 없어요.
--   ⚠️ 2~4번 좌표는 추정값이에요. 관리자가 게임 안에서 /gympoint 로 맞춰 주세요.
Config.Gyms = {
    {
        label = '머슬 비치 헬스장',
        blip = vector3(-1201.0, -1568.0, 4.6),
        stations = {},
    },
    {
        label = '레기온 광장 야외 헬스장',
        blip = vector3(196.0, -934.0, 30.7),
        stations = {
            { type = 'weights', pos = vector4(190.0, -938.0, 30.7, 340.0) },
            { type = 'pushups', pos = vector4(192.5, -938.0, 30.7, 340.0) },
            { type = 'situps',  pos = vector4(195.0, -938.0, 30.7, 340.0) },
            { type = 'jog',     pos = vector4(197.5, -938.0, 30.7, 340.0) },
            { type = 'yoga',    pos = vector4(200.0, -938.0, 30.7, 340.0) },
        },
    },
    {
        label = '샌디쇼어 헬스장',
        blip = vector3(1863.0, 3705.0, 33.6),
        stations = {
            { type = 'weights', pos = vector4(1858.0, 3702.0, 33.6, 30.0) },
            { type = 'pushups', pos = vector4(1860.5, 3703.5, 33.6, 30.0) },
            { type = 'situps',  pos = vector4(1863.0, 3705.0, 33.6, 30.0) },
            { type = 'jog',     pos = vector4(1865.5, 3706.5, 33.6, 30.0) },
            { type = 'yoga',    pos = vector4(1868.0, 3708.0, 33.6, 30.0) },
        },
    },
    {
        label = '팔레토 베이 헬스장',
        blip = vector3(-420.0, 6030.0, 31.5),
        stations = {
            { type = 'weights', pos = vector4(-425.0, 6027.0, 31.5, 315.0) },
            { type = 'pushups', pos = vector4(-422.5, 6028.5, 31.5, 315.0) },
            { type = 'situps',  pos = vector4(-420.0, 6030.0, 31.5, 315.0) },
            { type = 'jog',     pos = vector4(-417.5, 6031.5, 31.5, 315.0) },
            { type = 'yoga',    pos = vector4(-415.0, 6033.0, 31.5, 315.0) },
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
