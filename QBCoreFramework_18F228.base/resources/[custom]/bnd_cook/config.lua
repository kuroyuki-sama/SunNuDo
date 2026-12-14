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
        stations = {
            vector4(1984.6, 3052.9, 47.22, 240.0),   -- 바 카운터 안쪽 1
            vector4(1983.2, 3050.6, 47.22, 240.0),   -- 바 카운터 안쪽 2
        },
    },
    {
        -- 바닐라 실내 (맵 파일 없음). ⚠️ 바 안쪽 자리는 추정값이에요. /cookpoint 2 자리번호 로 맞춰 주세요.
        label = '테킬라라 (바인우드)',
        blip = { pos = vector3(-565.1, 276.6, 83.1), sprite = 93, colour = 47 },
        stations = {
            vector4(-561.6, 287.5, 82.18, 265.0),    -- 바 카운터 안쪽 1
            vector4(-562.0, 289.4, 82.18, 265.0),    -- 바 카운터 안쪽 2
        },
    },
    {
        -- 다이아몬드 카지노 안 바 (bob74_ipl 이 불러와요). 카지노 지도 표시는 bnd_casino 가 해서 여긴 끔.
        -- ⚠️ 바 안쪽 자리는 추정값이에요. /cookpoint 3 자리번호 로 맞춰 주세요.
        label = '다이아몬드 카지노 바',
        blip = false,
        -- 카지노 주인 갱단만 요리할 수 있어요 (bnd_casino 가 정해요)
        access = { resource = 'bnd_casino', export = 'CanUseBar', deny = '카지노를 가진 조직만 이 바에서 요리할 수 있어요.' },
        stations = {
            vector4(1110.3, 208.5, -49.44, 40.0),    -- 바 카운터 안쪽 1
            vector4(1112.4, 207.2, -49.44, 40.0),    -- 바 카운터 안쪽 2
        },
    },
}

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
