Config = {}

Config.MoneyType = 'bank'
Config.SellRate = 0.80
Config.BuyDistance = 3.0
Config.EnterDistance = 2.5
Config.InteriorPromptDistance = 2.2
Config.MaxFurniture = 80
Config.MaxAccess = 10
Config.BucketBase = 41000
Config.ShellOrigin = vector3(-6800.0, -6800.0, 1200.0)
Config.ShellSpacing = 160.0
Config.PhotoSlots = 3

-- 집은 기본적으로 사유지예요. 주인이 잠금을 풀어도 허용목록에 있는 사람만 들어올 수 있어요.
Config.DefaultLocked = true

Config.Properties = {
    forum_bungalow = {
        label = 'Forum Drive 방갈로', district = 'Strawberry', price = 320000000, tier = 'low',
        entrance = vector4(-14.30, -1438.60, 31.10, 180.0), garage = vector4(-31.90, -1440.90, 31.10, 90.0),
        interior = 'furni_mid', slot = 1, enabled = true, photos = {},
    },
    vespucci_apartment = {
        label = 'Vespucci Beach 아파트', district = 'Vespucci', price = 480000000, tier = 'mid',
        entrance = vector4(-1150.70, -1520.70, 10.60, 35.0), garage = vector4(-1164.50, -1517.20, 10.63, 124.0),
        interior = 'medium2', slot = 2, enabled = true, photos = {},
    },
    sandy_trailer = {
        label = 'Sandy Shores 트레일러', district = 'Sandy Shores', price = 180000000, tier = 'low',
        entrance = vector4(1973.00, 3818.00, 33.40, 118.0), garage = vector4(1966.80, 3823.80, 32.50, 210.0),
        interior = 'trevor', slot = 3, enabled = true, photos = {},
    },
    vinewood_villa = {
        label = 'Vinewood 힐사이드 빌라', district = 'Vinewood Hills', price = 1400000000, tier = 'luxury',
        entrance = vector4(7.00, 528.00, 175.00, 57.0), garage = vector4(-4.60, 541.70, 174.60, 160.0),
        interior = 'highend_v2', slot = 4, enabled = true, photos = {},
    },
    rockford_mansion = {
        label = 'Rockford Hills 저택', district = 'Rockford Hills', price = 2100000000, tier = 'luxury',
        entrance = vector4(-806.00, 175.00, 72.80, 203.0), garage = vector4(-813.00, 182.00, 72.50, 110.0),
        interior = 'mansion', slot = 5, enabled = true, photos = {},
    },
    city_bldg_01 = {
        label = '도심 레지던스 A', district = 'Downtown', price = 650000000, tier = 'mid',
        entrance = vector4(-312.80, -1047.40, 30.55, 340.0), garage = vector4(-322.30, -1042.90, 30.56, 250.0),
        interior = 'highend2', slot = 6, enabled = false, photos = {},
    },
    mirror_house_01 = {
        label = 'Mirror Park 단독주택 A', district = 'Mirror Park', price = 720000000, tier = 'mid',
        entrance = vector4(1218.10, -416.40, 67.70, 250.0), garage = vector4(1211.30, -423.50, 67.70, 75.0),
        interior = 'classic_house', slot = 7, enabled = false, photos = {},
    },
    vinewood_townhome_01 = {
        label = 'Vinewood 타운하우스 A', district = 'Vinewood', price = 890000000, tier = 'high',
        entrance = vector4(485.20, 555.10, 180.60, 160.0), garage = vector4(477.30, 552.20, 180.10, 70.0),
        interior = 'highend', slot = 8, enabled = false, photos = {},
    },
}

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
Config.AdminCommand = 'propertypoint'
Config.EnableCommand = 'propertyenable'
Config.DecorateCommand = 'propertydecorate'
Config.PropertyCommand = 'property'
Config.PhotoCommand = 'propertyphoto'
