Config = {}

Config.Name = '에이전시 본부 털기'
Config.MaxCrew = 4                 -- 크루 최대 인원 (파티 기준, 파티가 없으면 혼자)
Config.MinPolice = 0               -- 시작에 필요한 출근 경찰 수 (테스트 땐 0)
Config.PoliceJobs = { 'police' }
Config.TimeLimit = 30 * 60         -- 건물 안에 있을 수 있는 시간 (초). 넘으면 모두 밖으로 쫓겨나고 실패
Config.Cooldown = 60 * 60          -- 한 번 털리면 다시 열릴 때까지 (초)
Config.PlayerCooldown = 60 * 60    -- 같은 사람이 다시 할 수 있을 때까지 (초)
Config.BucketBase = 6000           -- 크루 전용 인스턴스(라우팅 버킷) 번호 시작

-- 털기 시간 (초)
Config.LootSeconds = 7
Config.VaultSeconds = 30           -- 지하 금고 드릴
Config.VaultItem = 'drill'         -- 금고를 열 때 필요한 아이템 ('' 면 없이) · 쓰면 1개 없어져요
Config.ConsumeVaultItem = true

-- 경찰: 장물을 들고 건물 밖으로 나오면 출근 경찰에게 신고 + 실시간 위치 추적
Config.PursuitSeconds = 10 * 60

-- 거점에 장물을 넘기면: 검은돈 + 평판이 떨어져요 (더 악명 높아짐)
Config.RepLoss = 20
Config.DirtyMoneyItem = 'black_money'   -- 없으면 현금으로

-- 털 수 있는 물건 · 장물 값 (거점에서 쳐 주는 값, 1개당)
Config.Sell = {
    rolex = 35000, goldchain = 25000, diamond_ring = 60000, laptop = 90000, goldbar = 150000, diamond = 120000,
}
Config.LootTable = {          -- 곳곳 (서랍 · 금고 · 책상)
    { item = 'rolex', min = 1, max = 3 },
    { item = 'goldchain', min = 1, max = 3 },
    { item = 'diamond_ring', min = 1, max = 2 },
}
Config.QuestItem = { item = 'laptop', count = 1, label = '에이전시 기밀 노트북' }   -- '기밀' 표시가 붙은 자리에서만 나와요
Config.VaultTable = {         -- 지하 금고
    { item = 'goldbar', min = 2, max = 4 },
    { item = 'diamond', min = 2, max = 4 },
}

-- 경비
Config.GuardModels = { 's_m_m_highsec_01', 's_m_m_highsec_02', 's_m_y_blackops_01' }
Config.GuardWeapons = { 'weapon_pistol', 'weapon_smg', 'weapon_carbinerifle' }
Config.GuardHealth = 200
Config.GuardArmor = 50
Config.GuardAccuracy = 30

-- 자리 (게임 안에서 /raidpoint 로 저장하면 points.json 이 이 값보다 먼저예요)
--   street  : 건물 앞 길 (잠입 · 나오는 곳)            inside : 사무실 층 도착 자리 (나가는 문)
--   down    : 사무실에서 지하로 내려가는 곳              garage : 지하 주차장 도착 자리
--   up      : 지하에서 사무실로 올라가는 곳              vault  : 지하 금고
--   handin  : 거점 장물 넘기는 곳
-- 에이전시 본부(록포드 힐스) 사무실 층 -1021.86, -427.75, 68.96 · 지하 주차장 -1071.83, -77.96, -95.0 (bob74_ipl)
Config.DefaultPoints = {
    street = { x = -1032.6, y = -435.1, z = 39.6, w = 115.0 },
    inside = { x = -1021.86, y = -427.75, z = 68.96, w = 0.0 },
    down   = { x = -1018.5, y = -431.0, z = 68.96, w = 0.0 },
    garage = { x = -1071.83, y = -77.96, z = -94.0, w = 0.0 },
    up     = { x = -1069.5, y = -80.5, z = -94.0, w = 0.0 },
    vault  = { x = -1076.0, y = -72.0, z = -94.0, w = 0.0 },
    handin = { x = 1110.0, y = -3156.6, z = -36.5, w = 90.0 },  -- 언더그라운드 (클럽하우스 안) 강실장 옆 · 추정값 → /raidpoint handin
    loot = {},     -- { x, y, z, zone = 'office'|'garage', quest = true|nil }
    guards = {},   -- { x, y, z, w, zone = 'office'|'garage' }
}
