Config = {}

-- 차량 판매소 (딜러 NPC 가 서는 자리 · 바라보는 방향)
--   garage = 산 차를 꺼내지 못했을 때 넣어 두는 공영 주차장 (qb-garages 차고 id)
--   자리는 게임 안에서 /dealerpoint south 또는 /dealerpoint north 로 다시 저장할 수 있어요 (관리자)
Config.Dealers = {
    south = { name = '차량 판매소 (남부)', pos = vector4(-56.80, -1098.70, 26.42, 25.0),  garage = 'pillboxgarage', garageName = '공영 주차장 (필박스)' },   -- 프리미엄 디럭스 모터스포츠
    north = { name = '차량 판매소 (북부)', pos = vector4(1224.70, 2728.20, 38.00, 180.0), garage = 'shoreparking',  garageName = '공영 주차장 (샌디 쇼어)' },   -- 래리스 RV (하모니)
}

-- 파는 차 (정해진 목록): 여기 차가 있으면 남부 · 북부 모두 이 차들만 팔아요 (매일 바뀌는 랜덤 목록 · /dealercount 는 안 써요)
--   price = 판매 값 (qb-core 차량 목록 값 대신) · 딜러에게 되팔 때도 이 값 × SellRate
--   비워 두면 ( Config.Lineup = {} ) 예전처럼 매일 랜덤
Config.Lineup = {
    { label = '실속형', cars = {   -- 5천만 ~ 8천만
        { model = 'sultan',  price = 50000000 },
        { model = 'felon',   price = 60000000 },
        { model = 'oracle2', price = 70000000 },
        { model = 'banshee', price = 80000000 },
    } },
    { label = '중급', cars = {     -- 1억 ~ 2억
        { model = 'feltzer2',     price = 100000000 },
        { model = 'comet2',       price = 130000000 },
        { model = 'elegy2',       price = 160000000 },
        { model = 'carbonizzare', price = 200000000 },
    } },
    { label = '하이엔드', cars = { -- 5억 ~ 10억
        { model = 'entityxf', price = 500000000 },
        { model = 'osiris',   price = 650000000 },
        { model = 'zentorno', price = 800000000 },
        { model = 't20',      price = 1000000000 },
    } },
}

-- (Lineup 이 비었을 때) 파는 차: QBCore 차량 목록(qb-core/shared/vehicles.lua)에서 이 매장 이름이 붙은 차
Config.Shops = { 'pdm', 'luxury' }
-- 안 파는 종류
Config.HideCategories = { emergency = true, military = true, commercial = true, industrial = true, service = true, utility = true,
    boats = true, planes = true, helicopters = true, openwheel = true, cycles = true }

Config.CategoryNames = {
    compacts = '소형차', sedans = '세단', suvs = 'SUV', coupes = '쿠페', muscle = '머슬카', sportsclassics = '클래식 스포츠카',
    sports = '스포츠카', super = '슈퍼카', motorcycles = '오토바이', offroad = '오프로드', vans = '밴',
}

Config.DailyCount = 10                 -- 하루에 파는 차 수 (게임 안에서 /dealercount 로 바꿀 수 있어요 · 바꾼 값이 먼저)
Config.MaxDailyCount = 50
Config.SellBikes = false               -- 오토바이도 팔지 (게임 안에서 /dealerbikes on|off 로 바꿀 수 있어요 · 바꾼 값이 먼저)
Config.SpawnMaxDistance = 40.0         -- 산 차를 꺼낼 빈자리를 플레이어 주변 이 거리(m) 안에서 찾아요
Config.ImageUrl = 'https://docs.fivem.net/vehicles/%s.webp'   -- 차 사진 (모델 이름) · 없으면 그림 대신 이름만
Config.MoneyType = 'bank'              -- 은행에서 결제 (모자라면 현금도 봐요)
Config.PedModel = 's_m_m_autoshop_01'
Config.Blip = { sprite = 326, color = 2, scale = 0.75 }
Config.TalkDistance = 2.6

-- 차 팔기 (딜러 대화창)
--   내 차 팔기: 딜러 근처에 가져온 내 차를 차 값(qb-core 차량 목록)의 SellRate 만큼 받고 팔아요 (튜닝 값은 안 쳐 줘요)
--   다른 사람에게 팔기: 근처 사람에게 값을 정해 제안 → 받는 사람이 수락하면 돈 · 명의 · 열쇠가 넘어가요
Config.SellRate = 0.5                  -- 딜러가 사 주는 값 = 차 값 × 이 비율
Config.SellRound = 10000               -- 이 단위로 내림
Config.SellRange = 15.0                -- 딜러에서 이 거리(m) 안에 있는 차만 팔 수 있어요
Config.TradeRange = 5.0                -- 다른 사람에게 팔 때 사는 사람이 이 거리(m) 안에 있어야 해요
Config.OfferSeconds = 60               -- 제안을 기다리는 시간 (초)
Config.MaxTradePrice = 10000000000     -- 사람끼리 거래 최고 값
