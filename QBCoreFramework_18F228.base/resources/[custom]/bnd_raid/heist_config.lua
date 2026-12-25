-- 습격 T3 · T4 (에이전시 본부 털기와 같은 흐름: 강실장 작전 → 크루 전용 인스턴스 → 경비 → 잠금 열기 → 털기 → 빠져나가기 → 경찰 추격전)
--   bnd_hideout 강실장 작전 목록의 id 와 같아요 (op_bank · op_military)
--   ⚠️ 자리는 추정값이에요. 게임 안에서 관리자가 /heistpoint 로 맞춰 주세요 (heists.json 에 저장 · 이 값보다 먼저)
--
--   street : 밖에서 잠입하는 초록 원 (나올 때도 여기로 · 경찰 추격전 시작 자리)
--   spawn  : 잠입하면 서는 자리 (안에서 나가는 곳도 여기)
--   lock   : 보안 패널 · 단말기 (열면 main 자리를 털 수 있어요)
--   loot   : 털 자리 { x, y, z, main = true } · main = 잠금을 연 뒤에만 (금고 안 · 무기고 안)
--   guards : 경비 자리 { x, y, z, w }
Config.Heists = {
    op_bank = {
        tier = 3,
        name = '퍼시픽 스탠다드 은행 털기',
        short = '은행',
        minPolice = 2, maxRep = -750, minCrew = 1, maxCrew = 4,
        cooldown = 60 * 60,        -- 이 습격을 다시 열 때까지 (초, 끝난 뒤)
        playerCooldown = 60 * 60,  -- 크루 개인 대기 (초)
        timeLimit = 30 * 60,       -- 잠입부터 운송을 끝낼 때까지 (초)
        pursuit = 15 * 60,         -- 경찰 추격전 (초)
        lives = 2,                 -- 공용 목숨
        repLoss = 40,              -- 운송에 성공하면 크루 모두 평판 -40
        bonus = 0,                 -- (안 써요 · 보상은 아래 delivery)
        -- 돈주머니 운송: 사물함마다 돈주머니 1개를 손에 들고(X 내려놓기 · E 들기) → 밖에 나온 밴에 싣고 → drop 자리까지 운전
        --   돈주머니를 모두 실어야 운송을 끝낼 수 있어요 · 성공하면 크루마다 bank 원이 계좌로 · 파티장에게 dirty 원
        --   검은돈은 추격전 동안 버리기 · 건네기 · 보관 · 세탁이 안 돼요
        delivery = {
            van = 'stockade', plate = 'PSBANK',       -- 은행 현금 수송 트럭 (검은 밴으로 하려면 'burrito3')
            bank = 10000000, dirty = 120000000,        -- 크루마다 계좌로 · 파티장에게 검은돈 (모두 합쳐서)
            zone = { w = 5.0, l = 10.0 },              -- 목표 지점 주차 칸 가로 · 세로 (m) · 이 네모 안에 세우면 운송 완료
            getaway = 'buffalo2', getawayPlate = 'SUNBANK',   -- 운송이 끝나면 크루가 타고 온 차 1대가 나와요 · 타고 온 차가 없을 때만 이 차
            -- 경찰 NPC 추격조: 트럭이 출발하고 delay 초 뒤 뒤에서 cars 대가 붙어요 (운송을 끝내면 사라져요)
            --   능력치 뜻은 경비 guard 와 같아요 · escape(m) 넘게 따돌리면 그 차는 포기해요
            cops = { enabled = true, delay = 30, cars = 3, crew = 2, models = { 'police', 'police2', 'police3' }, peds = { 's_m_y_cop_01', 's_f_y_cop_01' },
                weapons = { 'weapon_pistol', 'weapon_smg' }, health = 200, armor = 50, accuracy = 20, ability = 1, damage = 0.7, escape = 450.0 },
            bag = 'prop_money_bag_01',
            -- 왼손에 들어요 (주머니 위쪽이 손에 오게 자동으로 맞춰요 · pos 로 조금씩 옮기기 · x 가 손끝 방향)
            hand = { bone = 18905, pos = { x = 0.0, y = 0.0, z = 0.0 }, rot = { x = 0.0, y = 270.0, z = 0.0 } },
        },
        lock = { label = '금고 보안 패널 해킹 · 금고 문 열기', seconds = 45,   -- item = 'drill', consume = true 를 넣으면 드릴이 있어야 열려요
            -- 해킹 미니게임: 떨어지는 영단어를 입력해요 (지우면 seconds 만큼 기다리는 진행 막대로)
            --   words 성공할 단어 수 · lives 기회 · seconds 제한 시간 · fall 한 단어가 빨간 선까지 내려오는 시간 · every 새 단어가 나오는 간격 (초)
            typing = { words = 15, lives = 3, seconds = 45, fall = 11.0, every = 2.0 } },
        -- 걸어서 들어가는 건물: 순간이동 없이 enter(m) 안으로 걸어오면 크루만 있는 세션 · leave(m) 밖으로 나가면 원래 세계
        --   금고를 연 뒤에는 운송이 끝날 때까지 어디로 가도 크루 세션이에요. 지우면 예전처럼 초록 원에서 순간이동해요
        walkIn = { x = 250.0, y = 218.0, z = 106.0, enter = 28.0, leave = 36.0, height = 25.0 },
        -- 안쪽 잠긴 문 (qb-doorlock 에 등록된 문): 자물쇠 따기 미니게임으로 열어요 · 이 크루에게만 열려요
        --   열쇠가 기울어진 쪽으로 마우스를 움직이면 돌아가요 · steps 몇 번 · dist 한 번에 움직일 거리 (작을수록 쉬워요)
        pickDoors = { steps = 4, dist = 150 },
        -- 금고 문: 해킹에 성공하면 천천히 열리고 습격이 끝날 때까지 열려 있어요
        --   closed · open 방향 · seconds 열리는 시간 · camera 해킹한 사람에게 문 열리는 장면 보여주기
        vault = { model = 'v_ilev_bk_vaultdoor', x = 255.23, y = 223.98, z = 102.39, closed = 160.0, open = 70.0, seconds = 7.0, camera = true },
        lootSeconds = 8,
        main = {                   -- 금고 안 사물함 1곳에서 나오는 것 (모두)
            -- 돈은 돈주머니로 나와요 (아래 delivery)
            { item = 'goldbar', min = 0, max = 1 },
            { item = 'diamond', min = 0, max = 2 },
        },
        extra = {                  -- 창구 서랍 (잠금 상관없이 · 하나 무작위)
            { item = 'rolex', min = 1, max = 2 },
            { item = 'goldchain', min = 1, max = 2 },
        },
        guardModels = { 's_m_m_armoured_01', 's_m_m_armoured_02' },
        guardWeapons = { 'weapon_smg' },
        guard = { health = 220, armor = 100, accuracy = 35, ability = 2, sight = 45.0, damage = 1.0 },
        -- 증원: 첫 돈주머니를 챙기면 delay 초 뒤부터 은행 문 밖에서 batch 명씩 every 초마다, 모두 max 명까지 걸어 들어와요
        --   크루가 있는 곳(금고)까지 찾아와요 · 능력치는 위 guard 와 같아요 · 자리: /heistpoint bank backup (안 정하면 street)
        reinforce = { max = 10, batch = 2, every = 8, delay = 4, speed = 1.6,     -- speed: 1.0 걷기 · 2.0 뛰기
            models = { 's_m_m_armoured_01', 's_m_m_armoured_02' }, weapons = { 'weapon_smg' } },
        points = {
            street = { x = 229.3, y = 214.3, z = 105.55, w = 115.0 },
            spawn  = { x = 236.5, y = 217.6, z = 106.29, w = 295.0 },
            -- van = { x, y, z, w } 밴이 나오는 자리 (안 정하면 street 에서 가장 가까운 도로 · /heistpoint bank van)
            dropoff = { x = 2835.10, y = 1464.76, z = 24.56, w = 341.45 },   -- 운송 목표 (세뇨라 웨이 · 파머 테일러 발전소)
            lock   = { x = 253.29, y = 228.4, z = 101.68, w = 70.0 },
            loot = {
                { x = 258.25, y = 218.47, z = 101.68, main = true }, { x = 259.59, y = 217.96, z = 101.68, main = true },
                { x = 261.65, y = 216.63, z = 101.68, main = true }, { x = 259.46, y = 213.81, z = 101.68, main = true },
                { x = 258.13, y = 214.29, z = 101.68, main = true }, { x = 264.81, y = 216.12, z = 101.68, main = true },
                { x = 266.22, y = 215.48, z = 101.68, main = true }, { x = 265.62, y = 213.50, z = 101.68, main = true },
                { x = 247.3, y = 226.6, z = 106.29 }, { x = 243.6, y = 227.9, z = 106.29 },   -- 창구 서랍
            },
            guards = {
                { x = 241.9, y = 219.6, z = 106.29, w = 250.0 }, { x = 249.5, y = 219.0, z = 106.29, w = 70.0 },
                { x = 255.1, y = 226.5, z = 106.29, w = 160.0 }, { x = 257.9, y = 227.0, z = 101.68, w = 180.0 },
                { x = 252.2, y = 221.9, z = 101.68, w = 250.0 }, { x = 260.0, y = 220.5, z = 101.68, w = 70.0 },
            },
        },
    },

    op_military = {
        tier = 4,
        name = '포트 잔쿠도 무기고 습격',
        short = '군사기지',
        minPolice = 2, maxRep = -1000, minCrew = 1, maxCrew = 4,
        cooldown = 90 * 60,
        playerCooldown = 90 * 60,
        timeLimit = 25 * 60,
        pursuit = 12 * 60,
        lives = 3,
        repLoss = 300,
        bonus = 20000000,
        lock = { label = '무기고 보안 단말기 해킹', seconds = 60, item = '', consume = false },
        lootSeconds = 10,
        main = {                   -- 무기 상자 1개에서 나오는 것 (모두)
            { money = 6000000, spread = 2000000 },          -- 검은돈 400~800만 원
            { item = 'weapon_carbinerifle', min = 0, max = 1 },
            { item = 'rifle_ammo', min = 1, max = 3 },
            { item = 'heavyarmor', min = 0, max = 1 },
        },
        extra = {                  -- 막사 보급품 (하나 무작위)
            { item = 'rifle_ammo', min = 1, max = 2 },
            { item = 'heavyarmor', min = 1, max = 1 },
            { item = 'bandage', min = 2, max = 4 },
        },
        guardModels = { 's_m_y_marine_03', 's_m_y_marine_01', 's_m_m_marine_01' },
        guardWeapons = { 'weapon_carbinerifle', 'weapon_specialcarbine', 'weapon_smg' },
        guard = { health = 260, armor = 100, accuracy = 45, ability = 2, sight = 70.0, damage = 1.2 },
        points = {
            street = { x = -1589.0, y = 2794.0, z = 16.9, w = 230.0 },     -- 68번 도로 동쪽 정문 밖
            spawn  = { x = -1823.0, y = 2940.0, z = 32.8, w = 330.0 },     -- 격납고 앞
            lock   = { x = -2052.0, y = 3237.0, z = 31.8, w = 150.0 },     -- 무기고 단말기
            loot = {
                { x = -2045.0, y = 3240.0, z = 31.8, main = true }, { x = -2058.0, y = 3250.0, z = 31.8, main = true },
                { x = -2032.0, y = 3256.0, z = 31.8, main = true }, { x = -2066.0, y = 3228.0, z = 31.8, main = true },
                { x = -2040.0, y = 3226.0, z = 31.8, main = true }, { x = -2070.0, y = 3245.0, z = 31.8, main = true },
                { x = -1870.0, y = 2990.0, z = 32.8 }, { x = -1850.0, y = 3000.0, z = 32.8 },   -- 격납고 보급품
            },
            guards = {
                { x = -1840.0, y = 2955.0, z = 32.8, w = 150.0 }, { x = -1860.0, y = 2985.0, z = 32.8, w = 330.0 },
                { x = -1950.0, y = 3080.0, z = 32.8, w = 330.0 }, { x = -1990.0, y = 3150.0, z = 32.8, w = 150.0 },
                { x = -2030.0, y = 3215.0, z = 31.8, w = 60.0 },  { x = -2048.0, y = 3262.0, z = 31.8, w = 200.0 },
                { x = -2075.0, y = 3235.0, z = 31.8, w = 270.0 }, { x = -2060.0, y = 3210.0, z = 31.8, w = 20.0 },
                { x = -2020.0, y = 3245.0, z = 31.8, w = 120.0 }, { x = -2090.0, y = 3260.0, z = 31.8, w = 300.0 },
            },
        },
    },
}
Config.HeistBucketBase = 7500          -- 크루 인스턴스 번호 (에이전시 6000 · 소탕 6500 · 마약 밀수 7000 대와 안 겹치게)
Config.HeistSell = {                   -- 추격전에서 잡히면 압수 · 근처 출근 경찰 포상금 (1개 값)
    goldbar = 150000, diamond = 120000, rolex = 35000, goldchain = 25000,
    weapon_carbinerifle = 17500000, rifle_ammo = 150000, heavyarmor = 50000, bandage = 5000,
}
Config.HeistBoxModels = { 'hei_prop_hei_cash_trolly_01', 'prop_box_wood05a', 'hei_prop_heist_box' }   -- 털 자리 표시 (앞에서부터 있는 걸로)
Config.HeistCrateModels = { 'prop_mil_crate_01', 'ex_prop_crate_ammo_sc', 'prop_box_wood05a' }      -- 군사기지 무기 상자
