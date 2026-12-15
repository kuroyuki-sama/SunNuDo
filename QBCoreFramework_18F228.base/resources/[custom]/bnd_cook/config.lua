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

-- 식당 주방 요리 자리 (관리자: 그 자리에서 바라보는 방향을 보고 /cookpoint 식당번호 자리번호)
-- 바닐라 장소 (맵 파일 없음). ⚠️ 바 안쪽 자리는 추정값이에요. 게임 안에서 꼭 맞춰 주세요.
Config.Restaurants = {
    {
        label = '옐로 잭 인 (샌디 쇼어스)',
        blip = { pos = vector3(1986.0, 3054.0, 47.2), sprite = 93, colour = 47 },     -- 지도 표시 (없애려면 blip = false)
        price = 150000000,                                 -- 식당 값 (넣으면 살 수 있는 식당 · 주인만 요리)
        counter = vector4(1982.3, 3053.3, 47.22, 60.0),    -- 카운터 (손님 · 주인 [E]) ⚠️ 추정값 · /cookcounter 1
        stations = {
            vector4(1984.6, 3052.9, 47.22, 240.0),   -- 바 카운터 안쪽 1
            vector4(1983.2, 3050.6, 47.22, 240.0),   -- 바 카운터 안쪽 2
        },
    },
    {
        -- 바닐라 실내 (맵 파일 없음). ⚠️ 바 안쪽 자리는 추정값이에요. /cookpoint 2 자리번호 로 맞춰 주세요.
        label = '테킬라라 (바인우드)',
        blip = { pos = vector3(-565.1, 276.6, 83.1), sprite = 93, colour = 47 },
        price = 250000000,
        counter = vector4(-564.4, 288.6, 82.18, 85.0),     -- ⚠️ 추정값 · /cookcounter 2
        stations = {
            vector4(-561.6, 287.5, 82.18, 265.0),    -- 바 카운터 안쪽 1
            vector4(-562.0, 289.4, 82.18, 265.0),    -- 바 카운터 안쪽 2
        },
    },
    {
        -- [maps]/vw_upna 실내 맵 (Up-n-Atom 버거 바인우드). ⚠️ 주방 · 카운터 자리는 추정값이에요.
        --   주방 그릴 앞에서 /cookpoint 3 1 · /cookpoint 3 2, 손님 쪽 카운터 앞에서 /cookcounter 3
        label = '업앤아톰 버거 (바인우드)',
        blip = { pos = vector3(80.76, 273.01, 110.21), sprite = 106, colour = 1 },
        price = 200000000,
        counter = vector4(81.5, 279.5, 110.21, 340.0),     -- ⚠️ 추정값 · /cookcounter 3
        stations = {
            vector4(85.0, 284.0, 110.21, 160.0),     -- 주방 그릴 1 (추정)
            vector4(83.0, 285.0, 110.21, 160.0),     -- 주방 그릴 2 (추정)
        },
    },
}

-- 식당 사기 (price 가 있는 식당)
--   카운터 [E]: 주인이 없으면 사기 · 주인은 음식 진열 · 빼기 · 금고 받기 · 식당 팔기 · 손님은 진열된 음식 사기 (돈은 식당 금고로)
--   진열할 수 있는 음식 = 식당에서 만들 수 있는 레시피(where.restaurant)의 결과 아이템 → 식당 전용 음식은 where = { restaurant = true } 로
Config.CounterDistance = 1.6       -- 카운터에서 [E] 가 뜨는 거리
Config.SellBackRate = 0.5          -- 식당을 팔면 산 값의 이 비율 + 금고 돈을 받아요
Config.MaxFoodPrice = 5000000      -- 음식 1개 최고 값
Config.MaxStock = 100              -- 한 음식을 진열할 수 있는 최대 개수

-- 레시피 (나중에 추가해요)
--   id          : 영어 이름 (겹치지 않게)
--   label       : 메뉴에 보이는 이름
--   seconds     : 요리 시간
--   where       : { restaurant = true, home = true } 둘 중 어디서 만들 수 있는지
--   ingredients : { { item = '아이템이름', count = 개수 }, ... }   (qb-core shared/items.lua 에 있어야 해요)
--   result      : { item = '아이템이름', count = 개수 }
-- 식당에 access = { resource = '모드', export = '함수', deny = '안내' } 를 넣으면 그 모드가 허락한 사람만 요리해요
-- 예)
--   { id = 'burger', label = '버거', seconds = 10, where = { restaurant = true, home = true },
--     ingredients = { { item = 'bread', count = 1 }, { item = 'meat', count = 1 } },
--     result = { item = 'burger', count = 1 } },
Config.Recipes = {
}
