Config = {}

-- 파는 물건 (price = 원). item 은 QBCore 아이템 이름이에요
Config.Items = {
    -- 게임(QBCore)에 원래 있는 음식 · 음료 · 술 전부. 먹고 마시는 건 원래 방식(qb-smallresources) 그대로예요
    { cat = '음식', item = 'sandwich',      label = '샌드위치',       desc = '배고픔 +35~54', price = 6000,  icon = 'sandwich' },
    { cat = '음식', item = 'tosti',         label = '그릴드 치즈',     desc = '배고픔 +40~50', price = 7000,  icon = 'sandwich' },
    { cat = '음식', item = 'twerks_candy',  label = '트웍스 초코바',   desc = '배고픔 +35~54', price = 3000,  icon = 'candy' },
    { cat = '음식', item = 'snikkel_candy', label = '스니클 초코바',   desc = '배고픔 +40~50', price = 3000,  icon = 'candy' },
    { cat = '음료', item = 'water_bottle',  label = '물',             desc = '목마름 +35~54', price = 3000,  icon = 'water' },
    { cat = '음료', item = 'kurkakola',     label = '콜라',           desc = '목마름 +35~54', price = 4000,  icon = 'water' },
    { cat = '음료', item = 'coffee',        label = '커피',           desc = '목마름 +40~50', price = 5000,  icon = 'water' },
    { cat = '주류', item = 'beer',          label = '맥주',           desc = '취해요',        price = 5000,  icon = 'water' },
    { cat = '주류', item = 'whiskey',       label = '위스키',         desc = '많이 취해요',   price = 15000, icon = 'water' },
    { cat = '주류', item = 'vodka',         label = '보드카',         desc = '많이 취해요',   price = 12000, icon = 'water' },
    { cat = '주류', item = 'sunjae_soju',   label = '선재처럼',       desc = '언제나 당신 곁에, 선재처럼 한결같은 부드러움', price = 4500, icon = 'water' },
    { cat = '담배', item = 'cigarette',     label = '담배',           desc = '스트레스 풀림 · 라이터 필요', price = 4500, icon = 'cig' },
    { cat = '담배', item = 'lighter',       label = '라이터',         desc = '담배에 불 붙이기', price = 1500, icon = 'cig' },
    { cat = '생활', item = 'megaphone',     label = '확성기',         desc = '목소리가 50m 까지 들려요', price = 80000, icon = 'mega' },
    { cat = '구급', item = 'bandage',       label = '붕대',           desc = '체력 +30',      price = 15000, icon = 'bandage' },
}
Config.MaxEach = 20              -- 한 번에 한 물건을 최대 몇 개까지

-- 붕대 효과 (qb-ambulancejob 을 뺐으니 이 모드가 붕대 감기를 처리해요)
Config.BandageHeal = 30          -- 체력 회복 (최대 체력 200 기준 아님, 100 기준 %)

-- 점원 NPC
Config.ClerkModel = 'mp_m_shopkeep_01'
Config.Blip = { sprite = 52, color = 2, scale = 0.72, name = '편의점' }

-- 편의점 계산대 (점원이 서는 자리 · 바라보는 방향). 게임에 원래 있는 24/7 · LTD 편의점이에요
Config.Stores = {
    { name = '24/7 스트로베리',      clerk = vector4(24.47, -1346.62, 29.50, 271.66) },
    { name = '24/7 반자이',          clerk = vector4(-3039.54, 584.38, 7.91, 17.27) },
    { name = '24/7 초우마시',        clerk = vector4(-3242.97, 1000.01, 12.83, 357.57) },
    { name = '24/7 팔레토',          clerk = vector4(1728.07, 6415.63, 35.04, 242.95) },
    { name = '24/7 샌디 해안',       clerk = vector4(1959.82, 3740.48, 32.34, 301.57) },
    { name = '24/7 하모니',          clerk = vector4(549.13, 2670.85, 42.16, 99.39) },
    { name = '24/7 그랜드 세노라',   clerk = vector4(2677.47, 3279.76, 55.24, 335.08) },
    { name = '24/7 타타비암',        clerk = vector4(2556.66, 380.84, 108.62, 356.67) },
    { name = '24/7 다운타운 바인우드', clerk = vector4(372.66, 326.98, 103.57, 253.73) },
    { name = 'LTD 데이비스',         clerk = vector4(-47.02, -1758.23, 29.42, 45.05) },
    { name = 'LTD 리틀 서울',        clerk = vector4(-706.06, -913.97, 19.22, 88.04) },
    { name = 'LTD 리치먼',           clerk = vector4(-1820.02, 794.03, 138.09, 135.45) },
    { name = 'LTD 미러 파크',        clerk = vector4(1164.71, -322.94, 69.21, 101.72) },
    { name = 'LTD 그레이프시드',     clerk = vector4(1697.87, 4922.96, 42.06, 324.71) },
}
