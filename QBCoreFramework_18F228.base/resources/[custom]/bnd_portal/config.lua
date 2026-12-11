Config = {}

Config.Radius = 1.5        -- 이만큼 가까이 가면 [E] 안내가 떠요 (m)
Config.Marker = true       -- 바닥에 동그라미 표시
Config.Cooldown = 2        -- 이동한 뒤 다시 쓸 수 있을 때까지 (초)

-- 포탈 목록: a 에서 [E] → b 의 arrive 로, b 에서 [E] → a 의 arrive 로
--   at     : [E] 를 누르는 자리
--   arrive : 반대쪽에서 넘어왔을 때 서는 자리와 바라보는 방향
--   name   : 안내 문구에 나오는 이름 ("[E] 펜트하우스로")
--   blip   : (선택) 지도 표시 { side = 'a'|'b', sprite = 번호, color = 번호, name = '이름' }
-- 관리자는 게임 안에서 /portalset 번호 a|b 로 지금 자리를 저장할 수 있어요.
Config.Portals = {
    {
        label = '카지노 펜트하우스',
        a = { name = '펜트하우스', at = vector3(981.02, 56.63, 116.16), arrive = vector4(980.83, 56.60, 116.16, 58.22) },
        b = { name = '카지노 앞',  at = vector3(922.51, 48.33, 81.11),  arrive = vector4(922.51, 48.33, 81.11, 145.43) },
    },
    {
        -- 방송국: Weazel News 정문 ↔ 리틀 서울 고층 빌딩 사무실 (GTA 온라인 Agency 사무실 4, bob74_ipl 이 불러와요)
        -- ⚠️ 사무실 쪽(b) 자리는 추정값이에요. 안에서 /portalset 2 b 로 맞춰 주세요.
        label = '방송국 (Weazel News)',
        a = { name = '방송국 정문', at = vector3(-597.89, -929.95, 24.0), arrive = vector4(-598.25, -929.86, 24.0, 86.5) },
        b = { name = '방송국 사무실', at = vector3(-587.87, -716.85, 118.1), arrive = vector4(-587.87, -716.85, 118.1, 0.0) },
        blip = { side = 'a', sprite = 184, color = 1, name = '방송국 (Weazel News)' },
    },
}
