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

-- 이모트 (bnd_start 의 이모트 탭과 같은 목록이에요. 바꾸면 bnd_start 도 같이 바꿔 주세요)
Config.Emotes = {
    { label = '손 흔들기', dict = 'friends@frj@ig_1', anim = 'wave_a', flag = 49 },
    { label = '팔짱 끼기', dict = 'amb@world_human_hang_out_street@female_arms_crossed@base', anim = 'base', flag = 49 },
    { label = '경례', dict = 'mp_player_int_uppersalute', anim = 'mp_player_int_salute', flag = 49 },
    { label = '박수', dict = 'amb@world_human_cheering@male_a', anim = 'base', flag = 1 },
    { label = '엄지 척', dict = 'anim@mp_player_intincarthumbs_upbodhi@ps@', anim = 'enter', flag = 48 },
    { label = '손 들기', dict = 'random@mugging3', anim = 'handsup_standing_base', flag = 49 },
    { label = '생각하기', dict = 'misscarsteal4@aliens', anim = 'rehearsal_base_idle_director', flag = 49 },
    { label = '바닥에 앉기', dict = 'amb@world_human_picnic@male@base', anim = 'base', flag = 1 },
    { label = '무릎 꿇기', dict = 'amb@medic@standing@kneel@base', anim = 'base', flag = 1 },
    { label = '벽에 기대기', scenario = 'WORLD_HUMAN_LEANING' },
    { label = '담배 피우기', scenario = 'WORLD_HUMAN_SMOKING' },
    { label = '휴대폰 보기', scenario = 'WORLD_HUMAN_STAND_MOBILE' },
    { label = '누워서 쉬기', scenario = 'WORLD_HUMAN_SUNBATHE_BACK' },
    { label = '춤 1', dict = 'anim@amb@nightclub@mini@dance@dance_solo@male@var_a@', anim = 'high_center', flag = 1 },
    { label = '춤 2', dict = 'anim@amb@nightclub@mini@dance@dance_solo@male@var_b@', anim = 'high_center', flag = 1 },
}