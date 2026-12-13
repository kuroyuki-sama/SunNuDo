Config = {}

-- 차량 판매소 (딜러 NPC 가 서는 자리 · 바라보는 방향)
--   garage = 산 차가 들어가는 공영 주차장 (qb-garages 차고 id)
--   자리는 게임 안에서 /dealerpoint south 또는 /dealerpoint north 로 다시 저장할 수 있어요 (관리자)
Config.Dealers = {
    south = { name = '차량 판매소 (남부)', pos = vector4(-56.80, -1098.70, 26.42, 25.0),  garage = 'pillboxgarage', garageName = '공영 주차장 (남부)' },   -- 프리미엄 디럭스 모터스포츠
    north = { name = '차량 판매소 (북부)', pos = vector4(1224.70, 2728.20, 38.00, 180.0), garage = 'shoreparking',  garageName = '공영 주차장 (북부)' },   -- 래리스 RV (하모니)
}

-- 파는 차: QBCore 차량 목록(qb-core/shared/vehicles.lua)에서 이 매장 이름이 붙은 차
Config.Shops = { 'pdm', 'luxury' }
-- 안 파는 종류
Config.HideCategories = { emergency = true, military = true, commercial = true, industrial = true, service = true, utility = true,
    boats = true, planes = true, helicopters = true, openwheel = true, cycles = true }

Config.CategoryNames = {
    compacts = '소형차', sedans = '세단', suvs = 'SUV', coupes = '쿠페', muscle = '머슬카', sportsclassics = '클래식 스포츠카',
    sports = '스포츠카', super = '슈퍼카', motorcycles = '오토바이', offroad = '오프로드', vans = '밴',
}

Config.PageSize = 7                    -- 대화창 한 쪽에 보일 차 수
Config.MoneyType = 'bank'              -- 은행에서 결제 (모자라면 현금도 봐요)
Config.PedModel = 's_m_m_autoshop_01'
Config.Blip = { sprite = 326, color = 2, scale = 0.75 }
Config.TalkDistance = 2.6
