Config = {}

Config.Name = '화물선 마약 밀수'
Config.MaxCrew = 4                 -- 크루 최대 인원 (파티 기준, 파티가 없으면 혼자)
Config.MinPolice = 0               -- 시작에 필요한 출근 경찰 수 (테스트 땐 0)
Config.PoliceJobs = { 'police' }
Config.TimeLimit = 30 * 60         -- 작전 제한 시간 (초). 넘으면 실패
Config.Cooldown = 45 * 60          -- 한 번 끝나면 다시 열릴 때까지 (초)
Config.PlayerCooldown = 60 * 60    -- 같은 사람이 다시 할 수 있을 때까지 (초)

--------------------------------------------------------------------------------
-- 1단계: 항구 화물선 수색
--   남부 항구(Port of Los Santos)에 정박한 큰 화물선 (bob74_ipl 'cargoship')
--   갑판 위 화물 상자 중 몇 개에 마약이 숨겨져 있어요. 경비가 지키고 있어요.
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- 밑작업: 항구에서 목표 화물선 찾기
--   수락하면 항구 어딘가를 둘러보라는 넓은 수색 구역만 알려 줘요 (정확한 위치는 안 알려 줘요)
--   화물선 가까이 가서 배를 바라보고 있으면 확인돼요 → 1단계 시작
--------------------------------------------------------------------------------
Config.Scout = {
    areaRadius = 260.0,     -- 지도에 보이는 수색 구역 크기 (m)
    areaOffset = 150.0,     -- 수색 구역 가운데를 화물선에서 이만큼까지 무작위로 비켜요 (배가 가운데에 있지 않게)
    seeDistance = 95.0,     -- 이 거리 안에서
    seeAngle = 28.0,        -- 화면 가운데에서 이 각도 안으로 배를 바라보면
    seeSeconds = 4,         -- 이만큼 계속 바라보면 확인 (초)
}

Config.Ship = {
    center = { x = -168.18, y = -2364.83, z = 20.0 },  -- 화물선 한가운데
    scanRadius = 110.0,     -- 갑판 자리를 찾을 범위 (m)
    arriveRadius = 160.0,   -- 이만큼 가까이 오면 경비 · 상자가 나타나요
}
Config.SearchSpots = 7          -- 수색할 화물 상자 수
Config.DrugsNeeded = 3          -- 그중 마약이 든 상자 수 (다 찾으면 2단계)
Config.SearchSeconds = 6        -- 상자 하나 뒤지는 시간 (초)
Config.CrateModel = 'prop_box_wood02a'

-- 경비 (갑판 위)
Config.GuardCount = 7
Config.GuardModels = { 'g_m_m_mexboss_01', 'g_m_y_mexgoon_02', 'g_m_y_mexgoon_03', 'g_m_m_armgoon_01' }
Config.GuardWeapons = { 'weapon_carbinerifle', 'weapon_smg', 'weapon_pistol', 'weapon_pumpshotgun' }
Config.GuardHealth = 220
Config.GuardArmor = 50
Config.GuardAccuracy = 32

--------------------------------------------------------------------------------
-- 2단계: 차량으로 운반
--   마약을 다 찾으면 부두에 운반 차량이 나와요. 목표 지점까지 차로 옮기면 성공
--   출발하면 경찰에 신고되고, 잠시 뒤 카르텔 추격조가 따라붙어요
--------------------------------------------------------------------------------
Config.VanModel = 'speedo'
Config.VanPlate = 'SMUGGLE'
Config.DeliverRadius = 8.0      -- 목표 지점에서 이 거리 안에 차를 세우면 넘길 수 있어요
Config.PursuitSeconds = 8 * 60  -- 경찰이 실시간 위치를 추적하는 시간 (초)

Config.Ambush = {
    enabled = true,
    delay = 60,                 -- 출발 후 몇 초 뒤에 추격조가 나타날지
    cars = 2,                   -- 추격 차량 수 (차마다 2명)
    model = 'cavalcade2',
    pedModels = { 'g_m_y_mexgoon_01', 'g_m_y_mexgoon_02' },
    weapon = 'weapon_microsmg',
}

-- 목표 지점 (작전마다 하나를 골라요) · 관리자 /smugpoint drop <번호> 로 내 자리 저장
Config.Dropoffs = {
    { name = '샌디 쇼어스 비행장 격납고', x = 1734.6, y = 3291.4, z = 41.1 },
    { name = '그레이프시드 농장 헛간',   x = 2434.5, y = 4970.0, z = 46.8 },
    { name = '팔레토 만 폐창고',         x = -86.3, y = 6494.6, z = 31.5 },
}

--------------------------------------------------------------------------------
-- 보상 (크루 전원에게 나눠 줘요)
--------------------------------------------------------------------------------
Config.CashMin = 600000         -- 크루 전체 보상 (검은돈, 원)
Config.CashMax = 900000
Config.RepLoss = 25             -- 성공하면 평판이 떨어져요 (악명이 높아져요)
Config.FailRepLoss = 5          -- 실패하면
