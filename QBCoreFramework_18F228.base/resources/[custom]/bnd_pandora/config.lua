Config = {}

--------------------------------------------------------------------------------
-- 선누도 판도라 연구소 (bnd_pandora)
--   언더그라운드의 약품 작업대에서 재료를 모아 약품 4종을 만들어요
--   만들 수 있는 사람 = 아래 Gangs 의 조직원 + 관리자가 /pandoraowner 로 정한 갱단 조직원
--   (만든 약품은 누구나 쓸 수 있어요 · 거래도 돼요)
--------------------------------------------------------------------------------
Config.Gangs = { pandora = true }      -- 판도라 연구소 (bnd_jobs 의 갱 이름)

-- 작업대 (관리자: 놓을 곳을 바라보고 /pandorabench → 앞 1m 로 옮겨요 · 서버에 저장돼요)
Config.Bench = {
    Enabled = true,
    Coords = vector4(1107.0, -3163.0, -37.5, 180.0),   -- ⚠️ 언더그라운드(클럽하우스) 안 추정값
    Models = { 'bkr_prop_meth_table01a', 'prop_tool_bench02', 'prop_table_03b' },   -- 앞에서부터 게임에 있는 모양을 써요
    InteractDistance = 1.8,            -- [E] 가 뜨는 거리 (m)
    ServerDistance = 3.5,              -- 서버가 허용하는 거리 (m)
}

-- 제작법 (parts = 재료 · seconds = 만드는 시간 · count = 한 번에 나오는 개수)
--   빈 주사기 · 화학 시약: 언더그라운드 장씨 암시장 (bnd_hideout BlackMarketItems)
--   붕대: 편의점 · 벌집 · 사과: 벌목하다 덤으로 · 구리광석 · 철광석: 채광
Config.Recipes = {
    {
        item = 'revive_kit', label = '긴급 소생 팩', seconds = 20, count = 1,
        desc = 'PVE 미션 중 쓰러지면 자동으로 써져서 바로 일어나고, 공용 목숨도 줄지 않아요. 미션마다 파티 전체에서 1번만 돼요.',
        parts = { { item = 'empty_syringe', count = 2 }, { item = 'chem_reagent', count = 4 }, { item = 'iron_ore', count = 2 } },
    },
    {
        item = 'limit_over_patch', label = '리미트 오버 패치', seconds = 15, count = 1,
        desc = '10분 동안 최대 체력 +60. 끝나거나 쓰러지면 스트레스 +20. 다시 쓰려면 20분. 불법 물품이에요.',
        parts = { { item = 'bandage', count = 2 }, { item = 'chem_reagent', count = 3 }, { item = 'copper_ore', count = 2 } },
    },
    {
        item = 'recovery_syringe', label = '회복 주사', seconds = 12, count = 1,
        desc = '1초 만에 맞고 바로 체력 +100.',
        parts = { { item = 'empty_syringe', count = 1 }, { item = 'chem_reagent', count = 2 }, { item = 'apple', count = 1 } },
    },
    {
        item = 'h_patch', label = 'H-패치', seconds = 10, count = 1,
        desc = '5초 동안 붕대의 3배(체력 +90)를 회복해요. 회복 중에 맞으면 멈춰요. 불법 물품이에요.',
        parts = { { item = 'bandage', count = 3 }, { item = 'chem_reagent', count = 1 }, { item = 'beehive', count = 1 } },
    },
}

-- 약품 효과
Config.Recovery = { Seconds = 1, Heal = 100 }                    -- 회복 주사: 맞는 시간(초) · 회복량
Config.HPatch = { Seconds = 1.5, Heal = 90, Duration = 5 }       -- H-패치: 붙이는 시간(초) · 모두 회복량 (붕대 30 × 3) · 회복 시간(초)
Config.LimitOver = {
    Seconds = 2,             -- 붙이는 시간 (초)
    MaxHealth = 60,          -- 늘어나는 최대 체력
    DurationMinutes = 10,    -- 지속 시간 (분)
    CooldownMinutes = 20,    -- 쓴 뒤 다시 쓸 수 있을 때까지 (분)
    Stress = 20,             -- 끝나거나 쓰러지면 오르는 스트레스
}
