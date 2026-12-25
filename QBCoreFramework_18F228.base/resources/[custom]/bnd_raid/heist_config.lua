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
        timeLimit = 20 * 60,       -- 잠입부터 빠져나올 때까지 (초)
        pursuit = 10 * 60,         -- 경찰 추격전 (초)
        lives = 2,                 -- 공용 목숨
        repLoss = 200,             -- 빠져나오면 크루 모두 평판 -200
        bonus = 10000000,          -- 빠져나오면(클리어) 잠입한 크루가 바로 나눠 받는 검은돈 (원)
        lock = { label = '금고 보안 패널 해킹 · 금고 문 열기', seconds = 45, item = 'drill', consume = true },
        lootSeconds = 8,
        main = {                   -- 금고 안 사물함 1곳에서 나오는 것 (모두)
            { money = 4500000, spread = 1500000 },          -- 검은돈 300~600만 원 (bnd_dirtymoney)
            { item = 'goldbar', min = 0, max = 1 },
            { item = 'diamond', min = 0, max = 2 },
        },
        extra = {                  -- 창구 서랍 (잠금 상관없이 · 하나 무작위)
            { money = 300000, spread = 150000 },
            { item = 'rolex', min = 1, max = 2 },
            { item = 'goldchain', min = 1, max = 2 },
        },
        guardModels = { 's_m_m_security_01', 's_m_m_highsec_01', 's_m_m_highsec_02' },
        guardWeapons = { 'weapon_pistol', 'weapon_smg', 'weapon_pumpshotgun' },
        guard = { health = 220, armor = 60, accuracy = 35, ability = 2, sight = 45.0, damage = 1.0 },
        points = {
            street = { x = 229.3, y = 214.3, z = 105.55, w = 115.0 },
            spawn  = { x = 236.5, y = 217.6, z = 106.29, w = 295.0 },
            lock   = { x = 253.29, y = 228.4, z = 101.68, w = 70.0 },
            door   = { model = 'v_ilev_bk_vaultdoor', x = 255.23, y = 223.98, z = 102.39, turn = -100.0 },   -- 열리면 돌아가는 금고 문 (맵에 있는 물건)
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
        minPolice = 3, maxRep = -1000, minCrew = 1, maxCrew = 4,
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
Config.HeistBucketBase = 7000          -- 크루 인스턴스 번호 (에이전시 6000 대와 안 겹치게)
Config.HeistSell = {                   -- 추격전에서 잡히면 압수 · 근처 출근 경찰 포상금 (1개 값)
    goldbar = 150000, diamond = 120000, rolex = 35000, goldchain = 25000,
    weapon_carbinerifle = 17500000, rifle_ammo = 150000, heavyarmor = 50000, bandage = 5000,
}
Config.HeistBoxModels = { 'hei_prop_hei_cash_trolly_01', 'prop_box_wood05a', 'hei_prop_heist_box' }   -- 털 자리 표시 (앞에서부터 있는 걸로)
Config.HeistCrateModels = { 'prop_mil_crate_01', 'ex_prop_crate_ammo_sc', 'prop_box_wood05a' }      -- 군사기지 무기 상자
