Config = {}

-- MDT 열기 명령어
Config.Command = 'mdt'
Config.GangCommand = '갱단'     -- 갱단 그룹 MDT (휴대폰 [갱단] 앱으로도 열려요)
Config.BizCommand = '사업체'    -- 사업체 그룹 MDT

-- 키를 쓰지 않고 명령어로만 열려면 빈 문자열로 두세요.
-- 예: 'F7'
Config.OpenKey = ''


-- 직업별 MDT 이름/색/아이콘
Config.Apps = {
    police = {
        job = 'police', label = '경찰청', sub = '출동 · 수배 · 인원 · 지휘', color = '#2d63d8', icon = '🚓',
    },
    press = {
        job = 'reporter', label = '방송국', sub = '기사 · 편집 · 사진 자료', color = '#b84d7c', icon = '📺',
    },
    traffic = {
        job = 'traffic', label = '교통공사', sub = '택시 · 차량 수리 · 출동', color = '#cf4c4c', icon = '🚕',
    },
    ems = {
        job = 'ambulance', label = 'EMS', sub = '구조 · 의료 · 병원 이송', color = '#d93636', icon = '🚑',
    },
    cityhall = {
        job = 'cityhall', label = '시청', sub = '민원 · 운영 문의 · 불편 신고', color = '#2e8b57', icon = '🏛️',
    },
    group = {
        label = '그룹', sub = '구성원 · 공지 · 게시판 · 채팅 · 공용 계좌 · 인사', color = '#8a4fd6', icon = '👥',
    },
    business = {
        label = '사업체', sub = '직원 · 공지 · 게시판 · 채팅 · 공용 계좌 · 인사', color = '#2f9e8f', icon = '🏪',
    },
    property = {
        label = '선누도 부동산', sub = '매물 사진 · 구매 · 내 집 관리', color = '#3ddc84', icon = '🏠',
    },
}

-- MDT에서 시민에게 보내는 안내 색은 bnd_phone의 선누도 색 규칙과 맞춰요.
Config.Colors = {
    accent = '#3ddc84',
    police = '#3f7cff',
    danger = '#e94b5f',
    panel = 'rgba(20,23,24,.93)',
}

--------------------------------------------------------------------------------
-- 보너스: 직업 대표(청장 · 병원장 · 대표 · 편집국장)가 MDT '보너스' 탭에서 직원에게 보너스를 줘요
--   돈은 시(서버)에서 나가요 (대표 지갑에서 빠지지 않아요) · 받는 사람 은행으로 들어가요
--   접속 안 한 직원에게 주면 다음에 접속할 때 들어가요
--------------------------------------------------------------------------------
Config.Bonus = {
    Enabled = true,
    Jobs = { police = true, ambulance = true, traffic = true, reporter = true },
    Max = 4000000,          -- 한 번에 줄 수 있는 최대 금액 (400만원)
    CooldownHours = 24,     -- 같은 직원에게 다시 주려면 이 시간(실제 시간)이 지나야 해요 · 0 이면 제한 없음
    AllowSelf = false,      -- 대표가 자기 자신에게 줄 수 있는지
}
