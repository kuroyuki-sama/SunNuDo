Config = {}

Config.Job = 'police'               -- 경찰 직업 이름

-- 경찰서 사이 이동 (경찰서 안 경찰 데스크에서)
Config.TeleportNeedDuty = false     -- true 면 출근한 경찰만 이동할 수 있어요
Config.TeleportCooldown = 10        -- 한 번 이동하고 다시 이동할 수 있을 때까지 (초)

-- 개인 경찰차 (경찰서 주차장에서 꺼내요, 한 사람에 한 대)
Config.VehicleNeedDuty = true       -- 출근해야 꺼낼 수 있고, 퇴근하면 경찰차가 사라져요
Config.PlatePrefix = 'POL'          -- 번호판 앞글자 (뒤에 숫자 5자리가 붙어요)
Config.OwnerOnlyDrive = false       -- false = 안 잠긴 차는 누구나 운전석에 타요 (L 로 잠그면 못 타요 · 열쇠가 없으면 H 로 배선을 이어야 시동) · true = 주인만
Config.MarkerColor = { 50, 120, 240 }  -- 데스크 · 주차장 바닥 표시 색 (파랑)
Config.ShowGarageBlip = true        -- 경찰에게만 지도에 경찰차 주차장 표시

-- 출근하면 주는 장비 (퇴근하면 다시 걷어가요 · 이미 있으면 더 안 줘요)
Config.DutyItems = {
    { name = 'weapon_combatpistol', amount = 1 },   -- 컴뱃 권총
    { name = 'pistol_ammo',    amount = 2 },   -- 권총 탄약 (2상자)
    { name = 'weapon_microsmg', amount = 1 },  -- 마이크로 SMG (한 손 총이라 운전하면서도 쏠 수 있어요)
    { name = 'smg_ammo',       amount = 2 },   -- 기관단총 탄약 (2상자)
    { name = 'weapon_stungun', amount = 1 },   -- 테이저건
    { name = 'handcuffs',      amount = 1 },   -- 수갑
    { name = 'radio',          amount = 1 },   -- 무전기
    { name = 'bandage',        amount = 5 },   -- 붕대
    { name = 'breathalyzer',   amount = 1 },   -- 음주측정기 (bnd_drunk)
    { name = 'bulletvest',     amount = 1 },   -- 방탄복 (bnd_combat · 가방에서 사용하면 입어요 · 다 쓰면 데스크 보급으로 다시)
}
-- 총에 넣어서 주는 탄 (지급 · 경찰서 보급 때 이만큼 채워요)
--   권총 탄창 1개 = 12발 → 72발 = 탄창 6개 (쏘다가 R 키로 바로 다음 탄창)
Config.WeaponAmmo = {
    weapon_combatpistol = 72,
    weapon_microsmg = 96,      -- 마이크로 SMG 탄창 1개 = 16발 → 탄창 6개
}
Config.ResupplyCooldown = 60       -- 경찰서 데스크에서 다시 보급받을 수 있을 때까지 (초)
Config.RadioChannel = 1           -- 출근하면 자동으로 들어가는 경찰 무전 채널 (0 = 자동으로 안 들어감)
Config.TakeBackItems = true         -- 퇴근하거나 경찰이 아니게 되면 장비를 걷어가요

-- 고를 수 있는 경찰차 (주차장 메뉴에 이 순서로 나와요)
Config.VehicleModels = {
    { model = 'police',  label = '순찰차 (스태니어)' },
    { model = 'police2', label = '순찰차 (버펄로)' },
    { model = 'police3', label = '순찰차 (인터셉터)' },
}

-- 경찰차 성능
--   Upgrades     = 꺼낼 때 엔진 · 변속기 · 브레이크 최고 단계 + 터보
--   PowerPercent = 출근한 경찰이 운전할 때만 힘 +N% (훔친 사람에겐 보통 차). 0 이면 꺼짐, 40 넘으면 다루기 어려워요
Config.CarBoost = {
    Upgrades = true,
    PowerPercent = 20,
}

-- 경찰서 (게임 안에서 /policepoint 로 내 자리를 바로 저장할 수 있어요)
--   desk   = 경찰서 안 경찰 데스크 (출근 · 퇴근 · 다른 경찰서로 이동, 이동하면 여기 도착)
--   garage = 경찰차 꺼내는 곳
--   spawn  = 경찰차가 나오는 자리 (방향 포함)
Config.Stations = {
    {
        name = '미션로우 경찰서',
        desk = vector4(441.0, -981.9, 30.69, 90.0),
        garage = vector3(454.6, -1017.4, 28.43),
        spawn = vector4(448.16, -1017.41, 28.56, 90.65),
    },
    {
        name = '샌디 해안 경찰서',
        desk = vector4(1853.0, 3686.7, 34.27, 210.0),
        garage = vector3(1866.6, 3696.3, 33.75),
        spawn = vector4(1870.6, 3692.3, 33.6, 210.0),
    },
    {
        name = '팔레토 경찰서',
        desk = vector4(-448.4, 6012.6, 31.72, 45.0),
        garage = vector3(-460.8, 6016.1, 31.34),
        spawn = vector4(-466.2, 6020.8, 31.34, 315.0),
    },
}

-- 신고 추적: 범죄 · 음주운전 신고가 오면 지도 아이콘이 용의자를 따라다녀요 (차에 타면 차 아이콘)
Config.TrackSeconds = 120         -- 기본 추적 시간 (초)
Config.TrackUpdateMs = 1500       -- 위치 갱신 간격

--------------------------------------------------------------------------------
-- 구금 (미션로우 경찰서 지하 유치장)
--   수갑 찬 용의자를 접수 데스크(booking)로 데려오면 [E] → 구금 시간 고르기 → 유치장으로
--   시간이 끝나면 경찰서 밖(release)으로 풀려나요. 나갔다 들어와도 남은 시간 그대로예요.
--   샌디 · 팔레토 경찰서 접수 자리(OtherBookings)에서 구금해도 미션로우 유치장으로 가요
--   자리가 안 맞으면 게임 안에서 /jailpoint booking [1 미션로우 · 2 샌디 · 3 팔레토] · /jailpoint cell 1 · /jailpoint release 로 내 자리 저장 (관리자)
--------------------------------------------------------------------------------
Config.Jail = {
    Enabled = true,
    Booking = vector3(460.97, -989.18, 24.92),          -- 지하 접수 데스크 (지문 확인대 옆)
    OtherBookings = {                                   -- 다른 경찰서 접수 자리 → 구금하면 미션로우 유치장으로 보내요
        vector3(1851.0, 3688.2, 34.27),                 -- 샌디 해안 경찰서 (⚠️ 추정값 · /jailpoint booking 2)
        vector3(-446.4, 6014.2, 31.72),                 -- 팔레토 경찰서 (⚠️ 추정값 · /jailpoint booking 3)
    },
    Cells = {                                           -- 유치장 칸 (안쪽 자리 · 바라보는 방향)
        vector4(460.03, -994.12, 24.91, 270.0),
        vector4(459.65, -998.05, 24.91, 270.0),
        vector4(459.65, -1001.55, 24.91, 270.0),
    },
    Release = vector4(428.23, -984.28, 29.76, 3.5),     -- 풀려나는 곳 (경찰서 앞 계단)
    MinMinutes = 1,
    MaxMinutes = 60,
    BringRange = 4.0,        -- 접수 데스크에서 이 거리 안에 있는 수갑 찬 사람만 구금할 수 있어요
    TakeWeapons = true,      -- 구금할 때 무기(총 · 쇠지렛대 등)를 압수해요 → 구금한 경찰 가방으로 (경찰서 데스크에서 팔 수 있어요)
    SeizeItems = { 'drill', 'lockpick', 'advancedlockpick', 'limit_over_patch', 'h_patch',
        'gun_frame', 'gun_barrel', 'gun_trigger', 'smallscope_attachment', 'medscope_attachment', 'suppressor_attachment', 'clip_attachment', 'drum_attachment', 'flashlight_attachment', 'grip_attachment' },   -- 무기 말고도 같이 압수할 범죄 도구
    Bounty = 2000000,        -- 범죄자를 구금하면 구금한 경찰에게 포상금 (은행)
    BountyCooldown = 60,     -- 같은 사람을 다시 구금해서 포상금을 받으려면 이 시간(분)이 지나야 해요 (짜고 치기 방지)
    UseUniform = true,       -- 구금되면 죄수복, 풀려나면 원래 옷
    Uniform = {              -- 죄수복 (qb-clothing 옷 형식, qb-prison 값)
        male = {
            ['t-shirt'] = { item = 15, texture = 0 }, ['torso2'] = { item = 345, texture = 0 }, ['arms'] = { item = 19, texture = 0 },
            ['pants'] = { item = 3, texture = 7 }, ['shoes'] = { item = 1, texture = 0 },
            ['vest'] = { item = 0, texture = 0 }, ['bag'] = { item = 0, texture = 0 }, ['mask'] = { item = 0, texture = 0 }, ['hat'] = { item = -1, texture = 0 },
        },
        female = {
            ['t-shirt'] = { item = 14, texture = 0 }, ['torso2'] = { item = 370, texture = 0 }, ['arms'] = { item = 0, texture = 0 },
            ['pants'] = { item = 0, texture = 12 }, ['shoes'] = { item = 1, texture = 0 },
            ['vest'] = { item = 0, texture = 0 }, ['bag'] = { item = 0, texture = 0 }, ['mask'] = { item = 0, texture = 0 }, ['hat'] = { item = -1, texture = 0 },
        },
    },
}

-- 수배령: 순경이 경찰청 앱에서 요청 → 청장이 승인하면 지도 아이콘이 수배자를 계속 따라다녀요
Config.Wanted = {
    Minutes = { 10, 30, 60, 120 },   -- 고를 수 있는 수배 시간 (분)
    ChiefGrade = 4,                  -- 이 계급 이상(또는 boss)이 청장: 승인 · 거절 · 해제
    RequestExpire = 30,              -- 승인 안 된 요청이 사라지는 시간 (분)
}

--------------------------------------------------------------------------------
-- 압수품 판매 (경찰서 데스크 › 압수품 판매 · 출근한 경찰만 · 판 돈은 판 경찰 은행으로)
--   출근 장비로 받은 물건은 못 팔아요. 가게에서 사서 되팔아 돈 버는 걸 막으려고 가게 값의 절반 정도예요
--------------------------------------------------------------------------------
Config.SeizedSell = {
    weapon_crowbar = 75000,          -- 쇠지렛대
    drill = 150000,                  -- 드릴
    lockpick = 40000,                -- 락픽
    advancedlockpick = 20000,        -- 고급 락픽
    limit_over_patch = 80000,        -- 리미트 오버 패치 (판도라 불법 약품)
    h_patch = 50000,                 -- H-패치 (판도라 불법 약품)
    weapon_knife = 30000,
    weapon_bat = 30000,
    weapon_pistol = 2000000,         -- 권총
    weapon_combatpistol = 2000000,   -- 컴뱃 권총
    weapon_microsmg = 4000000,
    weapon_smg = 5000000,            -- 기관단총
    weapon_compactrifle = 10000000,  -- 소형 소총
    weapon_carbinerifle = 17500000,  -- 카빈 소총
    weapon_pumpshotgun = 5000000,
    -- 불법 제작 총기 · 부품 (bnd_gunmaker): 재료값보다 싸게 두세요
    weapon_snspistol = 800000,
    weapon_heavypistol = 1200000,
    weapon_machinepistol = 2000000,
    weapon_ceramicpistol = 1100000,
    weapon_revolver = 1600000,
    weapon_pistol50 = 2800000,
    weapon_appistol = 2900000,
    weapon_assaultrifle = 6000000,
    gun_frame = 400000, gun_barrel = 250000, gun_trigger = 200000,
    smallscope_attachment = 200000, medscope_attachment = 400000, suppressor_attachment = 250000,
    clip_attachment = 200000, drum_attachment = 400000, flashlight_attachment = 100000, grip_attachment = 50000,
    pistol_ammo = 50000,
    smg_ammo = 100000,
    rifle_ammo = 150000,
    -- 검은돈 (bnd_dirtymoney) · 액면의 70% (세탁 수수료 최대 30% 와 같게)
    black_cash = 7000,               -- 검은돈 1다발 (1만 원)
    markedbills = 35000,             -- 표식 지폐 다발 (5만 원)
    dirty_money = 0.7,               -- 미세탁 지폐 (1개 = 1원)
    black_money = 0.7,               -- 예전 검은돈 낱장 (1개 = 1원)
}
