Config = {}

-- 기본 규칙
Config.MinPolice = 0                 -- 습격을 시작하는 데 필요한 최소 출근 경찰 수 (테스트할 때는 0)
Config.PoliceJobs = { 'police' }     -- 출근 인원으로 계산할 경찰 직업 이름
Config.AllowPoliceHeist = false      -- 경찰 직업도 PVE 습격에 참여할 수 있는지 여부
Config.GangOnly = false              -- true 면 갱단(흑수협·해영·씨드머니·판도라) 소속만 습격할 수 있어요
Config.RequireBriefing = false       -- true 면 언더그라운드 강실장에게 작전 브리핑을 받아야만 해킹할 수 있어요

-- 재사용 대기시간 (쿨타임)
Config.GlobalCooldown = 1800         -- 한 거점이 털린 뒤 다시 열릴 때까지 대기 시간 (초, 1800 = 30분)
Config.PlayerCooldown = 3600         -- 같은 사람이 다시 습격을 시작할 때까지 대기 시간 (초, 3600 = 60분)
Config.FailCooldown = 300            -- 해킹 실패 · 전멸로 습격에 실패했을 때 거점 재시도 대기 시간 (초, 5분)

-- 10분 경찰 추격전
Config.PursuitSeconds = 600          -- 전리품 회수 후 경찰에게 실시간 위치가 추적되는 시간 (초, 600 = 10분)
Config.AlertOnStart = true           -- 보안 해킹을 시작할 때도 경찰청 앱에 초기 경보를 보낼지 여부
Config.PursuitSurviveBonus = 150000  -- 10분 경찰 추격전을 끝까지 버티고 도주에 성공하면 주는 추가 보너스 (원)
Config.GiveDirtyMoney = true         -- true 면 전리품 현금을 검은돈(black_money) 아이템으로 지급해요 (아이템이 없으면 일반 현금 지급)
Config.DirtyMoneyItem = 'black_money' -- 검은돈 아이템 이름 (bnd_dirtymoney 연동)

-- 교전 · 해킹 설정
Config.MaxDistanceFromSite = 120.0   -- 교전 중 거점에서 이 거리(m) 밖으로 도망가면 습격이 취소돼요
Config.HackDuration = 25             -- 보안 단말기 해킹 제한 시간 (초)
Config.HackNodes = 5                 -- 보안 해킹에서 순서대로 해제해야 하는 보안 코드 칸 수
Config.LootDuration = 10             -- 경비를 모두 처치한 뒤 보급 상자를 여는 데 걸리는 시간 (초)

-- 필요 아이템 (선택)
Config.RequireItem = ''              -- 시작할 때 필요한 아이템 이름 (비워두면 아이템 없이 가능, 예: 'lockpick')
Config.ConsumeItem = false           -- true 면 습격을 시작할 때 필요 아이템을 1개 써요

-- 언더그라운드 평판 (bnd_underground 연동)
Config.RepGain = 15                  -- 10분 경찰 추격전 도주 성공 시 오르는 평판
Config.RepLoss = 10                  -- 습격 실패 · 기절 시 깎이는 평판

-- 지도 · 바닥 표시 (GTA5 스토리모드 습격 스타일: 맵에 습격 지점 아이콘 미표시)
Config.ShowBlips = false             -- false 면 지도에 습격 지점 아이콘이 뜨지 않아요 (소굴 작전 브리핑 GPS로만 접근)
Config.ShowFloorMarkerDistance = 4.5 -- 단말기·보급 상자 바닥 표시가 보이는 최대 거리 (m, 멀리서는 보이지 않아요)
Config.MarkerColor = { 61, 220, 132 } -- 바닥 원 표시 색 (선누도 초록)

-- 무장 경비 NPC 설정
Config.GuardModels = {
    's_m_y_blackops_01',
    's_m_y_blackops_02',
    's_m_m_armoured_01',
    's_m_m_chemsec_01',
}
Config.GuardWeapons = {
    'weapon_carbinerifle',
    'weapon_smg',
    'weapon_pumpshotgun',
    'weapon_pistol_mk2',
}

-- ★ 경비 NPC 능력치 (체력 · 방탄 · 명중률은 아래 거점마다 guardHealth · guardArmor · guardAccuracy · 게임 안 F9 › 설정 탭에서도 바로 바꿀 수 있어요 · 다음에 나오는 경비부터 적용)
--   체력: 100 = 바로 쓰러짐 · 200 = 보통 사람 · 클수록 오래 버텨요
--   방탄: 0~100 (방탄복 게이지)
--   명중률: 0~100 (%)
--   전투 실력: 0 서툶 · 1 보통 · 2 전문가 (엄폐 · 측면 돌기)
--   인식 거리: 플레이어를 알아채는 거리 (m)
--   주는 피해: 경비가 쏜 총의 피해 배율 (1.0 = 플레이어가 쏜 것과 같음 · 0.5 = 절반 · 2.0 = 두 배)
Config.GuardAbility = 2        -- 전투 실력 (0~2) · 모든 거점
Config.GuardSight = 60.0       -- 인식 거리 (m) · 모든 거점
Config.GuardDamage = 1.0       -- 주는 피해 배율 · 모든 거점

--------------------------------------------------------------------------------
-- PVE 습격 거점 목록
--   게임 안에서 관리자 명령어로 내 위치를 바로 저장할 수 있어요:
--   /pvepoint <거점번호> terminal        (보안 해킹 단말기 위치)
--   /pvepoint <거점번호> loot            (전리품 보급 상자 위치)
--   /pvepoint <거점번호> guard <1~6>     (무장 경비 배치 위치)
--------------------------------------------------------------------------------
Config.Sites = {
    {
        name = '휴메인 연구소 외곽 보안구역',
        difficulty = '상',
        briefing = '사설 경비팀이 삼엄하게 지키는 외곽 연구 보안구역입니다. 보안 단말기를 우회해 비자금과 금괴를 탈취한 뒤 10분간 경찰 추적망을 따돌리십시오.',
        terminal = vector4(3536.12, 3668.45, 28.12, 170.0),
        loot = vector4(3540.85, 3660.20, 28.12, 80.0),
        guardHealth = 300,
        guardArmor = 100,
        guardAccuracy = 45,
        cashMin = 450000,
        cashMax = 650000,
        items = {
            { name = 'goldbar', min = 1, max = 2, fallbackCash = 120000 },
            { name = 'bandage', min = 3, max = 5, fallbackCash = 15000 },
        },
        guards = {
            vector4(3532.40, 3662.15, 28.12, 340.0),
            vector4(3544.10, 3665.80, 28.12, 110.0),
            vector4(3538.50, 3654.30, 28.12, 10.0),
            vector4(3528.90, 3672.40, 28.12, 220.0),
            vector4(3548.20, 3657.60, 28.12, 65.0),
            vector4(3535.10, 3676.90, 28.12, 185.0),
        },
    },
    {
        name = '팔레토 목재소 밀수 창고',
        difficulty = '중',
        briefing = '북부 목재소 깊숙이 위장된 밀수 보관 창고입니다. 무장 경비를 제압하고 창고 안쪽 보급 상자에서 밀수 자금과 금괴를 회수하십시오.',
        terminal = vector4(-566.15, 5326.40, 73.60, 70.0),
        loot = vector4(-572.30, 5322.10, 73.60, 250.0),
        guardHealth = 250,
        guardArmor = 75,
        guardAccuracy = 38,
        cashMin = 300000,
        cashMax = 450000,
        items = {
            { name = 'goldbar', min = 1, max = 1, fallbackCash = 100000 },
            { name = 'bandage', min = 2, max = 4, fallbackCash = 12000 },
        },
        guards = {
            vector4(-569.50, 5329.80, 73.60, 160.0),
            vector4(-575.10, 5325.40, 73.60, 280.0),
            vector4(-563.80, 5319.90, 73.60, 45.0),
            vector4(-577.40, 5318.20, 73.60, 320.0),
            vector4(-561.20, 5331.50, 73.60, 130.0),
        },
    },
    {
        name = '엘리시안 섬 컨테이너 야적장',
        difficulty = '중',
        briefing = '남부 항만 컨테이너 구역에 은닉된 비밀 하역 거점입니다. 보안 단말기 잠금을 해제하고 야적장 내부 현금 상자를 확보해 도주하십시오.',
        terminal = vector4(835.40, -2935.15, 5.90, 270.0),
        loot = vector4(842.10, -2928.50, 5.90, 90.0),
        guardHealth = 250,
        guardArmor = 75,
        guardAccuracy = 38,
        cashMin = 280000,
        cashMax = 420000,
        items = {
            { name = 'bandage', min = 2, max = 5, fallbackCash = 15000 },
        },
        guards = {
            vector4(838.90, -2938.40, 5.90, 350.0),
            vector4(845.20, -2932.10, 5.90, 120.0),
            vector4(831.60, -2927.80, 5.90, 210.0),
            vector4(846.80, -2923.40, 5.90, 160.0),
            vector4(829.40, -2939.70, 5.90, 40.0),
        },
    },
    {
        name = '그랜드 세뇨라 폐차장 아지트',
        difficulty = '하',
        briefing = '사막 폐차장 안쪽에 자리한 소규모 무장 조직 아지트입니다. 단말기 보안을 뚫고 경비를 정리한 뒤 금고 전리품을 탈취하십시오.',
        terminal = vector4(2340.55, 3126.80, 48.21, 350.0),
        loot = vector4(2347.20, 3133.10, 48.21, 170.0),
        guardHealth = 200,
        guardArmor = 50,
        guardAccuracy = 30,
        cashMin = 180000,
        cashMax = 280000,
        items = {
            { name = 'bandage', min = 2, max = 3, fallbackCash = 10000 },
        },
        guards = {
            vector4(2344.10, 3124.20, 48.21, 60.0),
            vector4(2349.50, 3129.80, 48.21, 140.0),
            vector4(2337.80, 3134.60, 48.21, 240.0),
            vector4(2351.20, 3137.40, 48.21, 190.0),
        },
    },
}
