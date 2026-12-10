Config = {}

Config.Job = 'traffic'              -- 교통정비공사 직업 이름

-- 기지 사이 이동 (기지 안 데스크에서)
Config.TeleportNeedDuty = false     -- true 면 출근한 직원만 이동할 수 있어요
Config.TeleportCooldown = 10        -- 한 번 이동하고 다시 이동할 수 있을 때까지 (초)

-- 개인 작업차 (기지 주차장에서 꺼내요, 한 사람에 한 대)
Config.VehicleNeedDuty = true       -- 출근해야 꺼낼 수 있고, 퇴근하면 작업차가 사라져요
Config.PlatePrefix = 'TRF'          -- 번호판 앞글자 (뒤에 숫자 5자리가 붙어요)
Config.OwnerOnlyDrive = true        -- 운전석은 주인만 (손님 · 동료는 조수석 · 뒷자리)
Config.ShowGarageBlip = true        -- 직원에게만 지도에 작업차 주차장 표시
Config.MarkerColor = { 245, 200, 60 }  -- 데스크 · 주차장 바닥 표시 색 (노랑)

-- 출근하면 주는 장비 (지금은 없음 · 예: { name = 'radio', amount = 1 })
Config.DutyItems = {}
Config.TakeBackItems = true
Config.WeaponAmmo = {}
Config.ResupplyCooldown = 60
Config.RadioChannel = 0             -- 출근하면 자동으로 들어갈 무전 채널 (0 = 안 들어감)

-- 기지 (게임 안에서 /trafficpoint 로 내 자리를 바로 저장할 수 있어요)
--   desk = 건물 안 데스크 (출근 · 퇴근 · 다른 기지로 이동) · garage = 작업차 꺼내는 곳 · spawn = 작업차가 나오는 자리
<<<<<<< HEAD
--   vehicles = 그 기지 주차장에서 고를 수 있는 차
=======
--   vehicles = 그 기지 주차장에서 고를 수 있는 차 (비우면 주차장이 없어요)
--   ※ 택시는 bnd_taxi (택시 차고 · 미터기), 렉카 · 수리는 bnd_mechanic 이 맡아요. 여기서는 기지 데스크(출근 · 이동)만 해요
>>>>>>> origin/main
Config.Stations = {
    {
        name = '다운타운 택시 회사',
        blip = { sprite = 198, colour = 5, label = '다운타운 택시 (교통정비공사)' },
        desk = vector4(894.88, -179.22, 74.7, 240.0),
        garage = vector3(909.5, -177.35, 74.22),
        spawn = vector4(908.74, -183.22, 73.75, 57.16),
<<<<<<< HEAD
        vehicles = {
            { model = 'taxi',  label = '택시' },
            { model = 'bison', label = '작업 트럭 (봉고)' },
        },
=======
        vehicles = {},
>>>>>>> origin/main
    },
    {
        name = 'Hayes 정비소',
        blip = { sprite = 68, colour = 5, label = 'Hayes 정비소 · 렉카 (교통정비공사)' },
        desk = vector4(471.39, -1311.03, 29.21, 114.5),
        garage = vector3(485.6, -1327.4, 29.3),
        spawn = vector4(489.65, -1331.82, 29.33, 306.5),
<<<<<<< HEAD
        vehicles = {
            { model = 'towtruck', label = '렉카 (견인차)' },
            { model = 'flatbed',  label = '평판 렉카 (차를 싣는 견인차)' },
            { model = 'bison',    label = '작업 트럭 (봉고)' },
        },
=======
        vehicles = {},
>>>>>>> origin/main
    },
}
