Config = {}

Config.Job = 'traffic'              -- 교통정비공사 직업 이름

-- 기지 사이 이동 (기지 안 데스크에서)
Config.TeleportNeedDuty = false     -- true 면 출근한 직원만 이동할 수 있어요
Config.TeleportCooldown = 10        -- 한 번 이동하고 다시 이동할 수 있을 때까지 (초)

-- 개인 작업차 (기지 주차장에서 꺼내요, 한 사람에 한 대)
Config.VehicleNeedDuty = true       -- 출근해야 꺼낼 수 있고, 퇴근하면 작업차가 사라져요
Config.PlatePrefix = 'TRF'          -- 번호판 앞글자 (뒤에 숫자 5자리가 붙어요)
Config.OwnerOnlyDrive = false       -- false = 안 잠긴 차는 누구나 운전석에 타요 (L 로 잠그면 못 타요 · 열쇠가 없으면 H 로 배선을 이어야 시동) · true = 주인만
Config.ShowGarageBlip = true        -- 직원에게만 지도에 작업차 주차장 표시
Config.MarkerColor = { 245, 200, 60 }  -- 데스크 · 주차장 바닥 표시 색 (노랑)

-- 출근하면 주는 장비 (지금은 없음 · 예: { name = 'radio', amount = 1 })
Config.DutyItems = {
    { name = 'repair_scanner', amount = 1 },   -- 견적 스캐너 (bnd_mechanic · 가방에서 사용 → 가까운 차 견적)
}
Config.TakeBackItems = true
Config.WeaponAmmo = {}
Config.ResupplyCooldown = 60
Config.RadioChannel = 0             -- 출근하면 자동으로 들어갈 무전 채널 (0 = 안 들어감)

-- 기지 (게임 안에서 /trafficpoint 로 내 자리를 바로 저장할 수 있어요)
--   desk = 건물 안 데스크 (출근 · 퇴근 · 다른 기지로 이동) · garage = 작업차 꺼내는 곳 · spawn = 작업차가 나오는 자리
--   vehicles = 그 기지 주차장에서 고를 수 있는 차 (비우면 주차장이 없어요)
--   ※ 작업차(택시 · 픽업트럭)는 여기 주차장에서 꺼내고 반납해요 (경찰 · EMS 와 같은 방식)
--     택시 미터기는 bnd_taxi, 출동 수리는 bnd_mechanic 이 맡아요
Config.Stations = {
    {
        name = '다운타운 택시 회사',
        blip = { sprite = 198, colour = 5, label = '다운타운 택시 (교통정비공사)' },
        desk = vector4(-355.06, -128.21, 39.43, 46.36),
        garage = vector3(-358.08, -122.25, 38.70),
        spawn = vector4(-357.14, -116.14, 38.70, 74.75),
        vehicles = {
            { model = 'taxi', label = '택시' },
        },
    },
    {
        name = 'Hayes 정비소',
        blip = { sprite = 68, colour = 5, label = '정비소 · 출동 수리 (교통정비공사)' },
        desk = vector4(-369.09, -102.87, 39.54, 60.31),
        garage = vector3(-363.11, -108.89, 38.70),
        spawn = vector4(-374.71, -105.96, 38.68, 155.64),
        vehicles = {
            { model = 'utillitruck3', label = '정비 픽업트럭' },
            { model = 'bison',        label = '픽업트럭' },
        },
    },
}
