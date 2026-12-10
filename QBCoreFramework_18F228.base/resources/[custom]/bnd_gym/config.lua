Config = {}

-- 지도 표시 (머슬 비치). 운동은 맵에 원래 있는 운동 기구라면 어디서든 할 수 있어요.
Config.Gym = { label = '머슬 비치 헬스장', coords = vector3(-1201.0, -1568.0, 4.6) }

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
