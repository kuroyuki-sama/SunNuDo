Config = {}

--------------------------------------------------------------------------------
-- 선누도 요리 (bnd_cook)
--   어디서: 식당 주방 (아래 Restaurants) · 집 (bnd_property 가구 '가스레인지 (요리)' 옆)
--   무엇을: Config.Recipes 의 레시피 (재료 아이템 → 요리 아이템)
--   서버가 위치 · 재료 · 요리 시간을 다시 확인해요 (개발 규칙 5)
--------------------------------------------------------------------------------

Config.InteractDistance = 1.6      -- 요리 자리에서 [E] 가 뜨는 거리
Config.ServerDistance = 3.0        -- 서버가 허용하는 거리
Config.Scenario = 'PROP_HUMAN_BBQ' -- 요리하는 동작
Config.CancelKey = 73              -- X: 요리 그만두기

-- 식당 (관리자: 주방 자리는 그 자리에서 바라보는 방향을 보고 /cookpoint 식당번호 자리번호, 카운터는 /cookcounter 식당번호)
--   price 가 있는 식당 = 플레이어가 살 수 있는 식당 (주인만 요리 · 카운터에서 진열 · 판매)
--   npc 가 있는 식당 = NPC 가 카운터(counter)에 서서 메뉴(menu)를 파는 곳 (사거나 요리할 수 없어요 · 값은 bnd_shop 과 같게)
-- ⚠️ 자리는 추정값이에요. 게임 안에서 꼭 맞춰 주세요.
local NpcMenu = {
    { item = 'sandwich',     price = 6000 },
    { item = 'tosti',        price = 7000 },
    { item = 'kurkakola',    price = 4000 },
    { item = 'coffee',       price = 5000 },
    { item = 'water_bottle', price = 3000 },
    { item = 'beer',         price = 5000 },
}
Config.Restaurants = {
    {
        -- 바닐라 장소 (맵 파일 없음) · NPC 식당
        label = '옐로 잭 인 (샌디 쇼어스)',
        blip = { pos = vector3(1986.0, 3054.0, 47.2), sprite = 93, colour = 47 },     -- 지도 표시 (없애려면 blip = false)
        counter = vector4(1984.6, 3052.9, 47.22, 240.0),   -- NPC 가 서는 바 안쪽 ⚠️ 추정값 · /cookcounter 1
        npc = { model = 's_m_y_chef_01', menu = NpcMenu },
        stations = {},
    },
    {
        -- 바닐라 실내 (맵 파일 없음) · NPC 식당
        label = '테킬라라 (바인우드)',
        blip = { pos = vector3(-565.1, 276.6, 83.1), sprite = 93, colour = 47 },
        counter = vector4(-561.6, 287.5, 82.18, 265.0),    -- NPC 가 서는 바 안쪽 ⚠️ 추정값 · /cookcounter 2
        npc = { model = 's_f_y_bartender_01', menu = {
            { item = 'beer',      price = 5000 },
            { item = 'whiskey',   price = 15000 },
            { item = 'vodka',     price = 12000 },
            { item = 'kurkakola', price = 4000 },
            { item = 'sandwich',  price = 6000 },
        } },
        stations = {},
    },
    {
        -- [maps]/vw_upna 실내 맵 (Up-n-Atom 버거 바인우드). ⚠️ 주방 · 카운터 자리는 추정값이에요.
        --   주방 그릴 앞에서 /cookpoint 3 1 · /cookpoint 3 2, 손님 쪽 카운터 앞에서 /cookcounter 3
        label = '업앤아톰 버거 (바인우드)',
        business = 'rest_1',   -- 사업체 사업장 (bnd_business) · 인수는 가게 앞 관리인 · 요리 · 진열은 그 사업체 직원
        blip = { pos = vector3(80.76, 273.01, 110.21), sprite = 106, colour = 1 },
        price = 150000000,
        counter = vector4(81.5, 279.5, 110.21, 340.0),     -- ⚠️ 추정값 · /cookcounter 3
        stations = {
            vector4(85.0, 284.0, 110.21, 160.0),     -- 주방 그릴 1 (추정)
            vector4(83.0, 285.0, 110.21, 160.0),     -- 주방 그릴 2 (추정)
        },
        fridge = vector4(84.5, 280.5, 110.21, 160.0),     -- ⚠️ 임시 · /cookfridge 3
        kiosk = vector4(79.5, 279.5, 110.21, 340.0),      -- ⚠️ 임시 · /cookkiosk 3
    },
    {
        -- [maps]/moreo_taco 실내 맵 (Moreo Taco Restaurant, 베스푸치 -1160, -1256). ⚠️ 주방 · 카운터 자리는 추정값이에요.
        --   주방에서 /cookpoint 4 1 · /cookpoint 4 2, 손님 쪽 카운터 앞에서 /cookcounter 4
        label = '모레오 타코 (베스푸치)',
        business = 'rest_2',
        blip = { pos = vector3(-1160.2, -1255.9, 6.0), sprite = 106, colour = 47 },
        price = 150000000,
        counter = vector4(-1160.2, -1255.9, 5.2, 0.0),     -- ⚠️ 추정값 · /cookcounter 4
        stations = {
            vector4(-1164.0, -1262.0, 5.2, 180.0),   -- 주방 1 (추정)
            vector4(-1162.0, -1262.0, 5.2, 180.0),   -- 주방 2 (추정)
        },
        fridge = vector4(-1162.5, -1253.9, 5.2, 180.0),   -- ⚠️ 임시 · /cookfridge 4
        kiosk = vector4(-1158.2, -1255.9, 5.2, 0.0),      -- ⚠️ 임시 · /cookkiosk 4
    },
}

-- 식당 사기 (price 가 있는 식당)
--   business = '사업장id' 인 식당은 bnd_business 사업체예요: 카운터에서 살 수 없고 가게 앞 관리인에게 인수해요.
--   그 사업체 직원은 요리 · 진열 · 금고(→ 사업체 공용 계좌)를 쓰고, 사장(관리자 권한)은 /사업체카운터 · /사업체주방 으로 자리를 옮겨요
--   카운터 [E]: 주인이 없으면 사기 · 주인은 음식 진열 · 빼기 · 금고 받기 · 식당 팔기 · 손님은 진열된 음식 사기 (돈은 식당 금고로)
--   진열할 수 있는 음식 = 식당에서 만들 수 있는 레시피(where.restaurant)의 결과 아이템 → 식당 전용 음식은 where = { restaurant = true } 로
Config.CounterDistance = 1.6       -- 카운터에서 [E] 가 뜨는 거리
Config.SellBackRate = 0.5          -- 식당을 팔면 산 값의 이 비율 + 금고 돈을 받아요
Config.MaxFoodPrice = 5000000      -- 음식 1개 최고 값
Config.MaxStock = 100              -- 한 음식을 진열할 수 있는 최대 개수

--------------------------------------------------------------------------------
-- 조합 요리 (3단계): 재료 13종 중 3개를 골라 요리해요 (식당 작업대에서만)
--   레시피와 일치하면 요리 · 아니면 썩은 음식 (재료 3개는 어느 쪽이든 사라져요)
--------------------------------------------------------------------------------
Config.PickCount = 3               -- 고르는 재료 개수
Config.AllowDuplicate = true       -- 같은 재료를 여러 개 고를 수 있어요
Config.CraftSeconds = 8            -- 조합 요리 시간 (초)

-- 재료 13종 (item 은 qb-core shared/items.lua 의 아이템 이름과 같아야 해요. 직접 맞추세요)
--   gold_ore · apple 은 bnd_work 에서 쓰는 이름이에요. 나머지는 제안한 이름이에요.
Config.Ingredients = {
    { item = 'fish', label = '물고기' },
    { item = 'gold_ore', label = '금광석' },
    { item = 'apple', label = '사과' },
    { item = 'bread', label = '빵' },
    { item = 'egg', label = '계란' },
    { item = 'seasoning', label = '양념' },
    { item = 'noodles', label = '면사리' },
    { item = 'broth', label = '국물' },
    { item = 'cheese', label = '치즈' },
    { item = 'rice', label = '쌀' },
    { item = 'honey', label = '꿀' },
    { item = 'milk', label = '우유' },
    { item = 'vegetable', label = '채소' },
    { item = 'meat', label = '고기'},
}

-- 조합 레시피 (직접 추가하세요. items 는 순서와 상관없이 3개가 맞으면 성공)
--   { id = 'sample', label = '요리 이름', items = { 'bread', 'egg', 'cheese' }, result = { item = '요리아이템', count = 1 } },
Config.Combos = {
    { id = 'isak_toast', label = '김선채의 이삭토스트', items = { 'bread', 'egg', 'vegetable' }, result = { item = 'isak_toast', count = 1 } },
    { id = 'eternal_soup', label = '만년스프', items = { 'broth', 'seasoning', 'rice' }, result = { item = 'eternal_soup', count = 1 } },
    { id = 'hanjeong_seonjae', label = '한정선재', items = { 'apple', 'rice', 'milk' }, result = { item = 'hanjeong_seonjae', count = 1 } },
    { id = 'yoajeong', label = '요아정', items = { 'milk', 'honey', 'apple' }, result = { item = 'yoajeong', count = 1 } },
    { id = 'jiro_ramen', label = '지로라멘', items = { 'noodles', 'broth', 'seasoning' }, result = { item = 'jiro_ramen', count = 1 } },
    { id = 'gorgonzola_pizza', label = '고르곤졸라 피자', items = { 'bread', 'honey', 'cheese' }, result = { item = 'gorgonzola_pizza', count = 1 } },
    { id = 'golden_apple', label = '황금사과', items = { 'gold_ore', 'apple', 'gold_ore' }, result = { item = 'golden_apple', count = 1 } },
    { id = 'gwamegi', label = '과메기', items = { 'fish', 'fish', 'fish' }, result = { item = 'gwamegi', count = 1 } },
    { id = 'goldfish', label = '금붕어', items = { 'gold_ore', 'fish', 'gold_ore' }, result = { item = 'goldfish', count = 1 } },
    { id = 'cheese_omelet', label = '치즈계란말이', items = { 'cheese', 'egg', 'seasoning' }, result = { item = 'cheese_omelet', count = 1 } },
    { id = 'unagi_don', label = '장어덮밥', items = { 'fish', 'rice', 'seasoning' }, result = { item = 'unagi_don', count = 1 } },
    { id = 'vongole_pasta', label = '봉골레파스타', items = { 'fish', 'noodles', 'seasoning' }, result = { item = 'vongole_pasta', count = 1 } },
    { id = 'janchi_guksu', label = '잔치국수', items = { 'fish', 'broth', 'noodles' }, result = { item = 'janchi_guksu', count = 1 } },
    { id = 'bomdong_bibimbap', label = '봄동비빔밥', items = { 'vegetable', 'rice', 'seasoning' }, result = { item = 'bomdong_bibimbap', count = 1 } },
    { id = 'gao_tangsuyuk', label = '가오 탕수육', items = { 'meat', 'rice', 'vegetable' }, result = { item = 'gao_tangsuyuk', count = 1 } },
}

Config.Rotten = { item = 'rotten_food', count = 1 }   -- 조합이 맞지 않을 때 나오는 썩은 음식

-- ★ 경험치 (bnd_skill 'cook')
Config.XpSuccess = 12              -- 조합 성공
Config.XpFail = 2                  -- 썩은 음식이 나왔을 때
Config.StationXpBonus = 0.2        -- 식당 작업대에서 요리하면 경험치 +20%

-- 재료 NPC (계란 · 양념 · 국물 · 치즈를 팔아요)
--   ⚠️ 위치와 가격은 임시예요. 위치는 pos 를 바꾸세요. 가격은 미정이라 5000으로 해 뒀어요.
Config.IngredientShop = {
    npc = { model = 's_m_y_chef_01', pos = vector4(792.70, -735.20, 27.48, 90.80) },
    blip = { sprite = 52, colour = 2, scale = 0.8, name = '재료 상점' },
    items = {
        { item = 'egg', label = '계란', price = 2000 },
        { item = 'seasoning', label = '양념', price = 3000 },
        { item = 'broth', label = '국물', price = 1500 },
        { item = 'cheese', label = '치즈', price = 2000 },
        { item = 'meat', label = '고기', price = 3000},
        { item = 'rice', label = '쌀', price = 1500},
        { item = 'noodles', label = '면사리', price = 2000},
        { item = 'milk', label = '우유', price = 2500},
        { item = 'vegetable', label = '채소', price = 2000},
    },
}

--------------------------------------------------------------------------------
-- 식당 시설 (냉장고 · 키오스크)
--   위치는 게임 안에서 /cookfridge 식당번호 · /cookkiosk 식당번호 로 정해요 (관리자)
--   프롭 모델은 앞에서부터 처음 게임에 있는 것을 써요. 안 보이면 이름을 바꾸세요
--------------------------------------------------------------------------------
Config.Fridge = { slots = 64, maxweight = 2000000 }
Config.FacilityDistance = 1.8          -- 이 거리(m) 안에서 [E]
Config.FacilityZOffset = -1.0          -- 프롭을 바닥에 맞추는 높이 보정 (서 있는 자리 z 기준)
Config.FacilityModels = {
    fridge = { 'prop_fridge_01', 'prop_fridge_03', 'prop_trailr_fridge' },
    kiosk = { 'prop_till_01', 'prop_vend_snak_01', 'prop_atm_01' },
}
Config.MenuPriceMax = 500000     -- MDT에서 정할 수 있는 요리 최대 가격

-- 배달
Config.Delivery = {
    Fee = 5000,                 -- 배달비 (손님이 내고 배달한 직원이 받아요, 임시)
    MaxPerItem = 20,             -- 한 요리를 한 번에 주문할 수 있는 최대 개수
    MaxTotal = 100,              -- 한 주문의 총 개수
    ExpireMinutes = 10,         -- 직원이 수락하기 전 제한 시간
    DeliverRange = 6.0,         -- 목적지에서 이 거리(m) 안에서 전달
    Blip = { sprite = 1, colour = 5, scale = 0.9, name = '배달 목적지' },
    -- 배달 오토바이: 배달 중일 때 아래 자리에서 [E] 로 꺼내요 (한 사람에 한 대 · 배달이 끝나면 사라져요)
    Bike = {
        Model = 'faggio',
        Spawns = {
            vector4(-1167.17, -1271.13, 6.05, 111.64),
            vector4(83.09, 268.74, 109.78, 156.02),
        },
        Range = 3.0,            -- 자리에서 이 거리(m) 안에서 [E]
    },
}