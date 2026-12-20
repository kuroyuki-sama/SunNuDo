Config = {}

Config.EmsJob = 'ambulance'        -- EMS 직업 이름 (근무 중일 때만 호출을 받고 살릴 수 있어요)
Config.PandoraGang = 'pandora'     -- 판도라 연구소 갱 이름 (갱원은 언제든 살릴 수 있어요)

Config.GiveUpAfter = 5 * 60        -- 기절하고 이만큼 지나면 "소생 포기" 버튼 (병원에서 깨어나지만 디버프)
Config.RespawnAfter = 15 * 60      -- 기절하고 이만큼 지나면 병원에서 그냥 깨어날 수 있어요
-- EMS 자가 회복: EMS 로 출근 중이면 기절하고 이만큼 지나서 스스로 일어날 수 있어요 (병원비 · 디버프 없음)
Config.EmsSelfRevive = { Enabled = true, After = 2 * 60 }
Config.CallCooldown = 60           -- 호출 버튼 다시 누를 수 있을 때까지 (초)
Config.CallBlipTime = 10 * 60      -- EMS 지도에 기절자 위치가 떠 있는 시간 (초)

Config.HospitalFee = 200000        -- 병원에서 깨어날 때 내는 돈 (통장 → 현금 순서, 없으면 무료)
Config.ReviveReward = 300000       -- 살리면 살아난 사람 계좌에서 이만큼 빠져 살린 EMS · 판도라 계좌로 (살아난 사람 -30만 · 살린 사람 +30만)
Config.ReviveSeconds = 10          -- 살리는 데 걸리는 시간
Config.ReviveHealth = 0.5          -- 살아나면 체력 (0~1)

-- 소생 포기 디버프 (병원에서 깨어난 뒤)
Config.Debuff = { Minutes = 10, NoSprint = true, MaxHealth = 0.5 }

-- 병원 (가장 가까운 곳에서 깨어나요)
Config.Hospitals = {
    { name = '필박스 병원', c = vector4(298.6, -584.4, 43.26, 70.0) },
    { name = '샌디 쇼어 병원', c = vector4(1839.5, 3672.9, 34.28, 210.0) },
    { name = '팔레토 병원', c = vector4(-247.8, 6331.2, 32.43, 225.0) },
}

-- 지도 표시 (오른쪽 장소 목록에도 나와요)
Config.Blips = {
    { name = '필박스 병원',      c = vector3(298.6, -584.4, 43.26),  sprite = 61, colour = 1 },
    { name = '샌디 해안 병원',   c = vector3(1839.5, 3672.9, 34.28), sprite = 61, colour = 1 },
    { name = '팔레토 병원',      c = vector3(-247.8, 6331.2, 32.43), sprite = 61, colour = 1 },
    { name = '미션로우 경찰서',  c = vector3(441.0, -982.0, 30.7),   sprite = 60, colour = 29 },
    { name = '샌디 해안 경찰서', c = vector3(1853.0, 3686.7, 34.27), sprite = 60, colour = 29 },
    { name = '팔레토 경찰서',    c = vector3(-448.4, 6012.6, 31.72), sprite = 60, colour = 29 },
}

-- 체력 자동 회복 (GTA 기본은 1.0 = 꽤 빨라요)
--   0.0 = 저절로 안 차요 · 0.3 = 기본의 30% 속도
--   Limit = 저절로 차는 최대 체력 (0.5 = 체력 절반까지만, 나머지는 붕대 · 음식 · EMS 로)
Config.HealthRegen = { Rate = 0.3, Limit = 0.5 }
