Config = {}

--------------------------------------------------------------------------------
-- 총기 밸런스 (사람이 사람을 쏠 때만 · NPC 는 원래대로)
--   체력 100 (GTA 체력 200 중 100 아래로 떨어지면 쓰러져요)
--   head = 머리 한 발 · body = 몸 · 팔 · 다리 한 발
--   기준: 권총 머리 34 → 3발 · 몸 20 → 5발
--   산탄총은 한 발에 산탄 8알이라 알 하나 값이에요 (가까이서 다 맞으면 몸 56 · 머리 72)
--------------------------------------------------------------------------------
Config.Weapons = {
    --                               head  body      상점 값      머리 / 몸 (방탄복 없을 때 · 있을 때)
    weapon_pistol        = { head = 34, body = 20 },   -- 150만    3 / 5   ·  5 / 8
    weapon_combatpistol  = { head = 36, body = 22 },   -- 220만    3 / 5   ·  5 / 7  (연사 빠름)
    -- 불법 제작 권총 (bnd_gunmaker)
    --   cap = true: GTA 원래 데미지가 이 표보다 커서 표보다 빨리 쓰러지는 총이에요. 원래 데미지를 낮춰 두고 이 표로만 계산해요
    weapon_ceramicpistol = { head = 28, body = 17, cap = true },   -- 제작  4 / 6   ·  6 / 9
    weapon_appistol      = { head = 26, body = 15, cap = true },   -- 제작  4 / 7   ·  6 / 10 (자동 연사)
    weapon_revolver      = { head = 40, body = 24, cap = true },   -- 제작  3 / 5   ·  4 / 7  (느림)
    weapon_pistol50      = { head = 55, body = 32, cap = true },   -- 제작  2 / 4   ·  3 / 5
    weapon_pumpshotgun   = { head = 9,  body = 7 },    -- 350만    (알 하나) 가까이서 2방
    weapon_microsmg      = { head = 22, body = 13 },   -- 경찰 지급  5 / 8   ·  7 / 12 (한 손 · 운전하며 쏘기 · SMG 보다 조금 약함)
    weapon_smg           = { head = 26, body = 15 },   -- 450만    4 / 7   ·  6 / 10 (연사 아주 빠름)
    weapon_compactrifle  = { head = 40, body = 24 },   -- 600만    3 / 5   ·  4 / 7  (연사)
    weapon_carbinerifle  = { head = 51, body = 30 },   -- 850만    2 / 4   ·  3 / 5
}
--------------------------------------------------------------------------------
-- 주먹 · 둔기 (사람이 사람을 때릴 때만): 빠루 · 렌치 · 손전등 같은 도구로 때려도 주먹과 똑같이 아파요
--   Damage : 한 대 데미지 (체력 100 → 10이면 10대) · 머리 · 몸 같아요 · 주먹도 이 값이에요
--   Weapons: 주먹과 같게 할 도구 (목록에 없는 칼 · 도끼는 GTA 원래 데미지)
--------------------------------------------------------------------------------
Config.Melee = {
    Damage = 10,
    Weapons = { 'weapon_crowbar', 'weapon_wrench', 'weapon_hammer', 'weapon_bat', 'weapon_golfclub', 'weapon_nightstick',
        'weapon_flashlight', 'weapon_poolcue', 'weapon_knuckle', 'weapon_bottle', 'weapon_candycane' },
}
-- 위 목록에 없는 총은 종류별로 (경찰 총 · 다른 곳에서 얻은 총)
Config.Groups = {
    pistol  = { head = 34, body = 20 },
    smg     = { head = 26, body = 15 },
    rifle   = { head = 45, body = 27 },
    mg      = { head = 40, body = 25 },
    shotgun = { head = 9,  body = 7 },
    sniper  = { head = 110, body = 70 },
}

--------------------------------------------------------------------------------
-- 방탄복 (총기 상점에서 팔아요)
--   입으면 방탄 게이지 100 · 맞으면 데미지 1 당 방탄 2 가 먼저 깎여요 (= 체력 50 만큼 더 버텨요)
--   → 권총 머리 34 × 5발 = 170 ≥ 150 : 방탄복이 있으면 권총 헤드샷 5발
--------------------------------------------------------------------------------
Config.Vest = {
    Item = 'bulletvest',
    Armor = 100,          -- 입으면 방탄 게이지
    ArmorPerDamage = 2,   -- 데미지 1 을 막는 데 드는 방탄 게이지 (2 = 방탄 100 이 체력 50 만큼)
    Seconds = 5,          -- 입는 시간
}
