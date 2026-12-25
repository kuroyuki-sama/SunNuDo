Config = {}

--------------------------------------------------------------------------------
-- 선누도 폐차 수리 (bnd_salvage)
--   튜닝샵 직원: /사업체 › [폐차 수리] 탭에서 의뢰 받기 → 주차장의 폐차를 몰고 수리 구역으로 → 부위마다 미니게임으로 수리 → 도색 구역에서 녹 제거 · 도색 → 개인 은행으로 보상
--   수리 구역을 안 정하면 bnd_tuning 의 튜닝샵 자리에서, 도색 구역을 안 정하면 수리하던 자리에서 녹 제거 · 도색까지 해요
--------------------------------------------------------------------------------
Config.Business = 'tuning'          -- 이 사업체 직원만 (bnd_business id)
Config.CooldownMinutes = 10         -- 끝나고(성공 · 실패 · 포기) 다시 받을 때까지 (분, 사람마다)
Config.DriveMinutes = 20            -- 차를 가져올 제한 시간 (분)
Config.RepairMinutes = 30           -- 정비소에 온 뒤 다 고칠 제한 시간 (분)

-- 등급 (chance = 나올 비중 · reward = 미니게임을 완벽하게 했을 때 보상 · parts = 고칠 곳 수)
Config.Grades = {
    { label = '실속형',   chance = 50, reward = 12000000, parts = 4, models = { 'emperor2', 'voodoo2', 'tornado3', 'surfer2', 'rebel' } },
    { label = '중급',     chance = 35, reward = 20000000, parts = 5, models = { 'sultan', 'buffalo', 'fugitive', 'tailgater', 'schafter2', 'oracle2', 'felon', 'jackal' } },
    { label = '하이엔드', chance = 15, reward = 30000000, parts = 6, models = { 'zentorno', 'infernus', 'vacca', 'cheetah', 'entityxf', 'turismor' } },
}
Config.MaxReward = 30000000         -- 한 대 최고 보상 (무슨 일이 있어도 이 값을 안 넘어요)
Config.MinShare = 0.4               -- 미니게임을 다 망쳐도 받는 비율 (0.4 = 40%) · 나머지는 평균 점수만큼
Config.Round = 10000

-- 차 상태
Config.StartEngine = 400.0          -- 처음 엔진 체력 (1000 이 멀쩡)
Config.DeadEngine = 100.0           -- 가져오는 중 이보다 낮아지면 완전히 고장 (실패)
Config.MaxSpeed = 28.0              -- 최고 속도 (m/s · 28 = 약 100km/h)
-- 녹슨 모습: 녹슨 모델이 따로 있는 차는 그 모델로 나오고, 녹 제거를 하면 깨끗한 모델로 바뀌어요 (녹슨 모델 = 깨끗한 모델)
Config.RustyModels = { emperor2 = 'emperor', voodoo2 = 'voodoo', tornado3 = 'tornado', surfer2 = 'surfer', rebel = 'rebel2' }
-- 녹슨 모델이 없는 차는 녹색(갈색) 무광 칠 + 먼지로 (R, G, B)
Config.RustColors = { { 104, 56, 28 }, { 122, 68, 34 }, { 88, 50, 32 }, { 110, 74, 50 } }
Config.CleanColors = { 4, 5, 7, 0, 111, 62 }   -- 녹을 벗긴 뒤 원래 차 색 (GTA 색 번호 · 도색 의뢰가 있으면 도색 색으로)
Config.PaintColors = {              -- 도색 의뢰 색
    { id = 27, name = '빨강', hex = '#c00e1a' }, { id = 38, name = '주황', hex = '#f78616' }, { id = 88, name = '노랑', hex = '#f5d72c' },
    { id = 55, name = '연두', hex = '#66b81f' }, { id = 70, name = '하늘', hex = '#2f7fd6' }, { id = 145, name = '보라', hex = '#7d2a96' },
    { id = 135, name = '분홍', hex = '#f21f99' }, { id = 111, name = '흰색', hex = '#f0f0f0' },
}

--------------------------------------------------------------------------------
-- 타이어 교체: 안전말목 → 나사 1~5 풀기 → 폐타이어(아이템) → 부품 상점에서 새 타이어 → 끼우고 나사 5~1 조이기
--------------------------------------------------------------------------------
Config.Tire = {
    OldItem = 'old_tire', NewItem = 'new_tire', UsedItem = 'used_tire',   -- 폐타이어 · 새 타이어 · 아무 차에서 뺀 타이어
    SellPrice = 500000,                     -- 폐타이어 파는 값 (현금으로 받아요)
    BuyPrice = 1000000,                     -- 새 타이어 사는 값 (현금 먼저, 모자라면 은행)
    MaxTires = 2,                           -- 들 수 있는 타이어 수 (폐타이어 + 새 타이어)
    OldProp = 'prop_rub_tyre_01', NewProp = 'imp_prop_impexp_tyre_01a', FallbackProp = 'prop_wheel_tyre',
    CarryOffset = { 0.0, -0.10, -0.12, 0.0, 0.0, 0.0 },   -- 손에 든 자리 (x, y, z, 회전 x, y, z)
}
-- 문 달기 · 문 교체: 차량 부품 상점에서 새 문을 사서 들고 와야 해요
Config.Door = {
    Item = 'car_door',                      -- false 면 예전처럼 문 없이도 고칠 수 있어요
    Price = 500000,                         -- 새 문 값 (현금 먼저, 모자라면 은행)
    Max = 1,                                -- 들 수 있는 문 수
    Prop = 'prop_car_door_01',
    CarryOffset = { 0.0, 0.12, 0.0 },       -- 손에 든 자리 (문 한가운데 기준 x, y, z)
}

--------------------------------------------------------------------------------
-- 엔진 교체: 폐오일 빼기 → 낡은 부품 분리 → 엔진 들어내기 → (부품 상점에서 아래 부품을 모두 사 오기) → 새 엔진 내리기 → 부품 끼우기 → 오일 붓기
--------------------------------------------------------------------------------
Config.Engine = {
    -- 엔진 교체 한 번에 하나씩 필요해요 (max = 한 사람이 들 수 있는 수)
    Parts = {
        { item = 'engine_block', price = 1000000, max = 1, desc = '엔진 교체에 1개 · 양손으로 들어요' },
        { item = 'car_battery',  price = 200000,  max = 3, desc = '엔진 교체에 1개' },
        { item = 'spark_plug',   price = 150000,  max = 3, desc = '엔진 교체에 1세트' },
        { item = 'drive_belt',   price = 100000,  max = 3, desc = '엔진 교체에 1개' },
        { item = 'oil_filter',   price = 50000,   max = 3, desc = '엔진 교체에 1개' },
        { item = 'engine_oil',   price = 100000,  max = 3, desc = '엔진 교체에 1통' },
    },
    HoldItem = 'engine_block', Prop = 'prop_car_engine_01',   -- 양손으로 드는 부품
    CarryOffset = { 0.0, 0.18, 0.0 },
}

-- 아무 차나 타이어 빼기 · 끼우기 (업무차 · 시민 차 모두 · 누구나): 가방에서 안전말목 사용 → 바퀴 옆 [E]
Config.FreeTire = {
    Enabled = true,
    -- 되는 차 종류 (GTA 차 종류 번호 · 바퀴 4개인 차): 소형 세단 SUV 쿠페 머슬 클래식 스포츠 슈퍼 / 오프로드 / 유틸 밴 / 서비스 긴급
    Classes = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [9] = true, [11] = true, [12] = true, [17] = true, [18] = true },
}
Config.StandItem = 'jack_stand'      -- 안전말목 세트 아이템 (한 번 사면 계속 써요 · false 면 없어도 띄울 수 있어요)
Config.StandPrice = 300000          -- 부품 상점에서 파는 값
Config.StandModel = 'imp_prop_axel_stand_01a'   -- 안전말목
Config.BoltSeconds = 5.2           -- 타이어 나사 하나를 누르고 있어야 하는 시간 (초 · 5개라서 5.2 = 약 30초)
Config.StandSeconds = 5             -- 안전말목 놓는 시간 (초)
Config.LiftHeight = 0.32            -- 차를 띄우는 높이 (m)

-- 차량 부품 상점 직원: 자리는 게임 안에서 관리자가 정해요 (/부품상점추가 · /부품상점삭제 → shops.json 에 저장 · 기본 자리는 없어요)
Config.PartsPed = 's_m_y_xmech_01'
Config.PartsName = '차량 부품 상점'
-- 예전 /partspoint 로 저장해 둔 자리를 한 번 옮겨 오는 데만 써요 (바꾸지 마세요)
Config.PartsShops = {
    { pos = vector4(-362.0, -132.5, 38.70, 70.0) },
    { pos = vector4(-1140.5, -1993.0, 13.17, 315.0) },
    { pos = vector4(1183.0, 2651.0, 37.81, 0.0) },
}

-- 구역 (관리자: /수리구역추가 [가로] [세로] · /도색구역추가 [가로] [세로] · /구역삭제 · /구역보기 → zones.json)
--   수리 구역: 엔진 · 타이어 · 문 · 유리   ·   도색 구역: 녹 제거 · 도색
Config.ZoneSize = { 5.0, 8.0 }      -- 크기를 안 적었을 때 가로 · 세로 (m)
Config.ZoneEdge = 0.35              -- 네모 테두리 높이 (m)
Config.TaskRange = 1.9              -- 고칠 곳에서 이 거리(m) 안에서 [E]
Config.MinGameSeconds = 3           -- 미니게임을 이보다 빨리 끝내면 무효 (초)

-- 폐차가 나오는 주차장 (qb-garages 공영 주차장 자리)
Config.Spots = {
    { name = '모텔 주차장',            pos = vector4(265.96, -332.30, 44.51, 250.68) },
    { name = '카지노 주차장',          pos = vector4(895.39, -4.75, 78.35, 146.85) },
    { name = '샌안드레아스가 주차장',  pos = vector4(-341.57, -767.45, 33.56, 92.61) },
    { name = '스패니시가 주차장',      pos = vector4(-1145.20, -745.42, 19.26, 108.22) },
    { name = '시저스 24 주차장 (북)',  pos = vector4(60.80, 17.54, 68.82, 339.70) },
    { name = '시저스 24 주차장 (서)',  pos = vector4(-472.39, -787.71, 30.14, 180.52) },
    { name = '라구나 주차장',          pos = vector4(375.09, 294.66, 102.86, 164.04) },
    { name = '공항 주차장',            pos = vector4(-779.77, -2040.18, 8.47, 315.34) },
    { name = '해변 주차장',            pos = vector4(-1188.14, -1487.95, 3.97, 124.06) },
    { name = '모터 호텔 주차장',       pos = vector4(1127.70, 2647.84, 37.58, 1.41) },
    { name = '리쿼 주차장 (샌디)',     pos = vector4(898.38, 3649.41, 32.36, 90.75) },
    { name = '샌디 쇼어 주차장',       pos = vector4(1725.40, 3716.78, 34.15, 20.54) },
    { name = '항구 주차장',            pos = vector4(168.34, -3236.10, 5.43, 272.05) },
    { name = '필박스 공영 주차장',     pos = vector4(232.33, -807.97, 30.02, 69.17) },
}
