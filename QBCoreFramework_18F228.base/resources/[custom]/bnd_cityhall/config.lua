Config = {}

--------------------------------------------------------------------------------
-- 선누도 시청 (무료 버전)
--   바깥: 아카디우스 비즈니스 센터 1층 정문 (필박스 힐 · 알타 스트리트 쪽)
--   안쪽: GTA 온라인 고급 사무실 (아카디우스 비즈니스 센터) — 게임에 원래 있는 내부
-- 위치 맞추기 (관리자)
--   /chset entrance  시청 정문 (밖)
--   /chset inside    사무실 안 나가는 곳
--   /chanchor        사무실 넓은 곳 한가운데에 서서, 책상을 놓고 싶은 방향(앞)을 보고 치세요
--                    → 책상 · 의자 전부가 그 자리 기준으로 한 번에 옮겨져요
--------------------------------------------------------------------------------
Config.Points = {
    entrance = vector4(-116.8, -605.2, 36.28, 250.0),   -- 아카디우스 비즈니스 센터 정문 (예전: 로스산토스 시청 236.6, -411.2)
    inside   = vector4(-141.20, -620.91, 168.82, 270.0),
    anchor   = vector4(-133.5, -628.0, 168.82, 0.0),
}

-- 위치 저장 판 번호: 바꾸면 예전에 /chset entrance 로 저장한 정문 자리를 버리고 위 entrance 를 써요
Config.PointsVersion = 2

Config.Ipl = 'ex_dt1_02_office_02b'   -- 사무실 모양 (다른 스타일: ex_dt1_02_office_01a ~ 03c)

Config.Blip = { sprite = 419, colour = 0, scale = 0.85, name = '선누도 시청' }

-- 책상 · 의자 (anchor 기준: x 오른쪽 + / 왼쪽 -, y 앞 + / 뒤 -, h 바라보는 방향 (0 = 앞))
-- seat = true 인 의자에서 E 를 누르면 앉아요. label 은 앉을 때 보이는 이름
Config.Furniture = {
    -- 시장 자리 (맨 앞)
    { m = 'prop_office_desk_01', x = 0.0, y = 6.0, h = 180.0 },
    { m = 'prop_off_chair_04', x = 0.0, y = 6.9, h = 180.0, seat = true, label = '시장석' },
    -- 공무원 자리 (양옆 두 줄)
    { m = 'prop_office_desk_01', x = -3.2, y = 2.0, h = 90.0 },
    { m = 'prop_off_chair_04', x = -4.1, y = 2.0, h = 90.0, seat = true, label = '공무원석 1' },
    { m = 'prop_office_desk_01', x = -3.2, y = -1.5, h = 90.0 },
    { m = 'prop_off_chair_04', x = -4.1, y = -1.5, h = 90.0, seat = true, label = '공무원석 2' },
    { m = 'prop_office_desk_01', x = 3.2, y = 2.0, h = -90.0 },
    { m = 'prop_off_chair_04', x = 4.1, y = 2.0, h = -90.0, seat = true, label = '공무원석 3' },
    { m = 'prop_office_desk_01', x = 3.2, y = -1.5, h = -90.0 },
    { m = 'prop_off_chair_04', x = 4.1, y = -1.5, h = -90.0, seat = true, label = '공무원석 4' },
    -- 민원인 의자 (공무원 책상 맞은편 + 시장 책상 앞)
    { m = 'prop_off_chair_01', x = -2.2, y = 2.0, h = -90.0, seat = true, label = '민원인 의자' },
    { m = 'prop_off_chair_01', x = -2.2, y = -1.5, h = -90.0, seat = true, label = '민원인 의자' },
    { m = 'prop_off_chair_01', x = 2.2, y = 2.0, h = 90.0, seat = true, label = '민원인 의자' },
    { m = 'prop_off_chair_01', x = 2.2, y = -1.5, h = 90.0, seat = true, label = '민원인 의자' },
    { m = 'prop_off_chair_01', x = -0.7, y = 4.8, h = 0.0, seat = true, label = '민원인 의자' },
    { m = 'prop_off_chair_01', x = 0.7, y = 4.8, h = 0.0, seat = true, label = '민원인 의자' },
}

-- 앉는 높이 (의자에 안 맞으면 조금씩 바꾸세요)
Config.SeatZ = 0.5
Config.SeatTurn = 180.0 -- 앉았을 때 반대 방향을 보면 0.0 으로 바꾸세요 (bnd_sit 이 켜져 있으면 bnd_sit 이 앉기를 맡아요)

function Config.ToWorld(a, off)
    local h = math.rad(a.w or 0.0)
    local fx, fy = -math.sin(h), math.cos(h)
    local rx, ry = math.cos(h), math.sin(h)
    return { x = a.x + rx * off.x + fx * off.y, y = a.y + ry * off.x + fy * off.y, z = a.z, w = (a.w or 0.0) + (off.h or 0.0) }
end
