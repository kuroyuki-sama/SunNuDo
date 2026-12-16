Config = {}

-- 총기 상점 (점원 NPC 가 서는 자리 · 바라보는 방향). GTA 기본 암무네이션 매장 안이에요
--   자리는 게임 안에서 /gunshoppoint south 또는 /gunshoppoint north 로 다시 저장할 수 있어요 (관리자)
Config.Shops = {
    south = { name = '총기 상점 (남부)', pos = vector4(23.00, -1105.67, 29.80, 162.91) },   -- 애덤스 애플 대로 (차량 판매소 맞은편)
    north = { name = '총기 상점 (북부)', pos = vector4(1692.67, 3761.38, 34.71, 227.65) },   -- 샌디 쇼어
}

-- 파는 것 (위에서부터 화면에 나오는 순서). item = qb-core 아이템 이름 · price = 1개 값 (원)
--   kind: pistol 권총 · shotgun 산탄총 · smg 기관단총 · rifle 소총 · gear 방탄복 · ammo 탄약 (총 밸런스는 bnd_combat/config.lua) (탄약은 한 번에 여러 개 살 수 있어요)
Config.Items = {
    { item = 'weapon_pistol',        label = '권총',            kind = 'pistol',  price = 1500000, desc = '가볍고 다루기 쉬운 기본 권총' },
    { item = 'weapon_combatpistol',  label = '컴뱃 권총',       kind = 'pistol',  price = 2200000, desc = '반동이 적고 연사가 빠른 권총' },
    { item = 'weapon_pumpshotgun',   label = '펌프 산탄총',     kind = 'shotgun', price = 3500000, desc = '가까운 거리에서 강력한 산탄총' },
    { item = 'weapon_smg',           label = '기관단총 (SMG)',  kind = 'smg',     price = 4500000, desc = '가볍고 빠르게 연사하는 기관단총' },
    { item = 'weapon_compactrifle',  label = '소형 소총',       kind = 'rifle',   price = 6000000, desc = '짧고 가벼운 자동 소총' },
    { item = 'weapon_carbinerifle',  label = '카빈 소총',       kind = 'rifle',   price = 8500000, desc = '정확하고 안정적인 자동 소총' },
    { item = 'bulletvest',           label = '방탄복',          kind = 'gear',    price = 800000,  desc = '입으면 방탄 게이지 가득 · 권총 헤드샷 5발까지 버텨요' },
    { item = 'pistol_ammo',          label = '권총 탄약',       kind = 'ammo',    price = 20000,   desc = '권총용 · 1상자 30발' },
    { item = 'shotgun_ammo',         label = '산탄총 탄약',     kind = 'ammo',    price = 30000,   desc = '산탄총용 · 1상자 10발' },
    { item = 'smg_ammo',             label = '기관단총 탄약',   kind = 'ammo',    price = 35000,   desc = '기관단총(SMG)용 · 1상자 30발' },
    { item = 'rifle_ammo',           label = '소총 탄약',       kind = 'ammo',    price = 50000,   desc = '소총용 · 1상자 30발' },
}
Config.KindNames = { pistol = '권총', shotgun = '산탄총', smg = '기관단총', rifle = '소총', gear = '방탄복', ammo = '탄약' }
Config.MaxAmmoPerBuy = 10           -- 탄약 한 번에 최대 몇 상자

-- 총기 면허가 있어야 살 수 있게 (QBCore metadata.licences.weapon) · 탄약은 면허 없이도 사요
Config.RequireLicense = false

Config.MoneyType = 'bank'           -- 은행에서 결제 (모자라면 현금도 봐요)
Config.WeaponImageUrl = 'https://docs-backend.fivem.net/weapons/%s.png'   -- 총 사진: FiveM 공식 무기 렌더 (WEAPON_PISTOL 처럼 대문자 이름)
Config.ImageUrl = 'nui://qb-inventory/html/images/%s.png'   -- 탄약 사진 · 총 사진이 안 열릴 때 대신 (가방 그림)
Config.PedModel = 's_m_y_ammucity_01'
Config.Blip = { sprite = 110, color = 1, scale = 0.75 }
Config.TalkDistance = 2.6
