Config = {}

-- 차량 판매소 (딜러 NPC 가 서는 자리 · 바라보는 방향)
--   garage = 산 차를 꺼내지 못했을 때 넣어 두는 공영 주차장 (qb-garages 차고 id)
--   자리는 게임 안에서 /dealerpoint south 또는 /dealerpoint north 로 다시 저장할 수 있어요 (관리자)
Config.Dealers = {
    south = { name = '차량 판매소 (남부)', pos = vector4(-56.80, -1098.70, 26.42, 25.0),  garage = 'pillboxgarage', garageName = '공영 주차장 (필박스)' },   -- 프리미엄 디럭스 모터스포츠
    north = { name = '차량 판매소 (북부)', pos = vector4(1224.70, 2728.20, 38.00, 180.0), garage = 'shoreparking',  garageName = '공영 주차장 (샌디 쇼어)' },   -- 래리스 RV (하모니)
}

Config.RerollMinutes = 48     -- 판매 차가 바뀌는 주기 (분) · 48 = GTA 하루
-- 등급 (RerollMinutes 마다, 등급마다 count 대씩 랜덤 · 남부 · 북부는 서로 다른 차)
--   어느 등급인지 · 값: 관리자가 /dealerrate 를 한 번 하면 차 성능(최고 속도 · 가속 · 제동 · 접지)으로 정해요
--     → 성능 낮은 차부터 share 비율로 실속형 · 중급 · 하이엔드에 나누고, 등급 안에서 성능 순서대로 min ~ max 값
--   /dealerrate 전에는: cats(차 종류)로 등급, 등급 안에서 qb-core 차 값 순서로 min ~ max 값
Config.Tiers = {
    { label = '실속형',   min = 50000000,  max = 80000000,   count = 4, share = 0.50,
      cats = { compacts = true, sedans = true, coupes = true, muscle = true, suvs = true, offroad = true, vans = true, motorcycles = true } },
    { label = '중급',     min = 100000000, max = 200000000,  count = 4, share = 0.35, cats = { sports = true, sportsclassics = true } },
    { label = '하이엔드', min = 500000000, max = 1000000000, count = 4, share = 0.15, cats = { super = true } },
}
Config.PriceRound = 1000000            -- 값은 이 단위로 (100만원)
Config.RateWeights = { speed = 0.45, accel = 0.35, brake = 0.10, grip = 0.10 }   -- 성능 점수 비중

-- 파는 차 후보: QBCore 차량 목록(qb-core/shared/vehicles.lua)에서 이 매장 이름이 붙은 차
Config.Shops = { 'pdm', 'luxury' }
-- 안 파는 종류
Config.HideCategories = { emergency = true, military = true, commercial = true, industrial = true, service = true, utility = true,
    boats = true, planes = true, helicopters = true, openwheel = true, cycles = true }

Config.CategoryNames = {
    compacts = '소형차', sedans = '세단', suvs = 'SUV', coupes = '쿠페', muscle = '머슬카', sportsclassics = '클래식 스포츠카',
    sports = '스포츠카', super = '슈퍼카', motorcycles = '오토바이', offroad = '오프로드', vans = '밴',
}

Config.MaxDailyCount = 20             -- /dealercount (등급마다 파는 차 수) 최대
Config.SellBikes = false               -- 오토바이도 팔지 (게임 안에서 /dealerbikes on|off 로 바꿀 수 있어요 · 바꾼 값이 먼저)
Config.SpawnMaxDistance = 40.0         -- 산 차를 꺼낼 빈자리를 플레이어 주변 이 거리(m) 안에서 찾아요
Config.ImageUrl = 'https://docs.fivem.net/vehicles/%s.webp'   -- 차 사진 (모델 이름) · 없으면 그림 대신 이름만
Config.MoneyType = 'bank'              -- 은행에서 결제 (모자라면 현금도 봐요)
Config.PedModel = 's_m_m_autoshop_01'
Config.Blip = { sprite = 326, color = 2, scale = 0.75 }
Config.TalkDistance = 2.6

-- 차 팔기 (딜러 대화창)
--   내 차 팔기: 딜러 근처에 가져온 내 차를 (차 값 + 튜닝 가치)의 SellRate 만큼 받고 팔아요 (튜닝 가치 = bnd_tuning, 색 빼고)
--   다른 사람에게 팔기: 근처 사람에게 값을 정해 제안 → 받는 사람이 수락하면 돈 · 명의 · 열쇠가 넘어가요
Config.SellRate = 0.5                  -- 딜러가 사 주는 값 = 차 값 × 이 비율
Config.SellRound = 10000               -- 이 단위로 내림
Config.SellRange = 15.0                -- 딜러에서 이 거리(m) 안에 있는 차만 팔 수 있어요
Config.TradeRange = 5.0                -- 다른 사람에게 팔 때 사는 사람이 이 거리(m) 안에 있어야 해요
Config.OfferSeconds = 60               -- 제안을 기다리는 시간 (초)
Config.MaxTradePrice = 10000000000     -- 사람끼리 거래 최고 값
