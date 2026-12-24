Config = {}

--------------------------------------------------------------------------------
-- 선누도 불법 총기 제작소 (bnd_gunmaker)
--   언더그라운드의 총기 제작대에서 재료를 모아 총기 · 총기 부품을 만들어요
--   만들 수 있는 사람 = 불법 총기 제작소를 인수한 갱단 조직원 (bnd_illegal · 한실장)
--   (만든 총 · 부품은 누구나 쓰고 거래할 수 있어요)
--------------------------------------------------------------------------------
Config.Business = 'gunmaker'      -- bnd_illegal 의 사업체 id

-- 제작대 (관리자: 놓을 곳을 바라보고 /gunbench → 앞 1m 로 옮겨요 · 서버에 저장돼요)
Config.Bench = {
    Enabled = true,
    Coords = vector4(1110.0, -3163.0, -37.5, 180.0),   -- ⚠️ 언더그라운드(클럽하우스) 안 추정값
    Models = { 'gr_prop_gr_bench_04b', 'prop_tool_bench02', 'prop_table_03b' },   -- 앞에서부터 게임에 있는 모양을 써요
    InteractDistance = 1.8,            -- [E] 가 뜨는 거리 (m)
    ServerDistance = 3.5,              -- 서버가 허용하는 거리 (m)
}

-- 제작법: kind = 'gun' 총기 · 'part' 총기 부품 (창의 탭) / seconds = 만드는 시간 / parts = 재료
--   총기 몸통 · 총열 · 격발 장치 · 광학 렌즈: 총기 창고 소탕 작전 (bnd_sweep · 강실장)
--   철광석 · 구리광석: 채광 · 목재: 벌목
--   총을 더 넣으려면 qb-core 아이템 이름(weapon_...)으로 한 줄 추가하면 돼요
--   어떤 총에 어떤 부품이 달리는지는 qb-weapons/config.lua 의 WeaponAttachments 가 정해요
Config.Recipes = {
    { kind = 'gun', item = 'weapon_snspistol', label = 'SNS 권총', seconds = 30, desc = '주머니에 숨기기 좋은 작은 권총 · 권총 탄약',
        parts = { { item = 'gun_frame', count = 1 }, { item = 'gun_barrel', count = 1 }, { item = 'gun_trigger', count = 1 }, { item = 'iron_ore', count = 2 } } },
    { kind = 'gun', item = 'weapon_heavypistol', label = '헤비 권총', seconds = 35, desc = '묵직한 대형 권총 · 권총 탄약',
        parts = { { item = 'gun_frame', count = 2 }, { item = 'gun_barrel', count = 1 }, { item = 'gun_trigger', count = 1 }, { item = 'iron_ore', count = 4 } } },
    { kind = 'gun', item = 'weapon_machinepistol', label = 'Tec-9', seconds = 40, desc = '소형 자동 권총 · 권총 탄약',
        parts = { { item = 'gun_frame', count = 3 }, { item = 'gun_barrel', count = 2 }, { item = 'gun_trigger', count = 2 }, { item = 'iron_ore', count = 5 } } },
    { kind = 'gun', item = 'weapon_microsmg', label = '마이크로 SMG', seconds = 45, desc = '한 손으로 쏘는 기관단총 (운전하면서도) · 기관단총 탄약',
        parts = { { item = 'gun_frame', count = 5 }, { item = 'gun_barrel', count = 2 }, { item = 'gun_trigger', count = 3 }, { item = 'iron_ore', count = 6 }, { item = 'copper_ore', count = 3 } } },
    { kind = 'gun', item = 'weapon_assaultrifle', label = '돌격소총 (AK)', seconds = 60, desc = '묵직한 자동 소총 · 소총 탄약',
        parts = { { item = 'gun_frame', count = 10 }, { item = 'gun_barrel', count = 5 }, { item = 'gun_trigger', count = 5 }, { item = 'iron_ore', count = 10 }, { item = 'wood', count = 5 } } },
    { kind = 'part', item = 'smallscope_attachment', label = '레드도트 조준경', seconds = 20, desc = '조준하면 화면 가운데에 빨간 점이 떠요. 마이크로 SMG · SMG · 돌격소총에 달아요.',
        parts = { { item = 'optic_lens', count = 2 }, { item = 'iron_ore', count = 1 }, { item = 'copper_ore', count = 1 } } },
    { kind = 'part', item = 'medscope_attachment', label = '중거리 스코프', seconds = 25, desc = '카빈 소총에 달아요.',
        parts = { { item = 'optic_lens', count = 4 }, { item = 'iron_ore', count = 2 }, { item = 'copper_ore', count = 2 } } },
    { kind = 'part', item = 'suppressor_attachment', label = '소음기', seconds = 20, desc = '세라믹 · .50 구경 · AP · 헤비 권총 · Tec-9 · 마이크로 SMG · 돌격소총, 상점 권총 · SMG · 카빈 소총에 달아요. (SNS 권총 · 리볼버 · 소형 소총은 안 돼요)',
        parts = { { item = 'gun_barrel', count = 1 }, { item = 'iron_ore', count = 3 } } },
    { kind = 'part', item = 'clip_attachment', label = '확장 탄창', seconds = 15, desc = '여기서 만드는 총과 상점 총 모두에 달아요. (리볼버는 안 돼요)',
        parts = { { item = 'gun_trigger', count = 1 }, { item = 'iron_ore', count = 2 } } },
    { kind = 'part', item = 'drum_attachment', label = '드럼 탄창', seconds = 25, desc = 'Tec-9 · SMG · 돌격소총 · 소형 소총 · 카빈 소총에 달아요.',
        parts = { { item = 'gun_trigger', count = 2 }, { item = 'iron_ore', count = 4 }, { item = 'copper_ore', count = 2 } } },
    { kind = 'part', item = 'flashlight_attachment', label = '전술 손전등', seconds = 15, desc = '.50 구경 · AP · 헤비 권총 · 마이크로 SMG · 돌격소총, 상점 권총 · SMG · 카빈 소총에 달아요.',
        parts = { { item = 'optic_lens', count = 1 }, { item = 'copper_ore', count = 2 } } },
    { kind = 'part', item = 'grip_attachment', label = '손잡이 그립', seconds = 15, desc = '돌격소총 · 카빈 소총에 달아요.',
        parts = { { item = 'wood', count = 3 }, { item = 'iron_ore', count = 2 } } },
    -- 추가 권총 (데미지는 bnd_combat/config.lua) · 새 총은 맨 끝에 넣어 주세요 (게임 안 설정이 순서 번호로 저장돼요)
    { kind = 'gun', item = 'weapon_ceramicpistol', label = '세라믹 권총', seconds = 30, desc = '얇고 가벼운 권총 · 권총 탄약',
        parts = { { item = 'gun_frame', count = 1 }, { item = 'gun_barrel', count = 2 }, { item = 'gun_trigger', count = 1 }, { item = 'iron_ore', count = 3 } } },
    { kind = 'gun', item = 'weapon_revolver', label = '리볼버', seconds = 40, desc = '느리지만 묵직한 6연발 권총 · 권총 탄약',
        parts = { { item = 'gun_frame', count = 3 }, { item = 'gun_barrel', count = 1 }, { item = 'gun_trigger', count = 1 }, { item = 'iron_ore', count = 5 }, { item = 'copper_ore', count = 2 } } },
    { kind = 'gun', item = 'weapon_pistol50', label = '.50 구경 권총', seconds = 50, desc = '머리 두 발이면 쓰러뜨리는 대구경 권총 · 권총 탄약',
        parts = { { item = 'gun_frame', count = 5 }, { item = 'gun_barrel', count = 2 }, { item = 'gun_trigger', count = 2 }, { item = 'iron_ore', count = 6 } } },
    { kind = 'gun', item = 'weapon_appistol', label = 'AP 권총', seconds = 50, desc = '방아쇠를 당기고 있으면 연사되는 자동 권총 · 권총 탄약',
        parts = { { item = 'gun_frame', count = 4 }, { item = 'gun_barrel', count = 3 }, { item = 'gun_trigger', count = 3 }, { item = 'iron_ore', count = 8 }, { item = 'copper_ore', count = 4 } } },
}
