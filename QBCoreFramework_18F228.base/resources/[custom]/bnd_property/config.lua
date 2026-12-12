Config = {}

Config.MoneyType = 'bank'
Config.SellRate = 0.80
Config.BuyDistance = 3.0
Config.EnterDistance = 2.5
Config.InteriorPromptDistance = 2.2
Config.MaxFurniture = 80
Config.BucketBase = 41000
Config.ShellOrigin = vector3(-6800.0, -6800.0, 1200.0)
Config.ShellSpacing = 160.0
Config.PhotoSlots = 3

-- 부동산 아이콘은 전체 지도와 가까운 거리의 미니맵에 표시해요. GPS 경로는 만들지 않아요.
Config.ShowBlips = true
Config.MinimapBlipDistance = 300.0 -- (지금은 안 써요: 아이콘이 short range 라 미니맵 화면 안에 들어올 때만 보여요)

-- 집은 문 잠금으로만 출입을 제한해요. 문이 열려 있으면 누구나 들어갈 수 있고, 잠긴 집은 집주인만 잠금을 해제할 수 있어요.
Config.DefaultLocked = true

-- 작은 집/아파트/트레일러는 매물에서 제외하고, 대형 주택과 저택 위주로 구성해요.
Config.Properties = {
    vinewood_residence = {
        label = 'Vinewood Hills 대저택', district = 'Vinewood Hills', price = 1800000000, tier = 'luxury',
        entrance = vector4(7.000, 528.000, 175.000, 57.0), garage = vector4(-4.600, 541.700, 174.600, 160.0),
        -- legacy intrusion point unused: vector3(8.510, 528.980, 175.150),
        interior = 'michael', slot = 1, enabled = true,
        photos = { 'https://cfx-nui-bnd_mdt/property_previews/vinewood_villa.webp' },
    },
    rockford_mansion = {
        label = 'Rockford Hills 대저택', district = 'Rockford Hills', price = 2200000000, tier = 'luxury',
        entrance = vector4(-802.310, 175.060, 72.840, 110.0), garage = vector4(-813.000, 182.000, 72.500, 110.0),
        -- legacy intrusion point unused: vector3(-800.619, 174.444, 72.990),
        interior = 'michael', slot = 2, enabled = true,
        photos = {  },
    },
    whispymound_estate = {
        label = 'Whispymound Drive 저택', district = 'Vinewood Hills', price = 1950000000, tier = 'luxury',
        entrance = vector4(119.384, 564.890, 182.959, 185.4), garage = vector4(119.249, 567.798, 182.131, 185.4),
        -- legacy intrusion point unused: vector3(119.215, 563.098, 183.109),
        interior = 'michael', slot = 3, enabled = true,
        photos = {  },
    },
    wild_oats_estate = {
        label = '3655 Wild Oats 대저택', district = 'Vinewood Hills', price = 2050000000, tier = 'luxury',
        entrance = vector4(-176.003, 502.696, 136.421, 280.0), garage = vector4(-177.927, 506.412, 135.066, 280.0),
        -- legacy intrusion point unused: vector3(-177.776, 503.009, 136.571),
        interior = 'michael', slot = 4, enabled = true,
        photos = {  },
    },
    north_conker_2044 = {
        label = '2044 North Conker 고급 저택', district = 'Vinewood Hills', price = 1900000000, tier = 'luxury',
        entrance = vector4(346.964, 440.800, 146.702, 51.2), garage = vector4(350.535, 443.329, 145.764, 51.2),
        -- legacy intrusion point unused: vector3(348.367, 441.928, 146.852),
        interior = 'michael', slot = 5, enabled = true,
        photos = {  },
    },
    north_conker_2045 = {
        label = '2045 North Conker 고급 저택', district = 'Vinewood Hills', price = 1850000000, tier = 'luxury',
        entrance = vector4(372.796, 428.327, 144.685, 180.0), garage = vector4(372.454, 432.886, 143.443, 180.0),
        -- legacy intrusion point unused: vector3(372.796, 426.527, 144.835),
        interior = 'michael', slot = 6, enabled = true,
        photos = {  },
    },
    hillcrest_2862 = {
        label = '2862 Hillcrest Avenue 빌라', district = 'Vinewood Hills', price = 2350000000, tier = 'luxury',
        entrance = vector4(-686.554, 596.580, 142.641, 155.6), garage = vector4(-689.492, 599.019, 142.059, 155.6),
        -- legacy intrusion point unused: vector3(-685.810, 594.941, 142.791),
        interior = 'michael', slot = 7, enabled = true,
        photos = {  },
    },
    hillcrest_2874 = {
        label = '2874 Hillcrest Avenue 모던 빌라', district = 'Vinewood Hills', price = 2500000000, tier = 'luxury',
        entrance = vector4(-853.346, 696.678, 147.782, 179.6), garage = vector4(-855.007, 701.628, 147.773, 179.6),
        -- legacy intrusion point unused: vector3(-853.333, 694.878, 147.932),
        interior = 'michael', slot = 8, enabled = true,
        photos = {  },
    },
    mad_wayne_estate = {
        label = 'Mad Wayne Thunder 대저택', district = 'Vinewood Hills', price = 2750000000, tier = 'luxury',
        entrance = vector4(-1294.433, 454.955, 96.462, 185.2), garage = vector4(-1298.851, 455.453, 96.517, 185.2),
        -- legacy intrusion point unused: vector3(-1294.596, 453.162, 96.612),
        interior = 'michael', slot = 9, enabled = true,
        photos = {  },
    },
    la_fuente_blanca = {
        label = 'La Fuente Blanca 대저택', district = 'Tongva Hills', price = 3200000000, tier = 'luxury',
        entrance = vector4(1389.610, 1141.640, 115.150, 90.0), garage = vector4(1383.500, 1146.100, 114.900, 90.0),
        -- legacy intrusion point unused: vector3(1391.410, 1141.640, 115.300),
        interior = 'ranch', slot = 10, enabled = true,
        photos = {  },
    },
    hillcrest_2868 = {
        label = '2868 Hillcrest Avenue 빌라', district = 'Vinewood Hills', price = 2450000000, tier = 'luxury',
        entrance = vector4(-763.421, 620.226, 141.852, 180.0), garage = vector4(-769.000, 621.500, 141.500, 180.0),
        -- legacy intrusion point unused: vector3(-763.421, 618.426, 142.002),
        interior = 'michael', slot = 11, enabled = true,
        photos = {  },
    },
    milton_2117 = {
        label = '2117 Milton Road 저택', district = 'Vinewood Hills', price = 2100000000, tier = 'luxury',
        entrance = vector4(-559.616, 663.603, 144.519, 220.0), garage = vector4(-564.000, 660.500, 143.900, 220.0),
        -- legacy intrusion point unused: vector3(-560.774, 662.225, 144.669),
        interior = 'michael', slot = 12, enabled = true,
        photos = {  },
    },
    north_sheldon_6 = {
        label = 'North Sheldon Avenue 대저택', district = 'Vinewood Hills', price = 2600000000, tier = 'luxury',
        entrance = vector4(-1165.530, 727.001, 155.607, 145.0), garage = vector4(-1170.500, 730.000, 155.200, 145.0),
        -- legacy intrusion point unused: vector3(-1164.498, 725.527, 155.757),
        interior = 'michael', slot = 13, enabled = true,
        photos = {  },
    },
    north_sheldon_14 = {
        label = 'North Sheldon Avenue 전망 저택', district = 'Vinewood Hills', price = 2850000000, tier = 'luxury',
        entrance = vector4(-921.161, 813.821, 184.336, 160.0), garage = vector4(-926.000, 817.000, 183.800, 160.0),
        -- legacy intrusion point unused: vector3(-920.545, 812.130, 184.486),
        interior = 'michael', slot = 14, enabled = true,
        photos = {  },
    },
    south_mo_milton_3 = {
        label = 'South Mo Milton Drive 빌라', district = 'Vinewood Hills', price = 2250000000, tier = 'luxury',
        entrance = vector4(-1193.090, 563.924, 100.339, 250.0), garage = vector4(-1195.500, 558.000, 99.800, 250.0),
        -- legacy intrusion point unused: vector3(-1194.781, 563.308, 100.489),
        interior = 'michael', slot = 15, enabled = true,
        photos = {  },
    },
    mad_wayne_6 = {
        label = 'Mad Wayne Thunder 별채 저택', district = 'Vinewood Hills', price = 2400000000, tier = 'luxury',
        entrance = vector4(-1174.470, 440.179, 86.850, 100.0), garage = vector4(-1169.500, 441.200, 86.600, 100.0),
        -- legacy intrusion point unused: vector3(-1172.697, 439.866, 87.000),
        interior = 'michael', slot = 16, enabled = true,
        photos = {  },
    },

    arcadius_executive = {
        label = 'Arcadius Executive Residence', district = 'Pillbox Hill', price = 4200000000, tier = 'executive',
        entrance = vector4(-110.612, -628.588, 35.069, 160.0), garage = vector4(-108.800, -637.000, 35.070, 340.0),
        -- legacy intrusion point unused: vector3(-110.612, -630.388, 35.219),
        interior = 'officebig', slot = 20, enabled = true,
        photos = {  },
    },
    maze_bank_residence = {
        label = 'Maze Bank Tower Executive Residence', district = 'Pillbox Hill', price = 5200000000, tier = 'executive',
        entrance = vector4(75.387, -818.940, 44.572, 250.0), garage = vector4(61.700, -817.200, 44.300, 70.0),
        -- legacy intrusion point unused: vector3(75.387, -820.740, 44.722),
        interior = 'furnishedoffice1', slot = 21, enabled = true,
        photos = {  },
    },
    fib_executive_residence = {
        label = 'Downtown Executive Tower', district = 'Pillbox Hill', price = 4800000000, tier = 'executive',
        entrance = vector4(136.340, -749.840, 45.750, 160.0), garage = vector4(141.000, -756.000, 45.500, 340.0),
        -- legacy intrusion point unused: vector3(136.340, -751.640, 45.900),
        interior = 'furnishedoffice2', slot = 22, enabled = true,
        photos = {  },
    },

    -- 작은 집/아파트/트레일러는 매물에서 제외하고, 기존 DB 호환을 위해 항목만 남겨둬요.
    forum_bungalow = {
        label = 'Forum Drive 방갈로', district = 'Strawberry', price = 320000000, tier = 'low',
        entrance = vector4(-14.300, -1438.600, 31.100, 180.0), garage = vector4(-31.900, -1440.900, 31.100, 90.0),
        -- legacy intrusion point unused: vector3(-14.300, -1440.400, 31.250),
        interior = 'mid', slot = 17, enabled = false, photos = {},
    },
    vespucci_apartment = {
        label = 'Vespucci Beach 아파트', district = 'Vespucci', price = 480000000, tier = 'mid',
        entrance = vector4(-1150.700, -1520.700, 10.600, 35.0), garage = vector4(-1164.500, -1517.200, 10.630, 124.0),
        -- legacy intrusion point unused: vector3(-1149.668, -1519.226, 10.750),
        interior = 'mid', slot = 18, enabled = false, photos = {},
    },
    sandy_trailer = {
        label = 'Sandy Shores 트레일러', district = 'Sandy Shores', price = 180000000, tier = 'low',
        entrance = vector4(1973.000, 3818.000, 33.400, 118.0), garage = vector4(1966.800, 3823.800, 32.500, 210.0),
        -- legacy intrusion point unused: vector3(1974.589, 3817.155, 33.550),
        interior = 'ranch', slot = 19, enabled = false, photos = {},
    },
}

-- 실제 설치된 qb-interior에서 제공하는 export만 사용해요.
Config.Interiors = {
    -- model: qb-interior 가 쓰는 쉘 모델 (서버에 없으면 들어가기 전에 막아요)
    mid = { exportName = 'CreateTier1House', model = 'shell_v16mid' },
    michael = { exportName = 'CreateMichael', model = 'shell_michael' },
    ranch = { exportName = 'CreateRanchShell', model = 'shell_ranch' },
    -- ⚠️ 아래 3개는 쉘 모델이 서버에 없어요 (별도 쉘 팩). 지금은 들어가면 "내부 모델이 없어요" 로 막혀요
    officebig = { exportName = 'CreateOfficeBig', model = 'shell_officebig' },
    furnishedoffice1 = { exportName = 'CreateFurnishedOffice1', model = 'k4mb1_furnishedoffice1_shell' },
    furnishedoffice2 = { exportName = 'CreateFurnishedOffice2', model = 'k4mb1_furnishedoffice2_shell' },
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
    stove = { label = '가스레인지 (요리)', model = 'prop_cooker_03', price = 0, cook = true },  -- 집에서 요리하는 자리 (bnd_cook)
}

Config.Blip = { sprite = 350, colour = 2, scale = 0.72, category = 10 }
Config.AdminCommand = 'propertypoint'
Config.EnableCommand = 'propertyenable'
Config.DecorateCommand = 'propertydecorate'
Config.PropertyCommand = 'property'
Config.PhotoCommand = 'propertyphoto'
