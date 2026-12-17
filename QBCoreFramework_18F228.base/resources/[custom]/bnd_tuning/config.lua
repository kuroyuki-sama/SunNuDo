Config = {}

--------------------------------------------------------------------------------
-- 튜닝샵: 내 이름으로 된 차를 운전해서 자리에 들어가면 [E] 튜닝하기
--   고르면 차에 바로 보이고, 결제하면 그대로 남아요 (차고에 넣을 때도 저장돼요)
--   안 사고 닫으면 원래대로 돌아가요
--   자리는 게임 안에서 /tuningpoint 번호 로 지금 자리를 저장 (관리자)
--------------------------------------------------------------------------------
Config.Shops = {
    { name = 'LS 커스텀 (번튼)',   pos = vector4(-337.38, -136.92, 38.57, 70.0) },
    { name = 'LS 커스텀 (공항)',   pos = vector4(-1155.54, -2006.61, 12.73, 315.0) },
    { name = 'LS 커스텀 (68번 도로)', pos = vector4(1174.76, 2640.24, 37.32, 0.0) },
}
Config.Range = 4.0                  -- 자리에서 이 거리(m) 안에서 [E]

-- 사업체: 튜닝샵 3곳 = bnd_business 사업체 하나 ('tuning'). 그 사업체 직원이 차 옆에 있어야 튜닝할 수 있어요
Config.Business = 'tuning'          -- bnd_business Config.Businesses 의 id
Config.StaffRange = 10.0            -- 직원이 차에서 이 거리(m) 안에 있어야 해요 (직원 본인 차는 혼자서도 돼요)
Config.StaffShare = 0.3             -- 튜닝 값 중 사업체가 버는 몫 (공용 계좌가 켜져 있으면 계좌 · 꺼져 있으면 옆에 있는 직원 계좌, 나머지는 부품값)
Config.Blip = { sprite = 72, color = 0, scale = 0.75 }

-- 값: 차 값(qb-core 차량 목록) × 비율, 비율로 나온 값이 min 보다 작으면 min
--   rate 는 단계마다 하나 (1단계, 2단계, ...) · 순정으로 되돌리는 건 무료
Config.UnknownCarPrice = 10000000  -- 차량 목록에 없는 차는 이 값으로 계산
Config.Round = 10000               -- 이 단위로 반올림
Config.MaxPartPrice = 200000000    -- 부품 하나(한 단계) 최고 값 (비싼 차도 이 값을 안 넘어요)
Config.Parts = {
    { key = 'engine',       label = '엔진',     kind = 'level',  mod = 11, rate = { 0.08, 0.16, 0.26, 0.40 }, min = 1000000 },
    { key = 'brakes',       label = '브레이크', kind = 'level',  mod = 12, rate = { 0.04, 0.08, 0.12 },       min = 500000 },
    { key = 'transmission', label = '변속기',   kind = 'level',  mod = 13, rate = { 0.06, 0.12, 0.18 },       min = 750000 },
    { key = 'suspension',   label = '서스펜션', kind = 'level',  mod = 15, rate = { 0.02, 0.04, 0.06, 0.08 }, min = 400000 },
    { key = 'armor',        label = '방탄',     kind = 'level',  mod = 16, rate = { 0.25, 0.50 }, min = 20000000 },   -- 1 · 2단계만 (비싸게)
    { key = 'turbo',        label = '터보',     kind = 'toggle', mod = 18, rate = { 0.20 }, min = 2500000 },
    { key = 'xenon',        label = '제논 전조등', kind = 'toggle', mod = 22, rate = { 0 }, min = 1500000 },
    { key = 'tint',         label = '창문 틴트', kind = 'tint',  price = 1000000 },
    { key = 'color1',       label = '차 색 (주)', kind = 'color', price = 300000 },
    { key = 'color2',       label = '차 색 (보조)', kind = 'color', price = 200000 },
}

-- 창문 틴트 (GTA 번호)
Config.Tints = {
    { id = 0, name = '없음' }, { id = 3, name = '연한 스모크' }, { id = 2, name = '진한 스모크' }, { id = 1, name = '완전 검정' }, { id = 5, name = '리무진' },
}

-- 고를 수 있는 색 (GTA 색 번호 · 화면에 보일 색)
Config.Colors = {
    { id = 0,   name = '검정',   hex = '#0d1116' }, { id = 4,   name = '은색',   hex = '#c2c4c6' }, { id = 111, name = '흰색',   hex = '#f0f0f0' },
    { id = 27,  name = '빨강',   hex = '#c00e1a' }, { id = 38,  name = '주황',   hex = '#f78616' }, { id = 88,  name = '노랑',   hex = '#f5d72c' },
    { id = 55,  name = '연두',   hex = '#66b81f' }, { id = 49,  name = '진초록', hex = '#163d2a' }, { id = 64,  name = '파랑',   hex = '#47578f' },
    { id = 70,  name = '하늘',   hex = '#2354a1' }, { id = 145, name = '보라',   hex = '#621276' }, { id = 135, name = '분홍',   hex = '#f21f99' },
    { id = 96,  name = '갈색',   hex = '#4a2f1d' }, { id = 158, name = '금색',   hex = '#c2a14e' },
}
