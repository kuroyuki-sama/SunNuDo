Config = {}

-- 가게 (GTA 기본 옷가게 · 미용실 안쪽 자리) · 가격은 bnd_creator/config.lua 의 Config.Prices
--   kind = 'clothing' 옷가게 (옷 · 액세서리) / 'barber' 미용실 (헤어 · 메이크업)
Config.Stores = {
    { kind = 'clothing', name = '그레이프시드 옷가게',   c = vector3(1693.32, 4823.48, 41.06) },
    { kind = 'clothing', name = '포르토라 옷가게',       c = vector3(-712.22, -155.35, 37.42) },
    { kind = 'clothing', name = '베스푸치 옷가게',       c = vector3(-1192.94, -772.69, 17.33) },
    { kind = 'clothing', name = '미션로우 옷가게',       c = vector3(425.24, -806.01, 28.49) },
    { kind = 'clothing', name = '버튼 옷가게',           c = vector3(-162.66, -303.40, 38.73) },
    { kind = 'clothing', name = '스트로베리 옷가게',     c = vector3(75.95, -1392.89, 28.38) },
    { kind = 'clothing', name = '리틀서울 옷가게',       c = vector3(-822.19, -1074.13, 10.33) },
    { kind = 'clothing', name = '록포드 힐즈 옷가게',    c = vector3(-1450.71, -236.83, 48.81) },
    { kind = 'clothing', name = '팔레토 옷가게',         c = vector3(4.25, 6512.81, 30.88) },
    { kind = 'clothing', name = '하모니 옷가게',         c = vector3(615.18, 2762.93, 41.09) },
    { kind = 'clothing', name = '그랜드 세노라 옷가게',  c = vector3(1196.79, 2709.56, 37.22) },
    { kind = 'clothing', name = '초마시 옷가게',         c = vector3(-3171.45, 1043.86, 19.86) },
    { kind = 'clothing', name = '라고 잔쿠도 옷가게',    c = vector3(-1100.96, 2710.21, 18.11) },
    { kind = 'clothing', name = '베스푸치 해변 옷가게',  c = vector3(-1207.65, -1456.88, 4.38) },
    { kind = 'clothing', name = '바인우드 옷가게',       c = vector3(121.76, -224.60, 53.56) },
    { kind = 'barber',   name = '록포드 미용실',         c = vector3(-814.30, -183.80, 36.60) },
    { kind = 'barber',   name = '데이비스 미용실',       c = vector3(136.80, -1708.40, 28.30) },
    { kind = 'barber',   name = '베스푸치 미용실',       c = vector3(-1282.60, -1116.80, 6.00) },
    { kind = 'barber',   name = '샌디 해안 미용실',      c = vector3(1931.50, 3729.70, 31.80) },
    { kind = 'barber',   name = '미러 파크 미용실',      c = vector3(1212.80, -472.90, 65.20) },
    { kind = 'barber',   name = '호크 미용실',           c = vector3(-32.90, -152.30, 56.10) },
    { kind = 'barber',   name = '팔레토 미용실',         c = vector3(-278.10, 6228.50, 30.70) },
}

Config.Range = 2.5              -- 점원과 이 거리(m) 안에서 E
-- 점원 NPC (편의점처럼 말 걸면 메뉴가 떠요). 각 가게에 clerk = vector4(x, y, z, 방향) 을 넣으면 그 자리에 서요
--   (안 넣으면 위 c 자리에 서서 다가오는 손님 쪽으로 몸을 돌려요)
Config.ClerkModel = { clothing = 's_f_y_shop_mid', barber = 's_f_m_fembarber' }
Config.ClerkSpawnDistance = 60.0   -- 이 거리 안에 들어오면 점원이 나타나요
Config.ShowBlips = true
Config.Blip = { clothing = { sprite = 73, colour = 47, label = '옷가게' }, barber = { sprite = 71, colour = 0, label = '미용실' } }
Config.UniformJobs = { police = true, ambulance = true }   -- 근무복을 입는 직업은 퇴근한 다음 쓸 수 있어요
