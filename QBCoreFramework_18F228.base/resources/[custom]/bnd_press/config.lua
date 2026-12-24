Config = {}

Config.PaperName = '선누도 일보'  -- 신문 이름
Config.Command = 'news'          -- 신문 창 열기 명령어 (/news)

--------------------------------------------------------------------------------
-- 방송국 직업
--------------------------------------------------------------------------------
Config.Job = 'reporter'          -- 방송국 직업 이름 (QBCore 기본 기자 직업)
Config.EditorGrade = 3           -- 이 등급 이상이면 편집국장 (기사 승인 가능). 보스 등급도 승인 가능
Config.AdminCanApprove = true    -- 서버 관리자도 승인할 수 있게 (편집국장이 없을 때 대신)

-- 서버가 켜질 때 기자 직업의 등급을 아래처럼 바꿔요. (QBCore 기본은 등급이 하나뿐이라 편집국장이 없어요)
-- 직접 qb-core/shared/jobs.lua 에서 관리하고 싶으면 false
Config.SetupJob = true
Config.JobSetup = {
    label = '선누도 방송국',
    defaultDuty = true,
    offDutyPay = false,
    grades = {
        -- payment 0: QBCore 10분 월급 대신 아래 Config.Salary (GTA 하루마다) 로 받아요
        ['0'] = { name = '수습기자', payment = 0 },
        ['1'] = { name = '기자', payment = 0 },
        ['2'] = { name = '선임기자', payment = 0 },
        ['3'] = { name = '편집국장', isboss = true, payment = 0 },
    },
}

-- 방송국 월급: 출근 상태로 GTA 하루(현실 48분)를 채울 때마다 은행으로 들어가요
--   퇴근하거나 나가면 채운 시간은 그대로 남아 있다가 다음 출근 때 이어져요
Config.Salary = {
    Enabled = true,
    Minutes = 48,           -- GTA 하루 = 현실 48분
    Reporter = 4000000,     -- 기자 (수습기자 · 기자 · 선임기자) 400만원
    Editor = 10000000,      -- 편집국장 1000만원
}

--------------------------------------------------------------------------------
-- 평판 변화 (편집국장이 발행할 때 고르는 규모 × 방향)
-- 평판 범위: -1500(극악) ~ +1000(존경). 습격 1단계가 -80 이에요.
--------------------------------------------------------------------------------
Config.RepChange = {
    normal = { positive = 30, negative = -20 },  -- 일반 기사 (부정 = 소폭 하락 20)
    scoop  = { positive = 80, negative = -40 },  -- 특종 (부정 = 대폭 하락 40)
}

-- 같은 사람의 평판이 기사로 바뀐 뒤 이 시간 동안은 다음 기사가 나와도 평판이 안 바뀌어요 (0 = 제한 없음)
Config.SubjectCooldownHours = 24

--------------------------------------------------------------------------------
-- 원고료 (기사가 발행되면 쓴 기자에게 은행 입금. 접속해 있지 않으면 다음 접속 때)
--------------------------------------------------------------------------------
Config.Pay = {
    normal = 1500000,   -- 일반 기사 150만원
    scoop = 5000000,    -- 특종 500만원
}

--------------------------------------------------------------------------------
-- 기타
--------------------------------------------------------------------------------
Config.TitleMax = 60             -- 제목 최대 글자 수
Config.ContentMin = 10           -- 본문 최소 글자 수
Config.ContentMax = 3000         -- 본문 최대 글자 수
Config.MaxPendingPerAuthor = 3   -- 기자 한 명이 동시에 검토 받을 수 있는 기사 수
Config.SubmitCooldownMinutes = 10   -- 기자 한 명이 기사를 낸 뒤 다음 기사를 낼 수 있을 때까지 (분) · 0 이면 제한 없음
Config.ListLimit = 40            -- 신문에 보여 줄 최근 기사 수
Config.BannerSeconds = 12        -- 발행될 때 모든 사람 화면 위에 뜨는 속보 배너 시간 (초)

--------------------------------------------------------------------------------
-- 방송국 출퇴근 · 취재 차량
--------------------------------------------------------------------------------
-- 경찰서/EMS와 같은 구조로 기자도 방송국 데스크에서 출근·퇴근하고,
-- 주차장에서 본인 전용 취재 차량을 꺼낼 수 있어요.
Config.Workplace = {
    Job = 'reporter',
    VehicleNeedDuty = true,
    PlatePrefix = 'NEWS',
    OwnerOnlyDrive = false,   -- false = 안 잠긴 차는 누구나 운전석에 타요 (L 로 잠그면 못 타요) · true = 주인만
    MarkerColor = { 255, 179, 107 },
    ShowGarageBlip = true,
    DeskRange = 8.0,
    GarageRange = 12.0,
    -- 기본값은 기존 방송국 시작 지점과 Weazel News 차량 작업 위치를 기준으로 잡았어요.
    -- 실제 서버에서 자리를 맞출 때는 /presspoint desk|garage|spawn 을 사용해 주세요.
    Station = {
        name = '선누도 방송국',
        desk = vector4(-589.898, -910.753, 22.974, 180.0),
        garage = vector3(-562.711, -888.325, 24.266),
        spawn = vector4(-529.419, -899.066, 23.863, 60.0),
    },
    -- 출근하면 주는 장비 (퇴근하거나 기자가 아니게 되면 다시 걷어가요 · 이미 있으면 더 안 줘요 · qb-newsjob 이 쓰게 해 줘요)
    DutyItems = {
        { name = 'newscam',  amount = 1 },   -- 방송 카메라
        { name = 'newsmic',  amount = 1 },   -- 방송 마이크
        { name = 'newsbmic', amount = 1 },   -- 붐 마이크
    },
    VehicleModels = {
        -- newsvan은 취재용 뉴스 밴이고, 서버에 해당 모델이 없으면 rumpo로 자동 대체해요.
        { model = 'newsvan', fallback = 'rumpo', label = '뉴스 취재 밴', livery = 2 },
    },
}

