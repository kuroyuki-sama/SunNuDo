Config = {}

-- 기본은 은행에서 결제해요.
Config.MoneyType = 'bank'
Config.SellRate = 0.80 -- 되팔 때 구매가의 80%를 받아요.
Config.BuyDistance = 3.0
Config.EnterDistance = 2.0
Config.InteriorPromptDistance = 2.2
Config.MaxFurniture = 80
Config.BucketBase = 41000
Config.ShellOrigin = vector3(-6800.0, -6800.0, 1200.0)
Config.ShellSpacing = 160.0

-- 샘플 매물이에요. 현재 서버에서 실제로 쓰는 건물과 겹치지 않도록
-- 현재 리소스의 주요 좌표를 피해서 잡았고, 운영 전에 관리자 명령으로 정확히 맞출 수 있어요.
-- GTA 기본 건물 외관 + qb-interior 개인 쉘 방식이에요.
Config.Properties = {
    forum_bungalow = {
        label = 'Forum Drive 방갈로',
        district = 'Strawberry',
        price = 320000000,
        tier = 'low',
        entrance = vector4(-14.30, -1438.60, 31.10, 180.0),
        garage = vector4(-31.90, -1440.90, 31.10, 90.0),
        interior = 'furni_mid',
        slot = 1,
        enabled = true,
    },
    vespucci_apartment = {
        label = 'Vespucci Beach 아파트',
        district = 'Vespucci',
        price = 480000000,
        tier = 'mid',
        entrance = vector4(-1150.70, -1520.70, 10.60, 35.0),
        garage = vector4(-1164.50, -1517.20, 10.63, 124.0),
        interior = 'medium2',
        slot = 2,
        enabled = true,
    },
    sandy_trailer = {
        label = 'Sandy Shores 트레일러',
        district = 'Sandy Shores',
        price = 180000000,
        tier = 'low',
        entrance = vector4(1973.00, 3818.00, 33.40, 118.0),
        garage = vector4(1966.80, 3823.80, 32.50, 210.0),
        interior = 'trevor',
        slot = 3,
        enabled = true,
    },
    vinewood_villa = {
        label = 'Vinewood 힐사이드 빌라',
        district = 'Vinewood Hills',
        price = 1400000000,
        tier = 'luxury',
        entrance = vector4(7.00, 528.00, 175.00, 57.0),
        garage = vector4(-4.60, 541.70, 174.60, 160.0),
        interior = 'highend_v2',
        slot = 4,
        enabled = true,
    },
    rockford_mansion = {
        label = 'Rockford Hills 저택',
        district = 'Rockford Hills',
        price = 2100000000,
        tier = 'luxury',
        entrance = vector4(-806.00, 175.00, 72.80, 203.0),
        garage = vector4(-813.00, 182.00, 72.50, 110.0),
        interior = 'mansion',
        slot = 5,
        enabled = true,
    },
    -- 아래는 빌딩형 / 주택가 확장 후보예요. 실제 미사용 여부를 확인한 뒤
    -- /propertyenable ID 로 켜고 /propertypoint ID entrance|garage 로 좌표를 맞추면 돼요.
    city_bldg_01 = {
        label = '도심 레지던스 A',
        district = 'Downtown',
        price = 650000000,
        tier = 'mid',
        entrance = vector4(-312.80, -1047.40, 30.55, 340.0),
        garage = vector4(-322.30, -1042.90, 30.56, 250.0),
        interior = 'highend2',
        slot = 6,
        enabled = false,
    },
    mirror_house_01 = {
        label = 'Mirror Park 단독주택 A',
        district = 'Mirror Park',
        price = 720000000,
        tier = 'mid',
        entrance = vector4(1218.10, -416.40, 67.70, 250.0),
        garage = vector4(1211.30, -423.50, 67.70, 75.0),
        interior = 'classic_house',
        slot = 7,
        enabled = false,
    },
    vinewood_townhome_01 = {
        label = 'Vinewood 타운하우스 A',
        district = 'Vinewood',
        price = 890000000,
        tier = 'high',
        entrance = vector4(485.20, 555.10, 180.60, 160.0),
        garage = vector4(477.30, 552.20, 180.10, 70.0),
        interior = 'highend',
        slot = 8,
        enabled = false,
    },
}

-- qb-interior에 이미 포함된 쉘 중 선누도에서 사용하기 편한 것만 사용해요.
Config.Interiors = {
    furni_mid = { exportName = 'CreateFurniMid' },
    medium2 = { exportName = 'CreateMedium2' },
    trevor = { exportName = 'CreateTrevorsShell' },
    highend_v2 = { exportName = 'CreateHighendV2' },
    mansion = { exportName = 'CreateMansion' },
    highend2 = { exportName = 'CreateHighend2' },
    classic_house = { exportName = 'CreateClassicHouse' },
    highend = { exportName = 'CreateHighend' },
}

-- 가구는 모두 GTA 기본 prop을 사용해요. 가격은 일단 무료로 두고,
-- 나중에 가구 상점/배달 시스템을 붙일 수 있도록 키를 분리해 뒀어요.
Config.Furniture = {
    sofa = { label = '소파', model = 'prop_couch_01', price = 0 },
    chair = { label = '의자', model = 'prop_chair_01a', price = 0 },
    table = { label = '거실 테이블', model = 'prop_table_02', price = 0 },
    desk = { label = '책상', model = 'v_res_d_desk', price = 0 },
    bed = { label = '침대', model = 'prop_bed_01', price = 0 },
    tv = { label = 'TV', model = 'prop_tv_flat_01', price = 0 },
    plant = { label = '화분', model = 'prop_plant_01a', price = 0 },
    lamp = { label = '스탠드 조명', model = 'prop_lamp_01', price = 0 },
    storage = { label = '수납장', model = 'v_res_tre_storagebox', price = 0 },
}

Config.Blip = { sprite = 40, colour = 2, scale = 0.72 }

-- 관리자 전용 설정. 좌표는 게임 안에서 바로 저장할 수 있어요.
Config.AdminCommand = 'propertypoint'
Config.EnableCommand = 'propertyenable'
Config.DecorateCommand = 'propertydecorate'
Config.PropertyCommand = 'property'
