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
-- ⚠️ 버거샷 주방 좌표는 건물 기준점 근처 추정값이에요. 게임 안에서 꼭 맞춰 주세요.
Config.Restaurants = {
    {
        label = '버거샷 (베스푸치)',
        blip = { pos = vector3(-1195.0, -893.0, 13.9), sprite = 106, colour = 47 },   -- 지도 표시 (없애려면 blip = false)
        stations = {
            vector4(-1201.5, -898.5, 13.9, 34.0),
            vector4(-1199.0, -896.8, 13.9, 34.0),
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
-- 예)
--   { id = 'burger', label = '버거', seconds = 10, where = { restaurant = true, home = true },
--     ingredients = { { item = 'bread', count = 1 }, { item = 'meat', count = 1 } },
--     result = { item = 'burger', count = 1 } },
Config.Recipes = {
}
