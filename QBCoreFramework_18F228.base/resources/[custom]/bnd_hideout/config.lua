Config = {}

-- 출입 제한 (보안 게이트 · NPC)
--   선누도 신분 등급은 bnd_underground 평판으로 정해져요: 1등급(공공 직업 · 호평) / 2등급(보통) / 3등급(악명)
Config.RequiredClass = 3          -- 이 등급(3 = 악명)인 시민만 들어올 수 있어요
Config.AllowAnyGangMember = true  -- 갱단 소속이면 등급과 상관없이 들어올 수 있어요
Config.AllowAdmin = true          -- 관리자는 테스트를 위해 들어올 수 있어요
Config.NpcDistance = 4.0          -- 서버가 확인하는 NPC 와의 거리 (m)

-- 기본 거점 중심 좌표: 라 메사 폐공장 (공장지대 - 오차드빌 에비뉴)
-- 게임 안에서 /hideoutpoint center | gang | pve | launder | market 으로 지금 자리에 저장해요 (F9 › ⚙ 설정에 저장)
Config.DefaultPoints = {
    center = vector4(971.50, -1822.50, 31.18, 176.0),
    gang = vector4(968.40, -1827.20, 31.18, 350.0),
    pve = vector4(974.60, -1827.10, 31.18, 15.0),
    launder = vector4(968.20, -1832.40, 31.18, 270.0),
    market = vector4(974.90, -1832.30, 31.18, 90.0)
}

-- 보안 게이트 & 외곽 철망 펜스 모델 설정
Config.GateSettings = {
    GateModel = 'prop_fnclink_03gate1',
    FenceModel = 'prop_fnclink_03e',
    AutoOpenDuration = 6000, -- 인증 후 자동 개방 유지 시간 (ms)
    InteractDist = 3.0,
    DrawDist = 18.0
}

-- 중심(center) 기준 상대 오프셋으로 배치되는 외곽 울타리 및 게이트 (중심 이동 시 함께 이동)
Config.PerimeterLayout = {
    gate = { offset = vector3(0.0, 4.2, -1.0), headingOffset = 0.0 },
    fences = {
        { offset = vector3(-5.8, 4.2, -1.0), headingOffset = 0.0 },
        { offset = vector3(5.8, 4.2, -1.0), headingOffset = 0.0 },
        { offset = vector3(-8.5, -1.2, -1.0), headingOffset = 90.0 },
        { offset = vector3(-8.5, -7.0, -1.0), headingOffset = 90.0 },
        { offset = vector3(8.5, -1.2, -1.0), headingOffset = 90.0 },
        { offset = vector3(8.5, -7.0, -1.0), headingOffset = 90.0 },
        { offset = vector3(-4.2, -12.2, -1.0), headingOffset = 180.0 },
        { offset = vector3(1.6, -12.2, -1.0), headingOffset = 180.0 },
        { offset = vector3(6.8, -12.2, -1.0), headingOffset = 180.0 }
    }
}

-- 중심(center) 기준 상대 오프셋으로 배치되는 지상 소굴 분위기 프롭
Config.AtmosphereProps = {
    { model = 'prop_table_03b', offset = vector3(-3.1, -3.5, -1.0), headingOffset = 0.0 },
    { model = 'prop_laptop_01a', offset = vector3(-3.1, -3.5, -0.22), headingOffset = 180.0 },
    { model = 'prop_box_ammo03a', offset = vector3(3.4, -3.8, -1.0), headingOffset = 25.0 },
    { model = 'prop_box_ammo03a', offset = vector3(4.1, -3.2, -1.0), headingOffset = 110.0 },
    { model = 'prop_table_03b', offset = vector3(-3.2, -8.8, -1.0), headingOffset = 90.0 },
    { model = 'prop_poly_bag_money', offset = vector3(-3.2, -8.5, -0.22), headingOffset = 40.0 },
    { model = 'prop_poly_bag_money', offset = vector3(-3.2, -9.1, -0.22), headingOffset = 120.0 },
    { model = 'prop_barrel_02a', offset = vector3(5.6, -9.5, -1.0), headingOffset = 0.0 },
    { model = 'prop_barrel_02a', offset = vector3(-6.2, 1.5, -1.0), headingOffset = 45.0 }
}

-- 상주 NPC 4인 구성 (한실장, 강실장, 진사장, 장씨)
Config.HideoutNpcs = {
    {
        key = 'gang',
        tab = 'gang',
        role = '조직 브로커',
        name = '한실장',
        prompt = '갱단 창설 · 조직원 초대',
        pedModel = 'g_m_m_chicold_01',
        scenario = 'WORLD_HUMAN_CLIPBOARD'
    },
    {
        key = 'pve',
        tab = 'briefing',
        role = 'PVE 작전관',
        name = '강실장',
        prompt = '습격 작전 받기',
        pedModel = 's_m_y_blackops_01',
        scenario = 'WORLD_HUMAN_GUARD_STAND'
    },
    {
        key = 'launder',
        tab = 'launder',
        role = '자금 세탁책',
        name = '진사장',
        prompt = '검은돈 세탁',
        pedModel = 'a_m_m_business_01',
        scenario = 'WORLD_HUMAN_STAND_MOBILE'
    },
    {
        key = 'market',
        tab = 'market',
        role = '암시장 무기상',
        name = '장씨',
        prompt = '암시장 물건 사기',
        pedModel = 'g_m_m_armboss_01',
        scenario = 'WORLD_HUMAN_SMOKING'
    }
}

-- 검은돈 세탁 (검은돈은 bnd_dirtymoney 가 관리해요)
Config.Launder = {
    FeePercent = 15,        -- 세탁 수수료 (%)
    MinAmount = 10000,      -- 최소 세탁 금액 (원)
    MaxAmount = 5000000,    -- 한 번에 세탁할 수 있는 최대 금액 (원)
    CooldownSeconds = 30    -- 다시 세탁할 때까지 기다리는 시간 (초)
}

-- 갱단 창설은 bnd_underground 규칙을 그대로 따라요 (평판 조건, 기자 창설 기사, 인원 수)
-- PVE 작전은 bnd_pve 의 습격 거점 목록을 그대로 보여 줘요

-- 암시장 판매 품목 (item = qb-core 아이템 이름, currency = 'dirty' 검은돈 / 'cash' 현금)
Config.BlackMarketItems = {
    { item = 'electronickit',    name = '보안 해킹 킷',       price = 450000, currency = 'dirty', description = '습격 작전에서 보안 단말기를 뚫을 때 쓰는 전자 장비예요.' },
    { item = 'advancedlockpick', name = '고급 락픽',          price = 150000, currency = 'dirty', description = '잠긴 문과 차를 더 빨리 열 수 있어요.' },
    { item = 'heavyarmor',       name = '군용 방탄복',        price = 250000, currency = 'dirty', description = '총격전에서 큰 피해를 막아 줘요.' },
    { item = 'radio',            name = '무전기',             price = 120000, currency = 'cash',  description = '작전 중 조직원끼리 연락할 수 있어요.' },
}
