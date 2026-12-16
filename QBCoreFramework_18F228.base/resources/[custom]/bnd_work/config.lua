Config = {}

Config.Command = 'work'

-- 일 피로(스트레스): 시민 업무를 하는 동안에만 쌓여요 (운전 · 총 쏘기로는 안 쌓여요)
--   평균 30분 일하면 100(가득) → 그 상태에선 일을 못 해요 → 15분쯤 쉬면 (가만히 서 있거나 앉기 · bnd_drunk) 다 풀려요
Config.WorkStress = {
    Enabled = true,
    FullMinutes = 30,     -- 이만큼 일하면 스트레스 100
    ActiveSeconds = 120,  -- 마지막 작업에서 이 시간 안이면 '일하는 중' 으로 쳐요 (경로 일 · 트럭 운송은 진행 중 내내)
    Block = 100,          -- 스트레스가 이 이상이면 일을 못 해요
}

-- 직장(경찰 · EMS · 시청 · 교통정비공사 · 방송국 등 '시민' 이 아닌 직업)이 있는 사람은 출근 중엔 시민 업무를 못 해요
--   퇴근하면 할 수 있어요. Except 에 직업 이름을 넣으면 그 직업은 출근 중에도 할 수 있어요 (예: { reporter = true })
Config.DutyBlock = {
    Enabled = true,
    Except = {},
}
-- /work : 시민 직업 목록과 길 안내
Config.Blips = true       -- 일터를 지도에 표시

--------------------------------------------------------------------------------
-- 시민 직업 7가지 (12-13 택배 배달 뺌 · 트럭 운송은 bnd_trucking) (직업 배정 없이 누구나 가서 일할 수 있어요)
--   gather : 일하면 가방에 쌓이고, 판매소 NPC 에게 팔아요 (채광, 벌목, 낚시, 요리)
--   task   : 작업 지점을 끝낼 때마다 바로 돈이 들어와요 (노가다, 청소)
--   route  : (보증금이 있으면 내고) 일 차를 받아 지도에 뜨는 곳을 돌아요 (운송, 환경미화)
-- 위치는 관리자가 게임 안에서 /worksethub, /worksetzone, /worksetcar(일 차 나오는 곳) 로 옮길 수 있어요.
--------------------------------------------------------------------------------
Config.Jobs = {
    mining = {
        label = '채광', type = 'gather', order = 2,
        desc = '채석장에서 광석을 캐서 판매소에 팔아요. (돌, 구리, 철, 금)',
        center = vector3(2955.0, 2775.0, 41.5), radius = 30.0, nodes = 6,
        hub = vector4(2950.0, 2750.0, 43.0, 0.0), hubLabel = '광석 판매소', ped = 's_m_y_construct_01',
        blip = { sprite = 618, colour = 5 },
        action = { prompt = '[E] 광석 캐기', label = '광석 캐는 중...', seconds = 10, scenario = 'WORLD_HUMAN_CONST_DRILL',
            gap = 4, minigame = { target = 3, speed = 3 } },   -- 미니게임: 스페이스바 타이밍 3번 성공 (client/mining.lua)
        prop = 'prop_rock_4_a', propScale = 0.25,   -- 바위 크기 (1.0 = 원래 크기)
        gain = { 1, 2 }, capacity = 40, unit = '광석',
        
        -- 광석 종류 (chance = 나올 확률 %, price = 1개 판매 가격 범위)
        ores = {
            { name = '돌멩이', item = 'stone',chance = 50, price = { 5000, 8000 } },
            { name = '구리광석', item = 'copper_ore', chance = 30, price = { 10000, 15000 } },
            { name = '철광석', item = 'iron_ore', chance = 15, price = { 20000, 30000 } },
            { name = '금광석', item = 'gold_ore', chance = 5, price = { 50000, 80000 } },
        },
    },
    garbage = {
        label = '환경미화', type = 'route', mode = 'garbage', order = 3,
        desc = '쓰레기차를 받아 동네 쓰레기를 수거해요.',
        hub = vector4(-313.84, -1522.82, 27.56, 260.0), hubLabel = '환경미화 센터', ped = 's_m_y_garbage',
        blip = { sprite = 318, colour = 25 },
        vehicle = 'trash', deposit = 0,      -- 차 보증금 (0 = 없음)
        minDist = 400, maxDist = 1200,
        bags = { 2, 4 },                        -- 한 곳에서 실을 봉투 수
        pay = { 200000, 250000 }, distanceBonus = 0,   -- 한 곳(건)마다 20~25만원 · 차를 반납할 때 한꺼번에 정산 (일 화면엔 건수만)
    },
    logging = {
        label = '벌목', type = 'gather', order = 4,
        desc = '팔레토 숲에서 나무를 베어 목재를 팔아요.',
        center = vector3(-552.0, 5348.0, 74.5), radius = 35.0, nodes = 6,
        hub = vector4(-572.19, 5366.80, 70.22, 346.19), hubLabel = '목재 판매소', ped = 's_m_m_lathandy_01',
        blip = { sprite = 85, colour = 25 },
        action = { prompt = '[E] 나무 베기', label = '나무 베는 중...', seconds = 10, scenario = 'WORLD_HUMAN_HAMMERING',
            gap = 4, minigame = { target = 3, speed = 3 } },   -- 미니게임: 스페이스바 타이밍 3번 성공 (client/logging.lua)
        prop = 'prop_logpile_01',
        item = 'wood', -- ★ 인벤토리 아이템 이름
        gain = { 1, 2 },        -- 한 번 벨 때 목재 1~2개 (무작위)
        -- 나무 자리: 관리자가 /workspot 벌목 add 로 원하는 곳에 하나씩 찍어요 (찍은 게 있으면 그 자리만 써요 · 없으면 일터 둘레에 무작위)
        respawn = 60,           -- 벤 나무가 그 자리에 다시 생기는 시간 (초)
        -- 덤 (한 번 굴려서 하나만): 사과 10% · 벌집 10% · 벌이 든 벌집 5% (벌집 주고 피 반 깎임)
        extras = {
            { item = 'apple', name = '사과', chance = 10 },
            { item = 'beehive', name = '벌집', chance = 10 },
            { item = 'beehive', name = '벌집', chance = 5, sting = true },
        },
        capacity = 40, 
        unit = '목재', 
        price = { 10000, 16000 },
    },
    cooking = {
        label = '요리', type = 'gather', order = 5,
        desc = '노점에서 재료값을 내고 요리해서 손님에게 팔아요.',
        hub = vector4(-1222.0, -1505.0, 4.4, 120.0), hubLabel = '노점 계산대', ped = 'a_m_y_beach_01',
        blip = { sprite = 93, colour = 47 },
        stations = { vector3(2.0, 0.0, 0.0), vector3(-2.0, 0.0, 0.0) }, -- 계산대 기준 그릴 위치
        stationProp = 'prop_bbq_1',
        action = { prompt = '[E] 요리하기 (재료 5,000원)', label = '요리하는 중...', seconds = 20, scenario = 'PROP_HUMAN_BBQ' },
        cost = 5000, gain = { 1, 1 }, capacity = 10, unit = '요리', price = { 15000, 25000 },
        skill = 'cook', xp = 12,
    },
    construction = {
        label = '노가다', type = 'task', order = 7,
        desc = '파티원과 함께 자재를 날라 공사를 완성해요.',
        center = vector3(-123.49, -1091.66, 21.69), radius = 25.0,
        nodes = 0,
        ped = 's_m_y_construct_01',
        hub = vector4(-137.83, -1085.49, 21.69, 13.28),   -- ★ 1단계 자재 보관소 (게임 안 /worksethub construction 으로 맞추세요)
        blip = { sprite = 566, colour = 46 },
        action = { prompt = '[E] 작업하기', label = '작업하는 중...', seconds = 12, scenarios = { 'WORLD_HUMAN_HAMMERING' } },
        pay = { 12000, 20000 },
    },
    cleaning = {
        label = '청소', type = 'task', order = 8,
        desc = '광장 곳곳의 쓰레기를 쓸면 바로 돈이 들어와요.',
        center = vector3(195.0, -933.0, 30.7), radius = 25.0, nodes = 8, -- 노드 수를 늘려주세요
        blip = { sprite = 365, colour = 2 },
        action = { prompt = '[E] 청소하기', label = '청소하는 중...', seconds = 8, scenario = 'WORLD_HUMAN_JANITOR' },
        prop = 'prop_cs_rub_binbag_01', -- 쓰레기 봉투 프롭
        -- propscale = 0.8,
        pay = { 10000, 16000 },
    },
}

--------------------------------------------------------------------------------
-- 위치 계산 (관리자가 옮긴 위치가 있으면 그걸 써요) — 서버와 손님 둘 다 써요
--------------------------------------------------------------------------------
WorkOverrides = WorkOverrides or {}

function WorkPlace(jobId)
    local job = Config.Jobs[jobId]
    if not job then return nil end
    local o = WorkOverrides[jobId] or {}
    local hub = o.hub
    if not hub and job.hub then hub = { x = job.hub.x, y = job.hub.y, z = job.hub.z, h = job.hub.w } end
    local center = o.center
    if not center and job.center then center = { x = job.center.x, y = job.center.y, z = job.center.z } end
    
    local car = o.car
    if not car and job.carSpawn then car = { x = job.carSpawn.x, y = job.carSpawn.y, z = job.carSpawn.z, h = job.carSpawn.w } end
    
    -- 관리자가 찍은 작업 자리 (/workspot) · 있으면 무작위 대신 이 자리만
    local spots = (type(o.spots) == 'table' and #o.spots > 0) and o.spots or nil
    return { hub = hub, center = center or hub, car = car, spots = spots }
end

-- 받침에 맞춰 조사 붙이기: WorkJosa('광석', '이', '가') -> '광석이', WorkJosa('목재', '이', '가') -> '목재가'
function WorkJosa(word, withFinal, withoutFinal)
    local last = nil
    for _, code in utf8.codes(word) do last = code end
    if last and last >= 0xAC00 and last <= 0xD7A3 and (last - 0xAC00) % 28 ~= 0 then
        return word .. withFinal
    end
    return word .. withoutFinal
end

function WorkFindJob(arg)
    if not arg then return nil end
    if Config.Jobs[arg] then return arg end
    for id, job in pairs(Config.Jobs) do
        if job.label == arg then return id end
    end
    return nil
end

--------------------------------------------------------------------------------
-- 노가다 (자재 운반 · 파티 공유 할당량)
--------------------------------------------------------------------------------
Config.Construction = {
    Quota = 32,                                  -- 1단계 내려놓기 개수, 2단계 설치 개수 (각각)
    TimeLimit = 1800,                            -- 제한 시간 (초)
    Model = 'prop_rub_planks_01',
    PropScale = 0.5,
    ProgressDelay = 1000,
    EndKey = 'F5',                               -- 파티장 노가다 끝내기 키
    CarryDict = 'anim@heists@box_carry@',
    CarryAnim = 'idle',
    CarryBone = 28422,
    CarryOffset = { 0.0, 0.35, 0.1, 0.0, 0.0, 0.0 },

    NpcPos = vector3(-122.32, -1089.46, 21.69),  -- 현장 소장 NPC 위치 (말을 걸어서 시작)
    NpcHeading = 160.0,                          -- 현장 소장이 바라보는 방향
    DropPoint = vector3(-164.18, -1072.24, 42.14),   -- 1단계 내려놓기 / 2단계 설치용 가져오기
    InstallSpots = {
        vector4(-157.61, -1093.22, 42.47, 238.10),
        vector4(-158.05, -1103.43, 42.14, 329.15),
        vector4(-147.68, -1100.91, 42.14, 56.13),
        vector4(-151.83, -1093.11, 42.14, 159.44),
    },
    Range = 4.0,
    Seconds = 3,

    PickupPrompt = '[E] 자재 가져오기',
    PickupPrompt2 = '[E] 자재 가져오기 (설치용)',
    DropPrompt = '[E] 자재 내려놓기',
    InstallPrompt = '[E] 자재 설치하기',
    StartPrompt = '[E] 현장 소장과 대화하기',

    -- 빛기둥 색 (R, G, B)
    Colors = {
        npc = { 255, 120, 60 },
        pickup = { 255, 220, 60 },
        drop = { 80, 200, 255 },
        install = { 120, 255, 120 },
    },

    -- ★★★ 보너스 (원화, 임시 값). 진행도 100% 달성 시 파티원 온라인 인원이 똑같이 나눠 받아요 ★★★
    Bonus = 300000,
}

--------------------------------------------------------------------------------
-- 낚시 (수산 시장 · 낚시 구역 · 확률 · 가격)
--------------------------------------------------------------------------------
Config.Fishing = {
    Zones = {
        vector4(-1833.36, -1264.42, 8.62, 138.79),
        vector4(-1850.00, -1250.17, 8.62, 138.77),
        vector4(84.69, -2258.54, 6.08, 188.07),
        vector4(99.41, -2257.80, 6.08, 173.41),
        vector4(-274.13, 6642.04, 7.40, 42.76),
        vector4(-283.36, 6632.86, 7.42, 42.34),
    },
    ZoneRadius = 4.0,                          -- 블롭 안 4m 에서만 낚시
    Cooldown = 5,

    BlipName = '시민 직업 : 낚시',
    BlipSprite = 68,
    BlipColour = 3,

    Odds = { fish = 95000, money = 4985, glasses = 15 },
    CashBundle = 20000,
    Minigame = { waitMin = 3, waitMax = 8, time = 6, need = 20 },

    NpcModel = 'a_m_m_salton_01',
    Shops = {
        vector4(-1800.17, -1174.52, 13.02, 233.59),
        vector4(-264.46, 6628.34, 7.54, 133.42),
        vector4(110.65, -2250.95, 6.08, 271.85),
    },

    -- ★ 가격 (원화, 임시 5000)
    Prices = { fishingrod = 5000, fish = 5000, namgung_glasses = 5000 },
}