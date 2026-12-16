Config = {}

--------------------------------------------------------------------------------
-- 시청 공지 명령어
-- 게임 채팅창에 /notice 공지내용 을 치면 서버 전체에 시청 공지가 떠요.
--------------------------------------------------------------------------------
Config.NoticeCommand = 'notice'

-- 공지를 보낼 수 있는 시청 최소 등급 (0 공무원, 1 시장)
Config.NoticeMinGrade = 1

--------------------------------------------------------------------------------
-- 새로 추가하는 직업
-- 맨 앞의 영어 이름(cityhall)은 /setjob 명령어에 쓰는 이름이에요.
-- 사람을 배정한 뒤에는 영어 이름을 바꾸지 마세요. (한글 label은 바꿔도 돼요)
-- payment 는 월급이 들어올 때마다 받는 금액이에요.
--------------------------------------------------------------------------------
Config.Jobs = {
    -- 경찰: 청장(1명) · 순경  (type = 'leo' 는 경찰 모드가 경찰로 알아보는 표시라 바꾸지 마세요)
    police = {
        label = '경찰', type = 'leo', defaultDuty = true, offDutyPay = false,
        grades = {
            -- payment 0: QBCore 10분 월급 대신 아래 Config.DaySalary (GTA 하루마다) 로 받아요
            ['0'] = { name = '순경', payment = 0 },
            ['1'] = { name = '청장', isboss = true, payment = 0 },
        },
    },
    -- EMS: 병원장(1명) · 의사
    ambulance = {
        label = 'EMS', type = 'ems', defaultDuty = true, offDutyPay = false,
        grades = {
            ['0'] = { name = '의사', payment = 0 },      -- 월급은 아래 Config.DaySalary (GTA 하루마다)
            ['1'] = { name = '병원장', isboss = true, payment = 0 },
        },
    },
    -- 시청: 시장(1명) · 공무원
    cityhall = {
        label = '선누도 시청', defaultDuty = true, offDutyPay = false,
        grades = {
            ['0'] = { name = '공무원', payment = 50000 },
            ['1'] = { name = '시장', isboss = true, payment = 150000 },
        },
    },
    -- 교통정비공사: 대표(1명) · 기사  (지하철 운행 bnd_metro)
    traffic = {
        label = '교통정비공사', defaultDuty = true, offDutyPay = false,
        grades = {
            ['0'] = { name = '기사', payment = 0 },      -- 월급은 아래 Config.DaySalary (GTA 하루마다)
            ['1'] = { name = '대표', isboss = true, payment = 0 },
        },
    },
    -- 방송국(reporter)은 신문 모드(bnd_press)가 등급(0 수습기자 ~ 3 편집국장)을 만들어요
}

-- 선누도 직업만 남기기: 위 직업 + 아래 목록 말고 QBCore 기본 직업(택시 · 견인 · 정비 등)은 지워요
--   그 직업이었던 사람은 접속할 때 무직이 돼요. 다시 살리려면 false 로 바꾸고 서버를 다시 켜세요
Config.RemoveOtherJobs = true
Config.KeepJobs = { unemployed = true, reporter = true }
-- 갱도 선누도 조직만 남기기 (QBCore 기본 갱: ballas · vagos · lostmc 등은 지워요)
Config.RemoveOtherGangs = true   -- bnd_underground 가 만든 갱단(ug숫자)은 빼고

--------------------------------------------------------------------------------
-- 시민 조직 (QBCore에서는 '갱'으로 처리돼요)
-- 맨 앞의 영어 이름은 /setgang 명령어에 쓰는 이름이에요.
-- 조직을 더 만들고 싶으면 아래 블록 하나를 통째로 복사해서
-- 영어 이름과 한글 이름만 바꿔 붙여 넣으면 돼요.
--------------------------------------------------------------------------------
Config.Gangs = {
    heuksu = {
        label = '흑수협',
        grades = {
            ['0'] = { name = '조직원' },
            ['1'] = { name = '행동대원' },
            ['2'] = { name = '간부' },
            ['3'] = { name = '보스', isboss = true },
        },
    },

    haeyoung = {
        label = '해영그룹',
        grades = {
            ['0'] = { name = '사원' },
            ['1'] = { name = '과장' },
            ['2'] = { name = '이사' },
            ['3'] = { name = '회장', isboss = true },
        },
    },

    seedmoney = {
        label = '씨드머니',
        grades = {
            ['0'] = { name = '막내' },
            ['1'] = { name = '멤버' },
            ['2'] = { name = '부대표' },
            ['3'] = { name = '대표', isboss = true },
        },
    },

    -- 판도라 연구소: EMS 처럼 기절한 사람을 살릴 수 있어요 (bnd_death)
    pandora = {
        label = '판도라 연구소',
        grades = {
            ['0'] = { name = '연구원' },
            ['1'] = { name = '선임 연구원' },
            ['2'] = { name = '부소장' },
            ['3'] = { name = '소장', isboss = true },
        },
    },
}

--------------------------------------------------------------------------------
-- GTA 하루 월급: 출근 상태로 GTA 하루(현실 48분)를 채울 때마다 은행으로 들어가요
--   퇴근하거나 나가도 채운 시간은 남아 있다가 다음 출근 때 이어져요
--   여기 넣은 직업은 위 grades 의 payment 를 0 으로 두세요 (10분마다 또 받지 않게)
--   [직업] = { [등급 번호] = 금액 }  · 방송국 월급은 bnd_press 의 Config.Salary
--------------------------------------------------------------------------------
Config.DaySalaryMinutes = 48
Config.DaySalary = {
    police = { ['0'] = 4000000, ['1'] = 10000000 },   -- 순경 400만원 · 청장 1000만원
    ambulance = { ['0'] = 6000000, ['1'] = 10000000 },   -- 의사 600만원 · 병원장 1000만원
    traffic = { ['0'] = 4000000, ['1'] = 10000000 },     -- 교통정비공사 기사 400만원 · 대표 1000만원
}
