Config = {}

Config.Name = '에이전시 본부 털기'
Config.MaxCrew = 4                 -- 크루 최대 인원 (파티 기준, 파티가 없으면 혼자)
Config.MinPolice = 0               -- 시작에 필요한 출근 경찰 수 (테스트 땐 0)
Config.PoliceJobs = { 'police' }
Config.TimeLimit = 20 * 60         -- 잠입하고 나서 USB 를 들고 나올 때까지 (초). 넘으면 모두 밖으로 쫓겨나고 실패

-- 공용 목숨: 잠입부터 에이전트 전달까지 크루 누가 쓰러져도 이 횟수만큼은 그 자리에서 다시 일어나요
--   다 쓴 뒤 누가 또 쓰러지면 게임 오버 (작전 실패) · 경찰 추격전은 해당 없어요
Config.Lives = { Count = 2, ReviveDelay = 3 }

-- 털 자리에 놓을 작은 상자 · 노트북 자리에 놓을 노트북 (앞에서부터 있는 걸로)
Config.LootModels = { 'hei_prop_heist_box', 'prop_cs_cardbox_01', 'prop_box_wood05a' }
Config.LaptopModels = { 'prop_laptop_01a', 'hei_prop_hst_laptop' }
Config.Cooldown = 0                -- 습격이 끝나고 다시 열릴 때까지 (초) · 0 = 아무도 안 하고 있으면 바로
Config.PlayerCooldown = 30 * 60    -- 습격을 끝내거나(성공 · 실패 · 중단) 나면 그 크루 모두 다시 할 수 있을 때까지 (초)
Config.MaxRep = -250               -- 파티장 평판이 이 값 이하여야 받을 수 있어요
Config.BucketBase = 6000           -- 크루 전용 인스턴스(라우팅 버킷) 번호 시작

-- 털기 시간 (초)
Config.LootSeconds = 7
Config.VaultSeconds = 20           -- 지하 금고 문 여는 시간 (다이얼 돌리기)
Config.VaultItem = ''              -- 금고를 열 때 필요한 아이템 ('' 면 없이 · 'drill' 처럼 넣으면 그 아이템이 있어야 하고 1개 없어져요)
Config.VaultModels = { 'p_v_43_safe_s', 'prop_ld_int_safe_01', 'h4_prop_h4_safe_01a' }   -- 금고 자리에 놓을 금고 (앞에서부터 있는 걸로)
Config.ConsumeVaultItem = true

-- 흐름: 잠입 → 노트북 해킹(기밀 USB) · 장물 털기(찾은 사람이 가져요) → 건물 밖 → 에이전트에게 USB 전달
--       → 미션 완료 화면 · 돈 지급 · 평판 하락 → 경찰과 10분 추격전 (장물 지키기) · 장물은 언더그라운드 브로커 [장물 팔기] 에서 팔아요
Config.PursuitSeconds = 10 * 60
Config.DeliverSeconds = 20 * 60    -- USB 를 들고 나온 뒤 에이전트에게 전달할 때까지 (초)

-- 기밀 노트북 해킹: 미니게임 없이 진행 막대만 (이 시간 동안 노트북 앞에 있으면 성공)
Config.Hack = { Seconds = 12 }
Config.Usb = { item = 'classified_usb', label = '기밀 USB' }

-- 에이전트 (USB 받는 사람): 작전마다 아래 중 한 곳 · /raidpoint agent [이름] 으로 더 넣을 수 있어요
Config.AgentModel = 'a_m_y_business_03'
Config.Agents = {
    { name = '레기온 광장', x = 195.17, y = -933.77, z = 30.69, w = 144.0 },
    { name = '델 페로 부두', x = -1604.8, y = -1063.6, z = 13.02, w = 50.0 },
    { name = '미러 파크', x = 1093.6, y = -640.5, z = 56.8, w = 200.0 },
}

-- 보상: USB 를 넘기면(클리어) 바로 크루 인원수로 똑같이 나눠요 · 그 뒤 추격전에서 잡히면 장물만 빼앗겨요
Config.Reward = { Cash = 3000000, CashType = 'cash' }   -- 'dirty' 면 검은돈 (bnd_dirtymoney)
Config.RepLoss = 120               -- USB 를 전달하면 크루 모두 평판이 떨어져요 (악명 ↑)

-- 장물 값 (1개당): 언더그라운드 브로커 [장물 팔기] 에서 이 값으로 사요 (bnd_underground Config.Fence 와 맞춰 두세요)
--   추격전에서 잡히면 가진 장물을 경찰이 압수 → 근처 출근 경찰이 이 값만큼 포상금을 나눠 받아요
Config.Sell = {
    rolex = 35000, goldchain = 25000, diamond_ring = 60000, goldbar = 150000, diamond = 120000,
}
Config.SeizeShareRadius = 80.0
Config.LootTable = {          -- 곳곳 (서랍 · 금고 · 책상)
    { item = 'rolex', min = 1, max = 3 },
    { item = 'goldchain', min = 1, max = 3 },
    { item = 'diamond_ring', min = 1, max = 2 },
}
-- '기밀' 표시(/raidpoint loot quest)가 붙은 자리 = 노트북 (뒤지지 않고 해킹해요). 없으면 사무실 첫 자리가 노트북이에요
Config.VaultTable = {         -- 지하 금고
    { item = 'goldbar', min = 2, max = 4 },
    { item = 'diamond', min = 2, max = 4 },
}

-- 경비
Config.GuardModels = { 's_m_m_highsec_01', 's_m_m_highsec_02', 's_m_y_blackops_01' }
Config.GuardWeapons = { 'weapon_pistol', 'weapon_smg', 'weapon_carbinerifle' }
-- ★ 경비 NPC 능력치 (게임 안 F9 › 설정 탭에서도 바로 바꿀 수 있어요 · 다음에 나오는 경비부터 적용)
--   체력: 100 = 바로 쓰러짐 · 200 = 보통 사람 · 클수록 오래 버텨요
--   방탄: 0~100 (방탄복 게이지)
--   명중률: 0~100 (%)
--   전투 실력: 0 서툶 · 1 보통 · 2 전문가 (엄폐 · 측면 돌기)
--   인식 거리: 플레이어를 알아채는 거리 (m)
--   주는 피해: 경비가 쏜 총의 피해 배율 (1.0 = 플레이어가 쏜 것과 같음 · 0.5 = 절반 · 2.0 = 두 배)
Config.GuardHealth = 200       -- 체력
Config.GuardArmor = 50         -- 방탄
Config.GuardAccuracy = 30      -- 명중률
Config.GuardAbility = 2        -- 전투 실력 (0~2)
Config.GuardSight = 40.0       -- 인식 거리 (m)
Config.GuardDamage = 1.0       -- 주는 피해 배율

-- 자리 (게임 안에서 /raidpoint 로 저장하면 points.json 이 이 값보다 먼저예요)
--   street  : 건물 앞 길 (잠입 · 나오는 곳)
--   garage  : 잠입하면 시작하는 지하 자리 · 나갈 때도 여기로 (초록 원)
--   up      : 지하 엘리베이터 (사무실로 올라가요)        inside : 올라갔을 때 도착하는 사무실 엘리베이터
--   down    : 사무실의 다른 엘리베이터 칸 (지하로)        below  : 내려갔을 때 도착하는 지하 자리 (안 정하면 up 자리)
--   vault   : 지하 금고
--   agents  : 에이전트 자리 목록 (/raidpoint agent [이름])
-- 에이전시 본부(록포드 힐스) 사무실 층 -1021.86, -427.75, 68.96 · 지하 주차장 -1071.83, -77.96, -95.0 (bob74_ipl)
Config.DefaultPoints = {
    street = { x = -1032.6, y = -435.1, z = 39.6, w = 115.0 },
    inside = { x = -1021.86, y = -427.75, z = 68.96, w = 0.0 },
    down   = { x = -1018.5, y = -431.0, z = 68.96, w = 0.0 },
    garage = { x = -1071.83, y = -77.96, z = -94.0, w = 0.0 },
    up     = { x = -1069.5, y = -80.5, z = -94.0, w = 0.0 },
    vault  = { x = -1076.0, y = -72.0, z = -94.0, w = 0.0 },
    loot = {},     -- { x, y, z, zone = 'office'|'garage', quest = true|nil }
    guards = {},   -- { x, y, z, w, zone = 'office'|'garage' }
}
