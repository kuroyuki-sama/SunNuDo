Config = {}

Config.MoneyType = 'bank'
Config.SellRate = 0.80
-- 없앤 매물을 가진 사람은 접속하면 돈을 전부 돌려받고 집이 지워져요 (그래야 새 집을 살 수 있어요)
Config.RemovedRefund = {
    la_fuente_blanca = 320000,   -- 12-12 에 뺀 La Fuente Blanca (산 값 그대로)
}
Config.RemovedRefundDefault = 300000   -- 목록에 없는 없앤 매물
Config.BuyDistance = 3.0
Config.EnterDistance = 2.5
Config.ParkCarRange = 40.0     -- MDT '차 넣기': 내 차가 집 입구에서 이 거리(m) 안에 있어야 해요 (빈 차 · 차고로 들어가요)
Config.TakeCarRange = 150.0   -- MDT '차 꺼내기': 내 집 입구에서 이 거리(m) 안 · 집 밖에 있어야 해요 (차는 입구에서 가장 가까운 도로에 나와요)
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
-- 문이 열려 있어도 집주인이 허용한 사람만 들어올 수 있어요 (/houseallow 서버ID · /housedeny 서버ID · /houselist)
Config.RequireAllowed = true

-- 매물: 밖에서 보는 건물과 들어가는 내부가 같은 집이에요 (bob74_ipl 이 불러오는 GTA 온라인 · 스토리 내부)
--   world = true 내부는 본 세상 그대로라 매물마다 내부가 하나씩 달라야 해요 (지금 목록은 모두 달라요)
--   elevator = true : 입구 [E] 가 '엘리베이터' (아파트 · 펜트하우스) → 집 앞 복도 엘리베이터로 순간이동
--   doors = { 'sunnudo_houses-문이름' } : 진짜 문 (qb-doorlock /newdoor 로 등록). 열쇠 = 집주인 + 허용 목록, 잠금은 문 · MDT · [X]
--   walkin = true : 스토리 집. [E] 없이 진짜 문으로 걸어 들어가요 (집 근처에 오면 가구가 보여요)
--   가격은 원 단위 (예전 값에서 0 네 개를 뺐어요)
--   ⚠️ 추정값 표시된 입구는 /propertypoint 이름 entrance, 내부 도착 자리는 집 안에서 /propertyinside
Config.Properties = {
    wild_oats_estate = {
        label = '3655 Wild Oats Drive 저택', district = 'Vinewood Hills', price = 205000000, tier = 'luxury',
        entrance = vector4(-176.003, 502.696, 136.421, 280.0),
        garage = vector4(-177.927, 506.412, 135.066, 280.0),
        interior = 'hi_house_1', slot = 1, enabled = true, photos = {},
    },
    north_conker_2044 = {
        label = '2044 North Conker Avenue 저택', district = 'Vinewood Hills', price = 190000000, tier = 'luxury',
        entrance = vector4(346.964, 440.800, 146.702, 51.2),
        garage = vector4(350.535, 443.329, 145.764, 51.2),
        interior = 'hi_house_2', slot = 2, enabled = true, photos = {},
    },
    north_conker_2045 = {
        label = '2045 North Conker Avenue 저택', district = 'Vinewood Hills', price = 185000000, tier = 'luxury',
        entrance = vector4(372.796, 428.327, 144.685, 180.0),
        garage = vector4(372.454, 432.886, 143.443, 180.0),
        interior = 'hi_house_3', slot = 3, enabled = true, photos = {},
    },
    hillcrest_2862 = {
        label = '2862 Hillcrest Avenue 빌라', district = 'Vinewood Hills', price = 235000000, tier = 'luxury',
        entrance = vector4(-686.554, 596.580, 142.641, 155.6),
        interior = 'hi_house_4', slot = 4, enabled = true, photos = {},
    },
    hillcrest_2868 = {
        label = '2868 Hillcrest Avenue 빌라', district = 'Vinewood Hills', price = 245000000, tier = 'luxury',
        entrance = vector4(-763.421, 620.226, 141.852, 180.0),
        interior = 'hi_house_5', slot = 5, enabled = true, photos = {},
    },
    hillcrest_2874 = {
        label = '2874 Hillcrest Avenue 모던 빌라', district = 'Vinewood Hills', price = 250000000, tier = 'luxury',
        entrance = vector4(-853.346, 696.678, 147.782, 179.6),
        interior = 'hi_house_6', slot = 6, enabled = true, photos = {},
    },
    whispymound_estate = {
        label = '2677 Whispymound Drive 저택', district = 'Vinewood Hills', price = 195000000, tier = 'luxury',
        entrance = vector4(119.384, 564.890, 182.959, 185.4),
        garage = vector4(119.249, 567.798, 182.131, 185.4),
        interior = 'hi_house_7', slot = 7, enabled = true, photos = {},
    },
    mad_wayne_estate = {
        label = '2133 Mad Wayne Thunder Drive 저택', district = 'Richman Glen', price = 275000000, tier = 'luxury',
        entrance = vector4(-1294.433, 454.955, 96.462, 185.2),
        interior = 'hi_house_8', slot = 8, enabled = true, photos = {},
    },
    vinewood_residence = {
        label = 'Vinewood Hills 대저택', district = 'Vinewood Hills', price = 180000000, tier = 'luxury',
        entrance = vector4(7.000, 528.000, 175.000, 57.0),
        garage = vector4(-4.600, 541.700, 174.600, 160.0),
        interior = 'story_franklin', slot = 9, enabled = true, photos = { 'https://cfx-nui-bnd_mdt/property_previews/vinewood_villa.webp' },
        doors = { 'sunnudo_houses-franklin_front' }, walkin = true,
    },
    rockford_mansion = {
        label = 'Rockford Hills 대저택', district = 'Rockford Hills', price = 220000000, tier = 'luxury',
        entrance = vector4(-802.310, 175.060, 72.840, 110.0),
        garage = vector4(-813.000, 182.000, 72.500, 110.0),
        interior = 'story_michael', slot = 10, enabled = true, photos = {},
        doors = { 'sunnudo_houses-michael_front', 'sunnudo_houses-michael_garden' }, doubleDoors = { ['sunnudo_houses-michael_front'] = true }, walkin = true,   -- 현관은 양문
    },
    eclipse_penthouse_1 = {
        label = '이클립스 타워 펜트하우스 1', district = 'Rockford Hills', price = 480000000, tier = 'executive',
        entrance = vector4(-775.600, 312.300, 85.700, 180.0),  -- ⚠️ 입구 추정값 → /propertypoint 이름 entrance
        interior = 'exec_eclipse_1', slot = 12, enabled = true, elevator = true, photos = {},
        doors = { 'sunnudo_houses-eclipse_ph1_door' },
    },
    eclipse_penthouse_2 = {
        label = '이클립스 타워 펜트하우스 2', district = 'Rockford Hills', price = 520000000, tier = 'executive',
        entrance = vector4(-775.600, 312.300, 85.700, 180.0),  -- ⚠️ 입구 추정값 → /propertypoint 이름 entrance
        interior = 'exec_eclipse_2', slot = 13, enabled = true, elevator = true, photos = {},
        doors = { 'sunnudo_houses-eclipse_ph2_door' },
    },
    eclipse_penthouse_3 = {
        label = '이클립스 타워 펜트하우스 3', district = 'Rockford Hills', price = 500000000, tier = 'executive',
        entrance = vector4(-775.600, 312.300, 85.700, 180.0),  -- ⚠️ 입구 추정값 → /propertypoint 이름 entrance
        interior = 'exec_eclipse_3', slot = 14, enabled = true, elevator = true, photos = {},
        doors = { 'sunnudo_houses-eclipse_ph3_door' },
    },
    eclipse_apt_3 = {
        label = '이클립스 타워 아파트 3호', district = 'Rockford Hills', price = 300000000, tier = 'high',
        entrance = vector4(-775.600, 312.300, 85.700, 180.0),  -- ⚠️ 입구 추정값 → /propertypoint 이름 entrance
        interior = 'hl_eclipse_3', slot = 15, enabled = true, elevator = true, photos = {},
        doors = { 'sunnudo_houses-eclipse_apt3_door' },
    },
    integrity_apt_28 = {
        label = '4 Integrity Way 아파트 28호', district = 'Pillbox Hill', price = 260000000, tier = 'high',
        entrance = vector4(-47.400, -585.900, 37.950, 70.0),  -- ⚠️ 입구 추정값 → /propertypoint 이름 entrance
        interior = 'hl_integrity_28', slot = 16, enabled = true, elevator = true, photos = {},
        doors = { 'sunnudo_houses-integrity_28_door' },
    },
    integrity_apt_30 = {
        label = '4 Integrity Way 아파트 30호', district = 'Pillbox Hill', price = 280000000, tier = 'high',
        entrance = vector4(-47.400, -585.900, 37.950, 70.0),  -- ⚠️ 입구 추정값 → /propertypoint 이름 entrance
        interior = 'apt_integrity_30', slot = 17, enabled = true, elevator = true, photos = {},
        doors = { 'sunnudo_houses-integrity_30_door' },
    },
    delperro_apt_4 = {
        label = 'Del Perro Heights 아파트 4호', district = 'Del Perro', price = 240000000, tier = 'high',
        entrance = vector4(-1447.000, -537.800, 34.740, 215.0),  -- ⚠️ 입구 추정값 → /propertypoint 이름 entrance
        interior = 'hl_delperro_4', slot = 18, enabled = true, elevator = true, photos = {},
        doors = { 'sunnudo_houses-delperro_4_door' },
    },
    delperro_apt_7 = {
        label = 'Del Perro Heights 아파트 7호', district = 'Del Perro', price = 250000000, tier = 'high',
        entrance = vector4(-1447.000, -537.800, 34.740, 215.0),  -- ⚠️ 입구 추정값 → /propertypoint 이름 entrance
        interior = 'apt_delperro_7', slot = 19, enabled = true, elevator = true, photos = {},
        doors = { 'sunnudo_houses-delperro_7_door' },
    },
    majestic_apt_2 = {
        label = 'Richard Majestic 아파트 2호', district = 'Little Seoul', price = 270000000, tier = 'high',
        entrance = vector4(-936.400, -378.900, 38.960, 115.0),  -- ⚠️ 입구 추정값 → /propertypoint 이름 entrance
        interior = 'hl_majestic_2', slot = 20, enabled = true, elevator = true, photos = {},
        doors = { 'sunnudo_houses-majestic_2_door' },
    },
    tinsel_apt_42 = {
        label = 'Tinsel Towers 아파트 42호', district = 'Rockford Hills', price = 280000000, tier = 'high',
        entrance = vector4(-619.290, 37.690, 43.590, 180.0),
        interior = 'hl_tinsel_42', slot = 21, enabled = true, elevator = true, photos = {},
        doors = { 'sunnudo_houses-tinsel_42_door' },
    },
    forum_bungalow = {
        label = 'Forum Drive 집', district = 'Strawberry', price = 32000000, tier = 'low',
        entrance = vector4(-14.300, -1438.600, 31.100, 180.0),
        interior = 'story_franklin_aunt', slot = 22, enabled = true, photos = {},
        doors = { 'sunnudo_houses-aunt_front' }, walkin = true,
    },
    vespucci_apartment = {
        label = 'Vespucci Beach 아파트', district = 'Vespucci', price = 48000000, tier = 'mid',
        entrance = vector4(-1150.700, -1520.700, 10.600, 35.0),
        interior = 'story_floyd', slot = 23, enabled = true, photos = {},
        doors = { 'sunnudo_houses-floyd_front' }, walkin = true,
    },
    sandy_trailer = {
        label = 'Sandy Shores 트레일러', district = 'Sandy Shores', price = 18000000, tier = 'low',
        entrance = vector4(1973.000, 3818.000, 33.400, 118.0),
        garage = vector4(1966.800, 3823.800, 32.500, 210.0),
        interior = 'story_trailer', slot = 24, enabled = true, photos = {},
        doors = { 'sunnudo_houses-trevor_trailer' }, walkin = true,
    },
    lester_house = {
        label = 'Murrieta Heights 집', district = 'Murrieta Heights', price = 60000000, tier = 'mid',
        entrance = vector4(1273.900, -1719.300, 54.770, 25.0),  -- ⚠️ 입구 추정값 → /propertypoint lester_house entrance
        interior = 'story_lester', slot = 25, enabled = true, photos = {},
        doors = { 'sunnudo_houses-lester_front' }, walkin = true,
    },
}

-- 집 내부
--   type = 'ipl' : 게임에 원래 있는 내부 (bob74_ipl). pos = 도착 자리 (나가기 자리도 여기). 관리자는 집 안에서 /propertyinside
--   world = true : 따로 인스턴스를 만들지 않고 본 세상 그대로 (집주인 · 손님이 같은 공간, 진짜 집처럼)
--                  스토리 집은 진짜 현관문이 있어서 qb-doorlock 으로 잠가 둬요 (README 참고)
--   그 밖     : qb-interior 쉘 (하늘 위 격자에 만들어요). model 이 서버에 없으면 들어가기 전에 막아요
Config.Interiors = {
    -- 비네우드 힐스 스틸트 하우스 (bob74: gta_online/house_hi_1~8)
    hi_house_1 = { type = 'ipl', world = true, pos = vector4(-169.286, 486.494, 137.444, 0.0) },     -- 3655 Wild Oats Drive
    hi_house_2 = { type = 'ipl', world = true, pos = vector4(340.941, 437.180, 149.393, 0.0) },      -- 2044 North Conker Avenue
    hi_house_3 = { type = 'ipl', world = true, pos = vector4(373.023, 416.105, 145.701, 0.0) },      -- 2045 North Conker Avenue
    hi_house_4 = { type = 'ipl', world = true, pos = vector4(-676.127, 588.612, 145.170, 0.0) },     -- 2862 Hillcrest Avenue
    hi_house_5 = { type = 'ipl', world = true, pos = vector4(-763.107, 615.906, 144.140, 0.0) },     -- 2868 Hillcrest Avenue
    hi_house_6 = { type = 'ipl', world = true, pos = vector4(-857.798, 682.563, 152.653, 0.0) },     -- 2874 Hillcrest Avenue
    hi_house_7 = { type = 'ipl', world = true, pos = vector4(120.500, 549.952, 184.097, 0.0) },      -- 2677 Whispymound Drive
    hi_house_8 = { type = 'ipl', world = true, pos = vector4(-1288.000, 440.748, 97.695, 0.0) },     -- 2133 Mad Wayne Thunder
    -- 고층 아파트 (bob74: gta_online/apartment_hi_1~2, dlc_high_life/apartment1~5)
    apt_integrity_30 = { type = 'ipl', world = true, pos = vector4(-35.313, -580.420, 88.712, 0.0) },
    apt_delperro_7 = { type = 'ipl', world = true, pos = vector4(-1477.140, -538.750, 55.526, 0.0) },
    hl_delperro_4 = { type = 'ipl', world = true, pos = vector4(-1468.140, -541.815, 73.444, 0.0) },
    hl_majestic_2 = { type = 'ipl', world = true, pos = vector4(-915.811, -379.432, 113.675, 0.0) },
    hl_tinsel_42 = { type = 'ipl', world = true, pos = vector4(-614.860, 40.678, 97.600, 0.0) },
    hl_eclipse_3 = { type = 'ipl', world = true, pos = vector4(-773.407, 341.766, 211.397, 0.0) },
    hl_integrity_28 = { type = 'ipl', world = true, pos = vector4(-18.079, -583.673, 79.466, 0.0) },
    -- 이클립스 타워 펜트하우스 (bob74: dlc_executive/apartment1~3)
    exec_eclipse_1 = { type = 'ipl', world = true, pos = vector4(-787.781, 334.923, 215.838, 0.0) },
    exec_eclipse_2 = { type = 'ipl', world = true, pos = vector4(-773.226, 322.825, 194.886, 0.0) },
    exec_eclipse_3 = { type = 'ipl', world = true, pos = vector4(-787.781, 334.923, 186.113, 0.0) },
    -- 스토리 주인공 집 (그 자리에 진짜 있는 내부)
    story_franklin = { type = 'ipl', world = true, pos = vector4(7.119, 536.615, 176.028, 0.0) },
    story_michael = { type = 'ipl', world = true, pos = vector4(-813.603, 179.474, 72.153, 0.0) },
    story_trailer = { type = 'ipl', world = true, pos = vector4(1972.610, 3817.040, 33.428, 0.0) },
    story_franklin_aunt = { type = 'ipl', world = true, pos = vector4(-11.830, -1437.690, 31.110, 0.0) },  -- gtahash v_franklins 기준점 +1m
    story_floyd = { type = 'ipl', world = true, pos = vector4(-1153.180, -1518.350, 10.630, 0.0) },         -- gtahash v_trevors 기준점 +1m
    story_lester = { type = 'ipl', world = true, pos = vector4(1272.980, -1719.140, 54.620, 0.0) },         -- gtahash v_lesters 기준점 +1m
    -- qb-interior 쉘 (지금 서버에 모델이 있는 것만)
    mid = { exportName = 'CreateTier1House', model = 'shell_v16mid' },
    michael = { exportName = 'CreateMichael', model = 'shell_michael' },
    ranch = { exportName = 'CreateRanchShell', model = 'shell_ranch' },
}

-- 집 안 기준점: 가구 좌표 · 요리 자리 계산에 같이 써요 (client · server 둘 다)
function Config.InteriorOrigin(property)
    local it = property and Config.Interiors[property.interior]
    if it and it.type == 'ipl' and it.pos then return vector3(it.pos.x, it.pos.y, it.pos.z) end
    local slot = tonumber(property and property.slot) or 1
    local col, line = (slot - 1) % 8, math.floor((slot - 1) / 8)
    return vector3(Config.ShellOrigin.x + col * Config.ShellSpacing, Config.ShellOrigin.y + line * Config.ShellSpacing, Config.ShellOrigin.z)
end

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
