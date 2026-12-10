Config = {}

-- 옷가게 · 미용실 가격 (원) — 바꾼 칸마다 한 번씩 (색만 바꿔도 1개로 쳐요)
--   0 이면 공짜. 처음 캐릭터 만들 때와 관리자 /creator 는 돈을 안 받아요
Config.Prices = {
    -- 옷
    torso2 = 30000,      -- 상의
    ['t-shirt'] = 10000, -- 이너
    arms = 0,            -- 팔 모양 (상의에 맞추는 칸)
    vest = 15000,        -- 조끼
    pants = 20000,       -- 하의
    shoes = 15000,       -- 신발
    bag = 10000,         -- 가방
    accessory = 10000,   -- 목걸이 · 넥타이
    mask = 10000,        -- 마스크
    decals = 0,          -- 스티커 · 무늬
    -- 액세서리
    hat = 10000, glass = 10000, ear = 8000, watch = 20000, bracelet = 8000,
    -- 미용실
    hair = 15000, eyebrows = 5000, beard = 8000, eye_color = 5000,
    makeup = 8000, blush = 5000, lipstick = 5000,
}
