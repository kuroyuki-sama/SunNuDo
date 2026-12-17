Config = {}

-- 촬영 모드는 관리자만 (/촬영 또는 /cinema 로 켜고 끄기)
Config.Commands = { '촬영', 'cinema' }
Config.Permission = 'admin'     -- qb-core 권한 (admin 이면 god 도 돼요)

Config.Speed = 6.0              -- 카메라 기본 이동 속도 (m/초) · 휠로 바꿔요
Config.FastMul = 4.0            -- Shift 누르면 이만큼 빠르게
Config.Sensitivity = 6.0        -- 마우스 감도
Config.Fov = 50.0               -- 시작 화각 (작을수록 줌인)
Config.FovMin, Config.FovMax = 8.0, 110.0
Config.SegmentSeconds = 4.0     -- 키프레임 사이를 지나가는 시간 (초) · - / = 로 바꿔요
Config.Letterbox = 0.11         -- 레터박스 띠 두께 (화면 높이 비율)

-- 필터 순서 (U 키) · GTA 타임사이클 이름
Config.Filters = {
    { name = '', label = '없음' },
    { name = 'cinema', label = '시네마' },
    { name = 'NG_filmic01', label = '필름 1' },
    { name = 'NG_filmic04', label = '필름 2' },
    { name = 'NG_filmnoir_BW01', label = '흑백 누아르' },
    { name = 'CAMERA_BW', label = '흑백' },
}
-- 슬로모션 단계 (6 키) · 내 화면에만 적용돼요
Config.SlowMo = { 1.0, 0.5, 0.25, 0.1 }
