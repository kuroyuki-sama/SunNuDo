Config = {}

Config.RepResource = 'bnd_underground' -- 평판을 깎을 때 쓰는 모드
Config.PoliceJobType = 'leo'           -- 경찰 직업 종류
Config.AlertSeconds = 90               -- 경찰 지도에 신고 위치가 떠 있는 시간 (초)

-- 우편함 털기: 동네 우편함 앞에서 E
Config.Mailbox = {
    Enabled = true,
    Models = { 'prop_letterbox_01', 'prop_letterbox_02', 'prop_letterbox_03', 'prop_letterbox_04', 'prop_postbox_01a' },
    Seconds = 6,          -- 뒤지는 시간
    Cash = { 20000, 90000 },    -- 나오는 현금 (최소, 최대)
    EmptyChance = 25,     -- 빈 우편함일 확률 (%)
    Rep = -3,             -- 평판 변화
    AlertChance = 15,     -- 경찰 신고 확률 (%)
    BoxCooldown = 30,     -- 같은 우편함을 다시 털 수 있을 때까지 (분)
    PlayerCooldown = 20,  -- 한 사람이 다음 우편함을 털 수 있을 때까지 (초)
    Tools = { 'weapon_crowbar' },   -- 이 중 하나가 가방에 있어야 해요 (쇠지렛대 · 한 번 털 때마다 내구도 1)
}

-- 도구 내구도: 쓸 때마다 1씩 줄고 0이 되면 부서져서 없어져요 (가방에서 '내구도: 7/10' 처럼 보여요)
Config.ToolDurability = {
    weapon_crowbar = 15,   -- 쇠지렛대: 우편함 15번
    drill = 5,             -- 드릴: ATM 5번
}

-- 쓰레기통 뒤지기: 잡동사니 · 가끔 뒷골목 장물아비 위치가 적힌 쪽지
Config.Trash = {
    Enabled = true,
    Models = { 'prop_dumpster_01a', 'prop_dumpster_02a', 'prop_dumpster_02b', 'prop_dumpster_3a', 'prop_dumpster_4a', 'prop_dumpster_4b',
               'prop_bin_01a', 'prop_bin_05a', 'prop_bin_07a', 'prop_bin_07b', 'prop_bin_08a', 'prop_cs_bin_01' },
    Seconds = 5,
    ClueChance = 15,       -- 장물아비 쪽지가 나올 확률 (%)
    ClueMinutes = 5,       -- 쪽지를 찾으면 지도에 이 시간 동안 장물아비 근처가 표시돼요
    ClueRadius = 60.0,     -- 정확한 자리 말고 이 반경(m)의 동그라미로 보여 줘요 (찾아다녀야 해요)
    CashChance = 35,       -- 잔돈이 나올 확률 (%)
    Cash = { 500, 5000 },
    BinCooldown = 20,      -- 같은 쓰레기통을 다시 뒤질 수 있을 때까지 (분)
    PlayerCooldown = 15,   -- 다음 쓰레기통까지 (초)
}

-- 차량 타이어 절도: 빈 차의 바퀴 옆에서 E -> 타이어를 빼서 장물아비에게 팔기
Config.Tire = {
    Enabled = false,      -- 12-13 게임에서 뺐어요
    Seconds = 10,
    Rep = -5,
    AlertChance = 25,
    Price = { 120000, 200000 }, -- 타이어 1개 파는 값
    MaxCarry = 8,         -- 한 번에 들고 다닐 수 있는 타이어
    Tools = { 'weapon_wrench' },    -- 이 중 하나가 가방에 있어야 해요 (렌치)
}

-- 장물아비가 몰래 파는 도구 (E → 도구 사기)
Config.ToolShop = {
    { item = 'weapon_crowbar', label = '빠루 (우편함 털기)', price = 150000 },
    { item = 'lockpick', label = '락픽 (차 문 따기)', price = 80000 },
}

-- 차량 절도: 훔친 차(차 열쇠/락픽은 QBCore 기본 기능)를 폐차장에 가져가 분해해서 팔기
Config.CarTheft = {
    Enabled = true,
    Seconds = 15,         -- 분해 시간
    Rep = -15,
    AlertChance = 35,
    Cooldown = 10,        -- 한 사람이 다음 차를 팔 수 있을 때까지 (분)
    -- 차 종류별 값 (0 소형, 1 세단, 2 SUV, 3 쿠페, 4 머슬, 5 클래식, 6 스포츠, 7 슈퍼, 8 오토바이, 9 오프로드, 10 산업, 11 작업, 12 밴)
    Price = { [0] = 300000, [1] = 400000, [2] = 500000, [3] = 450000, [4] = 600000, [5] = 700000, [6] = 900000, [7] = 1500000, [8] = 350000, [9] = 500000, [10] = 400000, [11] = 350000, [12] = 350000 },
}

-- ATM 절도: ATM 앞에서 E -> 해킹 미니게임 -> 현금 빼기 (시작하는 순간 경찰에게 경보)
Config.Atm = {
    Enabled = true,
    Models = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' },
    MinPolice = 1,        -- 근무 중인 경찰이 이만큼 있어야 가능
    Tools = { 'drill' },  -- 드릴이 있어야 해요 (한 번 털 때마다 내구도 1)
    UseHack = false,      -- false: 해킹 없이 드릴로 뚫어요 · true: 예전 화살표 해킹
    DrillSeconds = 25,    -- 드릴로 뚫고 현금 빼는 시간
    HackLength = 6,       -- 해킹 화살표 개수
    HackSeconds = 10,     -- 입력 시간 (초)
    ShowSeconds = 0.75,   -- 화살표 하나 보여 주는 시간 (초)
    LootSeconds = 20,     -- 현금 빼는 시간
    Cash = { 1500000, 3000000 },
    Rep = -20,
    AtmCooldown = 60,     -- 같은 ATM 을 다시 털 수 있을 때까지 (분)
    PlayerCooldown = 15,  -- 한 사람이 다음 ATM 을 털 수 있을 때까지 (분)
}

-- 뒷골목 장물아비: 지도에 안 나오고, 아래 골목들 중 한 곳에 숨어 있다가 MoveMinutes 마다 자리를 옮겨요
--   쓰레기통을 뒤지다 쪽지를 찾으면 지금 있는 골목 근처가 잠깐 지도에 떠요
--   관리자: 골목에 서서 /crimesetalley (자리 추가) · /crimesetalley clear (기본 자리로) · /crimesetalley list
Config.Alley = {
    Enabled = true,
    MoveMinutes = 60,
    Spots = {   -- 추정값이에요 → 게임 안에서 /crimesetalley 로 맞는 골목을 넣어 주세요
        vector4(147.3, -1309.6, 29.2, 210.0),    -- 바닐라 유니콘 뒤 골목
        vector4(-1270.7, -1199.5, 5.0, 90.0),    -- 베스푸치 운하 뒷골목
        vector4(497.6, -1491.0, 29.3, 0.0),      -- 스트로베리 창고 뒷골목
    },
    model = 'g_m_y_strpunk_01',
    name = '수상한 남자',
    greeting = '...뭘 봐? 살 거 아니면 꺼져. 필요한 건 다 있으니까.',
    Items = {
        { item = 'drill', label = '드릴', price = 300000 },
        { item = 'weapon_crowbar', label = '쇠지렛대', price = 150000 },
    },
    currency = 'cash',      -- 'cash' 현금 · 'dirty' 검은돈 (bnd_dirtymoney)
}

-- 장물아비 겸 폐차장 (관리자는 /crimesetshop 으로 지금 자리로 옮길 수 있어요)
Config.Shop = {
    coords = vector4(-468.0, -1718.0, 18.7, 280.0),
    model = 's_m_y_xmech_02',
    radius = 10.0,        -- 이 안에 차를 세우고 분해해요
    blip = false,         -- 지도에 표시할지 (숨겨진 장소로 두려면 false)
}
