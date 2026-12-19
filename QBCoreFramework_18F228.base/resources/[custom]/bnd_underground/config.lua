Config = {}

--------------------------------------------------------------------------------
-- 테스트용
-- 혼자 테스트할 때는 true 로 바꾸면 경찰 인원 조건을 무시해요.
-- 친구들이랑 실제로 할 때는 꼭 false 로 돌려 놓으세요.
--------------------------------------------------------------------------------
Config.IgnorePoliceRequirement = false

--------------------------------------------------------------------------------
-- 평판 (선누도2 서버 설명회 기준: -1500 ~ +1000, 6등급)
-- 범죄를 할수록 내려가요. 낮을수록 큰 습격이 열리고, 극악이 되면 갱단을 만들 수 있어요.
--------------------------------------------------------------------------------
Config.Rep = {
    Key = 'bnd_rep',  -- 캐릭터 정보에 저장되는 이름 (바꾸지 마세요)
    Start = 0,        -- 처음 시작 평판 (일반)
    Min = -1500,
    Max = 1000,
    Ranks = {
        { min = -1500, max = -1000, name = '극악', title = '위험 인물' },
        { min = -999,  max = -500,  name = '흉악', title = '문제 인물' },
        { min = -499,  max = -200,  name = '악명', title = '관찰 대상' },
        { min = -199,  max = 199,   name = '일반', title = '시민' },
        { min = 200,   max = 599,   name = '호평', title = '신뢰받는 시민' },
        { min = 600,   max = 1000,  name = '존경', title = '도시 유명인' },
    },
}

-- 평판 변화 크기 (다른 모드도 이 값을 써요)
Config.RepStep = {
    Small = 20,   -- 소폭 하락 (감옥에 들어갈 때 · 일반 기사)
    Big = 40,     -- 대폭 하락 (특종 기사)
    Kill = 5,     -- 사람을 죽였을 때 (근무 중 경찰 · EMS 는 빼요)
}

-- 평판 값으로 등급 찾기 (서버·클라이언트 공용)
function Config.RankOf(rep)
    rep = math.floor(tonumber(rep) or 0)
    for _, r in ipairs(Config.Rep.Ranks) do
        if rep >= r.min and rep <= r.max then return r end
    end
    if rep < Config.Rep.Ranks[1].min then return Config.Rep.Ranks[1] end
    return Config.Rep.Ranks[#Config.Rep.Ranks]
end

--------------------------------------------------------------------------------
-- 신분제 (1등급이 가장 높고 3등급이 가장 낮아요)
--   · 공공 직업(경찰 · EMS · 방송국 · 시청)은 늘 1등급 시민
--   · 일반 시민은 2등급에서 시작해서, 평판이 Up 이상이면 1등급 · Down 이하면 3등급
--------------------------------------------------------------------------------
Config.Class = {
    PublicJobs = { police = true, ambulance = true, reporter = true, cityhall = true },
    Up = 200,      -- 이 평판 이상이면 1등급 (호평부터)
    Down = -200,   -- 이 평판 이하면 3등급 (악명부터)
}

-- 평판 · 직업으로 등급 (1 · 2 · 3) 찾기
function Config.ClassOf(rep, jobName)
    if jobName and Config.Class.PublicJobs[jobName] then return 1 end
    rep = tonumber(rep) or Config.Rep.Start
    if rep >= Config.Class.Up then return 1 end
    if rep <= Config.Class.Down then return 3 end
    return 2
end

--------------------------------------------------------------------------------
-- 언더그라운드 브로커 NPC (bnd_hideout 언더그라운드 = 바이커 클럽하우스 실내, 다른 NPC 4명과 같이 있어요)
-- 게임 안에서 관리자가 원하는 곳에 서서 /ugsetbroker 를 치면 그 자리로 옮겨져요.
-- 아래 좌표는 처음 설치했을 때 쓰는 기본 위치예요. ⚠️ 클럽하우스 안 추정값 (예전 데이비스 뒷골목 -189.0, -1705.0)
--------------------------------------------------------------------------------
Config.Broker = {
    enabled = false,       -- 브로커 NPC 없앴어요: 습격 의뢰는 강실장, 장물은 장씨, 갱단은 한실장 (bnd_hideout 언더그라운드) · true 면 다시 나와요
    coords = vector4(1107.0, -3162.0, -36.5, 0.0),
    model = 'g_m_m_chiboss_01',
    showBlip = false,      -- true 로 하면 모두에게 지도에 표시돼요 (선누도처럼 숨기려면 false)
    -- 지도 표시: 우편함에서 '언더그라운드 쪽지' 를 찾거나 읽은 캐릭터에게만 보여요 (bnd_crime)
    blipLabel = '언더그라운드',
    blipAt = vector3(971.21, -1826.69, 31.18),   -- 지도 표시는 실내가 아니라 들어가는 문 (bnd_portal 5번 라 메사)
    interactDistance = 2.5,
}

--------------------------------------------------------------------------------
-- 검은돈 세탁기 (브로커 옆에 놓여 있어요 · 세탁 수수료 · 시간 · 신고 확률은 bnd_dirtymoney/config.lua)
--   Offset: 브로커 기준 자리 (x 오른쪽 · y 앞 · z 위, m) / Heading: 브로커가 보는 방향에서 더 돌리는 각도
--------------------------------------------------------------------------------
Config.Washer = {
    Enabled = true,
    Models = { 'prop_washer_02', 'prop_washer_03', 'prop_washer_01' },  -- 앞에서부터 있는 모양을 써요
    Offset = vector3(1.8, 0.3, 0.0),
    Heading = 0.0,
    InteractDistance = 1.6,
    -- 브로커와 상관없이 정한 자리에 두기 (관리자: 세탁기를 놓을 곳을 바라보고 /ugsetwasher → 앞 1m, 다시 브로커 옆으로 /ugsetwasher off)
    UseCoords = true,      -- 브로커가 없어서 세탁기는 언더그라운드 안 따로 둔 자리에 (/ugsetwasher)
    Coords = vector4(1102.5, -3163.0, -36.5, 90.0),   -- ⚠️ 클럽하우스 안 추정값
}

-- 브로커 자리 { x, y, z, h } → 세탁기 자리 vector4 (UseCoords 면 Coords 그대로)
function Config.WasherPos(b)
    if Config.Washer.UseCoords and Config.Washer.Coords then return Config.Washer.Coords end
    if not b then return nil end
    local o = Config.Washer.Offset
    local r = math.rad(b.h or 0.0)
    local x = b.x + o.x * math.cos(r) - o.y * math.sin(r)
    local y = b.y + o.x * math.sin(r) + o.y * math.cos(r)
    return vector4(x, y, b.z + o.z, ((b.h or 0.0) + (Config.Washer.Heading or 0.0)) % 360.0)
end

--------------------------------------------------------------------------------
-- 장물
-- 습격에서 얻고, 추격전이 끝난 뒤 언더그라운드에서만 팔 수 있어요.
--------------------------------------------------------------------------------
Config.Loot = {
    name = 'bnd_loot',
    label = '장물 가방',
    weight = 2000,
    image = 'goldbar.png', -- qb-inventory 에 원래 있는 그림을 빌려 써요
    description = '출처를 밝힐 수 없는 물건. 언더그라운드에서만 팔 수 있다.',
    price = 1500000,          -- 1개당 판매 가격
}

-- 장물 팔기에서 같이 사는 물건 (1개당 가격)
Config.Fence = {
    { item = 'smuggled_drug', label = '마약', price = 1000000 },   -- 화물선 마약 밀수 (bnd_smuggle)
    -- 에이전시 본부 털기 장물 (bnd_raid Config.Sell 과 같은 값)
    { item = 'rolex', label = '금시계', price = 35000 },
    { item = 'goldchain', label = '금목걸이', price = 25000 },
    { item = 'diamond_ring', label = '다이아 반지', price = 60000 },
    { item = 'goldbar', label = '금괴', price = 150000 },
    { item = 'diamond', label = '다이아몬드', price = 120000 },
}

--------------------------------------------------------------------------------
-- 갱단 창설
--------------------------------------------------------------------------------
-- ★ 습격(1~5단계) 경비 NPC 능력치 (게임 안 F9 › 설정 탭에서도 바로 바꿀 수 있어요 · 다음에 나오는 경비부터 적용)
--   체력: 100 = 바로 쓰러짐 · 200 = 보통 사람 · 클수록 오래 버텨요
--   방탄: 0~100 (방탄복 게이지)
--   명중률: 0~100 (%)
--   전투 실력: 0 서툶 · 1 보통 · 2 전문가 (엄폐 · 측면 돌기)
--   인식 거리: 플레이어를 알아채는 거리 (m)
--   주는 피해: 경비가 쏜 총의 피해 배율 (1.0 = 플레이어가 쏜 것과 같음 · 0.5 = 절반 · 2.0 = 두 배)
--   단계별 경비 수 · 무기는 아래 Config.Heist 의 단계 표(guards · weapon)에서 정해요
Config.GuardStats = {
    Health = 200,       -- 체력
    Armor = 50,         -- 방탄
    Accuracy = 35,      -- 명중률
    Ability = 2,        -- 전투 실력 (0~2)
    Sight = 80.0,       -- 인식 거리 (m)
    Damage = 1.0,       -- 주는 피해 배율
}

Config.Gang = {
    MaxRep = -500,          -- 평판이 이 값 이하인 사람만 창설 신청 가능 (봉누도2 기준: 흉악부터 갱 설립 가능)
    KickAboveRep = -200,    -- 갱단원 평판이 이 값보다 높아지면(일반 이상) 갱단에서 자동으로 나가요 (끄려면 nil)
    RequireArticle = true,  -- true: 방송국 기자가 창설 기사를 내야 갱단이 만들어져요
    ReporterJob = 'reporter',
    ReporterReward = 1000000,  -- 창설 기사를 낸 기자가 받는 원고료 (은행 입금)
    Cost = 500000,          -- 창설 비용 (현금). 0이면 무료 (소굴 화면 표시 값과 맞춰 두세요)
    MaxMembers = 8,         -- 갱단 최대 인원 (선누도2 기준 8명)
    NameMin = 2,            -- 갱단 이름 최소 글자 수
    NameMax = 12,           -- 갱단 이름 최대 글자 수
    ApplicationMinutes = 120,-- 신청 후 기사가 발행되기를 기다리는 시간 (분)
    InviteMinGrade = 2,     -- 초대할 수 있는 최소 등급 (2 간부, 3 보스)
    Grades = {
        ['0'] = { name = '조직원' },
        ['1'] = { name = '행동대원' },
        ['2'] = { name = '간부' },
        ['3'] = { name = '보스', isboss = true },
    },
}

--------------------------------------------------------------------------------
-- 습격
-- 한 판은 5단계로 진행돼요:
--   1 이동 -> 2 경비 처치 -> 3 금고 드릴 -> 4 장물 챙기기 -> 5 탈출
-- 탈출하면 평판이 크게 떨어지고, 10분 동안 경찰 추격전이 시작돼요.
-- 10분을 버티면 보너스 현금이 들어오고 장물을 팔 수 있어요.
-- 그 전에 수갑을 차거나 수감되면 장물을 모두 압수당해요.
--------------------------------------------------------------------------------
Config.Heist = {
    UsePartySystem = true,    -- bnd_party 모드가 켜져 있으면 그 파티로 습격 (파티장만 의뢰 가능)
    PartyRadius = 15.0,       -- bnd_party 가 없을 때만: 의뢰한 사람 주변 몇 m 안의 사람까지 같이 가는지
    MaxParty = 4,             -- 습격 최대 인원
    ArriveDistance = 40.0,    -- 현장에 이 거리 안으로 들어오면 도착
    EscapeDistance = 250.0,   -- 장물을 다 챙긴 뒤 현장에서 이만큼 멀어지면 추격전 시작
    TimeLimit = 30,           -- 의뢰 후 금고를 열 때까지 제한 시간 (분)
    ChaseMinutes = 10,        -- 추격전 시간 (분)
    ChaseBlipInterval = 3,    -- 경찰 지도에 도주자 위치를 새로 고치는 간격 (초)
    ConfiscateOnDisconnect = true, -- 추격 중에 접속을 끊으면 다음 접속 때 장물 압수

    -- 3단계(금고)에서 드릴 전에 하는 보안 해킹 (단계 표의 hack 이 있는 습격만)
    -- 화살표 순서를 보고 똑같이 입력하는 미니게임. 성공하면 경보가 늦게, 실패하면 바로 울려요.
    Hack = {
        Enabled = true,
        ShowSeconds = 0.75,   -- 화살표 하나를 보여 주는 시간 (초)
        AlarmDelay = 45,      -- 해킹에 성공하면 드릴을 켠 뒤 이만큼(초) 늦게 경보가 울려요
    },

    VaultOffset = vector3(3.0, 0.0, 0.0),  -- 현장 중심에서 금고 위치
    LootOffsets = {                        -- 현장 중심에서 장물 위치들
        vector3(-3.0, 2.5, 0.0),
        vector3(-3.0, -2.5, 0.0),
        vector3(0.0, 4.5, 0.0),
        vector3(0.0, -4.5, 0.0),
    },

    -- 난이도 1~5단계
    -- maxRep: 파티장 평판이 이 값 이하여야 의뢰 가능
    -- repLoss: 탈출 성공 시 파티원 모두의 평판이 이만큼 떨어짐
    -- minPolice: 근무 중인 경찰이 이 수 이상일 때만 의뢰 가능
    -- guards: 경비원 수 / reinforce: 드릴 설치 때 추가로 오는 지원 병력
    -- drill: 드릴 시간(초) / lootPoints: 장물 위치 수(최대 4) / lootPerPoint: 한 곳에서 나오는 장물 수
    -- cashBonus: 10분 추격을 버티면 받는 현금 / cooldown: 같은 단계를 다시 할 수 있을 때까지(분)
    -- 평판 조건은 설명회 등급에 맞췄어요:
    --   1단계 일반 이하(누구나 처음부터) / 2단계 악명 이하 / 3단계 흉악 이하
    --   4단계 -750 이하 / 5단계 극악
    Tiers = {
        [1] = { label = '1단계 · 창고 털이',       maxRep = 199,   repLoss = 80,  minPolice = 1, guards = 3,  reinforce = 0, weapon = 'WEAPON_PISTOL',       drill = 45,  lootPoints = 2, lootPerPoint = 2, cashBonus = 2000000,  cooldown = 15 },
        [2] = { label = '2단계 · 밀수품 보관소',   maxRep = -200,  repLoss = 120, minPolice = 2, guards = 4,  reinforce = 0, weapon = 'WEAPON_PISTOL',       drill = 60,  lootPoints = 2, lootPerPoint = 3, cashBonus = 4000000,  cooldown = 20, hack = { length = 5, seconds = 10 } },
        [3] = { label = '3단계 · 조직 금고',       maxRep = -500,  repLoss = 180, minPolice = 2, guards = 6,  reinforce = 2, weapon = 'WEAPON_MICROSMG',     drill = 75,  lootPoints = 3, lootPerPoint = 4, cashBonus = 7000000,  cooldown = 30, hack = { length = 6, seconds = 10 } },
        [4] = { label = '4단계 · 무기 거래 현장',  maxRep = -750,  repLoss = 250, minPolice = 3, guards = 8,  reinforce = 3, weapon = 'WEAPON_SMG',          drill = 90,  lootPoints = 3, lootPerPoint = 5, cashBonus = 10000000, cooldown = 40, hack = { length = 7, seconds = 11 } },
        [5] = { label = '5단계 · 비밀 금괴 창고',  maxRep = -1000, repLoss = 350, minPolice = 3, guards = 10, reinforce = 4, weapon = 'WEAPON_CARBINERIFLE', drill = 120, lootPoints = 4, lootPerPoint = 6, cashBonus = 15000000, cooldown = 60, hack = { length = 8, seconds = 12 } },
    },

    -- 습격 장소 (어느 단계든 이 중 한 곳이 무작위로 골라져요)
    -- 게임 안에서 관리자가 원하는 곳에 서서 /ugaddspot 이름 을 치면 장소를 더 늘릴 수 있어요.
    UseDefaultSpots = true,
    Spots = {
        { label = '샌디 쇼어스 비행장',   coords = vector4(1600.0, 3230.0, 40.5, 105.0) },
        { label = '그레이프시드 들판',     coords = vector4(2500.0, 4900.0, 44.5, 45.0) },
        { label = '데이비스 쿼츠 채석장', coords = vector4(2955.0, 2775.0, 41.5, 0.0) },
        { label = '엘리시안 섬 부두',     coords = vector4(1000.0, -3100.0, 5.9, 90.0) },
    },

    GuardModels = { 's_m_m_highsec_01', 's_m_m_highsec_02', 's_m_m_security_01' },
}
