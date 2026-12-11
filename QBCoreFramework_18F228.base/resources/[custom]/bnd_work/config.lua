Config = {}

Config.Command = 'work'   -- /work : 시민 직업 목록과 길 안내
Config.Blips = true       -- 일터를 지도에 표시

--------------------------------------------------------------------------------
-- 시민 직업 8가지 (직업 배정 없이 누구나 가서 일할 수 있어요)
--   gather : 일하면 가방에 쌓이고, 판매소 NPC 에게 팔아요 (채광, 벌목, 낚시, 요리)
--   task   : 작업 지점을 끝낼 때마다 바로 돈이 들어와요 (노가다, 청소)
--   route  : 보증금을 내고 일 차를 받아 지도에 뜨는 곳을 돌아요 (운송, 환경미화)
-- 위치는 관리자가 게임 안에서 /worksethub, /worksetzone, /worksetcar(일 차 나오는 곳) 로 옮길 수 있어요.
--------------------------------------------------------------------------------
Config.Jobs = {
    delivery = {
        label = '택배 배달', type = 'route', mode = 'delivery', order = 1,
        desc = '선누도 물류센터 앞에서 택배 차를 받아 지도에 뜨는 곳에 상자를 배달해요.',
        hub = vector4(-1080.5, -2088.5, 13.30, 135.0), hubLabel = '물류센터 택배 데스크', ped = 's_m_m_postal_01',
        blip = { sprite = 477, colour = 21 },
        vehicle = 'boxville2', deposit = 250000,
        minDist = 500, maxDist = 1500,         -- 배달지는 회사에서 이만큼 떨어진 길가
        pay = { 80000, 130000 }, distanceBonus = 30, -- 배달 1건: 기본 + 이동 거리(m) x 보너스
    },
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
            { name = '돌멩이', chance = 50, price = { 5000, 8000 } },
            { name = '구리광석', chance = 30, price = { 10000, 15000 } },
            { name = '철광석', chance = 15, price = { 20000, 30000 } },
            { name = '금광석', chance = 5, price = { 50000, 80000 } },
        },
    },
    garbage = {
        label = '환경미화', type = 'route', mode = 'garbage', order = 3,
        desc = '쓰레기차를 받아 동네 쓰레기를 수거해요.',
        hub = vector4(-313.84, -1522.82, 27.56, 260.0), hubLabel = '환경미화 센터', ped = 's_m_y_garbage',
        blip = { sprite = 318, colour = 25 },
        vehicle = 'trash', deposit = 250000,
        minDist = 400, maxDist = 1200,
        bags = { 2, 4 },                        -- 한 곳에서 실을 봉투 수
        pay = { 90000, 140000 }, distanceBonus = 20,
    },
    logging = {
        label = '벌목', type = 'gather', order = 4,
        desc = '팔레토 숲에서 나무를 베어 목재를 팔아요.',
        center = vector3(-552.0, 5348.0, 74.5), radius = 35.0, nodes = 6,
        hub = vector4(-565.0, 5325.0, 73.5, 0.0), hubLabel = '목재 판매소', ped = 's_m_m_lathandy_01',
        blip = { sprite = 85, colour = 25 },
        action = { prompt = '[E] 나무 베기', label = '나무 베는 중...', seconds = 10, scenario = 'WORLD_HUMAN_HAMMERING' },
        prop = 'prop_log_01',
        gain = { 1, 2 }, capacity = 40, unit = '목재', price = { 10000, 16000 },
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
    },
    fishing = {
        label = '낚시', type = 'gather', spots = true, order = 6,
        desc = '수산 시장에서 낚싯대를 사서, 낚시터(베스푸치 · 샌디 · 팔레토)에서 낚시하고 수산 시장에 팔아요.',
        hub = vector4(-1638.0, -1066.0, 13.1, 50.0), hubLabel = '수산 시장', ped = 'a_m_m_salton_01',
        blip = { sprite = 68, colour = 3 },
        action = {
            prompt = '[E] 낚시하기', label = '낚시하는 중...', seconds = 20, scenario = 'WORLD_HUMAN_STAND_FISHING',
            gap = 6,                                      -- 서버: 낚시 한 번 최소 간격 (초)
            minigame = {
                wait = { 3, 8 },                          -- 입질까지 기다리는 시간 (초, 무작위)
                time = 6,                                 -- 입질이 오면 이 시간(초) 안에 연타
                perPress = 9,                             -- 스페이스바 한 번에 오르는 게이지 (100이 꽉 참)
                decay = 22,                               -- 1초마다 줄어드는 게이지
            },
        },
        gain = { 1, 1 }, capacity = 30, unit = '물고기', price = { 15000, 30000 },
        rod = { item = 'fishingrod', price = 50000 },    -- 수산 시장 NPC 가 파는 낚싯대
        spotRadius = 12.0,                               -- 낚시터 표시에서 이만큼 안에서 물을 보고 낚시해요 (m)
        spotBlip = { sprite = 68, colour = 3 },
        -- 낚시터 (지도 표시 · 바닥에 박힌 낚싯대). w 는 물 쪽 방향
        -- 관리자: 물을 보고 서서 /fishpoint 번호 로 지금 자리 저장
        spots = {
            { label = '베스푸치 낚시터 1', pos = vector4(-1850.02, -1248.19, 8.61, 135.0) },  -- 델 페로 부두 끝
            { label = '베스푸치 낚시터 2', pos = vector4(-1814.75, -951.19, 1.70, 110.0) },   -- 해변 북쪽
            { label = '샌디 낚시터 1',     pos = vector4(1301.00, 4231.00, 33.90, 170.0) },   -- 알라모 호수 (추정값)
            { label = '샌디 낚시터 2',     pos = vector4(1335.00, 4229.00, 33.90, 170.0) },   -- 알라모 호수 (추정값)
            { label = '팔레토 낚시터 1',   pos = vector4(-283.98, 6602.14, 1.33, 55.6) },     -- 팔레토 해안
            { label = '팔레토 낚시터 2',   pos = vector4(-272.00, 6593.00, 1.80, 55.6) },     -- 팔레토 해안 (추정값)
        },
    },
    construction = {
        label = '노가다', type = 'task', order = 7,
        desc = '파티원과 함께 자재를 날라 공사를 완성해요.',
        center = vector3(-123.49, -1091.66, 21.69), radius = 25.0,
        nodes = 0,
        ped = 's_m_y_construct_01',
        hub = vector4(-123.49, -1091.66, 21.69, 0.0),   -- ★ 1단계 자재 보관소 (게임 안 /worksethub construction 으로 맞추세요)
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
        prop = 'prop_box_pile_07a', -- 쓰레기 봉투 프롭
        propscale = 0.8,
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
    
    return { hub = hub, center = center or hub, car = car }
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
    Model = 'prop_board_patch_01',                -- ★ 큰 판자 모델로 바꾸세요 (없으면 이대로 사용)
    ProgressDelay = 1000,
    EndKey = 'F5',                               -- 파티장 노가다 끝내기 키
    CarryDict = 'anim@heists@box_carry@',
    CarryAnim = 'idle',
    CarryBone = 28422,
    CarryOffset = { 0.0, 0.35, 0.1, 0.0, 0.0, 0.0 },

    NpcPos = vector3(-122.32, -1089.46, 21.69),  -- 노가다 NPC 위치 (NPC에서 E로 시작)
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
    StartPrompt = '[E] 노가다 시작',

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