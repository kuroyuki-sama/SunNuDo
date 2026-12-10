Config = {}

Config.Key = 'F2'          -- 퀵슬롯 여는 키 (게임 설정 > 키 설정 > FiveM 에서 각자 바꿀 수 있어요)
Config.QuitKey = 'F5'      -- 지금 하는 업무 그만두기

-- 퀵슬롯에 나오는 음식 · 물 (가방에 있을 때만 나와요)
Config.Food = {
    'water_bottle', 'kurkakola', 'coffee',
    'sandwich', 'tosti', 'twerks_candy', 'snikkel_candy',
}

-- 직업 차고 (경찰서 · 병원): 근무 중인 그 직업만 차량 소환
Config.JobGarages = {
    {
        label = '미션로우 경찰서', job = 'police', c = vector3(452.0, -1019.0, 28.4), radius = 18.0,
        spawn = vector4(446.16, -1025.79, 28.23, 6.59),
        vehicles = { { model = 'police', label = '순찰차' }, { model = 'police2', label = '순찰차 (버팔로)' }, { model = 'police3', label = '순찰차 (인터셉터)' }, { model = 'policeb', label = '경찰 오토바이' } },
    },
    {
        label = '필박스 병원', job = 'ambulance', c = vector3(330.0, -580.0, 28.8), radius = 18.0,
        spawn = vector4(326.5, -576.0, 28.8, 340.0),
        vehicles = { { model = 'ambulance', label = '구급차' } },
    },
}

-- 마시는 것 (아이콘만 다르게)
Config.Drinks = { water_bottle = true, kurkakola = true, coffee = true }

-- 퀵슬롯 칸 최대 개수
Config.MaxSlots = 8
