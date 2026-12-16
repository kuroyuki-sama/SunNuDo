Config = {}

-- MDT 열기 명령어
Config.Command = 'mdt'
Config.GangCommand = '갱단'     -- 갱단 그룹 MDT (휴대폰에는 사업체만 보여요)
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
