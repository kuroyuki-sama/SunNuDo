Config = {}

--------------------------------------------------------------------------------
-- 선누도 구역 (보내 주신 지도 기준)
-- points = 구역 테두리 꼭짓점 (GTA 좌표 x, y). 지도를 보고 대략 그린 것이라
-- 실제 게임에서 /zonewhere 로 좌표를 확인해 가며 조금씩 맞춰 주세요.
-- 겹치는 곳은 위에 적힌 구역이 먼저예요.
-- color = GTA 지도 색 번호 (https://docs.fivem.net/docs/game-references/blips/#blip-colors)
--------------------------------------------------------------------------------
Config.Zones = {
    { id = 'mirror',    name = '미러파크',     en = 'MIRROR PARK',   color = 27, hex = '#8e44ad',
      points = { { 855, -224 }, { 1275, -242 }, { 1458, -499 }, { 1422, -847 }, { 983, -847 }, { 801, -682 }, { 691, -462 } } },
    { id = 'rich',      name = '부촌',         en = 'RICHMAN',       color = 52, hex = '#4f5b2e',
      points = { { -2012, 930 }, { 399, 930 }, { 399, 619 }, { -314, 509 }, { -515, 435 }, { -697, 307 }, { -2012, 307 } } },
    { id = 'rockford',  name = '락포드',       en = 'ROCKFORD',      color = 8,  hex = '#e0607e',
      points = { { -2012, 307 }, { -697, 307 }, { -515, 435 }, { -314, 509 }, { -314, -480 }, { -1026, -491 }, { -1355, -653 }, { -2012, -653 } } },
    { id = 'vinewood',  name = '바인우드',     en = 'VINEWOOD',      color = 46, hex = '#f0b429',
      points = { { -314, 509 }, { 399, 619 }, { 910, 564 }, { 910, 14 }, { 764, -242 }, { 691, -462 }, { -314, -480 } } },
    { id = 'mission',   name = '미션로우',     en = 'MISSION ROW',   color = 3,  hex = '#3aa0e0',
      points = { { -405, -462 }, { 691, -462 }, { 654, -1176 }, { -405, -1176 } } },
    { id = 'seoul',     name = '리틀서울',     en = 'LITTLE SEOUL',  color = 1,  hex = '#c0392b',
      points = { { -1355, -653 }, { -1026, -491 }, { -405, -480 }, { -405, -1176 }, { -515, -1341 }, { -770, -1488 }, { -1026, -1671 }, { -1227, -1341 }, { -1318, -828 } } },
    { id = 'beach',     name = '베스푸치 해변', en = 'VESPUCCI BEACH', color = 2, hex = '#3c9a5f',
      points = { { -2012, -653 }, { -1355, -653 }, { -1318, -828 }, { -1227, -1341 }, { -1026, -1671 }, { -1172, -1818 }, { -1501, -1836 }, { -2012, -1305 } } },
    { id = 'davis',     name = '데이비스',     en = 'DAVIS',         color = 17, hex = '#e67e22',
      points = { { -405, -1176 }, { 654, -1176 }, { 654, -2129 }, { -515, -2129 }, { -770, -2404 }, { -1026, -1927 }, { -1026, -1671 }, { -770, -1488 }, { -515, -1341 } } },
    { id = 'factory',   name = '공장지대',     en = 'INDUSTRIAL',    color = 38, hex = '#2c5aa0',
      points = { { 691, -462 }, { 801, -682 }, { 983, -847 }, { 1422, -847 }, { 1531, -1121 }, { 1531, -2001 }, { 1312, -2733 }, { 691, -2440 }, { 654, -2129 }, { 654, -1176 } } },
    { id = 'airport',   name = '공항',         en = 'AIRPORT',       color = 58, hex = '#5b4a8a',
      points = { { -2122, -2001 }, { -1172, -1818 }, { -1026, -1927 }, { -770, -2404 }, { -734, -2440 }, { -807, -3686 }, { -2232, -3686 } } },
    { id = 'port',      name = '항구',         en = 'PORT',          color = 25, hex = '#2e8b3c',
      points = { { -515, -2129 }, { 654, -2129 }, { 691, -2440 }, { 1312, -2733 }, { 1312, -3503 }, { -515, -3503 }, { -734, -2440 }, { -770, -2404 } } },
    { id = 'paleto',    name = '팔레토 베이',  en = 'PALETO BAY',    color = 5,  hex = '#3fb8a9',
      points = { { -760, 5960 }, { -560, 5900 }, { -300, 5950 }, { 94, 6274 }, { 299, 6537 }, { 211, 6714 }, { -22, 6714 }, { -359, 6537 }, { -700, 6200 } } },
    { id = 'grape',     name = '그레이프시드', en = 'GRAPESEED',     color = 25, hex = '#9ccc65',
      points = { { 1568, 4896 }, { 1635, 4574 }, { 2175, 4558 }, { 2799, 4574 }, { 2833, 4896 }, { 2731, 5150 }, { 2360, 5251 }, { 1922, 5200 }, { 1618, 5015 } } },
    { id = 'sandy',     name = '샌디 해안',    en = 'SANDY SHORES',  color = 46, hex = '#e8b84a',
      points = { { 1128, 3649 }, { 1215, 3502 }, { 1712, 3466 }, { 2150, 3532 }, { 2238, 3781 }, { 2150, 3913 }, { 1858, 3986 }, { 1493, 3950 }, { 1215, 3752 } } },
}

-- 위 구역 밖
Config.North = { name = '북부', en = 'BLAINE COUNTY', fromY = 950 } -- y 가 이 값보다 크면 북부
Config.Outskirts = { name = '선누도 외곽', en = 'OUTSKIRTS' }

-- 화면 위쪽 현재 위치 표시
Config.ShowHud = true
Config.ShowStreet = true    -- 구역 이름 아래에 도로 이름
Config.ShowCompass = true   -- 방위 (SW 240°)
Config.EnterBanner = true   -- 다른 구역에 들어가면 이름이 크게 떴다 사라짐

-- 서버 공지 (관리자: /공지 내용) · 화면 위 가운데에 알림음과 함께 떠요
Config.Notice = {
    Commands = { '공지', 'notice' },
    Seconds = 10,           -- 화면에 떠 있는 시간 (초)
    Chat = true,            -- 채팅창에도 [공지] 로 남겨요
    Sound = { 'Event_Message_Purple', 'GTAO_FM_Events_Soundset' },   -- 알림음 (GTA 효과음 이름 · 세트)
}

-- 지도에 구역 색칠
Config.MapOverlay = false   -- bnd_map(선누도 지도)을 쓰면 꺼 두세요. 지도 그림에 이미 색이 있어요
Config.OverlayAlpha = 55        -- 진하기 (0~255)
Config.OverlayCell = 30.0       -- 색칠 줄 높이(m). 작을수록 테두리가 매끈해요 (너무 작으면 지도가 느려져요)
Config.OverlayOnMinimap = false -- 미니맵에도 색칠 (false 면 큰 지도에서만)
Config.Labels = false           -- 큰 지도에 구역 이름 점 표시 (bnd_map 을 쓰면 그림에 이름이 있어서 꺼 둬요)

--------------------------------------------------------------------------------
-- 좌표 → 구역 (서버 · 클라이언트 공용, 고치지 마세요)
--------------------------------------------------------------------------------
function Config.Inside(poly, x, y)
    local inside, j = false, #poly
    for i = 1, #poly do
        local xi, yi, xj, yj = poly[i][1], poly[i][2], poly[j][1], poly[j][2]
        if ((yi > y) ~= (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi) + xi) then inside = not inside end
        j = i
    end
    return inside
end

function Config.ZoneAt(x, y)
    for _, z in ipairs(Config.Zones) do
        if Config.Inside(z.points, x, y) then return z end
    end
    if y > Config.North.fromY then return { id = 'north', name = Config.North.name, en = Config.North.en, hex = '#2e7d32' } end
    return { id = 'outskirts', name = Config.Outskirts.name, en = Config.Outskirts.en, hex = '#666666' }
end
