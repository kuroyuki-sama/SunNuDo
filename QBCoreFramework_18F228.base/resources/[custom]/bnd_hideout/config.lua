Config = {}

-- 출입 제한 설정 (3등급 시민 전용 보안 게이트)
Config.RequiredCitizenGrade = 3
Config.CitizenGradeMetaKey = 'citizen_grade' -- QBCore PlayerData.metadata 키값
Config.AllowAnyGangMember = true           -- 이미 갱단 소속인 경우 출입 허용 여부
Config.RequiredAccessItem = nil            -- 특정 출입 카드 아이템 사용 시 아이템명 지정 (미사용 시 nil)

-- 언더그라운드 (예전 범죄자 소굴) = 바이커 클럽하우스 실내 (bob74_ipl Clubhouse 1, 맵 파일 없음)
--   NPC: 여기 3명 (한실장 · 강실장 · 장씨) + 언더그라운드 브로커 · 검은돈 세탁기 (bnd_underground, /ugsetbroker) · 진사장은 없앴어요 (세탁은 브로커 옆 세탁기)
--   들어가기: 라 메사 폐공장 옛 게이트 자리 [E] 언더그라운드로 들어가기 (bnd_portal 5번, 3등급 시민 · 조직원 · 관리자만)
--   center 는 지도 표시 자리 (밖), NPC 3명(gang · pve · market)은 클럽하우스 안 (launder 자리는 안 써요)
--   ⚠️ 안쪽 NPC 자리는 추정값이에요. 그 자리에서 바라볼 방향을 보고 /hideoutpoint gang | pve | launder | market
Config.DefaultPoints = {
    center = vector4(971.50, -1822.50, 31.18, 176.0),
    gang = vector4(1110.00, -3160.00, -36.50, 90.0),
    pve = vector4(1110.00, -3155.00, -36.50, 90.0),
    launder = vector4(1104.00, -3160.00, -36.50, 270.0),
    market = vector4(1104.00, -3155.00, -36.50, 270.0)
}

-- 예전 밖 공장 소굴 (철망 · 게이트 · 프롭). 클럽하우스로 옮기면서 꺼 뒀어요 (true 면 다시 깔려요)
Config.OutdoorBuild = false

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

-- 상주 NPC 구성 (한실장, 강실장, 장씨)
Config.HideoutNpcs = {
    {
        key = 'gang',
        tab = 'gang',
        role = '조직 브로커',
        name = '한실장',
        prompt = '[조직 브로커] 한실장~n~[E] 대화하기',
        greeting = '쉿. 여기까지 찾아왔으면 볼일이 있겠지요. 조직 이야기를 해보시죠.',
        menuLabel = '갱단 창설 · 조직 관리',
        icon = 'job',
        pedModel = 'g_m_m_chicold_01',
        scenario = 'WORLD_HUMAN_CLIPBOARD'
    },
    {
        key = 'pve',
        tab = 'briefing',
        role = 'PVE 작전관',
        name = '강실장',
        prompt = '[PVE 작전관] 강실장~n~[E] 대화하기',
        greeting = '오늘 들어온 작전들이 있습니다. 위험한 일도 준비되어 있어요.',
        menuLabel = '습격 작전 보기',
        icon = 'info',
        pedModel = 's_m_y_blackops_01',
        scenario = 'WORLD_HUMAN_GUARD_STAND'
    },
    -- (자금 세탁책 진사장은 없앴어요: 검은돈 세탁은 언더그라운드 브로커 옆 세탁기에서 해요)
    {
        key = 'market',
        tab = 'market',
        role = '암시장 무기상',
        name = '장씨',
        prompt = '[암시장 무기상] 장씨~n~[E] 대화하기',
        greeting = '찾는 물건이 있으면 조용히 말하세요. 재고는 매번 달라요.',
        menuLabel = '암시장 특수 장비 거래',
        icon = 'store',
        pedModel = 'g_m_m_armboss_01',
        scenario = 'WORLD_HUMAN_SMOKING'
    }
}

-- 검은돈 연동 설정 (bnd_dirtymoney 호환)
Config.DirtyMoneyItem = 'dirty_money'
Config.Launder = {
    FeePercent = 15,        -- 세탁 수수료 (%)
    MinAmount = 10000,      -- 최소 세탁 가능 금액
    MaxAmount = 5000000,    -- 1회 최대 세탁 가능 금액
    CooldownSeconds = 30    -- 재세탁 대기시간 (초)
}

-- 갱단 창설 설정
-- 지도 표시: 갱단 조직원에게만 소굴 위치가 보여요 (갱단이 없으면 안 보여요)
Config.GangBlip = { Enabled = false,   -- 언더그라운드 지도 표시는 bnd_underground (쪽지를 찾은 사람만) 가 해요
    Sprite = 84, Colour = 1, Scale = 0.85, Name = '언더그라운드' }

Config.GangCreation = {
    Cost = 500000,          -- 화면 표시용. 실제 창설 비용 · 조건은 bnd_underground/config.lua 의 Config.Gang (Cost · MaxRep) 이에요
    MaxMembers = 15
}

-- PVE 작전 브리핑 목록 (강실장)
--   지금은 에이전시 본부 털기 · 화물선 마약 밀수 2개만 보여요 (hidden = true 인 작전은 목록에 안 나오고 시작도 안 돼요)
Config.PveOperations = {
    {
        id = 'op_supply_depot',
        hidden = true,      -- 목록에 안 보여요 (다시 쓰려면 이 줄을 지우세요)
        title = '군수 보급창 기습 작전',
        difficulty = '보통',
        minMembers = 2,
        rewardText = '검은돈 $300,000 ~ $450,000',
        description = '무장 경비 병력을 제압하고 보안 단말기를 해킹하여 보급 물자와 검은돈을 탈취합니다.',
        siteId = 2, -- bnd_pve 거점: 팔레토 목재소 밀수 창고
    },
    {
        id = 'op_secret_lab',
        hidden = true,      -- 목록에 안 보여요 (다시 쓰려면 이 줄을 지우세요)
        title = '비밀 연구소 데이터 탈취',
        difficulty = '어려움',
        minMembers = 4,
        rewardText = '검은돈 $450,000 ~ $650,000',
        description = '고위험 보안 구역에 침투해 중앙 서버를 해킹하고 10분간 경찰 추격전을 따돌려야 합니다.',
        siteId = 1, -- bnd_pve 거점: 휴메인 연구소 외곽 보안구역
    },
    {
        id = 'op_port_smuggle',
        hidden = true,      -- 목록에 안 보여요 (다시 쓰려면 이 줄을 지우세요)
        title = '부두 밀수 컨테이너 확보',
        difficulty = '쉬움',
        minMembers = 1,
        rewardText = '검은돈 $280,000 ~ $420,000',
        description = '심야 부두에 정박된 밀수 컨테이너의 자물쇠를 해제하고 불법 자금을 회수합니다.',
        siteId = 3, -- bnd_pve 거점: 엘리시안 섬 컨테이너 야적장
    },
    {
        id = 'op_scrapyard',
        hidden = true,      -- 목록에 안 보여요 (다시 쓰려면 이 줄을 지우세요)
        title = '사막 폐차장 아지트 소탕',
        difficulty = '쉬움',
        minMembers = 1,
        rewardText = '검은돈 $180,000 ~ $280,000',
        description = '사막 폐차장 안쪽의 소규모 무장 조직 아지트를 정리하고 금고 전리품을 탈취합니다.',
        siteId = 4, -- bnd_pve 거점: 그랜드 세뇨라 폐차장 아지트
    },
    {
        id = 'op_agency',
        title = '에이전시 본부 털기',
        difficulty = '보통',
        minMembers = 1,
        rewardText = '장물(찾은 사람이 가져요 · 언더그라운드 장물 팔기) + 클리어하면 300만 원 (크루가 똑같이)',
        description = '록포드 힐스 에이전시 본부에 크루(1~4명)만 잠입해요.\n기밀 노트북을 해킹해 기밀 USB 를 챙기고, 사무실 · 지하 금고의 장물도 털어요.\n빠져나와 지도에 찍힌 에이전트에게 USB 를 넘기면 클리어! 바로 돈을 받아요.\n그 뒤 10분 동안 경찰을 따돌려 장물을 지켜요. 잡히면 장물을 압수당해요.',
        resource = 'bnd_raid', -- bnd_pve 대신 이 모드가 맡아요
    },
    {
        id = 'op_cargo_smuggle',
        title = '화물선 마약 밀수',
        difficulty = '어려움',
        minMembers = 1,
        rewardText = '마약 10개 (찾은 사람이 가져요 · 1개 100만 원) + 운반하면 400만 원 (크루가 똑같이)',
        description = '항구에서 목표 화물선을 찾고, 크루만 있는 세션에서 경비를 뚫고 마약 10개를 찾아요.\n운반 밴으로 목표 지점까지 옮기면(카르텔 추격조 주의), 바로 돈을 받아요. 그 뒤 10분 동안 경찰을 따돌려 마약을 지켜요.\n공용 목숨 2개 · 잡히면 마약을 압수당해요.',
        resource = 'bnd_smuggle',
    },
    -- 습격 T3 · T4 (bnd_raid heist_config.lua · 조건 · 보상 숫자는 거기서)
    {
        id = 'op_bank',
        title = 'T3 · 퍼시픽 스탠다드 은행 털기',
        difficulty = '매우 어려움',
        minMembers = 1,
        rewardText = '파티장에게 검은돈 최대 1억 2,000만 (돈주머니 1개당 1,500만) + 크루 모두 계좌로 1,000만 + 금괴 · 다이아 (찾은 사람)',
        description = '평판 -750 이하 · 출근 경찰 2명 이상 · 크루 1~4명.\n은행에 걸어서 들어가면 크루만 있는 세션이 돼요. 잠긴 문은 자물쇠를 따고 금고를 해킹해요.\n돈주머니를 들고 나와 수송 트럭에 싣고, 경찰 추격조를 뿌리치며 발전소까지 운송하면 보상을 받아요.\n그 뒤 15분 경찰 추격전에서 검은돈을 지켜요. 공용 목숨 2개 · 잡히면 압수.',
        resource = 'bnd_raid',
    },
    {
        id = 'op_military',
        title = 'T4 · 포트 잔쿠도 무기고 습격',
        difficulty = '극악',
        minMembers = 1,
        rewardText = '무기 상자마다 검은돈 400~800만 + 카빈 소총 · 탄약 · 방탄복 (찾은 사람이 가져요) + 클리어하면 검은돈 2,000만 (크루가 나눠요)',
        description = '평판 -1000 이하 · 출근 경찰 2명 이상 · 크루 1~4명.\n군사기지에 크루만 침투해서 해병대를 뚫고, 무기고 보안 단말기를 해킹해 무기 상자를 털어요.\n들어온 자리로 빠져나오면 보상을 받고, 12분 경찰 추격전에서 챙긴 것을 지켜요. 공용 목숨 3개 · 잡히면 압수.',
        resource = 'bnd_raid',
    },
    -- 불법 사업체 재료 소탕 (bnd_sweep · id = sweep_장소): 그 사업체를 인수한 갱단만
    {
        id = 'sweep_pharmacy',
        title = '약국 소탕',
        difficulty = '보통',
        minMembers = 1,
        rewardText = '판도라 약품 재료 (화학 시약 · 빈 주사기 랜덤 · 찾은 사람이 가져요)',
        description = '판도라 연구소의 재료 작전이에요. 약국 안 제조실에 크루(1~4명)만 들어가요.\n경비를 모두 소탕하고 재료 상자를 뒤져 약품 재료를 챙겨 나와요.\n공용 목숨 2개 · 실패하면 챙긴 재료는 사라져요.',
        resource = 'bnd_sweep',
    },
    {
        id = 'sweep_armory',
        title = '총기 창고 소탕',
        difficulty = '어려움',
        minMembers = 1,
        rewardText = '총기 부품 (총기 몸통 · 총열 · 격발 장치 · 광학 렌즈 랜덤 · 찾은 사람이 가져요)',
        description = '불법 총기 제작소의 재료 작전이에요. 무기 창고에 크루(1~4명)만 들어가요.\n무장 경비를 모두 소탕하고 재료 상자를 뒤져 총기 부품을 챙겨 나와요.\n공용 목숨 2개 · 실패하면 챙긴 재료는 사라져요.',
        resource = 'bnd_sweep',
    },
}
-- siteId 는 bnd_pve/config.lua 의 Config.Sites 번호예요. minMembers 는 파티 인원(bnd_party, 파티가 없으면 1명) 기준으로 서버가 확인해요.

-- 암시장 분류 (장씨 첫 화면 · 대화 메뉴는 한 화면에 6줄까지라 분류마다 5개 이하로)
Config.MarketCats = {
    { id = 'gear', label = '특수 장비' },
    { id = 'med', label = '약품 재료', bulk = true },   -- bulk = 여러 개 한 번에 사기
    { id = 'gun', label = '총기 부품', bulk = true },
}
-- 습격 뒤 경찰 추격전 중에는 언더그라운드에 못 들어가요 (관리자도 · 나가는 건 돼요)
Config.BlockDuringPursuit = true
Config.PursuitChecks = {   -- 추격전이 있는 습격 { 모드, 확인하는 export }
    { 'bnd_raid', 'AgencyPursuit' },      -- 에이전시 본부 털기
    { 'bnd_raid', 'HeistPursuit' },       -- 은행 · 무기고
    { 'bnd_smuggle', 'InPursuit' },       -- 항구 마약 밀수
    { 'bnd_pve', 'InPursuit' },           -- PVE 습격
    { 'bnd_underground', 'InPursuit' },   -- 언더그라운드 1~5단계 습격
}
-- 장씨가 제작 재료(약품 재료 · 총기 부품)도 팔지 · false = 안 팔아요 (소탕 작전 bnd_sweep 에서만 · 관리자는 /재료지급)
Config.MarketMaterials = false
Config.MarketBulk = 5   -- 한 번에 여러 개 살 때 개수

-- 암시장 판매 품목 (cat = 분류 · 없으면 gear)
Config.BlackMarketItems = {
    {
        id = 'hacking_device',
        name = '보안 단말기 해킹 킷',
        price = 45000,
        currency = 'dirty_money',
        description = 'PVE 습격 작전 시 고등급 보안 단말기 해킹에 필수적인 암호 해독 장치입니다.'
    },
    {
        id = 'advancedlockpick',
        name = '특수 티타늄 락픽 세트',
        price = 15000,
        currency = 'dirty_money',
        description = '잠긴 금고 및 특수 차량의 보안 장치를 빠르게 해제할 수 있습니다.'
    },
    {
        id = 'heavyarmor',
        name = '군용 중형 방탄복',
        price = 25000,
        currency = 'dirty_money',
        description = '총격전 상황에서 치명상을 방어하는 고강도 세라믹 방탄 플레이트입니다.'
    },
    {
        id = 'radio',
        name = '암호화 전술 무전기',
        price = 12000,
        currency = 'cash',
        description = '작전 수행 중 조직원 간 도청 방지 주파수 통신을 지원합니다.'
    },
    -- 판도라 약품 재료 (bnd_pandora 작업대) · 검은돈 1다발(1만 원) 단위로 정하세요
    {
        id = 'empty_syringe',
        cat = 'med',
        name = '빈 주사기',
        price = 30000,
        currency = 'dirty_money',
        description = '판도라 약품 작업대에서 쓰는 재료입니다.'
    },
    {
        id = 'chem_reagent',
        cat = 'med',
        name = '화학 시약',
        price = 50000,
        currency = 'dirty_money',
        description = '판도라 약품 작업대에서 쓰는 재료입니다.'
    },
    -- 총기 부품 (bnd_gunmaker 제작대)
    {
        id = 'gun_frame',
        cat = 'gun',
        name = '총기 몸통',
        price = 800000,
        currency = 'dirty_money',
        description = '불법 총기 제작대에서 총을 만들 때 쓰는 부품입니다.'
    },
    {
        id = 'gun_barrel',
        cat = 'gun',
        name = '총열',
        price = 500000,
        currency = 'dirty_money',
        description = '불법 총기 제작대에서 총과 소음기를 만들 때 쓰는 부품입니다.'
    },
    {
        id = 'gun_trigger',
        cat = 'gun',
        name = '격발 장치',
        price = 400000,
        currency = 'dirty_money',
        description = '불법 총기 제작대에서 총과 탄창을 만들 때 쓰는 부품입니다.'
    },
    {
        id = 'optic_lens',
        cat = 'gun',
        name = '광학 렌즈',
        price = 200000,
        currency = 'dirty_money',
        description = '조준경과 손전등을 만들 때 쓰는 부품입니다.'
    }
}
