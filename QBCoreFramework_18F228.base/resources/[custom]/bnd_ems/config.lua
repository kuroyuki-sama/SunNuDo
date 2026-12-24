Config = {}

Config.Job = 'ambulance'            -- EMS 직업 이름

-- 병원 사이 이동 (병원 안 EMS 데스크에서)
Config.TeleportNeedDuty = false     -- true 면 출근한 EMS 만 이동할 수 있어요
Config.TeleportCooldown = 10        -- 한 번 이동하고 다시 이동할 수 있을 때까지 (초)

-- 개인 구급차 (병원 주차장에서 꺼내요)
Config.VehicleModel = 'ambulance'   -- 구급차 차량 모델
Config.VehicleNeedDuty = true       -- 출근해야 꺼낼 수 있고, 퇴근하면 구급차가 사라져요
Config.PlatePrefix = 'EMS'          -- 번호판 앞글자 (뒤에 숫자 5자리가 붙어요)
Config.OwnerOnlyDrive = false       -- false = 안 잠긴 차는 누구나 운전석에 타요 (L 로 잠그면 못 타요 · 열쇠가 없으면 H 로 배선을 이어야 시동) · true = 주인만
Config.MarkerColor = { 230, 60, 60 }  -- 데스크 · 주차장 바닥 표시 색 (빨강)
Config.ShowGarageBlip = true

-- 출근하면 주는 장비 (퇴근하면 다시 걷어가요 · 이미 있으면 더 안 줘요 · 병원 데스크에서 다시 보급)
Config.DutyItems = {
    { name = 'radio',                   amount = 1 },    -- 무전기
    { name = 'bandage',                 amount = 10 },   -- 붕대 (내 상처)
    { name = 'firstaid',                amount = 15 },   -- 환자 치료 키트 (다친 사람 치료)
    { name = 'weapon_combatpistol',     amount = 1 },    -- 컴뱃 권총 (경찰과 같은 장비)
    { name = 'pistol_ammo',             amount = 2 },    -- 권총 탄약 (2상자)
    { name = 'weapon_flashlight',       amount = 1 },    -- 손전등 (밤 · 어두운 곳 구조)
    { name = 'weapon_fireextinguisher', amount = 1 },    -- 소화기 (차량 화재)
}
Config.TakeBackItems = true         -- 퇴근하거나 EMS 가 아니게 되면 장비를 걷어가요
Config.WeaponAmmo = { weapon_combatpistol = 72 }
Config.ResupplyCooldown = 60        -- 병원 데스크에서 다시 보급받을 수 있을 때까지 (초)
Config.RadioChannel = 2             -- 출근하면 자동으로 들어가는 EMS 무전 채널 (0 = 자동으로 안 들어감)

-- 환자 치료 키트 (firstaid 아이템 · 출근한 EMS 만 사용)
--   가까이 있는 다친 사람에게 쓰면 체력을 채워 줘요. 주변에 다친 사람이 없으면 나에게 써요
--   기절한 사람은 치료 키트가 아니라 기절 화면의 '살리기' 로 살려요
Config.Treat = {
    Item = 'firstaid',
    Range = 3.0,        -- 이 거리(m) 안의 사람을 치료해요
    Seconds = 6,        -- 치료하는 데 걸리는 시간 (초)
    Heal = 100,         -- 채워 주는 체력 (%) · 100 = 가득
    Fee = 30000,        -- 치료비 (환자가 냄 · 현금 → 통장 순, 돈이 없으면 무료)
    EmsShare = 1.0,     -- 치료비 중 EMS 가 받는 비율
}        -- EMS 에게만 지도에 구급차 주차장 표시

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
        desk = vector4(250.9, -1368.6, 24.54, 230.0),       -- 병원 안 (bnd_portal 6 → 검시소 실내) ⚠️ 추정값 · /emspoint 2 desk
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
