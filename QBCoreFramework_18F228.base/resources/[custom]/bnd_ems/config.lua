Config = {}

Config.Job = 'ambulance'            -- EMS 직업 이름

-- 병원 사이 이동 (병원 안 EMS 데스크에서)
Config.TeleportNeedDuty = false     -- true 면 출근한 EMS 만 이동할 수 있어요
Config.TeleportCooldown = 10        -- 한 번 이동하고 다시 이동할 수 있을 때까지 (초)

-- 개인 구급차 (병원 주차장에서 꺼내요)
Config.VehicleModel = 'ambulance'   -- 구급차 차량 모델
Config.VehicleNeedDuty = true       -- 출근해야 꺼낼 수 있고, 퇴근하면 구급차가 사라져요
Config.PlatePrefix = 'EMS'          -- 번호판 앞글자 (뒤에 숫자 5자리가 붙어요)
Config.OwnerOnlyDrive = true        -- 운전석은 주인만 (다른 사람은 뒷자리 · 조수석만 탈 수 있어요)
Config.MarkerColor = { 230, 60, 60 }  -- 데스크 · 주차장 바닥 표시 색 (빨강)
Config.ShowGarageBlip = true        -- EMS 에게만 지도에 구급차 주차장 표시

-- 병원 (게임 안에서 /emspoint 로 내 자리를 바로 저장할 수 있어요)
--   desk   = 병원 안 EMS 데스크 (출근 · 퇴근 · 다른 병원으로 이동, 이동하면 여기 도착)
--   garage = 구급차 꺼내는 곳
--   spawn  = 구급차가 나오는 자리 (방향 포함)
Config.Hospitals = {
    {
        name = '필박스 병원',
        desk = vector4(300.6, -585.6, 43.26, 70.0),
        garage = vector3(297.6, -571.4, 43.2),
        spawn = vector4(294.58, -574.76, 43.18, 35.8),
    },
    {
        name = '샌디 해안 병원',
        desk = vector4(1837.6, 3675.9, 34.28, 210.0),
        garage = vector3(1827.4, 3691.6, 34.22),
        spawn = vector4(1823.1, 3694.6, 34.22, 210.0),
    },
    {
        name = '팔레토 병원',
        desk = vector4(-250.4, 6328.9, 32.43, 225.0),
        garage = vector3(-237.6, 6333.0, 32.4),
        spawn = vector4(-234.28, 6329.16, 32.15, 222.5),
    },
}
