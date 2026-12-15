Config = {}

Config.Radius = 1.5        -- 이만큼 가까이 가면 [E] 안내가 떠요 (m)
Config.Marker = true       -- 바닥에 동그라미 표시
Config.Cooldown = 2        -- 이동한 뒤 다시 쓸 수 있을 때까지 (초)

-- 포탈 목록: a 에서 [E] → b 의 arrive 로, b 에서 [E] → a 의 arrive 로
--   at     : [E] 를 누르는 자리
--   arrive : 반대쪽에서 넘어왔을 때 서는 자리와 바라보는 방향
--   name   : 그 자리의 이름. 반대쪽에 선 사람에게 "[E] 이름으로" 로 보여요 ("[E] 펜트하우스로") — '들어가기' 같은 행동 말고 장소 이름
--   blip   : (선택) 지도 표시 { side = 'a'|'b', sprite = 번호, color = 번호, name = '이름' }
--   access : (선택) { from = 'a'|'b', resource = '모드', export = '함수', deny = '안내', passPlayer = true } — from 쪽에서 들어갈 때 그 모드가 허락해야 해요
--            passPlayer = true 면 그 함수에 플레이어 번호를 넘겨요 (언더그라운드 · 카지노 펜트하우스). 없으면 번호가 안 가서 그 모드가 누군지 몰라요
-- 관리자는 게임 안에서 /portalset 번호 a|b 로 지금 자리를 저장할 수 있어요.
Config.Portals = {
    {
        label = '카지노 펜트하우스',
        a = { name = '펜트하우스', at = vector3(981.02, 56.63, 116.16), arrive = vector4(980.83, 56.60, 116.16, 58.22) },
        b = { name = '카지노 앞',  at = vector3(922.51, 48.33, 81.11),  arrive = vector4(922.51, 48.33, 81.11, 145.43) },
        -- 카지노 앞(b)에서 들어갈 때만 확인: 카지노를 가진 갱단 조직원 (bnd_casino 가 정해요)
        access = { from = 'b', resource = 'bnd_casino', export = 'CanEnterPenthouse', passPlayer = true, deny = '카지노 주인 조직만 들어갈 수 있어요.' },
    },
    {
        -- 방송국: Weazel News 정문 ↔ 리틀 서울 고층 빌딩 사무실 (GTA 온라인 Agency 사무실 4, bob74_ipl 이 불러와요)
        -- ⚠️ 사무실 쪽(b) 자리는 추정값이에요. 안에서 /portalset 2 b 로 맞춰 주세요.
        label = '방송국 (Weazel News)',
        a = { name = '방송국 정문', at = vector3(-597.89, -929.95, 24.0), arrive = vector4(-598.25, -929.86, 24.0, 86.5) },
        b = { name = '방송국 사무실', at = vector3(-587.87, -716.85, 118.1), arrive = vector4(-587.87, -716.85, 118.1, 0.0) },
        blip = { side = 'a', sprite = 184, color = 1, name = '방송국 (Weazel News)' },
    },
    {
        -- 카지노 정문 ↔ 카지노 1층 (bob74_ipl 다이아몬드 카지노 실내). 정문 바로 옆 1번(펜트하우스) 자리와 3m 떨어뜨렸어요.
        -- ⚠️ 정문 쪽(a) 자리는 추정값이에요. /portalset 3 a , /portalset 3 b 로 맞춰 주세요.
        label = '다이아몬드 카지노',
        a = { name = '카지노 안', at = vector3(925.3, 45.6, 81.1), arrive = vector4(923.9, 44.6, 81.1, 57.6) },
        b = { name = '카지노 밖', at = vector3(1089.7, 205.9, -49.0), arrive = vector4(1088.2, 208.4, -49.0, 320.0) },
    },
    {
        -- 카지노 펜트하우스 안 'ROOF TERRACE' 문 ↔ 옥상 테라스 (게임 문은 열리지 않는 그림이라 포탈로 이어요)
        -- ⚠️ 두 자리 모두 추정값이에요. 문 앞에서 /portalset 4 a , 테라스에서 /portalset 4 b
        label = '카지노 펜트하우스 테라스',
        a = { name = '루프 테라스', at = vector3(974.5, 74.0, 116.16), arrive = vector4(974.5, 72.6, 116.16, 180.0) },
        b = { name = '펜트하우스 안', at = vector3(968.0, 66.0, 112.55), arrive = vector4(968.5, 67.0, 112.55, 330.0) },
        -- 테라스(b)에서 들어올 때도 카지노 주인 조직만 (헬기로 옥상에 내려서 들어오는 것 막기)
        access = { from = 'b', resource = 'bnd_casino', export = 'CanEnterPenthouse', passPlayer = true, deny = '카지노 주인 조직만 들어갈 수 있어요.' },
    },
    {
        -- 언더그라운드 (예전 범죄자 소굴 + 브로커): 라 메사 폐공장 옛 게이트 자리 ↔ 바이커 클럽하우스 실내 (bob74_ipl Clubhouse 1)
        -- 밖(a)에서 들어갈 때 bnd_hideout 이 확인 (3등급 시민 · 조직원 · 관리자). 지도 표시는 bnd_hideout 이 조직원에게만 해요
        -- ⚠️ 안쪽(b) 자리는 추정값이에요. 클럽하우스 문 앞에서 /portalset 5 b
        label = '언더그라운드',
        a = { name = '라 메사 밖', at = vector3(971.21, -1826.69, 31.18), arrive = vector4(971.10, -1828.30, 31.18, 176.0) },
        b = { name = '언더그라운드',  at = vector3(1107.00, -3155.80, -36.50), arrive = vector4(1107.04, -3157.40, -36.50, 180.0) },
        access = { from = 'a', resource = 'bnd_hideout', export = 'CanEnter', passPlayer = true, deny = '출입 거부: 3등급 시민이나 조직원만 들어갈 수 있어요.' },
    },
    {
        -- 샌디 해안 병원 (스틸트 하우스처럼 현관 [E] → 실내): 샌디 병원 정문 ↔ 검시소 실내 (바닐라 · bob74 Coroner_Int_on, 맵 파일 없음)
        -- 실내는 다운타운 데이비스 검시소 지하라 창밖은 로스산토스예요. 누구나 (환자도) 들어갈 수 있어요
        -- ⚠️ 정문(a) 자리는 추정값이에요. 샌디 병원 문 앞에서 /portalset 6 a · 실내 문 앞에서 /portalset 6 b
        label = '샌디 해안 병원',
        a = { name = '샌디 병원 앞', at = vector3(1839.4, 3672.6, 34.28), arrive = vector4(1838.2, 3670.9, 34.28, 210.0) },
        b = { name = '샌디 병원 안', at = vector3(254.38, -1372.43, 24.54), arrive = vector4(253.6, -1371.4, 24.54, 50.0) },
    },
}
